-- THUD-QA-006 actual working/installed source stamp for cumulative evidence.
-- Read-only, executed in a clean -u NONE Neovim process.
local function run()
    local repo = vim.fn.getcwd()
    local installed = vim.fs.joinpath(vim.fn.stdpath("data"), "lazy", "Tracker_HUD")
    local function git(dir, ...)
        local args = { "git", "-C", dir }
        for _, arg in ipairs({ ... }) do args[#args + 1] = arg end
        local result = vim.system(args, { text = true }):wait(30000)
        assert(result.code == 0,
            table.concat(args, " ") .. ": " .. tostring(result.stderr))
        return vim.trim(result.stdout or "")
    end
    local work = git(repo, "rev-parse", "HEAD")
    local installed_sha = git(installed, "rev-parse", "HEAD")
    assert(#work == 40 and work:match("^%x+$")
        and #installed_sha == 40 and installed_sha:match("^%x+$"),
        "source SHA unavailable")
    local work_status = git(repo, "status", "--porcelain=v1")
    local installed_status = git(installed, "status", "--porcelain=v1")
    local info = { working = work, installed = installed_sha,
        working_clean = work_status == "", installed_clean = installed_status == "",
        installed_path = installed, nvim = vim.version(), executable = vim.v.progpath }
    print("[Tracker_HUD] Cumulative source identity: " .. vim.json.encode(info))
    assert(work == installed_sha and info.working_clean and info.installed_clean,
        "source/installed mismatch or dirty source; evidence gate withheld")
    print("PASS THUD-QA-006 exact source identity at publication checkpoint")
end
local ok, err = xpcall(run, debug.traceback)
if not ok then
    io.stderr:write("FAIL THUD-QA-006 source identity: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
end
