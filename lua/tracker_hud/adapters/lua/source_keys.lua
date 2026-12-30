-- Canonical, source-only Lua table keys. Never load or execute source text.
-- Unsupported numeric spellings/escapes remain unknown rather than being
-- compared with host floating-point rounding. Strings are byte sequences.
local M = {}
local escapes = {a='\a', b='\b', f='\f', n='\n', r='\r', t='\t', v='\v',
    ['\\']='\\', ['"']='"', ["'"]="'"}
local function decode_string(text)
    local equals = text:match('^%[(=*)%[')
    if equals then
        local opening, closing = '[' .. equals .. '[', ']' .. equals .. ']'
        if text:sub(-#closing) ~= closing then return nil end
        local body = text:sub(#opening + 1, -#closing - 1)
        body = body:gsub('\r\n', '\n'):gsub('\n\r', '\n'):gsub('\r', '\n')
        return body:sub(1, 1) == '\n' and body:sub(2) or body
    end
    local quote = text:sub(1, 1)
    if (quote ~= '"' and quote ~= "'") or text:sub(-1) ~= quote then return nil end
    local out, i, last = {}, 2, #text - 1
    while i <= last do
        local ch = text:sub(i, i)
        if ch ~= '\\' then
            if ch == quote or ch == '\n' or ch == '\r' then return nil end
            out[#out + 1] = ch; i = i + 1
        else
            i = i + 1; ch = text:sub(i, i)
            if escapes[ch] then out[#out + 1] = escapes[ch]; i = i + 1
            elseif ch == '\n' or ch == '\r' then
                local next_ch = text:sub(i + 1, i + 1)
                if (ch == '\n' and next_ch == '\r') or (ch == '\r' and next_ch == '\n') then i = i + 1 end
                out[#out + 1] = '\n'; i = i + 1
            elseif ch == 'z' then
                i = i + 1
                while i <= last and text:sub(i, i):match('%s') do i = i + 1 end
            elseif ch == 'x' then
                local digits = text:sub(i + 1, i + 2)
                if #digits ~= 2 or not digits:match('^%x%x$') or i + 2 > last then return nil end
                out[#out + 1] = string.char(tonumber(digits, 16)); i = i + 3
            elseif ch:match('%d') then
                local digits = text:sub(i, math.min(i + 2, last)):match('^%d+')
                local number = tonumber(digits)
                if number > 255 then return nil end
                out[#out + 1] = string.char(number); i = i + #digits
            else return nil end -- Unicode/unknown escapes deliberately unproved.
        end
    end
    return table.concat(out)
end
local function integer_key(text)
    local negative, digits = text:match('^%s*(%-?)%s*(%d+)%s*$')
    if not digits then negative, digits = text:match('^%s*(%-?)%s*(%d+)%.0+%s*$') end
    if not digits then return nil end
    digits = digits:gsub('^0+', ''); if digits == '' then digits = '0' end
    -- Exactly representable in both supported Lua integer and double profiles.
    local limit = '9007199254740991'
    if #digits > #limit or (#digits == #limit and digits > limit) then return nil end
    return 'n:' .. (negative == '-' and digits ~= '0' and '-' or '') .. digits
end
function M.from_value(kind, text)
    if type(text) ~= 'string' then return nil end
    if kind == 'string' then
        local decoded = decode_string(text)
        return decoded and ('s:' .. decoded) or nil
    elseif kind == 'number' or kind == 'unary_expression' then return integer_key(text)
    elseif kind == 'true' or kind == 'false' or kind == 'boolean' then
        if text == 'true' or text == 'false' then return 'b:' .. text end
    end
end
function M.from_node(node, read_text, bare)
    if not node then return nil end
    local kind, text = node:type(), read_text(node)
    if bare and kind == 'identifier' then return 's:' .. text end
    return M.from_value(kind, text)
end
function M.in_open_tail(key, first)
    if not first or type(key) ~= 'string' then return false end
    local digits = key:match('^n:(%d+)$')
    if not digits then return false end
    local start = tostring(first)
    return #digits > #start or (#digits == #start and digits >= start)
end
return M
