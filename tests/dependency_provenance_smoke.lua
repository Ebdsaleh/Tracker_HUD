-- THUD-SEC-002: capture native provenance and build a disposable trusted profile.
-- The parent uses the normal -u NONE gate; the child uses an empty profile and
-- the currently installed trusted manager checkout. Neither process changes
-- the user configuration, manager revision or existing parser files.
-- Historical revisions are comparison evidence, not compatibility requirements.
local historical_manager = "5cd21b87616e532f40c0dea11ec35b42e3301d17"
local historical_grammars = {
    asm = {"839741fef4dab5128952334624905c82b40c7133", "https://github.com/RubixDev/tree-sitter-asm", "mov rax, 7", "program"},
    c = {"f3202ac4f1041e0b0a2b908147d5dd0e951da7b1", "https://github.com/tree-sitter-grammars/tree-sitter-c", "int item = 7;", "translation_unit"},
    cpp = {"c009222808634c1014f82438d4883753516a2c24", "https://github.com/tree-sitter/tree-sitter-cpp", "int item = 7;", "translation_unit"},
    lua = {"10fe0054734eec83049514ea2e718b2a56acd0c9", "https://github.com/tree-sitter-grammars/tree-sitter-lua", "local item = 7", "chunk"},
    python = {"v0.25.0", "https://github.com/tree-sitter/tree-sitter-python", "item = 7", "module"},
}
local langs = {"asm","c","cpp","lua","python"}
local grammar_specs = {}
local api, uv = vim.api, vim.uv or vim.loop
local function join(...) return vim.fs.joinpath(...) end
local function command(args)
    local r = vim.system(args,{text=true}):wait(30000)
    assert(r.code==0, table.concat(args," ") .. ": " .. tostring(r.stderr))
    return vim.trim(r.stdout or "")
end
local function canonical(path)
    local resolved=assert(uv.fs_realpath(path),"missing path "..path)
    resolved=vim.fs.normalize(resolved):gsub("\\","/")
    if vim.fn.has("win32")==1 then resolved=resolved:lower() end
    return resolved
