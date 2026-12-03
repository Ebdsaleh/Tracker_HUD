-- lua/tracker_hud/adapters/c/memory_facts.lua
--
-- C and C++ source-observed allocation/release sites. This is NOT pointer
-- analysis, ownership inference or proof of successful allocation/free.
-- Every fact requires an actual Tree-sitter expression node and is visible
-- only when the cursor is ON or PAST its source line.
--
-- Never infer leaks here. That requires alias, escape, path and RAII analysis.

local ts_utils = require("tracker_hud.treesitter_utils")
local member_model = require("tracker_hud.scope_member_model")
local source_history = require("tracker_hud.source_order_history")
local discovery_frontier = require("tracker_hud.source_discovery_frontier")
local relation_evidence = require("tracker_hud.source_relation_evidence")

local M = {}

local direct_calls = {
    malloc = {
        kind = "heap_allocation_site",
        role = "direct call named malloc; allocation success and ownership unknown",
    },
    calloc = {
        kind = "heap_allocation_site",
        role = "direct call named calloc; allocation success and ownership unknown",
    },
    realloc = {
        kind = "heap_resize_site",
        role = "direct call named realloc; old allocation remains valid if resizing fails",
    },
    free = {
        kind = "heap_release_site",
        role = "direct call named free; pointer target and release effect not proven",
    },
}

local function describe_expression(bufnr, node)
    local text = ts_utils.get_node_text(node, bufnr)
    if type(text) ~= "string" then
        return nil
    end
    text = text:gsub("%s+", " ")
    if #text > 160 then
        text = text:sub(1, 157) .. "..."
    end
    return text
end

local declarator_wrappers = {
    pointer_declarator = true,
    array_declarator = true,
    parenthesized_declarator = true,
    reference_declarator = true,
}

local function direct_identifier_text(bufnr, node)
    if not node or node:type() ~= "identifier" then
        return nil
    end

    return ts_utils.get_node_text(node, bufnr), node
end

local function declarator_identifier_text(bufnr, node)
    if not node then
        return nil
    end

    local direct = direct_identifier_text(bufnr, node)
    if direct then
        return direct
    end

    if not declarator_wrappers[node:type()] then
        return nil
    end

    local nested = ts_utils.get_child_by_field_name(node, "declarator")
    if nested then
        return declarator_identifier_text(bufnr, nested)
    end

    -- Parser versions can differ in whether a declarator wrapper exposes its
    -- nested binding as a named field. Stay conservative and recurse only
    -- through known declarator wrapper shapes.
    for child in node:iter_children() do
        if child:named() then
            local binding = declarator_identifier_text(bufnr, child)
            if binding then
                return binding
            end
        end
    end

    return nil
end

local function same_node(left, right)
    if not left or not right or left:type() ~= right:type() then
        return false
    end
    local l = ts_utils.get_node_range_fields(left)
    local r = ts_utils.get_node_range_fields(right)
    return l.start_line == r.start_line
        and l.start_column == r.start_column
        and l.end_line == r.end_line
        and l.end_column == r.end_column
end

-- Parentheses preserve the value only along an exact, single-expression
-- path. Do not cross calls, casts, conditionals or malformed wrappers.
local function parenthesized_child(node)
    if node and node:type() == "parenthesized_expression"
        and not node:has_error() and node:named_child_count() == 1
    then
        return node:named_child(0)
    end
    return nil
end

local function producer_value_root(node)
    local current = node
    local parent = current and current:parent() or nil
    while parent and same_node(current, parenthesized_child(parent)) do
        current = parent
        parent = current:parent()
    end
    return current
end

local function initializer_binding(bufnr, node)
    node = producer_value_root(node)
    local parent = node and node:parent() or nil
    if not parent or parent:type() ~= "init_declarator"
        or not same_node(node, ts_utils.get_child_by_field_name(parent, "value"))
    then
        return nil
    end
    -- The exact initializer value may be grouped, but no other expression
    -- wrapper establishes which value reaches this declaration.
    return declarator_identifier_text(bufnr,
        ts_utils.get_child_by_field_name(parent, "declarator"))
end

