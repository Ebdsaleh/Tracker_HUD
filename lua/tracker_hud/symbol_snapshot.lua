-- Private ownership of prepared semantic records. No new Recorder v1 fields.
-- Compare source identity directly: renderers call has() repeatedly, so avoid
-- allocating a table and concatenated fingerprint string on every probe.
local M = {}
local states = setmetatable({}, {__mode = "k"})
function M.mark(member, reason)
    states[member] = {id = member.id, kind = member.kind, name = member.name,
        line = member.line, first = member.source_start_column,
        last_line = member.source_end_line, last_column = member.source_end_column,
        text = member.value_text, node_type = member.value_node_type, reason = reason}
    return member
end
function M.has(member)
    local s = states[member]
    return s ~= nil and s.id == member.id and s.kind == member.kind
        and s.name == member.name and s.line == member.line
        and s.first == member.source_start_column and s.last_line == member.source_end_line
        and s.last_column == member.source_end_column and s.text == member.value_text
        and s.node_type == member.value_node_type
end
function M.reason(member)
    local s = states[member]
    return M.has(member) and s.reason or nil
end
return M
