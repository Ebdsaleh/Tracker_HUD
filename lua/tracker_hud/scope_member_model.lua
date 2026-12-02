-- lua/tracker_hud/scope_member_model.lua
--
-- Scope Member record construction and labeling.
--
-- This module owns the data shape for Scope Members. It does not walk
-- Tree-sitter nodes and does not know about language adapters.

local core = require("tracker_hud.core")

local M = {}


local scope_depth_filter_by_member =
    setmetatable(
        {},
        { __mode = "k" }
    )


local member_kind_labels = {
    parameter = "param",
}


local function copy_structural_path(path)
    local result = {}

    for _, frame in ipairs(path or {}) do
        if core.is_table(frame) then
            table.insert(
                result,
                {
                    depth = frame.depth,
                    node_type = frame.node_type,
                    construct_kind =
                        frame.construct_kind,
                    language_term =
                        frame.language_term,
                    label = frame.label,

                    start_line =
                        frame.start_line,
                    start_column =
                        frame.start_column,
                    end_line =
                        frame.end_line,
                    end_column =
                        frame.end_column,
                }
            )
        end
    end

    return result
end


local function copy_lexical_path(path)
    local result = {}

    for _, frame in ipairs(path or {}) do
        if core.is_table(frame) then
            local range = frame.range

            table.insert(
                result,
                {
                    depth = frame.depth,
                    node_type = frame.node_type,
                    construct_kind =
                        frame.construct_kind,
                    language_term =
                        frame.language_term,
                    label = frame.label,
                    binding_parent =
                        frame.binding_parent
                        ~= false,

                    start_line =
                        range
                        and range.start_line
                        or frame.start_line,
                    start_column =
                        range
                        and range.start_column
                        or frame.start_column,
                    end_line =
                        range
                        and range.end_line
                        or frame.end_line,
                    end_column =
                        range
                        and range.end_column
                        or frame.end_column,
                }
            )
        end
    end

    return result
end