local function direct_assignment(node)
    if not node or node:type() ~= "assignment_expression" then
        return false
    end
    for child in node:iter_children() do
        if not child:named() and child:type() == "=" then
            return true
        end
    end
    return false
end

local function assignment_binding(bufnr, node)
    node = producer_value_root(node)
    local assignment = node and node:parent() or nil
    if not direct_assignment(assignment)
        or not same_node(node, ts_utils.get_child_by_field_name(assignment, "right"))
    then
        return nil
    end
    return direct_identifier_text(bufnr,
        ts_utils.get_child_by_field_name(assignment, "left"))
end

local function direct_pointer_binding(bufnr, node)
    local binding = initializer_binding(bufnr, node)
    if binding then
        return binding, "declaration"
    end

    binding = assignment_binding(bufnr, node)
    if binding then
        return binding, "assignment"
    end

    return nil, nil
end

local function direct_call_first_argument(bufnr, node)
    local arguments = ts_utils.get_child_by_field_name(node, "arguments")
    if not arguments then
        return nil
    end

    for child in arguments:iter_children() do
        if child:named() then
            return direct_identifier_text(bufnr, child)
        end
    end

    return nil
end

local function delete_target(bufnr, node)
    local argument = ts_utils.get_child_by_field_name(node, "argument")
    if argument then
        return direct_identifier_text(bufnr, argument)
    end

    -- Keep compatibility with parser versions where delete's operand is a
    -- direct named child rather than an exposed "argument" field.
    for child in node:iter_children() do
        if child:named() then
            return direct_identifier_text(bufnr, child)
        end
    end

    return nil
end

local pointer_callable_scope_types = {
    function_definition = true,
    lambda_expression = true,
}

local function pointer_scope_id(node)
    local current = node

    while current do
        if pointer_callable_scope_types[current:type()] then
            local range = ts_utils.get_node_range_fields(current)
            return table.concat({
                "callable",
                tostring(current:type()),
                tostring(range.start_line or 0),
                tostring(range.start_column or 0),
                tostring(range.end_line or 0),
                tostring(range.end_column or 0),
            }, ":")
        end

        current = current:parent()
    end

    return "translation_unit"
end

local function pointer_lexical_scope_range(node)
    local current = node

    while current do
        local node_type = current:type()
        if node_type == "compound_statement"
            or pointer_callable_scope_types[node_type]
        then
            local range = ts_utils.get_node_range_fields(current)
            if range.start_line and range.end_line then
                return {
                    start_line = range.start_line,
                    start_column = range.start_column or 0,
                    end_line = range.end_line,
                    end_column = range.end_column or 0,
                }
            end
        end

        current = current:parent()
    end

    return nil
end

local function declaration_binding_scope(node)
    local current = node

    while current do
        if current:type() == "declaration" then
            local parent = current:parent()

            if parent and parent:type() == "for_statement" then
                local range = ts_utils.get_node_range_fields(parent)

                if range.start_line and range.end_line then
                    return {
                        start_line = range.start_line,
                        start_column = range.start_column or 0,
                        end_line = range.end_line,
                        end_column = range.end_column or 0,
                    }
                end
            end

            return pointer_lexical_scope_range(current)
        end

        local node_type = current:type()
        if node_type == "expression_statement"
            or node_type == "return_statement"
            or pointer_callable_scope_types[node_type]
        then
            return pointer_lexical_scope_range(node)
        end

        current = current:parent()
    end

    return pointer_lexical_scope_range(node)
end

local function position_before(
    left_line,
    left_column,
    right_line,
    right_column
)
    if left_line ~= right_line then
        return left_line < right_line
    end

    return (left_column or 0) < (right_column or 0)
end

local function binding_scope(record)
    return (record.metadata or {}).pointer_binding_scope
end

local function visible_predecessor(scoped_producers, name, fact, work, retain_expired)
    if work then work.predecessor_queries = work.predecessor_queries + 1 end
    return source_history.latest_visible(scoped_producers[name],
        fact.source_line, fact.source_column or 0, binding_scope, work, retain_expired)
end

