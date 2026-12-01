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
function M.remaining() return num(TLO.Me.CastTimeLeft()) end
function M.stop(r) r:command({},'/stopcast') end

-- Cast a memorized, ready spell on the current target and wait for it.
function M.cast(r,spell)
    local c=state(r)
    local gem=num(TLO.Me.Gem(spell)())
    if gem<=0 or TLO.Me.SpellReady(spell)()~=true then return 'CAST_NOTREADY' end
    if M.busy() then return 'CAST_DISTRACTED' end
    mq.doevents()
    c.spell=spell;c.outcome=nil
    r:command({},'/cast '..gem)
    -- The cast has started once the client is casting, or, for an instant
    -- spell, once its gem is no longer ready.
    local started=false
    local deadline=mq.gettime()+1500
    while mq.gettime()<deadline do
        mq.doevents()
        if c.outcome then break end
        if M.busy() or TLO.Me.SpellReady(spell)()~=true then started=true;break end
        mq.delay(20)
    end
    if not started then
        local outcome=c.outcome or 'CAST_NOTREADY'
        c.spell=nil
        return outcome
    end
    r:waitCast(num(TLO.Spell(spell).MyCastTime.Raw())+5000)
    -- Fizzle, interrupt and take-hold messages arrive as the cast ends.
    mq.delay(50);mq.doevents()
    local outcome=c.outcome
    c.spell=nil
    if M.busy() then return 'CAST_UNKNOWN' end
    return outcome or 'CAST_SUCCESS'
end
return M
