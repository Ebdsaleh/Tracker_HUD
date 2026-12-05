-- Checkpoint 319: bounded session format, exact snapshots and sealed prefixes.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local sessions=require("tracker_hud.analysis_session")
    local snapshots=require("tracker_hud.analysis_snapshot")
    local exporter=require("tracker_hud.analysis_export")
    local function new(opts) return assert(sessions.new(opts)) end
    local function sample(line)
        return assert(snapshots.new({
            source={buffer_id=1,changedtick=2,filetype="fixture",adapter="fixture"},
            cursor={line=line,byte_column=0},targets={standard="v1"},
            sections={{id="empty",records={},rendered_lines={}},
                {id="evidence",records={{id="exact",wide="18446744073709551615",
                    partial={known_mask="0xFF00",known_value="0x3C00"},
                    unknown={status="unknown"},zero=0,flag=false,text="é"}}}},
        },{include_rendered_text=true}))
    end
    local function finish(s,status)
        local data,info=s.finish(status)
        assert(data,info)
        assert(#data==info.bytes and data:sub(-1)=="\n"
            and #data<=s.status().max_output_bytes)
        local decoded=vim.json.decode(data)
        assert(decoded.schema=="tracker_hud.analysis_session" and decoded.schema_version==1
            and decoded.status==info.status and decoded.sample_count==info.sample_count
            and #decoded.samples==info.sample_count)
        for i,v in ipairs(decoded.samples) do assert(v.sequence==i) end
        assert(s.finish()==data,"terminal document changed")
        return data,decoded
    end
    local function reject(s,value,reason,status,count)
        local result,err=s.append(value)
        assert(not result and err==reason,tostring(err).." expected "..reason)
        assert(s.status().status==status and s.status().sample_count==count)
        assert(not s.append(sample(1)) and not s.finish("complete"))
        local data,decoded=finish(s)
        assert(decoded.status==status and #decoded.samples==count)
        return data
    end
    local a,b=sample(4),sample(2)
    local original=assert(exporter.encode(a))
    local s=new()
    assert(s.status().status=="open" and s.status().sample_count==0)
    assert(s.append(a).sequence==1)
    a.sections[2].records[1].wide="mutated"
    a.targets.standard="mutated"
    a.source.changedtick=999
    assert(s.append(b).sequence==2)
    local data,decoded=finish(s,"complete")
    assert(data:find(original:sub(1,-2),1,true))
    assert(data:find('"id":"empty","records":[],"rendered_lines":[]',1,true))
    assert(decoded.samples[1].snapshot.sections[2].records[1].wide=="18446744073709551615"
        and decoded.samples[1].snapshot.targets.standard=="v1"
        and decoded.samples[1].snapshot.source.changedtick==2
        and decoded.samples[1].snapshot.cursor.line==4 and decoded.samples[2].snapshot.cursor.line==2)
    assert(not s.append(b) and not s.finish("cancelled"))
    local repeat_session=new()
    assert(repeat_session.append(sample(4)) and repeat_session.append(b))
    assert(finish(repeat_session)==data,"non-deterministic session")
    print("PASS session sequence, exact snapshot JSON, backward positions and input isolation")

    local cap=new({max_samples=1})
    assert(cap.append(b))
    local capped=reject(cap,b,"session sample limit reached","limit_reached",1)
    local exact=new({max_output_bytes=#capped,max_samples=1})
    assert(exact.append(b))
    assert(reject(exact,b,"session sample limit reached","limit_reached",1)==capped)
    local small=new({max_output_bytes=#capped-1})
    reject(small,b,"session byte limit reached","limit_reached",0)
    local multi=new({max_output_bytes=#capped,max_samples=2})
    assert(multi.append(b))
    reject(multi,b,"session byte limit reached","limit_reached",1)
    local empty=new()
    assert(not empty.finish() and empty.status().status=="open")
    local empty_data,empty_decoded=finish(empty,"cancelled")
    assert(empty_data:find('"samples":[]',1,true) and empty_decoded.sample_count==0)
    local failed=new()
    assert(failed.append(b))
    local _,failed_data=finish(failed,"failed")
    assert(failed_data.sample_count==1)
    for _,opts in ipairs({{max_samples=0},{max_samples=1025},{max_samples=1.5},
        {max_output_bytes=1},{max_output_bytes=67108865},{max_output_bytes=false},
        {other=true},false}) do assert(not sessions.new(opts),"invalid session limit accepted") end
    assert(not new().finish("limit_reached"))
    print("PASS cumulative byte/sample boundaries, empty cancellation and terminal status protection")

    for _,case in ipairs({
        {function(v) v.source.buffer_id=2 end,"session source changed"},
        {function(v) v.source.changedtick=3 end,"session source changed"},
        {function(v) v.source.filetype="other" end,"session source changed"},
        {function(v) v.source.adapter="other" end,"session source changed"},
        {function(v) v.targets.standard="v2" end,"session targets changed"},
        {function(v) v.schema_version=2 end,"unsupported export snapshot schema"},
        {function(v) v.sections[2].records[1].cycle=v end,"cyclic snapshot data"},
        {function(v) v.sections[2].records[1].text=string.char(255) end,"invalid export UTF-8"},
    }) do
        local session=new()
        assert(session.append(b))
        local invalid=sample(8)
        case[1](invalid)
        reject(session,invalid,case[2],"failed",1)
    end
    print("PASS source/revision/target consistency and malformed input rejection")

    local registry=require("tracker_hud.adapters.registry")
    local capture=require("tracker_hud.analysis_capture")
    local config=require("tracker_hud.config").resolve({visual_language={mode="plain"}})
    registry.clear()
    assert(registry.register(require("tracker_hud.adapters.c.init")))
    local buf=vim.api.nvim_create_buf(false,true)
    vim.api.nvim_buf_set_lines(buf,0,-1,false,{
        "// session fixture","void example(void *ptr) {",
        "    ptr = malloc(16);","    free(ptr);","}"})
    vim.bo[buf].filetype="c"
    vim.api.nvim_set_current_buf(buf)
    local opts={include_scope=true,include_low_level=true,include_rendered_text=true}
    local real=new()
    local captured={}
    for _,line in ipairs({2,3,4,2}) do
        vim.api.nvim_win_set_cursor(0,{line,4})
        local value=assert(capture.capture_current(config,opts))
        captured[#captured+1]=assert(exporter.encode(value))
        assert(real.append(value).sequence==#captured)
    end
    local payload,actual=finish(real)
    for i,encoded in ipairs(captured) do
        assert(payload:find('{"sequence":'..i..',"snapshot":'..encoded:sub(1,-2).."}",1,true))
        assert(actual.samples[i].snapshot.cursor.line==({2,3,4,2})[i])
    end
    local stale=new()
    assert(stale.append(assert(capture.capture_current(config,opts))))
    vim.api.nvim_buf_set_lines(buf,0,1,false,{"// revised session fixture"})
    reject(stale,assert(capture.capture_current(config,opts)),
        "session source changed","failed",1)
    print("OBSERVED c recording: samples="..#actual.samples.." bytes="..#payload)
    print("PASS real C multi-position capture, exact embedded JSON and edit rejection")
    vim.api.nvim_buf_delete(buf,{force=true})
    print("PASS Tracker_HUD analysis session smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis session: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
