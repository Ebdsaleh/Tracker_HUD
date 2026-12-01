-- Checkpoint 289: C++23 explicit-object parameter Scope Member provenance.
-- Separate from concept constraints: named wrapper, callable role, standard gate.
-- Source observations only; no type deduction, capture or runtime lookup claims.
local source = {
    "// explicit object parameter provenance",
    "int item = 0;",
    "struct Probe {",
    "    int get(this Probe const& item);",
    "    int use(this Probe const& item) {",
    "        { int item = 1; }",
    "        return 0;",
    "    }",
    "};",
    "auto explicit_lambda = [](this auto&& item) {",
    "    { int item = 2; }",
    "};",
    "void ordinary(int item) {",
    "    { int item = 3; }",
    "}",
    "void prototype(int item);",
    "auto ordinary_lambda = [](int item) {",
    "    { int item = 4; }",
    "};",
}
local records = {
    [2] = { kind = "variable", binding = true },
    [4] = { kind = "parameter", binding = false, object = true },
    [5] = { kind = "parameter", binding = true, object = true, target = 2, last = 8 },
    [6] = { kind = "variable", binding = true, target = 5, object_body = true },
    [10] = { kind = "parameter", binding = true, object = true, lambda = true, target = 2, last = 12 },
    [11] = { kind = "variable", binding = true, lambda = true, target = 10, object_body = true },
    [13] = { kind = "parameter", binding = true, target = 2, last = 15 },
    [14] = { kind = "variable", binding = true, target = 13 },
    [16] = { kind = "parameter", binding = false },
    [17] = { kind = "parameter", binding = true, lambda = true, target = 2, last = 19 },
    [18] = { kind = "variable", binding = true, lambda = true, target = 17 },
}
local cases = {
    { standard = "cpp17" },
    { standard = "cpp98" },
    { standard = "cpp03" },
    { standard = "cpp11" },
    { standard = "cpp14" },
    { standard = "cpp20" },
    { standard = "cpp23" },
    { standard = "cpp98", config = "cpp23", directive = "// standard=98;" },
    { standard = "cpp20", config = "cpp23", directive = "// standard=20;" },
    { standard = "cpp23", config = "cpp17", directive = "// standard=23;" },
    { standard = "cpp23", config = "c++23" },
}
local function walk(node, fn)
    fn(node)
    for child in node:iter_children() do walk(child, fn) end
