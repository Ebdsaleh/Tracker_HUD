-- CH331: real window closure and deferred owner cleanup. No manual
-- diagnostics or replacement of editor scheduling. Use a queue sentinel.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root)==1 then vim.opt.runtimepath:append(parser_root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local inspect=require("tracker_hud.inspect_mode")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    vim.o.hidden=true
    local function make_buffer(name,value)
        local b=api.nvim_create_buf(false,false)
        api.nvim_buf_set_lines(b,0,-1,false,{"local "..name.." = "..value,"return "..name,"-- tail"})
        vim.bo[b].filetype="lua"
        assert(not vim.treesitter.get_parser(b,"lua"):parse()[1]:root():has_error())
        return b
    end
    local function panel()
        local found
        for _,w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then assert(not found,"duplicate HUD");found=w end
        end
        return found
    end
    local function refresh(w,b,line)
        api.nvim_set_current_win(w)
        api.nvim_win_set_cursor(w,{line,0})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=b,modeline=false})
    end
    local function healthy(w,b,line,name)
        assert(state.source_winid==w and state.source_bufnr==b
            and state.source_context and not state.source_context.unavailable
            and state.source_context.cursor.line==line,"wrong source publication")
        assert(api.nvim_get_current_win()==w and api.nvim_get_current_buf()==b,"source focus lost")
        local pw=assert(panel(),"HUD missing")
        local rows=api.nvim_buf_get_lines(api.nvim_win_get_buf(pw),0,-1,false)
        assert(table.concat(rows,"\n"):find("Current Line: ["..line.."]",1,true),"wrong panel line")
        local tick=api.nvim_buf_get_changedtick(b)
        local record=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
            include_scope=true,include_low_level=true,include_rendered_text=true,
            panel_width=api.nvim_win_get_width(pw),inspect_mode=inspect.get_mode()})))))
        assert(record.source.buffer_id==b and record.source.changedtick==tick
            and record.cursor.line==line and api.nvim_get_current_win()==w,"wrong capture owner")
        local found=false
        for _,m in ipairs(state.source_context.scope_members) do
            if m.name==name then assert(not found);found=true end
        end
        assert(found,"source member missing "..name)
        assert(vim.deep_equal(rows,api.nvim_buf_get_lines(api.nvim_win_get_buf(pw),0,-1,false)))
        return pw
    end
    local function drain()
        local done=false
        vim.schedule(function() done=true end)
        assert(vim.wait(1000,function() return done end,5),"scheduled cleanup did not drain")
    end
    local function split(b)
        vim.cmd("aboveleft split")
        local w=api.nvim_get_current_win()
        api.nvim_win_set_buf(w,b)
        vim.wo[w].foldenable=false
        vim.wo[w].scrolloff=0
        return w
    end
    local survivor=api.nvim_get_current_win()
    for trial=1,3 do
        local a=make_buffer("old_owner",7)
        local b=make_buffer("new_owner",9)
        api.nvim_set_current_win(survivor)
        api.nvim_win_set_buf(survivor,b)
        local old=split(a)
        refresh(old,a,2)
        healthy(old,a,2,"old_owner")
        inspect.set_mode("scope")
        -- Close the published owner while a second source window survives.
        -- Explicit refresh before yielding models a new owner winning the race.
        api.nvim_win_close(old,true)
        assert(not api.nvim_win_is_valid(old))
        refresh(survivor,b,2)
        local pw=healthy(survivor,b,2,"new_owner")
        drain()
        assert(healthy(survivor,b,2,"new_owner")==pw,"deferred close removed new panel")
        assert(inspect.get_mode()=="scope","Inspect changed during owner switch")
        assert(hud.jump_to_target_source({source_line=1,source_column=0}))
        assert(api.nvim_get_current_win()==survivor and api.nvim_get_current_buf()==b
            and vim.deep_equal(api.nvim_win_get_cursor(survivor),{1,0}))
        refresh(survivor,b,2)
        print("OBSERVED lifecycle trial="..trial.." deferred_close=new_owner_preserved")

        -- Quit a normal but unrelated source window. Use real :quit and
        -- QuitPre/WinClosed, not synthetic callbacks.
        local unrelated=split(a)
        refresh(survivor,b,2)
        pw=healthy(survivor,b,2,"new_owner")
        api.nvim_set_current_win(unrelated)
        vim.cmd("quit")
        assert(not api.nvim_win_is_valid(unrelated))
        refresh(survivor,b,2)
        drain()
        assert(healthy(survivor,b,2,"new_owner")==pw,"unrelated quit closed HUD")
        print("OBSERVED lifecycle trial="..trial.." unrelated_quit=owner_preserved")

        -- No replacement source: keep a non-trackable scratch window alive.
        -- Closing the owner must invalidate cached publication, not merely
        -- remove the panel window.
        local scratch=api.nvim_create_buf(false,true)
        vim.bo[scratch].buftype="nofile"
        local hold=split(scratch)
        refresh(survivor,b,2)
        pw=healthy(survivor,b,2,"new_owner")
        api.nvim_set_current_win(hold)
        api.nvim_win_close(survivor,true)
        drain()
        assert(not panel() and not api.nvim_win_is_valid(pw),"orphan panel survived")
        assert(state.source_winid==nil and state.source_bufnr==nil
            and state.source_cursor==nil and state.source_context==nil,"closed source retained state")
        assert(not hud.refresh() and not hud.update_panel()
            and not hud.jump_to_target_source({source_line=1,source_column=0})
            and hud.get_target_at_panel_cursor()==nil,"closed source resurrected")
        assert(api.nvim_get_current_win()==hold and api.nvim_get_current_buf()==scratch,
            "cleanup displaced surviving focus")
        -- Recover on a real source, retaining ordinary user preferences.
        survivor=hold
        api.nvim_win_set_buf(survivor,b)
        refresh(survivor,b,2)
        healthy(survivor,b,2,"new_owner")
        assert(inspect.get_mode()=="scope")
        assert(vim.deep_equal(api.nvim_buf_get_lines(a,0,-1,false),
            {"local old_owner = 7","return old_owner","-- tail"}))
        assert(vim.deep_equal(api.nvim_buf_get_lines(b,0,-1,false),
            {"local new_owner = 9","return new_owner","-- tail"}))
        print("OBSERVED lifecycle trial="..trial.." owner_close=invalidated recovery=exact")
    end
    print("PASS Tracker_HUD source window lifecycle smoke: trials=3 transitions=9")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL source window lifecycle: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
