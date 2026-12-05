-- Checkpoint 316: real Lua/Python capture and export without a new collector.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local registry=require("tracker_hud.adapters.registry")
    local context=require("tracker_hud.context")
    local renderer=require("tracker_hud.hud_sections")
    local controls=require("tracker_hud.hud_controls")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local symbols=require("tracker_hud.symbol_state")
    local config=require("tracker_hud.config").resolve({visual_language={mode="plain"}})
    local orig_context,orig_build,orig_enrich=context.get_cursor_context,renderer.build,symbols.enrich_members
    local ctx,model,projection
    local cc,rc,ec=0,0,0
    context.get_cursor_context=function(...)
        cc=cc+1
        ctx=orig_context(...)
        return ctx
    end
    renderer.build=function(...)
        rc=rc+1
        model,projection=orig_build(...)
        return model,projection
    end
    symbols.enrich_members=function(...)
        ec=ec+1
        return orig_enrich(...)
    end
    local function group(s,id)
        for _,g in ipairs(s.sections) do if g.id==id then return g end end
    end
    local function members(s)
        return assert(group(s,"scope_members")).records
    end
    local function member(s,name,line,kind)
        for _,m in ipairs(members(s)) do
            if m.name==name and (not line or m.line==line) and (not kind or m.kind==kind) then
                return m
            end
        end
    end
    local function count_kind(s,kind)
        local n=0
        for _,m in ipairs(members(s)) do if m.kind==kind then n=n+1 end end
        return n
    end
    local function set_all(enabled)
        if controls.is_enabled("show_all_scope_members")~=enabled then
            assert(controls.toggle("show_all_scope_members"))
        end
    end
    registry.clear()
    for _,lang in ipairs({"lua","python"}) do
        assert(registry.register(require("tracker_hud.adapters."..lang..".init")))
    end
    local dir=vim.fn.tempname()
    assert(vim.fn.mkdir(dir,"p")==1)
    local function exercise()
        local function fixture(lang,path,body,extra)
            set_all(false)
            require("tracker_hud.hud_nodes").reset()
            local lines=vim.fn.readfile(path)
            assert(#lines>0)
            if extra then lines[#lines+1]=extra end
            local buf=vim.api.nvim_create_buf(false,true)
            vim.api.nvim_buf_set_lines(buf,0,-1,false,lines)
            vim.bo[buf].filetype=lang
            vim.api.nvim_set_current_buf(buf)
            local tree=assert(vim.treesitter.get_parser(buf,lang):parse()[1])
            assert(not tree:root():has_error(),path..": parser errors")
            local function take(line,col,all,text)
                set_all(all)
                vim.api.nvim_win_set_cursor(0,{line,col})
                local tick=vim.api.nvim_buf_get_changedtick(buf)
                local win=vim.api.nvim_get_current_win()
                local before_c,before_r,before_e=cc,rc,ec
                local s=assert(capture.capture_current(config,{
                    include_scope=true,include_rendered_text=text,panel_width=200}))
                assert(cc==before_c+1 and rc==before_r+1 and ec==before_e+1,
                    path..": repeated analysis/build/enrichment")
                assert(s.source.buffer_id==buf and s.source.changedtick==tick
                    and s.source.filetype==lang and s.source.adapter==lang
                    and s.cursor.line==line and s.cursor.byte_column==col
                    and vim.api.nvim_get_current_win()==win
                    and vim.deep_equal(vim.api.nvim_win_get_cursor(win),{line,col})
                    and vim.api.nvim_buf_get_changedtick(buf)==tick
                    and vim.deep_equal(s.targets,ctx.targets),"source/target parity")
                local sg=assert(group(s,"scope"))
                local mg=assert(group(s,"scope_members"))
                local sel=assert(group(s,"scope_members_selection"))
                assert(vim.deep_equal(sg.records,projection.scope)
                    and vim.deep_equal(mg.records,projection.scope_members)
                    and vim.deep_equal(mg.records,all and ctx.all_scope_members or ctx.scope_members)
                    and #sel.records==1 and sel.records[1].show_all==all
                    and #sg.records==#ctx.scopes,"exact model evidence")
                for i,record in ipairs(sg.records) do
                    assert(record.label==ctx.path[i]
                        and record.start_line==ctx.scopes[#ctx.scopes-i+1].start_line
                        and record.end_line==ctx.scopes[#ctx.scopes-i+1].end_line)
                end
                local expected={}
                if ctx.source_memory_facts~=nil then
                    expected[#expected+1]="source_memory"
                    assert(vim.deep_equal(group(s,"source_memory").records,ctx.source_memory_facts))
                else assert(not group(s,"source_memory")) end
                for _,section in ipairs(model) do
                    if section.id=="scope" or section.id=="scope_members"
                        or section.id=="warnings" or section.id=="events" or section.id=="heap" then
                        local g=assert(group(s,section.id))
                        expected[#expected+1]=section.id
                        assert(vim.deep_equal(g.rendered_lines,text and section.lines or nil))
                        if section.id=="scope_members" then
                            expected[#expected+1]="scope_members_selection"
                        elseif section.id~="scope" then
                            assert(vim.deep_equal(g.records,ctx[section.id]))
                        end
                    elseif section.id=="show_all_scope_members" then
                        assert(section.control_enabled==all)
                    end
                end
                assert(#expected==#s.sections and not group(s,"registers") and not group(s,"stack"))
                for i,id in ipairs(expected) do assert(s.sections[i].id==id,"model order") end
                for _,m in ipairs(mg.records) do
                    assert(type(m.id)=="string" and m.symbol_state
                        and m.symbol_state.member_id==m.id,"enriched identity")
                    if not all then assert(not m.line or m.line<=line,"future current member") end
                end
                return s
            end
            local function roundtrip(s,name)
                local saved=vim.deepcopy(s)
                local before_c,before_r,before_e=cc,rc,ec
                local payload=assert(export.encode(s))
                local path=dir.."/"..name..".json"
                local written=assert(export.write(s,path))
                local file=assert(io.open(path,"rb"))
                local actual=assert(file:read("*a"))
                assert(file:close())
                assert(actual==payload and written.bytes==#payload
                    and cc==before_c and rc==before_r and ec==before_e
                    and vim.deep_equal(s,saved),"historical export parity")
                local decoded=vim.json.decode(actual)
                assert(decoded.source.filetype==lang
                    and decoded.source.changedtick==s.source.changedtick
                    and #members(decoded)==#members(s)
                    and group(decoded,"scope_members_selection").records[1].show_all
                        ==group(s,"scope_members_selection").records[1].show_all)
                for i,m in ipairs(members(decoded)) do
                    local original=members(s)[i]
                    assert(m.id==original.id and m.name==original.name
                        and m.source_start_line==original.source_start_line
                        and m.source_start_column==original.source_start_column
                        and m.scope_depth==original.scope_depth
                        and m.structural_depth==original.structural_depth
                        and m.annotation_depth==original.annotation_depth,
                        "decoded ownership/identity drift")
                end
                return decoded,written.bytes
            end
            body(take,roundtrip,#lines)
            set_all(false)
            vim.api.nvim_buf_delete(buf,{force=true})
        end
        fixture("lua","samples/lua/lua_loop_bindings_validation.lua",function(take,roundtrip,last)
            local numeric=take(4,4,false,true)
            local index=assert(member(numeric,"index",3,"loop_variable"))
            assert(index.is_binding and index.scope_depth==1
                and index.scope_start_line==3 and index.scope_end_line==5
                and count_kind(numeric,"loop_variable")==1)
            local generic=take(8,4,false,true)
            local key=assert(member(generic,"key",7,"loop_variable"))
            local value=assert(member(generic,"value",7,"loop_variable"))
            assert(count_kind(generic,"loop_variable")==2 and key.is_binding and value.is_binding
                and key.scope_start_line==7 and key.scope_end_line==9
                and key.scope_start_line==value.scope_start_line
                and key.scope_end_line==value.scope_end_line and key.id~=value.id)
            local all=take(4,4,true,true)
            assert(count_kind(all,"loop_variable")==3
                and member(all,"index",3,"loop_variable").id==index.id
                and member(all,"key",7,"loop_variable").id==key.id)
            local decoded,bytes=roundtrip(all,"lua_loops")
            assert(member(decoded,"index",3,"loop_variable").scope_end_line==5)
            local after=take(last,0,false,false)
            assert(count_kind(after,"loop_variable")==0)
            assert(vim.deep_equal(take(4,4,false,true),numeric),"Lua backward/toggle parity")
            print("OBSERVED lua loop export: current_numeric=1 current_generic=2 all=3 after=0 bytes="..bytes)
            print("PASS Lua loop ownership and lifetime capture")
        end,"local after_loops = 1")
        fixture("python","samples/python/python_nested_structural_ownership_validation.py",function(take,roundtrip)
            local current=take(16,29,false,true)
            local payload=assert(member(current,"payload",16,"pattern_binding"))
            assert(not member(current,"nested",17))
            local all=take(16,29,true,true)
            local nested=assert(member(all,"nested",17,"assignment"))
            local full_payload=assert(member(all,"payload",16,"pattern_binding"))
            assert(full_payload.id==payload.id and nested.scope_depth==2 and full_payload.scope_depth==2
                and nested.structural_depth==4 and full_payload.structural_depth==4
                and vim.deep_equal(nested.structural_path,full_payload.structural_path))
            local expected={"while_statement","with_statement","match_statement","case_clause"}
            local starts={11,13,15,16}
            for i,node_type in ipairs(expected) do
                local frame=assert(nested.structural_path[i])
                assert(frame.node_type==node_type and frame.start_line==starts[i] and frame.depth==i)
            end
            local decoded,bytes=roundtrip(all,"python_structure")
            assert(vim.deep_equal(member(decoded,"nested",17).structural_path,nested.structural_path))
            local saved=vim.deepcopy(all)
            local producer=projection.scope_members[1]
            local original_label=producer.label
            producer.label="mutated"
            local isolated=vim.deep_equal(all,saved)
            producer.label=original_label
            assert(isolated,"snapshot aliases producer")
            assert(vim.deep_equal(take(16,29,false,true),current),"Python structural toggle parity")
            print("OBSERVED python structural export: lexical=2 structural=4 current="..#members(current)
                .." all="..#members(all).." bytes="..bytes)
            print("PASS Python structural ownership and Show All capture")
        end)
        fixture("python","samples/python/python_type_parameter_scope_validation.py",function(take,roundtrip)
            -- Preserve nearest-member-scope selection for ordinary members.
            -- Adapter-declared annotation bindings remain visible through
            -- nested lexical scopes when their explicit lifetime contains the cursor.
            local nested=take(5,8,false,true)
            local all=take(5,8,true,true)
            assert(count_kind(all,"type_parameter")==6)
            local names={{"T",1,1},{"T",3,2},{"U",3,2},{"T",8,2},{"Ts",8,2},{"P",8,2}}
            local ids={}
            for _,item in ipairs(names) do
                local m=assert(member(all,item[1],item[2],"type_parameter"))
                assert(m.scope_depth==item[3] and m.annotation_depth==1
                    and #m.annotation_path==1 and not ids[m.id],"annotation identity")
                ids[m.id]=true
            end
            local decoded,bytes=roundtrip(all,"python_annotation")
            for _,item in ipairs(names) do
                local m=member(all,item[1],item[2],"type_parameter")
                local copy=assert(member(decoded,item[1],item[2],"type_parameter"))
                assert(copy.id==m.id and vim.deep_equal(copy.annotation_path,m.annotation_path))
            end
            assert(count_kind(nested,"type_parameter")==2
                and member(nested,"T",3,"type_parameter").id==member(all,"T",3,"type_parameter").id
                and member(nested,"U",3,"type_parameter").id==member(all,"U",3,"type_parameter").id,
                "nested generic function lost visible annotation bindings")
            local method=take(12,8,false,true)
            assert(count_kind(method,"type_parameter")==3
                and member(method,"T",8,"type_parameter").id==member(all,"T",8,"type_parameter").id
                and member(method,"Ts",8,"type_parameter").id==member(all,"Ts",8,"type_parameter").id
                and member(method,"P",8,"type_parameter").id==member(all,"P",8,"type_parameter").id,
                "generic class method lost visible annotation bindings")
            local after=take(14,0,false,false)
            assert(count_kind(after,"type_parameter")==0,"expired annotation selection")
            assert(vim.deep_equal(take(5,8,false,true),nested),"annotation backward parity")
            print("OBSERVED python annotation export: all=6 nested_current="..count_kind(nested,"type_parameter")
                .." method_current="..count_kind(method,"type_parameter").." after=0 bytes="..bytes)
            print("PASS Python annotation ownership, identity and source selection capture")
        end)
    end
    local ok,err=pcall(exercise)
    set_all(false)
    context.get_cursor_context,renderer.build,symbols.enrich_members=orig_context,orig_build,orig_enrich
    vim.fn.delete(dir,"rf")
    assert(ok,err)
    print("PASS Tracker_HUD high-level analysis capture smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL high-level analysis capture: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
