-- THUD-QA-001 / remediation checkpoint 1: parse only, never execute Python.
-- Run from the Tracker_HUD repository root, with the Python parser installed.
-- The same assertions must fail on the audit baseline and pass after the fix.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root = vim.fn.stdpath("data") .. "/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root) == 1 then
        vim.opt.runtimepath:append(parser_root)
    end
    local api = vim.api
    local tracker = require("tracker_hud")
    local state = require("tracker_hud.state")
    local hud = require("tracker_hud.hud")
    local sections = require("tracker_hud.hud_sections")
    local nodes = require("tracker_hud.hud_nodes")
    local event_tree = require("tracker_hud.event_tree")
    local capture = require("tracker_hud.analysis_capture")
    local export = require("tracker_hud.analysis_export")
    local inspect = require("tracker_hud.inspect_mode")
    local options = { namespace = { prefix = "Hud" }, keymaps = { enabled = false },
        display = "panel", panel_position = "right", panel_size = 52,
        visual_language = { mode = "plain" } }
    tracker.setup(options)
    local config = require("tracker_hud.config").resolve(options)
    vim.o.hidden = true
    local win = api.nvim_get_current_win()
    local problems, positions = {}, 0
    local function expect(ok, message)
        if not ok then
            problems[#problems + 1] = message
            print("THUD-QA-001 MISMATCH " .. message)
        end
    end
    local function model_events(events)
        local result = {}
        for _, event in ipairs(events) do
            if tostring(event.source or ""):match("^python_object_model") then
                result[#result + 1] = event
            end
        end
        return result
    end
    local function describe(events)
        local result = {}
        for _, event in ipairs(events) do
            result[#result + 1] = tostring(event.id) .. "@" ..
                tostring(event.source_line) .. ":" .. tostring(event.source_column)
        end
        table.sort(result)
        return table.concat(result, ",")
    end
    local function open(source)
        nodes.reset()
        api.nvim_set_current_win(win)
        local buf = api.nvim_create_buf(false, false)
        local ul = vim.bo[buf].undolevels
        vim.bo[buf].undolevels = -1
        api.nvim_buf_set_lines(buf, 0, -1, false, source)
        vim.bo[buf].undolevels = ul
        api.nvim_win_set_buf(win, buf)
        vim.bo[buf].filetype = "python"
        vim.wo[win].foldenable = false
        vim.wo[win].scrolloff = 0
        return buf
    end
    local function check(buf, line, label, parser_error)
        api.nvim_set_current_win(win)
        api.nvim_win_set_cursor(win, { line, 0 })
        local parser = assert(vim.treesitter.get_parser(buf, "python"), "Python parser unavailable")
        assert(assert(parser:parse()[1]):root():has_error() == (parser_error == true),
            "unexpected fixture parser state: " .. label)
        api.nvim_exec_autocmds("CursorMoved", { group = "CodeBlockHUD", buffer = buf, modeline = false })
        local ctx = assert(state.source_context, "missing live publication")
        assert(not ctx.unavailable and state.source_bufnr == buf and state.source_winid == win
            and ctx.cursor.line == line and ctx.cursor.column == 1, "wrong source publication")
        local live = model_events(assert(ctx.events))
        if not sections.is_expanded("events") then assert(sections.toggle("events")) end
        for _, root in ipairs(event_tree.build(ctx.events)) do nodes.expand_tree(root) end
        assert(hud.update_panel())
        local pw
        for _, w in ipairs(api.nvim_list_wins()) do if hud.is_panel_window(w) then pw = w end end
        assert(pw, "missing HUD panel")
        local pb = api.nvim_win_get_buf(pw)
        local rows = api.nvim_buf_get_lines(pb, 0, -1, false)
        local targets = {}
        for i = 1, #rows do
            api.nvim_win_set_cursor(pw, { i, 0 })
            local target = hud.get_target_at_panel_cursor()
            if target and target.id then targets[target.id] = target end
        end
        -- Return explicitly to the source before the independent capture.
        api.nvim_set_current_win(win)
        api.nvim_win_set_cursor(win, { line, 0 })
        local tick = api.nvim_buf_get_changedtick(buf)
        local before = api.nvim_buf_get_lines(buf, 0, -1, false)
        local snapshot = assert(capture.capture_current(config, { include_scope = true,
            include_rendered_text = true, panel_width = api.nvim_win_get_width(pw),
            inspect_mode = inspect.get_mode() }))
        local decoded = vim.json.decode(assert(export.encode(snapshot)))
        local group
        for _, g in ipairs(decoded.sections) do if g.id == "events" then group = g end end
        assert(group, "missing Recorder Events group")
        local recorded = model_events(group.records)
        assert(decoded.source.buffer_id == buf and decoded.source.changedtick == tick
            and decoded.cursor.line == line and decoded.cursor.byte_column == 0
            and api.nvim_get_current_win() == win
            and vim.deep_equal(api.nvim_win_get_cursor(win), { line, 0 })
            and api.nvim_buf_get_changedtick(buf) == tick
            and vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), before),
            "capture changed source or cursor")
        print("OBSERVED THUD-QA-001 " .. label .. " line=" .. line ..
            " live=[" .. describe(live) .. "] recorder=[" .. describe(recorded) .. "]")
        expect(vim.deep_equal(live, recorded), label .. ": live/Recorder record mismatch")
        for _, e in ipairs(live) do
            local target = targets[e.id]
            expect(target and target.source_line == e.source_line,
                label .. ": missing/wrong panel target " .. tostring(e.id))
        end
        positions = positions + 1
        return { live = live, recorded = recorded, targets = targets,
            panel = table.concat(rows, "\n"), model = table.concat(group.rendered_lines or {}, "\n") }
    end
    local function absent(result, label)
        expect(#result.live == 0 and #result.recorded == 0,
            label .. ": inert string/comment emitted model facts: " .. describe(result.live))
        for id in pairs(result.targets) do
            expect(not id:match("^event:python:"), label .. ": stale/false event target " .. id)
        end
        -- Scope may legitimately describe the string literal; only Events text is tested.
        expect(not result.model:find("Phantom", 1, true),
            label .. ": Phantom leaked into Recorder Events text")
    end
    local function exact(result, id, line, label)
        for _, records in ipairs({ result.live, result.recorded }) do
            local count = 0
            for _, e in ipairs(records) do
                if e.id == id then
                    count = count + 1
                    expect(e.source_line == line and e.source_column == 0,
                        label .. ": wrong source site " .. id)
                end
            end
            expect(count == 1, label .. ": expected exactly one " .. id .. ", got " .. count)
        end
    end
    local function not_yet(result, id, label)
        for _, records in ipairs({ result.live, result.recorded }) do
            for _, e in ipairs(records) do
                expect(e.id ~= id, label .. ": future event " .. id)
            end
        end
        expect(not result.targets[id], label .. ": future panel target " .. id)
    end
    local source = { 'note = """', 'class Phantom:', '    def __init__(self):',
        '        self.secret = 73', 'fake = Phantom()', '"""', 'sentinel = 1' }
    local buf = open(source)
    for _, line in ipairs({ 1, 2, 3, 4, 5, 6, 7, 2, 1 }) do
        absent(check(buf, line, "minimal-negative"), "minimal-negative@" .. line)
    end
    -- One reversible edit changes the very same bytes from data into real code.
    local executable_looking = vim.deepcopy(source)
    executable_looking[1], executable_looking[6] = "# opening delimiter removed", "# closing delimiter removed"
    api.nvim_buf_set_lines(buf, 0, -1, false, executable_looking)
    local changed = check(buf, 7, "delimiter-edit-positive")
    exact(changed, "event:python:data_model:class:Phantom", 2, "delimiter-edit-positive")
    exact(changed, "event:python:object:fake", 5, "delimiter-edit-positive")
    local early = check(buf, 2, "positive-backward")
    exact(early, "event:python:data_model:class:Phantom", 2, "positive-backward")
    not_yet(early, "event:python:object:fake", "positive-backward")
    api.nvim_set_current_win(win)
    vim.cmd("silent undo")
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), source), "actual undo did not restore fixture")
    absent(check(buf, 7, "undo-restored-negative"), "undo-restored-negative")
    absent(check(buf, 2, "undo-backward-negative"), "undo-backward-negative")
    -- Independent positive control (not reliant on the negative edit).
    local real = open({ "class Real:", "    def __init__(self):", "        self.value = 1", "thing = Real()" })
    local positive = check(real, 4, "real-control")
    exact(positive, "event:python:data_model:class:Real", 1, "real-control")
    exact(positive, "event:python:object:thing", 4, "real-control")
    local positive_early = check(real, 1, "real-control-backward")
    exact(positive_early, "event:python:data_model:class:Real", 1, "real-control-backward")
    not_yet(positive_early, "event:python:object:thing", "real-control-backward")
    -- Same lexical boundary in module docstrings, raw strings, f-string text,
    -- parenthesized literal expressions and comments. No interpolation executed.
    for _, case in ipairs({
        { "docstring", { '"""', "class Phantom:", "    pass", "fake = Phantom()", '"""', "sentinel = 1" } },
        { "raw-string", { "note = r'''", "class Phantom:", "    pass", "fake = Phantom()", "'''", "sentinel = 1" } },
        { "f-string-text", { 'note = f"""', "class Phantom:", "    pass", "fake = Phantom()", '"""', "sentinel = 1" } },
        { "parenthesized-string", { 'note = ("""', "class Phantom:", "    pass", "fake = Phantom()", '""")', "sentinel = 1" } },
        { "comment", { "# class Phantom:", "#     pass", "# fake = Phantom()", "sentinel = 1" } },
    }) do
        local b = open(case[2])
        absent(check(b, #case[2], case[1]), case[1])
    end
    -- Adjacent scanners: real model/property/collection/factory positives and
    -- source-looking mutations/constructors/factory declarations inside data.
    local adjacent = {
        "class Real:", "    KIND = 7", "    def __init__(self):", '        self._name = "original"',
        "        self.items = []", "    @property", "    def name(self):", "        return self._name",
        "    @name.setter", "    def name(self, value):", "        self._name = value",
        "def build_real():", "    return Real()", "thing = Real()", 'thing.name = "legitimate"',
        'thing.items.append("kept")', "made = build_real()", 'note = """',
        'thing.name = "inert_property"', 'thing.items.append("inert_collection")',
        'thing._name = "inert_direct"', "def inert_factory():", "    return Real()",
        "inert_object = Real()", "inert_made = inert_factory()", '"""', "sentinel = 1",
    }
    local b = open(adjacent)
    local function adjacent_truth(result, label)
        exact(result, "event:python:data_model:class:Real", 1, label)
        exact(result, "event:python:data_model_extra:class_attrs:Real", 1, label)
        exact(result, "event:python:data_model_property:Real", 1, label)
        exact(result, "event:python:data_model_collection:class:Real", 1, label)
        exact(result, "event:python:factory:build_real", 12, label)
        exact(result, "event:python:object:thing", 14, label)
        exact(result, "event:python:property_write:thing:name:15", 15, label)
        exact(result, "event:python:collection_object:thing", 14, label)
        exact(result, "event:python:factory_object:made", 17, label)
        local encoded = vim.json.encode(result.live) .. vim.json.encode(result.recorded)
        expect(not encoded:find("inert_", 1, true), label .. ": inert effect/factory/object in structured Events")
        -- Only check Events text here: the scope may legitimately contain the literal string.
        expect(not result.model:find("inert_", 1, true), label .. ": inert effect in Recorder Events text")
    end
    adjacent_truth(check(b, 17, "adjacent-positive"), "adjacent-positive")
    adjacent_truth(check(b, #adjacent, "adjacent-inert"), "adjacent-inert")
    adjacent_truth(check(b, 17, "adjacent-backward"), "adjacent-backward")
    print("THUD-QA-001 semantic observations=" .. positions .. " mismatches=" .. #problems)
    if #problems > 0 then
        error("THUD-QA-001 semantic regression: " .. #problems .. " mismatch(es)")
    end
    -- Additional syntax-boundary controls. The preceding 23 observations
    -- and assertions are the unchanged RED oracle.
    local extra = open({
        "class Real:", "    def __init__(self):", '        self.name = "kept"',
        '        """', 'self.name = "inert_field"', '        """',
        "thing = Real()", "consume(", "    fake = Real()", ")",
        'thing.name == "inert_comparison"', "sentinel = 1",
    })
    local result = check(extra, 12, "unsupported-continuation")
    exact(result, "event:python:data_model:class:Real", 1, "unsupported-continuation")
    exact(result, "event:python:object:thing", 7, "unsupported-continuation")
    local json = vim.json.encode(result.live)
    expect(#result.live == 2 and json:find("kept", 1, true)
        and not json:find("inert_", 1, true),
        "unsupported-continuation: unsupported source promoted or legitimate literal lost")
    local broken = open({ 'note = """', 'class Phantom:', '    pass', 'fake = Phantom()' })
    absent(check(broken, 4, "unterminated-string", true), "unterminated-string")
    api.nvim_buf_set_lines(broken, 0, -1, false,
        { "class Real:", "    pass", "thing = Real()" })
    local recovered = check(broken, 3, "parse-recovery")
    exact(recovered, "event:python:data_model:class:Real", 1, "parse-recovery")
    exact(recovered, "event:python:object:thing", 3, "parse-recovery")
    expect(#recovered.live == 2, "parse-recovery: unexpected model facts")
    assert(#problems == 0, "THUD-QA-001 additional syntax-boundary mismatches: " .. #problems)
    print("PASS THUD-QA-001 continuation, comparison, unterminated string and parse recovery controls")
    -- QA-001-A: the historical oracle above is unchanged. Exercise actual
    -- statement-position assignment/call shapes, method/direct-write state,
    -- same-row rejection, comments, and focused public API parity.
    local statements = open({
        "class Real:",
        "    def __init__(self):",
        "        self.value = 1",
        "    def update(self, value):",
        "        self.value = value",
        "thing = Real()",
        "thing.update(7)",
        "thing.update(9); thing.update(10)",
        "# thing.update(999)",
        "thing.value = 8",
        "sentinel = 1",
    })
    local root = assert(vim.treesitter.get_parser(statements, "python"):parse()[1]):root()
    local shapes = {}
    for child in root:iter_children() do
        local row = child:range()
        if child:named() and (row == 5 or row == 6 or row == 9) then
            local shape = child:type()
            if shape == "expression_statement" and child:named_child_count() == 1 then
                shape = shape .. "(" .. child:named_child(0):type() .. ")"
            end
            shapes[row] = shape
        end
    end
    assert(shapes[5] == "assignment" or shapes[5] == "expression_statement(assignment)",
        "QA-001-A unexpected constructor statement shape")
    assert(shapes[6] == "call" or shapes[6] == "expression_statement(call)",
        "QA-001-A unexpected call statement shape")
    assert(shapes[9] == "assignment" or shapes[9] == "expression_statement(assignment)",
        "QA-001-A unexpected direct-write statement shape")
    print("OBSERVED QA-001-A grammar constructor=" .. shapes[5] ..
        " method=" .. shapes[6] .. " write=" .. shapes[9])
    local context_api = require("tracker_hud.context")
    local function verify_statement_state(line, value)
        local label = "QA-001-A statement-state@" .. line
        local result = check(statements, line, label)
        exact(result, "event:python:data_model:class:Real", 1, label)
        exact(result, "event:python:object:thing", 6, label)
        local direct = assert(context_api.get_cursor_context(statements, config))
        expect(not direct.unavailable and direct.cursor.line == line and direct.cursor.column == 1
            and vim.deep_equal(model_events(direct.events), result.live),
            label .. ": focused API/live mismatch")
        for _, records in ipairs({ result.live, result.recorded }) do
            local state_matches = 0
            for _, event in ipairs(records) do
                if event.id == "event:python:object:thing" then
                    for _, operand in ipairs(event.metadata.operands or {}) do
                        if operand.text == "value = " .. value then
                            state_matches = state_matches + 1
                        end
                    end
                end
            end
            expect(state_matches == 1, label .. ": missing or wrong current field state " .. value)
        end
    end
    verify_statement_state(7, "7")
    verify_statement_state(9, "7")
    verify_statement_state(10, "8")
    verify_statement_state(6, "1")
    assert(#problems == 0, "QA-001-A statement-shape regressions: " .. #problems)
    print("PASS QA-001-A direct/wrapped statement shape, state, boundaries and API parity")
    print("PASS Tracker_HUD THUD-QA-001 Python inert Events smoke")
end
local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL Tracker_HUD THUD-QA-001: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
