-- Checkpoint 299: shared source-order history, independent of any parser.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local history = require("tracker_hud.source_order_history")
    local function scope(a, b, c, d)
        return { start_line = a, start_column = b, end_line = c, end_column = d }
    end
    local function get_scope(record) return record.scope end
    local function counts() return { predecessor_candidates = 0, predecessor_expired_pruned = 0 } end
    local records, reference = {}, {}
    local work, reference_work = counts(), counts()
    local function append(record)
        records[#records+1] = record
        reference[#reference+1] = record
    end
    local function expect(line, col, expected, count)
        local actual = history.latest_visible(records, line, col, get_scope, work)
        local oracle = history.latest_visible(reference, line, col, get_scope, reference_work, true)
        assert(actual == expected and oracle == expected, "source history mismatch @" .. line .. ":" .. col)
        assert(#records == count, "retained history size @" .. line .. ":" .. col)
    end
    expect(1, 0, nil, 0)
    local outer = { id = "outer", scope = scope(1, 0, 10, 0) }
    local inner = { id = "inner", scope = scope(2, 4, 2, 12) }
    local barrier = { scope = inner.scope }
    append(outer)
    expect(1, 1, outer, 1)
    append(inner)
    expect(2, 4, inner, 2)
    append(barrier)
    expect(2, 11, barrier, 3)
    expect(2, 12, outer, 1)
    expect(2, 13, outer, 1)
    assert(work.predecessor_expired_pruned == 2 and #reference == 3,
        "exact endpoint expiry/reference retention")
    -- A not-yet-visible entry must survive. An expired interior entry
    -- can be skipped without moving other entries, then removed later.
    local middle = { id = "middle", scope = scope(3, 0, 4, 0) }
    local future = { id = "future", scope = scope(5, 2, 6, 0) }
    append(middle)
    append(future)
    expect(3, 1, middle, 3)
    expect(4, 0, outer, 3)
    expect(5, 2, future, 3)
    expect(6, 0, outer, 1)
    expect(10, 0, nil, 0)
    assert(work.predecessor_expired_pruned == 5 and #reference == 5,
        "expired history count")
    local unbounded = { id = "unbounded" }
    append(unbounded)
    expect(11, 0, unbounded, 1)
    expect(100, 0, unbounded, 1)
    assert(history.latest_visible(nil, 1, 0, get_scope) == nil, "absent history")
    assert(history.latest_visible({ unbounded }, 1, 0, get_scope) == unbounded,
        "unprofiled lookup")
    assert(outer.scope.end_line == 10 and barrier.scope.end_column == 12,
        "record mutation")
    print("PASS shared source history: exact expiry, visible barriers, future starts and unbounded scopes")
    print("PASS shared source history: reference parity and consumer-local retirement")
    print("PASS Tracker_HUD source-order history smoke")
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("FAIL source-order history smoke: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
