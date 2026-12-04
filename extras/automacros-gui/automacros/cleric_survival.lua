-- Self-preservation without retargeting or interrupting an existing heal.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO,num,on,read=tlo.TLO,tlo.number,tlo.on,tlo.str
local Cast=require('automacros.cast')
local Buffs=require('automacros.buffs')
local M={}

local function available()
    return num(TLO.Me.ID())>0 and num(TLO.Me.PctHPs())>0 and
        not on(TLO.Me.Hovering()) and not on(TLO.Me.Zoning()) and
        not on(TLO.Me.Invis()) and not on(TLO.Me.Stunned()) and
        on(TLO.Me.Standing()) and not Cast.busy()
end

-- Readiness alone does not prove an activation succeeded. Share pacing across
-- critical, support, mana and legacy aggro paths so a rejected AA cannot loop.
function M.activate(r,id,reason)
    if not available() then return false end
    local now=mq.gettime()
    r.clericSurvivalRetry=r.clericSurvivalRetry or {}
    if now<(r.clericSurvivalNext or 0) or now<(r.clericSurvivalRetry[id] or 0) or
       not on(TLO.Me.AltAbilityReady(id)()) then return false end
    local spell=read(TLO.Me.AltAbility(id).Spell.Name())
    local castTime=tonumber(TLO.Me.AltAbility(id).Spell.CastTime.Raw())
    if spell=='NULL' or castTime~=0 or not Buffs.aaAllowed(id) then return false end
    r.clericSurvivalRetry[id]=now+15000
    local result=Cast.aa(r,id)
    local confirmed=result=='CAST_SUCCESS' and not on(TLO.Me.AltAbilityReady(id)())
    now=mq.gettime()
    r.clericSurvivalRetry[id]=now+(confirmed and 3000 or 15000)
    -- Even an unconfirmed request gets only one attempt this pulse.
    -- Direct healing is still allowed when this function returns false.
    r.clericSurvivalNext=now+1500
    r:log('Cleric survival reason='..reason..' ability='..id..' spell='..spell..
        ' result='..tostring(result)..' confirmed='..tostring(confirmed))
    return confirmed
end

local function combat()
    return read(TLO.Me.CombatState())=='COMBAT' or num(TLO.Me.XTarget(1).ID())>0
end

-- High hate is not proof of incoming melee. Require a nearby NPC with the
-- cleric as its reported target before spending a melee-only veteran defense.
function M.meleePressure()
    local me=num(TLO.Me.ID())
    for i=1,math.min(40,math.max(num(TLO.Me.XTargetSlots()),num(TLO.Me.XTarget()))) do
        local id=num(TLO.Me.XTarget(i).ID())
        if id>0 and read(TLO.Spawn('id '..id).Type())=='NPC' and
           num(TLO.Spawn('id '..id).TargetOfTarget.ID())==me then
            local distance=tonumber(TLO.Spawn('id '..id).Distance())
            if distance and distance<=30 then return true end
        end
    end
    return false
end

local function highAggro()
    if num(TLO.Me.PctAggro())>90 then return true end
    for i=1,math.min(40,math.max(num(TLO.Me.XTargetSlots()),num(TLO.Me.XTarget()))) do
        if num(TLO.Me.XTarget(i).ID())>0 and num(TLO.Me.XTarget(i).PctAggro())>90 then return true end
    end
    return false
end

function M.critical(r)
    if not available() or not combat() or num(TLO.Me.PctHPs())>45 then return false end
    if M.activate(r,396,'critical-self-heal') then return true end
    if M.activate(r,798,'critical-self-heal-and-mana') then return true end
    local pressure=M.meleePressure()
    if num(TLO.Me.PctHPs())<=30 and pressure and M.activate(r,2000,'critical-melee-absorb') then return true end
    if pressure and M.activate(r,392,'critical-melee-procs') then return true end
    if (pressure or highAggro()) and num(TLO.Me.PctMana())>=8 then
        return M.activate(r,464,'critical-aggro-escape')
    end
    return false
end

-- Optional recovery may not postpone a critical group member's direct heal.
function M.support(r)
    if not available() or not combat() then return false end
    local hp=num(TLO.Me.PctHPs())
    if hp<=45 then return false end
    local tank=num(r:get({},'tankid'))
    local threshold=tonumber(r:get({},'healpoint')) or 80
    if tank>0 and tank~=num(TLO.Me.ID()) and num(TLO.Spawn('id '..tank).PctHPs())<=threshold then return false end
    local hurt=hp<=75 and 1 or 0
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local memberHp=num(TLO.Group.Member(i).PctHPs())
        if num(TLO.Group.Member(i).ID())~=num(TLO.Me.ID()) and memberHp>0 then
            if memberHp<=45 then return false end
            if memberHp<=75 then hurt=hurt+1 end
        end
    end
    if hp<=70 and M.meleePressure() and M.activate(r,392,'self-melee-procs') then return true end
    if hp<=70 or hurt>=2 then
        for _,aa in ipairs({{38,'sustained-group-recovery'},{1470,'sustained-healing-defense'},
                            {255,'sustained-healing-ward'}}) do
            if M.activate(r,aa[1],aa[2]) then return true end
        end
    end
    return false
end
return M
