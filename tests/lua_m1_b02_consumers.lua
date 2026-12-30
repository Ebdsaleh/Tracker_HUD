-- Full live HUD/Inspect/Recorder v1 contract for the Lua M1 functional batch.
-- Fixture source is parsed, never executed. Uses a disposable source buffer.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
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
    local contexts=require("tracker_hud.context")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=58,visual_language={mode="plain"}}
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    vim.o.hidden=true
    local win=api.nvim_get_current_win()
    local buf=api.nvim_create_buf(false,false)
    local source={
        "local key = 'name'",
        "local store = {10, 20, name='alpha', child={x=1}}",
        "local alias = store",
        "alias[key] = 'beta'",
        "local first = store[1]",
        "local name = store.name",
        "local child = store.child",
        "child.x = 9",
        "local nested = store.child.x",
        "function store:save() local receiver = self end",
        "local method = store.save",
        "do",
        "  local key = 'child'",
        "  local held = store[key]",
        "end",
        "local after = store.name",
        "if flag then alias.name = 'maybe' end",
        "local uncertain = store.name",
        "store.name = 'certain'",
        "local final = store.name",
        "return final",
    }
    api.nvim_buf_set_lines(buf,0,-1,false,source);api.nvim_win_set_buf(win,buf)
    vim.bo[buf].filetype="lua";vim.wo[win].foldenable=false;vim.wo[win].scrolloff=0
    local parser=assert(vim.treesitter.get_parser(buf,"lua"))
    assert(not assert(parser:parse()[1]):root():has_error())
    local checks,visits=0,0
    local function expect(ok,why) checks=checks+1;assert(ok,why) end
    local function members(snapshot,id)
        for _,s in ipairs(snapshot.sections) do if s.id==id then return s.records end end
        error("Missing snapshot group "..id)
    end
    local function pick(ms,kind,name,line,nth)
        local result={}
        for _,m in ipairs(ms) do if m.kind==kind and m.name==name and (not line or m.line==line) then result[#result+1]=m end end
        table.sort(result,function(a,b) return (a.source_start_column or -1)<(b.source_start_column or -1) end)
        assert((nth~=nil and result[nth]~=nil) or (nth==nil and #result==1),"Missing/ambiguous "..name)
        return result[nth or 1]
    end
    local function view(line,col,all)
        api.nvim_set_current_win(win)
        if controls.is_enabled("show_all_scope_members")~=all then assert(controls.toggle("show_all_scope_members")) end
        api.nvim_win_set_cursor(win,{line,col})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local ctx=assert(state.source_context)
        expect(not ctx.unavailable and state.source_bufnr==buf and state.source_winid==win,"source owner unavailable or changed")
        assert(inspect.set_mode("scope_members"))
        if not sections.is_expanded("scope_members") then assert(sections.toggle("scope_members")) end
        local chosen=all and ctx.all_scope_members or ctx.scope_members
        for _,n in ipairs(tree.build(chosen,ctx)) do nodes.expand_tree(n) end
        assert(hud.update_panel())
        local panel
        for _,w in ipairs(api.nvim_list_wins()) do if hud.is_panel_window(w) then panel=w end end
        assert(panel,"HUD panel not rendered")
        local targets={}
        for row=1,api.nvim_buf_line_count(api.nvim_win_get_buf(panel)) do
            api.nvim_win_set_cursor(panel,{row,0})
            local t=hud.get_target_at_panel_cursor();if t and t.id then targets[t.id]=t end
        end
        api.nvim_set_current_win(win);api.nvim_win_set_cursor(win,{line,col})
        local tick=api.nvim_buf_get_changedtick(buf)
        local snap=assert(capture.capture_current(config,{include_scope=true,include_rendered_text=true,
            panel_width=api.nvim_win_get_width(panel),inspect_mode=inspect.get_mode()}))
        local decoded=vim.json.decode(assert(export.encode(snap)))
        expect(decoded.schema_version==1,"Recorder schema changed")
        expect(vim.deep_equal(members(decoded,"scope_members"),chosen),"Recorder/renderer semantic models differ")
        expect(decoded.source.buffer_id==buf and decoded.source.changedtick==tick
            and api.nvim_buf_get_changedtick(buf)==tick and api.nvim_get_current_win()==win
            and vim.deep_equal(api.nvim_win_get_cursor(win),{line,col}),"capture changed source identity")
        for _,m in ipairs(chosen) do
            if m.kind=="local" or m.kind=="assignment" or m.kind=="return_value" or m.kind=="field" then
                local t=targets[m.id]
                expect(t and t.source_line==m.line and t.source_column==m.source_start_column,"HUD target differs: "..m.id)
            end
        end
        visits=visits+1
        return ctx,chosen,table.concat(api.nvim_buf_get_lines(api.nvim_win_get_buf(panel),0,-1,false),"\n")
    end
    local ctx,current,panel=view(#source,7,false)
    local function known(ms,name,kind,label)
        local m=pick(ms,"local",name)
        expect(m.type_label==kind and m.value_label==label,"wrong visible source state for "..name..": "..tostring(m.value_label))
        return m
    end
    known(current,"first","number","store[1] -> 10")
    known(current,"name","string","store.name -> 'beta'")
    known(current,"nested","number","store.child.x -> 9")
    known(current,"after","string","store.name -> 'beta'")
    known(current,"final","string","store.name -> 'certain'")
    expect(pick(current,"local","method").type_label=="function","method field missing in HUD state")
    expect(pick(current,"local","uncertain").type_label=="<unknown>","HUD invented branch outcome")
    expect(panel:find("store[1] -> 10",1,true)~=nil,"numeric list value absent from actual panel text")
    expect(panel:find("store.name -> 'certain'",1,true)~=nil,"final table value absent from actual panel text")
    local original=vim.deepcopy(current)
    local _,all=view(#source,7,true)
    expect(pick(all,"local","receiver").type_label=="<unknown>","implicit self fabricated")
    local result=pick(all,"local","name")
    local ok,id=sections.inspect_scope_members({context=state.source_context,line=result.line,column=result.source_start_column})
    expect(ok and id==result.id,"Inspect did not select same prepared source occurrence")
    local _,inside=view(14,18,false)
    expect(pick(inside,"local","held").type_label=="table","lexical key shadow not used by current view")
    local _,inside_all=view(14,18,true)
    expect(vim.deep_equal(pick(inside,"local","held"),pick(inside_all,"local","held")),"Current/All resolved different table objects")
    -- External accessor clients cannot modify the source model via a nested
    -- resolved_symbol table returned from get_member_state().
    local symbols=require("tracker_hud.symbol_state")
    local m=pick(inside_all,"local","name")
    local before=vim.deepcopy(m)
    local exposed=symbols.get_member_state(m,{})
    expect(exposed.resolved_symbol~=nil,"expected source link")
    exposed.resolved_symbol.value_text="poison"
    expect(vim.deep_equal(m,before),"symbol-state accessor contaminated Recorder/HUD input")
    api.nvim_buf_set_lines(buf,3,4,false,{"alias[key] = 'gamma'"})
    local _,edited,edited_panel=view(#source,7,false)
    known(edited,"name","string","store.name -> 'gamma'")
    known(edited,"first","number","store[1] -> 10")
    expect(edited_panel:find("store.name -> 'gamma'",1,true)~=nil,"edited value absent from actual panel")
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    local _,restored=view(#source,7,false)
    expect(vim.deep_equal(restored,original),"table/key edit-revert changed structural source identity")
    api.nvim_buf_set_lines(buf,0,-1,false,{"local store={10,name='ok'}","store[=", "local result=store.name"})
    api.nvim_win_set_cursor(win,{3,10})
    local bad=contexts.get_cursor_context(buf,config)
    if not bad.unavailable then
        for _,m2 in ipairs(bad.all_scope_members or {}) do
            if m2.name=="result" then expect(m2.type_label=="<unknown>","malformed source retained previous known field") end
        end
    end
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    local _,recovered=view(#source,7,false)
    expect(vim.deep_equal(recovered,original),"malformed recovery poisoned immutable cache")
    expect(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source),"consumer workflow edited source")
    print(string.format("B02 CONSUMER SUMMARY: %d live visits; %d assertions; PASS",visits,checks))
    api.nvim_buf_delete(buf,{force=true})
end
local ok,err=xpcall(run,debug.traceback)
if not ok then io.stderr:write(tostring(err).."\n");vim.cmd("cquit 1") else vim.cmd("qa!") end