local function declaration_has_direct_binding(
    bufnr,
    declaration,
    binding
)
    if not declaration
        or declaration:type() ~= "declaration"
        or not binding
    then
        return false
    end

    local function matches_declarator(node)
        if not node then
            return false
        end

        if node:type() == "init_declarator" then
            node = ts_utils.get_child_by_field_name(
                node,
                "declarator"
            )
        end

        return declarator_identifier_text(bufnr, node) == binding
    end

    local declarator =
        ts_utils.get_child_by_field_name(
            declaration,
            "declarator"
        )

    if matches_declarator(declarator) then
        return true
    end

    -- C/C++ declarations may expose initialized declarators as named children
    -- rather than through declaration.declarator. Inspect only declarator
    -- shapes; never treat identifiers in initializer expressions as bindings.
    for child in declaration:iter_children() do
        if child:named()
            and (
                child:type() == "init_declarator"
                or declarator_wrappers[child:type()]
                or child:type() == "identifier"
            )
            and matches_declarator(child)
        then
            return true
        end
    end

    return false
end

local function declarator_has_parameter_binding(
    bufnr,
    node,
    binding
)
    if not node or not binding then
        return false
    end

    if node:type() == "parameter_declaration" then
        local declarator =
            ts_utils.get_child_by_field_name(
                node,
                "declarator"
            )
        return declarator_identifier_text(
            bufnr,
            declarator
        ) == binding
    end

    for child in node:iter_children() do
        if child:named()
            and declarator_has_parameter_binding(
                bufnr,
                child,
                binding
            )
        then
            return true
        end
    end

    return false
end

local function function_parameter_scope(
    bufnr,
    function_node,
    binding
)
    if not function_node
        or function_node:type() ~= "function_definition"
        or not binding
    then
        return nil
    end

    local declarator =
        ts_utils.get_child_by_field_name(
            function_node,
            "declarator"
        )

    if not declarator
        or not declarator_has_parameter_binding(
            bufnr,
            declarator,
            binding
        )
    then
        return nil
    end

    local body =
        ts_utils.get_child_by_field_name(
            function_node,
            "body"
        )

    if body and body:type() == "compound_statement" then
        return pointer_lexical_scope_range(body)
    end

    return pointer_lexical_scope_range(function_node)
end

local function lambda_parameter_scope(
    bufnr,
    lambda_node,
    binding
)
    if not lambda_node
        or lambda_node:type() ~= "lambda_expression"
        or not binding
    then
        return nil
    end

    local declarator =
        ts_utils.get_child_by_field_name(
            lambda_node,
            "declarator"
        )

    if not declarator then
        -- Keep compatibility with parser versions that expose the lambda
        -- signature as a direct named declarator child rather than a field.
        for child in lambda_node:iter_children() do
            if child:named()
                and (
                    child:type() == "lambda_declarator"
                    or child:type() == "abstract_function_declarator"
                )
            then
                declarator = child
                break
            end
        end
    end

    if not declarator
        or not declarator_has_parameter_binding(
            bufnr,
            declarator,
            binding
        )
    then
        return nil
    end

    local body =
        ts_utils.get_child_by_field_name(
            lambda_node,
            "body"
        )

    if body and body:type() == "compound_statement" then
        return pointer_lexical_scope_range(body)
    end

    -- Do not search arbitrary lambda children for parameters: captures may
    -- contain nested expressions/lambdas and are not evidence for this binding.
    return nil
end

