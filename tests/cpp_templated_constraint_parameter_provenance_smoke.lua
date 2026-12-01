-- Checkpoint 288: templated concept constraint matrix, C++20.
-- All checkpoint 287 records remain strict controls; discover both templated constraint spellings across three roles.
-- Parameter-local availability: retain observable callable body members.
-- Not compiler validity, type deduction, instantiation, capture or runtime lookup.
local source = {
    "// templated constraint parameter provenance",
    "int item = 0;",
    "template<class... Ts> void prototype(Ts... item);",
    "template<class... Ts> void example(Ts... item) {",
    "    auto nested = [](auto... item) {",
    "        { int item = 1; }",
    "    };",
    "    { int item = 2; }",
    "}",
    "void ordinary(int item, ...) {",
    "    { int item = 3; }",
    "}",
    "void ellipsis_control(int item, ...);",
    "auto plain = [](int item) {",
    "    { int item = 4; }",
    "};",
    "void abbreviated_proto(auto... item);",
    "void abbreviated(auto... item) {",
    "    { int item = 5; }",
    "}",
    "void single_proto(auto item);",
    "void single(auto item) {",
    "    { int item = 6; }",
    "}",
    "auto generic_single = [](auto item) {",
    "    { int item = 7; }",
    "};",
    "void default_proto(auto item = 1);",
    "void default_single(auto item = 2) {",
    "    { int item = 8; }",
    "}",
    "auto default_generic = [](auto item = 3) {",
    "    { int item = 9; }",
    "};",
    "void typed_default(int item = 4) {",
    "    { int item = 10; }",
    "}",
    "void typed_default_proto(int item = 5);",
    "auto typed_default_lambda = [](int item = 6) {",
    "    { int item = 11; }",
    "};",
    "void ref_proto(auto&& item);",
    "void ref_single(auto&& item) {",
    "    { int item = 12; }",
    "}",
    "auto ref_generic = [](auto&& item) {",
    "    { int item = 13; }",
    "};",
    "void ptr_default_proto(auto* item = 0);",
    "void ptr_default_single(auto* item = 0) {",
    "    { int item = 14; }",
    "}",
    "auto ptr_default_generic = [](auto* item = 0) {",
    "    { int item = 15; }",
    "};",
    "template<class... Us> void typed_pack_outer(Us... item) {",
    "    auto typed_pack = [](Us... item) {",
    "        { int item = 16; }",
    "    };",
    "    { int item = 17; }",
    "}",
    "template<class T> concept Accepts = true;",
    "void constrained_proto(Accepts auto item);",
    "void constrained_single(Accepts auto item) {",
    "    { int item = 18; }",
    "}",
    "auto constrained_lambda = [](Accepts auto item) {",
    "    { int item = 19; }",
    "};",
    "void constrained_default_proto(Accepts auto item = 7);",
    "void constrained_default_single(Accepts auto item = 8) {",
    "    { int item = 20; }",
    "}",
    "auto constrained_default_lambda = [](Accepts auto item = 9) {",
    "    { int item = 21; }",
    "};",
    "void constrained_pack_proto(Accepts auto... item);",
    "void constrained_pack_single(Accepts auto... item) {",
    "    { int item = 22; }",
    "}",
    "auto constrained_pack_lambda = [](Accepts auto... item) {",
    "    { int item = 23; }",
    "};",
    "namespace concepts { template<class T> concept Accepts = true; }",
    "void qualified_proto(concepts::Accepts auto item);",
    "void qualified_single(concepts::Accepts auto item) {",
    "    { int item = 24; }",
    "}",
    "auto qualified_lambda = [](concepts::Accepts auto item) {",
    "    { int item = 25; }",
    "};",
    "void qualified_default_proto(concepts::Accepts auto item = 10);",
    "void qualified_default_single(concepts::Accepts auto item = 11) {",
    "    { int item = 26; }",
    "}",
    "auto qualified_default_lambda = [](concepts::Accepts auto item = 12) {",
    "    { int item = 27; }",
    "};",
    "void qualified_pack_proto(concepts::Accepts auto... item);",
    "void qualified_pack_single(concepts::Accepts auto... item) {",
    "    { int item = 28; }",
    "}",
    "auto qualified_pack_lambda = [](concepts::Accepts auto... item) {",
    "    { int item = 29; }",
    "};",
    "template<class T, class U> concept Relates = true;",
    "namespace concepts { template<class T, class U> concept Relates = true; }",
    "void templated_ordinary_proto(Relates<int> auto item);",
    "void templated_ordinary_single(Relates<int> auto item) {",
    "    { int item = 30; }",
    "}",
    "auto templated_ordinary_lambda = [](Relates<int> auto item) {",
    "    { int item = 31; }",
    "};",
    "void templated_defaulted_proto(Relates<int> auto item = 0);",
    "void templated_defaulted_single(Relates<int> auto item = 0) {",
    "    { int item = 32; }",
    "}",
    "auto templated_defaulted_lambda = [](Relates<int> auto item = 0) {",
    "    { int item = 33; }",
    "};",
    "void templated_pack_proto(Relates<int> auto... item);",
    "void templated_pack_single(Relates<int> auto... item) {",
    "    { int item = 34; }",
    "}",
    "auto templated_pack_lambda = [](Relates<int> auto... item) {",
    "    { int item = 35; }",
    "};",
    "void qualified_templated_ordinary_proto(concepts::Relates<int> auto item);",
    "void qualified_templated_ordinary_single(concepts::Relates<int> auto item) {",
    "    { int item = 36; }",
    "}",
    "auto qualified_templated_ordinary_lambda = [](concepts::Relates<int> auto item) {",
    "    { int item = 37; }",
    "};",
    "void qualified_templated_defaulted_proto(concepts::Relates<int> auto item = 0);",
    "void qualified_templated_defaulted_single(concepts::Relates<int> auto item = 0) {",
    "    { int item = 38; }",
    "}",
    "auto qualified_templated_defaulted_lambda = [](concepts::Relates<int> auto item = 0) {",
    "    { int item = 39; }",
    "};",
    "void qualified_templated_pack_proto(concepts::Relates<int> auto... item);",
    "void qualified_templated_pack_single(concepts::Relates<int> auto... item) {",
    "    { int item = 40; }",
    "}",
    "auto qualified_templated_pack_lambda = [](concepts::Relates<int> auto... item) {",
    "    { int item = 41; }",
    "};",
}
local records = {
    [2] = { kind = "variable", binding = true },
    [3] = { kind = "parameter", binding = false, pack = true },
    [4] = { kind = "parameter", binding = true, pack = true, target = 2 },
    [5] = { kind = "parameter", binding = true, pack = true, generic = true, lambda = true, target = 4 },
    [6] = { kind = "variable", binding = true, lambda = true, target = 5 },
    [8] = { kind = "variable", binding = true, target = 4 },
    [10] = { kind = "parameter", binding = true, target = 2 },
    [11] = { kind = "variable", binding = true, target = 10 },
    [13] = { kind = "parameter", binding = false },
    [14] = { kind = "parameter", binding = true, lambda = true, target = 2 },
    [15] = { kind = "variable", binding = true, lambda = true, target = 14 },
    [17] = { kind = "parameter", binding = false, pack = true, abbreviated = true },
    [18] = { kind = "parameter", binding = true, pack = true, abbreviated = true, target = 2 },
    [19] = { kind = "variable", binding = true, target = 18 },
    [21] = { kind = "parameter", binding = false, abbreviated = true },
    [22] = { kind = "parameter", binding = true, abbreviated = true, target = 2 },
    [23] = { kind = "variable", binding = true, target = 22 },
    [25] = { kind = "parameter", binding = true, generic = true, lambda = true, target = 2 },
    [26] = { kind = "variable", binding = true, lambda = true, target = 25 },
    [28] = { kind = "parameter", binding = false, abbreviated = true, defaulted = "1" },
    [29] = { kind = "parameter", binding = true, abbreviated = true, defaulted = "2", target = 2 },
    [30] = { kind = "variable", binding = true, target = 29 },
    [32] = { kind = "parameter", binding = true, generic = true, lambda = true, defaulted = "3", target = 2 },
    [33] = { kind = "variable", binding = true, lambda = true, target = 32 },
    [35] = { kind = "parameter", binding = true, defaulted = "4", target = 2 },
    [36] = { kind = "variable", binding = true, target = 35 },
    [38] = { kind = "parameter", binding = false, defaulted = "5" },
    [39] = { kind = "parameter", binding = true, lambda = true, defaulted = "6", target = 2 },
    [40] = { kind = "variable", binding = true, lambda = true, target = 39 },
    [42] = { kind = "parameter", binding = false, abbreviated = true, decorator = "reference_declarator" },
    [43] = { kind = "parameter", binding = true, abbreviated = true, decorator = "reference_declarator", target = 2 },
    [44] = { kind = "variable", binding = true, target = 43 },
    [46] = { kind = "parameter", binding = true, generic = true, lambda = true, decorator = "reference_declarator", target = 2 },
    [47] = { kind = "variable", binding = true, lambda = true, target = 46 },
    [49] = { kind = "parameter", binding = false, abbreviated = true, defaulted = "0", decorator = "pointer_declarator" },
    [50] = { kind = "parameter", binding = true, abbreviated = true, defaulted = "0", decorator = "pointer_declarator", target = 2 },
    [51] = { kind = "variable", binding = true, target = 50 },
    [53] = { kind = "parameter", binding = true, generic = true, lambda = true, defaulted = "0", decorator = "pointer_declarator", target = 2 },
    [54] = { kind = "variable", binding = true, lambda = true, target = 53 },
    [56] = { kind = "parameter", binding = true, pack = true, target = 2 },
    [57] = { kind = "parameter", binding = true, pack = true, lambda = true, target = 56 },
    [58] = { kind = "variable", binding = true, lambda = true, target = 57 },
    [60] = { kind = "variable", binding = true, target = 56 },
    [63] = { kind = "parameter", binding = false, abbreviated = true, constrained = true },
    [64] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, target = 2 },
    [65] = { kind = "variable", binding = true, target = 64 },
    [67] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, target = 2 },
    [68] = { kind = "variable", binding = true, lambda = true, target = 67 },
    [70] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, defaulted = "7" },
    [71] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, defaulted = "8", target = 2 },
    [72] = { kind = "variable", binding = true, target = 71 },
    [74] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, defaulted = "9", target = 2 },
    [75] = { kind = "variable", binding = true, lambda = true, target = 74 },
    [77] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, pack = true },
    [78] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, pack = true, target = 2 },
    [79] = { kind = "variable", binding = true, target = 78 },
    [81] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, pack = true, target = 2 },
    [82] = { kind = "variable", binding = true, lambda = true, target = 81 },
    [85] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, qualified = true },
    [86] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, qualified = true, target = 2 },
    [87] = { kind = "variable", binding = true, target = 86 },
    [89] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, qualified = true, target = 2 },
    [90] = { kind = "variable", binding = true, lambda = true, target = 89 },
    [92] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, qualified = true, defaulted = "10" },
    [93] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, qualified = true, defaulted = "11", target = 2 },
    [94] = { kind = "variable", binding = true, target = 93 },
    [96] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, qualified = true, defaulted = "12", target = 2 },
    [97] = { kind = "variable", binding = true, lambda = true, target = 96 },
    [99] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, qualified = true, pack = true },
    [100] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, qualified = true, pack = true, target = 2 },
    [101] = { kind = "variable", binding = true, target = 100 },
    [103] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, qualified = true, pack = true, target = 2 },
    [104] = { kind = "variable", binding = true, lambda = true, target = 103 },
    [108] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, templated = true, new_template = true },
    [109] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, templated = true, new_template = true, target = 2 },
    [110] = { kind = "variable", binding = true, target = 109 },
    [112] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, templated = true, new_template = true, target = 2 },
    [113] = { kind = "variable", binding = true, lambda = true, target = 112 },
    [115] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, templated = true, defaulted = "0", new_template = true },
    [116] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, templated = true, defaulted = "0", new_template = true, target = 2 },
    [117] = { kind = "variable", binding = true, target = 116 },
    [119] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, templated = true, defaulted = "0", new_template = true, target = 2 },
    [120] = { kind = "variable", binding = true, lambda = true, target = 119 },
    [122] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, templated = true, pack = true, new_template = true },
    [123] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, templated = true, pack = true, new_template = true, target = 2 },
    [124] = { kind = "variable", binding = true, target = 123 },
    [126] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, templated = true, pack = true, new_template = true, target = 2 },
    [127] = { kind = "variable", binding = true, lambda = true, target = 126 },
    [129] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, templated = true, qualified = true, new_template = true },
    [130] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, templated = true, qualified = true, new_template = true, target = 2 },
    [131] = { kind = "variable", binding = true, target = 130 },
    [133] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, templated = true, qualified = true, new_template = true, target = 2 },
    [134] = { kind = "variable", binding = true, lambda = true, target = 133 },
    [136] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, templated = true, qualified = true, defaulted = "0", new_template = true },
    [137] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, templated = true, qualified = true, defaulted = "0", new_template = true, target = 2 },
    [138] = { kind = "variable", binding = true, target = 137 },
    [140] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, templated = true, qualified = true, defaulted = "0", new_template = true, target = 2 },
    [141] = { kind = "variable", binding = true, lambda = true, target = 140 },
    [143] = { kind = "parameter", binding = false, abbreviated = true, constrained = true, templated = true, qualified = true, pack = true, new_template = true },
    [144] = { kind = "parameter", binding = true, abbreviated = true, constrained = true, templated = true, qualified = true, pack = true, new_template = true, target = 2 },
    [145] = { kind = "variable", binding = true, target = 144 },
    [147] = { kind = "parameter", binding = true, generic = true, lambda = true, constrained = true, templated = true, qualified = true, pack = true, new_template = true, target = 2 },
    [148] = { kind = "variable", binding = true, lambda = true, target = 147 },
}
local cases = {
    { standard = "cpp17", available = true, generic_available = true },
    { standard = "cpp98" },
    { standard = "cpp03" },
    { standard = "cpp11", available = true },
    { standard = "cpp14", available = true, generic_available = true },
    { standard = "cpp20", available = true, generic_available = true, abbreviated_available = true },
    { standard = "cpp23", available = true, generic_available = true, abbreviated_available = true },
    { standard = "cpp03", config = "cpp23", directive = "// standard=03;" },
    { standard = "cpp11", config = "cpp98", directive = "// standard=11;", available = true },
    { standard = "cpp14", config = "cpp11", directive = "// standard=14;", available = true, generic_available = true },
    { standard = "cpp11", config = "cpp23", directive = "// standard=11;", available = true },
    { standard = "cpp17", config = "cpp23", directive = "// standard=17;", available = true, generic_available = true },
    { standard = "cpp20", config = "cpp14", directive = "// standard=20;", available = true, generic_available = true, abbreviated_available = true },
}
local function same_node(a, b)
    return a and b and a:type() == b:type()
        and vim.deep_equal({ a:range() }, { b:range() })
