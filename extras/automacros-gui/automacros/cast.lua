-- Spell casting through the game's own /cast, without the MQ2Cast plugin.
-- The outcome is taken from the client's messages for the cast; a cast that
-- finishes without one succeeded.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local num=tlo.number
local M={}

local outcomes={
    {'CAST_FIZZLE','Your #*#spell fizzles#*#'},
    {'CAST_INTERRUPTED','Your #*#spell is interrupted#*#'},
    {'CAST_INTERRUPTED','Your casting has been interrupted#*#'},
    {'CAST_TAKEHOLD','Your #*#spell did not take hold#*#'},
    {'CAST_TAKEHOLD','Your spell would not have taken hold#*#'},
    {'CAST_RESIST','Your target resisted the #*#'},
    {'CAST_OUTOFRANGE','Your target is out of range#*#'},
    {'CAST_CANNOTSEE','You cannot see your target#*#'},
    {'CAST_OUTOFMANA','Insufficient Mana to cast this spell#*#'},
    {'CAST_NOTARGET','You must first select a target for this spell#*#'},
    {'CAST_NOTREADY','Spell recast time not yet met#*#'},
    {'CAST_NOTREADY','You haven\'t recovered yet#*#'},
    {'CAST_STUNNED','You can\'t cast spells while stunned#*#'},
    {'CAST_STANDING','You must be standing to cast a spell#*#'},
}
local function state(r)
    if not r.casting then
        r.casting={}
        for i,o in ipairs(outcomes) do
            local result=o[1]
            assert(mq.event('autolua_cast_'..i,o[2],function()
                -- Keep the first outcome of the cast in progress.
                if r.casting.spell and not r.casting.outcome then r.casting.outcome=result end
            end),'Unable to register cast event')
        end
    end
    return r.casting
end

-- A spell is being cast or its casting bar is still up.
function M.busy()
    return num(TLO.Me.Casting.ID())>0 or TLO.Window('CastingWindow').Open()==true
end
-- Milliseconds until the current cast completes.
function M.remaining()
    local ms=num(TLO.Me.CastTimeLeft())
    -- The native unsigned countdown can wrap when the cast has just ended.
    if ms>=2147483648 then ms=ms-4294967296 end
    return math.max(0,ms)
end
function M.stop(r) r:command({},'/stopcast') end

-- Spell gems and protective AAs share completion and client-error handling.
local function performCast(r,spell,command,ready)
    local c=state(r)
    if M.busy() then return 'CAST_DISTRACTED' end
    mq.doevents()
    c.spell=spell;c.outcome=nil
    r:command({},command)
    -- The cast has started once the client is casting, or, for an instant
    -- spell, once its gem is no longer ready.
    local started=false
    local deadline=mq.gettime()+1500
    while mq.gettime()<deadline do
        mq.doevents()
        r:pumpCombatControls()
        if c.outcome then break end
        if M.busy() or not ready() then started=true;break end
        mq.delay(20)
    end
    if not started then
        local outcome=c.outcome or 'CAST_NOTREADY'
        c.spell=nil
        return outcome
    end
    local waitResult=r:waitCast(num(TLO.Spell(spell).MyCastTime.Raw())+5000)
    -- Fizzle, interrupt and take-hold messages arrive as the cast ends.
    mq.delay(50);mq.doevents()
    local outcome=c.outcome
    c.spell=nil
    if waitResult=='CAST_INTERRUPTED' then return 'CAST_INTERRUPTED' end
    if M.busy() then return 'CAST_UNKNOWN' end
    return outcome or 'CAST_SUCCESS'
end
-- Pause the existing route while a cleric casts, then resume it.
local function perform(r,spell,command,ready)
    local paused=tlo.str(TLO.Me.Class.ShortName())=='CLR'
        and tlo.yes(TLO.AdvPath.Following()) and not tlo.yes(TLO.AdvPath.Paused())
        and not M.busy()
    if paused then
        r:command({},'/afollow pause')
        r:wait(1000,function() return not tlo.yes(TLO.Me.Moving()) end)
    end
    local ok,result=pcall(performCast,r,spell,command,ready)
    if paused and tlo.yes(TLO.AdvPath.Following()) and tlo.yes(TLO.AdvPath.Paused()) then
        r:command({},'/afollow unpause')
    end
    if not ok then error(result,0) end
    return result
end
-- Cast a memorized, ready spell on the current target and wait for it.
function M.cast(r,spell)
    local gem=num(TLO.Me.Gem(spell)())
    if gem<=0 or TLO.Me.SpellReady(spell)()~=true then return 'CAST_NOTREADY' end
    return perform(r,spell,'/cast '..gem,function() return TLO.Me.SpellReady(spell)()==true end)
end
function M.aa(r,id)
    local spell=tlo.str(TLO.Me.AltAbility(id).Spell.Name())
    if spell=='NULL' or TLO.Me.AltAbilityReady(id)()~=true then return 'CAST_NOTREADY' end
    return perform(r,spell,'/squelch /alt act '..id,function() return TLO.Me.AltAbilityReady(id)()==true end)
end
return M
