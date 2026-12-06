-- CH330 final certainty guard. Exercise real adapter declarations with
-- supplied pre-instruction facts, not executed machine state. The live
-- parser/HUD/Recorder fixture remains independently covered by CH330.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local boundary=require("tracker_hud.low_level.boundary_infer")
    local heap=require("tracker_hud.low_level.heap_infer")
    local warnings=require("tracker_hud.low_level.warning_infer")
    local events=require("tracker_hud.events")
    local adapter=require("tracker_hud.adapters.asm.arch.x86_64.adapter")
    local spec=require("tracker_hud.adapters.asm.arch.x86_64.boundary_effects.system_calls").syscall[1]
    local cases={
        {label="unresolved heap key",value="12",resolved=false,warning="missing_read_value"},
        {label="unresolved terminal key",value="60",resolved=false,warning="missing_read_value"},
        {label="unresolved numeric zero",value=0,resolved=false,warning="missing_read_value"},
        {label="unresolved operand text",value="r8",resolved=false,warning="missing_read_value"},
        {label="absent number",warning="missing_read_value"},
        {label="known unmapped number",value="999999",resolved=true,key="999999",warning="missing_known_effect"},
        {label="known zero",value=0,resolved=true,key="0",name="read"},
        {label="known heap key",value="12",resolved=true,key="12",name="brk",heap=true},
        {label="known terminal key",value="60",resolved=true,key="60",name="exit",terminal=true},
        {label="legacy resolved value",value="1",key="1",name="write"},
    }
    for _,case in ipairs(cases) do
        local pre={registers={
            {name="rdi",value="0",resolved=true},
            {name="rsi",value="4096",resolved=true},
            {name="rdx",value="5",resolved=true},
        }}
        if case.value~=nil then
            table.insert(pre.registers,{name="rax",value=case.value,resolved=case.resolved})
        end
        -- A later known register must not resolve an earlier boundary key.
        local post={registers={{name="rax",value="60",resolved=true}}}
        local before=vim.deepcopy(pre)
        local after=vim.deepcopy(post)
        local known,key=boundary.resolve_known_effect(pre,spec)
        assert(key==case.key and (known and known.name or nil)==case.name,
            case.label..": wrong effect key/name")
        local fact=assert(boundary.make_effect_fact(post,adapter,
            {mnemonic="syscall",source_line=5},spec,{read_context=pre,write_context=post}))
        assert(fact.effect_key==case.key and fact.known_effect==known
            and fact.kind=="syscall" and fact.name==(case.name or "syscall")
            and fact.category==(known and known.category or "system")
            and fact.source_line==5)
        local number=fact.reads[1]
        assert(number.role=="number" and number.register=="rax"
            and number.value==case.value
            and number.resolved==(case.value~=nil and case.resolved~=false)
            and number.required==true,"number read lost raw evidence or certainty")
        for _,read in ipairs(fact.reads) do
            if read.role=="argument" and not known then
                assert(not read.required and read.argument_name==nil,
                    "unresolved boundary acquired variant-specific arguments")
            end
        end
        if case.terminal then assert(#fact.writes==0,"known exit must not return")
        else assert(#fact.writes==1 and fact.writes[1].register=="rax",
            "generic return-register declaration or known return lost") end
        local ctx={cursor={line=5},boundary_effects={fact}}
        local he=heap.collect_from_boundaries(ctx)
        assert(#he==(case.heap and 1 or 0),case.label..": wrong heap projection")
        if case.heap then assert(he[1].name=="brk" and he[1].kind=="heap_boundary"
            and he[1].effect_key=="12" and he[1].source_line==5) end
        local ev=events.collect(ctx)
        assert(#ev==1 and ev[1].kind=="syscall_event" and ev[1].source_line==5
            and ev[1].name==(case.name or "syscall")
            and ev[1].metadata.effect_key==case.key
            and vim.deep_equal(ev[1].metadata.boundary_effect,fact),
            "event projection lost boundary evidence")
        local ws=warnings.collect(ctx,adapter)
        assert(#ws==(case.warning and 1 or 0),case.label..": wrong warning count")
        if case.warning then
            assert(ws[1].source_line==5 and ws[1].metadata.rule_check==case.warning
                and ws[1].metadata.register=="rax"
                and ws[1].metadata.value==case.value
                and ws[1].metadata.resolved==number.resolved)
        end
        assert(vim.deep_equal(pre,before) and vim.deep_equal(post,after),
            "boundary inference mutated input state")
        print("OBSERVED boundary certainty "..case.label.." value="..tostring(case.value)
            .." resolved="..tostring(number.resolved).." key="..tostring(key)
            .." event="..ev[1].name.." heap="..#he.." warnings="..#ws.." writes="..#fact.writes)
    end
    print("PASS Tracker_HUD boundary key certainty smoke: cases="..#cases)
end
local ok,err=xpcall(run,debug.traceback)
if not ok then
    io.stderr:write("FAIL boundary key certainty: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
