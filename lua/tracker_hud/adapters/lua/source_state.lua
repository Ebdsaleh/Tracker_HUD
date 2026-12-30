-- Lua M1 lexical/source-time snapshot. The parser owns syntax; this module
-- resolves source evidence, not runtime execution. Inputs remain untouched.
local position = require("tracker_hud.adapters.lua.source_facts")
local prepared = require("tracker_hud.symbol_snapshot")
local keys = require("tracker_hud.adapters.lua.source_keys")
local M = {}
local function copy(t, seen)
    if type(t) ~= "table" then return t end
    seen = seen or {}; if seen[t] then return seen[t] end
    local out = {}; seen[t] = out
    for k, v in pairs(t) do
        local key = type(k) == "table" and copy(k, seen) or k
        out[key] = type(v) == "table" and copy(v, seen) or v
    end
    return out
end
-- Semantic values contain references to immutable observation objects. Copy
-- the value envelope, not those objects: identity is part of the evidence.
local function value_copy(v)
    local out = {}
    for k, x in pairs(v) do out[k] = k == "range" and copy(x) or x end
    return out
end
local function ancestor(a, b)
    while b do if a == b then return true end; b = b.parent end
    return false
end
local function unknown(reason, target)
    return {kind = "unknown", reason = reason or "unresolved source", target = target}
end
local literal = {number = "number", string = "string", ["nil"] = "nil", ["true"] = "boolean", ["false"] = "boolean"}
local function flat(s) return type(s) == "string" and s:gsub("\r\n", "\\n"):gsub("[\r\n]", "\\n") or nil end
local function raw_range(m)
    if type(m.line) ~= "number" or type(m.source_start_column) ~= "number"
        or type(m.source_end_line) ~= "number" or type(m.source_end_column) ~= "number" then return nil end
    return {first = {m.line, m.source_start_column}, last = {m.source_end_line, m.source_end_column}}
end
local function same_position(a, b)
    return a and b and a[1] == b[1] and a[2] == b[2]
end
local function match_score(o, m)
    if o.role ~= m.kind or o.name ~= m.name then return nil end
    local r = raw_range(m)
    if not r or not o.statement or not o.range then return nil end
    local a, b = position.key(r), position.key(o.range)
    if a == b then return 4 end
    if a == position.key(o.statement) then return 3 end
    if same_position(r.first, o.range.first) and same_position(r.last, o.statement.last) then return 2 end
    return nil
end

