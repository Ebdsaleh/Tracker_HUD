-- Internal synchronous line/word-range recorder. Not a user command.
-- Optional cooperative event processing and explicit local publication; no user command.
local M = {}
local registry = require("tracker_hud.adapters.registry")
local sessions = require("tracker_hud.analysis_session")
local capture = require("tracker_hud.analysis_capture")

local function check(ok, reason)
    if not ok then error(reason, 0) end
end

local function plain(value)
    return type(value) == "table" and getmetatable(value) == nil
end

local function integer(value, low, high)
    return type(value) == "number" and value >= low and value <= high
        and value == math.floor(value)
end

local function acquire()
    local win = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_win_get_buf(win)
    check(vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf)
        and vim.bo[buf].buftype == "" and not vim.b[buf].tracker_hud_panel,
        "range requires a source buffer")
    local ft = vim.bo[buf].filetype
    local adapter = registry.get_adapter(ft)
    check(adapter and type(adapter.name) == "string" and adapter.name ~= "",
        "range adapter unavailable")
    return {
        win=win, buf=buf, tick=vim.api.nvim_buf_get_changedtick(buf),
        filetype=ft, adapter=adapter, adapter_name=adapter.name,
        view=vim.fn.winsaveview(), cursor=vim.api.nvim_win_get_cursor(win),
        line_count=vim.api.nvim_buf_line_count(buf),
    }
end

local function same_source(s)
    return vim.api.nvim_win_is_valid(s.win)
        and vim.api.nvim_get_current_win() == s.win
        and vim.api.nvim_win_get_buf(s.win) == s.buf
        and vim.api.nvim_buf_is_valid(s.buf)
        and vim.api.nvim_buf_is_loaded(s.buf)
        and vim.api.nvim_buf_get_changedtick(s.buf) == s.tick
        and vim.bo[s.buf].filetype == s.filetype
        and vim.bo[s.buf].buftype == ""
        and not vim.b[s.buf].tracker_hud_panel
        and registry.get_adapter(s.filetype) == s.adapter
        and s.adapter.name == s.adapter_name
end

local function at(s, pos)
    if not same_source(s) then return false end
    local p = vim.api.nvim_win_get_cursor(s.win)
    return p[1] == pos[1] and p[2] == pos[2]
end

local function before(a,b)
    return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2])
end

local function restore(s)
    -- Never steal focus or apply a historical view to an edited/replaced
    -- source. Report that restoration was unsafe instead of claiming success.
    check(same_source(s), "range source changed; restoration unsafe")
    vim.fn.winrestview(s.view)
    check(same_source(s)
        and vim.deep_equal(vim.api.nvim_win_get_cursor(s.win),s.cursor)
        and vim.deep_equal(vim.fn.winsaveview(),s.view),
        "range view restoration failed")
end

local active = false
local cancel_requested = false
local refresh_source
local parked = false
local cancelled_marker = {}

-- A request is scoped to the active traversal, never to a future session.
function M.cancel()
    if not active then return false end
    cancel_requested = true
    return true
end

local function original_view(s)
    return at(s,s.cursor) and vim.deep_equal(vim.fn.winsaveview(),s.view)
end

-- Only automatic refreshes for the recorder-owned, unchanged source are
-- suppressed. Genuine edits/navigation while parked retain the normal path.
function M.suppress_refresh()
    if not active or not refresh_source or not same_source(refresh_source) then
        return false
    end
    return not parked or original_view(refresh_source)
end

local function check_cancel()
    if cancel_requested then error(cancelled_marker,0) end
end

