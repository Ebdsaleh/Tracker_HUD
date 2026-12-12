-- THUD-QA-003: exercise the actual Windows runner with disposable destinations.
local function run()
    assert(vim.fn.has("win32")==1,"Windows publication test requires native cmd.exe")
    local uv=vim.uv or vim.loop
    local scratch=vim.fn.tempname()
    assert(vim.fn.mkdir(scratch,"p")==1)
    scratch=vim.fs.normalize(assert(uv.fs_realpath(scratch)))
    local function join(...) return vim.fs.joinpath(...) end
    local function read(path)
        local f=assert(io.open(path,"rb"));local bytes=f:read("*a");f:close();return bytes
    end
    local function write(path,bytes)
        local f=assert(io.open(path,"wb"));assert(f:write(bytes));assert(f:close())
    end
    local repo=vim.fn.getcwd()
    local git=vim.system({"git","rev-parse","HEAD"},{text=true}):wait(30000)
    assert(git.code==0)
    local sha=vim.trim(git.stdout)
    local good=join(scratch,"report.txt")
    write(good,"OLD REPORT - MUST NOT BE NEW EVIDENCE\n")
    local invocations = 0
    local function invoke(dest)
        invocations = invocations + 1
        local invocation_temp = join(scratch, "invocation-" .. tostring(invocations))
        assert(vim.fn.mkdir(invocation_temp, "p") == 1,
            "cannot reserve isolated CMD temporary directory")
        local result=vim.system({"cmd.exe","/d","/c","call tracker_profile.bat && echo CH06_CHAIN_CONTINUED"},
            {cwd=repo,text=true,env={TRACKER_HUD_PROFILE_DESTINATION=dest,
                TEMP=invocation_temp,TMP=invocation_temp}}):wait(120000)
        local output=(result.stdout or "").."\n"..(result.stderr or "")
        return result.code,output
    end
    local function stamp(bytes)
        local payload=assert(bytes:match("%[Tracker_HUD%] Profile identity: (%b{})"),"missing stamp")
        local identity=vim.json.decode(payload)
        assert(identity.revision==sha and identity.worktree_clean==true
            and identity.utc:match("^%d%d%d%d%-%d%d%-%d%dT")
            and identity.nvim and identity.luajit and identity.os and identity.executable,
            "incorrect report identity")
        assert(bytes:find("[GREEN] Tracker_HUD automated performance profile completed.",1,true))
        assert(not bytes:find("OLD REPORT",1,true))
        return identity
    end
    local code,output=invoke(good)
    assert(code==0 and output:find("[GREEN] Tracker_HUD automated performance profile passed.",1,true)
        and output:find("CH06_CHAIN_CONTINUED",1,true),output)
    local published=read(good)
    local identity=stamp(published)
    print("OBSERVED THUD-QA-003 normal "..vim.json.encode({exit=code,
        destination=good,bytes=#published,identity=identity,chain_continued=true}))
    -- No such parent: the actual destination COPY must fail after the real
    -- Neovim workload succeeds. Do not fake the copy return code.
    local missing=join(scratch,"absent-parent","report.txt")
    local function rejected(dest,stage)
        local exit,log=invoke(dest)
        assert(exit~=0 and not log:find("CH06_CHAIN_CONTINUED",1,true)
            and not log:find("[GREEN]",1,true)
            and log:find("[RED] Tracker_HUD profile failed at "..stage..".",1,true),log)
        local retained=assert(log:match('Recoverable report: "([^"\r\n]+)"'),log)
        local canonical=vim.fs.normalize(assert(uv.fs_realpath(retained))):lower():gsub("\\","/")
        local root=scratch:lower():gsub("\\","/")
        assert(canonical:sub(1,#root+1)==root.."/","retained report escaped scratch")
        local bytes=read(retained)
        local report_identity=stamp(bytes)
        assert(read(good)==published,"prior successful report changed")
        print("OBSERVED THUD-QA-003 rejected "..vim.json.encode({exit=exit,
            stage=stage,destination=dest,retained=retained,bytes=#bytes,
            identity=report_identity,prior_report_unchanged=true,chain_continued=false}))
        print(log)
    end
    rejected(missing,"destination copy")
    assert(not uv.fs_stat(missing),"missing destination unexpectedly created")
    local directory=join(scratch,"directory.txt")
    assert(vim.fn.mkdir(directory,"p")==1)
    local sentinel=join(directory,"sentinel.txt")
    write(sentinel,"preserve directory contents")
    rejected(directory,"destination validation")
    assert(read(sentinel)=="preserve directory contents")
    local scan=assert(uv.fs_scandir(directory))
    assert(uv.fs_scandir_next(scan)=="sentinel.txt" and not uv.fs_scandir_next(scan),
        "rejected directory received unexpected files")
    assert(vim.fn.delete(scratch,"rf")==0,"disposable cleanup failed")
    print("PASS THUD-QA-003 fresh stamped report, real copy failure retention, directory rejection, exit chaining")
    print("PASS Tracker_HUD THUD-QA-003 Windows profile publication smoke")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL Tracker_HUD THUD-QA-003: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
