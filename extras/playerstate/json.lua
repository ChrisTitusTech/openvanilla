-- Small encoder for the snapshot schema; no LuaRocks installation required.
local M = {null = {}}
local array_mt = {}
function M.array(t) return setmetatable(t or {}, array_mt) end
local function quote(s)
    return '"' .. s:gsub('[%z\1-\31\\"]', function(c)
        return string.format('\\u%04x', c:byte())
    end) .. '"'
end
function M.encode(value)
    if value == nil or value == M.null then return 'null' end
    local kind = type(value)
    if kind == 'string' then return quote(value) end
    if kind == 'boolean' then return tostring(value) end
    if kind == 'number' then
        assert(value == value and math.abs(value) ~= math.huge, 'non-finite JSON number')
        return tostring(value)
    end
    assert(kind == 'table', 'unsupported JSON value: ' .. kind)
    local parts = {}
    if getmetatable(value) == array_mt then
        for _, v in ipairs(value) do parts[#parts + 1] = M.encode(v) end
        return '[' .. table.concat(parts, ',') .. ']'
    end
    for k, v in pairs(value) do
        assert(type(k) == 'string', 'JSON object key must be a string')
        parts[#parts + 1] = quote(k) .. ':' .. M.encode(v)
    end
    table.sort(parts)
    return '{' .. table.concat(parts, ',') .. '}'
end
return M
