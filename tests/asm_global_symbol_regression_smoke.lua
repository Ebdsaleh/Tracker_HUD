-- Verify the otherwise-unexpected sixth member in the established ASM
-- profile fixture after passing the active adapter into the symbol collector.
-- Source declaration evidence only; the fixture is never assembled/executed.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root)==1 then vim.opt.runtimepath:append(parser_root) end
    local api=vim.api
    local source=vim.fn.readfile("samples/asm/x86_64/performance_baseline.asm")
    local expected={
        ["label:msg@19"]="msg:",
        ["label:scratch@21"]="scratch:",
        ["global:_start@25"]="global _start",
        ["label:_start@27"]="_start:",
        ["label:helper_one@148"]="helper_one:",
        ["label:helper_two@156"]="helper_two:",
    }
    for key,line in pairs(expected) do
        assert(source[tonumber(key:match("@(%d+)$"))]==line,"profile fixture changed: "..key)
    end
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local controls=require("tracker_hud.hud_controls")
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
    local buf=api.nvim_create_buf(false,false)
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype="asm"
    local win=api.nvim_get_current_win()
    vim.wo[win].foldenable=false
    vim.wo[win].scrolloff=0
    local function member_map(members,expected_set)
        local result={}
        for _,m in ipairs(members) do
            local key=m.kind..":"..m.name.."@"..m.line
            assert(expected_set[key] and not result[key],"unexpected/duplicate member "..key)
            assert(m.id and m.is_binding~=true,"symbol acquired binding identity")
            result[key]=m
        end
        for key in pairs(expected_set) do assert(result[key],"missing "..key) end
        return result
    end
    local function group(snapshot,id)
        for _,g in ipairs(snapshot.sections) do if g.id==id then return g end end
        error("missing group "..id)
    end
    local function check(line,first_line,show_all)
        if controls.is_enabled("show_all_scope_members")~=show_all then
            assert(controls.toggle("show_all_scope_members"))
        end
        api.nvim_win_set_cursor(win,{line,0})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and state.source_bufnr==buf and ctx.cursor.line==line)
        local current={}
        for key,v in pairs(expected) do
            local member_line=tonumber(key:match("@(%d+)$"))
            if member_line>=first_line and member_line<=line then current[key]=v end
        end
        assert(ctx.member_scope and ctx.member_scope.start_line==first_line,
            "unexpected label range start at "..line)
        local all=member_map(ctx.all_scope_members,expected)
        local visible=member_map(ctx.scope_members,current)
        assert(all["global:_start@25"].id~=all["label:_start@27"].id)
        for k,m in pairs(visible) do assert(m.id==all[k].id) end
        if not sections.is_expanded("scope_members") then assert(sections.toggle("scope_members")) end
        local chosen=show_all and ctx.all_scope_members or ctx.scope_members
        local selected=show_all and all or visible
        for _,root in ipairs(tree.build(chosen,ctx)) do nodes.expand_tree(root) end
        assert(hud.update_panel())
        local panelwin
        for _,w in ipairs(api.nvim_list_wins()) do if hud.is_panel_window(w) then panelwin=w end end
        assert(panelwin)
        local rows=api.nvim_buf_get_lines(api.nvim_win_get_buf(panelwin),0,-1,false)
        local targets={}
        for i=1,#rows do
            api.nvim_win_set_cursor(panelwin,{i,0})
            local target=hud.get_target_at_panel_cursor()
            if target then targets[target.id]=target end
        end
        for key,m in pairs(all) do
            if selected[key] then
                assert(targets[m.id] and targets[m.id].source_line==m.line,
                    "wrong panel target "..key)
            else assert(not targets[m.id],"future symbol leaked "..key) end
        end
        local tick=api.nvim_buf_get_changedtick(buf)
        local s=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
            include_scope=true,include_low_level=true,include_rendered_text=true,
            panel_width=api.nvim_win_get_width(panelwin),inspect_mode=inspect.get_mode()})))))
        local recorded=member_map(group(s,"scope_members").records,show_all and expected or current)
        for key,m in pairs(recorded) do assert(m.id==selected[key].id) end
        assert(group(s,"scope_members_selection").records[1].show_all==show_all)
        assert(s.source.buffer_id==buf and s.source.changedtick==tick and s.cursor.line==line
            and state.source_context==ctx and api.nvim_get_current_win()==win
            and api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(rows,api.nvim_buf_get_lines(api.nvim_win_get_buf(panelwin),0,-1,false)))
        local keys=vim.tbl_keys(recorded)
        table.sort(keys)
        print("OBSERVED ASM profile symbols line="..line.." all=6 show_all="..tostring(show_all).." selected="..table.concat(keys,",")
            .." panel=exact recorder=exact")
        return recorded
    end
    assert(not controls.is_enabled("show_all_scope_members"))
    -- Range scopes begin at each label, not at the start of the file.
    local before=check(24,21,false)
    check(25,21,false)
    check(27,27,false)
    check(#source,156,false)
    check(25,21,true)
    assert(vim.deep_equal(check(24,21,false),before),"backward symbol parity")
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source))
    print("PASS Tracker_HUD ASM global directive discovery and label isolation smoke")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL ASM global directive regression: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