end
local function inside(path, root)
    local a,b=canonical(path),canonical(root)
    return a==b or a:sub(1,#b+1)==b.."/"
end
local function sha256(path)
    local output
    if vim.fn.has("win32")==1 then
        output=command({"certutil","-hashfile",path,"SHA256"})
        for line in output:gmatch("[^\r\n]+") do
            local h=line:gsub("%s","")
            if #h==64 and h:match("^%x+$") then return h:lower() end
        end
    else
        output=command({"sha256sum",path})
        local h=output:match("^(%x+)")
        if h and #h==64 then return h:lower() end
    end
    error("SHA256 unavailable for "..path)
end
local function git(path,...)
    local args={"git","-C",path}
    for _,v in ipairs({...}) do args[#args+1]=v end
    return command(args)
end
local function emit(kind,data)
    print("OBSERVED THUD-SEC-002 "..kind.." "..vim.json.encode(data))
end
local function revision_file(parser, lang)
    local path=join(vim.fs.dirname(vim.fs.dirname(parser)),"parser-info",lang..".revision")
    if vim.fn.filereadable(path)==1 then
        return vim.trim(table.concat(vim.fn.readfile(path),"\n"))
    end
    return "unavailable"
end
local function runtime(label)
    emit(label.."-runtime",{nvim=vim.version(),luajit=jit and jit.version or "unavailable",
        os=uv.os_uname(),executable=vim.v.progpath,executable_sha256=sha256(vim.v.progpath),
        abi_min=vim.treesitter.minimum_language_version,abi_max=vim.treesitter.language_version})
end
local function verify_manager(manager, expected_sha, expected_specs)
    local sha=git(manager,"rev-parse","HEAD")
    local origin=git(manager,"remote","get-url","origin")
    assert(#sha==40 and sha:match("^%x+$"),"manager revision unavailable")
    if expected_sha then
        assert(sha==expected_sha,"manager changed during this evidence run: "..sha)
    end
    assert(origin=="https://github.com/nvim-treesitter/nvim-treesitter" or
        origin=="https://github.com/nvim-treesitter/nvim-treesitter.git" or
        origin=="git@github.com:nvim-treesitter/nvim-treesitter.git",
        "unexpected parser manager origin: "..origin)
    assert(git(manager,"status","--porcelain=v1","--untracked-files=no")=="",
        "tracked parser manager changes")
    emit("manager",{revision=sha,origin=origin,path=manager,tracked_clean=true,
        historical_revision=historical_manager,baseline_changed=sha~=historical_manager})
    local definitions=require("nvim-treesitter.parsers")
    local observed={}
    for _,lang in ipairs(langs) do
        local info=assert(assert(definitions[lang],"manager grammar missing: "..lang).install_info)
        assert(type(info.revision)=="string" and info.revision~=""
            and not info.revision:find("%s"),"unsupported manager revision metadata: "..lang)
        -- The installed official manager is the trust boundary. Accept its
        -- evolving HTTPS grammar origins; do not fetch arbitrary project URLs.
        assert(type(info.url)=="string" and info.url:match("^https://[^%s]+$")
            and not info.url:find("@",1,true),"unsupported manager grammar origin: "..lang)
        local historical=historical_grammars[lang]
        observed[lang]={info.revision,info.url,historical[3],historical[4]}
        emit("grammar-definition",{language=lang,revision=info.revision,origin=info.url,
            historical_revision=historical[1],historical_origin=historical[2],
            baseline_changed=info.revision~=historical[1] or info.url~=historical[2]})
    end
    if expected_specs then
        assert(vim.deep_equal(observed,expected_specs),"manager definitions changed during evidence run")
    end
    grammar_specs=observed
    return sha
end

-- Symbolic tag/branch references are not immutable. Observe their Git
-- targets before and after the fresh install, without imposing old values.
local function resolve_symbolic_revisions()
    local targets={}
    for _,lang in ipairs(langs) do
        local spec=grammar_specs[lang]
        local rev=spec[1]
        if not (#rev==40 and rev:match("^%x+$")) then
            local tag,branch="refs/tags/"..rev,"refs/heads/"..rev
            local refs={}
            local output=command({"git","ls-remote","--exit-code","--",spec[2],
                tag,tag.."^{}",branch})
            for line in output:gmatch("[^\r\n]+") do
                local sha,ref=line:match("^(%x+)%s+(%S+)$")
                if sha and #sha==40 then refs[ref]=sha end
            end
            assert(not (refs[tag] and refs[branch]),"ambiguous symbolic grammar revision: "..lang)
            local target=refs[tag.."^{}"] or refs[tag] or refs[branch]
            assert(target,"unresolved symbolic grammar revision: "..lang)
            targets[lang]={revision=rev,target=target}
            emit("symbolic-revision",{language=lang,revision=rev,target=target,
                tag_object=refs[tag],branch=refs[branch]~=nil})
        end
    end
    return targets
end
local function check_parsers(label, roots, clean_site, fresh_hashes)
    local loader=require("tracker_hud.adapters.loader")
    local readiness=require("tracker_hud.adapters.readiness")
    local loaded=loader.reload({"tracker_hud/adapters"})
    assert(loaded.loaded_count==5 and #loaded.errors==0,"built-in adapter load failed")
    for _,lang in ipairs(langs) do
        local candidates=api.nvim_get_runtime_file("parser/"..lang..".*",true)
        local selected=assert(candidates[1],"missing parser "..lang)
        local trusted=false
        for _,root in ipairs(roots) do if inside(selected,root) then trusted=true end end
        assert(trusted,"parser outside selected trusted roots: "..selected)
        if clean_site then
            local expected=join(clean_site,"parser",lang..".so")
            assert(inside(selected,clean_site) and canonical(selected)==canonical(expected),
                "clean profile parser fallback: "..lang)
        end
        assert(not vim._ts_has_language(lang),"parser preloaded; cannot establish selected origin: "..lang)
        local hash=sha256(selected)
        if fresh_hashes then assert(hash==fresh_hashes[lang],
            "fresh parser bytes changed before load: "..lang) end
        local added,err=vim.treesitter.language.add(lang,{path=selected})
        assert(added,err)
        local info=vim.treesitter.language.inspect(lang)
        local abi=info.abi_version
        assert(type(abi)=="number" and abi>=vim.treesitter.minimum_language_version
            and abi<=vim.treesitter.language_version,"ABI outside runtime support")
        local rev=revision_file(selected,lang)
        if clean_site then assert(rev==grammar_specs[lang][1],"clean install revision marker mismatch: "..lang) end
        local buf=api.nvim_create_buf(false,false)
        api.nvim_buf_set_lines(buf,0,-1,false,{grammar_specs[lang][3]})
        vim.bo[buf].filetype=lang
        local parsed=assert(vim.treesitter.get_parser(buf,lang):parse()[1]):root()
        assert(parsed:type()==grammar_specs[lang][4] and not parsed:has_error(),"grammar control failed: "..lang)
        local status=readiness.inspect(buf)
        assert(status.ready and status.adapter_name==lang,"adapter readiness failed: "..lang)
        emit(label.."-parser",{language=lang,selected=selected,sha256=hash,
            candidates=candidates,abi=abi,metadata=info.metadata or "unavailable",
            manager_expected_revision=grammar_specs[lang][1],manager_expected_origin=grammar_specs[lang][2],
            installed_revision_marker=rev,root=parsed:type(),adapter=status.adapter_name})
        api.nvim_buf_delete(buf,{force=true})
    end
    -- A genuinely absent parser, and a controlled incompatible-ABI diagnostic.
    local missing=api.nvim_create_buf(false,false)
    vim.bo[missing].filetype="trackerhud_absent_grammar_zzzz"
    local status=readiness.inspect(missing)
    assert(not status.ready and not status.parser_available and not status.root_available
        and status.parser_error_kind=="missing_parser"
        and readiness.message(status):find("missing_parser",1,true),
        "missing grammar not diagnosed: "..tostring(status.parser_error_kind))
    emit(label.."-missing",{reason=status.parser_error,kind=status.parser_error_kind})
    api.nvim_buf_delete(missing,{force=true})
    local incompatible=api.nvim_create_buf(false,false)
    vim.bo[incompatible].filetype="lua"
    local original=vim.treesitter.get_parser
    vim.treesitter.get_parser=function(b,...)
        if b==incompatible then error("injected incompatible parser ABI version",0) end
        return original(b,...)
    end
    local ok, bad=pcall(readiness.inspect,incompatible)
    vim.treesitter.get_parser=original
    assert(ok and not bad.ready and bad.parser_error_kind=="incompatible_abi"
        and readiness.message(bad):find("incompatible_abi",1,true))
    emit(label.."-incompatible-diagnostic",{injected=true,reason=bad.parser_error,kind=bad.parser_error_kind})
    api.nvim_buf_delete(incompatible,{force=true})
end
local function run()
    local repo=vim.fn.getcwd()
    local child=vim.env.TRACKER_HUD_PROVENANCE_CHILD
    if child=="1" then
        -- Resolve Windows short names before constructing the install path.
        -- Create the parser directory before registering this runtime root:
        -- Neovim can cache runtime search paths before the installer writes
        -- any libraries. Do not infer file existence from installer success.
        local scratch=vim.fs.normalize(assert(uv.fs_realpath(
            assert(vim.env.TRACKER_HUD_PROVENANCE_ROOT))))
        local manager=assert(vim.env.TRACKER_HUD_PROVENANCE_MANAGER)
        local site=join(scratch,"site")
        vim.fn.mkdir(join(site,"parser"),"p")
        site=vim.fs.normalize(assert(uv.fs_realpath(site)))
        -- Ensure the manager will not touch the real user's cache or install directory.
        vim.fn.mkdir(vim.fn.stdpath("cache"),"p")
        assert(inside(vim.fn.stdpath("cache"),scratch),"cache outside disposable profile")
        vim.opt.runtimepath={repo,manager,vim.env.VIMRUNTIME}
        vim.opt.packpath={}
        local manager_sha=assert(vim.env.TRACKER_HUD_PROVENANCE_MANAGER_SHA)
        local expected_specs=vim.json.decode(assert(vim.env.TRACKER_HUD_PROVENANCE_DEFINITIONS))
        verify_manager(manager,manager_sha,expected_specs)
        runtime("clean")
        emit("clean-toolchain",{tree_sitter=command({"tree-sitter","--version"}),
            git=command({"git","--version"}),tar=command({"tar","--version"}),
            curl=command({"curl","--version"}),cl=vim.fn.exepath("cl"),
            cc=vim.fn.exepath("cc"),gcc=vim.fn.exepath("gcc"),clang=vim.fn.exepath("clang")})
        local symbolic_before=resolve_symbolic_revisions()
        local ts=require("nvim-treesitter")
        ts.setup({install_dir=site})
        local manager_config=require("nvim-treesitter.config")
        local parser_dir=manager_config.get_install_dir("parser")
        local info_dir=manager_config.get_install_dir("parser-info")
        assert(canonical(parser_dir)==canonical(join(site,"parser"))
            and inside(info_dir,site),"manager install directory escaped disposable site")
        emit("clean-install-paths",{site=site,parser_dir=parser_dir,info_dir=info_dir,
            runtimepath=api.nvim_list_runtime_paths()})
        assert(ts.install(langs,{max_jobs=2,summary=true}):wait(300000),
            "clean parser installation failed")
        assert(vim.deep_equal(symbolic_before,resolve_symbolic_revisions()),
            "symbolic grammar revision changed during fresh install")
        verify_manager(manager,manager_sha,expected_specs)
        local fresh_hashes={}
        for _,lang in ipairs(langs) do
            local path=join(parser_dir,lang..".so")
            local stat=uv.fs_stat(path)
            assert(stat and stat.type=="file" and stat.size>0 and inside(path,site),
                "installer reported success but parser file missing/invalid: "..path)
            local rev=revision_file(path,lang)
            assert(rev==grammar_specs[lang][1],"fresh parser revision marker mismatch: "..lang)
            fresh_hashes[lang]=sha256(path)
            emit("clean-installed-file",{language=lang,path=path,bytes=stat.size,
                revision=rev,sha256=fresh_hashes[lang]})
        end
        -- Rebuild the runtime search path after files exist, using the
        -- list setter (not a hand-built option string). Preserve the
        -- original requirement: normal runtimepath discovery must select
        -- the fresh library, never a normal-profile/bundled fallback.
        vim.opt.runtimepath={repo,manager,vim.env.VIMRUNTIME}
        vim.opt.runtimepath={site,repo,manager,vim.env.VIMRUNTIME}
        emit("clean-runtimepath",{paths=api.nvim_list_runtime_paths()})
        for _,lang in ipairs(langs) do
            local candidates=api.nvim_get_runtime_file("parser/"..lang..".*",true)
            emit("clean-discovery",{language=lang,candidates=candidates,
                expected=join(parser_dir,lang..".so")})
            assert(candidates[1] and canonical(candidates[1])==
                canonical(join(parser_dir,lang..".so")),
                "fresh installed parser not first in runtimepath: "..lang)
        end
        check_parsers("clean",{site},site,fresh_hashes)
        verify_manager(manager,manager_sha,expected_specs)
        print("PASS THUD-SEC-002 clean trusted-profile install and five parser controls")
        return
    end
    dofile("tests/test_runtime.lua").use_working_tree()
    local data=vim.fn.stdpath("data")
    local manager=join(data,"lazy","nvim-treesitter")
    vim.opt.runtimepath:append(manager)
    runtime("native")
    local sha=git(repo,"rev-parse","HEAD")
    assert(git(repo,"status","--porcelain=v1")=="","working tree not clean")
    local installed=join(data,"lazy","Tracker_HUD")
    assert(git(installed,"rev-parse","HEAD")==sha,"installed Tracker_HUD SHA differs")
    emit("repository",{working=sha,installed=sha,working_clean=true,
        installed_status=git(installed,"status","--porcelain=v1")})
    for _,name in ipairs({"lazy.nvim","nvim-treesitter","cmp-nvim-lsp","nvim-cmp","nvim-lspconfig","nvim-web-devicons","oil.nvim"}) do
        local dir=join(data,"lazy",name)
        emit("dependency",{name=name,sha=git(dir,"rev-parse","HEAD"),
            origin=git(dir,"remote","get-url","origin"),tracked_status=git(dir,"status","--porcelain=v1","--untracked-files=no")})
    end
    local manager_sha=verify_manager(manager)
    local expected_specs=vim.deepcopy(grammar_specs)
    local roots={vim.env.VIMRUNTIME,manager}
    local site=join(data,"site")
    if vim.fn.isdirectory(site)==1 then roots[#roots+1]=site end
    check_parsers("native",roots)
    local scratch=vim.fn.tempname()
    assert(vim.fn.mkdir(scratch,"p")==1,"cannot create disposable profile")
    scratch=vim.fs.normalize(assert(uv.fs_realpath(scratch)))
    print("OBSERVED THUD-SEC-002 clean-profile scratch="..scratch)
    local result=vim.system({vim.v.progpath,"--headless","-u","NONE","-i","NONE",
        "-c","lua dofile('tests/dependency_provenance_smoke.lua')","-c","qa!"},
        {text=true,cwd=repo,env={TRACKER_HUD_PROVENANCE_CHILD="1",
            TRACKER_HUD_PROVENANCE_ROOT=scratch,TRACKER_HUD_PROVENANCE_MANAGER=manager,
            TRACKER_HUD_PROVENANCE_MANAGER_SHA=manager_sha,
            TRACKER_HUD_PROVENANCE_DEFINITIONS=vim.json.encode(expected_specs),
            XDG_CACHE_HOME=join(scratch,"cache"),XDG_DATA_HOME=join(scratch,"data"),
            XDG_CONFIG_HOME=join(scratch,"config"),XDG_STATE_HOME=join(scratch,"state"),
            NVIM_APPNAME="trackerhud-provenance"}}):wait(360000)
    print(result.stdout or "")
    print(result.stderr or "")
    assert(result.code==0 and ((result.stdout or "")..(result.stderr or "")):
        find("PASS THUD-SEC-002 clean trusted-profile install and five parser controls",1,true),
        "clean profile failed; scratch path (may be removed by Neovim on exit): "..scratch)
    assert(vim.fn.delete(scratch,"rf")==0,"clean profile cleanup failed: "..scratch)
    verify_manager(manager,manager_sha,expected_specs)
    print("PASS THUD-SEC-002 evolving ecosystem provenance and current-manager clean installation")
    print("PASS Tracker_HUD THUD-SEC-002 dependency provenance smoke")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL Tracker_HUD THUD-SEC-002: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
