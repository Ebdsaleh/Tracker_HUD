-- Lua M1 source facts. Read Tree-sitter nodes; never execute analysed Lua.
-- All ranges are half-open: one-based lines, zero-based byte columns.
local keys = require("tracker_hud.adapters.lua.source_keys")
local M = {}
local function integer(x) return type(x) == "number" and x >= 0 and x % 1 == 0 end
function M.before(a, b)
    return a and b and (a[1] < b[1] or (a[1] == b[1] and a[2] < b[2])) or false
end
function M.at_or_before(a, b)
    return a and b and (M.before(a, b) or (a[1] == b[1] and a[2] == b[2])) or false
end
function M.contains(r, p)
    return r and p and M.at_or_before(r.first, p) and M.before(p, r.last) or false
end
function M.range(node)
    if not node then return nil end
    local ok, a, b, c, d = pcall(function() return node:range() end)
    if not ok or not integer(a) or not integer(b) or not integer(c) or not integer(d) then return nil end
    local r = { first = {a + 1, b}, last = {c + 1, d} }
    if M.before(r.last, r.first) then return nil end
    return r
end
function M.key(r)
    if not r then return "?" end
    return table.concat({r.first[1], r.first[2], r.last[1], r.last[2]}, ":")
end
local function kind(n) return n and n:type() or "missing" end
local function field(n, name)
    if not n then return nil end
    local ok, list = pcall(function() return n:field(name) end)
    return ok and type(list) == "table" and list[1] or nil