local function assignment_declaration_scope(
    bufnr,
    node,
    binding
)
    node = producer_value_root(node)
    local assignment = node and node:parent() or nil
    if not assignment
        or assignment:type() ~= "assignment_expression"
        or not binding
    then
        return nil
    end

    local assignment_range =
        ts_utils.get_node_range_fields(assignment)

    if not assignment_range.start_line then
        return nil
    end

    local current = assignment

    while current do
        local parent = current:parent()
        if not parent then
            return nil
        end

        if parent:type() == "compound_statement" then
            local latest_declaration = nil
            local latest_line = nil
            local latest_column = nil

            for child in parent:iter_children() do
                if child:named()
                    and child:type() == "declaration"
                then
                    local child_range =
                        ts_utils.get_node_range_fields(child)

                    if child_range.start_line
                        and position_before(
                            child_range.start_line,
                            child_range.start_column or 0,
                            assignment_range.start_line,
                            assignment_range.start_column or 0
                        )
                        and declaration_has_direct_binding(
                            bufnr,
                            child,
                            binding
                        )
                    then
                        if not latest_declaration
                            or position_before(
                                latest_line,
                                latest_column,
                                child_range.start_line,
                                child_range.start_column or 0
                            )
                        then
                            latest_declaration = child
                            latest_line = child_range.start_line
                            latest_column =
                                child_range.start_column or 0
                        end
                    end
                end
            end

            if latest_declaration then
                return pointer_lexical_scope_range(
                    latest_declaration
                )
            end
        end

        if parent:type() == "function_definition" then
            return function_parameter_scope(
                bufnr,
                parent,
                binding
            )
        end

        if parent:type() == "lambda_expression" then
            return lambda_parameter_scope(
                bufnr,
                parent,
                binding
            )
        end

        if pointer_callable_scope_types[parent:type()] then
            return nil
        end

        current = parent
    end

    return nil
end

local function make_fact(
    bufnr,
    node,
    name,
    kind,
    role,
    source,
    pointer_binding,
    pointer_target,
    pointer_binding_origin
)
    local range = ts_utils.get_node_range_fields(node)
    local line = range.start_line
    if not line then
        return nil
    end

    local expression = describe_expression(bufnr, node)
    return {
        id = table.concat({
            "source-memory", tostring(line), tostring(range.start_column or 0),
            tostring(node:type()), tostring(name),
        }, ":"),
        name = name,
        kind = kind,
        category = "heap",
        role = role,
        source = source,
        source_line = line,
        source_column = range.start_column,
        source_start_line = line,
        source_start_column = range.start_column,
        source_end_line = range.end_line,
        source_end_column = range.end_column,
        metadata = {
            observation = "source call/expression only",
            expression = expression,
            allocation_success = "unknown",
            ownership = "unknown",
            live_pointer = "unknown",
            leak_status = "not analyzed",
            pointer_binding = pointer_binding,
            pointer_target = pointer_target,
            pointer_scope_id = pointer_scope_id(node),
            pointer_binding_origin = pointer_binding_origin,
            pointer_binding_scope =
                pointer_binding
                    and (
                        (
                            pointer_binding_origin == "assignment"
                            and assignment_declaration_scope(
                                bufnr,
                                node,
                                pointer_binding
                            )
                        )
                        or (
                            pointer_binding_origin == "declaration"
                            and declaration_binding_scope(node)
                        )
                        or pointer_lexical_scope_range(node)
                    )
                    or nil,
        },
    }
end

local function inspect_node(bufnr, node, language)
    local node_type = node:type()

    if node_type == "call_expression" then
        local callee = ts_utils.get_child_by_field_name(node, "function")
        -- Only simple direct identifiers. Member, indirect, qualified and
        -- macro-expanded calls cannot be classified confidently at this stage.
        if not callee or callee:type() ~= "identifier" then
            return nil
        end

        local name = ts_utils.get_node_text(callee, bufnr)
        local signature = direct_calls[name]
        if not signature then
            return nil
        end

        local pointer_binding
        local pointer_binding_origin
        local pointer_target

        if name == "malloc" or name == "calloc" or name == "realloc" then
            pointer_binding, pointer_binding_origin =
                direct_pointer_binding(bufnr, node)
        end

        if name == "realloc" or name == "free" then
            pointer_target = direct_call_first_argument(bufnr, node)
        end

        return make_fact(
            bufnr,
            node,
            name,
            signature.kind,
            signature.role,
            language .. "_source_memory",
            pointer_binding,
            pointer_target,
            pointer_binding_origin
        )
    end

    if language == "cpp" then
        if node_type == "new_expression" then
            local pointer_binding, pointer_binding_origin =
                direct_pointer_binding(bufnr, node)

            return make_fact(
                bufnr,
                node,
                "new",
                "heap_allocation_site",
                "C++ new expression; construction, success and ownership not inferred",
                "cpp_source_memory",
                pointer_binding,
                nil,
                pointer_binding_origin
            )
        end
        if node_type == "delete_expression" then
            return make_fact(
                bufnr,
                node,
                "delete",
                "heap_release_site",
                "C++ delete expression; pointer ownership and destructor effects not inferred",
                "cpp_source_memory",
                nil,
                delete_target(bufnr, node),
                nil
            )
        end
    end

    return nil
