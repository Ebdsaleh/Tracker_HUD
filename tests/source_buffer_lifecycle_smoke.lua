-- CH331: same-window replacement and source revision action ownership.
-- Ordinary headless regression; real editor buffers and undo/redo.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(root)==1 then vim.opt.runtimepath:append(root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local sections=require("tracker_hud.hud_sections")
    local nodes=require("tracker_hud.hud_nodes")
    local tree=require("tracker_hud.scope_member_tree")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local inspect=require("tracker_hud.inspect_mode")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    vim.o.hidden=true
    local win=api.nvim_get_current_win()
    local function make(value)
        local b=api.nvim_create_buf(false,false)
        -- Establish a baseline without an undo entry for initial insertion.
        vim.bo[b].undolevels=-1
        api.nvim_buf_set_lines(b,0,-1,false,{"local item = "..value,"return item","-- tail"})
        vim.bo[b].undolevels=1000
        vim.bo[b].filetype="lua"
        return b
    end
    local function refresh(b,event)
        assert(api.nvim_get_current_win()==win and api.nvim_get_current_buf()==b)
        api.nvim_win_set_cursor(win,{2,0})
        api.nvim_exec_autocmds(event or "CursorMoved",{group="CodeBlockHUD",buffer=b,modeline=false})
    end
    local function panel()
        for _,w in ipairs(api.nvim_list_wins()) do if hud.is_panel_window(w) then return w end end
        error("missing panel")
    end
    local function check(b,value)
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and state.source_bufnr==b and state.source_winid==win
            and ctx.cursor.line==2 and api.nvim_get_current_win()==win)
        local member
        for _,m in ipairs(ctx.scope_members) do
            if m.kind=="local" and m.name=="item" then assert(not member);member=m end
        end
        assert(member and member.value_text==value,"stale initializer")
        if not sections.is_expanded("scope_members") then assert(sections.toggle("scope_members")) end
        for _,r in ipairs(tree.build(ctx.scope_members,ctx)) do nodes.expand_tree(r) end
        assert(hud.update_panel())
        local pw=panel()
        local pb=api.nvim_win_get_buf(pw)
        local rows=api.nvim_buf_get_lines(pb,0,-1,false)
        local target
        for i=1,#rows do
            api.nvim_win_set_cursor(pw,{i,0})
            local t=hud.get_target_at_panel_cursor()
            if t and t.id==member.id then assert(not target);target=t end
        end
        assert(target and target.source_line==1,"missing source target")
        local tick=api.nvim_buf_get_changedtick(b)
        local s=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
            include_scope=true,include_rendered_text=true,panel_width=api.nvim_win_get_width(pw),
            inspect_mode=inspect.get_mode()})))))
        assert(s.source.buffer_id==b and s.source.changedtick==tick and s.cursor.line==2)
        local recorded
        for _,g in ipairs(s.sections) do
            if g.id=="scope_members" then
                for _,m in ipairs(g.records) do if m.id==member.id then recorded=m end end
            end
        end
        assert(recorded and recorded.value_text==value and recorded.symbol_state.value_label==value)
        assert(state.source_context==ctx and api.nvim_get_current_win()==win
            and vim.deep_equal(rows,api.nvim_buf_get_lines(pb,0,-1,false)))
        return target,member.id,pw
    end
    local function reject(t)
        local pos=api.nvim_win_get_cursor(win)
        assert(not hud.jump_to_target_source(t) and not hud.toggle_target(t),
            "obsolete panel target accepted")
        assert(api.nvim_get_current_win()==win and vim.deep_equal(pos,api.nvim_win_get_cursor(win)))
    end
    for trial=1,3 do
        local a,b=make("7"),make("9")
        api.nvim_win_set_buf(win,a)
        refresh(a)
        local old,id=check(a,"7")
        api.nvim_win_set_buf(win,b)
        refresh(b)
        local active,id_b=check(b,"9")
        assert(id==id_b,"fixture must collide in source-local member identity")
        reject(old)
        assert(hud.jump_to_target_source(active))
        assert(api.nvim_win_get_cursor(win)[1]==1 and api.nvim_get_current_buf()==b)
        refresh(b)
        active=check(b,"9")
        print("OBSERVED buffer lifecycle trial="..trial.." replacement=exact stale_target=rejected")
        -- Real undo/redo of a single edit, not a second replacement edit.
        api.nvim_buf_set_lines(b,0,1,false,{"local item = 8"})
        reject(active)
        refresh(b,"TextChanged")
        local edited=check(b,"8")
        reject(active)
        vim.cmd("silent undo")
        refresh(b,"TextChanged")
        local undone=check(b,"9")
        reject(edited)
        vim.cmd("silent redo")
        refresh(b,"TextChanged")
        check(b,"8")
        reject(undone)
        vim.cmd("silent undo")
        refresh(b,"TextChanged")
        local restored=check(b,"9")
        print("OBSERVED buffer lifecycle trial="..trial.." edit_undo_redo=exact stale_revision=rejected")
        local pw=panel()
        api.nvim_win_close(pw,true)
        refresh(b)
        assert(panel()~=pw,"panel not recreated")
        check(b,"9")
        local scratch=api.nvim_create_buf(false,true)
        api.nvim_buf_set_lines(scratch,0,-1,false,{"utility","-- tail"})
        api.nvim_win_set_buf(win,scratch)
        refresh(scratch)
        assert(state.source_context==nil and state.source_bufnr==nil and state.source_winid==nil,
            "non-source replacement retained publication")
        assert(not hud.refresh() and not hud.update_panel()
            and not hud.inspect_source_at_cursor() and hud.get_target_at_panel_cursor()==nil)
        reject(restored)
        local rows=api.nvim_buf_get_lines(api.nvim_win_get_buf(panel()),0,-1,false)
        assert(table.concat(rows,"\n"):find("No active context.",1,true))
        api.nvim_win_set_buf(win,a)
        refresh(a)
        check(a,"7")
        assert(vim.deep_equal(api.nvim_buf_get_lines(b,0,-1,false),
            {"local item = 9","return item","-- tail"}))
        print("OBSERVED buffer lifecycle trial="..trial.." panel_recreated=true utility_replacement=cleared recovery=exact")
    end
    print("PASS Tracker_HUD source buffer lifecycle smoke: trials=3 transitions=9")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL source buffer lifecycle: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
