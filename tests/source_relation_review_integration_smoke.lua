-- Checkpoint 311: opt-in review publication and stable Warnings identities.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local review = require("tracker_hud.source_relation_review")
    local observations = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local registry = require("tracker_hud.adapters.registry")
    local c = require("tracker_hud.adapters.c.init")
    local cpp = require("tracker_hud.adapters.cpp.init")
    local config_module = require("tracker_hud.config")
    local context_module = require("tracker_hud.context")
    local warnings = require("tracker_hud.warnings")
    local warning_tree = require("tracker_hud.warning_tree")
    local hud_sections = require("tracker_hud.hud_sections")
    local hud_nodes = require("tracker_hud.hud_nodes")
    registry.clear()
    assert(registry.register(c))
    assert(registry.register(cpp))
    local off = config_module.resolve({})
    local on = config_module.resolve({analysis={source_evidence_review=true},
        visual_language={mode="plain"}})
    assert(off.analysis.source_evidence_review==false
        and on.analysis.source_evidence_review==true, "explicit opt-in contract")
    local function only_reviews(records)
        local result={}
        for _, n in ipairs(records) do
            if n.kind=="source_evidence_review" then result[#result+1]=n end
        end
        return result
    end
    local original = review.collect
    local calls = 0
    local last_facts, last_line
    review.collect = function(facts,line)
        calls=calls+1
        last_facts,last_line=facts,line
        return original(facts,line)
    end
    local synthetic={cursor={line=3},source_memory_facts={
        {id="first",source_line=3,source_column=0,metadata={
            pointer_predecessor_status="direct_source_predecessor",
            pointer_predecessor_canonical_status="conflict"}},
        {id="second",source_line=3,source_column=10,metadata={
            pointer_predecessor_status="blocked_by_source_entry",
            pointer_predecessor_canonical_status="incomplete"}},
        {id="future",source_line=4,source_column=0,metadata={
            pointer_predecessor_status="direct_source_predecessor",
            pointer_predecessor_canonical_status="conflict"}},
    },stack={{kind="stack_pop",resolved=false,source_line=1}}}
    local legacy_adapter={warning_rules={{source="stack",check="unresolved_stack_read",
        message="legacy control"}}}
    local baseline=warnings.collect(synthetic,legacy_adapter,{})
    assert(#baseline==1 and baseline[1].message=="legacy control" and calls==0,
        "disabled path invoked review or changed legacy warnings")
    for _, value in ipairs({false,"true",1,{}}) do
        assert(vim.deep_equal(warnings.collect(synthetic,legacy_adapter,
            {source_evidence_review=value}),baseline) and calls==0,
            "non-boolean opt-in accepted")
    end
    local combined=warnings.collect(synthetic,legacy_adapter,{source_evidence_review=true})
    assert(#combined==3 and calls==1 and vim.deep_equal(combined[1],baseline[1])
        and vim.deep_equal(only_reviews(combined),original(synthetic.source_memory_facts,3)),
        "append-only review publication")
    local nodes=warning_tree.build(combined)
    local reordered=warning_tree.build({combined[3],combined[2]})
    assert(nodes[2].id=="source-relation-review:first"
        and nodes[3].id=="source-relation-review:second"
        and reordered[1].id==nodes[3].id and reordered[2].id==nodes[2].id,
        "review node identity drift")
    assert(nodes[2].source_column==0 and nodes[3].source_column==10
        and nodes[2].label:find("(info analysis_limit)",1,true),
        "source position or informational label drift")
    assert(combined[2].id==nodes[2].id and combined[3].id==nodes[3].id,
        "renderer overwrote normalized identity")
    nodes[2].warning.metadata.canonical_status="mutated"
    assert(combined[2].metadata.canonical_status=="conflict","renderer mutated evidence")
    assert(#warnings.collect({cursor={line=1},source_memory_facts={}}, {},
        {source_evidence_review=true})==0 and calls==1, "empty fact path invoked review")
    print("PASS opt-in warning publication, legacy ordering, stable same-line review IDs and disabled path")
    for _, language in ipairs({ "c", "cpp" }) do
        local adapter = language == "cpp" and cpp or c
        local is_cpp = language == "cpp"
        local ptr = is_cpp and "int *ptr" or "void *ptr"
        local alloc = is_cpp and "new int(1)" or "malloc(16)"
        local null = is_cpp and "nullptr" or "0"
        local function release(name)
            return is_cpp and ("delete " .. name .. ";") or ("free(" .. name .. ");")
        end
        local lines = {
            is_cpp and "" or "#include <stdlib.h>",
            "void example(" .. ptr .. ") {",
            "    ptr = " .. alloc .. ";",
            "    " .. release("ptr"),
            "    {",
            "        " .. ptr .. " = " .. alloc .. ";",
            "        " .. release("ptr"),
            "        ptr = " .. alloc .. ";",
            "        " .. release("ptr"),
            "    }",
            "    " .. release("ptr"),
            "    for (" .. ptr .. " = " .. alloc .. "; ptr != " .. null .. "; ) {",
            "        " .. release("ptr"),
            "    }",
            "    " .. release("ptr"),
            "    ptr = " .. null .. ";",
            "    " .. release("ptr"),
            "    " .. release("unresolved"),
            "    wrap(" .. alloc .. ");",
            "}",
        }
        local expected = {
            { line = 3, binding = 2, origin = "assignment" },
            { line = 4, target = 2, predecessor = 1 },
            { line = 6, binding = 6, origin = "declaration" },
            { line = 7, target = 6, predecessor = 3 },
            { line = 8, binding = 6, origin = "assignment" },
            { line = 9, target = 6, predecessor = 5 },
            { line = 11, target = 2, predecessor = 1 },
            { line = 12, binding = 12, origin = "declaration" },
            { line = 13, target = 12, predecessor = 8 },
            { line = 15, target = 2, predecessor = 1 },
            { line = 17, target = 2 },
            { line = 18, unresolved = true },
            { line = 19, unbound = true },
        }
        local buffer = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
        vim.bo[buffer].filetype = language
        local tree = vim.treesitter.get_parser(buffer, language):parse()[1]
        assert(tree, language .. ": parser unavailable")
        local root = tree:root()
        print("OBSERVED pointer member identity grammar " .. language .. ": " .. root:sexpr())
        assert(not root:has_error(), language .. ": fixture grammar ERROR")
        local ok, err = registry.configure_adapter_for_buffer(language, buffer, {})
        assert(ok, tostring(err))
        local discovery = members.discover(buffer, root, adapter)
        local source = members.select(discovery, {})
        assert(vim.deep_equal(source, members.collect(buffer, root, adapter, {})),
            language .. ": direct/shared member parity")
        local by_line, used = {}, {}
        for _, member in ipairs(source) do
            if member.kind == "variable" or member.kind == "parameter" then
                print("OBSERVED pointer identity candidate " .. language .. " @" .. member.line
                    .. " name=" .. tostring(member.name) .. " kind=" .. member.kind
                    .. " binding=" .. tostring(member.is_binding)
                    .. " owner=" .. tostring(member.scope_start_line) .. "-" .. tostring(member.scope_end_line)
                    .. " visible=" .. tostring(member.visibility_start_line) .. "-" .. tostring(member.visibility_end_line))
            end
            if member.is_binding and member.name == "ptr" then
                assert((member.line == 2 or member.line == 6 or member.line == 12)
                    and not by_line[member.line] and type(member.id) == "string"
                    and not used[member.id], language .. ": canonical binding identity drift")
                by_line[member.line], used[member.id] = member, true
                print("OBSERVED pointer binding member " .. language .. " @" .. member.line
                    .. ": " .. member.id)
            end
        end
        assert(vim.tbl_count(by_line) == 3 and by_line[2].kind == "parameter"
            and by_line[6].kind == "variable" and by_line[12].kind == "variable",
            language .. ": expected three canonical source bindings")
        assert(by_line[6].shadows_member_id == by_line[2].id
            and by_line[12].shadows_member_id == by_line[2].id
            and by_line[12].visibility_start_line == 12 and by_line[12].visibility_end_line == 14,
            language .. ": canonical shadow/lifetime control")
        local snapshot = vim.deepcopy(source)
        local standalone = observations.collect(buffer, root, language, #lines)
        local all = observations.collect(buffer, root, language, #lines, source)
        assert(#all == #expected and #standalone == #expected, language .. ": memory count drift")
        local incomplete={}
        for _, member in ipairs(source) do
            if member.id~=by_line[6].id then incomplete[#incomplete+1]=member end
        end
        local missing=observations.collect(buffer,root,language,#lines,incomplete)
        local saved=vim.deepcopy(missing)
        vim.api.nvim_set_current_buf(buffer)
        vim.api.nvim_win_set_cursor(0,{#lines,0})
        local count=calls
        local disabled=context_module.get_cursor_context(buffer,off)
        assert(calls==count and #only_reviews(disabled.warnings)==0,
            language .. ": default context invoked review")
        local enabled=context_module.get_cursor_context(buffer,on)
        assert(calls==count+1 and last_facts==enabled.source_memory_facts
            and last_line==#lines and #only_reviews(enabled.warnings)==0,
            language .. ": context opt-in or neutral control")
        assert(vim.deep_equal(disabled.source_memory_facts,enabled.source_memory_facts)
            and vim.deep_equal(disabled.warnings,enabled.warnings),
            language .. ": complete source drift")
        -- Deliberately incomplete real parser evidence at publication boundary.
        -- Production discovery is not altered to manufacture a positive case.
        local render_context=vim.deepcopy(enabled)
        render_context.source_memory_facts=missing
        local opts={source_evidence_review=true,bufnr=buffer,root_node=root,filetype=language}
        for line=1,#lines do
            render_context.cursor={line=line,column=9}
            local combined=warnings.collect(render_context,adapter,opts)
            assert(vim.deep_equal(only_reviews(combined),original(missing,line)),
                language .. ": review visibility @" .. line)
        end
        render_context.cursor={line=9,column=9}
        render_context.warnings=warnings.collect(render_context,adapter,opts)
        local notices=only_reviews(render_context.warnings)
        assert(#notices==2 and notices[1].source_line==7 and notices[2].source_line==9,
            language .. ": review positions")
        local saved_notices=vim.deepcopy(notices)
        local nodes=warning_tree.build(notices)
        hud_sections.set_expanded("warnings",true)
        for _, node in ipairs(nodes) do hud_nodes.expand(node.id) end
        local sections=hud_sections.build(render_context,{panel_width=200,config=on})
        local section
        for _, candidate in ipairs(sections) do
            if candidate.id=="warnings" then section=candidate end
        end
        assert(section and section.expanded,"Warnings section missing")
        local rendered=table.concat(section.lines,"\n")
        for _, notice in ipairs(notices) do
            assert(rendered:find(notice.message,1,true)
                and rendered:find("source fact ID: "..notice.fact_id,1,true),
                language .. ": rendered review provenance")
        end
        assert(rendered:find("(info analysis_limit)",1,true)
            and vim.deep_equal(notices,saved_notices)
            and vim.deep_equal(missing,saved) and vim.deep_equal(source,snapshot),
            language .. ": review rendering or mutation")
        print("OBSERVED "..language.." review rows: "..table.concat(section.lines," | "))
        print("PASS "..language.." opt-in context, real incomplete evidence publication and Warnings rendering")
        hud_nodes.reset()
        vim.api.nvim_buf_delete(buffer,{force=true})
    end
    review.collect=original
    print("PASS Tracker_HUD source relation review integration smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL source relation review integration: "..tostring(err).."\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
