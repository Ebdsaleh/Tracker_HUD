-- Shared internal local-file sink. Callers own schema validation.
local M = {}
local function check(ok, reason)
    if not ok then error(reason, 0) end
end

function M.valid_path(path)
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

-- Internal sink for already validated, bounded encoder output only.
-- Not a public arbitrary-document export interface.
-- Exclusive create protects existing files; not crash-atomic.
function M.write(path, payload)
    if not M.valid_path(path) then return nil, "invalid export path" end
    if type(payload) ~= "string" or #payload == 0 or #payload > 64 * 1024 * 1024 then
        return nil, "invalid export payload size"
    end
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

return M
