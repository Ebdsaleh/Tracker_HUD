-- Checkpoint 324: shared exclusive publication and guarded range files.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local snapshot=require("tracker_hud.analysis_snapshot")
    local export=require("tracker_hud.analysis_export")
    local sessions=require("tracker_hud.analysis_session")
    local uv=vim.uv or vim.loop
    assert(package.loaded["tracker_hud.analysis_file"]==nil,"eager file sink")
    local function sample()
        return assert(snapshot.new({
            source={buffer_id=1,changedtick=2,filetype="fixture",adapter="fixture"},
            cursor={line=1,byte_column=0},targets={},sections={{id="empty",records={}}},
        }))
    end
    local dir=vim.fn.tempname()
    assert(vim.fn.mkdir(dir,"p")==1)
    local function read(path)
        local f=assert(io.open(path,"rb"))
        local data=assert(f:read("*a"))
        assert(f:close())
        return data
    end
    local function reject(result,reason,expected)
        assert(result==nil and reason==expected,tostring(reason).." expected "..expected)
    end
    local function exercise()
        local path=dir.."/session.json"
        local s=assert(sessions.new())
        assert(s.append(sample()))
        local result,why=s.write(path)
        reject(result,why,"session not sealed")
        assert(not uv.fs_stat(path) and s.status().status=="open")
        local payload=assert(s.finish("complete"))
        local info=assert(s.write(path))
        assert(info.status=="complete" and info.sample_count==1 and info.bytes==#payload
            and read(path)==payload)
        local no,err=s.write(path)
        reject(no,err,"export exclusive create failed")
        assert(read(path)==payload)
        no,err=export.write(sample(),path)
        reject(no,err,"export exclusive create failed")
        assert(read(path)==payload)
        local other=dir.."/snapshot.json"
        assert(export.write(sample(),other))
        local single=read(other)
        no,err=s.write(other)
        reject(no,err,"export exclusive create failed")
        assert(read(other)==single)
        for _,status in ipairs({"cancelled","failed","limit_reached"}) do
            local prefix=assert(sessions.new({max_samples=1}))
            assert(prefix.append(sample()))
            if status=="limit_reached" then assert(not prefix.append(sample())) end
            local bytes
            if status=="limit_reached" then bytes=assert(prefix.finish())
            else bytes=assert(prefix.finish(status)) end
            local dest=dir.."/"..status..".json"
            local saved=assert(prefix.write(dest))
            assert(saved.status==status and saved.sample_count==1
                and read(dest)==bytes and vim.json.decode(bytes).status==status)
        end
        local empty=assert(sessions.new())
        local empty_bytes=assert(empty.finish("cancelled"))
        local empty_info=assert(empty.write(dir.."/empty.json"))
        assert(empty_info.sample_count==0 and read(dir.."/empty.json")==empty_bytes)
        print("PASS sealed session bytes, terminal statuses and snapshot/session no-overwrite parity")

        for _,bad in ipairs({""," ","https://example.com/out.json","//host/share/x.json",
            dir.."/NUL.json",dir.."/COM1.txt",dir.."/x:stream",dir.."/",dir.."/bad. ",
            "x\0.json"}) do
            no,err=s.write(bad)
            reject(no,err,"invalid export path")
        end
        no,err=s.write(dir.."/missing/out.json")
        reject(no,err,"export exclusive create failed")
        -- THUD-SEC-003: real disposable filesystem controls. An unrelated
        -- binary file is not Recorder-owned and must never be replaced.
        local sentinel=dir.."/unrelated sentinel.bin"
        local sentinel_bytes="TrackerHUD unrelated bytes\0\255\r\n"
        local f=assert(io.open(sentinel,"wb"))
        assert(f:write(sentinel_bytes))
        assert(f:close())
        no,err=export.write(sample(),sentinel)
        reject(no,err,"export exclusive create failed")
        no,err=s.write(sentinel)
        reject(no,err,"export exclusive create failed")
        assert(read(sentinel)==sentinel_bytes)
        local directory=dir.."/existing directory.json"
        assert(vim.fn.mkdir(directory)==1)
        no,err=export.write(sample(),directory)
        reject(no,err,"export exclusive create failed")
        no,err=s.write(directory)
        reject(no,err,"export exclusive create failed")
        assert(uv.fs_stat(directory).type=="directory")
        assert(not uv.fs_scandir_next(assert(uv.fs_scandir(directory))))
        print("OBSERVED THUD-SEC-003 filesystem "..vim.json.encode({
            os=uv.os_uname().sysname,real_directory=assert(uv.fs_realpath(dir)),
            sentinel_bytes=#sentinel_bytes,snapshot_no_overwrite=true,
            session_no_overwrite=true,directory_empty=true,missing_parent_rejected=true}))

        -- Observe the actual sink-open boundary. Validation must finish
        -- before opening any destination, even for a malformed snapshot.
        local invalid_dest=dir.."/rejected.json"
        local bad_schema=sample()
        bad_schema.schema_version=2
        local too_large=sample()
        too_large.targets.fixture=string.rep("x",1048577)
        local original_open=uv.fs_open
        local opens=0
        uv.fs_open=function(...)
            opens=opens+1
            return original_open(...)
        end
        local valid_ok,valid_err=pcall(function()
            local result,reason=export.write(bad_schema,invalid_dest)
            reject(result,reason,"unsupported export snapshot schema")
            result,reason=export.write(too_large,invalid_dest)
            reject(result,reason,"snapshot string limit exceeded")
            result,reason=export.write(sample(),invalid_dest,{max_output_bytes=1})
            reject(result,reason,"export byte limit exceeded")
        end)
        uv.fs_open=original_open
        assert(valid_ok,valid_err)
        assert(opens==0 and not uv.fs_stat(invalid_dest)
            and read(sentinel)==sentinel_bytes)
        print("OBSERVED THUD-SEC-003 validation malformed=reject logical_budget=reject encoded_budget=reject opens=0")
        local absent=dir.."/failure.json"
        local original_write,original_sync,original_close,original_unlink=
            uv.fs_write,uv.fs_fsync,uv.fs_close,uv.fs_unlink
        local function inject(which,expected)
            if which=="write" or which=="cleanup" then
                uv.fs_write=function(fd,data,offset)
                    return original_write(fd,data:sub(1,10),offset)
                end
            elseif which=="flush" then uv.fs_fsync=function() return nil,"injected" end
            elseif which=="close" then
                uv.fs_close=function(fd) assert(original_close(fd)); return nil,"injected" end
            end
            if which=="cleanup" then uv.fs_unlink=function() return nil,"injected" end end
            local ok,out,reason=pcall(s.write,absent)
            uv.fs_write,uv.fs_fsync,uv.fs_close,uv.fs_unlink=
                original_write,original_sync,original_close,original_unlink
            assert(ok,out)
            reject(out,reason,expected)
            if which=="cleanup" then
                assert(uv.fs_stat(absent) and #read(absent)==10)
                assert(uv.fs_unlink(absent))
            else assert(not uv.fs_stat(absent)) end
            assert(read(path)==payload and s.status().status=="complete")
        end
        inject("write","export write failed")
        inject("flush","export flush failed")
        inject("close","export close failed")
        inject("cleanup","export failed; partial file cleanup failed")
        assert(s.write(absent) and read(absent)==payload)
        print("PASS invalid paths, short-write/flush/close cleanup, cleanup failure and sealed retry")
        print("OBSERVED THUD-SEC-003 sink short_write=removed flush=removed close=removed cleanup_failure=reported retry=exact injected=true")

        local registry=require("tracker_hud.adapters.registry")
        local range=require("tracker_hud.analysis_range")
        local capture=require("tracker_hud.analysis_capture")
        local config=require("tracker_hud.config").resolve({visual_language={mode="plain"}})
        registry.clear()
        assert(registry.register(require("tracker_hud.adapters.c.init")))
        local buf=vim.api.nvim_create_buf(true,false)
        vim.api.nvim_set_current_buf(buf)
        vim.api.nvim_buf_set_lines(buf,0,-1,false,{"void example(void *ptr) {",
            "    ptr=malloc(16);","    free(ptr);","}","// outside","// tail"})
        vim.bo[buf].filetype="c"
        vim.wo.foldenable=false
        vim.wo.scrolloff=0
        vim.api.nvim_win_set_cursor(0,{6,3})
        local view=vim.fn.winsaveview()
        local tick=vim.api.nvim_buf_get_changedtick(buf)
        local function restored()
            assert(vim.deep_equal(vim.fn.winsaveview(),view)
                and vim.api.nvim_buf_get_changedtick(buf)==tick
                and not range.suppress_refresh() and not range.cancel())
        end
        local orig_capture=capture.capture_current
        local calls=0
        capture.capture_current=function(...)
            calls=calls+1
            return orig_capture(...)
        end
        local function ranges()
            local opts={include_rendered_text=true,panel_width=120}
            local expected=assert(range.capture_lines(2,3,config,opts))
            calls=0
            local dest=dir.."/lines.json"
            local written=assert(range.write_lines(2,3,dest,config,opts))
            assert(written.status=="complete" and written.restored and written.sample_count==2
                and written.bytes==#expected and read(dest)==expected and calls==2)
            restored()
            for _,motion in ipairs({"w","W"}) do
                opts.motion=motion
                expected=assert(range.capture_words(2,3,config,opts))
                calls=0
                dest=dir.."/words-"..motion..(motion=="W" and "-big" or "-small")..".json"
                written=assert(range.write_words(2,3,dest,config,opts))
                assert(written.status=="complete" and written.restored and written.motion==motion
                    and read(dest)==expected and calls==written.sample_count)
                restored()
            end
            calls=0
            no,err=range.write_lines(2,3,dir.."/NUL.json",config,{})
            reject(no,err,"invalid export path")
            assert(calls==0)
            local capped=dir.."/cap.json"
            written=assert(range.write_lines(2,3,capped,config,{max_samples=1}))
            assert(written.status=="limit_reached" and written.sample_count==1
                and vim.json.decode(read(capped)).status=="limit_reached" and calls==1)
            restored()
            local cancelled=dir.."/cancel.json"
            vim.schedule(function() range.cancel() end)
            written=assert(range.write_lines(2,3,cancelled,config,{cooperate=true}))
            assert(written.status=="cancelled" and written.sample_count==1
                and vim.json.decode(read(cancelled)).status=="cancelled")
            restored()
            local failed=dir.."/range-failed.json"
            capture.capture_current=function() return nil,"injected capture failure" end
            no,err=range.write_lines(2,3,failed,config,{})
            reject(no,err,"injected capture failure")
            assert(not uv.fs_stat(failed))
            restored()
            capture.capture_current=orig_capture
            local original_cwd=vim.fn.getcwd()
            local cwd_dest=dir.."/cwd.json"
            vim.schedule(function() vim.api.nvim_set_current_dir(dir) end)
            no,err=range.write_lines(2,3,cwd_dest,config,{cooperate=true})
            vim.api.nvim_set_current_dir(original_cwd)
            reject(no,err,"range working directory changed")
            assert(not uv.fs_stat(cwd_dest))
            restored()
            local edited=dir.."/edited.json"
            vim.schedule(function() vim.api.nvim_buf_set_lines(buf,4,5,false,{"// edited"}) end)
            no,err=range.write_lines(2,3,edited,config,{cooperate=true})
            assert(no==nil and tostring(err):find("restoration unsafe",1,true)
                and not uv.fs_stat(edited) and not range.cancel() and not range.suppress_refresh())
            assert(vim.api.nvim_buf_get_lines(buf,4,5,false)[1]=="// edited")
            print("PASS line and native word file parity, bounded/cancelled prefixes and no failed or unsafe publication")
            assert(read(sentinel)==sentinel_bytes)
            print("PASS THUD-SEC-003 trusted-directory filesystem, validation, cancellation and cleanup controls")
        end
        local ok,err=pcall(ranges)
        capture.capture_current=orig_capture
        vim.api.nvim_buf_delete(buf,{force=true})
        assert(ok,err)
    end
    local ok,err=pcall(exercise)
    vim.fn.delete(dir,"rf")
    assert(ok,err)
    print("PASS Tracker_HUD analysis session publication smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis session publication: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
