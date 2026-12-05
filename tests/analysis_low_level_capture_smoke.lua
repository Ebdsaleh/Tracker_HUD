-- Checkpoint 317: source-inferred ASM lookup records and pre-line evidence.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local registry=require("tracker_hud.adapters.registry")
    local context=require("tracker_hud.context")
    local renderer=require("tracker_hud.hud_sections")
    local capture=require("tracker_hud.analysis_capture")
    local export=require("tracker_hud.analysis_export")
    local config=require("tracker_hud.config").resolve({visual_language={mode="plain"}})
    registry.clear()
    assert(registry.register(require("tracker_hud.adapters.asm.init")))
    local source={
        "bits 64",
        "mov ah, 0x3C",
        "mov rax, 0x123456789ABCDEF0",
        "inc rax",
        "mov rbx, 18446744073709551615",
        "mov rcx, 42",
        "push rcx",
        "pop rdx",
        "mov eax, esi",
        "mov rbp, 0x1000",
        "mov rdi, [rbp + 8]",
    }
    local buf=vim.api.nvim_create_buf(false,true)
    vim.api.nvim_buf_set_lines(buf,0,-1,false,source)
    vim.bo[buf].filetype="asm"
    vim.api.nvim_set_current_buf(buf)
    assert(vim.treesitter.get_parser(buf,"asm"):parse()[1])
    local ctx,model
    local cc,rc=0,0
    local orig_context,orig_build=context.get_cursor_context,renderer.build
    context.get_cursor_context=function(...)
        cc=cc+1
        ctx=orig_context(...)
        return ctx
    end
    renderer.build=function(...)
        rc=rc+1
        model=orig_build(...)
        return model
    end
    local function group(s,id)
        for _,g in ipairs(s.sections) do if g.id==id then return g end end
    end
    local function reg(s,name,before)
        local g=assert(group(s,before and "registers_before_current_line" or "registers"))
        for _,record in ipairs(g.records) do
            if record.name==name then return record end
        end
        error("missing register "..name)
    end
    local function stack(s,kind,line)
        for _,record in ipairs(assert(group(s,"stack")).records) do
            if record.kind==kind and record.source_line==line then return record end
        end
        error("missing stack record "..kind)
    end
    local function parity(records,original)
        assert(#records==#original)
        for i,entry in ipairs(original) do
            local expected={}
            for k,v in pairs(entry) do
                if k=="metadata" and type(v)=="table" and rawequal(v.context,ctx) then
                    expected.metadata={}
                    for mk,mv in pairs(v) do
                        if mk~="context" then expected.metadata[mk]=mv end
                    end
                    assert(rawequal(entry.metadata.context,ctx),"producer backref changed")
                    assert(records[i].metadata.context==nil,"live context retained")
                else expected[k]=v end
            end
            assert(vim.deep_equal(records[i],expected),"lookup projection changed evidence "..tostring(entry.id))
        end
    end
    local function take(line,enabled,text)
        vim.api.nvim_win_set_cursor(0,{line,0})
        local tick=vim.api.nvim_buf_get_changedtick(buf)
        local before_c,before_r=cc,rc
        local s=assert(capture.capture_current(config,{
            include_low_level=enabled,include_rendered_text=text,panel_width=200}))
        assert(cc==before_c+1 and rc==before_r+1,"duplicate collection/build")
        assert(s.source.buffer_id==buf and s.source.changedtick==tick
            and s.source.adapter=="asm" and s.cursor.line==line and s.cursor.byte_column==0
            and vim.deep_equal(s.targets,ctx.targets)
            and vim.deep_equal(vim.api.nvim_win_get_cursor(0),{line,0})
            and vim.api.nvim_buf_get_changedtick(buf)==tick)
        if enabled~=true then
            assert(not group(s,"registers") and not group(s,"stack")
                and not group(s,"registers_before_current_line")
                and not group(s,"source_memory_operands"))
            return s
        end
        local rg=assert(group(s,"registers"))
        local bg=assert(group(s,"registers_before_current_line"))
        local sg=assert(group(s,"stack"))
        local mg=assert(group(s,"source_memory_operands"))
        parity(rg.records,ctx.registers)
        parity(bg.records,ctx.registers_before_current_line)
        parity(sg.records,ctx.stack)
        assert(vim.deep_equal(mg.records,ctx.source_memory_operands)
            and mg.rendered_lines==nil and bg.rendered_lines==nil)
        assert(s.sections[1].id=="source_memory_operands")
        local order={"source_memory_operands"}
        for _,section in ipairs(model) do
            local g=group(s,section.id)
            if g then
                order[#order+1]=section.id
                assert(vim.deep_equal(g.rendered_lines,text and section.lines or nil))
                if section.id=="registers" then order[#order+1]="registers_before_current_line" end
            end
        end
        assert(#order==#s.sections)
        for i,id in ipairs(order) do assert(s.sections[i].id==id,"group order") end
        return s
    end
    local legacy=take(2,false,true)
    assert(vim.deep_equal(take(2,"true",true),legacy),"nonboolean opt-in")
    local partial=take(2,true,true)
    local ah=reg(partial,"rax")
    assert(ah.resolved==false and ah.value==nil
        and ah.metadata.partial_value.known_mask=="0x000000000000FF00"
        and ah.metadata.partial_value.known_value=="0x0000000000003C00")
    local before_ah=reg(partial,"rax",true)
    assert(before_ah.source=="adapter" and before_ah.value==nil)
    local wide=take(4,true,true)
    assert(reg(wide,"rax").value=="1311768467463790321"
        and reg(wide,"rax",true).value=="1311768467463790320")
    local max=take(5,true,true)
    assert(reg(max,"rbx").value=="18446744073709551615")
    local pushed=take(7,true,true)
    local push=stack(pushed,"stack_push",7)
    assert(push.resolved==true and tostring(push.value)=="42"
        and push.stack_depth_before==0 and push.stack_depth_after==-8
        and push.stack_depth_delta==-8 and push.metadata.value_source_kind=="register"
        and push.metadata.value_source_text=="rcx")
    local popped=take(8,true,true)
    local pop=stack(popped,"stack_pop",8)
    assert(pop.resolved==true and tostring(pop.value)=="42" and pop.destination_register=="rdx"
        and pop.stack_depth_before==-8 and pop.stack_depth_after==0
        and pop.stack_depth_delta==8)
    local unknown=take(9,true,true)
    local eax=reg(unknown,"rax")
    assert(eax.resolved==false and eax.value==nil
        and eax.metadata.partial_value.known_mask=="0xFFFFFFFF00000000"
        and eax.metadata.partial_value.known_value=="0x0000000000000000")
    local final=take(11,true,true)
    local memory=assert(group(final,"source_memory_operands")).records
    local operand
    for _,m in ipairs(memory) do if m.source_line==11 then operand=m end end
    assert(operand and operand.effective_address.status=="known"
        and operand.effective_address.value=="4104"
        and operand.metadata.execution_status=="not_observed")
    assert(reg(final,"rbx").value=="18446744073709551615")
    local saved=assert(export.encode(final))
    local dir=vim.fn.tempname()
    assert(vim.fn.mkdir(dir,"p")==1)
    local ok,err=pcall(function()
        local path=dir.."/asm.json"
        local result=assert(export.write(final,path))
        local file=assert(io.open(path,"rb"))
        local payload=assert(file:read("*a"))
        assert(file:close() and payload==saved and result.bytes==#saved)
        local decoded=vim.json.decode(payload)
        assert(reg(decoded,"rbx").value=="18446744073709551615"
            and reg(decoded,"rax").metadata.partial_value.known_mask=="0xFFFFFFFF00000000"
            and tostring(stack(decoded,"stack_pop",8).value)=="42")
        assert(group(decoded,"source_memory_operands").records[#memory].metadata.execution_status=="not_observed")
        print("OBSERVED asm export: registers="..#group(final,"registers").records
            .." before="..#group(final,"registers_before_current_line").records
            .." stack="..#group(final,"stack").records.." operands="..#memory.." bytes="..result.bytes)
    end)
    vim.fn.delete(dir,"rf")
    assert(ok,err)
    print("PASS ASM exact wide values, partial masks, pre-line state, stack transitions and operand evidence")
    assert(vim.deep_equal(take(2,true,true),partial),"backward capture parity")
    local bare=take(11,true,false)
    for _,g in ipairs(bare.sections) do
        assert(g.rendered_lines==nil and vim.deep_equal(g.records,group(final,g.id).records))
    end
    assert(assert(export.encode(final))==saved,"historical snapshot mutated")
    context.get_cursor_context,renderer.build=orig_context,orig_build
    vim.api.nvim_buf_delete(buf,{force=true})
    print("PASS Tracker_HUD low-level analysis capture smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL low-level analysis capture: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else vim.cmd("qa!") end
