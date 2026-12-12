-- THUD-QA-006: real CMD publisher: preserve two exact transcripts,
-- reject ordinary local-path failures and propagate nonzero status.
local function run()
    assert(vim.fn.has("win32") == 1, "native CMD publisher control needs Windows")
    local uv = vim.uv or vim.loop
    local join = vim.fs.joinpath
    local repo = vim.fn.getcwd()
    local scratch = vim.fn.tempname()
    assert(vim.fn.mkdir(scratch, "p") == 1)
    scratch = vim.fs.normalize(assert(uv.fs_realpath(scratch)))
    local function read(path)
        local f = assert(io.open(path, "rb"))
        local bytes = assert(f:read("*a"))
        assert(f:close())
        return bytes
    end
    local function write(path, bytes)
        local f = assert(io.open(path, "wb"))
        assert(f:write(bytes))
        assert(f:close())
    end
    local publisher = join(repo, "tests", "report_publish.bat"):gsub("/", "\\")
    local launches = 0
    local function invoke(stage, dest)
        -- Windows command-line argument quoting is not CMD script quoting.
        -- Feeding a quote-bearing full command through libuv argv + cmd /c
        -- made literal quote characters reach the publisher's %%~1/%%~2.
        -- Each disposable launcher lets CMD parse the trusted paths once.
        launches = launches + 1
        local launcher_name = ("qa006_control_%02d.cmd"):format(launches)
        local launcher = join(scratch, launcher_name)
        write(launcher,
            '@echo off\r\ncall "' .. publisher .. '" "' ..
            stage:gsub("/", "\\") .. '" "' ..
            dest:gsub("/", "\\") .. '" && echo QA006_CHAIN_CONTINUED\r\n' ..
            'exit /b %errorlevel%\r\n')
        local result = vim.system({ "cmd.exe", "/d", "/c", launcher_name },
            { cwd = scratch, text = true, env = { TEMP = scratch, TMP = scratch } }):wait(30000)
        return result.code, (result.stdout or "") .. "\n" .. (result.stderr or "")
    end
    local git = vim.system({ "git", "rev-parse", "HEAD" }, { text = true, cwd = repo }):wait(30000)
    assert(git.code == 0)
    local sha = vim.trim(git.stdout)
    assert(#sha == 40)
    local red = "[Tracker_HUD] Working SHA: " .. sha .. "\r\n" ..
        "[Tracker_HUD] Installed SHA: " .. sha .. "\r\n" ..
        "[TEST RED] synthetic prior failure retained\r\n"
    local green = "[Tracker_HUD] Working SHA: " .. sha .. "\r\n" ..
        "[Tracker_HUD] Installed SHA: " .. sha .. "\r\n" ..
        "[TEST GREEN] synthetic later success retained\r\n"
    local red_stage, green_stage = join(scratch, "red-stage.txt"), join(scratch, "green-stage.txt")
    local red_dest, green_dest = join(scratch, "first-red.txt"), join(scratch, "second-green.txt")
    write(red_stage, red)
    write(green_stage, green)
    local code, output = invoke(red_stage, red_dest)
    assert(code == 0 and output:find("[EVIDENCE GREEN]", 1, true)
        and output:find("QA006_CHAIN_CONTINUED", 1, true), output)
    assert(read(red_dest) == red)
    local red_hash = vim.fn.sha256(read(red_dest))
    code, output = invoke(green_stage, green_dest)
    assert(code == 0 and output:find("[EVIDENCE GREEN]", 1, true)
        and output:find("QA006_CHAIN_CONTINUED", 1, true), output)
    assert(read(green_dest) == green and read(red_dest) == red
        and vim.fn.sha256(read(red_dest)) == red_hash, "prior RED overwritten")
    local green_hash = vim.fn.sha256(read(green_dest))
    print("OBSERVED THUD-QA-006 retained " .. vim.json.encode({
        identity = sha, first = red_dest, second = green_dest,
        red_hash = red_hash, green_hash = green_hash, distinct = red_hash ~= green_hash
    }))
    -- Existing destination and ordinary missing-parent failure are real.
    code, output = invoke(green_stage, red_dest)
    assert(code == 2 and output:find("[EVIDENCE RED]", 1, true)
        and not output:find("QA006_CHAIN_CONTINUED", 1, true)
        and read(red_dest) == red and read(green_dest) == green,
        "old transcript was overwritten: " .. output)
    local missing = join(scratch, "absent", "no-report.txt")
    code, output = invoke(green_stage, missing)
    assert(code == 2 and output:find("[EVIDENCE RED]", 1, true)
        and output:find("Recoverable original transcript", 1, true)
        and not output:find("QA006_CHAIN_CONTINUED", 1, true)
        and not uv.fs_stat(missing) and read(green_stage) == green
        and read(red_dest) == red and read(green_dest) == green,
        "test-passed publication failure lost diagnostics or returned GREEN: " .. output)
    local directory = join(scratch, "directory.txt")
    assert(vim.fn.mkdir(directory, "p") == 1)
    local sentinel = join(directory, "sentinel.txt")
    write(sentinel, "preserve directory")
    code, output = invoke(green_stage, directory)
    assert(code == 2 and not output:find("QA006_CHAIN_CONTINUED", 1, true)
        and read(sentinel) == "preserve directory"
        and read(green_stage) == green, "directory accepted: " .. output)
    -- Successful fresh destination after rejected publication.
    local fresh = join(scratch, "recovered-green.txt")
    code, output = invoke(green_stage, fresh)
    assert(code == 0 and read(fresh) == green and read(red_dest) == red
        and read(green_dest) == green, "recovery modified prior evidence: " .. output)
    print("OBSERVED THUD-QA-006 failure " .. vim.json.encode({
        missing_parent_exit = 2, directory_exit = 2, collision_exit = 2,
        retained_bytes = #green, past_RED_preserved = true,
        past_GREEN_preserved = true, fresh_recovery = true, no_false_chain = true
    }))
    assert(vim.fn.delete(scratch, "rf") == 0)
    print("PASS THUD-QA-006 RED/GREEN preservation, readback, failure diagnostics and nonzero exit")
    print("PASS Tracker_HUD THUD-QA-006 Windows cumulative publisher smoke")
end
local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL Tracker_HUD THUD-QA-006: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