end

-- Optional source_members is an all-source, same-buffer/configuration snapshot.
-- Enrichment is additive; the standalone collector retains its legacy facts.
-- Experimental opt-in, caller-owned discovery session. Source members must
-- be immutable for the lifetime of the session. The ordinary context path
-- remains unchanged until differential tests certify this boundary.
function M.new_discovery_session()
    return {}
end

function M.collect(bufnr, root_node, language, cursor_line, source_members, opts)
    local facts = {}
    -- Internal source-order entries include nonproducing binding barriers.
    -- They are not heap facts and must never be returned to HUD consumers.
    local entries = {}

    if not root_node or (language ~= "c" and language ~= "cpp") then
        return facts
    end

    local visible_line = tonumber(cursor_line)
    if not visible_line or visible_line < 1 then
        -- Caller has not established where discovery is allowed to stop.
        return facts
    end
    visible_line = math.floor(visible_line)
    -- Optional observational callbacks use the existing context profiler
    -- contract. No clocks, counters or fact metadata are required by callers.
    opts = type(opts) == "table" and opts or nil
    local prefix = opts and opts.profile_prefix or "context.source_memory.c_family"
    local begin_phase = opts and opts.profile_begin
    local end_phase = opts and opts.profile_end
    local counter = opts and opts.profile_counter
    -- Reference mode is for differential verification, never context policy.
    local retain_expired = opts and opts.retain_expired_predecessors == true
    local work = type(counter) == "function" and {
        nodes_visited = 0, entries = 0, facts = 0, barriers = 0,
        discovery_dispatches = 0, discovery_future_rejected = 0,
        identity_requests = 0, identity_resolved = 0,
        predecessor_queries = 0, predecessor_candidates = 0,
        predecessor_expired_pruned = 0,
        canonical_agreements = 0, canonical_conflicts = 0,
    } or nil
    -- Retain the exact root (and thus its tree), not bare node IDs that
    -- might be recycled. A changed source/evidence identity starts afresh.
    -- Backward calls use the ordinary collector without shrinking coverage.
    local session = opts and opts.discovery_session
    local frontier, tick
    if type(session) == "table" and type(bufnr) == "number" and bufnr > 0 then
        local ok
        ok, tick = pcall(vim.api.nvim_buf_get_changedtick, bufnr)
        if ok and type(tick) == "number" then
            local same = session.bufnr == bufnr and session.tick == tick
                and session.language == language and session.root == root_node
                and session.source_members == source_members
            local previous = same and session.snapshot or nil
            if not previous or visible_line >= previous.coverage then
                frontier = discovery_frontier.begin(previous, vim.deepcopy,
                    opts.copy_full_discovery_snapshot)
                if work then
                    work.discovery_subtree_hits = 0
                    work.discovery_nodes_reused = 0
                    work.discovery_entries_reused = 0
                    work.discovery_snapshot_entries = 0
                    work.discovery_snapshot_slots = 0
                    work.discovery_replay_record_copies = 0
                end
            end
        end
    end

    local function start(name)
        if type(begin_phase) == "function" then
            return begin_phase(prefix .. "." .. name)
        end
    end
    local function finish(name, started)
        if type(end_phase) == "function" then
            end_phase(prefix .. "." .. name, started)
        end
    end
    local phase = start("binding_index")
    local binding_index = type(source_members) == "table"
        and member_model.index_bindings(source_members) or nil
    finish("binding_index", phase)

    local function binding_id(name, node, declaration)
        if not binding_index or not name or not node then
            return nil
        end
        local range = ts_utils.get_node_range_fields(node)
        if work then work.identity_requests = work.identity_requests + 1 end
        local id = member_model.resolve_binding_at(binding_index, name,
            range.start_line, range.start_column, declaration and range or nil)
        if work and id then work.identity_resolved = work.identity_resolved + 1 end
        return id
    end

    local function attach_identity(fact, node)
        if not binding_index then
            return
        end
        local metadata = fact.metadata
        if metadata.pointer_binding then
            local parent = producer_value_root(node):parent()
            local declaration = metadata.pointer_binding_origin == "declaration"
            local position = declaration and parent
                or ts_utils.get_child_by_field_name(parent, "left")
            metadata.pointer_binding_member_id =
                binding_id(metadata.pointer_binding, position, declaration)
        end
        if metadata.pointer_target then
            local _, target
            if node:type() == "delete_expression" then
                _, target = delete_target(bufnr, node)
            else
                _, target = direct_call_first_argument(bufnr, node)
            end
            metadata.pointer_target_member_id = binding_id(metadata.pointer_target, target)
        end
    end

    local function append_entry(entry)
        entries[#entries + 1] = { record = entry, ordinal = #entries + 1 }
        if work then
            work.entries = work.entries + 1
            if entry.id then work.facts = work.facts + 1
            else work.barriers = work.barriers + 1 end
        end
        return #entries
    end

    local function append_barrier(node, binding, scope, origin, after, declaration_node)
        if not binding then
            return
        end
        local range = ts_utils.get_node_range_fields(node)
        local line = after and range.end_line or range.start_line
        local column = after and range.end_column or range.start_column
        if not line or line > visible_line then
            return
        end
        append_entry({
            source_line = line,
            source_column = column,
            metadata = {
                pointer_binding = binding,
                pointer_scope_id = pointer_scope_id(node),
                pointer_binding_origin = origin,
                pointer_binding_scope = scope,
                pointer_binding_member_id = binding_id(binding,
                    origin == "declaration" and declaration_node
                        or ts_utils.get_child_by_field_name(node, "left"),
                    origin == "declaration"),
            },
        })
    end

    -- Tree-sitter children are source ordered. Stop at the first future
    -- sibling on a valid tree; retain the exhaustive walk for malformed
    -- trees, standalone collection and differential reference runs.
    local stop_at_future = frontier and not opts.retain_future_dispatches
        and not root_node:has_error()
    local function visit(node, key, ancestor_complete)
        if work then work.discovery_dispatches = work.discovery_dispatches + 1 end
        local row = node:start()
        -- Tree-sitter rows are zero-based; an expression is discoverable on
        -- its first line, including when it extends across subsequent lines.
        if row + 1 > visible_line then
            if work then work.discovery_future_rejected = work.discovery_future_rejected + 1 end
            return nil, nil, true
        end

        local complete, first, logical_nodes = false, nil, 1
        if frontier then
            local _, _, end_row = node:range()
            -- Conservative: a half-open endpoint on the next line is not
            -- considered covered until that line is requested. Revisit
            -- spanning ancestors, including multiline assignment parents.
            complete = end_row + 1 <= visible_line
            first = #entries + 1
            local reused = complete and discovery_frontier.replay(frontier, key, append_entry)
            if reused then
                if work then
                    work.discovery_subtree_hits = work.discovery_subtree_hits + 1
                    work.discovery_nodes_reused = work.discovery_nodes_reused + reused.nodes
                    local count = reused.last - reused.first + 1
                    work.discovery_entries_reused = work.discovery_entries_reused + count
                    work.discovery_replay_record_copies = work.discovery_replay_record_copies + count
                end
                if not ancestor_complete then
                    discovery_frontier.remember(frontier, key, first, #entries,
                        reused.nodes, reused.result)
                end
                return reused.result, reused.nodes
            end
        end

        if work then work.nodes_visited = work.nodes_visited + 1 end
        local node_type = node:type()
        local parent = node:parent()
        if parent and parent:type() == "declaration" then
            local declarator = node
            if node_type == "init_declarator" then
                declarator = ts_utils.get_child_by_field_name(node, "declarator")
            elseif node_type ~= "identifier" and not declarator_wrappers[node_type] then
                declarator = nil
            end
            local binding = declarator_identifier_text(bufnr, declarator)
            if binding then
                append_barrier(declarator, binding, declaration_binding_scope(node),
                    "declaration", false, node)
            end
        end

        local fact = inspect_node(bufnr, node, language)
        if fact then
            attach_identity(fact, node)
            table.insert(facts, fact)
            append_entry(fact)
        end

        local direct_producer = false
        local grouped_fact
        local grouped_child = parenthesized_child(node)
        local right = direct_assignment(node)
            and ts_utils.get_child_by_field_name(node, "right") or nil
        local child_index = 0
        for child in node:iter_children() do
            local child_key
            if frontier then
                child_index = child_index + 1
                child_key = key .. "/" .. child_index
            end
            local child_fact, child_nodes, future = visit(child, child_key, ancestor_complete or complete)
            if future and stop_at_future then break end
            if frontier then logical_nodes = logical_nodes + (child_nodes or 0) end
            if child_fact then
                if same_node(child, grouped_child) then
                    grouped_fact = child_fact
                end
                if same_node(child, right)
                    and child_fact.metadata.pointer_binding_origin == "assignment"
                then
                    direct_producer = true
                end
            end
        end

        -- A direct write without a recognized producer blocks stale lineage.
        -- Insert after the RHS so its source observations can see prior evidence.
        -- A recognized direct producer already supplies the replacement entry.
        if node_type == "assignment_expression" and not direct_producer then
            local binding = direct_identifier_text(bufnr,
                ts_utils.get_child_by_field_name(node, "left"))
            local right = ts_utils.get_child_by_field_name(node, "right")
            if binding and right then
                append_barrier(node, binding,
                    assignment_declaration_scope(bufnr, right, binding)
                        or pointer_lexical_scope_range(node),
                    "assignment", true)
            end
        end
        -- Propagate only through a verified transparent wrapper. In particular
        -- an inner assignment does not become the outer assignment's producer.
        local result = fact or grouped_fact
        if frontier and complete and not ancestor_complete then
            -- Parents only consume presence and binding origin, never a
            -- reduced fact. Keep this separate from mutable reduction state.
            local propagation = result and {
                metadata = { pointer_binding_origin = result.metadata.pointer_binding_origin },
            } or nil
            discovery_frontier.remember(frontier, key, first, #entries,
                logical_nodes, propagation)
        end
        return result, logical_nodes
    end

    phase = start("discover")
    visit(root_node, "root", false)
    -- Snapshot the raw discovery order BEFORE sort/reduction can mutate it.
    local next_discovery
    if frontier then
        local snapshot_phase = start("discovery_snapshot")
        local copied, shared
        next_discovery, copied, shared = discovery_frontier.finish(frontier, visible_line, entries)
        finish("discovery_snapshot", snapshot_phase)
        if work then
            -- Entries is retained size; copies and shares partition the
            -- snapshot construction work, not Lua allocations/bytes.
            work.discovery_snapshot_entries = #next_discovery.entries
            work.discovery_snapshot_record_copies = copied
            work.discovery_snapshot_records_shared = shared
            for _ in pairs(next_discovery.slots) do
                work.discovery_snapshot_slots = work.discovery_snapshot_slots + 1
            end
        end
    end
    finish("discover", phase)
    phase = start("sort")
    table.sort(entries, function(a, b)
        local left, right = a.record, b.record
        if left.source_line ~= right.source_line then
            return left.source_line < right.source_line
        end
        if (left.source_column or 0) ~= (right.source_column or 0) then
            return (left.source_column or 0) < (right.source_column or 0)
        end
        return a.ordinal < b.ordinal
    end)
    finish("sort", phase)
    facts = {}
    phase = start("reduce")

    -- Record only direct source-order identity lineage. This intentionally
    -- does not model aliases, path execution, allocation success, liveness,
    -- ownership, release success or leaks.
    local direct_producers = {}

    for _, entry in ipairs(entries) do
        local fact = entry.record
        if fact.id then
            facts[#facts + 1] = fact
        end
        local metadata = fact.metadata or {}
        local pointer_scope = metadata.pointer_scope_id
            or "translation_unit"
        local scoped_producers = direct_producers[pointer_scope]

        if not scoped_producers then
            scoped_producers = {}
            direct_producers[pointer_scope] = scoped_producers
        end

        local pointer_target = metadata.pointer_target

        -- Resolve before publishing the current binding so same-name realloc
        -- forms can point backward rather than at the current fact itself.
        if pointer_target then
            local predecessor =
                visible_predecessor(
                    scoped_producers,
                    pointer_target,
                    fact,
                    work,
                    retain_expired
                )
            -- Explain the search outcome before canonical suppression.
            -- Preserve the historical source relationship even when canonical
            -- binding evidence is incomplete or disagrees.
            metadata.pointer_predecessor_status, metadata.pointer_predecessor_canonical_status =
                relation_evidence.classify(true,
                    predecessor and (predecessor.id and "observation" or "barrier"),
                    metadata.pointer_target_member_id,
                    predecessor and predecessor.metadata.pointer_binding_member_id)
            if predecessor and not predecessor.id then
                metadata.pointer_predecessor_barrier_origin = predecessor.metadata.pointer_binding_origin
                metadata.pointer_predecessor_barrier_line = predecessor.source_line
                metadata.pointer_predecessor_barrier_column = predecessor.source_column
            end
            if work and predecessor then
                local target_id = metadata.pointer_target_member_id
                local prior_id = predecessor.metadata.pointer_binding_member_id
                if target_id and target_id == prior_id then
                    work.canonical_agreements = work.canonical_agreements + 1
                elseif target_id ~= prior_id then
                    work.canonical_conflicts = work.canonical_conflicts + 1
                end
            end
            -- A missing or conflicting canonical identity on the nearest
            -- visible entry is negative evidence, not permission to guess an
            -- outer same-spelling binding (e.g. an unrepresented declaration).
            if predecessor and metadata.pointer_target_member_id
                ~= predecessor.metadata.pointer_binding_member_id
            then
                metadata.pointer_target_member_id = nil
            end
            -- A visible barrier stops the search; never skip it to an older
            -- same-spelling producer or publish a synthetic predecessor ID.
            if predecessor and predecessor.id then
                metadata.pointer_predecessor_id = predecessor.id
                metadata.pointer_predecessor_relation =
                    "direct_source_identity"
            end
        elseif fact.kind == "heap_release_site" or fact.kind == "heap_resize_site" then
            metadata.pointer_predecessor_status, metadata.pointer_predecessor_canonical_status =
                relation_evidence.classify(false)
        end

        local pointer_binding = metadata.pointer_binding
        if pointer_binding then
            -- Assignment-owned producers replace the currently visible
            -- binding rather than creating a new lexical declaration. Carry
            -- the nearest visible declaration/write scope, even when the
            -- previous entry is a nonproducing barrier rather than a fact.
            if metadata.pointer_binding_origin == "assignment" then
                local previous =
                    visible_predecessor(
                        scoped_producers,
                        pointer_binding,
                        fact,
                        work,
                        retain_expired
                    )
                if previous then
                    if work then
                        local binding_id = metadata.pointer_binding_member_id
                        local prior_id = previous.metadata.pointer_binding_member_id
                        if binding_id and binding_id == prior_id then
                            work.canonical_agreements = work.canonical_agreements + 1
                        elseif binding_id ~= prior_id then
                            work.canonical_conflicts = work.canonical_conflicts + 1
                        end
                    end
                    if metadata.pointer_binding_member_id
                        ~= previous.metadata.pointer_binding_member_id
                    then
                        metadata.pointer_binding_member_id = nil
                    end
                    metadata.pointer_binding_scope =
                        (previous.metadata or {}).pointer_binding_scope
                end
            end

            local producers = scoped_producers[pointer_binding]
            if not producers then
                producers = {}
                scoped_producers[pointer_binding] = producers
            end
            table.insert(producers, fact)
        end
    end

    finish("reduce", phase)
    if work then
        for name, value in pairs(work) do
            counter(prefix .. "." .. name, value)
        end
    end
    if next_discovery then
        session.bufnr, session.tick, session.language = bufnr, tick, language
        session.root, session.source_members = root_node, source_members
        session.snapshot = next_discovery
    end
    return facts
end

return M
