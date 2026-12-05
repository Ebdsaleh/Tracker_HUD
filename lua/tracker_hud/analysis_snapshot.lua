-- Versioned, renderer-independent Analysis Recorder snapshot contract.
-- Explicit invocation only. No editor, parser, filesystem or network calls.
-- Capture existing records faithfully; do not infer runtime state.
local M = {}

local MAX_SAFE_INTEGER = 9007199254740991
local limits = { max_nodes = 100000, max_string_bytes = 1048576, max_depth = 32 }

local function plain(value)
    return type(value) == "table" and getmetatable(value) == nil
end

local function integer(value, minimum)
    return type(value) == "number" and value >= minimum
        and value <= MAX_SAFE_INTEGER and value == math.floor(value)
end

local function nonempty(value)
    return type(value) == "string" and value ~= ""
end

local function require_valid(ok, reason)
    if not ok then error(reason, 0) end
end

-- No reliance on Lua's undefined length of a sparse list.
local function dense_length(value, limit)
    require_valid(plain(value), "expected plain list")
    local count, highest = 0, 0
    for key in pairs(value) do
        require_valid(integer(key, 1), "expected dense list")
        count = count + 1
        require_valid(count <= limit and key <= limit, "snapshot node limit exceeded")
        highest = math.max(highest, key)
    end
    require_valid(count == highest, "expected dense list")
    return count
end

local function resolve_limits(opts)
    local result = {}
    for key, maximum in pairs(limits) do
        local value = opts[key]
        if value == nil then value = maximum end
        require_valid(integer(value, 1) and value <= maximum, "invalid snapshot limit")
        result[key] = value
    end
    return result
end

-- Duplicate shared references into independent data, but reject cycles and
-- non-data objects. No partial/truncated snapshot is returned on failure.
local function copy_data(value, budget, active, depth)
    budget.nodes = budget.nodes + 1
    require_valid(budget.nodes <= budget.max_nodes, "snapshot node limit exceeded")
    require_valid(depth <= budget.max_depth, "snapshot depth limit exceeded")
    local kind = type(value)
    if kind == "string" then
        budget.bytes = budget.bytes + #value
        require_valid(budget.bytes <= budget.max_string_bytes, "snapshot string limit exceeded")
        return value
    elseif kind == "boolean" then
        return value
    elseif kind == "number" then
        require_valid(value == value and math.abs(value) <= MAX_SAFE_INTEGER,
            "unsupported snapshot number")
        return value
    end
    require_valid(plain(value), "unsupported snapshot value")
    require_valid(not active[value], "cyclic snapshot data")
    active[value] = true
    local result = {}
    local numeric, textual, highest = 0, 0, 0
    for key, item in pairs(value) do
        if type(key) == "string" then
            textual = textual + 1
            budget.bytes = budget.bytes + #key
            require_valid(budget.bytes <= budget.max_string_bytes, "snapshot string limit exceeded")
        else
            require_valid(integer(key, 1), "unsupported snapshot key")
            numeric = numeric + 1
            highest = math.max(highest, key)
        end
        require_valid(numeric == 0 or textual == 0, "mixed snapshot table")
        result[key] = copy_data(item, budget, active, depth + 1)
    end
    require_valid(numeric == highest, "sparse snapshot table")
    active[value] = nil
    return result
end

local function build(spec, opts)
    require_valid(plain(spec) and plain(opts), "invalid snapshot input")
    local budget = resolve_limits(opts)
    budget.nodes, budget.bytes = 0, 0
    local source, cursor = spec.source, spec.cursor
    require_valid(plain(source) and integer(source.buffer_id, 1)
        and integer(source.changedtick, 0) and nonempty(source.filetype)
        and nonempty(source.adapter), "invalid snapshot source")
    require_valid(plain(cursor) and integer(cursor.line, 1)
        and integer(cursor.byte_column, 0), "invalid snapshot cursor")
    require_valid(plain(spec.targets), "invalid snapshot targets")
    local sections, seen = {}, {}
    local section_count = dense_length(spec.sections, budget.max_nodes)
    -- Bound the combined list validation work before the recursive copy.
    local remaining = budget.max_nodes - section_count
    for i = 1, section_count do
        local section = spec.sections[i]
        require_valid(plain(section) and nonempty(section.id), "invalid snapshot section")
        require_valid(not seen[section.id], "duplicate snapshot section")
        seen[section.id] = true
        local count = dense_length(section.records, remaining)
        remaining = remaining - count
        for j = 1, count do
            -- Legacy warning strings remain strings, not fabricated facts.
            require_valid(plain(section.records[j]) or type(section.records[j]) == "string",
                "invalid snapshot record")
        end
        local entry = { id = section.id, records = section.records }
        if opts.include_rendered_text == true and section.rendered_lines ~= nil then
            local lines = dense_length(section.rendered_lines, remaining)
            remaining = remaining - lines
            for j = 1, lines do
                require_valid(type(section.rendered_lines[j]) == "string", "invalid rendered line")
            end
            entry.rendered_lines = section.rendered_lines
        end
        sections[i] = entry
    end
    return copy_data({
        schema = "tracker_hud.analysis_snapshot",
        schema_version = 1,
        position_encoding = "line_1_based_byte_column_0_based",
        source = {
            buffer_id = source.buffer_id, changedtick = source.changedtick,
            filetype = source.filetype, adapter = source.adapter,
        },
        cursor = { line = cursor.line, byte_column = cursor.byte_column },
        targets = spec.targets,
        sections = sections,
    }, budget, {}, 1)
end

-- Returns an isolated snapshot or nil, a fixed diagnostic reason.
-- The producer owns visibility and certainty; the recorder does not re-filter
-- Show All members, reinterpret fact IDs, or add missing evidence.
function M.new(spec, opts)
    if opts == nil then opts = {} end
    local ok, result = pcall(build, spec, opts)
    if not ok then return nil, result end
    return result
end

return M
