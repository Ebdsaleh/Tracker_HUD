-- Internal synchronous line-range recorder. Not a user command.
-- No filesystem output, event-loop yielding or actual HUD redraw requested.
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

local function at(s, line)
    if not same_source(s) then return false end
    local p = vim.api.nvim_win_get_cursor(s.win)
    return p[1] == line and p[2] == 0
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
local function run(first, last, config, opts)
    check(plain(config) and plain(opts), "invalid range options")
    local allowed = {max_samples=true,max_output_bytes=true,
        include_rendered_text=true,panel_width=true,inspect_mode=true}
    for key in pairs(opts) do check(allowed[key], "unknown range option") end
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
    local ok, problem = pcall(function()
        for line=first,last do
            check(same_source(source),"range source changed")
            local available, capacity_reason = session.check_capacity()
            check(available,capacity_reason)
            vim.api.nvim_win_set_cursor(source.win,{line,0})
            check(at(source,line),"range cursor mismatch")
            local value, capture_reason = capture.capture_current(config,capture_opts)
            check(value,capture_reason)
            check(at(source,line),"range source or cursor changed")
            check(value.source.buffer_id==source.buf
                and value.source.changedtick==source.tick
                and value.source.filetype==source.filetype
                and value.source.adapter==source.adapter_name
                and value.cursor.line==line and value.cursor.byte_column==0,
                "range snapshot mismatch")
            local accepted, append_reason = session.append(value)
            check(accepted,append_reason)
            check(at(source,line),"range source or cursor changed")
        end
    end)
    -- Restore before sealing complete. Even a failed capture may have moved
    -- the cursor. Never publish a document when restoration cannot be proven.
    restore(source)
    local status = session.status()
    local final_status
    if status.status == "open" then
        if ok and status.sample_count == last-first+1 then
            final_status = "complete"
        else
            final_status = "failed"
        end
    end
    local payload, info = session.finish(final_status)
    check(payload,info)
    info.first_line,info.last_line = first,last
    info.restored = true
    if not ok then info.reason = tostring(problem) end
    return payload,info
end

-- Returns session JSON + status info, or nil + reason for invalid requests
-- or unsafe restoration. A partial document is never labelled complete.
function M.capture_lines(first,last,config,opts)
    if active then return nil,"range already active" end
    if config == nil then config = {} end
    if opts == nil then opts = {} end
    active = true
    local ok, payload, info = pcall(run,first,last,config,opts)
    active = false
    if not ok then return nil,payload end
    return payload,info
end

return M
