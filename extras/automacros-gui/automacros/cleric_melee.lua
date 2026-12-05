-- Supplemental cleric DPS. Healing owns every retarget and cast; this module
-- resumes only after a quiet healing pass, without changing gear or using Vow.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO,num,yes,read=tlo.TLO,tlo.number,tlo.yes,tlo.str
local Coord=require('automacros.coordination')
local Tank=require('automacros.tank')
local Buffs=require('automacros.buffs')
local Cast=require('automacros.cast')
local M={}
local behind
local function cmd(r,line) r:command({},line) end
function M.stop(r)
    local s=r.clericMelee
    if not s then return end
    -- Clear ownership before commands to make the command hook nonrecursive.
    local attack,stick=s.attack,s.stick
    s.attack=nil;s.stick=nil;s.id=nil
    if attack then cmd(r,'/squelch /attack off') end
    if stick then cmd(r,'/stick off') end
end
function M.shutdown(r)
    M.stop(r)
    local s=r.clericMelee
    if s and s.pluginWasEnabled and yes(TLO.Plugin('MQ2Melee').IsLoaded()) and not yes(TLO.Melee.Enable()) then
        cmd(r,'/melee on')
    end
    if s then s.pluginWasEnabled=nil end
end
local function configure(r)
    if r:get({},'UseMelee')~=1 then M.shutdown(r);return end
    local s=r.clericMelee or {};r.clericMelee=s
    if yes(TLO.Plugin('MQ2Melee').IsLoaded()) then
        if s.pluginWasEnabled==nil then s.pluginWasEnabled=yes(TLO.Melee.Enable()) end
        if yes(TLO.Melee.Enable()) and mq.gettime()>=(s.pluginAt or 0) then
            cmd(r,'/melee off');s.pluginAt=mq.gettime()+1000
        end
    end
end
-- Me.XTarget() counts occupied friendly and manual slots too. Combat
-- gates must inspect slot roles/spawns rather than the occupied-slot count.
function M.inCombat()
    if yes(TLO.Me.Combat()) or read(TLO.Me.CombatState())=='COMBAT' then return true end
    local party
    for i=1,math.min(40,math.max(1,num(TLO.Me.XTargetSlots()),num(TLO.Me.XTarget()))) do
        local slot=TLO.Me.XTarget(i)
        local id=num(slot.ID())
        if id>0 then
            local e=TLO.Spawn('id '..id)
            local kind=read(e.Type())
            -- Unresolved auto-haters also block downtime actions. Do not
            -- impose the melee selection's range limit on combat detection.
            if read(slot.TargetType())=='Auto Hater' and
                kind~='PC' and kind~='Corpse' and read(e.Dead())~='TRUE' then return true end
            if kind=='NPC' and read(e.Dead())~='TRUE' and yes(e.Aggressive()) then
                -- A manually pinned NPC is combat only when it is attacking
                -- this party. Resolve the roster lazily, without a range cap.
                if not party then
                    party={[num(TLO.Me.ID())]=true}
                    for j=1,math.min(5,num(TLO.Group.Members())) do
                        local member=TLO.Group.Member(j)
                        if not yes(member.OtherZone()) and not yes(member.Offline()) and num(member.PctHPs())>0 then
                            local memberId=num(member.ID())
                            if memberId>0 then party[memberId]=true end
                        end
                    end
                    party[0]=nil
                end
                if party[num(e.TargetOfTarget.ID())] then return true end
            end
        end
    end
    return false
end
function M.healthy(r)
    if r:get({},'UseMelee')~=1 or r.travel or num(TLO.Me.PctHPs())<95 or
        num(TLO.Me.PctMana())<35 or not Tank.protectionSafe(r) then return false end
    local tank=tonumber(r:get({},'tankid')) or 0
    if tank<=0 or tank==num(TLO.Me.ID()) or read(TLO.Spawn('id '..tank).Type())~='PC' or
        num(TLO.Spawn('id '..tank).PctHPs())<95 then return false end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i)
        if yes(e.Offline()) or yes(e.OtherZone()) or yes(e.Hovering()) or num(e.PctHPs())<90 then return false end
    end
    return true
