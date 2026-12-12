-- QA-001-A: repeat Dot's exact grammar comparison inside the native gate.
-- Build official, exact upstream revisions in disposable directories only.
-- No replacement of the ordinary Python parser, no user-config changes.
local uv = vim.uv or vim.loop
local api = vim.api
local join = vim.fs.joinpath
local baseline = "31f103cbcb90903c5facf9905496b35194ac5399"
local origin = "https://github.com/tree-sitter/tree-sitter-python"
local revisions = {
    { sha = "293fdc02038ee2bf0e2e206711b69c90ac0d413f", shape = "expression_statement(assignment)", red = false },
    { sha = "26855eabccb19c6abf499fbc5b8dc7cc9ab8bc64", shape = "assignment", red = true },
}
local oracle = "tests/python_inert_events_smoke.lua"
local ownership = "tests/python_source_owner_isolation_smoke.lua"
local function emit(kind, data)
    print("OBSERVED QA-001-A " .. kind .. " " .. vim.json.encode(data))
end
local function mkdir(path)
    assert(vim.fn.mkdir(path, "p") == 1 or vim.fn.isdirectory(path) == 1,
        "cannot create directory " .. path)
end
local function real(path)
    local p = vim.fs.normalize(assert(uv.fs_realpath(path), "missing path " .. path)):gsub("\\", "/")
    return vim.fn.has("win32") == 1 and p:lower() or p
end
local function command(args, cwd, timeout)
    local result = vim.system(args, { cwd = cwd, text = true }):wait(timeout or 120000)
    assert(result.code == 0, table.concat(args, " ") .. " exit=" .. tostring(result.code)
        .. "\n" .. (result.stdout or "") .. "\n" .. (result.stderr or ""))
    return vim.trim(result.stdout or "")
