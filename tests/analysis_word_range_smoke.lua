-- Checkpoint 321: native w/W cursor landings, exact capture and bounded prefix.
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
    local lines={
        "void example(void *ptr) {",
        "    ptr=malloc(16);",
        "",
        "    // café+value",
        "    free(ptr);",
        "}",
        "// outside",
    }
    vim.api.nvim_buf_set_lines(buf,0,-1,false,lines)
    vim.bo[buf].filetype="c"
    vim.api.nvim_set_current_buf(buf)
    vim.wo.wrap=false
    vim.wo.scrolloff=0
    vim.wo.foldenable=false
    vim.bo[buf].iskeyword="@,48-57,_,192-255"
    vim.api.nvim_win_set_cursor(0,{7,3})
    local win=vim.api.nvim_get_current_win()
    local tick=vim.api.nvim_buf_get_changedtick(buf)
    local view=vim.fn.winsaveview()
    local cursor=vim.api.nvim_win_get_cursor(win)
    local mapped=0
    for _,motion in ipairs({"w","W"}) do
        vim.keymap.set("n",motion,function() mapped=mapped+1 end,{buffer=buf})
    end
    local function restored()
        assert(vim.api.nvim_get_current_win()==win and vim.api.nvim_get_current_buf()==buf
            and vim.api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(vim.api.nvim_win_get_cursor(win),cursor)
            and vim.deep_equal(vim.fn.winsaveview(),view),"word range view changed")
        assert(mapped==0,"user word mapping executed")
    end
    -- Reference positions from native motions only, separate from recorder.
    local function reference(first,last,motion)
        vim.api.nvim_win_set_cursor(win,{first,0})
        local positions={}
        for _=1,256 do
            local pos=vim.api.nvim_win_get_cursor(win)
            positions[#positions+1]=pos
            vim.cmd("normal! "..motion)
            local next_pos=vim.api.nvim_win_get_cursor(win)
            if vim.deep_equal(pos,next_pos) or next_pos[1]>last then
                vim.fn.winrestview(view)
                restored()
                return positions
            end
            assert(next_pos[1]>pos[1] or (next_pos[1]==pos[1]
                and next_pos[2]>pos[2]),"reference movement reversed")
        end
        error("reference motion did not terminate")
    end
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
        assert(cfg==config and opts.include_scope and opts.include_low_level)
        if fault=="throw" then error("injected word capture failure",0) end
        if fault=="reentry" then
            local result,reason=range.capture_lines(1,1,config,{})
            assert(not result and reason=="range already active")
        end
        local value,why=orig_capture(cfg,opts)
        if value then encoded[#encoded+1]=assert(exporter.encode(value)) end
        if fault=="keyword" then vim.bo[buf].iskeyword=vim.bo[buf].iskeyword..",+" end
        return value,why
    end
    local function take(first,last,opts,expected,status,count,attempts)
        encoded={}
        local c,k,b=calls,collections,builds
        local payload,info=range.capture_words(first,last,config,opts)
        assert(payload,info)
        assert(info.status==status and info.sample_count==count and info.bytes==#payload
            and info.restored and info.first_line==first and info.last_line==last
            and info.motion==(opts.motion or "w"),"word range result mismatch")
        assert(calls-c==attempts,"unexpected word capture count")
        local analyzed=fault=="throw" and 0 or attempts
        assert(collections-k==analyzed and builds-b==analyzed,"duplicate analysis")
        restored()
        local decoded=vim.json.decode(payload)
        assert(decoded.status==status and #decoded.samples==count)
        for j,entry in ipairs(decoded.samples) do
            assert(entry.sequence==j and entry.snapshot.cursor.line==expected[j][1]
                and entry.snapshot.cursor.byte_column==expected[j][2]
                and entry.snapshot.source.changedtick==tick,"word position mismatch at "..j)
            assert(payload:find('{"sequence":'..j..',"snapshot":'
                ..encoded[j]:sub(1,-2).."}",1,true),"embedded snapshot mismatch")
        end
        return payload,info
    end
    local w,W=reference(2,5,"w"),reference(2,5,"W")
    assert(#w>#W,"fixture does not distinguish word and WORD")
    local function contains(positions,line,col)
        for _,p in ipairs(positions) do if p[1]==line and p[2]==col then return true end end
        return false
    end
    -- malloc punctuation is split by w; W treats ptr=malloc(16); as one WORD.
    assert(contains(w,2,7) and not contains(W,2,7))
    assert(contains(w,3,0) and contains(W,3,0),"native blank stop missing")
    -- UTF-8 é occupies two bytes; plus follows café at byte 12.
    assert(contains(w,4,12),"native UTF-8 byte position missing")
    local small=take(2,5,{include_rendered_text=true},w,"complete",#w,#w)
    local big=take(2,5,{motion="W"},W,"complete",#W,#W)
    print("OBSERVED c word range: w="..#w.." bytes="..#small.." W="..#W.." bytes="..#big)
    print("PASS native w/W parity, punctuation, UTF-8, blank stop and mapping bypass")
    local _,limited=take(2,5,{max_samples=2},w,"limit_reached",2,2)
    assert(limited.reason=="session sample limit reached")
    take(2,5,{max_samples=#w},w,"complete",#w,#w)
    take(2,5,{max_output_bytes=200},w,"limit_reached",0,1)
    local eof=reference(7,7,"w")
    take(7,7,{max_samples=#eof},eof,"complete",#eof,#eof)
    print("PASS word boundary, EOF termination and exact-count completion")
    local before=calls
    for _,motion in ipairs({"e","ww","",false,1}) do
        assert(not range.capture_words(2,5,config,{motion=motion}))
        restored()
    end
    assert(not range.capture_lines(2,5,config,{motion="w"}) and calls==before)
    fault="throw"
    local _,failed=take(2,5,{},w,"failed",0,1)
    assert(failed.reason=="injected word capture failure")
    fault="reentry"
    take(2,5,{max_samples=1},w,"limit_reached",1,1)
    fault=nil
    local original_keyword=vim.bo[buf].iskeyword
    fault="keyword"
    local _,changed=take(2,5,{},w,"failed",0,1)
    assert(changed.reason=="word motion iskeyword changed")
    fault=nil
    assert(vim.bo[buf].iskeyword~=original_keyword,"keyword change not exercised")
    local custom=reference(2,5,"w")
    assert(not contains(custom,4,12),"custom keyword fixture did not merge plus")
    take(2,5,{},custom,"complete",#custom,#custom)
    vim.bo[buf].iskeyword=original_keyword
    restored()
    print("PASS shared traversal guard, failure restoration and active iskeyword semantics")
    capture.capture_current=orig_capture
    context.get_cursor_context,renderer.build=orig_context,orig_build
    vim.api.nvim_buf_delete(buf,{force=true})
    print("PASS Tracker_HUD analysis word range smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis word range: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