end
local function children(n)
    local out = {}
    if n then for i = 0, n:named_child_count() - 1 do out[#out + 1] = n:named_child(i) end end
    return out
end
local function token(n, name)
    if not n then return false end
    for c in n:iter_children() do if c:type() == name then return true end end
    return false
end
local function broken(n)
    if not n or kind(n) == "ERROR" then return true end
    local ok, missing = pcall(function() return n:missing() end)
    if ok and missing then return true end
    local good, errors = pcall(function() return n:has_error() end)
    return good and errors == true
end
local function list(n, wanted)
    if not n then return nil end
    if kind(n) == wanted then return n end
    for _, c in ipairs(children(n)) do
        local k = kind(c)
        if k == wanted then return c end
        if k ~= "function_definition" and k ~= "function_declaration" and k ~= "table_constructor" then
            local found = list(c, wanted)
            if found then return found end
        end
    end
end
local function names_in(n)
    local out = {}
    for _, child in ipairs(children(n)) do
        -- Attribute nodes (Lua 5.4 <const>/<close>) do not consume RHS slots.
        if kind(child) == "identifier" then out[#out + 1] = child end
    end
    return out
end

function M.build(root, read_text)
    assert(root and type(read_text) == "function", "Lua facts need a syntax root and text reader")
    local F = { scopes = {}, definitions = {}, events = {}, observations = {}, fields = {},
        tables = {}, barriers = {}, calls = {}, excluded = {}, incomplete = false, visited = 0 }
    local function text(n)
        local ok, s = pcall(read_text, n)
        return ok and type(s) == "string" and s or ""
    end
    local function scope(parent, r, tag, conditional, is_function)
        local s = { parent = parent, range = r, kind = tag, depth = parent and parent.depth + 1 or 0,
            conditional = conditional == true, id = tag .. ":" .. M.key(r) }
        s.fn = is_function and s.id or (parent and parent.fn or s.id)
        F.scopes[#F.scopes + 1] = s
        return s
    end
    F.root = scope(nil, M.range(root), "chunk", false, true)
    local function barrier(n, s, reason)
        F.barriers[#F.barriers + 1] = {range = M.range(n), scope = s, reason = reason}
        F.incomplete = F.incomplete or reason == "incomplete syntax"
    end
    local function observation(n, s, role, name, expression, stmt, name_range)
        local source = stmt or M.range(n)
        local o = {range = name_range or M.range(n), statement = source, scope = s,
            role = role, name = name, expression = expression,
            valid = not broken(n) and source ~= nil and M.before(source.first, source.last),
            node_type = kind(n)}
        o.position = o.statement and o.statement.first
        F.observations[#F.observations + 1] = o
        return o
    end
    local function define(o, activation)
        o.activation = activation
        o.uid = "binding:" .. o.scope.id .. ":" .. M.key(o.range) .. ":" .. o.name
        F.definitions[#F.definitions + 1] = o
    end
    local visit, expression, function_body
    local seen = {}
    local function seen_node(n)
        local id = kind(n) .. ":" .. M.key(M.range(n))
        if seen[id] then return true end
        seen[id] = true
        F.visited = F.visited + 1
        return false
    end
    expression = function(n, s)
        if not n then return {kind = "nil", text = "nil", valid = true, implicit = true} end
        local k, r = kind(n), M.range(n)
        local token_text = text(n)
        local e = {kind = k, node_type = k, text = token_text, range = r, scope = s,
            valid = not broken(n) and token_text ~= ""}
        if not e.valid or not r then e.kind = "unknown"; e.reason = "incomplete expression"; return e end
        if k == "identifier" then e.name = e.text
        elseif k == "parenthesized_expression" then
            local inner = expression(n:named_child(0), s)
            e.inner = inner; e.kind = "parenthesized_expression"; e.parenthesized = true
        elseif k == "table_constructor" then
            e.table_id = "table:" .. M.key(r)
            if not F.tables[e.table_id] then
                local t = {id = e.table_id, range = r, scope = s, entries = {}, dynamic = false}
                local implicit_index = 0
                local fields = {}
                for _, child in ipairs(children(n)) do
                    if kind(child) == "field" then fields[#fields + 1] = child end
                end
                F.tables[t.id] = t
                for child_index, child in ipairs(fields) do
                    if kind(child) == "field" then
                        local key_node = field(child, "name")
                        local val_node = field(child, "value")
                        if not val_node then
                            local cs = children(child); val_node = cs[#cs]
                        end
                        local key = keys.from_node(key_node, text, not token(child, "["))
                        local key_expression = key_node and not key and expression(key_node, s) or nil
                        local v = expression(val_node, s)
                        if not key_node then
                            implicit_index = implicit_index + 1
                            key = "n:" .. implicit_index
                            if child_index == #fields and (v.kind == "function_call" or v.kind == "vararg_expression") then
                                t.open_tail = implicit_index
                            end
                        end
                        local name = key_node and text(key_node) or nil
                        if name and (name:sub(1, 1) == '"' or name:sub(1, 1) == "'") then name = name:sub(2, -2) end
                        local o = observation(child, s, "field", name, v)
                        o.table_id, o.key = t.id, key
                        o.key_expression, o.implicit = key_expression, key_node == nil
                        t.entries[#t.entries + 1] = o; F.fields[#F.fields + 1] = o
                        if not key then t.dynamic = true end
                    end
                end
            end
        elseif k == "function_definition" then
            function_body(n, s)
        elseif k == "dot_index_expression" or k == "bracket_index_expression" or k == "method_index_expression" then
            local cs = children(n)
            local base = field(n, "table") or cs[1]
            local key_node = field(n, "field") or field(n, "method") or cs[2]
            e.base = expression(base, s)
            e.key = keys.from_node(key_node, text, k ~= "bracket_index_expression")
            if not e.key and key_node then e.key_expression = expression(key_node, s) end
        elseif k == "function_call" then
            F.calls[#F.calls + 1] = {range = r, scope = s}
            -- Visit syntax arguments for nested functions/tables, never call them.
            for _, child in ipairs(children(n)) do
                if kind(child) == "arguments" then
                    for _, arg in ipairs(children(child)) do expression(arg, s) end
                end
            end
        else
            -- Preserve syntax-only child evidence, without evaluating operators.
            for _, child in ipairs(children(n)) do
                expression(child, s)
            end
        end
        return e
    end
    function_body = function(n, parent)
        if seen_node(n) then return end
        local body = field(n, "body")
        local r = M.range(n)
        local s = scope(parent, r, "function", false, true)
        local params = field(n, "parameters") or list(n, "parameters")
        local start = M.range(body)
        if kind(field(n, "name")) == "method_index_expression" then
            local o = observation(n, s, "parameter", "self", {kind = "unknown", reason = "implicit method receiver"}, r, M.range(field(n, "name")))
            o.implicit = true; define(o, start and start.first)
        end
        for _, p in ipairs(children(params)) do
            if kind(p) == "identifier" then
                local o = observation(p, s, "parameter", text(p), {kind = "unknown", reason = "runtime parameter"})
                define(o, start and start.first)
            end
        end
        if body then visit(body, s, true) else barrier(n, s, "incomplete syntax") end
    end
    local function values_for(n, s)
        local values = children(list(n, "expression_list"))
        local result = {}
        for _, v in ipairs(values) do result[#result + 1] = expression(v, s) end
        return result
    end
    local function adjusted(values, i)
        if values[i] then return values[i] end
        local last = values[#values]
        if last and not last.parenthesized and (last.kind == "function_call" or last.kind == "vararg_expression") then
            return {kind = "unknown", reason = "multiple return values"}
        end
        return {kind = "nil", text = "nil", valid = true, implicit = true}
    end
    visit = function(n, s, reuse_block, conditional)
        if not n then return end
        local k, r = kind(n), M.range(n)
        if k == "ERROR" or not r then barrier(n, s, "incomplete syntax"); return end
        local ok_missing, is_missing = pcall(function() return n:missing() end)
        if ok_missing and is_missing then barrier(n, s, "incomplete syntax"); return end
        if k == "implicit_variable_declaration" or token(n, "global") then
            barrier(n, s, "unsupported declaration"); return
        elseif k == "variable_declaration" then
            local name_list = list(n, "variable_list")
            for _, child in ipairs(children(name_list)) do
                if kind(child) == "attribute" then
                    -- Attributes belong to a binding; they are not additional
                    -- names or RHS positions in Lua's declaration list.
                    F.excluded[#F.excluded + 1] = {role = "local", range = M.range(child)}
                end
            end
            local vals = values_for(n, s)
            for i, name in ipairs(names_in(list(n, "variable_list"))) do
                if kind(name) == "identifier" then
                    local o = observation(n, s, "local", text(name), adjusted(vals, i), r, M.range(name))
                    define(o, o.valid and r.last or nil)
                end
            end
            if broken(n) then barrier(n, s, "incomplete syntax") end
            return
        elseif k == "assignment_statement" then
            local vals = values_for(n, s)
            for i, target in ipairs(children(list(n, "variable_list"))) do
                local o = observation(n, s, "assignment", text(target), adjusted(vals, i), r, M.range(target))
                o.target = expression(target, s); F.events[#F.events + 1] = o
            end
            if broken(n) then barrier(n, s, "incomplete syntax") end
            return
        elseif k == "function_declaration" then
            local name = field(n, "name")
            if name then
                local o = observation(n, s, "function", text(name), {kind = "function_definition", text = text(name), valid = not broken(n)}, r, M.range(name))
                if token(n, "local") and kind(name) == "identifier" then
                    -- Lua local-function sugar activates the binding before its body.
                    o.recursive = true; define(o, o.valid and o.range and o.range.last or nil)
                else o.target = expression(name, s); F.events[#F.events + 1] = o end
            end
            function_body(n, s); return
        elseif k == "function_definition" then function_body(n, s); return
        elseif k == "table_constructor" or k == "function_call" then expression(n, s); return
        elseif k == "return_statement" then
            local vals = values_for(n, s)
            for i, e in ipairs(vals) do
                observation(n, s, "return_value", #vals == 1 and "return" or ("return #" .. i), e, r)
            end
            return
        elseif k == "repeat_statement" then
            local loop = scope(s, r, "repeat", true)
            for _, c in ipairs(children(n)) do
                if kind(c) == "block" then visit(c, loop, true) else expression(c, loop) end
            end
            return
        elseif k == "for_statement" then
            local loop = scope(s, r, "for", true)
            local body = field(n, "body")
            local clause = field(n, "clause")
            if not clause then
                for _, c in ipairs(children(n)) do
                    if kind(c) == "for_numeric_clause" or kind(c) == "for_generic_clause" then clause = c end
                    if kind(c) == "block" then body = c end
                end
            end
            local names = field(clause, "name") and {field(clause, "name")}
                or names_in(list(clause, "variable_list"))
            -- Loop bounds/iterator expressions are outside the new binding's
            -- lifetime. Capture their call/uncertainty effects in the parent.
            if kind(clause) == "for_numeric_clause" then
                for _, key in ipairs({"start", "end", "step"}) do
                    local value = field(clause, key); if value then expression(value, s) end
                end
            else values_for(clause, s) end
            for _, name in ipairs(names) do
                if kind(name) == "identifier" then
                    local o = observation(name, loop, "loop_variable", text(name), {kind = "unknown", reason = "runtime loop variable"})
                    local br = M.range(body); define(o, br and br.first)
                end
            end
            if body then visit(body, loop, true) else barrier(n, loop, "incomplete syntax") end
            return
        elseif k == "if_statement" or k == "elseif_statement" or k == "else_statement" or k == "while_statement" then
            for _, c in ipairs(children(n)) do
                if kind(c) == "block" then visit(c, s, false, true)
                elseif kind(c) == "elseif_statement" or kind(c) == "else_statement" then visit(c, s)
                else expression(c, s) end
            end
            return
        elseif k == "block" and not reuse_block then
            s = scope(s, r, "block", conditional)
        elseif k == "goto_statement" or k == "break_statement" then
            barrier(n, s, "control transfer"); return
        end
        for _, c in ipairs(children(n)) do visit(c, s) end
    end
    visit(root, F.root, true)
    return F
end
return M