end
local function git(cwd, ...)
    local args = { "git", "-C", cwd }
    for _, arg in ipairs({ ... }) do args[#args + 1] = arg end
    return command(args, cwd)
end
local function sha256(path)
    local win = vim.fn.has("win32") == 1
    local out = command(win and { "certutil", "-hashfile", path, "SHA256" }
        or { "sha256sum", path })
    if win then
        for line in out:gmatch("[^\r\n]+") do
            local h = line:gsub("%s", "")
            if #h == 64 and h:match("^%x+$") then return h:lower() end
        end
    else
        local h = out:match("^(%x+)")
        if h and #h == 64 then return h:lower() end
    end
    error("SHA-256 unavailable for " .. path)
end

-- This entry point runs before any plugin/test is loaded in a fresh process.
-- It selects the exact binary and proves ordinary runtimepath discovery agrees.
local function child()
    local site = assert(vim.env.TRACKER_HUD_QA001A_SITE)
    local profile = assert(vim.env.TRACKER_HUD_QA001A_PROFILE)
    local selected = join(site, "parser", "python.so")
    local cwd = vim.fn.getcwd()
    vim.opt.runtimepath = { site, cwd, assert(vim.env.VIMRUNTIME) }
    vim.opt.packpath = {}
    vim.o.modeline = false
    vim.o.exrc = false
    for _, kind in ipairs({ "config", "data", "state", "cache" }) do
        local dir = vim.fn.stdpath(kind)
        mkdir(dir)
        assert(real(dir):sub(1, #real(profile) + 1) == real(profile) .. "/",
            "profile escaped disposable directory: " .. dir)
    end
    local candidates = api.nvim_get_runtime_file("parser/python.*", true)
    assert(candidates[1] and real(candidates[1]) == real(selected), "unexpected parser selection")
    assert(not vim._ts_has_language("python"), "Python grammar already loaded")
    local hash = sha256(selected)
    assert(hash == vim.env.TRACKER_HUD_QA001A_HASH, "parser binary changed before load")
    local added, err = vim.treesitter.language.add("python", { path = selected })
    assert(added, err)
    local abi = vim.treesitter.language.inspect("python").abi_version
    assert(type(abi) == "number" and abi >= vim.treesitter.minimum_language_version
        and abi <= vim.treesitter.language_version, "unsupported grammar ABI")
    -- Match the actual audited assignment shape, not just the build's label.
    local buf = api.nvim_create_buf(false, false)
    api.nvim_buf_set_lines(buf, 0, -1, false, { "thing = Real()" })
    local root = assert(vim.treesitter.get_parser(buf, "python"):parse()[1]):root()
    assert(root:type() == "module" and not root:has_error(), "grammar control parse error")
    local node = assert(root:named_child(0))
    local shape = node:type()
    if shape == "expression_statement" and node:named_child_count() == 1 then
        shape = shape .. "(" .. node:named_child(0):type() .. ")"
    end
    assert(shape == vim.env.TRACKER_HUD_QA001A_SHAPE, "wrong audited assignment shape: " .. shape)
    api.nvim_buf_delete(buf, { force = true })
    emit("selected-parser", { revision = vim.env.TRACKER_HUD_QA001A_REV,
        path = selected, sha256 = hash, abi = abi, shape = shape, candidates = candidates,
        nvim = vim.version(), luajit = jit and jit.version or "unavailable",
        executable = vim.v.progpath, source = vim.env.TRACKER_HUD_QA001A_SOURCE,
        fixture = vim.env.TRACKER_HUD_QA001A_TEST })
    dofile(assert(vim.env.TRACKER_HUD_QA001A_TEST))
end

local function native_parsers()
    local paths = api.nvim_get_runtime_file("parser/python.*", true)
    assert(#paths > 0, "ordinary Python parser unavailable")
    local result = {}
    for _, path in ipairs(paths) do
        result[#result + 1] = { path = real(path), sha256 = sha256(path) }
    end
    return result
end

local function run()
    local repo = vim.fn.getcwd()
    local source = git(repo, "rev-parse", "HEAD")
    assert(git(repo, "status", "--porcelain=v1") == "", "working tree not clean")
    local installed = join(vim.fn.stdpath("data"), "lazy", "Tracker_HUD")
    assert(git(installed, "rev-parse", "HEAD") == source, "installed Tracker_HUD SHA differs")
    local original = native_parsers()
    emit("native-before", { source = source, installed = source, parsers = original,
        nvim = vim.version(), executable_sha256 = sha256(vim.v.progpath),
        os = uv.os_uname(), tree_sitter = command({ "tree-sitter", "--version" }),
        git = command({ "git", "--version" }) })
    local scratch = vim.fn.tempname()
    mkdir(scratch)
    scratch = vim.fs.normalize(assert(uv.fs_realpath(scratch)))
    emit("scratch", { path = scratch })
    local function exercise(spec, site, hash, label, cwd, sha, test, expect_red)
        local profile = join(scratch, spec.sha:sub(1, 7) .. "-" .. label)
        mkdir(profile)
        local result = vim.system({ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE",
            "--noplugin", "--cmd", "set nomodeline noexrc",
            "-c", "lua dofile(vim.env.TRACKER_HUD_QA001A_LAUNCHER)", "-c", "qa!" },
            { cwd = cwd, text = true, env = {
                TRACKER_HUD_QA001A_CHILD = "1",
                TRACKER_HUD_QA001A_LAUNCHER = join(repo, "tests", "python_model_grammar_matrix_smoke.lua"),
                TRACKER_HUD_QA001A_SITE = site, TRACKER_HUD_QA001A_PROFILE = profile,
                TRACKER_HUD_QA001A_REV = spec.sha, TRACKER_HUD_QA001A_SHAPE = spec.shape,
                TRACKER_HUD_QA001A_HASH = hash, TRACKER_HUD_QA001A_SOURCE = sha,
                TRACKER_HUD_QA001A_TEST = test,
                XDG_CONFIG_HOME = join(profile, "config"), XDG_DATA_HOME = join(profile, "data"),
                XDG_STATE_HOME = join(profile, "state"), XDG_CACHE_HOME = join(profile, "cache"),
                NVIM_APPNAME = "trackerhud-qa001a",
            } }):wait(180000)
        local output = (result.stdout or "") .. "\n" .. (result.stderr or "")
        emit("child-result", { grammar = spec.sha, label = label, source = sha, fixture = test,
            exit = result.code, signal = result.signal, expected_red = expect_red })
        print(output)
        assert(output:find("OBSERVED QA-001-A selected-parser ", 1, true),
            "isolated parser selection was not established: " .. label)
        if expect_red then
            assert(result.code == 1
                and output:find("THUD-QA-001 semantic observations=23 mismatches=40", 1, true)
                and output:find("real-control: expected exactly one event:python:object:thing, got 0", 1, true)
                and not output:find("PASS Tracker_HUD THUD-QA-001 Python inert Events smoke", 1, true),
                "baseline RED was not Dot's known semantic failure")
            print("PASS QA-001-A expected baseline RED reproduced")
        else
            assert(result.code == 0, "isolated " .. label .. " failed")
            if test == oracle then
                assert(output:find("THUD-QA-001 semantic observations=23 mismatches=0", 1, true)
                    and output:find("PASS Tracker_HUD THUD-QA-001 Python inert Events smoke", 1, true),
                    "missing original semantic oracle GREEN")
                if sha ~= baseline then
                    assert(output:find("PASS QA-001-A direct/wrapped statement shape, state, boundaries and API parity", 1, true),
                        "missing extended candidate oracle GREEN")
                end
            else
                assert(output:find("PASS Tracker_HUD THUD-ARCH-001 Python source-owner isolation smoke", 1, true),
                    "missing ownership regression GREEN")
            end
        end
    end
    local ok, failure = xpcall(function()
        -- Extract the frozen source and its original oracle; no checkout of
        -- the maintainer's working tree and no temporary Git worktree/ref.
        assert(git(repo, "rev-parse", baseline .. "^{commit}") == baseline, "frozen baseline missing")
        local frozen = join(scratch, "baseline")
        local archive = join(scratch, "baseline.tar")
        mkdir(frozen)
        command({ "git", "-C", repo, "archive", "--format=tar", "--output=" .. archive, baseline }, repo)
        command({ "tar", "-xf", archive, "-C", frozen }, scratch)
        for _, spec in ipairs(revisions) do
            local grammar = join(scratch, spec.sha:sub(1, 7) .. "-grammar")
            local site = join(scratch, spec.sha:sub(1, 7) .. "-site")
            mkdir(grammar)
            mkdir(join(site, "parser"))
            git(grammar, "init", "--quiet")
            git(grammar, "remote", "add", "origin", origin)
            git(grammar, "fetch", "--quiet", "--depth=1", "origin", spec.sha)
            git(grammar, "checkout", "--quiet", "--detach", "FETCH_HEAD")
            assert(git(grammar, "rev-parse", "HEAD") == spec.sha
                and git(grammar, "remote", "get-url", "origin") == origin,
                "grammar checkout identity mismatch")
            assert(git(grammar, "status", "--porcelain=v1") == "", "grammar checkout dirty")
            -- Same compiler entry point used by the current trusted manager;
            -- compile the revision's checked-in generated parser, not regenerate.
            local parser_source = join(grammar, "src", "parser.c")
            local scanner_source = join(grammar, "src", "scanner.c")
            local parser_hash, scanner_hash = sha256(parser_source), sha256(scanner_source)
            command({ "tree-sitter", "build", "-o", "parser.so" }, grammar, 180000)
            assert(git(grammar, "status", "--porcelain=v1", "--untracked-files=no") == ""
                and sha256(parser_source) == parser_hash and sha256(scanner_source) == scanner_hash,
                "grammar tracked source changed during build")
            local built = join(grammar, "parser.so")
            local selected = join(site, "parser", "python.so")
            assert(uv.fs_copyfile(built, selected))
            local hash = sha256(selected)
            assert(hash == sha256(built), "parser copy hash mismatch")
            emit("built-parser", { revision = spec.sha, origin = origin, bytes = assert(uv.fs_stat(selected)).size,
                sha256 = hash, parser_source_sha256 = parser_hash, scanner_source_sha256 = scanner_hash })
            exercise(spec, site, hash, "baseline", frozen, baseline, oracle, spec.red)
            exercise(spec, site, hash, "candidate", repo, source, oracle, false)
            exercise(spec, site, hash, "ownership", repo, source, ownership, false)
        end
    end, debug.traceback)
    -- Recheck even if a child or build failed; no fallback or silent skip.
    local after = native_parsers()
    emit("native-after", { parsers = after, unchanged = vim.deep_equal(original, after) })
    assert(vim.deep_equal(original, after), "ordinary Python parser changed")
    assert(git(repo, "rev-parse", "HEAD") == source and git(repo, "status", "--porcelain=v1") == "",
        "working source changed during matrix")
    assert(git(installed, "rev-parse", "HEAD") == source, "installed source changed during matrix")
    assert(ok, tostring(failure) .. "\nQA-001-A scratch: " .. scratch)
    assert(vim.fn.delete(scratch, "rf") == 0, "disposable matrix cleanup failed")
    print("PASS QA-001-A two exact grammar revisions; baseline RED/control, candidate and ownership GREEN; ordinary parser unchanged")
end

local ok, err = xpcall(vim.env.TRACKER_HUD_QA001A_CHILD == "1" and child or run, debug.traceback)
if not ok then
    io.stderr:write("FAIL Tracker_HUD QA-001-A grammar matrix: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
