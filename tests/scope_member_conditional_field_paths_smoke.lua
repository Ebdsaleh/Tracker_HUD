-- Checkpoint 270: independently certify conditional field-path exclusions.
-- Real C grammar is a test vehicle, not a new production C language policy.
local source = {
    "int baseline;",
    "int *pointer_name;",
    "int **nested_name;",
    "int array_name[2 * 3];",
}
local names = { "baseline", "pointer_name", "nested_name", "array_name" }
local all = { 1, 2, 3, 4 }
local function path(fields, types, token, availability)
    return { fields = fields, node_types = types, anonymous_child_type = token,
        unless_available = availability }
end
local since = { language = "c", dimension = "edition", since = "middle" }
local explicit = { language = "c", dimension = "edition", values = { "legacy", "modern" } }
local function pointer(token, availability)
    return path({ "declarator" }, { "pointer_declarator" }, token, availability)
end
local function array(token, availability)
    return path({ "declarator" }, { "array_declarator" }, token, availability)
end
local nested = path({ "declarator", "declarator" }, { "pointer_declarator" }, "*", since)
local wrong_field = path({ "type" }, { "pointer_declarator" }, "*", since)
local wrong_type = path({ "declarator" }, { "identifier" }, "*", since)
local function recursive_path(fields, types, token, availability, containers, field)
    local spec = path(fields, types, token, availability)
    spec.recursive = { field = field or "declarator", container_node_types = containers }
    return spec
end
local function recursive_names(containers, availability, field, token)
    return recursive_path({ "declarator" }, { "identifier" }, token, availability, containers, field)
end
local pointers = { "pointer_declarator" }
local arrays = { "array_declarator" }
local both = { "pointer_declarator", "array_declarator" }
local function single_child(spec, types)
    spec.recursive.single_named_child_node_types = types
    return spec
end
local cases = {
    { label = "no exclusion", selected = "legacy", expected = all },
    { label = "legacy unconditional", selected = "modern", paths = { pointer() }, expected = { 1, 4 } },
    { label = "anonymous token only", selected = "modern", paths = { pointer("*") }, expected = { 1, 4 } },
    { label = "availability only unavailable", selected = "legacy", paths = { pointer(nil, since) }, expected = { 1, 4 } },
    { label = "availability only available", selected = "middle", paths = { pointer(nil, since) }, expected = all },
    { label = "exact token unavailable", selected = "legacy", paths = { pointer("*", since) }, expected = { 1, 4 } },
    { label = "exact token since boundary", selected = "middle", paths = { pointer("*", since) }, expected = all },
    { label = "exact token later target", selected = "modern", paths = { pointer("*", since) }, expected = all },
    { label = "wrong token", selected = "legacy", paths = { pointer("&", since) }, expected = all },
    { label = "named child is not anonymous", selected = "legacy", paths = { pointer("identifier", since) }, expected = all },
    { label = "descendant token is not direct", selected = "legacy", paths = { array("*", since) }, expected = all },
    { label = "direct array token", selected = "legacy", paths = { array("[", since) }, expected = { 1, 2, 3 } },
    { label = "wrong field", selected = "legacy", paths = { wrong_field }, expected = all },
    { label = "wrong terminal type", selected = "legacy", paths = { wrong_type }, expected = all },
    { label = "exact nested field path", selected = "legacy", paths = { nested }, expected = { 1, 2, 4 } },
    { label = "nested path available", selected = "modern", paths = { nested }, expected = all },
    { label = "missing selection", paths = { pointer("*", since) }, expected = { 1, 4 } },
    { label = "unsupported selection", selected = "unknown", paths = { pointer("*", since) }, expected = { 1, 4 } },
    { label = "explicit set first", selected = "legacy", paths = { pointer("*", explicit) }, expected = all },
    { label = "explicit set excluded", selected = "middle", paths = { pointer("*", explicit) }, expected = { 1, 4 } },
    { label = "explicit set last", selected = "modern", paths = { pointer("*", explicit) }, expected = all },
    { label = "later path matches", selected = "legacy", paths = { wrong_field, nested }, expected = { 1, 2, 4 } },
    { label = "overlapping paths", selected = "legacy", paths = { nested, pointer("*", since) }, expected = { 1, 4 } },
    { label = "conditional and unconditional union", selected = "modern",
        paths = { pointer("*", since), array("[") }, expected = { 1, 2, 3 } },
    { label = "recursive zero one two levels", selected = "legacy",
        paths = { recursive_names(pointers, since) }, expected = { 4 } },
    { label = "recursive boundary available", selected = "middle",
        paths = { recursive_names(pointers, since) }, expected = all },
    { label = "recursive alternate containers", selected = "legacy",
        paths = { recursive_names(both, since) }, expected = {} },
    { label = "recursive undeclared pointer container", selected = "legacy",
        paths = { recursive_names(arrays, since) }, expected = { 2, 3 } },
    { label = "recursive wrong continuation field", selected = "legacy",
        paths = { recursive_names(pointers, since, "type") }, expected = { 2, 3, 4 } },
    { label = "recursive wrong terminal token", selected = "legacy",
        paths = { recursive_names(both, since, nil, "*") }, expected = all },
    { label = "recursive exact anonymous terminal", selected = "legacy",
        paths = { recursive_path({ "declarator" }, { "array_declarator" }, "[", since, pointers) },
        expected = { 1, 2, 3 } },
    { label = "recursive descendant token rejected", selected = "legacy",
        paths = { recursive_path({ "declarator" }, { "array_declarator" }, "*", since, pointers) },
        expected = all },
    { label = "recursive missing selection", paths = { recursive_names(pointers, since) },
        expected = { 4 } },
    { label = "recursive legacy union", selected = "legacy",
        paths = { recursive_names(pointers, since), array("[") }, expected = {} },
    { label = "recursive fixed prefix preserved", selected = "legacy",
        paths = { recursive_path({ "declarator", "declarator" }, { "identifier" }, nil, since, pointers) },
        expected = { 1 } },
    { label = "recursive wrong initial field", selected = "legacy",
        paths = { recursive_path({ "type" }, { "identifier" }, nil, since, both) }, expected = all },
    { label = "single child recursive pointers", selected = "legacy",
        paths = { single_child(recursive_names(pointers, since), pointers) }, expected = { 4 } },
    { label = "single child exclusive mode", selected = "legacy",
        paths = { single_child(recursive_names(pointers, since, "type"), pointers) }, expected = { 4 } },
    { label = "single child multiple named children rejected", selected = "legacy",
        paths = { single_child(recursive_names(arrays, since), arrays) }, expected = { 2, 3, 4 } },
    { label = "single child mixed field and named modes", selected = "legacy",
        paths = { single_child(recursive_names(both, since), pointers) }, expected = {} },
    { label = "single child available terminal", selected = "middle",
        paths = { single_child(recursive_names(pointers, since), pointers) }, expected = all },
    { label = "single child zero named children rejected", selected = "legacy",
        paths = { single_child(recursive_path({ "declarator" }, { "pointer_declarator" },
            "*", since, { "identifier" }), { "identifier" }) }, expected = { 1, 4 } },
    { label = "single child exact anonymous terminal", selected = "legacy",
        paths = { single_child(recursive_names(pointers, since, nil, "*"), pointers) }, expected = all },
}

