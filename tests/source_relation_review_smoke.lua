-- Checkpoint 310: source-evidence review candidates, not memory errors.
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local review = require("tracker_hud.source_relation_review")
    local observations = require("tracker_hud.adapters.c.memory_facts")
    local members = require("tracker_hud.scope_members")
    local registry = require("tracker_hud.adapters.registry")
    local c = require("tracker_hud.adapters.c.init")
    local cpp = require("tracker_hud.adapters.cpp.init")
    registry.clear()
    assert(registry.register(c))
    assert(registry.register(cpp))
    local function fact(id, line, relation, canonical)
        return {id=id,source_line=line,source_column=0,metadata={
            pointer_predecessor_status=relation,
            pointer_predecessor_canonical_status=canonical,
        }}
    end
    local statuses = {"direct_source_predecessor","blocked_by_source_entry",
        "no_visible_predecessor","target_not_observed","unresolved_candidate","unknown"}
    local comparisons = {"agreement","conflict","incomplete","unavailable","not_applicable","unknown"}
    for _, status in ipairs(statuses) do
        for _, canonical in ipairs(comparisons) do
            local input = {fact("example", 3, status, canonical)}
            local old = vim.deepcopy(input)
            local notices = review.collect(input, 3)
            local expected = (status==statuses[1] or status==statuses[2])
                and (canonical=="incomplete" or canonical=="conflict")
            assert(#notices==(expected and 1 or 0), status .. "/" .. canonical)
            assert(#review.collect(input,2)==0 and #review.collect(input,nil)==0,
                "visibility or invalid cursor")
            if expected then
                local n = notices[1]
                assert(n.id=="source-relation-review:example" and n.fact_id=="example"
                    and n.kind=="source_evidence_review" and n.severity=="info"
                    and n.category=="analysis_limit" and n.source=="source_relation_review"
                    and n.source_line==3 and n.source_column==0
                    and n.metadata.source_relation==status
                    and n.metadata.canonical_status==canonical
                    and n.metadata.scope=="source_order_only"
                    and n.message:find("Runtime pointer state is not established.",1,true),
                    "review contract")
                n.metadata.canonical_status="mutated"
                assert(review.collect(input,3)[1].metadata.canonical_status==canonical,
                    "review consumer isolation")
            end
            assert(vim.deep_equal(input,old), "review mutated input")
        end
    end
    local first=fact("same-line-a",3,statuses[1],"conflict")
    local second=fact("same-line-b",3,statuses[2],"incomplete")
    second.source_column=10
    local bad=fact("bad",3,statuses[1],"conflict")
    bad.source_column=-1
    local rows=review.collect({first,first,bad,second},3)
    assert(#rows==2 and rows[1].fact_id==first.id and rows[2].fact_id==second.id
        and rows[2].source_column==10, "source identity dedup and order")
    assert(#review.collect(false,3)==0 and #review.collect({false,{},fact("",3,statuses[1],"conflict")},3)==0
        and #review.collect({first},math.huge)==0, "malformed evidence")
    print("PASS shared source review policy: 36 relation/comparison cases, visibility, isolation and dedup")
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
        assert(#review.collect(all,#lines)==0,language .. ": complete evidence created review noise")
        assert(#review.collect(standalone,#lines)==0,language .. ": unavailable evidence created review noise")
        local incomplete={}
        for _, member in ipairs(source) do
            if member.id~=by_line[6].id then incomplete[#incomplete+1]=member end
        end
        local missing=observations.collect(buffer,root,language,#lines,incomplete)
        local saved=vim.deepcopy(missing)
        local notices=review.collect(missing,#lines)
        assert(#notices==2,language .. ": incomplete review count")
        for i,n in ipairs(notices) do
            local prior=missing[i==1 and 4 or 6]
            assert(n.fact_id==prior.id and n.source_line==(i==1 and 7 or 9)
                and n.metadata.canonical_status=="incomplete" and n.severity=="info"
                and prior.metadata.pointer_target_member_id==nil
                and prior.metadata.pointer_predecessor_id~=nil
                and prior.metadata.allocation_success=="unknown"
                and prior.metadata.ownership=="unknown"
                and prior.metadata.live_pointer=="unknown"
                and prior.metadata.leak_status=="not analyzed",
                language .. ": incomplete review provenance")
            print("OBSERVED source review " .. language .. " @" .. n.source_line
                .. ":" .. n.source_column .. " " .. n.message)
        end
        for line=1,#lines do
            local expected_count=line<7 and 0 or line<9 and 1 or 2
            local prefix=observations.collect(buffer,root,language,line,incomplete)
            assert(#review.collect(missing,line)==expected_count
                and vim.deep_equal(review.collect(missing,line),review.collect(prefix,line)),
                language .. ": source review prefix @" .. line)
        end
        assert(vim.deep_equal(missing,saved) and vim.deep_equal(source,snapshot),
            language .. ": review mutated evidence")
        print("PASS " .. language .. " actual incomplete evidence, source-only review and neutral controls")
        vim.api.nvim_buf_delete(buffer,{force=true})
    end
    print("PASS Tracker_HUD source relation review policy smoke")
end
local ok,err=pcall(run)
if not ok then
    io.stderr:write("FAIL source relation review policy: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
