-- THUD-ARCH-001: real parser, equal coordinates, different owning sources.
-- Source is parsed, never executed. Off-focus requests must fail closed.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root = vim.fn.stdpath("data") .. "/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root) == 1 then vim.opt.runtimepath:append(parser_root) end
    local api = vim.api
    local tracker = require("tracker_hud")
    local context = require("tracker_hud.context")
    local state = require("tracker_hud.state")
    local events_module = require("tracker_hud.events")
    local capture = require("tracker_hud.analysis_capture")
    local export = require("tracker_hud.analysis_export")
    local opts = { namespace = { prefix = "Hud" }, keymaps = { enabled = false },
        display = "panel", panel_position = "right", panel_size = 52,
        visual_language = { mode = "plain" } }
    tracker.setup(opts)
    local config = require("tracker_hud.config").resolve(opts)
    vim.o.hidden = true
    local win = api.nvim_get_current_win()
    local get_lines = api.nvim_buf_get_lines
    local observations = 0
    local function make(class, object, value)
        local b = api.nvim_create_buf(false, false)
        api.nvim_buf_set_lines(b, 0, -1, false, {
            "class " .. class .. ":",
            "    def __init__(self):",
            "        self.value = " .. value,
            object .. " = " .. class .. "()",
            "sentinel = 1",
        })
        vim.bo[b].filetype = "python"
        local root = assert(vim.treesitter.get_parser(b, "python"):parse()[1]):root()
        assert(root:type() == "module" and not root:has_error(), "fixture parser error")
        return b
    end
    local function focus(w, b, line)
        api.nvim_set_current_win(w)
        api.nvim_win_set_buf(w, b)
        api.nvim_win_set_cursor(w, { line or 5, 0 })
        api.nvim_exec_autocmds("CursorMoved", { group = "CodeBlockHUD", buffer = b, modeline = false })
        assert(state.source_bufnr == b and state.source_winid == w, "wrong live source")
    end
    local function model(records)
        local result = {}
        for _, e in ipairs(records or {}) do
            if tostring(e.source or ""):match("^python_object_model") then
                result[#result + 1] = e
            end
        end
        return result
    end
    local function verify(records, class, object, label)
        local found = {}
        local expected = {
            ["event:python:data_model:class:" .. class] = 1,
            ["event:python:object:" .. object] = 4,
        }
        local facts = model(records)
        assert(#facts == 2, label .. ": wrong model event count " .. #facts)
        for _, e in ipairs(facts) do
            assert(expected[e.id] == e.source_line and e.source_column == 0
                and not found[e.id], label .. ": wrong event " .. tostring(e.id))
            found[e.id] = true
        end
        return facts
    end
    local function snapshot(w, buffers)
        local result = { win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf(),
            cursor = api.nvim_win_get_cursor(w), data = {}, publication = state.source_context }
        for _, b in ipairs(buffers) do
            result.data[b] = { tick = api.nvim_buf_get_changedtick(b),
                text = get_lines(b, 0, -1, false) }
        end
        return result
    end
    local function unchanged(w, before)
        assert(api.nvim_get_current_win() == before.win and api.nvim_get_current_buf() == before.buf
            and vim.deep_equal(api.nvim_win_get_cursor(w), before.cursor)
            and api.nvim_buf_get_lines == get_lines and state.source_context == before.publication,
            "query changed focus, cursor, reader or live publication")
        for b, data in pairs(before.data) do
            assert(api.nvim_buf_get_changedtick(b) == data.tick
                and vim.deep_equal(get_lines(b, 0, -1, false), data.text),
                "query changed source buffer")
        end
    end
    local function positive(w, b, class, object, label)
        focus(w, b, 5)
        local before = snapshot(w, { b })
        local ctx = context.get_cursor_context(b, config)
        assert(not ctx.unavailable and ctx.cursor.line == 5 and ctx.cursor.column == 1, label)
        local expected = verify(ctx.events, class, object, label)
        assert(vim.deep_equal(expected, verify(state.source_context.events, class, object, label)),
            "direct/live facts differ")
        local record = vim.json.decode(assert(export.encode(assert(capture.capture_current(config,
            { include_scope = true, include_rendered_text = true })))))
        assert(record.source.buffer_id == b and record.source.changedtick == before.data[b].tick
            and record.cursor.line == 5 and record.cursor.byte_column == 0, "wrong Recorder owner")
        local events
        for _, group in ipairs(record.sections) do
            if group.id == "events" then events = group.records end
        end
        assert(events and vim.deep_equal(expected, verify(events, class, object, label)),
            "direct/Recorder facts differ")
        unchanged(w, before)
        observations = observations + 1
        print("OBSERVED THUD-ARCH-001 " .. label .. " focused=" .. b .. " class=" .. class ..
            " object=" .. object .. " cursor=5:0 live/direct/Recorder=exact")
        assert(vim.deep_equal(expected, verify(events_module.collect(ctx), class, object, label)),
            "focused direct recollection differs")
        return ctx
    end
    local function rejected(w, requested, buffers, label, reason)
        local before = snapshot(w, buffers)
        local ok, ctx = pcall(context.get_cursor_context, requested, config)
        assert(ok and ctx and ctx.unavailable and ctx.cursor == nil
            and #model(ctx.events) == 0 and #(ctx.scope_members or {}) == 0
            and tostring(ctx.label):find(reason, 1, true),
            label .. ": expected explicit unavailable, got " .. tostring(ctx and ctx.label))
        unchanged(w, before)
        observations = observations + 1
        print("OBSERVED THUD-ARCH-001 " .. label .. " requested=" .. requested ..
            " focused=" .. before.buf .. " unavailable=" .. ctx.label)
    end
    local a, b = make("FromA", "a", "17"), make("FromB", "b", "29")
    local old_a = positive(win, a, "FromA", "a", "A-current")
    positive(win, b, "FromB", "b", "B-current")
    local saved_b = snapshot(win, {a,b})
    assert(#model(events_module.collect(old_a)) == 0, "retained A context re-read B")
    assert(#require("tracker_hud.adapters.python.object_models").collect_events(old_a) == 0,
        "standalone reducer re-read B")
    unchanged(win, saved_b)
    observations = observations + 1
    print("OBSERVED THUD-ARCH-001 retained-A-recollection rejected while B focused")
    rejected(win, a, {a,b}, "A-off-focus", "not focused")
    positive(win, a, "FromA", "a", "A-return")
    rejected(win, b, {a,b}, "B-off-focus", "not focused")
    vim.cmd("vsplit")
    local split = api.nvim_get_current_win()
    assert(split ~= win, "split not created")
    positive(split, b, "FromB", "b", "B-split")
    local other_cursor = api.nvim_win_get_cursor(win)
    rejected(split, a, {a,b}, "A-visible-off-focus", "not focused")
    assert(vim.deep_equal(api.nvim_win_get_cursor(win), other_cursor), "other split cursor changed")
    positive(win, a, "FromA", "a", "A-split-return")
    -- A parser lookup failure must not publish B facts or poison recovery.
    focus(split, b, 5)
    local before = snapshot(split, {a,b})
    local original = vim.treesitter.get_parser
    vim.treesitter.get_parser = function(buf, ...)
        if buf == b then error("injected parser lookup failure", 0) end
        return original(buf, ...)
    end
    local ok, failed = pcall(context.get_cursor_context, b, config)
    vim.treesitter.get_parser = original
    assert(ok and failed and failed.unavailable and #model(failed.events) == 0,
        "parser failure leaked model facts")
    unchanged(split, before)
    observations = observations + 1
    print("OBSERVED THUD-ARCH-001 parser-lookup-failure unavailable; reader/focus unchanged")
    positive(split, b, "FromB", "b", "B-error-recovery")
    api.nvim_win_close(win, true)
    api.nvim_buf_delete(a, { force = true })
    assert(not api.nvim_buf_is_valid(a), "A was not wiped")
    rejected(split, a, {b}, "A-wiped", "buffer unavailable")
    local fresh = make("FromC", "c", "41")
    local old_fresh = positive(split, fresh, "FromC", "c", "fresh-after-wipe")
    api.nvim_buf_set_lines(fresh, 4, 5, false, { "sentinel = 2" })
    local edited = snapshot(split, {b,fresh})
    assert(#model(events_module.collect(old_fresh)) == 0, "stale revision recollected")
    unchanged(split, edited)
    observations = observations + 1
    print("OBSERVED THUD-ARCH-001 retained-context revision rejected after edit")
    positive(split, fresh, "FromC", "c", "fresh-edit-recovery")
    rejected(split, b, {b,fresh}, "B-off-focus-after-reopen", "not focused")
    positive(split, b, "FromB", "b", "B-final")
    -- The zero buffer alias must resolve to the actual focused source.
    local zero = context.get_cursor_context(0, config)
    assert(not zero.unavailable)
    verify(zero.events, "FromB", "b", "current alias")
    print("PASS THUD-ARCH-001 source-owner observations=" .. observations ..
        " plus current-buffer alias; no cross-owner facts")
    print("PASS Tracker_HUD THUD-ARCH-001 Python source-owner isolation smoke")
end
local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL Tracker_HUD THUD-ARCH-001: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