local function field(node, name, kind)
    local children = node:field(name)
    assert(#children == 1 and children[1]:type() == kind,
        "fixture field drift: " .. node:type() .. "." .. name .. " expected " .. kind)
    return children[1]
end
local function token_count(node, kind, named)
    local n = 0
    for child in node:iter_children() do
        if child:type() == kind and child:named() == named then n = n + 1 end
    end
    return n
end
local function inspect_grammar(root, buffer)
    local found = {}
    for node in root:iter_children() do
        if node:named() then
            local row = node:range()
            local line = row + 1
            assert(node:type() == "declaration" and names[line] and not found[line],
                "fixture declaration drift @" .. line)
            field(node, "type", "primitive_type")
            local terminal
            if line == 1 then
                terminal = field(node, "declarator", "identifier")
            elseif line == 2 or line == 3 then
                local outer = field(node, "declarator", "pointer_declarator")
                assert(token_count(outer, "*", false) == 1 and outer:named_child_count() == 1,
                    "outer anonymous pointer token/single named child drift")
                if line == 2 then
                    assert(token_count(outer, "identifier", true) == 1
                        and token_count(outer, "identifier", false) == 0, "named child control drift")
                    terminal = field(outer, "declarator", "identifier")
                else
                    local inner = field(outer, "declarator", "pointer_declarator")
                    assert(token_count(inner, "*", false) == 1 and inner:named_child_count() == 1,
                        "inner anonymous pointer token/single named child drift")
                    terminal = field(inner, "declarator", "identifier")
                end
            else
                local outer = field(node, "declarator", "array_declarator")
                local size = field(outer, "size", "binary_expression")
                assert(outer:named_child_count() == 2, "multi-child array control drift")
                assert(token_count(outer, "*", false) == 0 and token_count(size, "*", false) == 1
                    and token_count(outer, "[", false) == 1, "direct versus descendant token control drift")
                terminal = field(outer, "declarator", "identifier")
            end
            assert(vim.treesitter.get_node_text(terminal, buffer) == names[line],
                "fixture terminal name drift @" .. line)
            found[line] = true
        end
    end
    assert(vim.tbl_count(found) == #source, "fixture declaration count drift")
end

local function check(members, expected, opts, label, all_by_line)
    local wanted, found, ids = {}, {}, {}
    for _, line in ipairs(expected) do
        if (not opts.cursor_line or line <= opts.cursor_line)
            and (not opts.start_line or line >= opts.start_line)
            and (not opts.end_line or line <= opts.end_line) then wanted[line] = true end
    end
    for _, member in ipairs(members) do
        local line = member.line
        assert(wanted[line] and not found[line] and member.name == names[line]
            and member.kind == "symbol" and member.source_node_type == "declaration",
            label .. ": unexpected/duplicate member @" .. line)
        assert(member.is_binding == false and member.shadows_member_id == nil,
            label .. ": nonbinding observation drift")
        assert(type(member.id) == "string" and member.id ~= "" and not ids[member.id],
            label .. ": missing/duplicate source identity")
        if all_by_line then
            assert(vim.deep_equal(member, all_by_line[line]), label .. ": projection altered source record")
        end
        ids[member.id], found[line] = true, member
    end
    assert(vim.tbl_count(found) == vim.tbl_count(wanted), label .. ": missing expected members")
    return found
end

local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local registry = require("tracker_hud.adapters.registry")
    local schema = require("tracker_hud.adapters.scope_member_schema")
    local collector = require("tracker_hud.scope_members")
    local c = require("tracker_hud.adapters.c.init")
    local original, original_cases = vim.deepcopy(c), vim.deepcopy(cases)
    local buffer = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, source)
    vim.bo[buffer].filetype = "c"
    local tree = vim.treesitter.get_parser(buffer, "c"):parse()[1]
    assert(tree and not tree:root():has_error(), "fixture grammar ERROR")
    local root = tree:root()
    inspect_grammar(root, buffer)
    local projections = { {}, { start_line = 2, end_line = 4, cursor_line = 3 },
        { start_line = 3, end_line = 4 }, { start_line = 4, end_line = 4, cursor_line = 3 } }
    for cursor = 1, #source do projections[#projections + 1] = { cursor_line = cursor } end
    local revision = vim.api.nvim_buf_get_changedtick(buffer)
    for _, case in ipairs(cases) do
        local adapter = vim.deepcopy(c)
        adapter.target_dimensions = {
            edition = { default = "legacy", supported = { "legacy", "middle", "modern" } },
        }
        adapter.active_targets.edition = "legacy"
        local options = case.paths and { exclusions = { field_paths = vim.deepcopy(case.paths) } } or {}
        local name = { field = "declarator", recursive = {
            field = "declarator", terminal_node_types = { "identifier" },
            container_node_types = { "pointer_declarator", "array_declarator" },
        } }
        local before = vim.deepcopy(options)
        local named = schema.named("declaration", name, "symbol", options)
        local explicit_rule = vim.deepcopy(options)
        explicit_rule.fields = { name = vim.deepcopy(name) }
        assert(vim.deep_equal(named, schema.rule("declaration", "symbol", explicit_rule)),
            case.label .. ": named/rule expansion drift")
        adapter.scope_members = { symbols = { named } }
        registry.clear()
        local registered, err = registry.register(adapter)
        assert(registered, case.label .. ": synthetic adapter contract " .. tostring(err))
        -- Exercise resolved runtime coordinates, not the inherited C configuration closure.
        adapter.active_targets.edition = case.selected
        local snapshot = vim.deepcopy(adapter)
        local discovery = collector.discover(buffer, root, adapter)
        local complete = collector.select(discovery, {})
        local all_by_line = check(complete, case.expected, {}, case.label .. " all")
        local saved = vim.deepcopy(discovery)
        for _, opts in ipairs(projections) do
            local shared = collector.select(discovery, opts)
            local direct = collector.collect(buffer, root, adapter, opts)
            check(shared, case.expected, opts, case.label .. " shared", all_by_line)
            check(direct, case.expected, opts, case.label .. " direct", all_by_line)
            assert(vim.deep_equal(shared, direct), case.label .. ": direct/shared record drift")
        end
        assert(vim.deep_equal(discovery, saved)
            and vim.deep_equal(collector.select(discovery, {}), complete),
            case.label .. ": discovery mutated")
        assert(vim.deep_equal(adapter, snapshot) and vim.deep_equal(options, before),
            case.label .. ": adapter declaration mutated")
        assert(vim.api.nvim_buf_get_changedtick(buffer) == revision, "source revision drift")
        print("PASS conditional field paths: " .. case.label)
    end
    assert(vim.deep_equal(c, original) and vim.deep_equal(cases, original_cases),
        "test-local rules mutated production C or fixture declarations")
    vim.api.nvim_buf_delete(buffer, { force = true })
    print("PASS exact anonymous tokens, ordered field paths, target availability and legacy exclusions")
    print("PASS Tracker_HUD shared conditional field path exclusions smoke")
end

local ok, err = pcall(run)
if not ok then
    local diagnostic = "FAIL shared conditional field path exclusions smoke: " .. tostring(err)
    io.stderr:write(diagnostic .. "\n")
    io.stderr:flush()
    vim.api.nvim_err_writeln(diagnostic)
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
