-- Checkpoint 313: revision-checked current-cursor capture bridge.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local context = require("tracker_hud.context")
    local renderer = require("tracker_hud.hud_sections")
    local registry = require("tracker_hud.adapters.registry")
    local snapshot = require("tracker_hud.analysis_snapshot")
    local config = require("tracker_hud.config").resolve({visual_language={mode="plain"}})
    assert(package.loaded["tracker_hud.analysis_capture"] == nil, "capture loaded by ordinary modules")
    local capture = require("tracker_hud.analysis_capture")
    local orig_context, orig_render = context.get_cursor_context, renderer.build
    local ctx_calls, render_calls = 0, 0
    local ctx, sections, hook, render_hook
    context.get_cursor_context = function(...)
        ctx_calls = ctx_calls + 1
        ctx = orig_context(...)
        if hook then hook(ctx) end
        return ctx
    end
    renderer.build = function(...)
        render_calls = render_calls + 1
        sections = orig_render(...)
        if render_hook then render_hook() end
        return sections
    end
    local function reject(reason, opts)
        local result, err = capture.capture_current(config, opts)
        assert(result == nil and err == reason, tostring(err) .. " expected " .. reason)
    end
    registry.clear()
    reject("capture adapter unavailable")
    reject("invalid capture panel width", {panel_width=0})
    assert(ctx_calls==0 and render_calls==0)
    for _, language in ipairs({"c","cpp"}) do
        local adapter = require("tracker_hud.adapters."..language..".init")
        assert(registry.register(adapter))
        local cpp = language=="cpp"
        local buf = vim.api.nvim_create_buf(false,true)
        local lines={"// capture fixture",
            "void example("..(cpp and "int *ptr" or "void *ptr")..") {",
            "    ptr = "..(cpp and "new int(1)" or "malloc(16)")..";",
            "    "..(cpp and "delete ptr;" or "free(ptr);"),"}"}
        vim.api.nvim_buf_set_lines(buf,0,-1,false,lines)
        vim.bo[buf].filetype=language
        vim.api.nvim_set_current_buf(buf)
        local win=vim.api.nvim_get_current_win()
        local function at(line,col)
            vim.api.nvim_win_set_cursor(win,{line,col})
        end
        local function take(line,col,with_text)
            at(line,col)
            local before_c,before_r=ctx_calls,render_calls
            local tick=vim.api.nvim_buf_get_changedtick(buf)
            local result=assert(capture.capture_current(config,{
                include_rendered_text=with_text,panel_width=200}))
            assert(ctx_calls==before_c+1 and render_calls==before_r+1,
                language..": duplicate analysis or model build")
            assert(result.source.buffer_id==buf and result.source.changedtick==tick
                and result.source.adapter==adapter.name and result.source.filetype==language
                and result.cursor.line==line and result.cursor.byte_column==col
                and vim.deep_equal(result.targets,ctx.targets)
                and vim.api.nvim_get_current_win()==win
                and vim.api.nvim_win_get_buf(win)==buf
                and vim.deep_equal(vim.api.nvim_win_get_cursor(win),{line,col})
                and vim.api.nvim_buf_get_changedtick(buf)==tick,
                language..": capture source coordinates")
            local expected={{id="source_memory",records=ctx.source_memory_facts}}
            for _, section in ipairs(sections) do
                if section.id=="heap" or section.id=="events" or section.id=="warnings" then
                    expected[#expected+1]={id=section.id,records=ctx[section.id],
                        rendered_lines=with_text and section.lines or nil}
                end
            end
            assert(#expected==4 and vim.deep_equal(result.sections,expected),
                language..": exact record/model parity")
            return result
        end
        local early=take(2,0,true)
        local later=take(4,4,true)
        assert(#early.sections[1].records==0 and #later.sections[1].records==2)
        local observed=later.sections[1].records[2]
        assert(observed.metadata.pointer_predecessor_id==later.sections[1].records[1].id
            and observed.metadata.pointer_predecessor_canonical_status=="agreement"
            and observed.metadata.allocation_success=="unknown"
            and observed.metadata.ownership=="unknown"
            and observed.metadata.live_pointer=="unknown"
            and observed.metadata.leak_status=="not analyzed")
        local retained=vim.deepcopy(later)
        local bare=take(4,4,false)
        local no_text=vim.deepcopy(later)
        for _, group in ipairs(no_text.sections) do group.rendered_lines=nil end
        assert(vim.deep_equal(bare,no_text),language..": opt-in text drift")
        assert(vim.deep_equal(take(2,0,true),early),language..": backward parity")
        at(4,4)
        local before_r=render_calls
        hook=function(c) c.cursor.column=c.cursor.column+1 end
        reject("capture context position mismatch")
        hook=nil
        assert(render_calls==before_r,"stale context reached renderer")
        hook=function() at(4,5) end
        reject("capture source changed")
        hook=nil
        assert(render_calls==before_r,"changed cursor reached renderer")
        at(4,4)
        hook=function(c) c.unavailable=true end
        reject("capture context unavailable")
        hook=nil
        assert(render_calls==before_r,"unavailable context reached renderer")
        hook=function() vim.api.nvim_buf_set_lines(buf,0,1,false,{"// revised before render"}) end
        reject("capture source changed")
        hook=nil
        assert(render_calls==before_r,"changed revision reached renderer")
        render_hook=function() at(4,5) end
        reject("capture source changed")
        render_hook=nil
        at(4,4)
        render_hook=function() vim.api.nvim_buf_set_lines(buf,0,1,false,{"// revised during render"}) end
        reject("capture source changed")
        render_hook=nil
        local other=vim.api.nvim_create_buf(false,true)
        render_hook=function() vim.api.nvim_set_current_buf(other) end
        reject("capture source changed")
        render_hook=nil
        vim.api.nvim_set_current_buf(buf)
        vim.api.nvim_buf_delete(other,{force=true})
        at(4,4)
        reject("snapshot node limit exceeded",{max_nodes=1})
        local revised=take(4,4,true)
        assert(revised.source.changedtick~=later.source.changedtick
            and vim.deep_equal(revised.sections[1],later.sections[1])
            and vim.deep_equal(later,retained),language..": revision recovery")
        -- Capture must not retain or alias either of the producer's objects.
        ctx.source_memory_facts[2].metadata.ownership="mutated"
        assert(revised.sections[1].records[2].metadata.ownership=="unknown")
        print("OBSERVED "..language.." capture: sections="..#revised.sections
            .." cursor="..revised.cursor.line..":"..revised.cursor.byte_column
            .." facts="..#revised.sections[1].records)
        print("PASS "..language.." single context/model build, parity and stale capture rejection")
        vim.api.nvim_buf_delete(buf,{force=true})
    end
    context.get_cursor_context,renderer.build=orig_context,orig_render
    assert(type(snapshot.new)=="function")
    print("PASS Tracker_HUD analysis capture bridge smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis capture bridge: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
