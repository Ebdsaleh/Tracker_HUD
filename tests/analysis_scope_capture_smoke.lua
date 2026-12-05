-- Checkpoint 315: explicit scope projection and actual selected member records.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local registry=require("tracker_hud.adapters.registry")
    local context=require("tracker_hud.context")
    local renderer=require("tracker_hud.hud_sections")
    local controls=require("tracker_hud.hud_controls")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local config=require("tracker_hud.config").resolve({visual_language={mode="plain"}})
    local original_context,original_build=context.get_cursor_context,renderer.build
    local ctx,model,projection
    local cc,rc=0,0
    context.get_cursor_context=function(...)
        cc=cc+1
        ctx=original_context(...)
        return ctx
    end
    renderer.build=function(...)
        rc=rc+1
        model,projection=original_build(...)
        return model,projection
    end
    local function group(s,id)
        for _,g in ipairs(s.sections) do if g.id==id then return g end end
    end
    local function member(records,name)
        for _,m in ipairs(records) do if m.name==name then return m end end
    end
    registry.clear()
    for _,lang in ipairs({"c","cpp"}) do
        assert(registry.register(require("tracker_hud.adapters."..lang..".init")))
        local buf=vim.api.nvim_create_buf(false,true)
        vim.api.nvim_buf_set_lines(buf,0,-1,false,{
            "// scope recording fixture",
            "void example(int value) {",
            "    int prior = 1;",
            "    {",
            "        int value = 2;",
            "        int seen = value;",
            "        int future = 3;",
            "    }",
            "}",
            "void other(void) { int unrelated = 4; }",
        })
        vim.bo[buf].filetype=lang
        vim.api.nvim_set_current_buf(buf)
        local function take(line,col,scope,text)
            vim.api.nvim_win_set_cursor(0,{line,col})
            local tick=vim.api.nvim_buf_get_changedtick(buf)
            local before_c,before_r=cc,rc
            local result=assert(capture.capture_current(config,{
                include_scope=scope,include_rendered_text=text,panel_width=200}))
            assert(cc==before_c+1 and rc==before_r+1,"duplicate analysis/build")
            assert(result.source.changedtick==tick and result.cursor.line==line
                and result.cursor.byte_column==col and vim.api.nvim_buf_get_changedtick(buf)==tick
                and vim.deep_equal(vim.api.nvim_win_get_cursor(0),{line,col}),"source drift")
            if scope~=true then
                assert(projection==nil and not group(result,"scope")
                    and not group(result,"scope_members") and not group(result,"scope_members_selection")
                    and #result.sections==4,"legacy capture changed")
                return result
            end
            local sg,mg,selection=group(result,"scope"),group(result,"scope_members"),group(result,"scope_members_selection")
            assert(sg and mg and selection and #result.sections==7,"scope groups missing")
            assert(vim.deep_equal(sg.records,projection.scope)
                and vim.deep_equal(mg.records,projection.scope_members)
                and vim.deep_equal(selection.records,projection.scope_members_selection),"projection mismatch")
            assert(#sg.records==#ctx.scopes and #selection.records==1
                and selection.records[1].show_all==controls.is_enabled("show_all_scope_members")
                and selection.rendered_lines==nil,"scope selection provenance")
            for i,record in ipairs(sg.records) do
                local original=ctx.scopes[#ctx.scopes-i+1]
                assert(record.label==original.label and record.start_line==original.start_line
                    and record.end_line==original.end_line and record.kind==original.kind
                    and record.node_type==original.node_type and record.label==ctx.path[i]
                    and record.construct==nil and record.scope==nil,"scope path projection")
            end
            local expected={}
            local chosen=selection.records[1].show_all and ctx.all_scope_members or ctx.scope_members
            for _,m in ipairs(chosen) do expected[#expected+1]=m end
            assert(vim.deep_equal(mg.records,expected),"selected enriched member parity")
            local order={"source_memory"}
            for _,section in ipairs(model) do
                local g=group(result,section.id)
                if g then
                    order[#order+1]=section.id
                    assert(vim.deep_equal(g.rendered_lines,text and section.lines or nil),"text parity")
                    if section.id=="scope_members" then order[#order+1]="scope_members_selection" end
                elseif section.id=="show_all_scope_members" then
                    assert(section.control_enabled==selection.records[1].show_all,"control parity")
                end
            end
            for i,id in ipairs(order) do assert(result.sections[i].id==id,"group order") end
            assert(#order==#result.sections)
            return result
        end
        assert(not controls.is_enabled("show_all_scope_members"))
        local legacy=take(6,8,false,true)
        assert(vim.deep_equal(take(6,8,"true",true),legacy),"non-boolean scope opt-in")
        local current=take(6,8,true,true)
        local cur=group(current,"scope_members").records
        assert(#group(current,"scope").records>0 and member(cur,"seen")
            and not member(cur,"future") and not member(cur,"unrelated"),lang..": current selection")
        local original_seen=member(cur,"seen")
        assert(original_seen.id and original_seen.symbol_state and original_seen.source_start_line==6)
        local function variable(records,name,line)
            for _,m in ipairs(records) do
                if m.kind=="variable" and m.name==name and m.line==line then return m end
            end
            error("missing initialized variable "..name)
        end
        local function raw_reference(records)
            local m=variable(records,"seen",6)
            assert(m.value_text=="value" and m.value_node_type=="identifier"
                and m.symbol_state.value_label=="value" and m.resolved_symbol==nil,
                "initializer reference must stay raw, not link to an outer parameter")
        end
        raw_reference(cur)
        assert(variable(cur,"value",5).value_text=="2")
        local saved=vim.deepcopy(current)
        assert(controls.toggle("show_all_scope_members"))
        local all=take(6,8,true,true)
        local ar=group(all,"scope_members").records
        assert(#ar>#cur and member(ar,"future") and member(ar,"unrelated")
            and member(ar,"seen").id==original_seen.id,lang..": Show All selection")
        raw_reference(ar)
        local inner,outer
        for _,m in ipairs(ar) do
            if m.name=="value" and m.line==5 then inner=m end
            if m.name=="value" and m.line==2 then outer=m end
        end
        assert(inner and outer and inner.id~=outer.id and inner.scope_depth>outer.scope_depth,
            lang..": binding ownership")
        local decoded=vim.json.decode(assert(export.encode(all)))
        local decoded_members=group(decoded,"scope_members").records
        assert(member(decoded_members,"future").id==member(ar,"future").id
            and group(decoded,"scope_members_selection").records[1].show_all==true,
            "export selection provenance")
        local bare=take(6,8,true,false)
        assert(vim.deep_equal(group(bare,"scope_members").records,ar),"text affected records")
        assert(controls.toggle("show_all_scope_members"))
        assert(vim.deep_equal(take(6,8,true,true),current),"toggle round trip")
        projection.scope_members[1].label="mutated"
        assert(vim.deep_equal(current,saved),"capture aliases renderer records")
        local early=take(1,0,true,true)
        assert(not member(group(early,"scope_members").records,"future"),"backward selection")
        print("OBSERVED "..lang.." scope capture: scopes="..#group(all,"scope").records
            .." current="..#cur.." all="..#ar.." groups="..#all.sections)
        print("PASS "..lang.." scope path, enriched member identity, Show All, export and isolation")
        vim.api.nvim_buf_delete(buf,{force=true})
    end
    context.get_cursor_context,renderer.build=original_context,original_build
    print("PASS Tracker_HUD analysis scope capture smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis scope capture: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
