-- Checkpoint 326: public single-cursor files vs public range-session files.
-- Run -u NONE; allow the standard installed Lazy parser root, not its config.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root)==1 then
        vim.opt.runtimepath:append(parser_root)
    end
    local tracker=require("tracker_hud")
    local context=require("tracker_hud.context")
    local renderer=require("tracker_hud.hud_sections")
    local hud=require("tracker_hud.hud")
    local state=require("tracker_hud.state")
    local inspect=require("tracker_hud.inspect_mode")
    local prefix="RecorderGate"
    tracker.setup({namespace={prefix=prefix},keymaps={enabled=false},
        visual_language={mode="plain"},analysis={source_evidence_review=true}})
    vim.api.nvim_clear_autocmds({group="CodeBlockHUD"})
    local commands=vim.api.nvim_get_commands({builtin=false})
    for _,suffix in ipairs({"Capture","Record","RecordCancel"}) do
        assert(commands[prefix..suffix],"missing command "..prefix..suffix)
    end
    assert(not package.loaded["tracker_hud.analysis_range"]
        and not package.loaded["tracker_hud.analysis_export"],
        "setup eagerly loaded recorder")
    print("OBSERVED integrated setup source: "..debug.getinfo(tracker.setup,"S").source)
    local capture=require("tracker_hud.analysis_capture")
    local exporter=require("tracker_hud.analysis_export")
    local range=require("tracker_hud.analysis_range")
    local original_notify=vim.notify
    local original_context,original_build=context.get_cursor_context,renderer.build
    local original_capture,original_encode=capture.capture_current,exporter.encode
    local original_render=hud.render
    local notices={}
    local work
    local function counted(name,fn)
        return function(...)
            if work then work[name]=work[name]+1 end
            return fn(...)
        end
    end
    vim.notify=function(message,level)
        notices[#notices+1]={message=message,level=level}
    end
    context.get_cursor_context=counted("context",original_context)
    renderer.build=counted("model",original_build)
    capture.capture_current=counted("capture",original_capture)
    exporter.encode=counted("encode",original_encode)
    hud.render=counted("panel",original_render)
    local dir=vim.fn.tempname():gsub("\\","/")
    local buffers={}
    local function read(path)
        local f=assert(io.open(path,"rb"))
        local bytes=assert(f:read("*a"))
        assert(f:close())
        return bytes
    end
    local function group(s,id)
        for _,g in ipairs(s.sections) do
            if g.id==id then return g end
        end
    end
    local function invoke(command,count,message)
        work={context=0,model=0,capture=0,encode=0,panel=0}
        local n=#notices
        vim.cmd(command)
        assert(#notices==n+1,"unexpected notification count: "..command)
        local notice=notices[#notices]
        assert(notice.level==vim.log.levels.INFO
            and notice.message:find(message,1,true),notice.message)
        for _,key in ipairs({"context","model","capture","encode"}) do
            assert(work[key]==count,key.." work mismatch: "..command
                .." expected="..count.." actual="..work[key])
        end
        assert(work.panel==0,"recorder rendered a panel")
        work=nil
        return notice.message
    end
    local function exercise()
        assert(vim.fn.mkdir(dir,"p")==1)
        local fixtures={
            {lang="lua",lines={"local function example(value)",
                "    local result = value + 1","    return result","end","-- outside","-- tail"}},
            {lang="python",lines={"def example(value):",
                "    result = value + 1","    return result","# outside","# next","# tail"}},
            {lang="c",lines={"void example(void *ptr) {",
                "    ptr=malloc(16);","    free(ptr);","}","// outside","// tail"}},
            {lang="cpp",lines={"void example(int *ptr) {",
                "    ptr = new int(7);","    delete ptr;","}","// outside","// tail"}},
            {lang="asm",lines={"bits 64","mov rax, 42","push rax",
                "pop rdx","mov rbp, 0x1000","mov rdi, [rbp + 8]"}},
        }
        local cases,samples=0,0
        for _,fixture in ipairs(fixtures) do
            local lang=fixture.lang
            local buf=vim.api.nvim_create_buf(false,true)
            buffers[#buffers+1]=buf
            vim.bo[buf].buftype=""
            vim.bo[buf].modifiable=true
            vim.api.nvim_buf_set_lines(buf,0,-1,false,fixture.lines)
            vim.api.nvim_set_current_buf(buf)
            vim.bo[buf].filetype=lang
            vim.wo.foldenable=false
            vim.wo.scrolloff=0
            local parser_files=vim.api.nvim_get_runtime_file("parser/"..lang..".*",true)
            print("OBSERVED integrated parser "..lang..": "..table.concat(parser_files,", "))
            local parser=vim.treesitter.get_parser(buf,lang)
            assert(parser and parser:parse()[1],"missing parser: "..lang)
            vim.api.nvim_win_set_cursor(0,{6,2})
            local win=vim.api.nvim_get_current_win()
            local tick=vim.api.nvim_buf_get_changedtick(buf)
            local view=vim.fn.winsaveview()
            local prior=state.source_context
            local inspect_before=inspect.get_mode()
            local function restored()
                assert(vim.api.nvim_get_current_win()==win
                    and vim.api.nvim_get_current_buf()==buf
                    and vim.api.nvim_buf_get_changedtick(buf)==tick
                    and vim.deep_equal(vim.fn.winsaveview(),view)
                    and state.source_context==prior and inspect.get_mode()==inspect_before,
                    "source/view/HUD identity changed: "..lang)
                assert(not range.cancel() and not range.suppress_refresh(),"recorder left active")
            end
            local function positions(motion)
                if motion=="lines" then return {{2,0},{3,0}} end
                vim.api.nvim_win_set_cursor(win,{2,0})
                local result={}
                for _=1,128 do
                    local pos=vim.api.nvim_win_get_cursor(win)
                    result[#result+1]=pos
                    vim.cmd("normal! "..motion)
                    local next_pos=vim.api.nvim_win_get_cursor(win)
                    if next_pos[1]>3 or vim.deep_equal(pos,next_pos) then
                        vim.fn.winrestview(view)
                        restored()
                        return result
                    end
                    assert(next_pos[1]>pos[1] or
                        (next_pos[1]==pos[1] and next_pos[2]>pos[2]),"non-forward motion")
                end
                error("native position enumeration exceeded fixture bound")
            end
            for _,motion in ipairs({"lines","w","W"}) do
                local pos_list=positions(motion)
                for _,with_text in ipairs({false,true}) do
                    local label=lang.."_"..motion..(with_text and "_text" or "_bare")
                    local bang=with_text and "!" or ""
                    local entries={}
                    local source,targets
                    for i,pos in ipairs(pos_list) do
                        vim.api.nvim_win_set_cursor(win,pos)
                        local path=dir.."/"..label.."_"..i..".json"
                        local message=invoke(prefix.."Capture"..bang.." "..path,1,"captured ")
                        local bytes=read(path)
                        assert(message:find(#bytes.." bytes",1,true))
                        assert(bytes:sub(-1)=="\n","snapshot LF missing")
                        local s=vim.json.decode(bytes)
                        assert(s.schema=="tracker_hud.analysis_snapshot" and s.schema_version==1
                            and s.source.adapter==lang and s.source.filetype==lang
                            and s.source.buffer_id==buf and s.source.changedtick==tick
                            and s.cursor.line==pos[1] and s.cursor.byte_column==pos[2],
                            "manual snapshot identity mismatch: "..label)
                        if source then
                            assert(vim.deep_equal(source,s.source) and vim.deep_equal(targets,s.targets))
                        else source,targets=s.source,s.targets end
                        assert(group(s,"scope") and group(s,"scope_members")
                            and group(s,"scope_members_selection"),"missing scope evidence: "..label)
                        if lang=="asm" then
                            assert(group(s,"registers") and group(s,"registers_before_current_line")
                                and group(s,"stack") and group(s,"source_memory_operands"),
                                "missing ASM evidence: "..label)
                        elseif lang=="c" or lang=="cpp" then
                            assert(group(s,"source_memory"),"missing C-family evidence: "..label)
                        end
                        for _,g in ipairs(s.sections) do
                            local auxiliary=g.id=="source_memory" or g.id=="source_memory_operands"
                                or g.id=="scope_members_selection" or g.id=="registers_before_current_line"
                            assert((g.rendered_lines~=nil)==(with_text and not auxiliary),
                                "text opt-in mismatch: "..label.." "..g.id)
                        end
                        assert(vim.api.nvim_get_current_win()==win
                            and vim.api.nvim_get_current_buf()==buf
                            and vim.deep_equal(vim.api.nvim_win_get_cursor(win),pos)
                            and vim.api.nvim_buf_get_changedtick(buf)==tick,
                            "manual capture displaced source")
                        entries[i]='{"sequence":'..i..',"snapshot":'..bytes:sub(1,-2).."}"
                        assert(vim.fn.delete(path)==0,"manual temporary file cleanup failed")
                    end
                    vim.fn.winrestview(view)
                    restored()
                    -- Assemble the documented envelope independently of the
                    -- session implementation; compare the actual published bytes.
                    local expected='{"schema":"tracker_hud.analysis_session","schema_version":1,"samples":['
                        ..table.concat(entries,",")..'],"sample_count":'..#pos_list..',"status":"complete"}\n'
                    local path=dir.."/"..label.." session.json"
                    local message=invoke("2,3"..prefix.."Record"..bang.." "..motion.." "..path,
                        #pos_list,"recording complete:")
                    local actual=read(path)
                    assert(actual==expected,"manual/range bytes differ: "..label
                        .." expected="..#expected.." actual="..#actual)
                    assert(message:find(#actual.." bytes",1,true)
                        and message:find(#pos_list.." samples",1,true))
                    restored()
                    assert(vim.fn.delete(path)==0,"session temporary file cleanup failed")
                    cases=cases+1
                    samples=samples+#pos_list
                    print("OBSERVED integrated recorder "..lang.." motion="..motion
                        .." text="..tostring(with_text).." samples="..#pos_list
                        .." bytes="..#actual.." parity=exact")
                end
            end
            vim.api.nvim_buf_delete(buf,{force=true})
            print("PASS integrated public Capture/Record parity: "..lang)
        end
        assert(cases==30)
        print("OBSERVED integrated totals: adapters=5 cases="..cases.." paired_samples="..samples)
        print("PASS independent native positions, exact public file parity and one context/model/capture/encode per sample")
        print("PASS source/view restoration, idle guard and no panel publication")
    end
    local ok,err=pcall(exercise)
    vim.notify=original_notify
    context.get_cursor_context,renderer.build=original_context,original_build
    capture.capture_current,exporter.encode=original_capture,original_encode
    hud.render=original_render
    for _,buf in ipairs(buffers) do
        if vim.api.nvim_buf_is_valid(buf) then pcall(vim.api.nvim_buf_delete,buf,{force=true}) end
    end
    vim.fn.delete(dir,"rf")
    assert(ok,err)
    print("PASS Tracker_HUD integrated analysis recorder smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL integrated analysis recorder: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
