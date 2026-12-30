-- Matched developer benchmark. No source fixture execution or timing gate.
local function run()
    dofile('tests/test_runtime.lua').use_working_tree()
    local api=vim.api
    local facts=require('tracker_hud.adapters.lua.source_facts')
    local states=require('tracker_hud.adapters.lua.source_state')
    local collector=require('tracker_hud.scope_members')
    local adapter=require('tracker_hud.adapters.lua.init')
    local reader=require('tracker_hud.adapters.lua.source_context').reader
    local function stamp() return (vim.uv or vim.loop).hrtime()/1e6 end
    local function median(v) table.sort(v);return v[math.ceil(#v/2)] end
    for _,size in ipairs({150,450,900}) do
        local buf=api.nvim_create_buf(false,true)
        local source={'local value=0'}
        for i=1,size do
            source[#source+1]='value='..i
            source[#source+1]='local observation_'..i..'=value'
        end
        api.nvim_buf_set_lines(buf,0,-1,false,source);vim.bo[buf].filetype='lua'
        local parser=assert(vim.treesitter.get_parser(buf,'lua'))
        local root=assert(parser:parse()[1]):root();assert(not root:has_error())
        local raw=collector.select(collector.discover(buf,root,adapter,{}),{})
        local f=facts.build(root,reader(buf))
        local construction,query,projection={},{},{}
        for trial=1,5 do
            collectgarbage('collect')
            local start=stamp();local s=states.new(f,raw);construction[#construction+1]=stamp()-start
            assert(s:lookup('value',f.root,{#source,100}).text==tostring(size))
            start=stamp()
            for _=1,200 do assert(s:lookup('value',f.root,{#source,100}).text==tostring(size)) end
            query[#query+1]=stamp()-start
            start=stamp();for _=1,5 do s:project(raw) end;projection[#projection+1]=stamp()-start
        end
        print('B02 BENCH '..vim.json.encode({writes=size,records=#raw,trials=5,
            construction_median_ms=median(construction),lookup_200_median_ms=median(query),
            project_5_median_ms=median(projection),construction_samples_ms=construction,
            lookup_samples_ms=query,projection_samples_ms=projection}))
        api.nvim_buf_delete(buf,{force=true})
    end
end
local ok,err=xpcall(run,debug.traceback)
if not ok then io.stderr:write(tostring(err)..'\n');vim.cmd('cquit 1') else vim.cmd('qa!') end
