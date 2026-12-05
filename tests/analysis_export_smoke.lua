-- Checkpoint 314: deterministic JSON, bounded explicit local file export.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local snapshot = require("tracker_hud.analysis_snapshot")
    local capture = require("tracker_hud.analysis_capture")
    assert(package.loaded["tracker_hud.analysis_export"]==nil, "ordinary imports loaded exporter")
    local export = require("tracker_hud.analysis_export")
    local uv = vim.uv or vim.loop
    local function read(path)
        local f=assert(io.open(path,"rb"))
        local content=assert(f:read("*a"))
        assert(f:close())
        return content
    end
    local function reject(value, reason, opts)
        local out, err=export.encode(value,opts)
        assert(out==nil and err==reason,tostring(err).." expected "..reason)
    end
    local spec={
        source={buffer_id=1,changedtick=2,filetype="fixture",adapter="external"},
        cursor={line=2,byte_column=4},targets={},
        sections={
            {id="empty",records={},rendered_lines={}},
            {id="data",records={{id="fact:1",value={status="known",data=false},
                zero=0,wide="18446744073709551615",safe=9007199254740991,
                fraction=0.12345678901234567,unknown={status="unknown"},
                known_nil={status="known",is_nil=true},
                nested={},list={1,2},text="quote\" slash\\ newline\n tab\t nul\0 \195\169 \240\159\152\128"},
                "legacy warning"}},
        },
    }
    local value=assert(snapshot.new(spec,{include_rendered_text=true}))
    local saved=vim.deepcopy(value)
    local encoded=assert(export.encode(value))
    assert(encoded==assert(export.encode(value)) and encoded:sub(-1)=="\n")
    assert(encoded:find('"targets":{}',1,true) and encoded:find('"records":[]',1,true)
        and encoded:find('"rendered_lines":[]',1,true) and encoded:find('"nested":{}',1,true)
        and encoded:find('"safe":9007199254740991',1,true))
    local decoded=vim.json.decode(encoded)
    local record=decoded.sections[2].records[1]
    assert(record.value.data==false and record.zero==0 and record.wide==spec.sections[2].records[1].wide
        and record.safe==9007199254740991 and record.fraction==value.sections[2].records[1].fraction
        and record.text==value.sections[2].records[1].text and record.known_nil.is_nil==true
        and record.unknown.status=="unknown" and decoded.sections[2].records[2]=="legacy warning")
    assert(vim.deep_equal(value,saved),"encode mutated input")
    assert(assert(export.encode(value,{max_output_bytes=#encoded}))==encoded)
    reject(value,"export byte limit exceeded",{max_output_bytes=#encoded-1})
    reject(value,"invalid export byte limit",{max_output_bytes=0})
    reject(value,"invalid export byte limit",{max_output_bytes=8388609})
    local function invalid(change,reason)
        local bad=vim.deepcopy(value)
        change(bad)
        reject(bad,reason)
    end
    invalid(function(v) v.schema_version=2 end,"unsupported export snapshot schema")
    invalid(function(v) v.extra=true end,"unexpected export snapshot field")
    invalid(function(v) v.source.path="secret" end,"unexpected export snapshot field")
    invalid(function(v) v.sections[1].extra=true end,"unexpected export snapshot field")
    invalid(function(v) v.sections[2].records[1].cycle=v end,"cyclic snapshot data")
    invalid(function(v) v.sections[2].records[1].text=string.char(255) end,"invalid export UTF-8")
    invalid(function(v) v.sections[2].records[1].text=string.char(192,128) end,"invalid export UTF-8")
    invalid(function(v) v.sections[2].records[1].text=string.char(237,160,128) end,"invalid export UTF-8")
    invalid(function(v) v.sections[2].records[1].text=string.char(244,144,128,128) end,"invalid export UTF-8")
    invalid(function(v) v.sections[2].records[1].text=string.char(226,130) end,"invalid export UTF-8")
    local empty=assert(snapshot.new({source=spec.source,cursor=spec.cursor,targets={},sections={}}))
    assert(assert(export.encode(empty)):find('"sections":[]',1,true))
    local without=assert(snapshot.new(spec))
    assert(not assert(export.encode(without)):find('"rendered_lines"',1,true))
    print("PASS deterministic JSON, exact values, UTF-8, schema arrays and bounded rejection")

    local dir=vim.fn.tempname()
    assert(vim.fn.mkdir(dir,"p")==1)
    local function exercise_files()
        local path=dir.."/snapshot.json"
        local result=assert(export.write(value,path))
        assert(result.bytes==#encoded and read(path)==encoded)
        local second,err=export.write(empty,path)
        assert(second==nil and err=="export exclusive create failed" and read(path)==encoded)
        local absent=dir.."/rejected.json"
        local no,reason=export.write(value,absent,{max_output_bytes=1})
        assert(no==nil and reason=="export byte limit exceeded" and not uv.fs_stat(absent))
        for _, bad in ipairs({""," ", "https://example.com/out.json", "//host/share/x.json",
            "\\\\host\\share\\x.json",dir.."/",dir.."/x:stream", "x\0.json",
            dir.."/NUL.json",dir.."/COM1.txt",dir.."/LPT¹.json",dir.."/file.json.",
            dir.."/file.json ",dir.."/CON/out.json"}) do
            local n,e=export.write(value,bad)
            assert(n==nil and e=="invalid export path")
        end
        local missing=dir.."/missing/out.json"
        local n,e=export.write(value,missing)
        assert(n==nil and e=="export exclusive create failed" and not uv.fs_stat(missing))
        -- Simulate a short write after exclusive creation, then restore
        -- the actual libuv function before assertions.
        local original_write=uv.fs_write
        uv.fs_write=function(fd,payload,offset)
            return original_write(fd,payload:sub(1,10),offset)
        end
        local failed,why=export.write(value,absent)
        uv.fs_write=original_write
        assert(failed==nil and why=="export write failed" and not uv.fs_stat(absent))
        assert(read(path)==encoded)
        print("PASS exclusive create, existing file protection, invalid path and short-write cleanup")

        local registry=require("tracker_hud.adapters.registry")
        local context=require("tracker_hud.context")
        local renderer=require("tracker_hud.hud_sections")
        local config=require("tracker_hud.config").resolve({visual_language={mode="plain"}})
        registry.clear()
        local orig_context,orig_render=context.get_cursor_context,renderer.build
        local counts={context=0,render=0}
        local stale=false
        context.get_cursor_context=function(...)
            counts.context=counts.context+1
            local ctx=orig_context(...)
            if stale then vim.api.nvim_win_set_cursor(0,{4,5}) end
            return ctx
        end
        renderer.build=function(...)
            counts.render=counts.render+1
            return orig_render(...)
        end
        for _, language in ipairs({"c","cpp"}) do
            local adapter=require("tracker_hud.adapters."..language..".init")
            assert(registry.register(adapter))
            local cpp=language=="cpp"
            local buf=vim.api.nvim_create_buf(false,true)
            vim.api.nvim_buf_set_lines(buf,0,-1,false,{"// export fixture",
                "void example("..(cpp and "int *ptr" or "void *ptr")..") {",
                "    ptr = "..(cpp and "new int(1)" or "malloc(16)")..";",
                "    "..(cpp and "delete ptr;" or "free(ptr);"),"}"})
            vim.bo[buf].filetype=language
            vim.api.nvim_set_current_buf(buf)
            vim.api.nvim_win_set_cursor(0,{4,4})
            local tick=vim.api.nvim_buf_get_changedtick(buf)
            local opts={include_rendered_text=true,panel_width=200}
            local expected=assert(capture.capture_current(config,opts))
            local expected_json=assert(export.encode(expected))
            local before_c,before_r=counts.context,counts.render
            local destination=dir.."/"..language..".json"
            local written=assert(export.capture_current(destination,config,opts))
            local actual=read(destination)
            assert(written.bytes==#actual and actual==expected_json
                and counts.context==before_c+1 and counts.render==before_r+1,
                language..": capture/export parity or repeated analysis")
            assert(vim.api.nvim_buf_get_changedtick(buf)==tick
                and vim.deep_equal(vim.api.nvim_win_get_cursor(0),{4,4}))
            local data=vim.json.decode(actual)
            local fact=data.sections[1].records[2]
            assert(#data.sections==4 and #data.sections[1].records==2
                and fact.metadata.pointer_predecessor_id==data.sections[1].records[1].id
                and fact.metadata.pointer_predecessor_canonical_status=="agreement"
                and fact.metadata.allocation_success=="unknown"
                and fact.metadata.ownership=="unknown"
                and fact.metadata.live_pointer=="unknown"
                and fact.metadata.leak_status=="not analyzed")
            stale=true
            local out,err=export.capture_current(absent,config,opts)
            stale=false
            assert(out==nil and err=="capture source changed" and not uv.fs_stat(absent))
            print("OBSERVED "..language.." export: bytes="..written.bytes.." sections="..#data.sections
                .." facts="..#data.sections[1].records)
            print("PASS "..language.." single capture, exact JSON file and stale source rejection")
            vim.api.nvim_buf_delete(buf,{force=true})
        end
        context.get_cursor_context,renderer.build=orig_context,orig_render
    end
    local ok,err=pcall(exercise_files)
    vim.fn.delete(dir,"rf")
    assert(ok,err)
    print("PASS Tracker_HUD analysis export smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL analysis export: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
