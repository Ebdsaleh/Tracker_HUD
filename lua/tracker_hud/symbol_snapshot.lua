-- Private ownership of prepared semantic records. No new Recorder v1 fields.
local M = {}
local states = setmetatable({}, {__mode = "k"})
local function fingerprint(m)
    return table.concat({tostring(m.id), tostring(m.kind), tostring(m.name), tostring(m.line),
        tostring(m.source_start_column), tostring(m.source_end_line), tostring(m.source_end_column),
        tostring(m.value_text), tostring(m.value_node_type)}, "\0")
end
function M.mark(member, reason)
    states[member] = {fingerprint = fingerprint(member), reason = reason}
    return member
end
function M.has(member)
    local s = states[member]
    return s ~= nil and s.fingerprint == fingerprint(member)
end
function M.reason(member)
    local s = states[member]
    return M.has(member) and s.reason or nil
end
return M