local function run(first, last, config, opts, words, path)
    local cwd = path and vim.fn.getcwd()
    check(plain(config) and plain(opts), "invalid range options")
    local allowed = {max_samples=true,max_output_bytes=true,
        include_rendered_text=true,panel_width=true,inspect_mode=true,cooperate=true}
    if words then allowed.motion = true end
    for key in pairs(opts) do check(allowed[key], "unknown range option") end
    local motion = "lines"
    if words then
        motion = opts.motion
        if motion == nil then motion = "w" end
        check(motion == "w" or motion == "W","invalid word motion")
    end
    check(opts.cooperate == nil or type(opts.cooperate) == "boolean",
        "invalid range cooperative option")
    local cooperate = opts.cooperate == true
    local width = opts.panel_width
    check(width == nil or integer(width,1,1000), "invalid range panel width")
    check(opts.include_rendered_text == nil
        or type(opts.include_rendered_text) == "boolean","invalid range text option")
    check(opts.inspect_mode == nil or type(opts.inspect_mode) == "string",
        "invalid range Inspect option")
    local source = acquire()
    check(integer(first,1,source.line_count)
        and integer(last,first,source.line_count),"invalid line range")
    local session, reason = sessions.new({
        max_samples=opts.max_samples,max_output_bytes=opts.max_output_bytes,
    })
    check(session, reason)
    local capture_opts = {
        include_scope=true,include_low_level=true,
        include_rendered_text=opts.include_rendered_text==true,
        panel_width=width,inspect_mode=opts.inspect_mode,
    }
    local keyword = words and vim.bo[source.buf].iskeyword
    local function check_motion()
        check(same_source(source),"range source changed")
        if words then
            check(vim.bo[source.buf].iskeyword==keyword,"word motion iskeyword changed")
        end
    end
    local function capacity()
        local available, capacity_reason = session.check_capacity()
        check(available,capacity_reason)
    end
    local function sample(pos)
        check_motion()
        check(at(source,pos),"range cursor mismatch")
        local value, capture_reason = capture.capture_current(config,capture_opts)
        check(value,capture_reason)
        check_motion()
        check(at(source,pos),"range source or cursor changed")
        check(value.source.buffer_id==source.buf
            and value.source.changedtick==source.tick
            and value.source.filetype==source.filetype
            and value.source.adapter==source.adapter_name
            and value.cursor.line==pos[1] and value.cursor.byte_column==pos[2],
            "range snapshot mismatch")
        local accepted, append_reason = session.append(value)
        check(accepted,append_reason)
        check_motion()
        check(at(source,pos),"range source or cursor changed")
    end
    -- Keep the user's original view visible whenever editor events can run.
    -- If that view is no longer ours after yielding, do not restore over it.
    local yields = 0
    local function pause(next_pos)
        check_cancel()
        if not cooperate then return end
        local next_view = next_pos and vim.fn.winsaveview()
        restore(source)
        parked = true
        yields = yields + 1
        local ready, why = vim.wait(5,function() return cancel_requested end,1)
        check(same_source(source),"range source changed; restoration unsafe")
        check(original_view(source),"range view changed during yield; restoration unsafe")
        check_motion()
        if not ready and why == -2 then cancel_requested = true end
        check_cancel()
        check(ready or why == -1,"range cooperative wait failed")
        parked = false
        if next_view then
            vim.fn.winrestview(next_view)
            check(at(source,next_pos),"range resume cursor mismatch")
        end
    end
    local covered = false
    refresh_source = source
    local ok, problem = pcall(function()
        check_cancel()
        if not words then
            for line=first,last do
                check_motion()
                capacity()
                local pos = {line,0}
                vim.api.nvim_win_set_cursor(source.win,pos)
                sample(pos)
                check_cancel()
                if line < last and cooperate then
                    capacity()
                    pause()
                end
            end
            covered = true
            return
        end
        check_motion()
        capacity()
        local pos = {first,0}
        vim.api.nvim_win_set_cursor(source.win,pos)
        while true do
            sample(pos)
            check_cancel()
            -- Native movement respects the editor's word rules, including
            -- UTF-8 byte positions and empty-line stops. No user mapping.
            -- One lookahead is required to distinguish exact-cap completion
            -- from a capped prefix. Never collect outside the requested range.
            vim.cmd("normal! "..motion)
            check_motion()
            local next_pos = vim.api.nvim_win_get_cursor(source.win)
            if vim.deep_equal(next_pos,pos) or next_pos[1] > last then
                covered = true
                break
            end
            check(before(pos,next_pos),"word motion did not advance")
            capacity()
            pause(next_pos)
            pos = next_pos
        end
    end)
    -- Restore before sealing complete. Even a failed capture may have moved
    -- the cursor. Never publish a document when restoration cannot be proven.
    if parked then
        check(same_source(source),"range source changed; restoration unsafe")
        check(original_view(source),"range view changed during yield; restoration unsafe")
    else
        restore(source)
    end
    local status = session.status()
    local final_status
    if status.status == "open" then
        if problem == cancelled_marker then
            final_status = "cancelled"
        elseif ok and covered and status.sample_count > 0
            and (words or status.sample_count == last-first+1) then
            final_status = "complete"
        else
            final_status = "failed"
        end
    end
    local payload, info = session.finish(final_status)
    check(payload,info)
    info.first_line,info.last_line = first,last
    info.restored = true
    if words then info.motion = motion end
    if cooperate then info.yields = yields end
    if not ok then
        info.reason = problem == cancelled_marker and "range cancelled" or tostring(problem)
    end
    if path then
        -- Never publish a failed traversal as a successful file operation.
        -- Cancelled and capped prefixes remain explicitly labelled in JSON.
        if info.status == "failed" then
            return nil, info.reason or "range failed"
        end
        if vim.fn.getcwd() ~= cwd then
            return nil, "range working directory changed"
        end
        local result, reason = require("tracker_hud.analysis_file").write(path,payload)
        if not result then return nil,reason end
        return info
    end
    return payload,info
end

-- Returns session JSON + status info, or nil + reason for invalid requests
-- or unsafe restoration. A partial document is never labelled complete.
local function capture_range(first,last,config,opts,words,path)
    if active then return nil,"range already active" end
    if config == nil then config = {} end
    if opts == nil then opts = {} end
    active = true
    cancel_requested = false
    local ok, payload, info = pcall(run,first,last,config,opts,words,path)
    refresh_source, parked, cancel_requested, active = nil, false, false, false
    if not ok then return nil,payload end
    return payload,info
end

function M.capture_lines(first,last,config,opts)
    return capture_range(first,last,config,opts,false)
end

function M.capture_words(first,last,config,opts)
    return capture_range(first,last,config,opts,true)
end

-- Explicit file publication. No filesystem operation until safe restoration
-- and complete encoding; an invalid path is rejected before traversal.
local function write_range(first,last,path,config,opts,words)
    if active then return nil,"range already active" end
    if not require("tracker_hud.analysis_file").valid_path(path) then
        return nil,"invalid export path"
    end
    return capture_range(first,last,config,opts,words,path)
end

function M.write_lines(first,last,path,config,opts)
    return write_range(first,last,path,config,opts,false)
end

function M.write_words(first,last,path,config,opts)
    return write_range(first,last,path,config,opts,true)
end

return M
