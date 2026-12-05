-- Checkpoint 318: actual manual command, active config, combined projection.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local tracker=require("tracker_hud")
    local context=require("tracker_hud.context")
    local renderer=require("tracker_hud.hud_sections")
    local inspect=require("tracker_hud.inspect_mode")
    local state=require("tracker_hud.state")
    local notices={}
    local original_notify=vim.notify
    vim.notify=function(message,level)
        notices[#notices+1]={message=message,level=level}
    end
    local dir=vim.fn.tempname()
    assert(vim.fn.mkdir(dir,"p")==1)
    local ok,err=pcall(function()
        local function setup(prefix)
            tracker.setup({namespace={prefix=prefix},keymaps={enabled=false},
                visual_language={mode="plain"},analysis={source_evidence_review=true}})
            -- Isolate explicit commands from unrelated automatic refreshes.
            vim.api.nvim_clear_autocmds({group="CodeBlockHUD"})
        end
        setup("Hud")
        assert(vim.fn.exists(":HudCapture")==2)
        assert(package.loaded["tracker_hud.analysis_export"]==nil,
            "setup eagerly loaded exporter")
        local exporter=require("tracker_hud.analysis_export")
        local orig_export=exporter.capture_current
        local orig_context,orig_build=context.get_cursor_context,renderer.build
        local captures,collections,builds=0,0,0
        local expected_path,expected_text
        exporter.capture_current=function(path,config,opts)
            captures=captures+1
            assert(path==expected_path,"filename changed")
            assert(config.visual_language.mode=="plain"
                and config.analysis.source_evidence_review==true,"active config lost")
            assert(opts.include_scope==true and opts.include_low_level==true
                and opts.include_rendered_text==expected_text
                and opts.inspect_mode==inspect.get_mode(),"capture options changed")
            return orig_export(path,config,opts)
        end
        context.get_cursor_context=function(...)
            collections=collections+1
            return orig_context(...)
        end
        renderer.build=function(...)
            builds=builds+1
            return orig_build(...)
        end
        local function group(s,id)
            for _,g in ipairs(s.sections) do if g.id==id then return g end end
        end
        local function describe_groups(s)
            local counts={}
            for _,g in ipairs(s.sections) do
                counts[#counts+1]=g.id.."="..#g.records
            end
            return table.concat(counts,",")
        end
        local function record_count(s,id,expected)
            local g=assert(group(s,id),"missing capture group: "..id)
            assert(#g.records==expected,id..": expected "..expected
                .." records, got "..#g.records)
        end
        local function read(path)
            local f=assert(io.open(path,"rb"))
            local payload=assert(f:read("*a"))
            assert(f:close())
            return payload
        end
        local function invoke(prefix,path,text,success)
            expected_path,expected_text=path,text
            local win=vim.api.nvim_get_current_win()
            local buf=vim.api.nvim_get_current_buf()
            local pos=vim.api.nvim_win_get_cursor(win)
            local tick=vim.api.nvim_buf_get_changedtick(buf)
            local prior_context=state.source_context
            local prior_inspect=inspect.get_mode()
            local n,c,b=captures,collections,builds
            local count=#notices
            vim.cmd(prefix.."Capture"..(text and "!" or "").." "..path)
            assert(#notices==count+1,"missing command result")
            local notice=notices[#notices]
            assert(notice.level==(success and vim.log.levels.INFO or vim.log.levels.WARN),
                notice.message)
            assert(captures==n+1 and collections==c+1 and builds==b+1,
                "capture must use one collection and model build")
            assert(vim.api.nvim_get_current_win()==win
                and vim.api.nvim_get_current_buf()==buf
                and vim.deep_equal(vim.api.nvim_win_get_cursor(win),pos)
                and vim.api.nvim_buf_get_changedtick(buf)==tick
                and state.source_context==prior_context and inspect.get_mode()==prior_inspect,
                "capture altered source or published HUD context")
            if success then
                local payload=read(path)
                assert(notice.message:find(tostring(#payload).." bytes",1,true))
                local s=vim.json.decode(payload)
                assert(s.schema_version==1 and s.source.buffer_id==buf
                    and s.source.changedtick==tick and s.cursor.line==pos[1]
                    and s.cursor.byte_column==pos[2])
                assert(group(s,"scope") and group(s,"scope_members")
                    and group(s,"scope_members_selection"))
                for _,g in ipairs(s.sections) do
                    local auxiliary=g.id=="source_memory" or g.id=="source_memory_operands"
                        or g.id=="scope_members_selection" or g.id=="registers_before_current_line"
                    assert((g.rendered_lines~=nil)==(text and not auxiliary),
                        "optional rendered text mismatch: "..g.id)
                end
                return s,payload
            end
            assert(notice.message:find("exclusive create failed",1,true),notice.message)
        end
        -- Configured Neovim may start in a nonmodifiable dashboard or HUD.
        -- Own a new normal source buffer; never repurpose the startup buffer.
        local function source_buffer(lang,lines,pos)
            local buf=vim.api.nvim_create_buf(false,true)
            vim.bo[buf].buftype=""
            vim.bo[buf].modifiable=true
            vim.api.nvim_buf_set_lines(buf,0,-1,false,lines)
            vim.api.nvim_set_current_buf(buf)
            vim.bo[buf].filetype=lang
            assert(vim.api.nvim_get_current_buf()==buf
                and vim.bo[buf].buftype==""
                and vim.bo[buf].modifiable
                and not vim.b[buf].tracker_hud_panel
                and not require("tracker_hud.hud").is_panel_buffer(buf),
                "fixture did not acquire its own source buffer")
            vim.api.nvim_win_set_cursor(0,pos)
            return buf
        end
        local startup=vim.api.nvim_get_current_buf()
        local buf=source_buffer("c",{
            "void example(void *ptr) {",
            "    ptr = malloc(16);",
            "    free(ptr);",
            "}",
        },{3,4})
        assert(buf~=startup,"fixture reused startup buffer")
        print("PASS dedicated modifiable C source fixture")
        local path=(dir.."/c snapshot.json"):gsub("\\","/")
        local s,payload=invoke("Hud",path,false,true)
        print("OBSERVED command c evidence: adapter="..s.source.adapter
            .." "..describe_groups(s))
        assert(s.source.adapter=="c","C adapter mismatch")
        record_count(s,"source_memory",2)
        -- C declares persistent inspection surfaces, not machine state.
        -- Full capture preserves the declared groups as empty arrays.
        record_count(s,"registers",0)
        record_count(s,"registers_before_current_line",0)
        record_count(s,"stack",0)
        assert(not group(s,"source_memory_operands"),"unexpected ASM operands in C")
        for _,id in ipairs({"registers","registers_before_current_line","stack"}) do
            assert(payload:find('"id":"'..id..'","records":[]',1,true),
                id..": empty records not encoded as an array")
        end
        local expected={"source_memory","scope","scope_members","scope_members_selection",
            "registers","registers_before_current_line","events","stack","heap","warnings"}
        assert(#s.sections==#expected,"C capture group count mismatch")
        for i,id in ipairs(expected) do
            assert(s.sections[i].id==id,"C capture group order mismatch at "..i)
        end
        print("PASS C persistent inspection groups retain empty machine-state evidence")
        invoke("Hud",path,true,false)
        assert(read(path)==payload,"bang overwrote existing file")
        print("OBSERVED command c: groups="..#s.sections.." bytes="..#payload)
        print("PASS manual capture literal filename, active config and exclusive create")
        setup("Tutor")
        assert(vim.fn.exists(":HudCapture")==0 and vim.fn.exists(":TutorCapture")==2)
        local asm_buf=source_buffer("asm",{
            "bits 64","mov rax, 42","push rax","pop rdx","mov rbp, 0x1000",
            "mov rdi, [rbp + 8]",
        },{6,0})
        assert(asm_buf~=buf and asm_buf~=startup,"fixture reused source buffer")
        print("PASS dedicated modifiable ASM source fixture")
        local asm_path=(dir.."/asm with text.json"):gsub("\\","/")
        local asm,bytes=invoke("Tutor",asm_path,true,true)
        print("OBSERVED command asm evidence: adapter="..asm.source.adapter
            .." "..describe_groups(asm))
        assert(asm.source.adapter=="asm","ASM adapter mismatch")
        record_count(asm,"registers",50)
        record_count(asm,"registers_before_current_line",50)
        record_count(asm,"stack",6)
        record_count(asm,"source_memory_operands",1)
        print("OBSERVED command asm: groups="..#asm.sections.." bytes="..#bytes)
        print("PASS combined scope/low-level capture and optional section-model text")
        local rejected=(dir.."/rejected.json"):gsub("\\","/")
        local n,c,b=captures,collections,builds
        local special=vim.api.nvim_create_buf(false,true)
        vim.api.nvim_set_current_buf(special)
        assert(vim.bo[special].buftype=="nofile")
        vim.cmd("TutorCapture "..rejected)
        assert(notices[#notices].level==vim.log.levels.WARN
            and notices[#notices].message:find("requires a source buffer",1,true))
        assert(captures==n and collections==c and builds==b
            and vim.fn.filereadable(rejected)==0)
        vim.api.nvim_set_current_buf(asm_buf)
        vim.api.nvim_buf_delete(special,{force=true})
        assert(not pcall(vim.cmd,"TutorCapture"),"missing filename accepted")
        assert(captures==n and collections==c and builds==b)
        setup("Hud")
        assert(vim.fn.exists(":TutorCapture")==0 and vim.fn.exists(":HudCapture")==2)
        exporter.capture_current=orig_export
        context.get_cursor_context,renderer.build=orig_context,orig_build
        vim.api.nvim_buf_delete(buf,{force=true})
        vim.api.nvim_buf_delete(asm_buf,{force=true})
        print("PASS manual capture namespace lifecycle, required filename and special-buffer rejection")
    end)
    vim.notify=original_notify
    vim.fn.delete(dir,"rf")
    assert(ok,err)
    print("PASS Tracker_HUD manual analysis capture command smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL manual analysis capture command: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
