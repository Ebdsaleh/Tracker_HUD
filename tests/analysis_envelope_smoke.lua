-- THUD-SEC-001: bounded real-parser admission and unavailable publication.
-- Synthetic source is never executed. Wall time/RSS are observations, not
-- assertions about universal latency or allocator behaviour.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root = vim.fn.stdpath("data") .. "/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root) == 1 then vim.opt.runtimepath:append(parser_root) end
    local api, uv = vim.api, vim.uv or vim.loop
    local tracker = require("tracker_hud")
    local state = require("tracker_hud.state")
    local hud = require("tracker_hud.hud")
    local sections = require("tracker_hud.hud_sections")
    local nodes = require("tracker_hud.hud_nodes")
    local tree = require("tracker_hud.scope_member_tree")
    local capture = require("tracker_hud.analysis_capture")
    local context = require("tracker_hud.context")
    local registry = require("tracker_hud.adapters.registry")
    local envelope = require("tracker_hud.analysis_envelope")
    local limits = envelope.limits()
    assert(limits.lines == 4096 and limits.bytes == 262144
        and limits.line_bytes == 8192 and limits.nodes == 20000 and limits.depth == 96)
    local opts = {namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"},
        analysis={cache_line_limit=false}}
    tracker.setup(opts)
    local config = require("tracker_hud.config").resolve(opts)
    vim.o.hidden = true
    local win = api.nvim_get_current_win()
    local buf = api.nvim_create_buf(false,false)
    local small = {"local item = 7", "return item", "-- tail"}
    api.nvim_buf_set_lines(buf,0,-1,false,small)
    vim.bo[buf].filetype = "lua"
    api.nvim_win_set_buf(win,buf)
    api.nvim_win_set_cursor(win,{2,0})
    local function rss()
        local ok, value = pcall(uv.resident_set_memory)
        return ok and tonumber(value) or nil
    end
    local function refresh(label)
        local start, before = uv.hrtime(), rss()
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local elapsed, after = (uv.hrtime()-start)/1e6, rss()
        local ctx = assert(state.source_context,"missing context "..label)
        assert(state.source_bufnr==buf and state.source_winid==win
            and api.nvim_get_current_win()==win and vim.deep_equal(api.nvim_win_get_cursor(win),{2,0}))
        print(string.format("OBSERVED THUD-SEC-001 %s wall_ms=%.3f rss_before_bytes=%s rss_after_bytes=%s unavailable=%s",
            label,elapsed,tostring(before),tostring(after),tostring(ctx.unavailable==true)))
        return ctx
    end
    local function panel()
        for _, w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then
                return w, api.nvim_buf_get_lines(api.nvim_win_get_buf(w),0,-1,false)
            end
        end
        error("HUD missing")
    end
    local function healthy(label)
        local ctx=refresh(label)
        assert(not ctx.unavailable,label..": "..tostring(ctx.label))
        local member
        for _, m in ipairs(ctx.scope_members) do
            if m.kind=="local" and m.name=="item" then assert(not member);member=m end
        end
        assert(member and member.value_text=="7","known value not restored")
        if not sections.is_expanded("scope_members") then assert(sections.toggle("scope_members")) end
        for _, root in ipairs(tree.build(ctx.scope_members,ctx)) do nodes.expand_tree(root) end
        assert(hud.update_panel())
        local pw,rows=panel()
        for i=1,#rows do
            api.nvim_win_set_cursor(pw,{i,0})
            local target=hud.get_target_at_panel_cursor()
            if target and target.id==member.id then return target end
        end
        error("known target missing")
    end
    local function reject(label, reason, stale)
        local ctx=refresh(label)
        assert(ctx.unavailable and tostring(ctx.label):find(reason,1,true),
            label..": expected "..reason..", got "..tostring(ctx.label))
        for _, field in ipairs({"scope_members","all_scope_members","registers","events","stack","heap","source_memory_facts"}) do
            assert(ctx[field]==nil or next(ctx[field])==nil,"stale known facts: "..field)
        end
        local pw,rows=panel()
        assert(table.concat(rows,"\n"):find(ctx.label,1,true),"missing degradation reason")
        for i=1,#rows do
            api.nvim_win_set_cursor(pw,{i,0})
            assert(not hud.get_target_at_panel_cursor(),"degraded row actionable")
        end
        assert(not hud.jump_to_target_source(stale) and not hud.toggle_target(stale)
            and not hud.update_panel() and not hud.inspect_source_at_cursor(),"stale target accepted")
        local direct=context.get_cursor_context(buf,config)
        assert(direct.unavailable and direct.label==ctx.label,"direct/live rejection mismatch")
        local record,err=capture.capture_current(config,{include_scope=true})
        assert(record==nil and type(err)=="string","degraded capture accepted")
        assert(api.nvim_get_current_win()==win and vim.deep_equal(api.nvim_win_get_cursor(win),{2,0}))
    end
    local cases={}
    local long_rows={}
    for i=1,limits.lines+1 do long_rows[i]="-- filler" end
    cases[#cases+1]={name="line-count",lines=long_rows,reason="line count limit",preparse=true}
    local bytes={}
    for i=1,33 do bytes[i]="--"..string.rep("x",limits.line_bytes-2) end
    cases[#cases+1]={name="source-bytes",lines=bytes,reason="source bytes limit",preparse=true}
    cases[#cases+1]={name="line-bytes",lines={"--"..string.rep("x",limits.line_bytes-1),"-- tail"},
        reason="line bytes limit",preparse=true}
    local deep={}
    for i=1,limits.depth+8 do deep[#deep+1]="do" end
    deep[#deep+1]="local item = 7"
    for i=1,limits.depth+8 do deep[#deep+1]="end" end
    cases[#cases+1]={name="ast-depth",lines=deep,reason="AST depth limit"}
    local wide={}
    for i=1,3500 do wide[i]="a = 1; b = 2" end
    cases[#cases+1]={name="ast-nodes",lines=wide,reason="AST node count limit"}
    local stale=healthy("small-cold")
    healthy("small-warm")
    local get_parser=vim.treesitter.get_parser
    local configure=registry.configure_adapter_for_buffer
    for _, case in ipairs(cases) do
        api.nvim_buf_set_lines(buf,0,-1,false,case.lines)
        api.nvim_win_set_cursor(win,{2,0})
        local parser_calls, configure_calls=0,0
        vim.treesitter.get_parser=function(b,...)
            if b==buf then parser_calls=parser_calls+1 end
            return get_parser(b,...)
        end
        registry.configure_adapter_for_buffer=function(...)
            configure_calls=configure_calls+1
            return configure(...)
        end
        local ok,err=xpcall(function()
            reject(case.name.."-cold",case.reason,stale)
            reject(case.name.."-warm",case.reason,stale)
            assert(not case.preparse or parser_calls==0,"oversized source reached parser")
            assert(configure_calls==0,"rejected input reached adapter configuration")
        end,debug.traceback)
        vim.treesitter.get_parser=get_parser
        registry.configure_adapter_for_buffer=configure
        assert(ok,err)
        print("OBSERVED THUD-SEC-001 "..case.name.." parser_requests="..parser_calls..
            " adapter_configure_requests="..configure_calls.." rejected=2")
        api.nvim_buf_set_lines(buf,0,-1,false,small)
        api.nvim_win_set_cursor(win,{2,0})
        stale=healthy(case.name.."-revert")
        healthy(case.name.."-recovered-warm")
    end
    -- Exercise the exact inclusive line-length boundary.
    local boundary={"local item = 7","return item","--"..string.rep("x",limits.line_bytes-2)}
    api.nvim_buf_set_lines(buf,0,-1,false,boundary)
    api.nvim_win_set_cursor(win,{2,0})
    healthy("line-byte-boundary")
    api.nvim_buf_set_lines(buf,0,-1,false,small)
    api.nvim_win_set_cursor(win,{2,0})
    healthy("final-small")
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),small))
    print("PASS THUD-SEC-001 five admission limits, ten cold/warm rejections, five edit/revert recoveries, boundary control")
    print("PASS Tracker_HUD THUD-SEC-001 analysis envelope smoke")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL Tracker_HUD THUD-SEC-001: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