function M.new(facts, raw_members)
    assert(type(facts) == "table" and facts.root, "Lua snapshot needs complete source facts")
    local canonical_raw = {}
    for _, raw in ipairs(raw_members or {}) do
        local excluded = false
        for _, nonbinding in ipairs(facts.excluded or {}) do
            if raw.kind == nonbinding.role and nonbinding.range
                and raw.line == nonbinding.range.first[1]
                and raw.source_start_column == nonbinding.range.first[2] then
                excluded = true; break
            end
        end
        if not excluded then canonical_raw[#canonical_raw + 1] = raw end
    end
    local S = {facts = facts, records = {}, by_raw = {}, reasons = {}, raw = canonical_raw}
    local mapped, mapped_ambiguous, associated, definitions, events_by_name = {}, {}, {}, {}, {}
    for _, d in ipairs(facts.definitions) do
        local list = definitions[d.name] or {}; definitions[d.name] = list; list[#list + 1] = d
    end
    for _, e in ipairs(facts.events) do
        if e.target and e.target.kind == "identifier" then
            local list = events_by_name[e.target.name] or {}; events_by_name[e.target.name] = list; list[#list + 1] = e
        end
    end
    local observation_index = {}
    for _, o in ipairs(facts.observations) do
        if type(o.name) == "string" then
            local key = o.role .. "\0" .. o.name
            local bucket = observation_index[key] or {}; observation_index[key] = bucket
            bucket[#bucket + 1] = o
        end
    end
    -- Match exact occurrences, never nearest-line guesses or row-order suffixes.
    for _, m in ipairs(S.raw) do
        local best, score, ambiguous
        for _, o in ipairs(observation_index[tostring(m.kind) .. "\0" .. tostring(m.name)] or {}) do
            local n = match_score(o, m)
            if n and (not score or n > score) then best, score, ambiguous = o, n, false
            elseif n and n == score and o ~= best then ambiguous = true end
        end
        if best and not ambiguous then
            associated[m] = best
            if mapped_ambiguous[best] or (mapped[best] and mapped[best] ~= m) then
                mapped_ambiguous[best] = true; mapped[best] = nil
            else mapped[best] = m end
        end
    end
    local function binding(name, scope, at)
        if not at then return nil, "missing use position" end
        local current = scope
        while current do
            local best, blocked, tie
            for _, d in ipairs(definitions[name] or {}) do
                if d.scope == current then
                    local begins = d.range and d.range.first
                    if not begins then blocked = true
                    elseif position.at_or_before(begins, at) then
                        if not d.valid or not d.activation then blocked = true
                        elseif position.at_or_before(d.activation, at) then
                            if not best or position.before(best.range.first, begins) then best, tie = d, false
                            elseif same_position(best.range.first, begins) and best ~= d then tie = true end
                        end
                    end
                end
            end
            if blocked then return nil, "incomplete lexical binding" end
            if tie then return nil, "ambiguous lexical binding" end
            if best then return best end
            current = current.parent
        end
        return nil, "external/global binding"
    end
    local function identity(name, scope, at)
        local d, why = binding(name, scope, at)
        if d then return d.uid, d end
        if why == "external/global binding" then
            local env, env_reason = binding("_ENV", scope, at)
            if env then return "environment:" .. env.uid .. ":" .. name, nil end
            if env_reason ~= "external/global binding" then return nil, nil, env_reason end
            return "global:" .. name, nil
        end
        return nil, nil, why
    end
    local function conditional_between(from, to)
        while from and not ancestor(from, to) do
            if from.conditional then return true end
            from = from.parent
        end
        return false
    end
    local function barrier_between(scope, after, at, include_calls)
        for _, b in ipairs(facts.barriers) do
            if b.scope.fn == scope.fn and (not b.range
                or (position.at_or_before(after, b.range.first) and position.before(b.range.first, at))) then
                return b.reason
            end
        end
        if include_calls then
            for _, c in ipairs(facts.calls) do
                if c.scope.fn == scope.fn and c.range and position.at_or_before(after, c.range.first)
                    and position.at_or_before(c.range.last, at) then return "possible table mutation by call" end
            end
        end
    end
    local evaluate, named, table_field
    local active, memo = {}, {}
    local function observe(o, depth)
        if not o or not o.valid or not o.statement then return unknown("incomplete source occurrence") end
        if active[o] or depth > 64 then return unknown("cyclic/deep source association", o) end
        if memo[o] then return value_copy(memo[o]) end
        active[o] = true
        local value = evaluate(o.expression, o.scope, o.position, depth + 1)
        active[o] = nil
        memo[o] = value_copy(value)
        return value
    end
    named = function(name, scope, at, depth)
        local id, declaration, problem = identity(name, scope, at)
        if not id then return unknown(problem) end
        local best, tie = declaration, false
        local last = declaration and declaration.activation
        local uncertain = false
        for _, e in ipairs(events_by_name[name] or {}) do
            local eid = identity(name, e.scope, e.position)
            if eid == id and e.scope.fn == scope.fn and e.statement
                and position.at_or_before(e.statement.last, at) then
                if not last or position.before(last, e.statement.last) then
                    best, last, tie = e, e.statement.last, false
                    uncertain = not e.valid or conditional_between(e.scope, scope)
                elseif same_position(last, e.statement.last) and e ~= best then tie = true end
            end
        end
        if tie then return unknown("ambiguous simultaneous write") end
        if best == declaration and declaration and declaration.scope.fn ~= scope.fn then
            -- A preceding write in this function is usable source evidence;
            -- absent that, a captured binding has no frozen invocation value.
            return unknown("captured runtime value", declaration)
        end
        if not best or not last then return unknown("external/global value") end
        if uncertain then return unknown("conditional or incomplete write") end
        local obstruction = barrier_between(scope, last, at, false)
        if obstruction then return unknown(obstruction) end
        local can_change_at_call = not declaration
        if declaration then
            for _, e in ipairs(events_by_name[name] or {}) do
                if e.scope.fn ~= declaration.scope.fn then
                    local written = identity(name, e.scope, e.position)
                    if written == id then can_change_at_call = true; break end
                end
            end
        end
        if can_change_at_call then
            for _, c in ipairs(facts.calls) do
                if c.scope.fn == scope.fn and c.range
                    and position.at_or_before(last, c.range.first)
                    and position.at_or_before(c.range.last, at) then
                    return unknown("possible binding mutation by call")
                end
            end
        end
        if not declaration then
            -- _ENV/_G property writes may replace a global without a direct
            -- identifier assignment. Retain unknown rather than stale source
            -- certainty; neither environment aliases nor metatables execute.
            for _, e in ipairs(facts.events) do
                local t = e.target
                if t and t.base and t.base.kind == "identifier"
                    and (t.base.name == "_ENV" or t.base.name == "_G")
                    and e.scope.fn == scope.fn and e.statement
                    and position.at_or_before(last, e.statement.first)
                    and position.before(e.statement.first, at)
                    and (not t.key or t.key == "s:" .. name) then
                    return unknown("possible environment field mutation")
                end
            end
            for _, e in ipairs(events_by_name._ENV or {}) do
                if e.scope.fn == scope.fn and e.statement
                    and position.at_or_before(last, e.statement.first)
                    and position.before(e.statement.first, at) then
                    return unknown("environment rebinding")
                end
            end
        end
        local v = observe(best, depth + 1)
        v.target = best
        return v
    end
    -- Keys are evaluated from the same lexical source snapshot as values,
    -- at construction/write time, never at the later read's environment.
    local constructor_keys, write_keys = {}, {}
    local function source_key(holder, scope, at, depth, cache)
        if holder.key then return holder.key end
        if cache[holder] ~= nil then return cache[holder] or nil end
        local v = holder.key_expression and evaluate(holder.key_expression, scope, at, depth + 1)
        local key = v and keys.from_value(v.kind, v.text)
        cache[holder] = key or false
        return key
    end
    table_field = function(base, key, key_expression, scope, at, depth)
        if not key and key_expression then
            local v = evaluate(key_expression, scope, at, depth + 1)
            key = keys.from_value(v.kind, v.text)
        end
        if not key then return unknown("dynamic table key") end
        local owner = evaluate(base, scope, at, depth + 1)
        if not owner.table_id then return unknown("unknown table receiver") end
        local t = facts.tables[owner.table_id]
        if not t then return unknown("missing table provenance") end
        local candidate, last, ambiguous, conditional = nil, t.range.last, false, false
        for _, f in ipairs(t.entries) do
            local field_key = source_key(f, t.scope or f.scope, t.range.first, depth, constructor_keys)
            if not field_key then conditional = true end
            if field_key == key then
                if candidate then ambiguous = true end
                candidate = f
            end
        end
        -- A last unparenthesized call/vararg may contribute an unknown number
        -- of list entries; it cannot collide with preceding or string keys.
        if keys.in_open_tail(key, t.open_tail) then conditional = true end
        for _, e in ipairs(facts.events) do
            local target = e.target
            if target and (target.kind == "dot_index_expression" or target.kind == "bracket_index_expression"
                or target.kind == "method_index_expression")
                and e.scope.fn == scope.fn and e.statement
                and position.at_or_before(t.range.last, e.statement.first)
                and position.at_or_before(e.statement.last, at) then
                local receiver = evaluate(target.base, e.scope, e.position, depth + 1)
                local field_key = source_key(target, e.scope, e.position, depth, write_keys)
                -- An unknown receiver may alias this object. A proven distinct
                -- constructor does not. Do not keep stale certainty just
                -- because an alias relationship could not be resolved.
                local same = receiver.table_id == t.id
                local possible = same or receiver.kind == "unknown"
                if possible and (not field_key or field_key == key) then
                    if not last or position.before(last, e.statement.last) then
                        candidate, last, ambiguous = e, e.statement.last, false
                        conditional = not same or not field_key or not e.valid
                            or conditional_between(e.scope, scope)
                    elseif same_position(last, e.statement.last) and candidate ~= e then ambiguous = true end
                end
            end
        end
        if ambiguous then return unknown("ambiguous table write/constructor key") end
        if conditional then return unknown("conditional/dynamic table write or key") end
        local obstruction = barrier_between(scope, t.range.last, at, true)
        if obstruction then return unknown(obstruction) end
        if not candidate then return unknown("field not source-observed") end
        local v = observe(candidate, depth + 1)
        if candidate.implicit and not mapped[candidate] then
            -- The generic collector need not emit array-slot member rows.
            -- Keep source-derived values without inventing a jump/declaration.
            v.target, v.source_only = nil, true
        else v.target = candidate end
        return v
    end
    evaluate = function(e, scope, at, depth)
        if not e or e.valid == false or depth > 64 then return unknown("incomplete/deep expression") end
        if e.kind == "parenthesized_expression" then return evaluate(e.inner, scope, at, depth + 1) end
        if literal[e.kind] then return {kind = literal[e.kind], text = e.text or "nil"} end
        if e.kind == "identifier" then return named(e.name, scope, at, depth + 1) end
        if e.kind == "table_constructor" then
            return {kind = "table", text = "table", table_id = e.table_id, range = e.range}
        end
        if e.kind == "function_definition" then return {kind = "function", text = "function"} end
        if e.kind == "dot_index_expression" or e.kind == "bracket_index_expression"
            or e.kind == "method_index_expression" then
            return table_field(e.base, e.key, e.key_expression, scope, at, depth + 1)
        end
        return unknown(e.reason or "runtime/computed expression")
    end
    local function label(v, o)
        if v.kind == "unknown" then return flat(o and o.expression and o.expression.text) or "<unknown>" end
        if v.kind == "table" or v.kind == "function" then
            local r = o and o.expression and o.expression.range
            return r and (v.kind .. " [" .. r.first[1] .. " - " .. r.last[1] .. "]") or v.kind
        end
        local raw = o and o.expression and flat(o.expression.text)
        if (v.target or v.source_only) and raw then return raw .. " -> " .. (flat(v.text) or "<unknown>") end
        return flat(v.text) or "<unknown>"
    end
    local function decorate(raw, o)
        local m = copy(raw)
        m.resolved_symbol, m.symbol_state = nil, nil
        -- Value pairing is taken from the same AST snapshot, not potentially
        -- stale/enriched fields in the discovery cache (notably attributes).
        local expr = o and o.expression
        if expr and not expr.implicit then
            m.value_text = expr.text
            m.value_node_type = expr.node_type or (expr.kind ~= "unknown" and expr.kind or nil)
            if expr.range then
                m.value_start_line, m.value_start_column = expr.range.first[1], expr.range.first[2]
                m.value_end_line, m.value_end_column = expr.range.last[1], expr.range.last[2]
            end
        end
        local v = o and observe(o, 0) or unknown("unmatched syntax provenance")
        if v.target and not mapped[v.target] then v = unknown("unmatched binding provenance") end
        m.type_label = v.kind == "unknown" and "<unknown>" or v.kind
        m.value_kind = v.kind
        m.value_label = label(v, o)
        -- Unknown field initializers retain the historical conservative
        -- presentation: source text, unknown type, no borrowed value link.
        local target = not (o and o.role == "field" and v.kind == "unknown")
            and v.target and mapped[v.target]
        if target then
            local target_value = observe(v.target, 1)
            local te = v.target.expression or {}
            local tr = te.range
            m.resolved_symbol = {
                member_id = target.id, name = target.name, kind = target.kind, line = target.line,
                type_label = v.kind == "unknown" and "<unknown>" or v.kind,
                value_label = v.kind == "unknown" and "<unknown>" or label(target_value, v.target), value_kind = v.kind,
                value_text = te.text, value_start_line = tr and tr.first[1],
                value_end_line = tr and tr.last[1], value_start_column = tr and tr.first[2],
                value_end_column = tr and tr.last[2],
            }
        end
        m.symbol_state = {
            member_id = m.id, name = m.name, kind = m.kind, type_label = m.type_label,
            value_label = m.value_label, value_kind = m.value_kind, resolved_symbol = m.resolved_symbol,
            source_line = m.line, value_node_type = m.value_node_type,
            value_start_line = m.value_start_line, value_end_line = m.value_end_line,
            value_start_column = m.value_start_column, value_end_column = m.value_end_column,
        }
        S.reasons[m.id] = v.reason
        return prepared.mark(m, v.reason)
    end
    for _, raw in ipairs(S.raw) do
        local m = decorate(raw, associated[raw])
        S.records[#S.records + 1] = m; S.by_raw[raw] = m
    end
    function S:project(current)
        -- Fresh view records: no consumer can mutate the cached source snapshot.
        local all, view, clones = {}, {}, {}
        for i, raw in ipairs(self.raw) do
            local record = copy(self.records[i]); prepared.mark(record, self.reasons[record.id])
            all[#all + 1] = record; clones[raw] = record
        end
        for _, raw in ipairs(current or {}) do
            if clones[raw] then view[#view + 1] = clones[raw] end
        end
        return view, all
    end
    function S:lookup(name, scope, at)
        -- Public queries must not expose the memoized observation graph.
        return copy(named(name, scope or facts.root, at, 0))
    end
    return S
end
return M
