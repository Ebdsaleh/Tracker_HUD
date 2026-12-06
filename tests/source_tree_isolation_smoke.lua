-- CH331: independent expansion choices for colliding source-local IDs.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(root)==1 then vim.opt.runtimepath:append(root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local sections=require("tracker_hud.hud_sections")
    local controls=require("tracker_hud.hud_controls")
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
        api.nvim_buf_set_lines(b,0,-1,false,{"local item = "..value,"return item","-- tail"})
        vim.bo[b].filetype="lua"
        return b
    end
    local function switch(b)
        api.nvim_win_set_buf(win,b)
        api.nvim_win_set_cursor(win,{2,0})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=b,modeline=false})
        assert(state.source_bufnr==b and state.source_winid==win
            and state.source_context and not state.source_context.unavailable
            and api.nvim_get_current_win()==win)
    end
    local function check(b,expanded,value)
        local ctx=state.source_context
        local m
        for _,member in ipairs(ctx.scope_members) do
            if member.kind=="local" and member.name=="item" then assert(not m);m=member end
        end
        assert(m and m.value_text==value)
        local found
        local function visit(n)
            if n.id==m.id then found=n;return true end
            for _,child in ipairs(n.children or {}) do
                if visit(child) then nodes.expand(n.id);return true end
            end
            return false
        end
        for _,r in ipairs(tree.build(ctx.scope_members,ctx)) do visit(r) end
        assert(found and #found.children>0,"fixture must have expandable member")
        if not sections.is_expanded("scope_members") then assert(sections.toggle("scope_members")) end
        assert(hud.update_panel())
        local pw
        for _,w in ipairs(api.nvim_list_wins()) do if hud.is_panel_window(w) then pw=w end end
        assert(pw)
        local rows=api.nvim_buf_get_lines(api.nvim_win_get_buf(pw),0,-1,false)
        local target,row
        for i,line in ipairs(rows) do
            api.nvim_win_set_cursor(pw,{i,0})
            local t=hud.get_target_at_panel_cursor()
            if t and t.id==m.id then
                assert(not target and t.kind=="node" and t.source_line==1)
                target,row=t,line
            end
        end
        local marker=expanded and "[-]" or "[+]"
        assert(target and nodes.is_expanded(m.id,false)==expanded and row:find(marker,1,true),
            "wrong panel expansion: "..tostring(row))
        local tick=api.nvim_buf_get_changedtick(b)
        local s=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
            include_scope=true,include_rendered_text=true,panel_width=api.nvim_win_get_width(pw),
            inspect_mode=inspect.get_mode()})))))
        assert(s.source.buffer_id==b and s.source.changedtick==tick and s.cursor.line==2)
        local group
        for _,g in ipairs(s.sections) do if g.id=="scope_members" then group=g end end
        assert(group)
        local record
        for _,r in ipairs(group.records) do if r.id==m.id then record=r end end
        assert(record and record.value_text==value)
        local rendered=false
        for _,line in ipairs(group.rendered_lines) do
            if line:find(marker,1,true) and line:find("item",1,true) then rendered=true end
        end
        assert(rendered,"wrong Recorder expansion marker")
        assert(api.nvim_get_current_win()==win and state.source_context==ctx
            and vim.deep_equal(rows,api.nvim_buf_get_lines(api.nvim_win_get_buf(pw),0,-1,false)))
        return m.id,target,pw
    end
    for trial=1,3 do
        local a,b=make("7"),make("9")
        switch(a)
        inspect.set_mode("scope_members")
        local id,t=check(a,false,"7")
        assert(hud.toggle_target(t))
        check(a,true,"7")
        switch(b)
        local bid,bt=check(b,false,"9")
        assert(id==bid,"fixture requires colliding member IDs")
        assert(hud.toggle_target(bt))
        local _,bt2=check(b,true,"9")
        assert(hud.toggle_target(bt2))
        check(b,false,"9")
        switch(a)
        local _,_,pw=check(a,true,"7")
        assert(inspect.get_mode()=="scope_members" and not controls.is_enabled("show_all_scope_members"))
        local ok,err=pcall(nodes.with_source,b,function()
            assert(not nodes.is_expanded(id,false))
            error("expected scoped model failure",0)
        end)
        assert(not ok and err=="expected scoped model failure" and nodes.is_expanded(id,false))
        check(a,true,"7")
        print("OBSERVED tree isolation trial="..trial.." colliding_ids=isolated return=preserved capture=exact")
        api.nvim_win_close(pw,true)
        switch(a)
        check(a,true,"7")
        switch(b)
        check(b,false,"9")
        api.nvim_buf_delete(a,{force=true})
        assert(not api.nvim_buf_is_valid(a))
        local fresh=make("7")
        switch(fresh)
        check(fresh,false,"7")
        print("OBSERVED tree isolation trial="..trial.." panel_recreated=preserved wiped_source=fresh")
    end
    print("PASS Tracker_HUD source tree isolation smoke: trials=3 transitions=6")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL source tree isolation: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
