-- CH328 D01: current Scope Members must retain bounded annotation overlays.
-- Real editor refresh, panel targets and frozen recorder; no new adapter rules.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root)==1 then vim.opt.runtimepath:append(parser_root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local controls=require("tracker_hud.hud_controls")
    local sections=require("tracker_hud.hud_sections")
    local nodes=require("tracker_hud.hud_nodes")
    local tree=require("tracker_hud.scope_member_tree")
    local collector=require("tracker_hud.scope_members")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local inspect=require("tracker_hud.inspect_mode")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},
        display="panel",panel_position="right",panel_size=52,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    local source=vim.fn.readfile("samples/python/python_type_parameter_scope_validation.py")
    assert(source[5]=="        return item" and source[12]=="        return self.item"
        and source[14]=="after = 1","fixture changed")
    local buf=api.nvim_create_buf(false,false)
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype="python"
    local win=api.nvim_get_current_win()
    vim.wo[win].foldenable=false
    vim.wo[win].scrolloff=0
    assert(not vim.treesitter.get_parser(buf,"python"):parse()[1]:root():has_error())
    local function annotation_map(members)
        local result={}
        for _,m in ipairs(members) do
            if m.kind=="type_parameter" then
                local key=m.name.."@"..m.line
                assert(not result[key],"duplicate annotation: "..key)
                result[key]=m
            end
        end
        return result
    end
    local function keys(map)
        local list={}
        for k in pairs(map) do list[#list+1]=k end
        table.sort(list)
        return table.concat(list,",")
    end
    local function group(snapshot,id)
        for _,g in ipairs(snapshot.sections) do if g.id==id then return g end end
        error("capture group missing: "..id)
    end
    local function refresh(line,column)
        api.nvim_win_set_cursor(win,{line,column})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and state.source_bufnr==buf and state.source_winid==win
            and ctx.cursor.line==line and ctx.cursor.column==column+1
            and api.nvim_get_current_win()==win,"current context mismatch")
        return ctx
    end
    local function check(line,column,expected,expected_all)
        local ctx=refresh(line,column)
        local current=annotation_map(ctx.scope_members)
        local all=annotation_map(ctx.all_scope_members)
        assert(keys(current)==expected,"annotation selection line "..line..": "..keys(current))
        assert(keys(all)==expected_all,"all annotation identity set: "..keys(all))
        for k,m in pairs(current) do
            assert(m.id==all[k].id and m.annotation_depth==all[k].annotation_depth
                and m.annotation_depth==1 and m.annotation_scope_start_line<=line
                and m.visibility_start_line<=line and m.visibility_end_line>=line,
                "annotation provenance: "..k)
        end
        -- Ordinary member range policy and explicit collector filters are
        -- unchanged; do not conflate current view with full lexical lookup.
        if ctx.member_scope then
            for _,m in ipairs(ctx.scope_members) do
                if m.kind~="type_parameter" and m.line then
                    assert(m.line>=ctx.member_scope.start_line
                        and m.line<=ctx.member_scope.end_line and m.line<=line,
                        "ordinary range selection changed")
                end
            end
        end
        if line==5 or line==12 then
            local strict=collector.select({members=ctx.all_scope_members},{
                start_line=line-1,end_line=line,cursor_line=line})
            assert(keys(annotation_map(strict))=="","explicit range filter widened")
        end
        if not sections.is_expanded("scope_members") then
            assert(sections.toggle("scope_members"))
        end
        for _,root in ipairs(tree.build(ctx.scope_members,ctx)) do nodes.expand_tree(root) end
        assert(hud.update_panel(),"panel update failed")
        local panelwin
        for _,w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then panelwin=w end
        end
        assert(panelwin,"panel missing")
        local rows=api.nvim_buf_get_lines(api.nvim_win_get_buf(panelwin),0,-1,false)
        local targets={}
        for i=1,#rows do
            api.nvim_win_set_cursor(panelwin,{i,0})
            local target=hud.get_target_at_panel_cursor()
            if target then targets[target.id]=target end
        end
        for k,m in pairs(all) do
            if current[k] then
                local target=assert(targets[m.id],"annotation row missing: "..k)
                assert(target.source_line==m.line,"annotation source target mismatch: "..k)
            else
                assert(not targets[m.id],"out-of-scope annotation row leaked: "..k)
            end
        end
        local tick=api.nvim_buf_get_changedtick(buf)
        local snapshot,err=capture.capture_current(config,{include_scope=true,
            include_rendered_text=true,panel_width=api.nvim_win_get_width(panelwin),
            inspect_mode=inspect.get_mode()})
        assert(snapshot,err)
        local decoded=vim.json.decode(assert(export.encode(snapshot)))
        local recorded=annotation_map(group(decoded,"scope_members").records)
        assert(keys(recorded)==expected and decoded.source.changedtick==tick
            and decoded.cursor.line==line and decoded.cursor.byte_column==column
            and group(decoded,"scope_members_selection").records[1].show_all==false)
        for k,m in pairs(recorded) do
            assert(m.id==current[k].id,"recorder annotation ID mismatch: "..k)
        end
        assert(vim.deep_equal(rows,api.nvim_buf_get_lines(api.nvim_win_get_buf(panelwin),0,-1,false))
            and state.source_context==ctx and api.nvim_get_current_win()==win
            and api.nvim_buf_get_changedtick(buf)==tick,"capture disturbed panel")
        print("OBSERVED annotation current line="..line.." members="..keys(current)
            .." all="..keys(all).." panel_targets=exact recorder=exact")
        return current
    end
    local all="P@8,T@1,T@3,T@8,Ts@8,U@3"
    assert(not controls.is_enabled("show_all_scope_members"))
    local initial=check(5,8,"T@3,U@3",all)
    check(12,8,"P@8,T@8,Ts@8",all)
    check(14,0,"",all)
    local backward=check(5,8,"T@3,U@3",all)
    assert(initial["T@3"].id==backward["T@3"].id and initial["U@3"].id==backward["U@3"].id)
    -- Edit only the unused annotation U's spelling throughout the declaration.
    -- This tests fresh source discovery without changing the fixture on disk.
    local changed=source[3]:gsub("%f[%w]U%f[%W]","V")
    assert(changed~=source[3])
    api.nvim_buf_set_lines(buf,2,3,false,{changed})
    check(5,8,"T@3,V@3","P@8,T@1,T@3,T@8,Ts@8,V@3")
    api.nvim_buf_set_lines(buf,2,3,false,{source[3]})
    local restored=check(5,8,"T@3,U@3",all)
    assert(restored["T@3"].id==initial["T@3"].id
        and restored["U@3"].id==initial["U@3"].id
        and vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source))
    print("PASS annotation overlay visibility, exact provenance, panel targets, capture and edit restoration")
    print("PASS Tracker_HUD Python current annotation projection smoke")
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL Python current annotation projection: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
