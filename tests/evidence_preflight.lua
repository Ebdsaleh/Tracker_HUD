-- Isolated toolchain admission. Source examples are parsed, never executed.
local function run()
    local version=vim.version()
    assert(version.major==0 and version.minor==12 and version.patch==2,
        "This evidence profile requires Neovim 0.12.2; no automatic install is permitted")
    local examples={lua="local x=1",c="int x;",cpp="int f(){return 1;}",python="x=1"}
    local info={version=version,runtime=vim.env.VIMRUNTIME,data=vim.fn.stdpath('data'),
        config=vim.fn.stdpath('config'),state=vim.fn.stdpath('state'),cache=vim.fn.stdpath('cache'),
        abi=vim.treesitter.language_version,minimum_abi=vim.treesitter.minimum_language_version,
        parsers={}}
    for language in (vim.env.TRACKER_HUD_EVIDENCE_LANGUAGES or 'lua'):gmatch('[^,]+') do
        assert(examples[language],"Undeclared parser profile")
        local paths=vim.api.nvim_get_runtime_file('parser/'..language..'.*',true)
        local selected=assert(paths[1],"Missing required isolated parser: "..language)
        assert(vim.treesitter.language.add(language,{path=selected}),"Parser load failed: "..language)
        local parser=vim.treesitter.get_string_parser(examples[language],language)
        assert(not assert(parser:parse()[1]):root():has_error(),"Parser admission source failed: "..language)
        local shape=vim.treesitter.language.inspect(language)
        info.parsers[#info.parsers+1]={language=language,path=selected,candidates=paths,
            abi_version=shape.abi_version,metadata=shape.metadata,state_count=shape.state_count}
    end
    io.stdout:write(vim.json.encode(info)..'\n')
end
local ok,err=xpcall(run,debug.traceback)
if not ok then io.stderr:write(tostring(err)..'\n');vim.cmd('cquit 2') else vim.cmd('qa!') end
