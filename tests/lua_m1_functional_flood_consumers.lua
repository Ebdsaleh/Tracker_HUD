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
        "local token = 7; local token = 9",
        "local x, y = 1, 2",
        "x, y = y, x",
        "local book = {left=token,right=x}",
        "local alias = book",
        "alias.left = 12",
        "local view = book.left",
        "do",
        "  local token = 'nested'",
        "  local inner = token",
        "end",
        "local after = token",
        "local function transform(token)",
        "  local held = token",
        "  return held",
        "end",
        "local once = after",
        "return once",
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
        return ctx,chosen
    end
    local root,root_members=view(18,7,false)
    expect(pick(root_members,"local","view").value_label=="book.left -> 12","table write did not reach HUD")
    expect(pick(root_members,"local","after").value_label=="token -> 9","scope exit lost outer local")
    expect(pick(root_members,"local","once").value_label=="after -> 9","alias source snapshot lost")
    local original=vim.deepcopy(root_members)
    local _,all=view(18,7,true)
    expect(pick(all,"local","inner").value_label=="token -> 'nested'","nested source value mismatch")
    local second=pick(all,"local","token",1,2)
    local col=assert(source[1]:find("token",assert(source[1]:find("token",1,true))+5,true))-1
    local ok,selected=sections.inspect_scope_members({context=state.source_context,line=1,column=col})
    expect(ok and selected==second.id,"Inspect did not select exact same-line binding")
    local inner,inside=view(10,16,false)
    expect(pick(inside,"local","inner").value_label=="token -> 'nested'","Current lost lexical blocker")
    local _,all_inside=view(10,16,true)
    expect(vim.deep_equal(pick(inside,"local","inner"),pick(all_inside,"local","inner")),"Current/All changed derived state")
    local _,param=view(14,16,false)
    expect(pick(param,"local","held").type_label=="<unknown>","parameter runtime value invented")
    -- Direct off-focus Lua API must refuse rather than mix cursor/buffer state.
    local foreign=api.nvim_create_buf(false,true)
    api.nvim_buf_set_lines(foreign,0,-1,false,{"local wrong = 99"});vim.bo[foreign].filetype="lua"
    local before=api.nvim_win_get_cursor(win)
    expect(contexts.get_cursor_context(foreign,config).unavailable==true,"foreign buffer was analysed at current cursor")
    expect(api.nvim_get_current_win()==win and vim.deep_equal(before,api.nvim_win_get_cursor(win)),"foreign request switched editor focus")
    api.nvim_buf_delete(foreign,{force=true})
    -- Edit and restore exact source, without executing it or touching a file.
    api.nvim_buf_set_lines(buf,5,6,false,{"alias.left = 'changed'"})
    local _,edited=view(18,7,false)
    expect(pick(edited,"local","view").type_label=="string" and pick(edited,"local","view").value_label=="book.left -> 'changed'","edit reused stale table state")
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    local _,restored=view(18,7,false)
    expect(vim.deep_equal(restored,original),"edit/revert changed source identity or state")
    local _,warm=view(18,7,false)
    expect(vim.deep_equal(warm,restored),"warm refresh changed source snapshot")
    -- A new bad tree cannot certify the previous valid snapshot's value.
    api.nvim_buf_set_lines(buf,0,-1,false,{"local value = 1", "local value =", "return value"})
    api.nvim_win_set_cursor(win,{3,7})
    local bad=contexts.get_cursor_context(buf,config)
    if not bad.unavailable then
        for _,m in ipairs(bad.all_scope_members or {}) do
            if m.kind=="return_value" then expect(m.type_label=="<unknown>","malformed syntax retained known value") end
        end
    end
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    local _,final=view(18,7,false)
    expect(vim.deep_equal(final,original),"recovery did not restore original prepared state")
    expect(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source),"source text changed")
    -- Simulate an editor revision change during preparation. The public API
    -- must refuse the stale result instead of publishing a hybrid snapshot.
    local lua_context=require("tracker_hud.adapters.lua.source_context")
    local prepare=lua_context.prepare
    lua_context.prepare=function(...)
        local result=prepare(...)
        api.nvim_buf_set_lines(buf,0,1,false,{"local token = 0"})
        return result
    end
    local ok_race,raced=pcall(contexts.get_cursor_context,buf,config)
    lua_context.prepare=prepare
    expect(ok_race and raced.unavailable and raced.cursor==nil,"changed revision was published as current")
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    local _,recovered=view(18,7,false)
    expect(vim.deep_equal(recovered,original),"revision refusal poisoned recovery cache")
    -- The built-in engine must not reinterpret an independently registered
    -- third-party Lua adapter, even though its filetype is also Lua.
    local registry=require("tracker_hud.adapters.registry")
    local external=vim.deepcopy(require("tracker_hud.adapters.lua.init"))
    external.name="b01_external_lua"
    registry.clear();assert(registry.register(external))
    local untouched=contexts.get_cursor_context(buf,config)
    expect(not untouched.unavailable,"external Lua adapter became unavailable")
    local prepared=require("tracker_hud.symbol_snapshot")
    for _,m in ipairs(untouched.all_scope_members or {}) do
        expect(not prepared.has(m),"built-in source semantics applied to external adapter")
    end
    api.nvim_buf_delete(buf,{force=true})
    print(string.format("PASS B01 HUD/Inspect/Recorder v1: %d visits, %d assertions",visits,checks))
end
local ok,err=xpcall(run,debug.traceback)
if not ok then io.stderr:write(tostring(err).."\n");vim.cmd("cquit 1") else vim.cmd("qa!") end