end
local function inspect(root, buffer, label)
    local seen = {}
    walk(root, function(node)
        if node:type() ~= "explicit_object_parameter_declaration" then return end
        local line = node:range() + 1
        assert(records[line] and records[line].object and not seen[line],
            label .. ": explicit-object wrapper location/cardinality @" .. line)
        print("OBSERVED explicit object grammar " .. label .. " @" .. line .. ": " .. node:sexpr())
        local parameters, names, markers = {}, {}, 0
        walk(node, function(child)
            if child:type() == "parameter_declaration" then parameters[#parameters + 1] = child end
            if child:type() == "identifier" and vim.treesitter.get_node_text(child, buffer) == "item" then
                names[#names + 1] = child
            end
            if child:type() == "this" then markers = markers + 1 end
        end)
        assert(#parameters == 1 and #names == 1 and markers == 1,
            label .. ": wrapped declaration/name/this drift @" .. line)
        local list, wrapper, owner = node:parent(), nil, nil
        if list then wrapper = list:parent() end
        if wrapper then owner = wrapper:parent() end
        print("OBSERVED explicit object ancestry " .. label .. " @" .. line .. ": "
            .. (list and list:type() or "nil") .. " > "
            .. (wrapper and wrapper:type() or "nil") .. " > "
            .. (owner and owner:type() or "nil"))
        local inner_parent = parameters[1]:parent()
        assert(inner_parent and inner_parent:type() == node:type()
            and vim.deep_equal({ inner_parent:range() }, { node:range() })
            and list and list:type() == "parameter_list" and wrapper and owner,
            label .. ": explicit-object contiguous ancestry drift @" .. line)
        if line == 10 then
            assert(wrapper:type() == "lambda_declarator" and owner:type() == "lambda_expression",
                label .. ": explicit-object lambda path drift @" .. line)
        elseif line == 5 then
            assert(wrapper:type() == "function_declarator" and owner:type() == "function_definition",
                label .. ": explicit-object method path drift @" .. line)
        else
            assert(wrapper:type() == "function_declarator" and owner:type() ~= "function_definition",
                label .. ": explicit-object prototype path drift @" .. line)
        end
        local fields = parameters[1]:field("declarator")
        assert(#fields == 1, label .. ": explicit-object declarator field drift @" .. line)
        print("OBSERVED explicit object declarator " .. label .. " @" .. line .. ": " .. fields[1]:sexpr())
        seen[line] = true
    end)
    assert(vim.tbl_count(seen) == 3, label .. ": explicit-object count drift")
    print("PASS explicit object parameter grammar " .. label)
end
local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local registry = require("tracker_hud.adapters.registry")
    local collector = require("tracker_hud.scope_members")
    local c = require("tracker_hud.adapters.c.init")
    local cpp = require("tracker_hud.adapters.cpp.init")
    local c_members, c_constructs = vim.deepcopy(c.scope_members), vim.deepcopy(c.construct_specs)
    local spec = cpp.construct_specs.explicit_object_parameter_declaration
    registry.clear()
    for _, adapter in ipairs({ c, cpp }) do
        local ok, err = registry.register(adapter)
        assert(ok, tostring(err))
    end
    local defects = {}
    local function expect(condition, message)
        if not condition then
            defects[#defects + 1] = message
            print("OBSERVED explicit object mismatch " .. message)
        end
    end
    for i, case in ipairs(cases) do
        local label = case.standard .. " case " .. i
        local modern = case.standard == "cpp23"
        local lambdas = case.standard ~= "cpp98" and case.standard ~= "cpp03"
        local lines = vim.deepcopy(source)
        lines[1] = case.directive or lines[1]
        local buffer = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
        vim.bo[buffer].filetype = "cpp"
        local tree = vim.treesitter.get_parser(buffer, "cpp"):parse()[1]
        assert(tree, label .. ": parser unavailable")
        local root = tree:root()
        if root:has_error() then print("OBSERVED invalid fixture " .. root:sexpr()) end
        assert(not root:has_error(), label .. ": fixture grammar ERROR")
        inspect(root, buffer, label)
        local ok, err = registry.configure_adapter_for_buffer("cpp", buffer,
            i == 1 and {} or { targets = { standard = case.config or case.standard } })
        assert(ok, tostring(err))
        assert(cpp.active_targets.standard == case.standard, label .. ": target drift")
        local discovery = collector.discover(buffer, root, cpp)
        local ids = {}
        local function check(members, opts, mode)
            local where = label .. " " .. mode
            local found, used = {}, {}
            for _, member in ipairs(members) do
                if member.kind == "parameter" or (member.kind == "variable" and member.name == "item") then
                    local line, record = member.line, records[member.line]
                    assert(record and record.kind == member.kind and not found[line],
                        where .. ": unexpected/duplicate parameter or variable @" .. line)
                    if record.object then
                        expect(member.name == "item", where .. ": object name drift @" .. line)
                        expect(member.source_node_type == "parameter_declaration",
                            where .. ": unexpected object source node @" .. line)
                    else
                        assert(member.name == "item", where .. ": control name drift @" .. line)
                    end
                    assert(type(member.id) == "string" and member.id ~= "" and not used[member.id],
                        where .. ": missing/collapsed identity @" .. line)
                    assert(not ids[line] or ids[line] == member.id, where .. ": unstable identity @" .. line)
                    ids[line], used[member.id], found[line] = member.id, true, member
                    assert(member.visibility_start_line == nil and member.visibility_end_line == nil,
                        where .. ": unexpected explicit lifetime @" .. line)
                    if not opts.cursor_line and not opts.start_line then
                        print("OBSERVED explicit object member " .. where .. " @" .. line .. ": "
                            .. tostring(member.name) .. " source=" .. tostring(member.source_node_type)
                            .. " binding=" .. tostring(member.is_binding) .. " owner="
                            .. tostring(member.scope_start_line) .. "-" .. tostring(member.scope_end_line)
                            .. " shadows=" .. tostring(member.shadows_member_id))
                    end
                    if record.object then
                        expect((member.is_binding == true) == record.binding, where .. ": object binding drift @" .. line)
                    else
                        assert((member.is_binding == true) == record.binding, where .. ": control binding drift @" .. line)
                    end
                end
            end
            for line, record in pairs(records) do
                local expected = (not record.object or modern) and (not record.lambda or lambdas)
                    and (not opts.cursor_line or line <= opts.cursor_line)
                    and (not opts.start_line or line >= opts.start_line)
                    and (not opts.end_line or line <= opts.end_line)
                if record.object then
                    expect((found[line] ~= nil) == expected, where .. ": object availability @" .. line)
                else
                    assert((found[line] ~= nil) == expected, where .. ": control membership @" .. line)
                end
                if expected and found[line] then
                    local target = record.object_body and not modern and 2 or record.target
                    local matches = (not target or ids[target] ~= nil)
                        and found[line].shadows_member_id == (target and ids[target] or nil)
                    if record.object or record.object_body then
                        expect(matches, where .. ": object shadow link @" .. line)
                    else
                        assert(matches, where .. ": control shadow link @" .. line)
                    end
                end
            end
            return found
        end
        local all = check(collector.select(discovery, {}), {}, "all shared")
        local direct = check(collector.collect(buffer, root, cpp, {}), {}, "all direct")
        assert(vim.deep_equal(all, direct), label .. ": all-source parity")
        for _, line in ipairs({ 5, 10, 13, 17 }) do
            local record = records[line]
            if all[line] and (not record.object or modern) then
                local owns = all[line].scope_start_line == line and all[line].scope_end_line == record.last
                    and all[line].scope_depth > all[2].scope_depth and all[line + 1]
                    and all[line + 1].scope_depth > all[line].scope_depth
                if record.object then expect(owns, label .. ": object callable owner @" .. line)
                else assert(owns, label .. ": control callable owner @" .. line) end
            end
        end
        if modern and all[4] then
            expect(all[4].scope_start_line == 3 and all[4].scope_end_line == 9,
                label .. ": object prototype class owner")
        end
        assert(all[6].scope_depth > all[2].scope_depth, label .. ": method body observable")
        if lambdas then assert(all[11].scope_depth > all[2].scope_depth, label .. ": lambda body observable") end
        local projections = {}
        for line in pairs(records) do
            projections[#projections + 1] = { start_line = line, end_line = line, cursor_line = line }
        end
        for cursor = 1, #lines do projections[#projections + 1] = { cursor_line = cursor } end
        for _, opts in ipairs(projections) do
            local shared = check(collector.select(discovery, opts), opts, "shared projection")
            local projected = check(collector.collect(buffer, root, cpp, opts), opts, "direct projection")
            assert(vim.deep_equal(shared, projected), label .. ": projected parity")
            for line, member in pairs(shared) do
                assert(vim.deep_equal(member, all[line]), label .. ": projection changed source record")
            end
        end
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    assert(vim.deep_equal(c.scope_members, c_members) and vim.deep_equal(c.construct_specs, c_constructs)
        and cpp.construct_specs.explicit_object_parameter_declaration == spec, "adapter isolation drift")
    assert(#defects == 0, "explicit object parameter provenance mismatches=" .. #defects
        .. " first=" .. tostring(defects[1]))
    print("PASS explicit object parameters obey C++23 availability with ordinary controls")
    print("PASS Tracker_HUD C++ explicit object parameter provenance smoke")
end
local ok, err = pcall(run)
if not ok then
    local diagnostic = "FAIL C++ explicit object parameter provenance smoke: " .. tostring(err)
    io.stderr:write(diagnostic .. "\n")
    io.stderr:flush()
    vim.api.nvim_err_writeln(diagnostic)
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
