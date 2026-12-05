-- CH327: actual refresh failure and source navigation reliability.
-- The baseline reproduced both defects 3/3 on ERIDU.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(root)==1 then vim.opt.runtimepath:append(root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local context=require("tracker_hud.context")
    local hud=require("tracker_hud.hud")
    local state=require("tracker_hud.state")
    local inspect=require("tracker_hud.inspect_mode")
    tracker.setup({namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"}})
    local buf=api.nvim_create_buf(false,true)
    vim.bo[buf].buftype=""
    vim.bo[buf].modifiable=true
    local lines={"void example(void *ptr) {","    ptr=malloc(16);","    free(ptr);",
        "}","// after scope","// tail"}
    api.nvim_buf_set_lines(buf,0,-1,false,lines)
    local win=api.nvim_get_current_win()
    api.nvim_win_set_buf(win,buf)
    vim.bo[buf].filetype="c"
    vim.wo[win].foldenable=false
    vim.wo[win].scrolloff=0
    assert(vim.treesitter.get_parser(buf,"c"):parse()[1],"missing C parser")
    local function panel()
        for _,w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then
                return w,api.nvim_buf_get_lines(api.nvim_win_get_buf(w),0,-1,false)
            end
        end
        error("HUD panel missing")
    end
    local function refresh(pos)
        api.nvim_set_current_win(win)
        if pos then api.nvim_win_set_cursor(win,pos) end
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf})
    end
    local function healthy(line)
        assert(state.source_bufnr==buf and state.source_winid==win
            and type(state.source_context)=="table","healthy context missing")
        local _,rows=panel()
        assert(table.concat(rows,"\n"):find("Current Line: ["..line.."]",1,true),
            "wrong published line")
        assert(api.nvim_get_current_win()==win and api.nvim_get_current_buf()==buf,
            "source focus changed")
    end
    local function scope_target()
        local w,rows=panel()
        for i,row in ipairs(rows) do
            if row:match("^Scope %[[+-]%]") then
                api.nvim_win_set_cursor(w,{i,0})
                local t=hud.get_target_at_panel_cursor()
                assert(t and t.kind=="section","missing real scope row target")
                return t
            end
        end
        error("scope row missing")
    end
    local function unavailable(stale)
        local w,rows=panel()
        local before=table.concat(rows,"\n")
        assert(before:find("No active context.",1,true),"error did not clear panel")
        assert(state.source_context==nil,"failed refresh retained analysis")
        assert(state.source_bufnr==buf and state.source_winid==win
            and vim.deep_equal(state.source_cursor,api.nvim_win_get_cursor(win)),
            "failed refresh lost or retained wrong source owner")
        for i=1,#rows do
            api.nvim_win_set_cursor(w,{i,0})
            assert(hud.get_target_at_panel_cursor()==nil,"cleared row actionable")
        end
        assert(not hud.toggle_target(stale),"stale toggle accepted")
        assert(not hud.toggle_section_at_panel_cursor(),"cleared row toggled")
        assert(not hud.jump_to_target_source({source_line=2,source_column=4}),
            "stale source jump accepted")
        assert(not hud.update_panel() and not hud.refresh(),"stale context republished")
        assert(not hud.inspect_source_at_cursor(),"stale Inspect accepted")
        local _,after=panel()
        assert(table.concat(after,"\n")==before,"unavailable panel changed")
    end
    refresh({2,4});healthy(2)
    inspect.set_mode("scope")
    local tick=api.nvim_buf_get_changedtick(buf)
    for i=1,3 do
        refresh({2,4});healthy(2)
        local stale=scope_target()
        local original=context.get_cursor_context
        context.get_cursor_context=function() error("CH327 intentional collector failure") end
        local ok,err=pcall(refresh,{3,4})
        context.get_cursor_context=original
        assert(ok,err)
        unavailable(stale)
        refresh({3,4});healthy(3)
        assert(inspect.get_mode()=="scope","Inspect preference changed")
        assert(hud.jump_to_target_source({source_line=2,source_column=4}))
        assert(vim.deep_equal(api.nvim_win_get_cursor(win),{2,4}),"valid jump failed")
        for _,target in ipairs({
            {source_line=1000000,source_column=0},{source_line=2,source_column=1000000},
            {source_line=0},{source_line="invalid"},{source_line=2,source_column=-1},
            {source_line=2.5},{source_line=2,source_column=1.5},
        }) do
            assert(not hud.jump_to_target_source(target),"invalid jump reported success")
            assert(vim.deep_equal(api.nvim_win_get_cursor(win),{2,4}),
                "invalid coordinate displaced source")
        end
        assert(api.nvim_buf_get_changedtick(buf)==tick,"source edited")
        print("PASS reliability trial "..i..": failed publication invalidated; valid/invalid jumps")
    end
    -- A failure after actual publication must invalidate the new context too.
    refresh({2,4});healthy(2)
    local stale=scope_target()
    local original_render=hud.render
    hud.render=function(...) original_render(...);error("CH327 intentional render failure") end
    local ok,err=pcall(refresh,{3,4})
    hud.render=original_render
    assert(ok,err)
    unavailable(stale)
    refresh({3,4});healthy(3)
    print("PASS render failure clears newly published context and targets")
    -- Failure to focus or to move must not be reported as a successful jump.
    local panelwin=panel()
    api.nvim_set_current_win(panelwin)
    local saved=api.nvim_set_current_win
    api.nvim_set_current_win=function(w)
        if w==win then error("CH327 intentional focus failure") end
        return saved(w)
    end
    local call_ok,result=pcall(hud.jump_to_target_source,{source_line=2,source_column=4})
    api.nvim_set_current_win=saved
    assert(call_ok and result==false and api.nvim_get_current_win()==panelwin,
        "focus failure reported success or displaced focus")
    api.nvim_set_current_win(win)
    local before=api.nvim_win_get_cursor(win)
    saved=api.nvim_win_set_cursor
    api.nvim_win_set_cursor=function(w,pos)
        if w==win then error("CH327 intentional cursor failure") end
        return saved(w,pos)
    end
    call_ok,result=pcall(hud.jump_to_target_source,{source_line=2,source_column=4})
    api.nvim_win_set_cursor=saved
    assert(call_ok and result==false and vim.deep_equal(api.nvim_win_get_cursor(win),before),
        "cursor failure reported success")
    -- A protected call can succeed while the editor clamps or ignores a
    -- location. Verify the observed position, not only the pcall status.
    api.nvim_win_set_cursor=function(w,pos)
        if w==win then return end
        return saved(w,pos)
    end
    call_ok,result=pcall(hud.jump_to_target_source,{source_line=2,source_column=4})
    api.nvim_win_set_cursor=saved
    assert(call_ok and result==false and vim.deep_equal(api.nvim_win_get_cursor(win),before),
        "non-exact move reported success")
    assert(hud.jump_to_target_source({source_line=2,source_column=4}))
    assert(vim.deep_equal(api.nvim_win_get_cursor(win),{2,4}))
    print("PASS focus error, cursor error, non-exact move and recovery")
    -- No-context (non-exception) display must also discard old row targets.
    refresh({2,4});healthy(2)
    original_render(nil,{},win)
    local w,rows=panel()
    assert(table.concat(rows,"\n"):find("No Tree-sitter context available.",1,true))
    for i=1,#rows do
        api.nvim_win_set_cursor(w,{i,0})
        assert(hud.get_target_at_panel_cursor()==nil,"no-context row retained target")
    end
    assert(not hud.update_panel() and not hud.jump_to_target_source({source_line=2}))
    refresh({2,4});healthy(2)
    assert(api.nvim_buf_get_changedtick(buf)==tick)
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),lines))
    print("PASS no-context targets and exact source preservation")
    print("PASS Tracker_HUD diagnostic reliability smoke")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL diagnostic reliability: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