end
local function inCamp(r,id)
    if r:get({},'ReturnToCamp')~=1 then return true end
    if r:get({},'AutoCampZone')~=num(TLO.Zone.ID()) then return false end
    local cy,cx,cz=r:get({},'AutoCampY'),r:get({},'AutoCampX'),r:get({},'AutoCampZ')
    if not (cy and cx and cz) then return false end
    local radius=r:get({},'AutoCampRadius') or 30
    for _,e in ipairs({TLO.Me,TLO.Spawn('id '..id)}) do
        local y,x,z=tonumber(e.Y()),tonumber(e.X()),tonumber(e.Z())
        if not (y and x and z) or (y-cy)^2+(x-cx)^2+(z-cz)^2>radius^2 then return false end
    end
    return true
end
local function candidate(r)
    if not M.healthy(r) or yes(TLO.Me.Invis()) or yes(TLO.Me.Hovering()) or
        yes(TLO.Me.Zoning()) or yes(TLO.Me.Feigning()) or yes(TLO.Me.Stunned()) or
        not yes(TLO.Me.Standing()) or yes(TLO.Navigation.Active()) or yes(TLO.MoveTo.Moving()) or
        yes(TLO.AdvPath.Following()) then return end
    local s=r.clericMelee
    if yes(TLO.Me.Moving()) and not (s and s.stick) then return end
    if (yes(TLO.Stick.Active()) or read(TLO.Stick.Status())=='ON') and not (s and s.stick) then return end
    local list,seen=Coord.encounterTargets()
    if #list==0 or #list>2 then return end
    -- A named or uncontrolled add makes this a healing-only encounter.
    local tank=tonumber(r:get({},'tankid')) or 0
    for _,m in ipairs(list) do
        local e=TLO.Spawn('id '..m.id)
        if yes(e.Named()) or num(e.TargetOfTarget.ID())~=tank then return end
    end
    local id=Coord.remote(r)
    if id==nil then
        id=num(TLO.Me.GroupAssistTarget.ID())
        if id<=0 then
            local chosen=Coord.choose(list,r.clericMelee and r.clericMelee.id,r)
            id=chosen and chosen.id or 0
        end
    end
    if not seen[id] then return end
    local e=TLO.Spawn('id '..id)
    local distance=tonumber(e.Distance3D())
    local hp=num(e.PctHPs())
    if not distance or distance>35 or hp<=0 or hp>(r:get({},'AutoAssistAt') or 98) or
        not yes(e.LineOfSight()) or not yes(e.Targetable()) or
        not inCamp(r,id) or num(TLO.Me.PctAggro())>=50 then return end
    return id
end
function M.guard(r)
    configure(r)
    if r:get({},'UseMelee')==1 and M.inCombat() and yes(TLO.Me.Sitting()) and
        not yes(TLO.Me.Invis()) and not yes(TLO.Me.Hovering()) and not yes(TLO.Me.Zoning()) then
        local s=r.clericMelee or {};r.clericMelee=s
        local now=mq.gettime()
        if now>=(s.standAt or 0) then
            r:set({},'enablesit',0);cmd(r,'/stand');s.standAt=now+1000
        end
    end
    local s=r.clericMelee
    if not s or not (s.attack or s.stick) then return end
    local id=candidate(r)
    if not id or id~=s.id or num(TLO.Target.ID())~=id or Cast.busy() then M.stop(r);return end
    if s.attack and (not behind(id) or num(TLO.Target.MaxRangeTo())<=0 or
        num(TLO.Spawn('id '..id).Distance3D())>num(TLO.Target.MaxRangeTo())*0.85) then M.stop(r) end
end
function M.beforeCommand(r,line)
    local s=r.clericMelee
    if not s or not (s.attack or s.stick) then return end
    local action=line:gsub('^/squelch%s+','')
    if action:match('^/target%s') or action=='/target' or action:match('^/assist%s') or action=='/assist' or
        action:match('^/cast%s') or action:match('^/casting%s') or action:match('^/alt%s+act%s') then M.stop(r) end
end
behind=function(id)
    local heading=tonumber(TLO.Spawn('id '..id).Heading.Degrees())
    local toward=tonumber(TLO.Spawn('id '..id).HeadingTo.Degrees())
    if not heading or not toward then return false end
    -- HeadingTo points from us to the mob. Matching its facing puts us
    -- behind it; restrict attacks to a rear 120-degree arc.
    return math.abs((toward-heading+180)%360-180)<=60
