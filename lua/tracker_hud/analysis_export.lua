-- Explicit local JSON export of version-1 Analysis Recorder snapshots.
-- Never hook refreshes, choose a destination, overwrite, append or upload.
local M = {}
local snapshot = require("tracker_hud.analysis_snapshot")
local MAX_BYTES = 8 * 1024 * 1024
local function check(ok, reason)
    if not ok then error(reason, 0) end
end
local function plain(value)
    return type(value) == "table" and getmetatable(value) == nil
end
local function keys_only(value, allowed)
    check(plain(value), "invalid export snapshot shape")
    for key in pairs(value) do
        check(allowed[key] == true, "unexpected export snapshot field")
    end
end

-- Revalidate mutable caller-owned snapshots before touching the filesystem.
-- The constructor is the authority for data types, density and logical bounds.
local function validated(value)
    keys_only(value, {schema=true,schema_version=true,position_encoding=true,
        source=true,cursor=true,targets=true,sections=true})
    check(value.schema == "tracker_hud.analysis_snapshot" and value.schema_version == 1
        and value.position_encoding == "line_1_based_byte_column_0_based",
        "unsupported export snapshot schema")
    keys_only(value.source, {buffer_id=true,changedtick=true,filetype=true,adapter=true})
    keys_only(value.cursor, {line=true,byte_column=true})
    local copy, reason = snapshot.new(value, {include_rendered_text=true})
    check(copy ~= nil, reason)
    for _, section in ipairs(value.sections) do
        keys_only(section, {id=true,records=true,rendered_lines=true})
    end
    return copy
end

-- Lua strings may contain arbitrary bytes. JSON text must be valid UTF-8.
-- Reject invalid byte sequences, including overlong forms and surrogates.
local function cont(x)
    return x and x >= 128 and x <= 191
end

local function valid_utf8(s)
    local i, n = 1, #s
    while i <= n do
        local a, b, c, d = s:byte(i, i+3)
        if a <= 127 then i = i+1
        elseif a >= 194 and a <= 223 and cont(b) then i = i+2
        elseif a >= 224 and a <= 239 and cont(b) and cont(c)
            and (a ~= 224 or b >= 160) and (a ~= 237 or b <= 159)
        then i = i+3
        elseif a >= 240 and a <= 244 and cont(b) and cont(c) and cont(d)
            and (a ~= 240 or b >= 144) and (a ~= 244 or b <= 143)
        then i = i+4
        else return false end
    end
    return true
end

local function encode(value, opts)
    check(plain(opts), "invalid export options")
    local limit = opts.max_output_bytes
    if limit == nil then limit = MAX_BYTES end
    check(type(limit) == "number" and limit >= 1 and limit <= MAX_BYTES
        and limit == math.floor(limit), "invalid export byte limit")
    local data = validated(value)
    local parts, bytes = {}, 0
    local function emit(s)
        bytes = bytes + #s
        check(bytes <= limit, "export byte limit exceeded")
        parts[#parts+1] = s
    end
    local function quote(s)
        check(valid_utf8(s), "invalid export UTF-8")
        return vim.json.encode(s)
    end
    local write
    write = function(v, shape)
        local kind = type(v)
        if kind == "string" then emit(quote(v))
        elseif kind == "boolean" then emit(v and "true" or "false")
        elseif kind == "number" then
            -- 17 significant digits suffice to round-trip an IEEE double.
            -- Preserve exact safe integers; normalize locale decimal comma.
            local text = v == math.floor(v) and string.format("%.0f", v)
                or string.format("%.17g", v):gsub(",", ".")
            emit(text)
        else
            -- Known schema lists are always arrays; other empty plain tables
            -- are objects. Never guess at a nested empty table's intent.
            local first = next(v)
            local array = shape == "sections" or shape == "records"
                or shape == "rendered_lines" or type(first) == "number"
            if array then
                emit("[")
                for i, item in ipairs(v) do
                    if i > 1 then emit(",") end
                    write(item, shape == "sections" and "section" or nil)
                end
                emit("]")
            else
                emit("{")
                local keys = {}
                for key in pairs(v) do keys[#keys+1] = key end
                table.sort(keys)
                for i, key in ipairs(keys) do
                    if i > 1 then emit(",") end
                    emit(quote(key))
                    emit(":")
                    local child
                    if shape == "root" and key == "sections" then child = "sections"
                    elseif shape == "section" and (key == "records" or key == "rendered_lines")
                    then child = key end
                    write(v[key], child)
                end
                emit("}")
            end
        end
    end
    write(data, "root")
    emit("\n")
    return table.concat(parts)
end

function M.encode(value, opts)
    if opts == nil then opts = {} end
    local ok, result = pcall(encode, value, opts)
    if not ok then return nil, result end
    return result
end

local function valid_path(path)
    if type(path) ~= "string" or path == "" or #path > 4096
        or path:find("[%z\1-\31]") or path:find("^%s*$")
        or path:match("^[/\\][/\\]") or path:match("[/\\]$")
    then return false end
    -- Reject URI, device/UNC spellings and alternate data streams.
    -- Allow an ordinary Windows drive prefix, not arbitrary colons.
    local rest = path:gsub("^%a:[/\\]", "", 1)
    if rest:find(":", 1, true) then return false end
    -- Reject Windows reserved device names and normalization aliases even
    -- on other hosts, keeping exported filenames portable.
    for component in rest:gmatch("[^/\\]+") do
        if component ~= "." and component ~= ".." then
            if component:find("[%. ]$") then return false end
            local stem = component:match("^[^.]+") or ""
            stem = stem:gsub(" +$", ""):upper()
            if stem == "CON" or stem == "PRN" or stem == "AUX" or stem == "NUL"
                or stem == "CONIN$" or stem == "CONOUT$"
                or stem:match("^COM[1-9]$") or stem:match("^LPT[1-9]$")
                or stem == "COM¹" or stem == "COM²" or stem == "COM³"
                or stem == "LPT¹" or stem == "LPT²" or stem == "LPT³"
            then return false end
        end
    end
    return true
end

-- Encode completely before opening. Exclusive create protects existing files.
-- A failed write/flush/close attempts removal of only the newly created file.
-- This is not crash-atomic publication; an interrupted process may leave a file.
function M.write(value, path, opts)
    if not valid_path(path) then return nil, "invalid export path" end
    local payload, reason = M.encode(value, opts)
    if not payload then return nil, reason end
    local uv = vim.uv or vim.loop
    local opened, fd = pcall(uv.fs_open, path, "wx", 384)
    if not opened or not fd then return nil, "export exclusive create failed" end
    local ok, result = pcall(function()
        local written = uv.fs_write(fd, payload, 0)
        check(written == #payload, "export write failed")
        check(uv.fs_fsync(fd), "export flush failed")
        return {bytes=written}
    end)
    local closed, close_result = pcall(uv.fs_close, fd)
    if not ok or not closed or not close_result then
        local removed, removed_result = pcall(uv.fs_unlink, path)
        if not removed or not removed_result then
            return nil, "export failed; partial file cleanup failed"
        end
        return nil, ok and "export close failed" or result
    end
    return result
end

-- One explicit capture followed by export; no second context/model build.
function M.capture_current(path, config, opts)
    if not valid_path(path) then return nil, "invalid export path" end
    local value, reason = require("tracker_hud.analysis_capture").capture_current(config, opts)
    if not value then return nil, reason end
    return M.write(value, path, opts)
end

return M