-- Immutable source binding evidence indexed by exact, case-sensitive name.
-- A consumer must supply records from the same configured source snapshot.
function M.index_bindings(members)
    local index = {}
    if type(members) ~= "table" then
        return index
    end
    for _, member in ipairs(members) do
        if type(member) == "table" and member.is_binding == true
            and core.is_non_empty_string(member.name)
            and core.is_non_empty_string(member.id)
            and member.owner_scope_redirected ~= true
            and not M.is_annotation_owned(member)
        then
            local bucket = index[member.name] or {}
            index[member.name] = bucket
            bucket[#bucket + 1] = member
        end
    end
    return index
end

local function before(line, column, other_line, other_column)
    return line < other_line or (line == other_line and column < other_column)
end

local function in_range(line, column, start_line, start_column, end_line, end_column)
    return type(start_line) == "number" and type(start_column) == "number"
        and type(end_line) == "number" and type(end_column) == "number"
        and not before(line, column, start_line, start_column)
        and before(line, column, end_line, end_column)
end

-- Structural visibility is shared by lookup and shadow provenance.
-- Line-only callers retain the established inclusive projection.
function M.binding_visible_at(member, line, column)
    if type(line) ~= "number" then
        return false
    end
    local visibility = member.visibility_source_range
    if visibility ~= nil and type(column) == "number" then
        return type(visibility) == "table"
            and in_range(line, column, visibility.start_line, visibility.start_column,
                visibility.end_line, visibility.end_column)
    end
    if member.visibility_start_line ~= nil or member.visibility_end_line ~= nil then
        return type(member.visibility_start_line) == "number"
            and type(member.visibility_end_line) == "number"
            and line >= member.visibility_start_line and line <= member.visibility_end_line
    end
    return visibility == nil
end

-- Resolve a declaration by exact source range, or a use by lexical
-- containment, explicit lifetime, and source order. Do not perform language
-- name lookup, type inference or invent a binding absent from the snapshot.
-- Equal-rank competing records are unresolved, independent of input order.
function M.resolve_binding_at(index, name, line, column, declaration)
    if type(index) ~= "table" or type(line) ~= "number" or type(column) ~= "number"
        or not core.is_non_empty_string(name)
    then
        return nil
    end
    local best, ambiguous
    for _, member in ipairs(index[name] or {}) do
        local start = member.source_start_line
        local col = member.source_start_column
        local depth = member.scope_depth
        local eligible = type(start) == "number" and type(col) == "number"
            and type(depth) == "number" and not before(line, column, start, col)
            and in_range(line, column, member.scope_start_line, member.scope_start_column,
                member.scope_end_line, member.scope_end_column)
        if eligible then
            eligible = M.binding_visible_at(member, line, column)
        end
        if eligible and declaration then
            eligible = start == declaration.start_line and col == declaration.start_column
                and member.source_end_line == declaration.end_line
                and member.source_end_column == declaration.end_column
        end
        if eligible then
            if not best or depth > best.scope_depth
                or (depth == best.scope_depth and before(best.source_start_line,
                    best.source_start_column, start, col))
            then
                best, ambiguous = member, false
            elseif depth == best.scope_depth and start == best.source_start_line
                and col == best.source_start_column and member ~= best
            then
                ambiguous = true
            end
        end
    end
    if best and not ambiguous then
        return best.id
    end
    return nil
end

function M.get_kind_label(kind)
    if not core.is_non_empty_string(kind) then
        return nil
    end

    return member_kind_labels[kind] or kind
end


function M.get_line(member)
    if not core.is_table(member) then
        return nil
    end

    return member.line
end


function M.scope_depth_filter_enabled(
    member
)
    return scope_depth_filter_by_member[
        member
    ] ~= false
end


function M.is_annotation_owned(
    member
)
    return core.is_table(member)
        and member.annotation_depth
            ~= nil
end


function M.build_label(member)
    if not core.is_table(member) then
        return ""
    end

    local label = member.name or ""
    local kind_label = M.get_kind_label(member.kind)

    if core.is_non_empty_string(kind_label) then
        label = "(" .. kind_label .. ") " .. label
    end

    if member.line then
        label = "[" .. tostring(member.line) .. "] " .. label
    end

    return label
end


local function build_member_id(
    member
)
    -- Positioned binding IDs use a separate, deterministic vocabulary.
    -- Do not assign collision suffixes based on discovery/filter order.
    -- Only adapter roles that explicitly distinguish positioned declarations
    -- opt in. Other roles may represent multiple source sites of one binding.
    if member.is_binding == true and member.binding_identity == "source_position"
        and type(member.source_start_column) == "number" then
        return table.concat({
            "member", "binding", "v2",
            tostring(member.scope_depth or 0),
            tostring(member.scope_start_line or ""),
            tostring(member.scope_start_column or ""),
            tostring(member.scope_end_line or ""),
            tostring(member.scope_end_column or ""),
            tostring(member.line or ""),
            tostring(member.source_start_column),
            tostring(member.source_end_line or ""),
            tostring(member.source_end_column or ""),
            tostring(member.kind or ""),
            tostring(member.name or ""),
        }, ":")
    end
    return table.concat({
        "member",
        tostring(
            member.scope_start_line
            or ""
        ),
        tostring(
            member.scope_end_line
            or ""
        ),
        tostring(
            member.line
            or ""
        ),
        tostring(
            member.kind
            or ""
        ),
        tostring(
            member.name
            or ""
        ),
    }, ":")
end


function M.set_owner_scope(
    member,
    scope_depth,
    scope_range
)
    if not core.is_table(member) then
        return false
    end

    member.scope_depth =
        scope_depth or 0

    member.scope_start_line =
        scope_range
        and scope_range.start_line
        or nil
    member.scope_start_column =
        scope_range
        and scope_range.start_column
        or nil
    member.scope_end_line =
        scope_range
        and scope_range.end_line
        or nil
    member.scope_end_column =
        scope_range
        and scope_range.end_column
        or nil

    member.id =
        build_member_id(member)

    -- Ownership changes performed after discovery (for example global/nonlocal
    -- redirects) refer to an existing binding rather than introducing a fresh
    -- binding in the source scope. Shadow provenance must not treat the
    -- redirected record as a new lexical declaration.
    member.owner_scope_redirected =
        true

    return true
end


function M.add(members, seen, name, kind, source_range, state, metadata)
    if not core.is_non_empty_string(name) then
        return
    end

    state = state or {}
    metadata = metadata or {}

    local opts = state.opts or {}
    local scope_depth = state.scope_depth or 0
    local scope_range = state.scope_range
    local structural_depth =
        state.structural_depth or 0
    local structural_range =
        state.structural_range
    local annotation_depth =
        state.member_annotation_depth
    local annotation_range =
        state.member_annotation_range

    local member_visibility_range =
        state.member_visibility_range
    local visibility_start_line =
        member_visibility_range
        and member_visibility_range
            .start_line
        or nil
    local visibility_end_line =
        member_visibility_range
        and member_visibility_range
            .end_line
        or nil

    -- Tree-sitter block ranges are half-open. A dedented suite may therefore
    -- end at column 0 of the following source line. Scope Member visibility is
    -- currently selected by line, so normalize that zero-column endpoint back
    -- to the final line that actually belongs to the member lifetime.
    if visibility_start_line
        and visibility_end_line
        and member_visibility_range
            .end_column == 0
        and visibility_end_line
            > visibility_start_line
    then
        visibility_end_line =
            visibility_end_line - 1
    end

    local line = nil
    local source_start_column = nil
    local source_end_line = nil
    local source_end_column = nil

    if core.is_table(source_range) then
        line = source_range.start_line
        source_start_column = source_range.start_column
        source_end_line = source_range.end_line
        source_end_column = source_range.end_column
    else
        line = source_range
    end

    if opts.start_line and line and line < opts.start_line then
        return
    end

    if opts.end_line and line and line > opts.end_line then
        return
    end

    if opts.cursor_line and line and line > opts.cursor_line then
        return
    end

    if opts.cursor_line
        and visibility_start_line
        and visibility_end_line
        and (
            opts.cursor_line
                < visibility_start_line
            or opts.cursor_line
                > visibility_end_line
        )
    then
        return
    end

    local seen_key = table.concat({
        tostring(line or ""),
        tostring(kind or ""),
        tostring(scope_depth or 0),
        name,
    }, "|")

    if state.member_is_binding == true and state.member_binding_identity == "source_position"
        and type(source_start_column) == "number" then
        seen_key = table.concat({
            "binding", tostring(line or ""), tostring(source_start_column),
            tostring(source_end_line or ""), tostring(source_end_column or ""),
            tostring(scope_depth), tostring(scope_range and scope_range.start_line or ""),
            tostring(scope_range and scope_range.start_column or ""),
            tostring(scope_range and scope_range.end_line or ""),
            tostring(scope_range and scope_range.end_column or ""),
            tostring(kind or ""), name,
        }, "|")
    end

    if seen[seen_key] then
        return
    end

    seen[seen_key] = true

    local member = {
        line = line,
        kind = kind,
        name = name,
        scope_depth = scope_depth or 0,

        scope_start_line = scope_range and scope_range.start_line,
        scope_start_column = scope_range and scope_range.start_column,
        scope_end_line = scope_range and scope_range.end_line,
        scope_end_column = scope_range and scope_range.end_column,

        lexical_path =
            copy_lexical_path(
                state.lexical_path
            ),
        is_binding =
            state.member_is_binding
            == true,
        binding_identity = state.member_is_binding == true
            and state.member_binding_identity or nil,

        structural_depth = structural_depth,
        structural_path =
            copy_structural_path(
                state.structural_path
            ),
        structural_scope_start_line =
            structural_range
            and structural_range.start_line,
        structural_scope_start_column =
            structural_range
            and structural_range.start_column,
        structural_scope_end_line =
            structural_range
            and structural_range.end_line,
        structural_scope_end_column =
            structural_range
            and structural_range.end_column,

        annotation_depth =
            annotation_depth,
        annotation_path =
            copy_structural_path(
                state.member_annotation_path
            ),
        annotation_scope_start_line =
            annotation_range
            and annotation_range.start_line,
        annotation_scope_start_column =
            annotation_range
            and annotation_range.start_column,
        annotation_scope_end_line =
            annotation_range
            and annotation_range.end_line,
        annotation_scope_end_column =
            annotation_range
            and annotation_range.end_column,

        visibility_start_line =
            visibility_start_line,
        visibility_end_line =
            visibility_end_line,
        -- Preserve the original half-open coordinates before line-only
        -- normalization, without retaining a mutable discovery-state alias.
        visibility_source_range =
            member_visibility_range and {
                start_line = member_visibility_range.start_line,
                start_column = member_visibility_range.start_column,
                end_line = member_visibility_range.end_line,
                end_column = member_visibility_range.end_column,
            } or nil,

        source_start_line = line,
        source_start_column = source_start_column,
        source_end_line = source_end_line,
        source_end_column = source_end_column,

        -- metadata
        value_text = metadata.value_text,
        value_node_type = metadata.value_node_type,
        value_start_line = metadata.value_start_line,
        value_end_line = metadata.value_end_line,
        value_start_column = metadata.value_start_column,
        value_end_column = metadata.value_end_column,
        value_kind = metadata.value_kind,
        type_label = metadata.type_label,
        source_node_type = metadata.source_node_type,
    }

    member.id =
        build_member_id(member)

    member.label = M.build_label(member)

    scope_depth_filter_by_member[
        member
    ] =
        state.scope_depth_filter
        ~= false

    table.insert(members, member)
end


return M