end

local function parameter_node_type(record)
    if record.pack then return "variadic_parameter_declaration" end
    if record.defaulted then return "optional_parameter_declaration" end
    return "parameter_declaration"
end

local function inspect_grammar(root, buffer, label)
    local seen, type_packs, ellipses = {}, {}, {}
    print("OBSERVED pack fixture grammar " .. label .. ": " .. root:sexpr())
    local function visit(node)
        local row = node:range()
        local line, kind = row + 1, node:type()
        if kind == "variadic_type_parameter_declaration" then
            assert((line == 3 or line == 4 or line == 56) and not type_packs[line],
                label .. ": unexpected template pack @" .. line)
            type_packs[line] = true
        elseif kind == "..." and not node:named() and (line == 10 or line == 13) then
            assert(node:parent():type() == "parameter_list" and not ellipses[line],
                label .. ": unnamed ellipsis owner/cardinality drift @" .. line)
            ellipses[line] = true
        elseif kind == "parameter_declaration" or kind == "variadic_parameter_declaration"
            or kind == "optional_parameter_declaration" then
            local record = records[line]
            assert(record and record.kind == "parameter" and not seen[line]
                and kind == parameter_node_type(record),
                label .. ": parameter grammar role drift @" .. line)
            local fields = node:field("declarator")
            assert(#fields == 1, label .. ": parameter declarator field drift @" .. line)
            local declarator = fields[1]
            print("OBSERVED parameter declarator " .. label .. " @" .. line .. ": " .. declarator:sexpr())
            if record.generic or record.abbreviated then
                local types = node:field("type")
                local constraint_text = (record.qualified and "concepts::" or "")
                    .. (record.templated and "Relates<int>" or "Accepts")
                if record.templated then
                    print("OBSERVED templated parameter grammar " .. label .. " @" .. line .. ": " .. node:sexpr())
                end
                if record.qualified then
                    print("OBSERVED qualified parameter grammar " .. label .. " @" .. line .. ": " .. node:sexpr())
                end
                assert(#types == 1 and types[1]:type() == "placeholder_type_specifier"
                    and vim.treesitter.get_node_text(types[1], buffer) == (record.constrained and (constraint_text .. " auto") or "auto"),
                    label .. ": placeholder parameter type drift @" .. line)
                print("OBSERVED placeholder parameter type " .. label .. " @" .. line .. ": " .. types[1]:sexpr())
                if record.constrained then
                    local constraints = types[1]:field("constraint")
                    assert(#constraints == 1 and constraints[1]:named()
                        and vim.treesitter.get_node_text(constraints[1], buffer) == constraint_text,
                        label .. ": named constraint field drift @" .. line)
                    if record.templated then
                        local terminal = constraints[1]
                        if record.qualified then
                            assert(terminal:type() == "qualified_identifier",
                                label .. ": qualified templated constraint terminal drift @" .. line)
                            local scopes, names = terminal:field("scope"), terminal:field("name")
                            assert(#scopes == 1 and scopes[1]:type() == "namespace_identifier"
                                and vim.treesitter.get_node_text(scopes[1], buffer) == "concepts"
                                and #names == 1, label .. ": qualified templated scope/name drift @" .. line)
                            terminal = names[1]
                        end
                        assert(terminal:type() == "template_type",
                            label .. ": template constraint terminal drift @" .. line)
                        local names, args = terminal:field("name"), terminal:field("arguments")
                        assert(#names == 1 and names[1]:type() == "type_identifier"
                            and vim.treesitter.get_node_text(names[1], buffer) == "Relates"
                            and #args == 1 and args[1]:type() == "template_argument_list"
                            and vim.treesitter.get_node_text(args[1], buffer) == "<int>",
                            label .. ": template constraint name/arguments drift @" .. line)
                        local arg = args[1]:named_child(0)
                        assert(args[1]:named_child_count() == 1 and arg:type() == "type_descriptor",
                            label .. ": template constraint argument cardinality drift @" .. line)
                        local types = arg:field("type")
                        assert(#types == 1 and types[1]:type() == "primitive_type"
                            and vim.treesitter.get_node_text(types[1], buffer) == "int",
                            label .. ": template constraint argument type drift @" .. line)
                        print("OBSERVED templated constraint terminal " .. label .. " @" .. line
                            .. ": " .. constraints[1]:type() .. " " .. constraints[1]:sexpr())
                    elseif record.qualified then
                        assert(constraints[1]:type() == "qualified_identifier",
                            label .. ": qualified constraint terminal drift @" .. line)
                        local scopes, names = constraints[1]:field("scope"), constraints[1]:field("name")
                        assert(#scopes == 1 and scopes[1]:type() == "namespace_identifier"
                            and vim.treesitter.get_node_text(scopes[1], buffer) == "concepts"
                            and #names == 1 and names[1]:type() == "type_identifier"
                            and vim.treesitter.get_node_text(names[1], buffer) == "Accepts",
                            label .. ": qualified constraint scope/name drift @" .. line)
                        print("OBSERVED qualified constraint terminal " .. label .. " @" .. line
                            .. ": " .. constraints[1]:type() .. " " .. constraints[1]:sexpr())
                    else
                        assert(constraints[1]:type() == "type_identifier",
                            label .. ": accepted simple constraint terminal drift @" .. line)
                    end
                    local constraint_count, auto_count = 0, 0
                    for child in types[1]:iter_children() do
                        local child_text = vim.treesitter.get_node_text(child, buffer)
                        if child_text == constraint_text and child:named() then constraint_count = constraint_count + 1 end
                        if child_text == "auto" then auto_count = auto_count + 1 end
                    end
                    assert(constraint_count == 1 and auto_count == 1,
                        label .. ": independent concept/auto child drift @" .. line)
                    print("OBSERVED constrained placeholder type " .. label .. " @" .. line .. ": " .. types[1]:sexpr())
                end
            end
            if line == 56 or line == 57 then
                local types = node:field("type")
                assert(#types == 1 and types[1]:type() == "type_identifier"
                    and vim.treesitter.get_node_text(types[1], buffer) == "Us",
                    label .. ": explicit typed pack type drift @" .. line)
                print("OBSERVED typed pack type " .. label .. " @" .. line .. ": " .. types[1]:sexpr())
            end
            if record.defaulted then
                local defaults = node:field("default_value")
                assert(#defaults == 1 and defaults[1]:type() == "number_literal"
                    and vim.treesitter.get_node_text(defaults[1], buffer) == record.defaulted
                    and not same_node(defaults[1], declarator),
                    label .. ": independent default argument drift @" .. line)
                print("OBSERVED defaulted parameter value " .. label .. " @" .. line .. ": " .. defaults[1]:sexpr())
            end
            if record.pack then
                assert(declarator:type() == "variadic_declarator" and declarator:named_child_count() == 1,
                    label .. ": pack wrapper/cardinality drift @" .. line)
                local children = declarator:field("declarator")
                local terminal = declarator:named_child(0)
                assert(#children == 0 or (#children == 1 and same_node(children[1], terminal)),
                    label .. ": pack field cardinality drift @" .. line)
                local count = 0
                for child in declarator:iter_children() do
                    if child:type() == "..." and not child:named() then count = count + 1 end
                end
                assert(count == 1, label .. ": pack ellipsis cardinality drift @" .. line)
                print("OBSERVED named pack " .. label .. " @" .. line
                    .. ": field_count=" .. #children .. " child=" .. terminal:type())
                declarator = terminal
            end
            if record.decorator then
                assert(declarator:type() == record.decorator,
                    label .. ": decorated wrapper drift @" .. line)
                local fields = declarator:field("declarator")
                local terminal
                if record.decorator == "reference_declarator" then
                    assert(declarator:named_child_count() == 1,
                        label .. ": reference named-child cardinality drift @" .. line)
                    terminal = declarator:named_child(0)
                    assert(#fields == 0 or (#fields == 1 and same_node(fields[1], terminal)),
                        label .. ": reference field drift @" .. line)
                else
                    assert(#fields == 1, label .. ": pointer field drift @" .. line)
                    terminal = fields[1]
                end
                local count, token = 0, record.decorator == "reference_declarator" and "&&" or "*"
                for child in declarator:iter_children() do
                    if child:type() == token and not child:named() then count = count + 1 end
                end
                assert(count == 1, label .. ": decorated anonymous token drift @" .. line)
                print("OBSERVED decorated placeholder " .. label .. " @" .. line .. ": "
                    .. declarator:type() .. " token=" .. token .. " field_count=" .. #fields
                    .. " child=" .. terminal:type())
                declarator = terminal
            end
            assert(declarator:type() == "identifier"
                and vim.treesitter.get_node_text(declarator, buffer) == "item",
                label .. ": terminal name drift @" .. line)
            local list = node:parent()
            local wrapper = list and list:parent()
            local owner = wrapper and wrapper:parent()
            assert(list and list:type() == "parameter_list" and wrapper and owner
                and same_node(wrapper:field("parameters")[1], list),
                label .. ": parameter list ownership drift @" .. line)
            if record.lambda then
                assert((wrapper:type() == "lambda_declarator" or wrapper:type() == "abstract_function_declarator")
                    and owner:type() == "lambda_expression"
                    and same_node(owner:field("declarator")[1], wrapper), label .. ": lambda ownership drift")
            else
                assert(wrapper:type() == "function_declarator"
                    and owner:type() == (record.binding and "function_definition" or "declaration"),
                    label .. ": function/prototype owner drift @" .. line)
                if record.abbreviated then
                    assert(owner:parent():type() == "translation_unit",
                        label .. ": abbreviated function owner drift @" .. line)
                elseif record.pack then
                    local types = node:field("type")
                    assert(#types == 1 and types[1]:type() == "type_identifier"
                        and vim.treesitter.get_node_text(types[1], buffer) == (line == 56 and "Us" or "Ts"),
                        label .. ": explicit template pack type drift @" .. line)
                    assert(owner:parent():type() == "template_declaration",
                        label .. ": template owner drift @" .. line)
                end
            end
            seen[line] = true
        end
        for child in node:iter_children() do visit(child) end
    end
    visit(root)
    assert(vim.tbl_count(seen) == 61 and vim.tbl_count(type_packs) == 3
        and vim.tbl_count(ellipses) == 2, label .. ": parameter/type-pack/ellipsis count drift")
    print("PASS templated constraint parameter grammar " .. label)
end

local function run()
    vim.opt.runtimepath:prepend(vim.fn.getcwd())
    local registry = require("tracker_hud.adapters.registry")
    local collector = require("tracker_hud.scope_members")
    local c = require("tracker_hud.adapters.c.init")
    local cpp = require("tracker_hud.adapters.cpp.init")
    local c_members = vim.deepcopy(c.scope_members)
    local c_constructs = vim.deepcopy(c.construct_specs)
    local lambda_spec = cpp.construct_specs.lambda_expression
    registry.clear()
    for _, adapter in ipairs({ c, cpp }) do
        local ok, err = registry.register(adapter)
        assert(ok, tostring(err))
    end
    local totals = { names = 0, absent = 0, missing = 0, false_binding = 0, links = 0, unavailable = 0 }
    for i, case in ipairs(cases) do
        local label = case.standard .. " case " .. i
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
        inspect_grammar(root, buffer, label)
        local configured, err = registry.configure_adapter_for_buffer("cpp", buffer,
            i == 1 and {} or { targets = { standard = case.config or case.standard } })
        assert(configured, tostring(err))
        assert(cpp.active_targets.standard == case.standard, label .. ": target drift")
        local discovery = collector.discover(buffer, root, cpp)
        local ids = {}
        local function check(members, opts, mode)
            local where = label .. " " .. mode
            local found, used = {}, {}
            for _, member in ipairs(members) do
                if member.kind == "symbol" then
                    assert(member.is_binding ~= true and member.shadows_member_id == nil,
                        where .. ": generic declaration summary became binding")
                elseif member.kind == "parameter" or (member.kind == "variable" and member.name == "item") then
                    local line, record = member.line, records[member.line]
                    assert(record and record.kind == member.kind and not found[line],
                        where .. ": unexpected/duplicate parameter or variable @" .. line)
                    if member.kind == "parameter" then
                        assert(member.source_node_type == parameter_node_type(record),
                            where .. ": source node type drift @" .. line)
                    end
                    if member.name ~= "item" then
                        assert(record.new_template, where .. ": accepted control name drift @" .. line)
                        totals.names = totals.names + 1
                    end
                    assert(type(member.id) == "string" and member.id ~= "" and not used[member.id],
                        where .. ": missing/collapsed identity @" .. line)
                    assert(not ids[line] or ids[line] == member.id, where .. ": unstable identity @" .. line)
                    ids[line], used[member.id], found[line] = member.id, true, member
                    assert(member.visibility_start_line == nil and member.visibility_end_line == nil,
                        where .. ": unexpected explicit lifetime @" .. line)
                    if (member.is_binding == true) ~= record.binding then
                        assert(record.new_template, where .. ": accepted control binding drift @" .. line)
                        if record.binding then totals.missing = totals.missing + 1
                        else totals.false_binding = totals.false_binding + 1 end
                    end
                    if (record.pack or record.generic or record.abbreviated or record.defaulted) and not opts.cursor_line and not opts.start_line then
                        print("OBSERVED parameter member " .. where .. " @" .. line .. ": "
                            .. tostring(member.name) .. " binding=" .. tostring(member.is_binding)
                            .. " owner=" .. tostring(member.scope_start_line) .. "-" .. tostring(member.scope_end_line))
                    end
                end
            end
            for line, record in pairs(records) do
                local in_projection = (not opts.cursor_line or line <= opts.cursor_line)
                    and (not opts.start_line or line >= opts.start_line)
                    and (not opts.end_line or line <= opts.end_line)
                local eligible = (not (record.pack or record.lambda) or case.available == true)
                    and (not record.generic or case.generic_available == true)
                    and (not record.abbreviated or case.abbreviated_available == true)
                    and (not record.constrained or case.abbreviated_available == true)
                local expected = in_projection and eligible
                if record.new_template and in_projection and not eligible and found[line] then
                    totals.unavailable = totals.unavailable + 1
                elseif record.new_template and expected and not found[line] then
                    totals.absent = totals.absent + 1
                    if not opts.cursor_line and not opts.start_line then
                        print("OBSERVED absent templated constraint parameter " .. where .. " @" .. line)
                    end
                else
                    assert((found[line] ~= nil) == expected, where .. ": membership drift @" .. line)
                end
                if found[line] and expected then
                    local target_line = record.target
                    if line == 8 and not case.available then target_line = 2 end
                    if line == 6 and not case.generic_available then target_line = 4 end
                    if line == 19 and not case.abbreviated_available then target_line = 2 end
                    if line == 23 and not case.abbreviated_available then target_line = 2 end
                    if line == 26 and not case.generic_available then target_line = 2 end
                    if line == 30 and not case.abbreviated_available then target_line = 2 end
                    if line == 33 and not case.generic_available then target_line = 2 end
                    if (line == 44 or line == 51) and not case.abbreviated_available then target_line = 2 end
                    if (line == 47 or line == 54) and not case.generic_available then target_line = 2 end
                    if line == 60 and not case.available then target_line = 2 end
                    if (line == 65 or line == 68) and not case.abbreviated_available then target_line = 2 end
                    if (line == 72 or line == 75 or line == 79 or line == 82)
                        and not case.abbreviated_available then target_line = 2 end
                    if (line == 87 or line == 90) and not case.abbreviated_available then target_line = 2 end
                    if (line == 94 or line == 97 or line == 101 or line == 104)
                        and not case.abbreviated_available then target_line = 2 end
                    if records[record.target] and records[record.target].new_template
                        and not case.abbreviated_available then target_line = 2 end
                    local target = target_line and ids[target_line] or nil
                    if target_line and not target then
                        assert(records[target_line].new_template, where .. ": missing historical target @" .. line)
                        totals.links = totals.links + 1
                    elseif found[line].shadows_member_id ~= target then
                        assert(record.new_template or (records[record.target] and records[record.target].new_template), where .. ": accepted control shadow drift @" .. line)
                        totals.links = totals.links + 1
                    end
                end
            end
            return found
        end
        local all = check(collector.select(discovery, {}), {}, "all shared")
        local direct = check(collector.collect(buffer, root, cpp, {}), {}, "all direct")
        assert(vim.deep_equal(all, direct), label .. ": all-source record drift")
        assert(all[10].scope_start_line == 10 and all[10].scope_end_line == 12
            and all[11].scope_depth > all[10].scope_depth, label .. ": ordinary callable owner drift")
        assert(all[8].scope_depth > all[2].scope_depth, label .. ": template body owner drift")
        if case.available then
            if all[4] then
                assert(all[4].scope_start_line == 4 and all[4].scope_end_line == 9
                    and all[4].scope_depth > all[2].scope_depth
                    and all[8].scope_depth > all[4].scope_depth, label .. ": pack callable owner drift")
            end
            assert(all[14].scope_start_line == 14 and all[14].scope_end_line == 16
                and all[15].scope_depth > all[14].scope_depth
                and all[14].scope_depth > all[2].scope_depth,
                label .. ": ordinary lambda control owner drift")
            assert(all[6].scope_depth > all[4].scope_depth,
                label .. ": generic lambda body owner drift")
            if all[5] then
                assert(all[5].scope_start_line == 5 and all[5].scope_end_line == 7
                    and all[6].scope_depth > all[5].scope_depth
                    and all[5].scope_depth > all[4].scope_depth,
                    label .. ": generic lambda parameter owner drift")
            end
        end
        assert(all[19].scope_depth > all[2].scope_depth,
            label .. ": abbreviated body must remain observable")
        if all[18] then
            assert(all[18].scope_start_line == 18 and all[18].scope_end_line == 20
                and all[18].scope_depth > all[2].scope_depth
                and all[19].scope_depth > all[18].scope_depth,
                label .. ": abbreviated callable owner drift")
        end
        assert(all[23].scope_depth > all[2].scope_depth,
            label .. ": single function body must remain observable")
        if all[22] then
            assert(all[22].scope_start_line == 22 and all[22].scope_end_line == 24
                and all[22].scope_depth > all[2].scope_depth
                and all[23].scope_depth > all[22].scope_depth,
                label .. ": single function parameter owner drift")
        end
        if case.available then
            assert(all[26].scope_depth > all[2].scope_depth,
                label .. ": single generic lambda body must remain observable")
            if all[25] then
                assert(all[25].scope_start_line == 25 and all[25].scope_end_line == 27
                    and all[25].scope_depth > all[2].scope_depth
                    and all[26].scope_depth > all[25].scope_depth,
                    label .. ": single generic lambda parameter owner drift")
            end
        end
        assert(all[30].scope_depth > all[2].scope_depth,
            label .. ": defaulted function body must remain observable")
        if all[29] then
            assert(all[29].scope_start_line == 29 and all[29].scope_end_line == 31
                and all[29].scope_depth > all[2].scope_depth
                and all[30].scope_depth > all[29].scope_depth,
                label .. ": defaulted function parameter owner drift")
        end
        assert(all[35].scope_start_line == 35 and all[35].scope_end_line == 37
            and all[36].scope_depth > all[35].scope_depth,
            label .. ": typed defaulted function owner drift")
        for _, line in ipairs({ 28, 38 }) do
            if all[line] then
                assert(all[line].scope_start_line == all[2].scope_start_line
                    and all[line].scope_end_line == all[2].scope_end_line
                    and all[line].scope_depth == all[2].scope_depth,
                    label .. ": defaulted prototype owner drift @" .. line)
            end
        end
        if case.available then
            assert(all[33].scope_depth > all[2].scope_depth,
                label .. ": defaulted generic lambda body must remain observable")
            if all[32] then
                assert(all[32].scope_start_line == 32 and all[32].scope_end_line == 34
                    and all[32].scope_depth > all[2].scope_depth
                    and all[33].scope_depth > all[32].scope_depth,
                    label .. ": defaulted generic lambda parameter owner drift")
            end
            assert(all[39].scope_start_line == 39 and all[39].scope_end_line == 41
                and all[40].scope_depth > all[39].scope_depth,
                label .. ": typed defaulted lambda owner drift")
        end
        for _, line in ipairs({ 42, 49 }) do
            if all[line] then
                assert(all[line].scope_start_line == all[2].scope_start_line
                    and all[line].scope_end_line == all[2].scope_end_line
                    and all[line].scope_depth == all[2].scope_depth,
                    label .. ": decorated prototype owner drift @" .. line)
            end
        end
        for _, line in ipairs({ 43, 46, 50, 53 }) do
            if not records[line].lambda or case.available then
                assert(all[line + 1].scope_depth > all[2].scope_depth,
                    label .. ": decorated body must remain observable @" .. line)
                if all[line] then
                    assert(all[line].scope_start_line == line and all[line].scope_end_line == line + 2
                        and all[line].scope_depth > all[2].scope_depth
                        and all[line + 1].scope_depth > all[line].scope_depth,
                        label .. ": decorated callable owner drift @" .. line)
                end
            end
        end
        assert(all[60].scope_depth > all[2].scope_depth,
            label .. ": typed pack outer body must remain observable")
        if case.available then
            assert(all[56].scope_start_line == 56 and all[56].scope_end_line == 61
                and all[56].scope_depth > all[2].scope_depth
                and all[60].scope_depth > all[56].scope_depth,
                label .. ": typed pack outer callable owner drift")
            assert(all[58].scope_depth > all[56].scope_depth,
                label .. ": typed lambda body owner drift")
            if all[57] then
                assert(all[57].scope_start_line == 57 and all[57].scope_end_line == 59
                    and all[57].scope_depth > all[56].scope_depth
                    and all[58].scope_depth > all[57].scope_depth,
                    label .. ": typed lambda pack owner drift")
            end
        end
        for _, line in ipairs({ 63, 70, 77, 85, 92, 99, 108, 115, 122, 129, 136, 143 }) do
            if all[line] then
                assert(all[line].scope_start_line == all[2].scope_start_line
                    and all[line].scope_end_line == all[2].scope_end_line
                    and all[line].scope_depth == all[2].scope_depth,
                    label .. ": constrained prototype owner drift @" .. line)
            end
        end
        for _, line in ipairs({ 64, 67, 71, 74, 78, 81, 86, 89, 93, 96, 100, 103, 109, 112, 116, 119, 123, 126, 130, 133, 137, 140, 144, 147 }) do
            if not records[line].lambda or case.available then
                assert(all[line + 1].scope_depth > all[2].scope_depth,
                    label .. ": constrained body must remain observable @" .. line)
                if all[line] then
                    assert(all[line].scope_start_line == line and all[line].scope_end_line == line + 2
                        and all[line].scope_depth > all[2].scope_depth
                        and all[line + 1].scope_depth > all[line].scope_depth,
                        label .. ": constrained callable owner drift @" .. line)
                end
            end
        end
        local projections = {
            { start_line = 6, end_line = 6, cursor_line = 6 },
            { start_line = 8, end_line = 8, cursor_line = 8 },
            { start_line = 11, end_line = 11, cursor_line = 11 },
            { start_line = 15, end_line = 15, cursor_line = 15 },
            { start_line = 17, end_line = 17, cursor_line = 17 },
            { start_line = 19, end_line = 19, cursor_line = 19 },
            { start_line = 21, end_line = 21, cursor_line = 21 },
            { start_line = 23, end_line = 23, cursor_line = 23 },
            { start_line = 26, end_line = 26, cursor_line = 26 },
            { start_line = 28, end_line = 28, cursor_line = 28 },
            { start_line = 30, end_line = 30, cursor_line = 30 },
            { start_line = 33, end_line = 33, cursor_line = 33 },
            { start_line = 36, end_line = 36, cursor_line = 36 },
            { start_line = 38, end_line = 38, cursor_line = 38 },
            { start_line = 40, end_line = 40, cursor_line = 40 },
            { start_line = 42, end_line = 42, cursor_line = 42 },
            { start_line = 44, end_line = 44, cursor_line = 44 },
            { start_line = 47, end_line = 47, cursor_line = 47 },
            { start_line = 49, end_line = 49, cursor_line = 49 },
            { start_line = 51, end_line = 51, cursor_line = 51 },
            { start_line = 54, end_line = 54, cursor_line = 54 },
            { start_line = 56, end_line = 56, cursor_line = 56 },
            { start_line = 57, end_line = 57, cursor_line = 57 },
            { start_line = 58, end_line = 58, cursor_line = 58 },
            { start_line = 60, end_line = 60, cursor_line = 60 },
            { start_line = 63, end_line = 63, cursor_line = 63 },
            { start_line = 65, end_line = 65, cursor_line = 65 },
            { start_line = 68, end_line = 68, cursor_line = 68 },
            { start_line = 70, end_line = 70, cursor_line = 70 },
            { start_line = 71, end_line = 71, cursor_line = 71 },
            { start_line = 72, end_line = 72, cursor_line = 72 },
            { start_line = 74, end_line = 74, cursor_line = 74 },
            { start_line = 75, end_line = 75, cursor_line = 75 },
            { start_line = 77, end_line = 77, cursor_line = 77 },
            { start_line = 78, end_line = 78, cursor_line = 78 },
            { start_line = 79, end_line = 79, cursor_line = 79 },
            { start_line = 81, end_line = 81, cursor_line = 81 },
            { start_line = 82, end_line = 82, cursor_line = 82 },
            { start_line = 85, end_line = 85, cursor_line = 85 },
            { start_line = 86, end_line = 86, cursor_line = 86 },
            { start_line = 87, end_line = 87, cursor_line = 87 },
            { start_line = 89, end_line = 89, cursor_line = 89 },
            { start_line = 90, end_line = 90, cursor_line = 90 },
            { start_line = 92, end_line = 92, cursor_line = 92 },
            { start_line = 93, end_line = 93, cursor_line = 93 },
            { start_line = 94, end_line = 94, cursor_line = 94 },
            { start_line = 96, end_line = 96, cursor_line = 96 },
            { start_line = 97, end_line = 97, cursor_line = 97 },
            { start_line = 99, end_line = 99, cursor_line = 99 },
            { start_line = 100, end_line = 100, cursor_line = 100 },
            { start_line = 101, end_line = 101, cursor_line = 101 },
            { start_line = 103, end_line = 103, cursor_line = 103 },
            { start_line = 104, end_line = 104, cursor_line = 104 },
            { start_line = 108, end_line = 108, cursor_line = 108 },
            { start_line = 109, end_line = 109, cursor_line = 109 },
            { start_line = 110, end_line = 110, cursor_line = 110 },
            { start_line = 112, end_line = 112, cursor_line = 112 },
            { start_line = 113, end_line = 113, cursor_line = 113 },
            { start_line = 115, end_line = 115, cursor_line = 115 },
            { start_line = 116, end_line = 116, cursor_line = 116 },
            { start_line = 117, end_line = 117, cursor_line = 117 },
            { start_line = 119, end_line = 119, cursor_line = 119 },
            { start_line = 120, end_line = 120, cursor_line = 120 },
            { start_line = 122, end_line = 122, cursor_line = 122 },
            { start_line = 123, end_line = 123, cursor_line = 123 },
            { start_line = 124, end_line = 124, cursor_line = 124 },
            { start_line = 126, end_line = 126, cursor_line = 126 },
            { start_line = 127, end_line = 127, cursor_line = 127 },
            { start_line = 129, end_line = 129, cursor_line = 129 },
            { start_line = 130, end_line = 130, cursor_line = 130 },
            { start_line = 131, end_line = 131, cursor_line = 131 },
            { start_line = 133, end_line = 133, cursor_line = 133 },
            { start_line = 134, end_line = 134, cursor_line = 134 },
            { start_line = 136, end_line = 136, cursor_line = 136 },
            { start_line = 137, end_line = 137, cursor_line = 137 },
            { start_line = 138, end_line = 138, cursor_line = 138 },
            { start_line = 140, end_line = 140, cursor_line = 140 },
            { start_line = 141, end_line = 141, cursor_line = 141 },
            { start_line = 143, end_line = 143, cursor_line = 143 },
            { start_line = 144, end_line = 144, cursor_line = 144 },
            { start_line = 145, end_line = 145, cursor_line = 145 },
            { start_line = 147, end_line = 147, cursor_line = 147 },
            { start_line = 148, end_line = 148, cursor_line = 148 },
        }
        for cursor = 1, #lines do projections[#projections + 1] = { cursor_line = cursor } end
        for _, opts in ipairs(projections) do
            local shared = check(collector.select(discovery, opts), opts, "shared projection")
            local projected = check(collector.collect(buffer, root, cpp, opts), opts, "direct projection")
            assert(vim.deep_equal(shared, projected), label .. ": direct/shared record drift")
            for line, member in pairs(shared) do
                assert(vim.deep_equal(member, all[line]), label .. ": projection changed source record")
            end
        end
        vim.api.nvim_buf_delete(buffer, { force = true })
    end
    assert(vim.deep_equal(c.scope_members, c_members) and vim.deep_equal(c.construct_specs, c_constructs)
        and cpp.construct_specs.lambda_expression == lambda_spec, "adapter isolation drift")
    assert(totals.names == 0 and totals.absent == 0 and totals.missing == 0
        and totals.false_binding == 0 and totals.links == 0 and totals.unavailable == 0,
        "templated constraint parameter provenance mismatch: noncanonical_names=" .. totals.names
        .. " absent_members=" .. totals.absent .. " missing_binding=" .. totals.missing
        .. " false_binding=" .. totals.false_binding .. " wrong_links=" .. totals.links
        .. " unavailable_members=" .. totals.unavailable)
    print("PASS templated constraint matrix obeys C++20 availability independently of C++14 generic parameters")
    print("PASS accepted simple and qualified constrained and typed/generic pack controls, parameter-local availability and C isolation")
    print("PASS Tracker_HUD C++ templated constraint parameter provenance smoke")
end

local ok, err = pcall(run)
if not ok then
    local diagnostic = "FAIL C++ templated constraint parameter provenance smoke: " .. tostring(err)
    io.stderr:write(diagnostic .. "\n")
    io.stderr:flush()
    vim.api.nvim_err_writeln(diagnostic)
    vim.cmd("cquit 1")
else
    vim.cmd("qa!")
end
