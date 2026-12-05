-- Checkpoint 323: matched-position recorder cost, not full HUD latency.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local tracker=require("tracker_hud")
    local context=require("tracker_hud.context")
    local renderer=require("tracker_hud.hud_sections")
    local hud=require("tracker_hud.hud")
    local config=require("tracker_hud.config").resolve({
        visual_language={mode="plain"},keymaps={enabled=false}})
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
    assert(package.loaded["tracker_hud.analysis_range"]==nil,"eager recorder")
    local range=require("tracker_hud.analysis_range")
    local capture=require("tracker_hud.analysis_capture")
    local exporter=require("tracker_hud.analysis_export")
    local sessions=require("tracker_hud.analysis_session")
    local clock=(vim.uv or vim.loop).hrtime
    local win=vim.api.nvim_get_current_win()
    local tick=vim.api.nvim_buf_get_changedtick(buf)
    local cursor=vim.api.nvim_win_get_cursor(win)
    local view=vim.fn.winsaveview()
    local function same_view()
        assert(vim.api.nvim_get_current_win()==win
            and vim.api.nvim_get_current_buf()==buf
            and vim.api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(vim.api.nvim_win_get_cursor(win),cursor)
            and vim.deep_equal(vim.fn.winsaveview(),view),"source/view changed")
    end
    local function restore()
        vim.fn.winrestview(view)
        same_view()
    end
    local stats
    local old_context,old_build=context.get_cursor_context,renderer.build
    local old_capture,old_encode=capture.capture_current,exporter.encode
    local old_wait,old_render=vim.wait,hud.render
    -- Same instrumentation in all timed modes. Nested phase totals are
    -- inclusive and must not be summed as independent costs.
    context.get_cursor_context=function(...)
        if stats then stats.context=stats.context+1 end
        return old_context(...)
    end
    renderer.build=function(...)
        if stats then stats.model=stats.model+1 end
        return old_build(...)
    end
    capture.capture_current=function(...)
        if not stats then return old_capture(...) end
        stats.capture=stats.capture+1
        local start=clock()
        local value,reason=old_capture(...)
        stats.capture_ns=stats.capture_ns+clock()-start
        return value,reason
    end
    exporter.encode=function(...)
        if not stats then return old_encode(...) end
        stats.encode=stats.encode+1
        local start=clock()
        local value,reason=old_encode(...)
        stats.encode_ns=stats.encode_ns+clock()-start
        if value then stats.snapshot_bytes=stats.snapshot_bytes+#value end
        return value,reason
    end
    vim.wait=function(...)
        if not stats then return old_wait(...) end
        stats.wait=stats.wait+1
        local start=clock()
        local ok,reason=old_wait(...)
        stats.wait_ns=stats.wait_ns+clock()-start
        return ok,reason
    end
    hud.render=function(...)
        if stats then stats.panel=stats.panel+1 end
        return old_render(...)
    end

    local function positions(motion)
        if motion=="lines" then return {{2,0},{3,0}} end
        local result={}
        vim.api.nvim_win_set_cursor(win,{2,0})
        for _=1,128 do
            local pos=vim.api.nvim_win_get_cursor(win)
            result[#result+1]=pos
            vim.cmd("normal! "..motion)
            local next_pos=vim.api.nvim_win_get_cursor(win)
            if next_pos[1]>3 or vim.deep_equal(pos,next_pos) then
                restore()
                return result
            end
        end
        error("native reference did not terminate")
    end

    local function measure(mode,motion,pos,text)
        same_view()
        stats={context=0,model=0,capture=0,encode=0,wait=0,panel=0,
            capture_ns=0,encode_ns=0,wait_ns=0,snapshot_bytes=0}
        local start=clock()
        local payload,info
        if mode=="model" or mode=="manual" then
            local session=mode=="manual" and assert(sessions.new())
            for _,p in ipairs(pos) do
                vim.api.nvim_win_set_cursor(win,p)
                if mode=="model" then
                    local ctx=context.get_cursor_context(buf,config)
                    assert(ctx and not ctx.unavailable and ctx.cursor.line==p[1]
                        and ctx.cursor.column==p[2]+1,"reference context position")
                    assert(renderer.build(ctx,{panel_width=120,config=config}))
                else
                    local value=assert(capture.capture_current(config,{
                        include_scope=true,include_low_level=true,
                        include_rendered_text=text,panel_width=120}))
                    assert(session.append(value))
                end
            end
            restore()
            if session then payload,info=session.finish("complete") end
        else
            local opts={include_rendered_text=text,panel_width=120,
                cooperate=mode=="cooperative"}
            local fn=range.capture_lines
            if motion~="lines" then opts.motion=motion; fn=range.capture_words end
            payload,info=fn(2,3,config,opts)
        end
        local elapsed=clock()-start
        local s=stats
        stats=nil
        same_view()
        local n=#pos
        local recording=mode~="model"
        local waits=mode=="cooperative" and n-1 or 0
        assert(s.context==n and s.model==n and s.panel==0
            and s.capture==(recording and n or 0)
            and s.encode==(recording and n or 0) and s.wait==waits,
            "unexpected work: "..mode.." "..vim.inspect(s))
        assert(not range.cancel() and not range.suppress_refresh(),"active guard leaked")
        s.total_ns=elapsed
        if recording then
            assert(payload,info)
            assert(info.status=="complete" and info.sample_count==n
                and info.bytes==#payload,"session accounting")
            if mode=="cooperative" then assert(info.yields==waits) end
            local decoded=vim.json.decode(payload)
            assert(decoded.status=="complete" and #decoded.samples==n)
            for i,p in ipairs(pos) do
                local sample=decoded.samples[i]
                assert(sample.sequence==i and sample.snapshot.cursor.line==p[1]
                    and sample.snapshot.cursor.byte_column==p[2],"position parity")
            end
            assert(s.snapshot_bytes>0 and s.snapshot_bytes<#payload,"byte accounting")
        end
        return payload,s
    end

    local function median(rows,key)
        local values={}
        for i,row in ipairs(rows) do values[i]=row[key]/1e6 end
        table.sort(values)
        return values[2],values[1],values[3]
    end
    local function benchmark()
        for _,motion in ipairs({"lines","w","W"}) do
            local pos=positions(motion)
            for _,text in ipairs({false,true}) do
                local modes={"model","manual","sync","cooperative"}
                local rows={}
                local expected,expected_bytes
                local function sample(mode,trial)
                    local payload,s=measure(mode,motion,pos,text)
                    if mode~="model" then
                        if not expected then expected,expected_bytes=payload,s.snapshot_bytes end
                        assert(payload==expected and s.snapshot_bytes==expected_bytes,
                            "matched recording differs: "..motion.." "..mode.." text="..tostring(text))
                    end
                    if trial>0 then rows[mode][trial]=s end
                end
                -- Warm every path, then alternate order across three trials.
                for _,mode in ipairs(modes) do rows[mode]={}; sample(mode,0) end
                for trial=1,3 do
                    for i=1,#modes do
                        local index=trial%2==0 and #modes-i+1 or i
                        sample(modes[index],trial)
                    end
                end
                for _,mode in ipairs(modes) do
                    local s=rows[mode][1]
                    local total,low,high=median(rows[mode],"total_ns")
                    local capture_ms=median(rows[mode],"capture_ns")
                    local encode_ms=median(rows[mode],"encode_ns")
                    local wait_ms=median(rows[mode],"wait_ns")
                    print(string.format("OBSERVED recorder work c motion=%s text=%s mode=%s positions=%d context=%d model=%d capture=%d encode=%d waits=%d panel=%d snapshot_bytes=%d session_bytes=%d",
                        motion,tostring(text),mode,#pos,s.context,s.model,s.capture,
                        s.encode,s.wait,s.panel,s.snapshot_bytes,mode=="model" and 0 or #expected))
                    print(string.format("OBSERVED recorder timing c motion=%s text=%s mode=%s median_ms=%.3f min_ms=%.3f max_ms=%.3f capture_median_ms=%.3f encode_median_ms=%.3f wait_median_ms=%.3f trials=3",
                        motion,tostring(text),mode,total,low,high,capture_ms,encode_ms,wait_ms))
                end
            end
        end
    end
    local ok,err=pcall(benchmark)
    stats=nil
    context.get_cursor_context,renderer.build=old_context,old_build
    capture.capture_current,exporter.encode=old_capture,old_encode
    vim.wait,hud.render=old_wait,old_render
    assert(ok,err)
    same_view()
    print("PASS matched native positions, exact recording bytes and one analysis/model/encode per sample")
    print("PASS active recorder work counts and separate cooperative wait measurements")
    print("PASS Tracker_HUD recorder performance smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL recorder performance: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
