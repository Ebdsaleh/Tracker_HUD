-- CH332: actual standard Register tree value and relevance presentation.
-- Source expectations independent of renderer and Recorder section model.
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
        visual_language={mode="rich",colors={enabled=true}},presentation={mode="standard"}}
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
    local control_ns=api.nvim_create_namespace("tracker_hud_test_tree_readback")
    api.nvim_buf_set_lines(control,0,-1,false,{"0123"})
    local function native(group,priority)
        local id=real_set(control,control_ns,0,0,{
            end_row=0,end_col=4,hl_group=group,priority=priority})
        local m=api.nvim_buf_get_extmark_by_id(control,control_ns,id,{details=true})
        assert(#m==3 and m[1]==0 and m[2]==0 and m[3].end_row==0 and m[3].end_col==4)
        assert(api.nvim_buf_del_extmark(control,control_ns,id))
        return m[3]
    end
    local sections=require("tracker_hud.hud_sections")
    local nodes=require("tracker_hud.hud_nodes")
    local tree=require("tracker_hud.sections.low_level.register_tree")
    local source={"bits 64","mov rax, 18446744073709551615","mov rdi, 0   ",
        "mov rax, 42","nop"}
    local buf=api.nvim_create_buf(false,false)
    api.nvim_buf_set_lines(buf,0,-1,false,source)
    api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype="asm"
    local win=api.nvim_get_current_win()
    assert(vim.treesitter.get_parser(buf,"asm"):parse()[1])
    local positions=0
    local certainty_positions=0
    local function check(line,col,mode,wanted)
        api.nvim_win_set_cursor(win,{line,col})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and state.source_bufnr==buf and state.source_winid==win
            and ctx.cursor.line==line and api.nvim_get_current_win()==win)
        assert(inspect.set_mode(mode))
        assert(sections.set_expanded("registers",true))
        for _,root in ipairs(tree.build(ctx.registers,ctx,{config=config})) do nodes.expand_tree(root) end
        assert(hud.update_panel())
        local pw
        for _,w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then assert(not pw);pw=w end
        end
        assert(pw)
        local pb=api.nvim_win_get_buf(pw)
        local rows=api.nvim_buf_get_lines(pb,0,-1,false)
        local marks=api.nvim_buf_get_extmarks(pb,ns,0,-1,{details=true})
        local targets={}
        for i=1,#rows do
            api.nvim_win_set_cursor(pw,{i,0})
            local target=hud.get_target_at_panel_cursor()
            if target then targets[target.id]={target=target,row=i} end
        end
        local function record(records,name)
            local found
            for _,r in ipairs(records) do
                if r.name==name then assert(not found);found=r end
            end
            return assert(found,"missing register "..name)
        end
        local function span(row,first,last,style,relevance,priority)
            local base=assert(highlights.group_name(config,style))
            local mod=assert(highlights.group_name(config,relevance))
            local composite=base..visual.style_suffixes[relevance]
            local count=0
            for _,m in ipairs(marks) do
                if m[2]==row-1 and m[3]==first-1 and m[4].end_col==last then
                    local req=assert((submitted[pb] or {})[m[1]])
                    local o=req.opts
                    local g=o.hl_group
                    if (g==composite or (type(g)=="table" and #g==2
                        and g[1]==base and g[2]==mod))
                        and o.priority==visual.highlight_priority_for(style,priority) then
                        assert(req.row==m[2] and req.col==m[3] and o.end_row==m[2]
                            and m[4].end_row==m[2] and o.end_col==last)
                        local ref=native(g,o.priority)
                        assert(vim.deep_equal(ref.hl_group,m[4].hl_group)
                            and ref.priority==m[4].priority)
                        count=count+1
                    end
                end
            end
            assert(count>=1,"missing "..style.."/"..relevance.." span: "..rows[row])
        end
        local tick=api.nvim_buf_get_changedtick(buf)
        local saved=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
            include_scope=true,include_low_level=true,include_rendered_text=true,
            panel_width=api.nvim_win_get_width(pw),inspect_mode=mode})))))
        local regs
        for _,g in ipairs(saved.sections) do if g.id=="registers" then regs=g.records end end
        assert(regs)
        for _,e in ipairs(wanted) do
            local name,value,origin,relevance,active,style=e[1],e[2],e[3],e[4],e[5],e[6]
            local r=record(ctx.registers,name)
            local v=record(regs,name)
            if e.certainty then
                -- Assert source certainty independently of its display;
                -- the visible labels must distinguish state from write mode.
                for _,fact in ipairs({r,v}) do
                    assert(fact.source_line==origin and fact.resolved==false,
                        "unexpected resolved state "..name)
                    if e.mask then
                        local partial=assert(fact.metadata.partial_value)
                        assert(partial.known_mask==e.mask and partial.known_value==e.bits,
                            "partial certainty mismatch "..name)
                    end
                end
                assert(r.id==v.id and r.value==v.value)
                local parent=assert(targets[r.id],"missing certainty row "..r.id)
                local alias=assert(targets[r.id..":alias:"..e.alias],"missing written alias "..e.alias)
                assert(parent.target.source_line==origin and alias.target.source_line==origin)
                assert(parent.target.relevance==relevance)
                local marker=e.certainty=="partial" and "<partial>" or "<unknown>"
                local mode=e.alias=="ah" and "partial"
                    or (e.alias=="eax" and "zero_extend_64" or "full")
                local expected="(general) rax = "..marker.." ["..mode.."]"
                assert(r.label==expected and v.label==expected,
                    "certainty label mismatch "..vim.inspect({r.label,v.label}))
                assert(rows[parent.row]:find(expected,1,true),rows[parent.row])
                local a=e.alias=="ah" and (e.bits=="0x0000000000004D00" and "77" or "60")
                    or "<unresolved>"
                local alias_suffix=" = "..a
                assert(rows[alias.row]:sub(-#alias_suffix)==alias_suffix,rows[alias.row])
                local function certainty_span(row,token,semantic,rel)
                    local first,last=rows[row]:find(" = "..token,1,true)
                    assert(first,rows[row])
                    span(row,first+3,last,semantic,rel,235)
                end
                certainty_span(parent.row,marker,"unresolved",relevance)
                certainty_span(alias.row,a,a=="<unresolved>" and "unresolved" or "value",
                    alias.target.relevance)
                if e.mask then
                    local function detail(id,expected_text)
                        local found=assert(targets[r.id..":"..id],"missing detail "..id)
                        assert(rows[found.row]:find(expected_text,1,true),rows[found.row])
                    end
                    detail("known-mask","known mask: "..e.mask)
                    detail("known-bits","known bits: "..e.bits)
                else
                    assert(r.value=="r8" and v.value=="r8")
                    assert(not rows[parent.row]:find(" = r8",1,true))
                    assert(not rows[alias.row]:find(" = r8",1,true))
                    local raw=assert(targets[r.id..":unresolved-input"])
                    assert(rows[raw.row]:find("unresolved input: r8",1,true))
                end
                local function installed(row)
                    local out={}
                    for _,m in ipairs(marks) do
                        if m[2]==row-1 then
                            local req=assert((submitted[pb] or {})[m[1]])
                            local o=req.opts
                            if o.hl_group and o.end_col and o.end_col>req.col
                                and o.end_row==req.row then
                                assert(req.row==m[2] and req.col==m[3]
                                    and o.end_col==m[4].end_col and o.end_row==m[4].end_row)
                                out[#out+1]={text=rows[row]:sub(req.col+1,o.end_col),
                                    submitted=o.hl_group,priority=o.priority,
                                    installed=m[4].hl_group,installed_priority=m[4].priority}
                            end
                        end
                    end
                    assert(#out>0,"no installed spans for "..rows[row])
                    return out
                end
                print("OBSERVED technical certainty "..vim.json.encode({
                    line=line,col=col,name=name,source=origin,expected_certainty=e.certainty,
                    relevance=parent.target.relevance,resolved=r.resolved,raw_value=r.value,
                    partial=r.metadata and r.metadata.partial_value,
                    model_label=r.label,recorder_label=v.label,
                    parent_text=rows[parent.row],alias_text=rows[alias.row],
                    parent_spans=installed(parent.row),alias_spans=installed(alias.row)}))
                certainty_positions=certainty_positions+1
            else
            for _,fact in ipairs({r,v}) do
                assert(fact.source_line==origin and fact.resolved==true
                    and tostring(fact.value)==value,"source value mismatch "..name)
            end
            assert(r.id==v.id)
            local entry=assert(targets[r.id],"missing rendered "..r.id)
            local target,row=entry.target,entry.row
            local text=rows[row]
            assert(target.source_line==origin and target.relevance==relevance,
                "wrong target relevance "..name.." "..vim.inspect(target))
            assert(active==nil or (text:find("*[-]",1,true)~=nil)==active,
                "wrong active marker "..text)
            local literal=name.." = "..value.." [full]"
            local first,last=text:find(literal,1,true)
            assert(first,"incorrect register display "..text.." expected "..literal)
            local start=first+#name+3
            span(row,start,start+#value-1,"value",relevance,235)
            span(row,first,first+#name-1,style,relevance,style=="destination" and 260 or 240)
            local alias=assert(targets[r.id..":alias:"..name])
            assert(alias.target.source_line==origin
                and rows[alias.row]:find(" = "..value,1,true),
                "wrong expanded alias value "..rows[alias.row])
            print("OBSERVED technical register line="..line.." col="..col.." inspect="..mode
                .." name="..name.." value="..value.." source="..origin.." relevance="..relevance
                .." active="..tostring(text:find("*[-]",1,true)~=nil).." panel=exact spans=exact recorder=exact")
            end
        end
        assert(saved.source.buffer_id==buf and saved.source.changedtick==tick
            and saved.cursor.line==line and saved.cursor.byte_column==col
            and state.source_context==ctx and inspect.get_mode()==mode
            and api.nvim_get_current_win()==win and api.nvim_buf_get_changedtick(buf)==tick
            and vim.deep_equal(rows,api.nvim_buf_get_lines(pb,0,-1,false)))
        positions=positions+1
    end
    local max="18446744073709551615"
    local past={"rax",max,2,"historical",false,"register"}
    local zero_past={"rdi","0",3,"historical",false,"register"}
    check(2,4,"registers",{{"rax",max,2,"focused",true,"destination"}})
    check(3,4,"registers",{past,{"rdi","0",3,"focused",true,"destination"}})
    check(3,4,"scope",{past,{"rdi","0",3,"contextual",nil,"register"}})
    check(3,11,"registers",{past,{"rdi","0",3,"current",true,"register"}})
    check(4,4,"registers",{{"rax","42",4,"focused",true,"destination"},zero_past})
    check(5,0,"registers",{{"rax","42",4,"historical",false,"register"},zero_past})
    check(2,4,"registers",{{"rax",max,2,"focused",true,"destination"}})
    api.nvim_buf_set_lines(buf,3,4,false,{"mov rax, 43"})
    check(4,4,"registers",{{"rax","43",4,"focused",true,"destination"},zero_past})
    api.nvim_buf_set_lines(buf,3,4,false,{source[4]})
    check(4,4,"registers",{{"rax","42",4,"focused",true,"destination"},zero_past})
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),source))
    assert(positions==9)
    local uncertainty={"bits 64","mov ah, 0x3C","mov rax, r8","mov eax, esi","nop"}
    api.nvim_buf_set_lines(buf,0,-1,false,uncertainty)
    local function uncertain(origin,relevance,alias,status,mask,bits)
        return { [1]="rax",[3]=origin,[4]=relevance,alias=alias,
            certainty=status,mask=mask,bits=bits }
    end
    local ah=uncertain(2,"focused","ah","partial","0x000000000000FF00","0x0000000000003C00")
    local unknown=uncertain(3,"focused","rax","unknown")
    local eax=uncertain(4,"focused","eax","partial","0xFFFFFFFF00000000","0x0000000000000000")
    check(2,4,"registers",{ah})
    check(3,4,"registers",{unknown})
    check(4,4,"registers",{eax})
    check(5,0,"registers",{uncertain(4,"historical","eax","partial",
        "0xFFFFFFFF00000000","0x0000000000000000")})
    check(2,4,"registers",{ah})
    api.nvim_buf_set_lines(buf,1,2,false,{"mov ah, 0x4D"})
    check(2,4,"registers",{uncertain(2,"focused","ah","partial",
        "0x000000000000FF00","0x0000000000004D00")})
    api.nvim_buf_set_lines(buf,1,2,false,{uncertainty[2]})
    check(2,4,"registers",{ah})
    assert(vim.deep_equal(api.nvim_buf_get_lines(buf,0,-1,false),uncertainty))
    -- CH333: test literal, colour-independent evidence on actual technical
    -- rows, not merely the visual mode name or a heading highlight.
    local accessible_source={"bits 64","mov rdi, 0","mov ah, 0x3C","mov rax, r8","nop"}
    api.nvim_buf_set_lines(buf,0,-1,false,accessible_source)
    local accessibility_cases=0
    local cases={
        {line=2,col=4,name="rdi",origin=2,label="(general) rdi = 0 [full]",
            relevance="focused",resolved=true,value="0",alias="rdi",alias_value="0"},
        {line=3,col=4,name="rax",origin=3,label="(general) rax = <partial> [partial]",
            relevance="focused",resolved=false,alias="ah",alias_value="60",
            mask="0x000000000000FF00",bits="0x0000000000003C00"},
        {line=4,col=4,name="rax",origin=4,label="(general) rax = <unknown> [full]",
            relevance="focused",resolved=false,value="r8",alias="rax",alias_value="<unresolved>"},
        {line=5,col=0,name="rax",origin=4,label="(general) rax = <unknown> [full]",
            relevance="historical",resolved=false,value="r8",alias="rax",alias_value="<unresolved>"},
    }
    for _,width in ipairs({32,52,80}) do
        vim.cmd("HudSize "..width)
        for _,e in ipairs(cases) do
            vim.cmd("HudVisualMode rich")
            config.visual_language.mode="rich"
            api.nvim_win_set_cursor(win,{e.line,e.col})
            api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
            local ctx=assert(state.source_context)
            assert(ctx.cursor.line==e.line and not ctx.unavailable)
            assert(inspect.set_mode("registers"))
            assert(sections.set_expanded("registers",true))
            for _,root in ipairs(tree.build(ctx.registers,ctx,{config=config})) do
                nodes.expand_tree(root)
            end
            assert(hud.update_panel())
            local r
            for _,fact in ipairs(ctx.registers) do
                if fact.name==e.name then assert(not r);r=fact end
            end
            assert(r and r.source_line==e.origin and r.resolved==e.resolved
                and r.value==e.value and r.label==e.label)
            local tick=api.nvim_buf_get_changedtick(buf)
            local rich_prefix, rich_alias_prefix, rich_model_prefix, rich_model_alias_prefix
            for _,mode in ipairs({"rich","tagged","markers","plain"}) do
                vim.cmd("HudVisualMode "..mode)
                -- Mirror the explicitly selected mode in the independent
                -- capture configuration; capture must not alter the live panel.
                config.visual_language.mode=mode
                local pw
                for _,w in ipairs(api.nvim_list_wins()) do
                    if hud.is_panel_window(w) then assert(not pw);pw=w end
                end
                assert(pw)
                local pb=api.nvim_win_get_buf(pw)
                local actual=api.nvim_win_get_width(pw)
                local rows=api.nvim_buf_get_lines(pb,0,-1,false)
                local targets={}
                for i=1,#rows do
                    api.nvim_win_set_cursor(pw,{i,0})
                    local target=hud.get_target_at_panel_cursor()
                    if target then targets[target.id]={target=target,row=i} end
                end
                local parent=assert(targets[r.id])
                local alias=assert(targets[r.id..":alias:"..e.alias])
                local parent_text=rows[parent.row]
                local alias_text=rows[alias.row]
                assert(parent.target.source_line==e.origin and parent.target.relevance==e.relevance
                    and alias.target.source_line==e.origin)
                local first=assert(parent_text:find(e.label,1,true),parent_text)
                local prefix=parent_text:sub(1,first-1)
                local suffix=" = "..e.alias_value
                assert(alias_text:sub(-#suffix)==suffix,alias_text)
                local annotation=""
                if mode=="rich" then rich_prefix=prefix end
                if mode=="tagged" then
                    if e.relevance=="historical" then
                        annotation=actual>40 and actual<=52 and "[R] " or "[REG] "
                    else
                        annotation=actual>40 and actual<=52 and "[D] " or "[DST] "
                    end
                elseif mode=="markers" then
                    annotation=e.relevance=="historical" and "R " or "> "
                end
                assert(prefix==rich_prefix..annotation,
                    "wrong literal annotation "..mode.." width="..actual.." row="..parent_text)
                if e.mask then
                    assert(rows[assert(targets[r.id..":known-mask"]).row]:find(e.mask,1,true))
                    assert(rows[assert(targets[r.id..":known-bits"]).row]:find(e.bits,1,true))
                elseif not e.resolved then
                    assert(rows[assert(targets[r.id..":unresolved-input"]).row]:find("r8",1,true))
                end
                local saved=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
                    include_scope=true,include_low_level=true,include_rendered_text=true,
                    panel_width=actual,inspect_mode="registers"})))))
                local group
                for _,g in ipairs(saved.sections) do if g.id=="registers" then group=g end end
                assert(group)
                local record
                for _,v in ipairs(group.records) do if v.id==r.id then assert(not record);record=v end end
                assert(record and record.label==e.label and record.resolved==e.resolved
                    and record.value==e.value and record.source_line==e.origin)
                if e.mask then
                    assert(record.metadata.partial_value.known_mask==e.mask
                        and record.metadata.partial_value.known_value==e.bits)
                end
                -- Recorder v1 exports the independent section model, not
                -- the HUD's additional live register occurrence inspection.
                -- Both must retain literal certainty; only the live parent
                -- has the destination role on the focused source occurrence.
                local alias_label=e.alias=="ah" and "ah : 8-bit @8 [partial]" or
                    e.alias.." : 64-bit @0 [full]"
                alias_label=alias_label..suffix
                local function unique_row(lines,label)
                    local row, offset
                    for _,line_text in ipairs(lines) do
                        local start=line_text:find(label,1,true)
                        if start and line_text:sub(start)==label then
                            assert(not row,"duplicate technical row "..label)
                            row,offset=line_text,start
                        end
                    end
                    assert(row,"missing technical row "..label.." in "..vim.inspect(lines))
                    return row,row:sub(1,offset-1)
                end
                local model_parent,model_prefix=unique_row(group.rendered_lines,e.label)
                local model_alias,model_alias_prefix=unique_row(group.rendered_lines,alias_label)
                local alias_start=assert(alias_text:find(alias_label,1,true),alias_text)
                local alias_prefix=alias_text:sub(1,alias_start-1)
                local reg_annotation=mode=="tagged" and
                    (actual>40 and actual<=52 and "[R] " or "[REG] ")
                    or (mode=="markers" and "R " or "")
                if mode=="rich" then
                    rich_alias_prefix=alias_prefix
                    rich_model_prefix=model_prefix
                    rich_model_alias_prefix=model_alias_prefix
                end
                local observation={
                    mode=mode,requested_width=width,actual_width=actual,line=e.line,
                    name=e.name,relevance=e.relevance,annotation=annotation,
                    parent_text=parent_text,alias_text=alias_text,resolved=e.resolved,
                    model_parent_text=model_parent,model_alias_text=model_alias,
                    model_annotation=reg_annotation,wrap=vim.wo[pw].wrap}
                assert(model_prefix==rich_model_prefix..reg_annotation
                    and model_alias_prefix==rich_model_alias_prefix..reg_annotation
                    and alias_prefix==rich_alias_prefix..reg_annotation,
                    "technical annotation contract mismatch "..vim.json.encode(observation))
                if e.mask then
                    for _,literal in ipairs({e.mask,e.bits}) do
                        local found=false
                        for _,line_text in ipairs(group.rendered_lines) do
                            if line_text:find(literal,1,true) then found=true end
                        end
                        assert(found,"missing model partial evidence "..literal)
                    end
                elseif not e.resolved then
                    local found=false
                    for _,line_text in ipairs(group.rendered_lines) do
                        if line_text:find("unresolved input:",1,true)
                            and line_text:find("r8",1,true) then found=true end
                    end
                    assert(found,"missing model unresolved input")
                end
                assert(state.source_context==ctx and inspect.get_mode()=="registers"
                    and api.nvim_get_current_win()==win and api.nvim_get_current_buf()==buf
                    and vim.deep_equal(api.nvim_win_get_cursor(win),{e.line,e.col})
                    and api.nvim_buf_get_changedtick(buf)==tick
                    and saved.source.buffer_id==buf and saved.source.changedtick==tick
                    and vim.deep_equal(rows,api.nvim_buf_get_lines(pb,0,-1,false)))
                accessibility_cases=accessibility_cases+1
                observation.recorder="record-exact/model-text-exact"
                print("OBSERVED technical accessibility "..vim.json.encode(observation))
            end
        end
    end
    assert(accessibility_cases==48)
    print("PASS Tracker_HUD technical accessibility: cases="..accessibility_cases)
    vim.cmd("HudVisualMode rich")
    config.visual_language.mode="rich"
    api.nvim_buf_set_extmark=real_set
    api.nvim_buf_delete(control,{force=true})
    assert(positions==16 and certainty_positions==7)
    print("PASS Tracker_HUD ASM live technical tree presentation smoke: positions="..positions
        .." certainty_observations="..certainty_positions)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL ASM live technical tree presentation: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
