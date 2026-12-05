-- Checkpoint 322: cooperative range cancellation and actual refresh gate.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local tracker=require("tracker_hud")
    local context=require("tracker_hud.context")
    local renderer=require("tracker_hud.hud_sections")
    local hud=require("tracker_hud.hud")
    local config=require("tracker_hud.config").resolve({visual_language={mode="plain"},
        keymaps={enabled=false}})
    local buf=vim.api.nvim_create_buf(false,true)
    vim.bo[buf].buftype=""
    vim.api.nvim_buf_set_lines(buf,0,-1,false,{
        "void example(void *ptr) {","    ptr=malloc(16);",
        "    free(ptr);","}","// outside","// tail"})
    vim.bo[buf].filetype="c"
    vim.api.nvim_set_current_buf(buf)
    vim.wo.scrolloff=0
    vim.wo.foldenable=false
    vim.api.nvim_win_set_cursor(0,{6,3})
    tracker.setup(config)
    assert(package.loaded["tracker_hud.analysis_range"]==nil,"eager range module")
    local range=require("tracker_hud.analysis_range")
    local capture=require("tracker_hud.analysis_capture")
    local win=vim.api.nvim_get_current_win()
    local tick=vim.api.nvim_buf_get_changedtick(buf)
    local view=vim.fn.winsaveview()
    local cursor=vim.api.nvim_win_get_cursor(win)
    local calls,collections,builds,ordinary=0,0,0,0
    local orig_capture=capture.capture_current
    local orig_context,orig_build,orig_render=context.get_cursor_context,renderer.build,hud.render
    local in_capture=false
    local fault,scheduled_error
    local yielded=0
    context.get_cursor_context=function(...)
        collections=collections+1
        if not in_capture then ordinary=ordinary+1 end
        return orig_context(...)
    end
    renderer.build=function(...)
        builds=builds+1
        return orig_build(...)
    end
    local renders=0
    hud.render=function(...)
        renders=renders+1
        return orig_render(...)
    end
    local function original_view()
        assert(vim.api.nvim_get_current_win()==win
            and vim.api.nvim_get_current_buf()==buf
            and vim.api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(vim.api.nvim_win_get_cursor(win),cursor)
            and vim.deep_equal(vim.fn.winsaveview(),view),"original view mismatch")
    end
    local function refresh()
        vim.api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD"})
    end
    capture.capture_current=function(...)
        calls=calls+1
        assert(range.suppress_refresh(),"temporary refresh not suppressed")
        local n=collections
        refresh()
        assert(collections==n,"duplicate ordinary capture")
        if fault=="throw" then error("injected cooperative capture failure",0) end
        in_capture=true
        local ok,value,reason=pcall(orig_capture,...)
        in_capture=false
        assert(ok,value)
        if fault then
            local action=fault
            fault=nil
            vim.schedule(function()
                local worked,err=pcall(function()
                    original_view()
                    yielded=yielded+1
                    local count=collections
                    refresh()
                    assert(collections==count,"parked duplicate refresh")
                    local nested,why=range.capture_lines(1,1,config)
                    assert(not nested and why=="range already active")
                    if action=="cancel" then assert(range.cancel()) end
                    if action=="move" then
                        vim.api.nvim_win_set_cursor(win,{5,0})
                        assert(not range.suppress_refresh())
                    end
                    if action=="edit" then
                        vim.api.nvim_buf_set_lines(buf,4,5,false,{"// revised outside"})
                        assert(not range.suppress_refresh())
                    end
                end)
                if not worked then scheduled_error=err end
            end)
        end
        return value,reason
    end
    local function take(words,opts,status,count,expected_yields)
        local n,k,b,o,r=calls,collections,builds,ordinary,renders
        local fn=words and range.capture_words or range.capture_lines
        local payload,info=fn(2,3,config,opts)
        assert(payload,info)
        assert(not scheduled_error,scheduled_error)
        assert(info.status==status and info.sample_count==count
            and info.restored and info.yields==expected_yields,"cooperative status mismatch")
        local decoded=vim.json.decode(payload)
        assert(decoded.status==status and #decoded.samples==count)
        assert(calls-n==count and collections-k==count and builds-b==count
            and ordinary==o and renders==r,"duplicate analysis or panel publication")
        original_view()
        assert(not range.cancel() and not range.suppress_refresh(),"guard leaked")
        return payload,info
    end
    assert(not range.cancel())
    fault="observe"
    local _,complete=take(false,{cooperate=true},"complete",2,1)
    assert(yielded==1 and complete.yields==1)
    fault="cancel"
    local _,cancelled=take(false,{cooperate=true},"cancelled",1,1)
    assert(yielded==2 and cancelled.reason=="range cancelled")
    fault="cancel"
    take(true,{cooperate=true,motion="w"},"cancelled",1,1)
    assert(yielded==3)
    local sync=assert(range.capture_words(2,3,config,{motion="W"}))
    fault="observe"
    local async=take(true,{cooperate=true,motion="W"},"complete",
        vim.json.decode(sync).sample_count,vim.json.decode(sync).sample_count-1)
    assert(sync==async,"cooperative word recording differs from synchronous")
    take(false,{cooperate=true,max_samples=1},"limit_reached",1,0)
    print("PASS cooperative line/word parity, scheduled cancellation and refresh suppression")
    fault="throw"
    local payload,info=range.capture_lines(2,3,config,{cooperate=true})
    assert(payload and info.status=="failed" and info.sample_count==0
        and info.reason=="injected cooperative capture failure")
    original_view()
    assert(not range.cancel() and not range.suppress_refresh())
    fault=nil
    assert(not range.capture_lines(2,3,config,{cooperate="yes"}))
    fault="move"
    local bad,why=range.capture_lines(2,3,config,{cooperate=true})
    assert(not scheduled_error,scheduled_error)
    assert(not bad and why=="range view changed during yield; restoration unsafe",tostring(why))
    assert(vim.deep_equal(vim.api.nvim_win_get_cursor(win),{5,0}),"user cursor overwritten")
    assert(not range.cancel() and not range.suppress_refresh())
    cursor,view=vim.api.nvim_win_get_cursor(win),vim.fn.winsaveview()
    fault="edit"
    bad,why=range.capture_words(2,3,config,{cooperate=true})
    assert(not scheduled_error,scheduled_error)
    assert(not bad and why=="range source changed; restoration unsafe",tostring(why))
    assert(vim.api.nvim_buf_get_changedtick(buf)~=tick)
    assert(not range.cancel() and not range.suppress_refresh())
    tick=vim.api.nvim_buf_get_changedtick(buf)
    cursor,view=vim.api.nvim_win_get_cursor(win),vim.fn.winsaveview()
    take(false,{cooperate=true},"complete",2,1)
    print("PASS cooperative failure cleanup, user navigation/edit preservation and restart")
    local prior=ordinary
    refresh()
    assert(ordinary==prior+1,"normal refresh not restored")
    print("OBSERVED cooperative recording: scheduled_callbacks="..yielded
        .." normal_refresh_resumed="..(ordinary-prior))
    print("PASS Tracker_HUD cooperative analysis range smoke")
    capture.capture_current=orig_capture
    context.get_cursor_context,renderer.build,hud.render=orig_context,orig_build,orig_render
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL cooperative analysis range: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
