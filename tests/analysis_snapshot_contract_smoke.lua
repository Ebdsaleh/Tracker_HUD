-- Checkpoint 312: isolated Analysis Recorder data contract.
vim.opt.runtimepath:prepend(vim.fn.getcwd())
local recorder = require("tracker_hud.analysis_snapshot")
local facts = require("tracker_hud.facts.contract")
local review = require("tracker_hud.source_relation_review")
local context = require("tracker_hud.context")
local registry = require("tracker_hud.adapters.registry")
local hud_sections = require("tracker_hud.hud_sections")
local hud_nodes = require("tracker_hud.hud_nodes")
local config = require("tracker_hud.config").resolve({visual_language={mode="plain"}})

local function normalized(id,value)
    return assert(facts.new({
        id=id,kind="register",subject={kind="register",name="rax"},
        source={line=2,start_column=4,end_column=7},
        provenance={kind="inferred",rule="fixture"},value=value,
    }))
end
local function run()
    local raw={
        id="memory:one",source_line=2,source_column=4,source="source_memory",
        metadata={pointer_predecessor_status="direct_source_predecessor",
            pointer_predecessor_canonical_status="incomplete",
            allocation_success="unknown",ownership="unknown",
            live_pointer="unknown",leak_status="not analyzed"},
    }
    local records={
        normalized("zero",{status="known",data=0}),
        normalized("false",{status="known",data=false}),
        normalized("nil",{status="known",is_nil=true}),
        normalized("unknown",{status="unknown"}),
        normalized("partial",{status="partial",known_mask="0xFF00",known_value="0x3C00"}),
        normalized("conditional",{status="conditional"}),
        normalized("wide",{status="known",data="18446744073709551615"}),
    }
    local notices=review.collect({raw},2)
    assert(#notices==1)
    local spec={
        source={buffer_id=1,changedtick=2,filetype="fixture",adapter="external",
            path="private/path",raw_text="do not copy"},
        cursor={line=2,byte_column=4},targets={edition="custom"},
        sections={
            {id="custom_registers",records=records,rendered_lines={"zero: 0","false: false"}},
            {id="heap",records={raw}},
            {id="warnings",records={notices[1],"legacy warning"}},
            {id="events",records={raw}},
            {id="empty",records={}},
        },
        unrelated=function() error("must not invoke") end,
    }
    local original=vim.deepcopy(spec.sections)
    local plain=assert(recorder.new(spec))
    assert(plain.schema=="tracker_hud.analysis_snapshot" and plain.schema_version==1
        and plain.position_encoding=="line_1_based_byte_column_0_based"
        and plain.source.buffer_id==1 and plain.source.changedtick==2
        and plain.source.adapter=="external" and plain.source.filetype=="fixture"
        and plain.source.path==nil and plain.source.raw_text==nil and plain.unrelated==nil
        and plain.cursor.line==2 and plain.cursor.byte_column==4
        and plain.targets.edition=="custom" and #plain.sections==5)
    for i, section in ipairs(plain.sections) do
        assert(section.id==spec.sections[i].id
            and vim.deep_equal(section.records,spec.sections[i].records)
            and section.rendered_lines==nil,"record parity")
    end
    assert(vim.deep_equal(plain.sections[1].records,records)
        and plain.sections[1].records[2].value.data==false
        and plain.sections[1].records[3].value.is_nil==true
        and plain.sections[3].records[1].fact_id==raw.id)
    local text=assert(recorder.new(spec,{include_rendered_text=true}))
    assert(vim.deep_equal(text.sections[1].rendered_lines,spec.sections[1].rendered_lines)
        and text.sections[2].rendered_lines==nil)
    assert(assert(recorder.new(spec,{include_rendered_text="true"})).sections[1].rendered_lines==nil)
    plain.sections[2].records[1].metadata.ownership="mutated"
    assert(plain.sections[4].records[1].metadata.ownership=="unknown"
        and raw.metadata.ownership=="unknown" and text.sections[2].records[1].metadata.ownership=="unknown")
    spec.sections[1].rendered_lines[1]="changed"
    records[1].value.data=100
    assert(text.sections[1].rendered_lines[1]=="zero: 0" and text.sections[1].records[1].value.data==0)
    spec.sections=original
    print("PASS snapshot schema, exact certainty, source identity, opt-in text and isolation")

    local function invalid(change,reason,opts)
        local input=vim.deepcopy(spec)
        change(input)
        local result,err=recorder.new(input,opts)
        assert(result==nil and err==reason,tostring(err).." expected "..reason)
    end
    invalid(function(s) s.source.changedtick=-1 end,"invalid snapshot source")
    invalid(function(s) s.cursor.byte_column=-1 end,"invalid snapshot cursor")
    invalid(function(s) s.cursor.line=math.huge end,"invalid snapshot cursor")
    invalid(function(s) s.sections[2].id=s.sections[1].id end,"duplicate snapshot section")
    invalid(function(s) s.sections[2]=nil end,"expected dense list")
    invalid(function(s) s.sections[2].records[3]={} end,"expected dense list")
    invalid(function(s) s.sections[2].records[1].metadata.loop=s.sections[2].records[1] end,"cyclic snapshot data")
    invalid(function(s) s.sections[2].records[1].metadata.callback=function() end end,"unsupported snapshot value")
    invalid(function(s) s.sections[2].records[1].metadata.m=setmetatable({},{}) end,"unsupported snapshot value")
    invalid(function(s) s.targets.bad=0/0 end,"unsupported snapshot number")
    invalid(function(s) s.targets.bad=math.huge end,"unsupported snapshot number")
    invalid(function(s) s.targets.bad=9007199254740992 end,"unsupported snapshot number")
    invalid(function(s) s.targets.bad={[1]=true,name="mixed"} end,"mixed snapshot table")
    invalid(function(s) s.targets.bad={[2]=true} end,"sparse snapshot table")
    invalid(function(s) s.sections[1].rendered_lines={false} end,"invalid rendered line",{include_rendered_text=true})
    invalid(function() end,"snapshot node limit exceeded",{max_nodes=6})
    invalid(function() end,"snapshot node limit exceeded",{max_nodes=12})
    invalid(function() end,"snapshot string limit exceeded",{max_string_bytes=1})
    invalid(function() end,"snapshot depth limit exceeded",{max_depth=1})
    invalid(function() end,"invalid snapshot limit",{max_nodes=100001})
    assert(recorder.new(spec,{max_nodes=10000,max_depth=20,max_string_bytes=100000}))
    print("PASS bounded atomic rejection: 20 malformed/over-budget cases")

    registry.clear()
    for _, language in ipairs({"c","cpp"}) do
        local adapter=require("tracker_hud.adapters."..language..".init")
        assert(registry.register(adapter))
        local cpp=language=="cpp"
        local buf=vim.api.nvim_create_buf(false,true)
        local lines={"// recorder fixture",
            "void example("..(cpp and "int *ptr" or "void *ptr")..") {",
            "    ptr = "..(cpp and "new int(1)" or "malloc(16)")..";",
            "    "..(cpp and "delete ptr;" or "free(ptr);"),"}"}
        vim.api.nvim_buf_set_lines(buf,0,-1,false,lines)
        vim.bo[buf].filetype=language
        vim.api.nvim_set_current_buf(buf)
        local function capture(line)
            vim.api.nvim_win_set_cursor(0,{line,0})
            local ctx=context.get_cursor_context(buf,config)
            local pos=vim.api.nvim_win_get_cursor(0)
            local tick=vim.api.nvim_buf_get_changedtick(buf)
            local sections={{id="source_memory",records=ctx.source_memory_facts}}
            for _, section in ipairs(hud_sections.build(ctx,{panel_width=200,config=config})) do
                if section.id=="heap" or section.id=="events" or section.id=="warnings" then
                    sections[#sections+1]={id=section.id,records=ctx[section.id],rendered_lines=section.lines}
                end
            end
            local before=vim.deepcopy(sections)
            local input={source={buffer_id=buf,changedtick=tick,filetype=language,adapter=adapter.name},
                cursor={line=pos[1],byte_column=pos[2]},targets=ctx.targets,sections=sections}
            local snapshot=assert(recorder.new(input,{include_rendered_text=true}))
            assert(vim.deep_equal(snapshot.sections,before)
                and vim.deep_equal(snapshot.targets,ctx.targets)
                and vim.deep_equal(sections,before)
                and vim.api.nvim_buf_get_changedtick(buf)==tick
                and vim.deep_equal(vim.api.nvim_win_get_cursor(0),pos),
                language..": actual context/renderer input parity")
            return snapshot
        end
        local early=capture(2)
        local later=capture(4)
        assert(#early.sections[1].records==0 and #later.sections[1].records==2
            and early.source.changedtick==later.source.changedtick and #later.sections==4)
        local observed=later.sections[1].records[2]
        assert(observed.metadata.pointer_predecessor_id==later.sections[1].records[1].id
            and observed.metadata.pointer_predecessor_canonical_status=="agreement"
            and observed.metadata.allocation_success=="unknown"
            and observed.metadata.live_pointer=="unknown"
            and observed.metadata.ownership=="unknown"
            and observed.metadata.leak_status=="not analyzed")
        local saved=vim.deepcopy(later)
        assert(vim.deep_equal(capture(2),early),language..": backward capture parity")
        vim.api.nvim_buf_set_lines(buf,0,1,false,{"// recorder revised"})
        local revised=capture(4)
        assert(revised.source.changedtick~=later.source.changedtick
            and vim.deep_equal(revised.sections[1],later.sections[1])
            and vim.deep_equal(later,saved),language..": revision isolation")
        print("OBSERVED "..language.." snapshot: sections="..#later.sections
            .." facts="..#later.sections[1].records.." predecessor="..observed.metadata.pointer_predecessor_id)
        print("PASS "..language.." actual context and renderer-input snapshot, backward capture and revision isolation")
        hud_nodes.reset()
        vim.api.nvim_buf_delete(buf,{force=true})
    end
    print("PASS Tracker_HUD analysis snapshot contract smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis snapshot contract: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
