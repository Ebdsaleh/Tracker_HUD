-- CH332 first tranche: actual installed panel highlights, section order
-- and statusline selection. Not a screenshot or terminal colour audit.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local root=vim.fn.stdpath("data").."/lazy/nvim-treesitter"
    if vim.fn.isdirectory(root)==1 then vim.opt.runtimepath:append(root) end
    local api=vim.api
    local tracker=require("tracker_hud")
    local state=require("tracker_hud.state")
    local hud=require("tracker_hud.hud")
    local inspect=require("tracker_hud.inspect_mode")
    local sections=require("tracker_hud.hud_sections")
    local highlights=require("tracker_hud.highlights")
    local visual=require("tracker_hud.visual_language")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local options={namespace={prefix="Hud"},keymaps={enabled=false},display="panel",
        panel_position="right",panel_size=80,highlights={enabled=true},
        visual_language={mode="rich",colors={enabled=true}},presentation={mode="standard"}}
    -- Legacy extmark details expose only one group of a stacked highlight
    -- (Neovim decor_to_dict_legacy). Keep the successful API submission
    -- by actual returned mark ID, then independently read back the mark.
    -- Do not substitute a model-only assertion for installed extmarks.
    local ns=assert(api.nvim_get_namespaces().tracker_hud_render_highlights)
    local submitted={}
    local real_set_extmark=api.nvim_buf_set_extmark
    api.nvim_buf_set_extmark=function(bufnr,namespace,row,col,opts)
        local id=real_set_extmark(bufnr,namespace,row,col,opts)
        if namespace==ns then
            submitted[bufnr]=submitted[bufnr] or {}
            submitted[bufnr][id]={row=row,col=col,opts=vim.deepcopy(opts)}
        end
        return id
    end
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    local win=api.nvim_get_current_win()
    vim.o.hidden=true
    -- Independently calibrate native extmark serialization in a hidden
    -- scratch buffer. Neovim's legacy reader may expose the secondary
    -- group's default priority (DECOR_PRIORITY_BASE = 4096), not the
    -- explicitly supplied primary priority. No renderer or focus changes.
    local control_buf=api.nvim_create_buf(false,true)
    local control_ns=api.nvim_create_namespace("tracker_hud_test_title_readback")
    api.nvim_buf_set_lines(control_buf,0,-1,false,{string.rep(" ",64)})
    local function native_readback(group,priority,width)
        local mark_id=real_set_extmark(control_buf,control_ns,0,0,{
            end_row=0,end_col=width,hl_group=group,priority=priority})
        local m=api.nvim_buf_get_extmark_by_id(control_buf,control_ns,mark_id,{details=true})
        assert(#m==3 and m[1]==0 and m[2]==0 and m[3].end_row==0
            and m[3].end_col==width,"native control range mismatch: "..vim.inspect(m))
        assert(api.nvim_buf_del_extmark(control_buf,control_ns,mark_id))
        local d=m[3]
        if type(d.hl_group)=="table" then
            assert(vim.deep_equal(d.hl_group,group) and d.priority==priority,
                "native full-stack control mismatch: "..vim.inspect(d))
        elseif type(group)=="table" then
            assert(vim.tbl_contains(group,d.hl_group)
                and (d.priority==priority or (d.hl_group==group[#group] and d.priority==4096)),
                "unexpected native legacy stack readback: "..vim.inspect(d))
        else
            assert(d.hl_group==group and d.priority==priority,
                "native scalar control mismatch: "..vim.inspect(d))
        end
        return d
    end
    local extended={"scope","scope_members","registers","events","stack","heap","warnings"}
    local fixtures={
        {"lua",{"local function example(value)","    local result = 7","    return result","end"},
            {"scope","scope_members","warnings"}},
        {"python",{"def example(value):","    result = 7","    return result"},
            {"scope","scope_members","events","warnings"}},
        {"c",{"int example(int value) {","    int result = 7;","    return result;","}"},extended},
        {"cpp",{"int example(int value) {","    int result = 7;","    return result;","}"},extended},
        {"asm",{"bits 64","mov rax, 42","push rax","pop rdx","nop"},extended},
    }
    local titles={scope="Scope",scope_members="Scope Members",registers="Registers",
        events="Events",stack="Stack",heap="Heap",warnings="Warnings"}
    local function contains_group(group,name)
        if type(group)=="table" then return vim.tbl_contains(group,name) end
        return group==name
    end
    local function current_panel()
        local pw
        for _,w in ipairs(api.nvim_list_wins()) do
            if hud.is_panel_window(w) then assert(not pw,"duplicate panel");pw=w end
        end
        return assert(pw)
    end
    local selections=0
    local accessibility_cases=0
    local parity_cases=0
    local width_cases=0
    for _,f in ipairs(fixtures) do
        local lang,source,order=f[1],f[2],f[3]
        local buf=api.nvim_create_buf(false,false)
        api.nvim_buf_set_lines(buf,0,-1,false,source)
        api.nvim_win_set_buf(win,buf)
        vim.bo[buf].filetype=lang
        api.nvim_win_set_cursor(win,{2,lang=="asm" and 4 or 10})
        api.nvim_exec_autocmds("CursorMoved",{group="CodeBlockHUD",buffer=buf,modeline=false})
        local ctx=assert(state.source_context)
        assert(not ctx.unavailable and state.source_bufnr==buf and state.source_winid==win)
        assert(vim.deep_equal(inspect.get_modes(),order))
        assert(inspect.set_mode(order[1]))
        assert(sections.set_expanded("scope_members",true))
        assert(hud.update_panel())
        local tick=api.nvim_buf_get_changedtick(buf)
        local pos=api.nvim_win_get_cursor(win)
        local function check(selected)
            local pw=current_panel()
            local pb=api.nvim_win_get_buf(pw)
            local rows=api.nvim_buf_get_lines(pb,0,-1,false)
            local headings,indices={},{}
            for i,row in ipairs(rows) do
                api.nvim_win_set_cursor(pw,{i,0})
                local t=hud.get_target_at_panel_cursor()
                if t and t.kind=="section" then
                    assert(not indices[t.id] and titles[t.id] and row:find(titles[t.id],1,true))
                    headings[#headings+1]=t.id
                    indices[t.id]=i
                end
            end
            assert(vim.deep_equal(headings,order),"incorrect actual heading order: "..lang)
            local marks=api.nvim_buf_get_extmarks(pb,ns,0,-1,{details=true})
            local band=highlights.group_name(config,"inspect_header")..visual.style_suffixes.current
            local count=0
            for _,mark in ipairs(marks) do
                if contains_group(mark[4].hl_group,band) then
                    assert(mark[2]+1==indices[selected] and mark[3]==0,
                        "Inspect band on wrong row: "..lang.." "..selected)
                    count=count+1
                end
            end
            assert(count==1,"expected one actual Inspect band: "..lang.." "..selected)
            for _,id in ipairs(order) do
                local style=visual.section_title_style(id)
                local base=assert(highlights.group_name(config,style))
                local relevance=id==selected and "inspecting" or "section_idle"
                local composite=base..visual.style_suffixes[relevance]
                local relevance_group=assert(highlights.group_name(config,relevance))
                local matched,observed=0,nil
                for _,mark in ipairs(marks) do
                    if mark[2]+1==indices[id] and mark[3]==0
                        and mark[4].end_col==#titles[id] then
                        local request=assert((submitted[pb] or {})[mark[1]],
                            "installed title span lacks API submission")
                        local opts=request.opts
                        local group=opts.hl_group
                        local expected=group==composite
                            or (type(group)=="table" and #group==2
                                and group[1]==base and group[2]==relevance_group)
                        if expected then
                            local detail=mark[4]
                            local diagnostic=lang.." "..id.." "..relevance
                                .." submitted="..vim.inspect(request)
                                .." installed="..vim.inspect(mark)
                            assert(request.row==mark[2] and request.col==mark[3]
                                and opts.end_row==detail.end_row
                                and opts.end_col==detail.end_col
                                and detail.end_row==indices[id]-1,
                                "installed title range mismatch: "..diagnostic)
                            assert(opts.priority==visual.highlight_priority_for(style)
                                and opts.priority>150,"incorrect title submission priority: "..diagnostic)
                            local native=native_readback(group,opts.priority,#titles[id])
                            assert(vim.deep_equal(detail.hl_group,native.hl_group)
                                and detail.priority==native.priority,
                                "installed title differs from native control: "..diagnostic
                                    .." control="..vim.inspect(native))
                            matched=matched+1
                            observed={group=detail.hl_group,submitted_priority=opts.priority,
                                readback_priority=detail.priority}
                        end
                    end
                end
                assert(matched==1,"missing/duplicate title relevance: "..lang.." "..id.." "..relevance)
                if id==selected then
                    print("OBSERVED title highlight "..lang.." inspect="..selected
                        .." readback="..vim.inspect(observed):gsub("%s+"," ")
                        .." submission=exact installed_range=exact native_priority=exact")
                end
            end
            local segment=assert(highlights.statusline_segment_group(config,visual.section_title_style(selected)))
            local status=vim.wo[pw].statusline
            assert(status:find("Inspect: %#"..segment.."#"..titles[selected],1,true),
                "statusline selection disagrees: "..status)
            assert(sections.is_expanded("scope_members"),"Inspect cycle collapsed section")
            local snapshot=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
                include_scope=true,include_low_level=true,include_rendered_text=true,
                panel_width=api.nvim_win_get_width(pw),inspect_mode=selected})))))
            assert(snapshot.source.buffer_id==buf and snapshot.source.changedtick==tick
                and snapshot.cursor.line==2)
            assert(state.source_context==ctx and inspect.get_mode()==selected
                and api.nvim_get_current_win()==win and api.nvim_get_current_buf()==buf
                and vim.deep_equal(api.nvim_win_get_cursor(win),pos)
                and api.nvim_buf_get_changedtick(buf)==tick
                and vim.deep_equal(rows,api.nvim_buf_get_lines(pb,0,-1,false)),
                "presentation or capture changed source publication")
            selections=selections+1
            print("OBSERVED live presentation "..lang.." inspect="..selected
                .." headings="..#headings.." bands="..count.." title_spans=exact statusline=exact")
        end
        for _,selected in ipairs(order) do
            assert(inspect.get_mode()==selected)
            check(selected)
            assert(hud.cycle_inspect_mode())
        end
        assert(inspect.get_mode()==order[1],"cycle did not wrap")
        check(order[1])

        -- CH333: exercise public visual-mode and size commands in the live
        -- panel. Record actual width, not just the requested size. This
        -- tests buffer text, targets, and installed marks, not screen pixels.
        for _,width in ipairs({32,52,80}) do
            vim.cmd("HudSize "..width)
            for _,mode in ipairs({"rich","tagged","markers","plain"}) do
                vim.cmd("HudVisualMode "..mode)
                local pw=current_panel()
                local pb=api.nvim_win_get_buf(pw)
                local rows=api.nvim_buf_get_lines(pb,0,-1,false)
                local actual=api.nvim_win_get_width(pw)
                assert(actual>0 and hud.get_panel_size()==width)
                local headings,indices={},{}
                local longest=0
                for i,row in ipairs(rows) do
                    longest=math.max(longest,vim.fn.strdisplaywidth(row))
                    api.nvim_win_set_cursor(pw,{i,0})
                    local target=hud.get_target_at_panel_cursor()
                    if target and target.kind=="section" then
                        assert(not indices[target.id] and titles[target.id]
                            and row:find(titles[target.id],1,true),
                            "missing heading text "..lang.." "..mode.." "..width)
                        indices[target.id]=i
                        headings[#headings+1]=target.id
                    end
                end
                assert(vim.deep_equal(headings,order),"accessibility heading order")
                assert(sections.is_expanded("scope_members"))
                local marks=api.nvim_buf_get_extmarks(pb,ns,0,-1,{details=true})
                local plain_title=highlights.group_name(config,"plain_active_section_title")
                local neutral=0
                local groups={}
                for _,mark in ipairs(marks) do
                    local group=mark[4].hl_group
                    local names=type(group)=="table" and group or {group}
                    for _,name in ipairs(names) do
                        if type(name)=="string" then groups[name]=true end
                    end
                    if contains_group(group,plain_title) then
                        assert(mark[2]+1==indices[order[1]] and mark[3]==0
                            and mark[4].end_col==#titles[order[1]],
                            "plain selected title range")
                        neutral=neutral+1
                    end
                end
                local status=vim.wo[pw].statusline
                assert(status:find(titles[order[1]],1,true))
                if mode=="plain" then
                    assert(neutral==1,"plain selected title cue missing/duplicated")
                    local attrs=api.nvim_get_hl(0,{name=plain_title,link=false})
                    assert(attrs.underline and attrs.bold,"plain title must have non-colour cue")
                    assert(status:find(highlights.statusline_segment_group(config,"plain_text"),1,true),
                        "plain statusline lost neutral style")
                else
                    assert(neutral==0,"plain title highlight leaked across modes")
                end
                local snapshot=vim.json.decode(assert(export.encode(assert(capture.capture_current(config,{
                    include_scope=true,include_low_level=true,include_rendered_text=true,
                    panel_width=actual,inspect_mode=order[1]})))))
                assert(snapshot.source.buffer_id==buf and snapshot.source.changedtick==tick
                    and snapshot.cursor.line==2)
                assert(state.source_context==ctx and inspect.get_mode()==order[1]
                    and api.nvim_get_current_win()==win and api.nvim_get_current_buf()==buf
                    and vim.deep_equal(api.nvim_win_get_cursor(win),pos)
                    and api.nvim_buf_get_changedtick(buf)==tick
                    and vim.deep_equal(rows,api.nvim_buf_get_lines(pb,0,-1,false)),
                    "accessibility mode/size changed source publication")
                local group_names=vim.tbl_keys(groups)
                table.sort(group_names)
                accessibility_cases=accessibility_cases+1
                print("OBSERVED accessibility matrix "..vim.json.encode({
                    adapter=lang,mode=mode,requested_width=width,actual_width=actual,
                    rows=#rows,longest_row=longest,wrap=vim.wo[pw].wrap,
                    headings=headings,selected=order[1],neutral_title_marks=neutral,
                    groups=group_names,statusline=status}))
            end
        end
        -- THUD-QA-004: compare live actionable row identities and the entire
        -- non-text Recorder projection at one unchanged source position.
        -- Do not equate this headless check with physical accessibility.
        vim.cmd("HudSize 52")
        vim.cmd("HudVisualMode rich")
        vim.cmd("HudPresentation standard")
        if lang=="asm" then
            assert(sections.set_expanded("registers",true))
            assert(hud.update_panel())
        end
        local function parity_sample(encoding,lens)
            -- Match the explicit capture configuration to the public live commands.
            config.visual_language.mode=encoding
            config.presentation.mode=lens
            local pw=current_panel()
            local pb=api.nvim_win_get_buf(pw)
            local width=api.nvim_win_get_width(pw)
            local rows=api.nvim_buf_get_lines(pb,0,-1,false)
            local ids={}
            local nodes=0
            for i=1,#rows do
                api.nvim_win_set_cursor(pw,{i,0})
                local target=hud.get_target_at_panel_cursor()
                if target then
                    assert(type(target.kind)=="string" and type(target.id)=="string"
                        and target.id~="","invalid live target identity")
                    ids[#ids+1]={kind=target.kind,id=target.id}
                    if target.kind=="node" then nodes=nodes+1 end
                end
            end
            assert(nodes>0,"no live node target; parity would be vacuous: "..lang)
            assert(state.source_context==ctx and inspect.get_mode()==order[1]
                and api.nvim_get_current_win()==win and api.nvim_get_current_buf()==buf
                and vim.deep_equal(api.nvim_win_get_cursor(win),pos)
                and api.nvim_buf_get_changedtick(buf)==tick,
                "presentation changed live source publication: "..lang)
            local snapshot=assert(capture.capture_current(config,{
                include_scope=true,include_low_level=true,include_rendered_text=false,
                panel_width=width,inspect_mode=order[1]}))
            assert(snapshot.source.buffer_id==buf and snapshot.source.changedtick==tick
                and snapshot.cursor.line==pos[1] and snapshot.cursor.byte_column==pos[2])
            local records=0
            local member_ids=0
            local register_control=false
            for _,group in ipairs(snapshot.sections) do
                assert(group.rendered_lines==nil,"unexpected renderer text")
                records=records+#group.records
                if group.id=="scope_members" then
                    for _,record in ipairs(group.records) do
                        if type(record.id)=="string" and record.id~="" then
                            member_ids=member_ids+1
                        end
                    end
                elseif group.id=="registers" then
                    for _,record in ipairs(group.records) do
                        if record.name=="rax" and type(record.id)=="string"
                            and record.id~="" and record.resolved==true
                            and tostring(record.value)=="42" then
                            register_control=true
                        end
                    end
                end
            end
            -- The label-free ASM fixture need not expose a Scope Member.
            -- Require its real register fact instead of inventing a member.
            assert((lang=="asm" and register_control) or (lang~="asm" and member_ids>0),
                "missing positive semantic identity control: "..lang)
            assert(state.source_context==ctx and inspect.get_mode()==order[1]
                and api.nvim_get_current_win()==win
                and vim.deep_equal(api.nvim_win_get_cursor(win),pos)
                and api.nvim_buf_get_changedtick(buf)==tick
                and vim.deep_equal(rows,api.nvim_buf_get_lines(pb,0,-1,false)),
                "capture changed live publication")
            return {targets=ids,snapshot=snapshot},width,records,member_ids,nodes,register_control
        end
        local baseline=parity_sample("rich","standard")
        for _,encoding in ipairs({"rich","tagged","markers","plain","auto"}) do
            vim.cmd("HudVisualMode "..encoding)
            for _,lens in ipairs({"standard","learning","diagram"}) do
                vim.cmd("HudPresentation "..lens)
                local observed,width,records,member_ids,nodes,register_control=parity_sample(encoding,lens)
                assert(vim.deep_equal(observed.targets,baseline.targets),
                    "live target identities changed: "..lang.." "..encoding.." "..lens)
                assert(vim.deep_equal(observed.snapshot,baseline.snapshot),
                    "semantic snapshot changed: "..lang.." "..encoding.." "..lens)
                parity_cases=parity_cases+1
                print("OBSERVED THUD-QA-004 parity "..vim.json.encode({
                    adapter=lang,visual=encoding,presentation=lens,actual_width=width,
                    records=records,member_ids=member_ids,node_targets=nodes,
                    register_control=register_control,
                    targets_equal=true,records_equal=true}))
            end
        end
        -- THUD-QA-004: measure the actual HUD window, not the focused
        -- source window. Give the headless editor enough columns for 120;
        -- retain the historical default-grid matrix and its clipping evidence.
        -- This is a controlled native Neovim layout, not a physical TUI test.
        local previous_columns=vim.o.columns
        vim.o.columns=237
        assert(vim.o.columns==237,"controlled editor grid unavailable")
        vim.cmd("HudPresentation standard")
        local panel=current_panel()
        for _,width in ipairs({40,52,80,120}) do
            vim.cmd("HudSize "..width)
            local actual=api.nvim_win_get_width(current_panel())
            assert(actual==width and hud.get_panel_size()==width,
                "requested HUD width "..width.." actual "..actual.." adapter "..lang)
            for _,encoding in ipairs({"rich","plain"}) do
                vim.cmd("HudVisualMode "..encoding)
                local pw=current_panel()
                local pb=api.nvim_win_get_buf(pw)
                local measured=api.nvim_win_get_width(pw)
                local source_width=api.nvim_win_get_width(win)
                assert(pw==panel and pw~=win and measured==width
                    and measured+source_width+1==vim.o.columns,
                    "incorrect split geometry: "..lang.." "..encoding.." "..width)
                local rows=api.nvim_buf_get_lines(pb,0,-1,false)
                local headings,selected_row={},nil
                for i,row in ipairs(rows) do
                    api.nvim_win_set_cursor(pw,{i,0})
                    local target=hud.get_target_at_panel_cursor()
                    if target and target.kind=="section" then
                        assert(titles[target.id] and row:find(titles[target.id],1,true),
                            "missing section label at requested width")
                        headings[#headings+1]=target.id
                        if target.id==order[1] then selected_row=i end
                    end
                end
                assert(vim.deep_equal(headings,order) and selected_row
                    and vim.wo[pw].wrap and sections.is_expanded("scope_members"),
                    "section labels, wrapping or expansion lost at requested width")
                local neutral=0
                local title_group=highlights.group_name(config,"plain_active_section_title")
                for _,mark in ipairs(api.nvim_buf_get_extmarks(pb,ns,0,-1,{details=true})) do
                    if contains_group(mark[4].hl_group,title_group) then
                        assert(mark[2]+1==selected_row and mark[3]==0
                            and mark[4].end_col==#titles[order[1]],
                            "plain selected title at incorrect range")
                        neutral=neutral+1
                    end
                end
                assert(neutral==(encoding=="plain" and 1 or 0),
                    "incorrect plain title cue at requested width")
                assert(state.source_context==ctx and inspect.get_mode()==order[1]
                    and api.nvim_get_current_win()==win and api.nvim_get_current_buf()==buf
                    and vim.deep_equal(api.nvim_win_get_cursor(win),pos)
                    and api.nvim_buf_get_changedtick(buf)==tick,
                    "width check changed source publication")
                width_cases=width_cases+1
                print("OBSERVED THUD-QA-004 width "..vim.json.encode({
                    adapter=lang,visual=encoding,requested_width=width,
                    actual_width=measured,source_width=source_width,
                    editor_columns=vim.o.columns,wrap=vim.wo[pw].wrap,
                    headings=headings,neutral_title_marks=neutral,
                    physical=false}))
            end
        end
        vim.o.columns=previous_columns
        assert(vim.o.columns==previous_columns,"editor grid not restored")
        config.visual_language.mode="rich"
        config.presentation.mode="standard"
        vim.cmd("HudPresentation standard")
        vim.cmd("HudSize 80")
        vim.cmd("HudVisualMode rich")
    end
    api.nvim_buf_set_extmark=real_set_extmark
    api.nvim_buf_delete(control_buf,{force=true})
    assert(selections==33)
    print("PASS Tracker_HUD live section presentation smoke: adapters=5 selections="..selections)
    assert(accessibility_cases==60)
    print("PASS Tracker_HUD live accessibility matrix: cases="..accessibility_cases)
    assert(parity_cases==75)
    print("PASS THUD-QA-004 live target and semantic snapshot parity: cases="..parity_cases)
    assert(width_cases==40)
    print("PASS THUD-QA-004 controlled HUD width matrix: cases="..width_cases)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL live section presentation: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
