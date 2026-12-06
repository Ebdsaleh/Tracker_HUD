-- CH332: source oracle -> actual focused diagram and persistent bank.
-- Recorder section text is not the live presentation overlay.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(root)==1 then vim.opt.runtimepath:append(root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local inspect=require("tracker_hud.inspect_mode")
    local highlights=require("tracker_hud.highlights")
    local visual=require("tracker_hud.visual_language")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=80,highlights={enabled=true},
        visual_language={mode="rich",colors={enabled=true}},presentation={mode="diagram"}}
    local ns=assert(api.nvim_get_namespaces().tracker_hud_render_highlights)
    local submitted={}
    local real_set=api.nvim_buf_set_extmark
    api.nvim_buf_set_extmark=function(b,n,row,col,opts)
        local id=real_set(b,n,row,col,opts)
        if n==ns then
            submitted[b]=submitted[b] or {}
            submitted[b][id]={row=row,col=col,opts=vim.deepcopy(opts)}
        end
        return id
    end
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    local control=api.nvim_create_buf(false,true)
    local control_ns=api.nvim_create_namespace("tracker_hud_test_diagram_readback")
    api.nvim_buf_set_lines(control,0,-1,false,{"0123"})
    local function native(group,priority)
        local id=real_set(control,control_ns,0,0,{
            end_row=0,end_col=4,hl_group=group,priority=priority})
        local m=api.nvim_buf_get_extmark_by_id(control,control_ns,id,{details=true})
        assert(#m==3 and m[1]==0 and m[2]==0 and m[3].end_row==0 and m[3].end_col==4)
        assert(api.nvim_buf_del_extmark(control,control_ns,id))
        return m[3]
    end
    local source={"bits 64","mov ah, 0x3C","mov rax, 0x123456789ABCDEF0",
        "mov rdi, 0","mov rbx, 18446744073709551615","mov rax, r8","mov eax, esi","nop"}
    local buf=api.nvim_create_buf(false,false)
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype="asm"
    local win=api.nvim_get_current_win()
    assert(vim.treesitter.get_parser(buf,"asm"):parse()[1])
    local function spec(line,status,bytes,value,mask,bits)
        return {line=line,status=status,bytes=bytes,value=value,mask=mask,bits=bits}
    end
    local function ah(byte)
        return spec(2,"partial","[??][??][??][??][??][??]["..byte.."][??]",nil,
            "0x000000000000FF00","0x000000000000"..byte.."00")
    end
    local partial=ah("3C")
    local full=spec(3,"known","[12][34][56][78][9A][BC][DE][F0]","1311768467463790320")
    local zero=spec(4,"known","[00][00][00][00][00][00][00][00]","0")
    local wide=spec(5,"known","[FF][FF][FF][FF][FF][FF][FF][FF]","18446744073709551615")
    local unknown=spec(6,"unknown","[??][??][??][??][??][??][??][??]")
    local eax=spec(7,"partial","[00][00][00][00][??][??][??][??]",nil,
        "0xFFFFFFFF00000000","0x0000000000000000")
    local positions=0
    local function check(line,col,wanted,focus_name,alias,carried)
        api.nvim_win_set_cursor(win,{line,col})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and state.source_bufnr==buf and state.source_winid==win
            and ctx.cursor.line==line and api.nvim_get_current_win()==win)
        if inspect.get_mode()~="registers" then
            assert(inspect.set_mode("registers"))
            assert(hud.update_panel())
        end
        local pw
        for _,w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then assert(not pw);pw=w end
        end
        assert(pw)
        local pb=api.nvim_win_get_buf(pw)
        local rows=api.nvim_buf_get_lines(pb,0,-1,false)
        local function exact(text,first,last)
            local found
            for i=first or 1,last or #rows do
                if rows[i]==text then assert(not found,"duplicate row "..text);found=i end
            end
            return assert(found,"missing exact row "..text.." at "..line..":"..col)
        end
        local heading=exact("Byte diagram (source inference, not live CPU state):")
        local bank=exact("Persistent register state (through cursor):")
        assert(heading<bank)
        local marks=api.nvim_buf_get_extmarks(pb,ns,0,-1,{details=true})
        local function cell_span(row,first,last,style,relevance)
            local base=assert(highlights.group_name(config,style))
            local modifier=assert(highlights.group_name(config,relevance))
            local composite=base..visual.style_suffixes[relevance]
            local matched=0
            for _,m in ipairs(marks) do
                if m[2]==row-1 and m[3]==first-1 and m[4].end_col==last then
                    local req=assert((submitted[pb] or {})[m[1]])
                    local o=req.opts
                    local g=o.hl_group
                    if g==composite or (type(g)=="table" and #g==2
                        and g[1]==base and g[2]==modifier) then
                        assert(req.row==m[2] and req.col==m[3] and o.end_row==m[2]
                            and m[4].end_row==m[2] and o.end_col==last
                            and o.priority==visual.highlight_priority_for(style,420))
                        local reference=native(g,o.priority)
                        assert(vim.deep_equal(reference.hl_group,m[4].hl_group)
                            and reference.priority==m[4].priority,
                            "native cell readback mismatch: "..vim.inspect(m))
                        matched=matched+1
                    end
                end
            end
            assert(matched==1,"incorrect cell style "..style.."/"..relevance
                .." at "..line..":"..col.." row="..rows[row].." byte="..first)
        end
        local function cells(row,current,coverage)
            local count=0
            for start,token,finish in rows[row]:gmatch("()(%[[%x?~][%x?~]%])()") do
                count=count+1
                if not coverage or coverage[count] then
                    local style=token=="[??]" or token=="[~?]"
                    style=style and "unresolved" or (current and "affected" or "immediate")
                    cell_span(row,start,finish-1,style,current and "current" or "historical")
                end
            end
            assert(count==8,"incorrect byte count")
        end
        local expected_count=0
        for name,e in pairs(wanted) do
            local current=e.line==line
            local expected=string.format("  %s %-4s %s  %-7s @ line %d",
                current and ">" or " ",name,e.bytes,e.status,e.line)
            local row=exact(expected,bank+1)
            cells(row,current)
            expected_count=expected_count+1
        end
        if expected_count==0 then
            exact("  No source-established 64-bit register state yet.",bank+1)
        else
            local legend=exact("  > = register whose latest state change is on the current line.",bank+1)
            assert(legend-bank-1==expected_count,"unexpected persistent bank row")
            exact("  Earlier rows remain because their reduced state still reaches this cursor.",legend+1)
        end
        if focus_name then
            local e=assert(wanted[focus_name])
            exact("  "..focus_name.."  (64 bits = 8 bytes)",heading+1,bank-1)
            local row=exact("  "..e.bytes,heading+1,bank-1)
            local coverage={}
            if alias=="AH" then coverage[7]=true
            elseif alias=="EAX" then for j=5,8 do coverage[j]=true end
            else for j=1,8 do coverage[j]=true end end
            cells(row,not carried,coverage)
            if e.mask then
                exact("  Known mask: "..e.mask,heading+1,bank-1)
                exact("  Known bits: "..e.bits,heading+1,bank-1)
            elseif e.status=="known" then
                exact("  Bits: 0x"..e.bytes:gsub("[%[%]]",""),heading+1,bank-1)
            else
                exact("  ?? = unknown byte (value status: unknown)",heading+1,bank-1)
            end
            if alias=="AH" then
                exact("  > AH   [..][..][..][..][..][..][##][..]  bits 15..8",heading+1,bank-1)
            end
            local carry_text="  Carried state: the current source effect has not been reached yet."
            if carried then
                exact(carry_text,heading+1,bank-1)
                exact("  Latest proven change is from line "..e.line..".",heading+1,bank-1)
            else
                for j=heading+1,bank-1 do assert(rows[j]~=carry_text) end
            end
        else
            exact("  No register fact at this cursor position.",heading+1,bank-1)
        end
        -- Compare source records independently of the overlay. At a
        -- mnemonic the earlier fact must come from the pre-line group.
        local tick=api.nvim_buf_get_changedtick(buf)
        local snapshot=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
            include_scope=true,include_low_level=true,include_rendered_text=true,
            panel_width=api.nvim_win_get_width(pw),inspect_mode=inspect.get_mode()})))))
        local groups={}
        for _,g in ipairs(snapshot.sections) do groups[g.id]=g.records end
        local function record(records,name)
            local found
            for _,r in ipairs(records) do
                if r.name==name:lower() then assert(not found);found=r end
            end
            return assert(found,"missing register "..name)
        end
        for name,e in pairs(wanted) do
            local before=carried and name==focus_name
            local live=record(before and ctx.registers_before_current_line or ctx.registers,name)
            local saved=record(groups[before and "registers_before_current_line" or "registers"],name)
            for _,r in ipairs({live,saved}) do
                assert(r.source_line==e.line)
                if e.status=="known" then
                    assert(r.resolved==true and tostring(r.value)==e.value)
                elseif e.mask then
                    local mask=assert(r.metadata.partial_value)
                    assert(r.resolved==false and mask.known_mask==e.mask and mask.known_value==e.bits)
                else assert(r.resolved==false) end
            end
            assert(live.id==saved.id and live.value==saved.value and live.resolved==saved.resolved)
        end
        assert(snapshot.source.buffer_id==buf and snapshot.source.changedtick==tick
            and snapshot.cursor.line==line and snapshot.cursor.byte_column==col
            and state.source_context==ctx and inspect.get_mode()=="registers"
            and api.nvim_get_current_win()==win and api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(api.nvim_win_get_cursor(win),{line,col})
            and vim.deep_equal(rows,api.nvim_buf_get_lines(pb,0,-1,false)))
        positions=positions+1
        print("OBSERVED live diagram line="..line.." col="..col.." bank="..expected_count
            .." focus="..tostring(focus_name or "none").." carried="..tostring(carried==true)
            .." bytes=exact cell_spans=exact recorder=exact")
        return rows
    end
    check(1,0,{})
    check(2,4,{RAX=partial},"RAX","AH")
    local carried=check(3,0,{RAX=partial},"RAX","AH",true)
    check(3,4,{RAX=full},"RAX","RAX")
    check(4,4,{RAX=full,RDI=zero},"RDI","RDI")
    check(5,4,{RAX=full,RDI=zero,RBX=wide},"RBX","RBX")
    check(6,4,{RAX=unknown,RDI=zero,RBX=wide},"RAX","RAX")
    check(7,4,{RAX=eax,RDI=zero,RBX=wide},"RAX","EAX")
    check(8,0,{RAX=eax,RDI=zero,RBX=wide})
    assert(vim.deep_equal(check(3,0,{RAX=partial},"RAX","AH",true),carried))
    api.nvim_buf_set_lines(buf,1,2,false,{"mov ah, 0x4D"})
    check(3,0,{RAX=ah("4D")},"RAX","AH",true)
    api.nvim_buf_set_lines(buf,1,2,false,{source[2]})
    assert(vim.deep_equal(check(3,0,{RAX=partial},"RAX","AH",true),carried))
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source))
    api.nvim_buf_set_extmark=real_set
    api.nvim_buf_delete(control,{force=true})
    assert(positions==12)
    print("PASS Tracker_HUD ASM live diagram presentation smoke: positions="..positions)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL ASM live diagram presentation: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
