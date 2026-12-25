-- Consolidated actual Tree-sitter -> existing collector -> complete Lua source
-- snapshot integration. No analysed fixture is evaluated as a Lua program.
local function run()
    dofile("tests/test_runtime.lua").use_working_tree()
    local api = vim.api
    local registry = require("tracker_hud.adapters.registry")
    local adapter = require("tracker_hud.adapters.lua.init")
    local collector = require("tracker_hud.scope_members")
    local facts = require("tracker_hud.adapters.lua.source_facts")
    local states = require("tracker_hud.adapters.lua.source_state")
    local symbols = require("tracker_hud.symbol_state")
    local prepared = require("tracker_hud.symbol_snapshot")
    registry.clear(); assert(registry.register(adapter))
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = "lua"
    local parser = assert(vim.treesitter.get_parser(buf, "lua"))
    local cases, checks, failures = 0, 0, {}
    local function expect(ok, why) checks = checks + 1; assert(ok, why) end
    local function only(ms, kind, name, line, occurrence)
        local found = {}
        for _, m in ipairs(ms) do
            if m.kind == kind and m.name == name and (not line or m.line == line) then found[#found + 1] = m end
        end
        table.sort(found, function(a,b) return (a.source_start_column or -1) < (b.source_start_column or -1) end)
        assert((occurrence ~= nil and found[occurrence] ~= nil)
            or (occurrence == nil and #found == 1),
            "missing/ambiguous " .. kind .. " " .. name .. ": " .. #found)
        return found[occurrence or 1]
    end
    local function parse(lines, malformed)
        api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        local tick = api.nvim_buf_get_changedtick(buf)
        local root = assert(parser:parse()[1]):root()
        assert(root:has_error() == (malformed == true), "unexpected parser validity")
        local raw = collector.select(collector.discover(buf, root, adapter, {}), {})
        local before = vim.deepcopy(raw)
        local f = facts.build(root, function(n) return vim.treesitter.get_node_text(n, buf) end)
        local snapshot = states.new(f, raw)
        expect(vim.deep_equal(before, raw), "source discovery was mutated")
        expect(tick == api.nvim_buf_get_changedtick(buf) and vim.deep_equal(lines, api.nvim_buf_get_lines(buf, 0, -1, false)),
            "analysis modified source")
        local _, all = snapshot:project(raw)
        expect(vim.deep_equal(all, symbols.enrich_members(all, {})), "prepared records reinterpreted")
        return all, snapshot, f, raw
    end
    local function case(name, fn)
        cases = cases + 1
        local ok, err = xpcall(fn, debug.traceback)
        if ok then print("PASS B01 PARSER " .. name) else failures[#failures + 1] = name .. ": " .. err end
    end
    local function value(ms, name, text, kind)
        local m = only(ms, "local", name)
        expect(m.value_label == text and m.type_label == kind,
            name .. " expected " .. text .. "/" .. kind .. ", got " .. tostring(m.value_label) .. "/" .. tostring(m.type_label))
        return m
    end
    case("parallel assignment and nil adjustment", function()
        local ms = parse({"local x, y = 1, 2", "x, y = y, x", "local left = x", "local right = y", "local absent", "local nilcopy = absent"})
        value(ms, "left", "x -> 2", "number"); value(ms, "right", "y -> 1", "number")
        value(ms, "absent", "nil", "nil"); value(ms, "nilcopy", "absent -> nil", "nil")
    end)
    case("same-row ordering and initializer shadow", function()
        local ms = parse({"local x = 1; local x = x; local first = x; x = 2; x = 3; local final = x", "return final"})
        value(ms, "first", "x -> 1", "number"); value(ms, "final", "x -> 3", "number")
        local a, b = only(ms,"local","x",1,1), only(ms,"local","x",1,2)
        expect(b.resolved_symbol.member_id == a.id, "initializer borrowed its own new binding")
    end)
    case("attribute names do not consume RHS slots", function()
        local ms = parse({"local a <const>, b = 11, 22", "local observed = b"})
        value(ms, "b", "22", "number"); value(ms,"observed","b -> 22","number")
        local locals = 0
        for _, m in ipairs(ms) do
            if m.kind == "local" then
                locals = locals + 1
                expect(m.name == "a" or m.name == "b" or m.name == "observed", "attribute emitted as a phantom local")
            end
        end
        expect(locals == 3, "declaration list lost or invented a binding")
    end)
    case("multiple return tails are unknown; parentheses truncate", function()
        local ms = parse({"local a, b = produce()", "local c, d = (produce())"})
        expect(only(ms,"local","a").type_label=="<unknown>" and only(ms,"local","b").type_label=="<unknown>", "unknown call results invented")
        expect(only(ms,"local","d").type_label=="nil", "parenthesized call did not truncate")
    end)
    case("do lexical scope restores outer binding", function()
        local ms = parse({"local x = 1", "do", "  local x = 'inner'", "  local inside = x", "end", "local outside = x"})
        value(ms,"inside","x -> 'inner'","string"); value(ms,"outside","x -> 1","number")
        local d = only(ms,"local","x",3)
        expect(d.scope_depth > only(ms,"local","x",1).scope_depth, "do was not a lexical owner")
    end)
    case("write to an outer binding persists through unconditional do", function()
        local ms = parse({"local x = 1", "do x = 2 end", "local outside = x"})
        value(ms,"outside","x -> 2","number")
    end)
    case("conditional branch writes remain unknown after join", function()
        local ms = parse({"local x = 1", "if flag then x = 2 else x = 3 end", "local outside = x"})
        expect(only(ms,"local","outside").type_label=="<unknown>","selected an unexecuted branch")
        expect(only(ms,"local","outside").resolved_symbol==nil,"conditional join falsely selected one write occurrence")
    end)
    case("same-function write to captured binding and nonexecution outside", function()
        local ms = parse({"local x = 1", "local function f()", "  x = 3", "  local inside = x", "end", "local outside = x"})
        value(ms,"inside","x -> 3","number"); value(ms,"outside","x -> 1","number")
    end)
    case("captured source identity never exports a known invocation value",function()
        local ms=parse({"local captured = 17", "local function f() local inside = captured end"})
        local inside=only(ms,"local","inside")
        expect(inside.type_label=="<unknown>" and inside.resolved_symbol
            and inside.resolved_symbol.member_id==only(ms,"local","captured").id,
            "captured source binding identity missing")
        expect(inside.resolved_symbol.value_kind=="unknown"
            and inside.resolved_symbol.type_label=="<unknown>"
            and inside.resolved_symbol.value_label=="<unknown>",
            "captured uncertainty leaked a known value through consumer metadata")
    end)
    case("parameter lifetime and unknown runtime value", function()
        local ms = parse({"local x = 17", "local function f(x)", "  local inside = x", "end", "local outside = x"})
        expect(only(ms,"local","inside").type_label=="<unknown>","parameter value invented")
        expect(only(ms,"local","inside").resolved_symbol.member_id==only(ms,"parameter","x").id,"parameter owner lost")
        value(ms,"outside","x -> 17","number")
    end)
    case("numeric and generic loop ownership", function()
        local ms = parse({"local x = 17", "for x = 1, 2 do local numeric = x end", "for x in items() do local generic = x end", "local outside = x"})
        expect(only(ms,"local","numeric").type_label=="<unknown>" and only(ms,"local","generic").type_label=="<unknown>","loop execution fabricated")
        value(ms,"outside","x -> 17","number")
    end)
    case("repeat local visible in until but not after scope", function()
        local _, snapshot, f = parse({"local x = 17", "repeat", "  local x = 2", "until x == 0", "local outside = x"})
        local loop
        for _, s in ipairs(f.scopes) do if s.kind=="repeat" then loop=s end end
        expect(loop ~= nil, "repeat scope missing")
        expect(snapshot:lookup("x",loop,{4,6}).text=="2", "until did not share repeat scope")
        expect(snapshot:lookup("x",f.root,{5,16}).text=="17", "repeat local escaped")
    end)
    case("local function recursion has source identity; anonymous initializer does not", function()
        local ms = parse({"local function recur() return recur end", "local f = 7", "local f = function() return f end"})
        local recur=only(ms,"function","recur")
        expect(only(ms,"return_value","return",1).resolved_symbol.member_id==recur.id,"local function recursion identity missing")
        expect(only(ms,"return_value","return",3).resolved_symbol.member_id==only(ms,"local","f",2).id,"anonymous initializer captured own new binding")
    end)
    case("table lexical fields and alias write transition", function()
        local ms = parse({"local seed = 9", "local t = {x=seed}", "local u = t", "u.x = 'new'", "local result = t.x"})
        expect(only(ms,"field","x").type_label=="number","field initializer lexical type missing")
        value(ms,"result","t.x -> 'new'","string")
    end)
    case("same-row tables preserve separate field occurrences", function()
        local ms = parse({"local a = {x=1}; local b = {x=2}", "local first = a.x", "local second = b.x"})
        local a,b=only(ms,"field","x",1,1),only(ms,"field","x",1,2)
        expect(a.id~=b.id,"same-row table field IDs collapsed")
        expect(a.kind=="field" and b.kind=="field" and #a.structural_path>0 and #b.structural_path>0
            and a.structural_scope_start_column~=b.structural_scope_start_column,
            "field occurrence repair lost independent table ownership")
        value(ms,"first","a.x -> 1","number");value(ms,"second","b.x -> 2","number")
    end)
    case("table rebinding preserves old alias object", function()
        local ms = parse({"local t = {x=1}","local u = t", "t = {x=2}", "local old = u.x", "local new = t.x"})
        value(ms,"old","u.x -> 1","number");value(ms,"new","t.x -> 2","number")
    end)
    case("calls invalidate possible table mutation", function()
        local ms = parse({"local t = {x=1}","mutate(t)","local after = t.x"})
        expect(only(ms,"local","after").type_label=="<unknown>","call left stale table certainty")
    end)
    case("dynamic and duplicate keys preserve unknown", function()
        local ms = parse({"local t = {[key]=2,x=1}","local uncertain = t.x", "local d = {x=1,x=2}", "local duplicate = d.x"})
        expect(only(ms,"local","uncertain").type_label=="<unknown>","computed key order guessed")
        expect(only(ms,"local","duplicate").type_label=="<unknown>","duplicate key order guessed")
    end)
    case("static bracket strings and exact decimal integers", function()
        local ms = parse({"local t = {['value']=18446744073709551615}","local exact = t.value"})
        value(ms,"exact","t.value -> 18446744073709551615","number")
    end)
    case("environment rebinding invalidates global source state", function()
        local ms = parse({"answer = 1", "_ENV = other", "local observed = answer"})
        expect(only(ms,"local","observed").type_label=="<unknown>","environment change ignored")
    end)
    case("environment field writes do not leave stale global certainty", function()
        for _, statement in ipairs({"_ENV.answer = 2", "_G.answer = 2", "_ENV[key] = 2"}) do
            local ms = parse({"answer = 1", statement, "local observed = answer"})
            expect(only(ms,"local","observed").type_label=="<unknown>","environment property write ignored")
        end
        local ms = parse({"answer = 1", "do local _ENV = {}; answer = 2; local inside = answer end", "local outside = answer"})
        value(ms,"inside","answer -> 2","number"); value(ms,"outside","answer -> 1","number")
    end)
    case("snapshot text reader preserves UTF-8 byte ranges and multiline source",function()
        local lines={"local name = 'é'", "local t = {", "  label = name,", "  text = [[first", "second]]", "}", "return t"}
        api.nvim_buf_set_lines(buf,0,-1,false,lines)
        local root=assert(parser:parse()[1]):root()
        expect(not root:has_error(),"UTF-8/multiline fixture malformed")
        local read=require("tracker_hud.adapters.lua.source_context").reader(buf)
        local function verify(n)
            expect(read(n)==vim.treesitter.get_node_text(n,buf),"snapshot byte slice differs from parser range")
            for child in n:iter_children() do verify(child) end
        end
        verify(root)
    end)
    case("errors do not reuse the last valid snapshot", function()
        parse({"local value = 1", "local result = value"})
        local _,snapshot,f = parse({"local value = 1", "local value =", "return value"},true)
        expect(snapshot:lookup("value",f.root,{3,12}).kind=="unknown","malformed snapshot preserved a known value")
        local restored=parse({"local value = 1", "local result = value"})
        value(restored,"result","value -> 1","number")
    end)
    case("goto and break are recognized without claiming executed paths", function()
        local ms = parse({"local x = 1", "do goto done ::done:: end", "local later = x"})
        expect(only(ms,"local","later").type_label=="<unknown>","goto execution assumed")
        ms=parse({"local x = 1", "while flag do break end", "local later = x"})
        expect(only(ms,"local","later").type_label=="<unknown>","break execution assumed")
    end)
    case("untrusted fixture source remains inert",function()
        local key="__trackerhud_b01_analysis_must_not_execute"
        expect(rawget(_G,key)==nil,"pre-existing trap")
        parse({"_G."..key.." = true", "error('do not execute analysed source')"})
        expect(rawget(_G,key)==nil,"analysed source executed")
    end)
    local language=vim.treesitter.language.inspect("lua")
    print("B01 PARSER PROVENANCE " .. vim.json.encode({nvim=vim.version(),
        parser_files=api.nvim_get_runtime_file("parser/lua.*",true),
        language={abi_version=language.abi_version,metadata=language.metadata,state_count=language.state_count}}))
    print(string.format("B01 PARSER SUMMARY: %d cases; %d assertions; %d failures",cases,checks,#failures))
    api.nvim_buf_delete(buf,{force=true})
    for _, failure in ipairs(failures) do io.stderr:write(failure.."\n") end
    assert(#failures==0,"B01 parser integration failed")
end
local ok, err = xpcall(run, debug.traceback)
if not ok then io.stderr:write(tostring(err).."\n");vim.cmd("cquit 1") else vim.cmd("qa!") end
