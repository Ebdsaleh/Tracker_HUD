-- CH328: finite Lua/Python semantic assessment of existing capabilities.
-- Independent source expectations, actual expanded panel targets and
-- frozen Recorder projection. No execution or runtime value inference.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local parser_root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(parser_root)==1 then vim.opt.runtimepath:append(parser_root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local sections=require("tracker_hud.hud_sections")
    local controls=require("tracker_hud.hud_controls")
    local nodes=require("tracker_hud.hud_nodes")
    local tree=require("tracker_hud.scope_member_tree")
    local capture=require("tracker_hud.analysis_capture")
    local exporter=require("tracker_hud.analysis_export")
    local inspect=require("tracker_hud.inspect_mode")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=52,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    vim.o.hidden=true
    local win=api.nvim_get_current_win()
    local function group(s,id)
        for _,g in ipairs(s.sections) do if g.id==id then return g end end
        error("missing group "..id)
    end
    local function key(m) return m.name.."@"..m.line end
    local function subset(records,select)
        local map={}
        for _,m in ipairs(records) do
            if select(m) then
                local k=key(m)
                assert(not map[k],"duplicate "..k)
                map[k]=m
            end
        end
        return map
    end
    local function keys(map)
        local list={}
        for k in pairs(map) do list[#list+1]=k end
        table.sort(list)
        return table.concat(list,",")
    end
    local positions=0
    local function exercise(lang,source,select,body)
        nodes.reset()
        local buf=api.nvim_create_buf(false,false)
        api.nvim_buf_set_lines(buf,0,-1,false,source)
        api.nvim_set_current_win(win)
        api.nvim_win_set_buf(win,buf)
        vim.bo[buf].filetype=lang
        vim.wo[win].foldenable=false
        vim.wo[win].scrolloff=0
        assert(not vim.treesitter.get_parser(buf,lang):parse()[1]:root():has_error(),
            "fixture parser error: "..lang)
        local function check(line,column,expected,expected_all,show_all)
            if controls.is_enabled("show_all_scope_members")~=show_all then
                assert(controls.toggle("show_all_scope_members"))
            end
            api.nvim_win_set_cursor(win,{line,column})
            api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
            local ctx=assert(state.source_context)
            assert(not ctx.unavailable and state.source_bufnr==buf and state.source_winid==win
                and ctx.cursor.line==line and ctx.cursor.column==column+1,
                "source publication mismatch")
            local current=subset(ctx.scope_members,select)
            local all=subset(ctx.all_scope_members,select)
            assert(keys(current)==expected,lang.." current line="..line.." actual="..keys(current))
            assert(keys(all)==expected_all,lang.." all line="..line.." actual="..keys(all))
            for k,m in pairs(current) do assert(m.id==all[k].id,"identity drift: "..k) end
            if not sections.is_expanded("scope_members") then assert(sections.toggle("scope_members")) end
            local chosen=show_all and ctx.all_scope_members or ctx.scope_members
            for _,root in ipairs(tree.build(chosen,ctx)) do nodes.expand_tree(root) end
            assert(hud.update_panel())
            local panelwin
            for _,w in ipairs(api.nvim_list_wins()) do
                if hud.is_panel_window(w) then panelwin=w end
            end
            assert(panelwin)
            local panelbuf=api.nvim_win_get_buf(panelwin)
            local rows=api.nvim_buf_get_lines(panelbuf,0,-1,false)
            local targets={}
            for i=1,#rows do
                api.nvim_win_set_cursor(panelwin,{i,0})
                local target=hud.get_target_at_panel_cursor()
                if target then targets[target.id]=target end
            end
            local selected=show_all and all or current
            for k,m in pairs(all) do
                if selected[k] then
                    local target=assert(targets[m.id],"missing panel member: "..k)
                    assert(target.source_line==m.line,"wrong source row: "..k)
                else
                    assert(not targets[m.id],"unexpected panel member: "..k)
                end
            end
            local tick=api.nvim_buf_get_changedtick(buf)
            local snapshot=assert(capture.capture_current(config,{include_scope=true,
                include_rendered_text=true,panel_width=api.nvim_win_get_width(panelwin),
                inspect_mode=inspect.get_mode()}))
            local decoded=vim.json.decode(assert(exporter.encode(snapshot)))
            local recorded=subset(group(decoded,"scope_members").records,select)
            assert(keys(recorded)==keys(selected)
                and decoded.source.buffer_id==buf and decoded.source.changedtick==tick
                and decoded.cursor.line==line and decoded.cursor.byte_column==column
                and group(decoded,"scope_members_selection").records[1].show_all==show_all,
                "recorder selection mismatch")
            for k,m in pairs(recorded) do
                assert(m.id==selected[k].id and m.symbol_state.member_id==m.id,
                    "recorder identity mismatch: "..k)
            end
            assert(vim.deep_equal(rows,api.nvim_buf_get_lines(panelbuf,0,-1,false))
                and state.source_context==ctx and api.nvim_get_current_win()==win
                and api.nvim_get_current_buf()==buf and api.nvim_buf_get_changedtick(buf)==tick,
                "capture disturbed source/panel")
            positions=positions+1
            print("OBSERVED high-level "..lang.." line="..line.." all="..tostring(show_all)
                .." current="..keys(current).." selected="..keys(recorded).." panel=exact")
            return recorded
        end
        body(check,buf)
        assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source),"source not restored")
        if controls.is_enabled("show_all_scope_members") then assert(controls.toggle("show_all_scope_members")) end
    end
    for _,lang in ipairs({"lua","python"}) do
        local lua=lang=="lua"
        local prefix=lua and "    local " or "    "
        local source={lua and "local function example()" or "def example():",
            prefix.."base = 7",prefix.."copied = base",prefix.."flag = "..(lua and "false" or "False"),
            prefix.."future = 99","    return copied",lua and "end" or "",
            lua and "local outside = 1" or "outside = 1"}
        local kind=lua and "local" or "assignment"
        local function select(m)
            return m.kind==kind and (m.name=="base" or m.name=="copied"
                or m.name=="flag" or m.name=="future")
        end
        exercise(lang,source,select,function(check,buf)
            local all="base@2,copied@3,flag@4,future@5"
            check(1,0,"",all,false)
            local on=check(2,4,"base@2",all,false)
            local literal=on["base@2"]
            assert(literal.value_text=="7" and literal.symbol_state.value_label=="7",
                lang.." literal source value lost: text="..tostring(literal.value_text)
                    .." node="..tostring(literal.value_node_type)
                    .." label="..tostring(literal.symbol_state.value_label))
            local value_start=assert(source[2]:find("7",1,true))-1
            assert(literal.value_start_line==2 and literal.value_end_line==2
                and literal.value_start_column==value_start
                and literal.value_end_column==value_start+1,"literal value source range mismatch")
            print("OBSERVED high-level literal "..lang.." text="..literal.value_text
                .." node="..tostring(literal.value_node_type).." column="..value_start)
            local past=check(3,4,"base@2,copied@3",all,false)
            local ref=assert(past["copied@3"].resolved_symbol,"prior source reference unresolved")
            assert(ref.member_id==past["base@2"].id and ref.line==2 and ref.value_text=="7",
                "incorrect reference provenance")
            local flag=check(4,4,"base@2,copied@3,flag@4",all,false)
            assert(flag["flag@4"].value_text==(lua and "false" or "False"),"false literal lost")
            check(6,4,all,all,false)
            local expanded=check(3,4,"base@2,copied@3",all,true)
            assert(expanded["copied@3"].resolved_symbol.member_id==ref.member_id
                and expanded["future@5"].value_text=="99","Show All changed prior reference")
            local back=check(3,4,"base@2,copied@3",all,false)
            assert(vim.deep_equal(back,past),"backward/toggle member parity")
            api.nvim_buf_set_lines(buf,1,2,false,{prefix.."base = 8"})
            local edited=check(3,4,"base@2,copied@3",all,false)
            assert(edited["base@2"].symbol_state.value_label=="8"
                and edited["copied@3"].resolved_symbol.value_text=="8","stale value after edit")
            api.nvim_buf_set_lines(buf,1,2,false,{source[2]})
            assert(vim.deep_equal(check(3,4,"base@2,copied@3",all,false),past),"restored value parity")
            print("PASS "..lang.." source literal/reference provenance, false, future exclusion and edit restoration")
        end)
    end
    local loops=vim.fn.readfile("samples/lua/lua_loop_bindings_validation.lua")
    loops[#loops+1]="local after_loops = 1"
    exercise("lua",loops,function(m) return m.kind=="loop_variable" end,function(check)
        local all="index@3,key@7,value@7"
        local numeric=check(4,4,"index@3",all,false)
        assert(numeric["index@3"].is_binding and numeric["index@3"].scope_start_line==3
            and numeric["index@3"].scope_end_line==5)
        local generic=check(8,4,"key@7,value@7",all,false)
        assert(generic["key@7"].id~=generic["value@7"].id
            and generic["key@7"].scope_start_line==7 and generic["value@7"].scope_end_line==9)
        check(#loops,0,"",all,false)
        check(#loops,0,"",all,true)
        assert(vim.deep_equal(check(4,4,"index@3",all,false),numeric),"loop backward parity")
        print("PASS Lua independent loop lifetimes and historical view")
    end)
    local exceptions=vim.fn.readfile("samples/python/python_exception_alias_lifetime_validation.py")
    exercise("python",exceptions,function(m) return m.name=="err" or m.name=="group" end,function(check)
        local all="err@5,group@12"
        local err=check(6,8,"err@5",all,false)
        assert(err["err@5"].visibility_start_line==5 and err["err@5"].visibility_end_line==7)
        check(8,4,"",all,false)
        local group=check(13,8,"group@12",all,false)
        assert(group["group@12"].visibility_start_line==12 and group["group@12"].visibility_end_line==13)
        check(14,4,"",all,false)
        check(14,4,"",all,true)
        assert(vim.deep_equal(check(6,8,"err@5",all,false),err),"exception backward parity")
        print("PASS Python exception alias lifetimes and historical view")
    end)
    assert(positions==29,"semantic position count changed")
    print("PASS Tracker_HUD Lua/Python high-level diagnostic smoke: positions="..positions)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL high-level diagnostic: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
