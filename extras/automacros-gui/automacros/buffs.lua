-- Stack checks for persistent effects, not instant heals or damage spells.
local mq=require('mq')
local M={}
local function read(e) return mq.parse('${'..e..'}') end
local function num(e) return tonumber(read(e)) or 0 end
local function present(s) return type(s)=='string' and s~='' and s~='NULL' end
local function prefix(spell) return 'Spell['..spell..']' end

-- Unified cleric buffs are short-lived wrappers: the actual long-duration
-- effects occupy different buff slots. Checking just the wrapper can report
-- TRUE even when Assurance prevents Surety from landing.
local function effects(spell)
    local p=prefix(spell)
    local out,seen={},{}
    local function add(name)
        if present(name) and not seen[name] and name~=spell and read(prefix(name)..'.Beneficial')=='TRUE' and
            num(prefix(name)..'.Duration.TotalSeconds')>0 then
            seen[name]=true;out[#out+1]=name
        end
    end
    add(read(p..'.Trigger.Name'))
    local count=num(p..'.NumEffects')
    for i=1,math.min(40,count) do
        local spa=num(p..'.Attrib['..i..']')
        if spa==374 or spa==470 then add(read(p..'.Trigger['..i..'].Name')) end
    end
    if #out==0 then out[1]=spell end
    return out
end

-- A present exact component is already satisfied. At least one other
-- component must be missing, and no missing component may be blocked.
-- For remote recipients the selected target's buff cache must be populated.
function M.needed(spell,id)
    if not present(spell) or not id or id<=0 then return false end
    local self=id==num('Me.ID')
    if not self and (num('Target.ID')~=id or read('Target.BuffsPopulated')~='TRUE') then return false end
    local missing=false
    for _,effect in ipairs(effects(spell)) do
        local active=self and (num('Me.Buff[='..effect..'].ID')>0 or num('Me.Song[='..effect..'].ID')>0) or
            not self and (num('Target.Buff[='..effect..'].ID')>0 or num('Target.Buff[='..effect..'].SpellID')>0)
        if not active then
            local stacks=read(prefix(effect)..(self and '.Stacks' or '.StacksTarget'))
            if stacks~='TRUE' then return false,effect..' stacks='..tostring(stacks) end
            missing=true
        end
    end
    return missing
end

-- Song refreshes are intentionally early; two ticks permits refreshing the
-- existing near-expiry effect while still rejecting stronger conflicting buffs.
function M.songAllowed(spell)
    if not present(spell) then return false end
    local p=prefix(spell)
    if read(p..'.Beneficial')~='TRUE' or num(p..'.Duration.TotalSeconds')<=0 then return true end
    -- FindAffectSlot may reject the currently active identical song even
    -- with a duration argument. An exact-rank song already on us is safe
    -- to refresh inside the same two-tick window, not a stronger rank.
    local remaining=num('Me.BuffDuration[='..spell..'].Raw')
    if remaining>0 and remaining<=12000 then return true end
    return read(p..'.Stacks[2]')~='FALSE'
end

function M.selfStacks(spell)
    if not present(spell) then return true end
    if read(prefix(spell)..'.Stacks')=='FALSE' then return false end
    for _,effect in ipairs(effects(spell)) do
        if read(prefix(effect)..'.Stacks')=='FALSE' then return false end
    end
    return true
end
function M.aaAllowed(id)
    local spell=read('Me.AltAbility['..id..'].Spell.Name')
    -- Instant healing, utility and offensive AAs are not buff refreshes.
    if not present(spell) or read(prefix(spell)..'.Beneficial')~='TRUE' then return true end
    if num(prefix(spell)..'.Duration.TotalSeconds')<=0 then
        local payload=effects(spell)
        if #payload==1 and payload[1]==spell then return true end
    end
    return M.selfStacks(spell)
end

function M.targetBlocked(spell)
    if not present(spell) or num('Target.ID')<=0 then return false end
    if num('Target.ID')==num('Me.ID') then return not M.selfStacks(spell) end
    if read('Target.BuffsPopulated')~='TRUE' then return false end
    for _,effect in ipairs(effects(spell)) do
        if read(prefix(effect)..'.StacksTarget')=='FALSE' then return true end
    end
    return false
end

local function failureKey(spell,id) return tostring(spell)..':'..tostring(id) end
function M.logDecision(r,spell,id,reason)
    r.buffBlocked=r.buffBlocked or {}
    local key=failureKey(spell,id)
    if reason and r.buffBlocked[key]~=reason then
        r:log('Buff skipped spell='..spell..' target='..id..' component='..reason)
    end
    r.buffBlocked[key]=reason
end
function M.canRetry(r,spell,id)
    return present(spell) and id and id>0 and mq.gettime()>=((r.buffRetry or {})[failureKey(spell,id)] or 0)
end
function M.takeHold(r,spell,id)
    r.buffRetry=r.buffRetry or {}
    r.buffRetry[failureKey(spell,id)]=mq.gettime()+60000
    r:log('Buff take-hold backoff spell='..spell..' target='..id..' retry_ms=60000')
end
return M
