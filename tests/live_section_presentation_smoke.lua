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
    tracker.setup(options)
    local config=require("tracker_hud.config").resolve(options)
    local win=api.nvim_get_current_win()
    vim.o.hidden=true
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
            local ns=assert(api.nvim_get_namespaces().tracker_hud_render_highlights)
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
                local matched=false
                for _,mark in ipairs(marks) do
                    if mark[2]+1==indices[id] and mark[3]==0
                        and (mark[4].end_col or 0)>=#titles[id]
                        and (contains_group(mark[4].hl_group,composite)
                            or (contains_group(mark[4].hl_group,base)
                                and contains_group(mark[4].hl_group,highlights.group_name(config,relevance)))) then
                        matched=true
                    end
                end
                assert(matched,"missing title relevance: "..lang.." "..id.." "..relevance)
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
    end
    assert(selections==33)
    print("PASS Tracker_HUD live section presentation smoke: adapters=5 selections="..selections)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL live section presentation: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
