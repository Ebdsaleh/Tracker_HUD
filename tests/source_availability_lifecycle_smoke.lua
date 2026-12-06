-- CH331: unavailable analysis, filetype ownership and active source deletion.
-- Fault injection is confined to the parser lookup inside this headless test.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(root)==1 then vim.opt.runtimepath:append(root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local nodes=require("tracker_hud.hud_nodes")
    local sections=require("tracker_hud.hud_sections")
    local tree=require("tracker_hud.scope_member_tree")
    local capture=require("tracker_hud.analysis_capture")
    local inspect=require("tracker_hud.inspect_mode")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    vim.o.hidden=true
    local win=api.nvim_get_current_win()
    local lua_lines={"local item = 7","return item","-- tail"}
    local function make(lines,ft)
        local b=api.nvim_create_buf(false,false)
        api.nvim_buf_set_lines(b,0,-1,false,lines)
        vim.bo[b].filetype=ft
        return b
    end
    local function refresh(b)
        assert(api.nvim_get_current_win()==win and api.nvim_get_current_buf()==b)
        api.nvim_win_set_cursor(win,{2,0})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=b,modeline=false})
    end
    local function switch(b)
        api.nvim_win_set_buf(win,b)
        refresh(b)
    end
    local function panel()
        for _,w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then
                return w,api.nvim_buf_get_lines(api.nvim_win_get_buf(w),0,-1,false)
            end
        end
        error("HUD missing")
    end
    local function healthy(b,kind,value)
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and state.source_bufnr==b and state.source_winid==win
            and ctx.cursor.line==2 and api.nvim_get_current_win()==win)
        local member
        for _,m in ipairs(ctx.scope_members) do
            if m.kind==kind and m.name=="item" then assert(not member);member=m end
        end
        assert(member and member.value_text==value)
        if not sections.is_expanded("scope_members") then assert(sections.toggle("scope_members")) end
        local function visit(n)
            if n.id==member.id then return true end
            for _,child in ipairs(n.children or {}) do
                if visit(child) then nodes.expand(n.id);return true end
            end
            return false
        end
        for _,r in ipairs(tree.build(ctx.scope_members,ctx)) do visit(r) end
        assert(hud.update_panel())
        local pw,rows=panel()
        for j,row in ipairs(rows) do
            api.nvim_win_set_cursor(pw,{j,0})
            local target=hud.get_target_at_panel_cursor()
            if target and target.id==member.id then return target,member.id,row end
        end
        error("member target missing")
    end
    local function reject(target)
        local before=api.nvim_win_get_cursor(win)
        assert(not hud.jump_to_target_source(target) and not hud.toggle_target(target))
        assert(api.nvim_get_current_win()==win and vim.deep_equal(before,api.nvim_win_get_cursor(win)))
    end
    local function unavailable(b,stale)
        assert(state.source_bufnr==b and state.source_winid==win
            and state.source_context and state.source_context.unavailable,
            "missing unavailable publication")
        local pw,rows=panel()
        local label=state.source_context.label
        assert(type(label)=="string" and table.concat(rows,"\n"):find(label,1,true),
            "missing unavailable reason")
        for j=1,#rows do
            api.nvim_win_set_cursor(pw,{j,0})
            assert(not hud.get_target_at_panel_cursor(),"unavailable row actionable")
        end
        reject(stale)
        assert(not hud.jump_to_target_source({source_line=1,source_column=0})
            and not hud.update_panel() and not hud.refresh() and not hud.inspect_source_at_cursor(),
            "unavailable context accepted action")
        local result,reason=capture.capture_current(config,{include_scope=true})
        assert(result==nil and type(reason)=="string","unavailable capture accepted")
        assert(vim.deep_equal(rows,api.nvim_buf_get_lines(api.nvim_win_get_buf(pw),0,-1,false)))
    end
    for trial=1,3 do
        local a=make(lua_lines,"lua")
        local b=make({"local item = 9","return item","-- tail"},"lua")
        switch(a)
        inspect.set_mode("scope_members")
        local stale,id=healthy(a,"local","7")
        nodes.expand(id)
        assert(hud.update_panel())
        local tick=api.nvim_buf_get_changedtick(a)
        local original=vim.treesitter.get_parser
        vim.treesitter.get_parser=function(buf,...)
            if buf==a then return nil end
            return original(buf,...)
        end
        local ok,err=pcall(function()
            refresh(a)
            unavailable(a,stale)
        end)
        vim.treesitter.get_parser=original
        assert(ok,err)
        refresh(a)
        stale,id=healthy(a,"local","7")
        assert(nodes.is_expanded(id,false) and api.nvim_buf_get_changedtick(a)==tick)
        print("OBSERVED availability trial="..trial.." missing_parser=non_actionable recovery=exact")

        -- Switch filetype without changing text first: the retained target
        -- must already be rejected before the next context publication.
        vim.bo[a].filetype="trackerhud_missing_adapter"
        reject(stale)
        refresh(a)
        unavailable(a,stale)
        api.nvim_buf_set_lines(a,0,-1,false,{"item = 8","print(item)","# tail"})
        vim.bo[a].filetype="python"
        refresh(a)
        local py,pyid=healthy(a,"assignment","8")
        reject(stale)
        assert(not nodes.is_expanded(id,false),"Lua expansion leaked into Python")
        nodes.expand(pyid)
        api.nvim_buf_set_lines(a,0,-1,false,lua_lines)
        vim.bo[a].filetype="lua"
        refresh(a)
        local current=healthy(a,"local","7")
        reject(py)
        assert(nodes.is_expanded(id,false),"Lua expansion not restored")
        print("OBSERVED availability trial="..trial.." filetype_change=isolated unsupported=non_actionable recovery=exact")

        -- Capture the other buffer without an automatic live publication.
        -- This is the model-only ownership path, not a user workflow change.
        local ctx=state.source_context
        local pw,rows=panel()
        vim.cmd("noautocmd hide buffer "..b)
        api.nvim_win_set_cursor(win,{2,0})
        local result=assert(capture.capture_current(config,{
            include_scope=true,include_rendered_text=true,
            panel_width=api.nvim_win_get_width(pw),inspect_mode=inspect.get_mode()}))
        assert(result.source.buffer_id==b and state.source_context==ctx and state.source_bufnr==a)
        local member,collapsed
        for _,g in ipairs(result.sections) do
            if g.id=="scope_members" then
                for _,m in ipairs(g.records) do if m.id==id then member=m end end
                for _,line in ipairs(g.rendered_lines) do
                    if line:find("item",1,true) and line:find("[+]",1,true) then collapsed=true end
                end
            end
        end
        assert(member and member.value_text=="9" and collapsed)
        assert(nodes.is_expanded(id,false) and vim.deep_equal(rows,
            api.nvim_buf_get_lines(api.nvim_win_get_buf(pw),0,-1,false)))
        vim.cmd("noautocmd hide buffer "..a)
        refresh(a)
        current=healthy(a,"local","7")
        print("OBSERVED availability trial="..trial.." off_owner_capture=isolated live_namespace=preserved")

        -- Give native buffer deletion a surviving normal source window.
        -- Wiping a displayed buffer can close its window; the original
        -- window ID is not a lifetime guarantee of nvim_buf_delete().
        local deleted_win=win
        vim.cmd("aboveleft split")
        local survivor=api.nvim_get_current_win()
        assert(survivor~=deleted_win)
        api.nvim_win_set_buf(survivor,b)
        api.nvim_set_current_win(deleted_win)
        refresh(a)
        current=healthy(a,"local","7")
        assert(state.source_winid==deleted_win and state.source_bufnr==a)
        api.nvim_buf_delete(a,{force=true})
        local done=false
        vim.schedule(function() done=true end)
        assert(vim.wait(1000,function() return done end,5))
        assert(not api.nvim_buf_is_valid(a) and state.source_bufnr~=a,
            "deleted buffer retained publication")
        assert(api.nvim_win_is_valid(survivor)
            and api.nvim_win_get_buf(survivor)==b,"surviving source lost")
        win=api.nvim_get_current_win()
        assert((win==survivor or win==deleted_win) and not hud.is_panel_window(win),
            "native deletion displaced focus outside surviving source windows")
        assert(api.nvim_get_current_buf()~=a and vim.bo[api.nvim_get_current_buf()].buftype=="",
            "deletion did not leave a normal source window")
        reject(current)
        if state.source_bufnr then
            assert(state.source_winid==win and state.source_bufnr==api.nvim_get_current_buf(),
                "replacement publication has wrong owner")
        else
            assert(state.source_context==nil and not hud.refresh() and not hud.update_panel())
        end
        -- Reuse the actual surviving focused window for the next trial.
        switch(b)
        healthy(b,"local","9")
        assert(not nodes.is_expanded(id,false))
        for _,other in ipairs({deleted_win,survivor}) do
            if other~=win and api.nvim_win_is_valid(other) then
                api.nvim_win_close(other,true)
            end
        end
        assert(api.nvim_get_current_win()==win and state.source_bufnr==b
            and state.source_winid==win,"recovery lost source ownership")
        print("OBSERVED availability trial="..trial.." active_delete=retired original_window="
            ..(api.nvim_win_is_valid(deleted_win) and "retained" or "closed")
            .." recovery=exact")
    end
    print("PASS Tracker_HUD source availability lifecycle smoke: trials=3 transitions=12")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL source availability lifecycle: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
