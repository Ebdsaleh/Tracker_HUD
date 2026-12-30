-- Immutable occurrence/history indices for a single Lua source snapshot.
-- They preserve exact source positions and ambiguity; never simulate a path.
local position = require('tracker_hud.adapters.lua.source_facts')
local M = {}
local function same(a,b) return a and b and a[1]==b[1] and a[2]==b[2] end
local function raw_range(m)
    if type(m.line)~='number' or type(m.source_start_column)~='number'
        or type(m.source_end_line)~='number' or type(m.source_end_column)~='number' then return nil end
    return {first={m.line,m.source_start_column},last={m.source_end_line,m.source_end_column}}
end
function M.observations(observations)
    local buckets = {}
    for _, o in ipairs(observations) do
        if type(o.name)=='string' and o.range and o.statement then
            local prefix=o.role..'\0'..o.name..'\0'
            local seen={}
            for _,r in ipairs({o.range,o.statement,{first=o.range.first,last=o.statement.last}}) do
                local key=prefix..position.key(r)
                if not seen[key] then
                    local bucket=buckets[key] or {};buckets[key]=bucket
                    bucket[#bucket+1]=o;seen[key]=true
                end
            end
        end
    end
    return function(m)
        return buckets[tostring(m.kind)..'\0'..tostring(m.name)..'\0'..position.key(raw_range(m))] or {}
    end
end
function M.events(events, identity)
    local buckets,captured={},{}
    for _,event in ipairs(events) do
        if event.target and event.target.kind=='identifier' and event.statement then
            local id,declaration=identity(event.target.name,event.scope,event.position)
            if id then
                local functions=buckets[id] or {};buckets[id]=functions
                local bucket=functions[event.scope.fn] or {};functions[event.scope.fn]=bucket
                bucket[#bucket+1]=event
                if declaration and declaration.scope.fn~=event.scope.fn then captured[id]=true end
            end
        end
    end
    for _,functions in pairs(buckets) do
        for _,bucket in pairs(functions) do
            table.sort(bucket,function(a,b) return position.before(a.statement.last,b.statement.last) end)
        end
    end
    return {
        captured=captured,
        latest=function(id,fn,at)
            local bucket=buckets[id] and buckets[id][fn]
            if not bucket then return nil,false end
            local low,high=1,#bucket
            while low<=high do
                local mid=math.floor((low+high)/2)
                if position.at_or_before(bucket[mid].statement.last,at) then low=mid+1 else high=mid-1 end
            end
            if high==0 then return nil,false end
            local event=bucket[high]
            local previous=bucket[high-1]
            return event, previous~=nil and previous~=event and same(previous.statement.last,event.statement.last)
        end,
    }
end
return M
