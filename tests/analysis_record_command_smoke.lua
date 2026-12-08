-- Checkpoint 325: actual namespaced Ex range and cancellation commands.
-- Run with -u NONE: own setup and real C parser, no installed startup copy.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local tracker=require("tracker_hud")
    local inspect=require("tracker_hud.inspect_mode")
    local state=require("tracker_hud.state")
    local notices={}
    local original_notify=vim.notify
    vim.notify=function(message,level)
        notices[#notices+1]={message=message,level=level}
    end
    local dir=vim.fn.tempname():gsub("\\","/")
    assert(vim.fn.mkdir(dir,"p")==1)
    local function read(path)
        local f=assert(io.open(path,"rb"))
        local bytes=assert(f:read("*a"))
        assert(f:close())
        return bytes
    end
    local function notice(level,fragment)
        local n=assert(notices[#notices])
        assert(n.level==level and n.message:find(fragment,1,true),n.message)
    end
    -- Check exact registered names, not the command abbreviation resolver.
    local function commands(prefix, present)
        local registered=vim.api.nvim_get_commands({builtin=false})
        for _,suffix in ipairs({"Record","RecordCancel","Capture"}) do
            local name=prefix..suffix
            local actual=registered[name]~=nil
            print("OBSERVED command registration: "..name.." registered="..tostring(actual)
                .." exists="..tostring(vim.fn.exists(":"..name)))
            assert(actual==present,"exact command registration mismatch: "..name
                .." expected="..tostring(present).." actual="..tostring(actual)
                .." setup_source="..tostring(debug.getinfo(tracker.setup,"S").source))
        end
    end
    local function setup(prefix)
        tracker.setup({namespace={prefix=prefix},keymaps={enabled=false},
            visual_language={mode="plain"},analysis={source_evidence_review=true}})
        vim.api.nvim_clear_autocmds({group="CodeBlockHUD"})
    end
    local ok,err=pcall(function()
        setup("Hud")
        print("OBSERVED command setup source: "..tostring(debug.getinfo(tracker.setup,"S").source))
        commands("Hud",true)
        assert(not package.loaded["tracker_hud.analysis_range"]
            and not package.loaded["tracker_hud.analysis_file"])
        vim.cmd("HudRecordCancel")
        notice(vim.log.levels.INFO,"no active recording")
        assert(not package.loaded["tracker_hud.analysis_range"])
        local buf=vim.api.nvim_create_buf(false,true)
        vim.bo[buf].buftype=""
        vim.bo[buf].modifiable=true
        vim.api.nvim_buf_set_lines(buf,0,-1,false,{"void example(void *ptr) {",
            "    ptr=malloc(16);","    free(ptr);","}","// outside","// tail"})
        vim.api.nvim_set_current_buf(buf)
        vim.bo[buf].filetype="c"
        vim.wo.foldenable=false
        vim.wo.scrolloff=0
        vim.api.nvim_win_set_cursor(0,{6,3})
        local win=vim.api.nvim_get_current_win()
        local tick=vim.api.nvim_buf_get_changedtick(buf)
        local view=vim.fn.winsaveview()
        local context_before=state.source_context
        local inspect_before=inspect.get_mode()
        local function restored()
            assert(vim.api.nvim_get_current_win()==win and vim.api.nvim_get_current_buf()==buf
                and vim.api.nvim_buf_get_changedtick(buf)==tick
                and vim.deep_equal(vim.fn.winsaveview(),view)
                and state.source_context==context_before and inspect.get_mode()==inspect_before)
        end
        local invalid=dir.."/invalid.json"
        vim.cmd("HudRecord lines "..invalid)
        notice(vim.log.levels.WARN,"usage:")
        vim.cmd("2,3HudRecord bad "..invalid)
        notice(vim.log.levels.WARN,"usage:")
        vim.cmd("2,3HudRecord w")
        notice(vim.log.levels.WARN,"usage:")
        assert(not pcall(vim.cmd,"2,3HudRecord"))
        assert(not package.loaded["tracker_hud.analysis_range"] and vim.fn.filereadable(invalid)==0)
        restored()
        local range=require("tracker_hud.analysis_range")
        local capture=require("tracker_hud.analysis_capture")
        local exporter=require("tracker_hud.analysis_export")
        local orig_lines,orig_words,orig_capture,orig_encode=
            range.write_lines,range.write_words,capture.capture_current,exporter.encode
        local expected_motion,expected_path,expected_text,expected_first,expected_last
        local writes,captures,encodes=0,0,0
        local function wrap(fn,motion)
            return function(first,last,path,config,opts)
                writes=writes+1
                assert(first==expected_first and last==expected_last and path==expected_path
                    and (motion or opts.motion)==expected_motion)
                assert(config.visual_language.mode=="plain"
                    and config.analysis.source_evidence_review==true
                    and opts.cooperate==true and opts.include_rendered_text==expected_text
                    and opts.inspect_mode==inspect.get_mode())
                return fn(first,last,path,config,opts)
            end
        end
        range.write_lines=wrap(orig_lines,"lines")
        range.write_words=wrap(orig_words,nil)
        capture.capture_current=function(...) captures=captures+1; return orig_capture(...) end
        exporter.encode=function(...) encodes=encodes+1; return orig_encode(...) end
        local function invoke(prefix,first,last,motion,path,text,status,range_spec)
            expected_first,expected_last,expected_motion,expected_path,expected_text=
                first,last,motion,path,text
            local w,c,e,n=writes,captures,encodes,#notices
            vim.cmd((range_spec or (first..","..last))..prefix.."Record"
                ..(text and "!" or "").." "..motion.." "..path)
            assert(writes==w+1 and #notices>=n+1)
            notice(status=="complete" and vim.log.levels.INFO or vim.log.levels.WARN,
                "recording "..status..":")
            local bytes=read(path)
            local s=vim.json.decode(bytes)
            assert(s.schema=="tracker_hud.analysis_session" and s.status==status
                and #s.samples==s.sample_count and captures-c==s.sample_count
                and encodes-e==s.sample_count and s.sample_count>0)
            assert(notices[#notices].message:find(s.sample_count.." samples",1,true)
                and notices[#notices].message:find(#bytes.." bytes",1,true))
            for i,entry in ipairs(s.samples) do
                local snap=entry.snapshot
                assert(entry.sequence==i and snap.source.buffer_id==buf
                    and snap.source.changedtick==tick and snap.cursor.line>=first
                    and snap.cursor.line<=last)
                if motion=="lines" then
                    assert(snap.cursor.line==first+i-1 and snap.cursor.byte_column==0)
                end
                local found=false
                for _,g in ipairs(snap.sections) do
                    if g.id=="scope" then
                        assert((g.rendered_lines~=nil)==text)
                        found=true
                    end
                end
                assert(found,"scope projection absent")
            end
            restored()
            assert(not range.cancel() and not range.suppress_refresh())
            return s,bytes
        end
        local function exercise()
            local lines=dir.."/line recording.json"
            local s,bytes=invoke("Hud",2,3,"lines",lines,false,"complete")
            assert(s.sample_count==2)
            expected_text=true
            vim.cmd("2,3HudRecord! lines "..lines)
            notice(vim.log.levels.WARN,"exclusive create failed")
            assert(read(lines)==bytes)
            restored()
            local w=invoke("Hud",2,3,"w",dir.."/words.json",false,"complete")
            local W=invoke("Hud",2,3,"W",dir.."/big words.json",true,"complete")
            assert(w.sample_count>W.sample_count and W.sample_count>2)
            local one=invoke("Hud",2,2,"lines",dir.."/single.json",false,"complete","2")
            assert(one.sample_count==1)
            local whole=invoke("Hud",1,6,"lines",dir.."/whole.json",false,"complete","%")
            assert(whole.sample_count==6)
            print("PASS public native ranges, literal paths, lines/w/W, bang and exact per-sample work")

            -- Exercise the real cancel command through a scheduled callback,
            -- not simulated interactive typing or an assumed keyboard event.
            local cancel_ran=false
            vim.schedule(function()
                vim.cmd("HudRecordCancel")
                notice(vim.log.levels.INFO,"cancellation requested")
                cancel_ran=true
            end)
            local cancelled=invoke("Hud",2,3,"lines",dir.."/cancelled.json",false,"cancelled")
            assert(cancel_ran and cancelled.sample_count==1)
            vim.cmd("HudRecordCancel")
            notice(vim.log.levels.INFO,"no active recording")
            local restarted=invoke("Hud",2,3,"lines",dir.."/restart.json",false,"complete")
            assert(restarted.sample_count==2)
            print("PASS public scheduled cancellation, partial publication and restart")

            -- THUD-SEC-003: both public commands, with and without bang,
            -- must preserve an arbitrary non-Recorder binary file.
            local uv=vim.uv or vim.loop
            local sentinel=dir.."/unrelated sentinel.bin"
            local sentinel_bytes="Not a Recorder file\0\255\r\n"
            local f=assert(io.open(sentinel,"wb"))
            assert(f:write(sentinel_bytes))
            assert(f:close())
            for _,bang in ipairs({"","!"}) do
                vim.cmd("HudCapture"..bang.." "..sentinel)
                notice(vim.log.levels.WARN,"capture failed: export exclusive create failed")
                assert(read(sentinel)==sentinel_bytes)
                restored()
                expected_first,expected_last,expected_motion,expected_path,expected_text=
                    2,3,"lines",sentinel,bang=="!"
                vim.cmd("2,3HudRecord"..bang.." lines "..sentinel)
                notice(vim.log.levels.WARN,"recording failed: export exclusive create failed")
                assert(read(sentinel)==sentinel_bytes)
                restored()
                assert(not range.cancel() and not range.suppress_refresh())
            end
            -- Public cleanup warning: short write is injected, but the ten
            -- bytes really exist on disk. Simulate unlink failure only for
            -- this disposable destination; restore hooks even on error.
            local partial=dir.."/partial.json"
            local real_write,real_unlink=uv.fs_write,uv.fs_unlink
            uv.fs_write=function(fd,data,offset)
                return real_write(fd,data:sub(1,10),offset)
            end
            uv.fs_unlink=function(path)
                if path==partial then return nil,"injected cleanup failure" end
                return real_unlink(path)
            end
            local injected_ok,injected_err=pcall(vim.cmd,"HudCapture "..partial)
            uv.fs_write,uv.fs_unlink=real_write,real_unlink
            assert(injected_ok,injected_err)
            notice(vim.log.levels.WARN,"capture failed: export failed; partial file cleanup failed")
            assert(#read(partial)==10 and read(sentinel)==sentinel_bytes)
            assert(uv.fs_unlink(partial) and not uv.fs_stat(partial))
            restored()
            vim.cmd("HudCapture "..partial)
            notice(vim.log.levels.INFO,"captured ")
            local recovered=vim.json.decode(read(partial))
            assert(recovered.schema=="tracker_hud.analysis_snapshot"
                and recovered.schema_version==1 and recovered.source.buffer_id==buf
                and recovered.source.changedtick==tick)
            restored()
            print("OBSERVED THUD-SEC-003 public "..vim.json.encode({
                capture_no_overwrite=2,record_no_overwrite=2,
                sentinel_bytes=#sentinel_bytes,cleanup_warning=true,
                injected_partial_bytes=10,cleanup_retry=true,
                cancelled_samples=cancelled.sample_count,restarted_samples=restarted.sample_count}))
            print("PASS THUD-SEC-003 public Capture/Record bang, cleanup warning and recovery")


            -- Reconfiguration occurs only while idle.
            setup("Tutor")
            commands("Hud",false)
            commands("Tutor",true)
            context_before=state.source_context
            inspect_before=inspect.get_mode()
            view=vim.fn.winsaveview()
            invoke("Tutor",2,3,"lines",dir.."/renamed.json",false,"complete")
            local special=vim.api.nvim_create_buf(false,true)
            vim.api.nvim_set_current_buf(special)
            local before=writes
            vim.cmd("1TutorRecord lines "..invalid)
            notice(vim.log.levels.WARN,"requires a source buffer")
            assert(writes==before and vim.fn.filereadable(invalid)==0)
            vim.api.nvim_set_current_buf(buf)
            vim.api.nvim_buf_delete(special,{force=true})
            setup("Hud")
            commands("Tutor",false)
            commands("Hud",true)
            print("PASS namespace lifecycle, idle cancellation, invalid requests and special-buffer rejection")
        end
        local passed,problem=pcall(exercise)
        range.write_lines,range.write_words,capture.capture_current,exporter.encode=
            orig_lines,orig_words,orig_capture,orig_encode
        vim.api.nvim_buf_delete(buf,{force=true})
        assert(passed,problem)
    end)
    vim.notify=original_notify
    vim.fn.delete(dir,"rf")
    assert(ok,err)
    print("PASS Tracker_HUD analysis record command smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis record command: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
