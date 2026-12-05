-- Checkpoint 320: real line traversal, bounded prefix and guarded view restore.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local registry=require("tracker_hud.adapters.registry")
    local capture=require("tracker_hud.analysis_capture")
    local range=require("tracker_hud.analysis_range")
    local exporter=require("tracker_hud.analysis_export")
    local context=require("tracker_hud.context")
    local renderer=require("tracker_hud.hud_sections")
    local config=require("tracker_hud.config").resolve({visual_language={mode="plain"}})
    registry.clear()
    assert(registry.register(require("tracker_hud.adapters.c.init")))
    local buf=vim.api.nvim_create_buf(false,true)
    vim.bo[buf].buftype=""
    vim.api.nvim_buf_set_lines(buf,0,-1,false,{
        "// range fixture","void example(void *ptr) {",
        "    ptr = malloc(16);","","    free(ptr);","}",
        "// tail","// tail","// tail","// tail","// tail",
        "// tail","// tail","// tail","// tail","// tail",
    })
    vim.bo[buf].filetype="c"
    vim.api.nvim_set_current_buf(buf)
    vim.wo.wrap=false
    vim.wo.scrolloff=0
    vim.api.nvim_win_set_cursor(0,{12,3})
    vim.fn.winrestview({lnum=12,col=3,topline=8,leftcol=0})
    local win=vim.api.nvim_get_current_win()
    local tick=vim.api.nvim_buf_get_changedtick(buf)
    local saved=vim.fn.winsaveview()
    local cursor=vim.api.nvim_win_get_cursor(win)
    local orig_capture=capture.capture_current
    local orig_context,orig_build=context.get_cursor_context,renderer.build
    local calls,collections,builds=0,0,0
    local encoded={}
    local fault
    context.get_cursor_context=function(...)
        collections=collections+1
        return orig_context(...)
    end
    renderer.build=function(...)
        builds=builds+1
        return orig_build(...)
    end
    capture.capture_current=function(cfg,opts)
        calls=calls+1
        assert(cfg==config and opts.include_scope==true and opts.include_low_level==true)
        local line=vim.api.nvim_win_get_cursor(0)[1]
        if fault=="throw" and line==5 then error("injected range capture failure",0) end
        if fault=="edit" and line==5 then
            vim.api.nvim_buf_set_lines(buf,0,1,false,{"// edited"})
        end
        if fault=="reentry" then
            local v,why=range.capture_lines(2,2,config,{})
            assert(not v and why=="range already active")
        end
        local value,why=orig_capture(cfg,opts)
        if value then encoded[#encoded+1]=assert(exporter.encode(value)) end
        return value,why
    end
    local function restored()
        assert(vim.api.nvim_get_current_win()==win
            and vim.api.nvim_get_current_buf()==buf
            and vim.api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(vim.api.nvim_win_get_cursor(win),cursor)
            and vim.deep_equal(vim.fn.winsaveview(),saved),"source view changed")
    end
    local function take(first,last,opts,status,count,attempts)
        encoded={}
        local c,k,b=calls,collections,builds
        local payload,info=range.capture_lines(first,last,config,opts)
        assert(payload,info)
        assert(info.status==status and info.sample_count==count
            and info.bytes==#payload and info.restored
            and info.first_line==first and info.last_line==last,"range result mismatch")
        assert(calls-c==attempts,"unexpected capture count")
        if fault~="throw" then
            assert(collections-k==attempts and builds-b==attempts,"duplicate analysis")
        else
            assert(collections-k==attempts-1 and builds-b==attempts-1)
        end
        restored()
        local decoded=vim.json.decode(payload)
        assert(decoded.status==status and #decoded.samples==count)
        for j,entry in ipairs(decoded.samples) do
            assert(entry.sequence==j and entry.snapshot.cursor.line==first+j-1
                and entry.snapshot.cursor.byte_column==0
                and entry.snapshot.source.changedtick==tick)
            assert(payload:find('{"sequence":'..j..',"snapshot":'
                ..encoded[j]:sub(1,-2).."}",1,true),"embedded snapshot mismatch")
        end
        return payload,info,decoded
    end
    local payload,_,decoded=take(2,6,{include_rendered_text=true},"complete",5,5)
    assert(decoded.samples[3].snapshot.cursor.line==4,"blank line skipped")
    for _,sample in ipairs(decoded.samples) do
        local seen={}
        for _,g in ipairs(sample.snapshot.sections) do seen[g.id]=g end
        assert(seen.scope and seen.scope_members and seen.registers
            and seen.stack and seen.source_memory)
        assert(seen.scope.rendered_lines~=nil)
    end
    print("OBSERVED c line range: samples=5 bytes="..#payload)
    print("PASS inclusive line range, blank line, exact JSON and source view restoration")
    local one=take(3,3,{max_samples=1},"complete",1,1)
    assert(one:find('"status":"complete"',1,true))
    local _,limited=take(2,6,{max_samples=2},"limit_reached",2,2)
    assert(limited.reason=="session sample limit reached")
    local _,byte_limited=take(2,6,{max_output_bytes=200},"limit_reached",0,1)
    assert(byte_limited.reason=="session byte limit reached")
    print("PASS exact completion and bounded prefix without extra count-limited capture")
    local before=calls
    for _,args in ipairs({{0,2,{}},{3,2,{}},{1,17,{}},{1.5,3,{}},
        {1,2,{max_samples=0}},{1,2,{panel_width=0}},{1,2,{bad=true}}}) do
        assert(not range.capture_lines(args[1],args[2],config,args[3]),"invalid range accepted")
        restored()
    end
    assert(calls==before)
    fault="throw"
    local _,failed=take(2,6,{},"failed",3,4)
    assert(failed.reason=="injected range capture failure")
    fault="reentry"
    take(2,2,{},"complete",1,1)
    fault=nil
    print("PASS invalid requests, capture failure restoration and reentrancy protection")
    fault="edit"
    local bad,reason=range.capture_lines(2,6,config,{})
    assert(not bad and reason=="range source changed; restoration unsafe",tostring(reason))
    assert(vim.api.nvim_buf_get_changedtick(buf)~=tick,"edit not exercised")
    fault=nil
    tick=vim.api.nvim_buf_get_changedtick(buf)
    saved=vim.fn.winsaveview()
    cursor=vim.api.nvim_win_get_cursor(win)
    take(2,2,{},"complete",1,1)
    print("PASS source edit fails closed; subsequent independent range remains available")
    capture.capture_current=orig_capture
    context.get_cursor_context,renderer.build=orig_context,orig_build
    vim.api.nvim_buf_delete(buf,{force=true})
    print("PASS Tracker_HUD analysis line range smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis line range: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
