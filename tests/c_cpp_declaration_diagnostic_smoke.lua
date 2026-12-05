-- CH329: native declaration provenance and standard availability through the
-- actual expanded Scope Members panel and frozen Recorder. Source evidence only.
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
        local previous_ids={}
        local function check(line,column,expected,expected_all,show_all,standard)
            if controls.is_enabled("show_all_scope_members")~=show_all then
                assert(controls.toggle("show_all_scope_members"))
            end
            api.nvim_win_set_cursor(win,{line,column})
            api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
            local ctx=assert(state.source_context)
            assert(not ctx.unavailable and state.source_bufnr==buf and state.source_winid==win
                and ctx.cursor.line==line and ctx.cursor.column==column+1,
                "source publication mismatch")
            if standard then assert(ctx.targets.standard==standard,"wrong active standard") end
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
            local selected_ids={}
            for _,m in pairs(selected) do selected_ids[m.id]=true end
            for id in pairs(previous_ids) do
                if not selected_ids[id] then
                    assert(not targets[id],"stale panel target "..id)
                end
            end
            previous_ids=selected_ids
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
            if standard then assert(decoded.targets.standard==standard,"Recorder standard mismatch") end
            for k,m in pairs(recorded) do
                assert(m.id==selected[k].id and m.symbol_state.member_id==m.id,
                    "recorder identity mismatch: "..k)
                for _,field in ipairs({"kind","is_binding","shadows_member_id",
                    "scope_start_line","scope_end_line","value_text","source_node_type"}) do
                    assert(m[field]==selected[k][field],"Recorder declaration evidence mismatch: "..k.." "..field)
                end
            end
            assert(vim.deep_equal(rows,api.nvim_buf_get_lines(panelbuf,0,-1,false))
                and state.source_context==ctx and api.nvim_get_current_win()==win
                and api.nvim_get_current_buf()==buf and api.nvim_buf_get_changedtick(buf)==tick,
                "capture disturbed source/panel")
            positions=positions+1
            print("OBSERVED declaration "..lang.." standard="..tostring(standard or ctx.targets.standard or "none").." line="..line.." all="..tostring(show_all)
                .." current="..keys(current).." selected="..keys(recorded).." panel=exact")
            return recorded
        end
        body(check,buf)
        assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source),"source not restored")
        if controls.is_enabled("show_all_scope_members") then assert(controls.toggle("show_all_scope_members")) end
    end
    for _,lang in ipairs({"c","cpp"}) do
        -- Existing CH254 source oracle, unchanged declaration positions.
        local source={
            "void prototype(int item);",
            "int item = 0;",
            "void example(int item) {",
            "    void local_proto(int item);",
            "    {",
            "        int item = 1;",
            "        consume(item);",
            "    }",
            "    consume(item);",
            "}",
            "void sibling(int item) {",
            "    {",
            "        int item = 2;",
            "    }",
            "}",
            "void accepts(void (*callback)(int hidden));",
        }
        local function select(m)
            return (m.kind=="parameter" or m.kind=="variable")
                and (m.name=="item" or m.name=="hidden")
        end
        exercise(lang,source,select,function(check)
            local all="hidden@16,item@1,item@11,item@13,item@2,item@3,item@4,item@6"
            local nested=check(7,8,"item@6",all,false)
            local every=check(7,8,"item@6",all,true)
            local ids={}
            for k,m in pairs(every) do assert(not ids[m.id],"collapsed declaration identity");ids[m.id]=k end
            for _,k in ipairs({"item@1","item@4","hidden@16"}) do
                assert(every[k].kind=="parameter" and every[k].is_binding~=true
                    and every[k].shadows_member_id==nil,"prototype acquired binding: "..k)
            end
            for k,prior in pairs({["item@3"]="item@2",["item@6"]="item@3",
                ["item@11"]="item@2",["item@13"]="item@11"}) do
                assert(every[k].is_binding==true and every[k].shadows_member_id==every[prior].id,
                    "wrong historical shadow link: "..k)
            end
            assert(every["item@2"].kind=="variable" and every["item@2"].is_binding==true
                and every["item@2"].shadows_member_id==nil)
            assert(every["item@3"].scope_start_line==3 and every["item@3"].scope_end_line==10
                and every["item@11"].scope_start_line==11 and every["item@11"].scope_end_line==15)
            local function initializer(m,line,value)
                local start=assert(source[line]:find("= "..value,1,true))+1
                assert(m.value_text==value and m.symbol_state.value_label==value
                    and m.value_start_line==line and m.value_end_line==line
                    and m.value_start_column==start and m.value_end_column==start+#value,
                    lang.." initializer @"..line.." text="..tostring(m.value_text)
                        .." label="..tostring(m.symbol_state.value_label))
                print("OBSERVED declaration initializer "..lang.." line="..line
                    .." text="..m.value_text.." byte_column="..start)
            end
            assert(nested["item@6"].shadows_member_id==every["item@3"].id,
                "current-view historical shadow link lost")
            initializer(nested["item@6"],6,"1")
            initializer(every["item@2"],2,"0")
            local sibling=check(13,8,"item@13",all,false)
            assert(sibling["item@13"].shadows_member_id==every["item@11"].id,
                "sibling current-view historical shadow link lost")
            initializer(sibling["item@13"],13,"2")
            assert(vim.deep_equal(check(7,8,"item@6",all,false),nested),
                "backward declaration parity")
            print("PASS "..lang.." definition/prototype identity and historical shadow links")
        end)
    end
    -- Same buffer and syntax, changing only the declared semantic standard.
    -- This is a source-model availability test, not compiler conformance.
    local source={
        "// standard=cpp17;",
        "int ordinary = 7;",
        "template <typename T>",
        "concept VisibleConcept = true;",
        "void example(int amount) {",
        "    int local_value = 9;",
        "    auto [alpha, beta] = make_pair();",
        "    consume(local_value);",
        "}",
    }
    local function select(m)
        if type(m.name)=="string" and (m.name:find("alpha",1,true) or m.name:find("beta",1,true)) then
            assert(m.name=="alpha" or m.name=="beta","composite structured member: "..m.name)
            assert(m.kind=="variable","wrong structured role")
            return true
        end
        if m.name=="VisibleConcept" then
            assert(m.kind=="symbol","wrong concept role")
            return true
        end
        return (m.name=="ordinary" or m.name=="local_value") and m.kind=="variable"
            or m.name=="amount" and m.kind=="parameter"
    end
    exercise("cpp",source,select,function(check,buf)
        local base="amount@5,local_value@6"
        local enabled="alpha@7,amount@5,beta@7,local_value@6"
        local initial_all=enabled..",ordinary@2"
        local before=check(6,4,base,initial_all,false,"cpp17")
        local on=check(7,4,enabled,initial_all,false,"cpp17")
        assert(on["alpha@7"].is_binding==true and on["beta@7"].is_binding==true
            and on["alpha@7"].id~=on["beta@7"].id,"structured identity")
        local initial=check(8,4,enabled,initial_all,true,"cpp17")
        for _,case in ipairs({
            {standard="cpp14",structured=false,concept=false},
            {standard="cpp20",structured=true,concept=true},
            {standard="cpp98",structured=false,concept=false},
            {standard="cpp23",structured=true,concept=true},
            {standard="cpp17",structured=true,concept=false},
        }) do
            api.nvim_buf_set_lines(buf,0,1,false,{"// standard="..case.standard..";"})
            local current=case.structured and enabled or base
            local all=current..",ordinary@2"
            if case.concept then all="VisibleConcept@4,"..all end
            local selected=check(8,4,current,all,true,case.standard)
            for _,k in ipairs({"ordinary@2","local_value@6","amount@5"}) do
                assert(selected[k].id==initial[k].id,"ordinary control changed: "..k)
            end
            if case.structured then
                assert(selected["alpha@7"].id==initial["alpha@7"].id
                    and selected["beta@7"].id==initial["beta@7"].id
                    and selected["alpha@7"].is_binding and selected["beta@7"].is_binding)
            end
            if case.concept then assert(selected["VisibleConcept@4"].is_binding~=true) end
            check(8,4,current,all,false,case.standard)
        end
        assert(vim.deep_equal(check(8,4,enabled,initial_all,true,"cpp17"),initial),
            "restored standard projection parity")
        assert(vim.deep_equal(check(6,4,base,initial_all,false,"cpp17"),before),
            "backward standard projection parity")
        print("PASS C++ structured binding and concept availability, standard transitions and ordinary controls")
    end)
    assert(positions==23,"declaration position count changed")
    print("PASS Tracker_HUD C/C++ declaration diagnostic smoke: positions="..positions)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL C/C++ declaration diagnostic: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