end
local function cast(r,spell)
    r.clericDPSCast=true
    local ok,result=pcall(r.call,r,'autocastmemorized',spell)
    r.clericDPSCast=nil
    if not ok then error(result,0) end
    return result
end
local function yaulp(r,s,now)
    if now<(s.yaulpAt or 0) then return false end
    local aa=TLO.Me.AltAbility(489)
    local spell=read(aa.Spell.Name())
    if num(aa.ID())>0 and spell and spell~='NULL' then
        if num(TLO.Me.Buff(spell).ID())>0 or num(TLO.Me.Song(spell).ID())>0 then return false end
        if yes(TLO.Me.AltAbilityReady(489)()) and Buffs.selfStacks(spell) then
            s.yaulpAt=now+5000;M.stop(r);r.clericDPSCast=true
            local ok,result=pcall(Cast.aa,r,489);r.clericDPSCast=nil
            if not ok then error(result,0) end
            return true
        end
        return false
    end
    spell=r:get({},'yaulpspell')
    if spell and spell~='NULL' and num(TLO.Me.Buff(spell).ID())==0 and
        num(TLO.Me.Song(spell).ID())==0 and num(TLO.Me.Gem(spell)())>0 and
        yes(TLO.Me.SpellReady(spell)()) and Buffs.selfStacks(spell) then
        s.yaulpAt=now+5000;cast(r,spell);return true
    end
    return false
end
function M.tick(r)
    configure(r)
    local id=candidate(r)
    if not id or Cast.busy() then M.stop(r);return end
    local s=r.clericMelee or {};r.clericMelee=s
    local now=mq.gettime()
    if num(TLO.Me.Mount.ID())>0 then
        M.stop(r)
        if now>=(s.dismountAt or 0) then cmd(r,'/dismount');s.dismountAt=now+1000 end
        return
    end
    if num(TLO.Target.ID())~=id then
        M.stop(r)
        if now>=(s.targetAt or 0) then cmd(r,'/squelch /target id '..id);s.targetAt=now+500 end
        return -- require client confirmation before movement or attacking
    end
    local weapon=num(TLO.Me.Inventory('primary').Damage())
    if weapon<=0 then M.stop(r);return end
    s.id=id
    if yes(TLO.Me.Combat()) then s.attack=true end
    local range=num(TLO.Target.MaxRangeTo())
    local distance=num(TLO.Spawn('id '..id).Distance3D())
    if range<=0 then M.stop(r);return end
    if not behind(id) or distance>range*0.85 then
        if s.attack then cmd(r,'/squelch /attack off');s.attack=nil end
        if yes(TLO.Plugin('MQ2MoveUtils').IsLoaded()) and not s.stick and now>=(s.stickAt or 0) then
            cmd(r,'/stick '..math.min(25,range*0.8)..' behind moveback loose')
            s.stick=true;s.stickAt=now+1000
        end
        return
    end
    -- Stop behind-position movement before any cast. Resume only on a
    -- subsequent healthy pass if the target moves out of position.
    if s.stick then cmd(r,'/stick off');s.stick=nil end
    if yes(TLO.Me.Moving()) then return end
    -- Stick-off is a request, not confirmation that the client has stopped.
    -- Start Yaulp only on a stationary pass, just like damage spells.
    if yaulp(r,s,now) then return end
    if now>=(s.faceAt or 0) then
        cmd(r,'/face fast id '..id);s.faceAt=now+1000
    end
    if not yes(TLO.Me.Combat()) and now>=(s.attackAt or 0) then
        cmd(r,'/squelch /attack on');s.attack=true;s.attackAt=now+500
    end
    if now<(s.damageAt or 0) or num(TLO.Me.PctMana())<math.max(50,r:get({},'Manatonuke') or 40) then return end
    for _,key in ipairs({'nukeheal1','nukeheal2','stunnuke'}) do
        local spell=r:get({},key)
        if spell and spell~='NULL' and num(TLO.Me.Gem(spell)())>0 and yes(TLO.Me.SpellReady(spell)()) and
            read(TLO.Spell(spell).TargetType())=='Single' and num(TLO.Me.CurrentMana())>num(TLO.Spell(spell).Mana()) then
            s.damageAt=now+3000;cast(r,spell);return
        end
    end
end
return M
