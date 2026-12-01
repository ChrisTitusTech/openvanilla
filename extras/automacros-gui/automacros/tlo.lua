-- Typed access to MacroQuest data. Game values are read through mq.TLO, which
-- returns native numbers, booleans and strings (nil when unavailable) without
-- building or parsing "${...}" text.
--
-- mq.TLO itself yields nil for a top-level object whose plugin is not loaded
-- (Stick, MoveTo, AdvPath, Cast, Nav, ...), so M.TLO substitutes an object
-- whose members are all unavailable instead of raising an error.
local mq = require('mq')
local M = {}

local missing = setmetatable({}, {
    __index = function(self) return self end,
    __call = function(self, ...) if select('#', ...) > 0 then return self end end,
})
-- Built-in objects exist for the life of the client and are lazy, so they are
-- looked up once. Plugin objects can disappear and are resolved on each use.
local builtin = {}
for name in ([[Me Target Group Spawn Spell Window Zone Cursor FindItem FindItemCount SpawnCount NearestSpawn
    Raid Mercenary Pet Corpse Task Skill Alert Plugin Macro EverQuest Time Ini If Select Bool]]):gmatch('%S+') do
    builtin[name] = true
end
M.TLO = setmetatable({}, {
    __index = function(self, name)
        local object = mq.TLO[name]
        if object == nil then return missing end
        if builtin[name] then rawset(self, name, object) end
        return object
    end,
})

-- Window.Child yields the integer 0 instead of a window when the child does
-- not exist, and members of a non-window raise an error. Return a window that
-- can be chained safely in either case.
function M.window(object)
    if object == nil or object.Open == nil then return missing end
    return object
end

-- Numeric value with the legacy macro conventions: unavailable data and FALSE
-- are 0, TRUE is 1.
function M.num(v)
    if v == nil then return 0 end
    local kind = type(v)
    if kind == 'number' then return v end
    if kind == 'boolean' then return v and 1 or 0 end
    local n = tonumber(v)
    if n then return n end
    if kind == 'string' and v:lower() == 'true' then return 1 end
    return 0
end
local num = M.num

-- Truth of a value used as a condition: any non-zero number or TRUE.
function M.on(v)
    if v == nil or v == false then return false end
    if v == true then return true end
    return num(v) ~= 0
end

-- Plain numeric value (0 when unavailable or not a number) and a strict TRUE
-- test, for native routines.
function M.number(v) return tonumber(v) or 0 end
function M.yes(v) return v == true end

-- Text exactly as MacroQuest prints the value.
function M.str(v)
    if v == nil then return 'NULL' end
    local kind = type(v)
    if kind == 'string' then return v end
    if kind == 'boolean' then return v and 'TRUE' or 'FALSE' end
    if kind == 'number' then
        if v == math.floor(v) and v > -1e15 and v < 1e15 then return string.format('%d', v) end
        return string.format('%.2f', v)
    end
    return tostring(v)
end

-- Text of a script variable (numbers keep Lua's formatting).
function M.text(v)
    if v == nil then return 'NULL' end
    if type(v) == 'boolean' then return v and 'TRUE' or 'FALSE' end
    return tostring(v)
end

-- Case-insensitive string comparison and search, as the string type's
-- Equal and Find members behave.
function M.eqi(a, b) return a:lower() == b:lower() end
function M.findi(text, needle) return text:lower():find(needle:lower(), 1, true) or 0 end

return M
