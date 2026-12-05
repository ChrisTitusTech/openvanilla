-- Supplemental cleric DPS. Healing owns every retarget and cast; this module
-- resumes only after a quiet healing pass, without changing gear or using Vow.
local mq=require('mq')
local tlo=require('automacros.tlo')
local Named=require('automacros.named')
local TLO,num,yes,read=tlo.TLO,tlo.number,tlo.yes,tlo.str
local Coord=require('automacros.coordination')
local Tank=require('automacros.tank')
local Buffs=require('automacros.buffs')
local Cast=require('automacros.cast')
local Catalog=require('automacros.ability_catalog')
local M={}
local behind
local function cmd(r,line) r:command({},line) end
function M.stop(r)
    local s=r.clericMelee
    if not s then return end
    -- Clear ownership before commands to make the command hook nonrecursive.
    local attack,stick=s.attack,s.stick
    s.attack=nil;s.stick=nil;s.id=nil;s.settleUntil=nil
    if attack then cmd(r,'/squelch /attack off') end
    if stick then cmd(r,'/stick off') end
end
local function stopMovement(r)
    local s=r.clericMelee
    if s and s.stick then
        s.stick=nil;s.settleUntil=mq.gettime()+500
        cmd(r,'/stick off')
    end
end
-- Verify the equipped item, not just weapon damage or a name substring.
-- Penance IDs are fixed spell outputs; other learned cleric hammer lines
-- are recognized through native create-item effects in the learned catalog.
function M.summonedHammer(r)
    local item=TLO.Me.Inventory('mainhand')
    local id=num(item.ID())
    local name=read(item.Name())
    if id<=0 or num(item.Damage())<=0 or not yes(item.NoRent()) or
        not name or not name:lower():find('hammer',1,true) then return false end
    if id==124361 or id==124362 or id==124363 then return true end
    -- Item names use "II/III" while spells use "Rk. II/III".
    -- Resolve these few live spellbook lookups before any idle inventory scan.
    local family=name:gsub('^Summoned: ',''):gsub(' III$',''):gsub(' II$','')
    local candidates={family..' Rk. III',family..' Rk. II',family}
    for _,spell in ipairs(candidates) do
        if num(TLO.Me.Book(spell)())>0 then
            for i=1,math.min(40,num(TLO.Spell(spell).NumEffects())) do
                if num(TLO.Spell(spell).Attrib(i)())==32 and num(TLO.Spell(spell).Base(i)())==id then return true end
            end
        end
    end
    for spell in pairs(r.catalogKnown and r.catalogKnown.book or {}) do
        if spell:lower():find('hammer',1,true) and num(TLO.Me.Book(spell)())>0 then
            for i=1,math.min(40,num(TLO.Spell(spell).NumEffects())) do
                if num(TLO.Spell(spell).Attrib(i)())==32 and num(TLO.Spell(spell).Base(i)())==id then return true end
            end
        end
    end
    return false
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
local function healthy(r,melee)
    if r:get({},'UseMelee')~=1 then return false,'disabled' end
    if not M.summonedHammer(r) then return false,'summoned-hammer-required' end
    if r.travel then return false,'travel' end
    if num(TLO.Me.PctHPs())<(melee and 90 or 95) then return false,'self-health' end
    if num(TLO.Me.PctMana())<35 then return false,'mana' end
    if not Tank.protectionSafe(r) then return false,'healing-pressure' end
    local tank=tonumber(r:get({},'tankid')) or 0
    if tank<=0 or tank==num(TLO.Me.ID()) or read(TLO.Spawn('id '..tank).Type())~='PC' then
        return false,'tank-unavailable'
    end
    local tankMinimum=math.max(85,(r:get({},'healpoint') or 80)+5)
    local groupMinimum=melee and math.max(85,(r:get({},'grouphealpoint') or 75)+5) or 90
    if num(TLO.Spawn('id '..tank).PctHPs())<tankMinimum then return false,'tank-health' end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i)
        local minimum=num(e.ID())==tank and tankMinimum or groupMinimum
        if yes(e.Offline()) or yes(e.OtherZone()) or yes(e.Hovering()) or num(e.PctHPs())<minimum then
            return false,'group-health-or-unavailable'
        end
    end
    return true
end
function M.healthy(r) return healthy(r,false) end
function M.meleeSafe(r) return healthy(r,true) end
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
function M.report(r,reason,id)
    if r:get({},'UseMelee')~=1 then return end
    local now=mq.gettime()
    local status=reason..' target='..tostring(id or num(TLO.Target.ID()))
    r.clericMeleeStatus=status
    r.clericMeleeReportAt=r.clericMeleeReportAt or {}
    if now>=(r.clericMeleeReportAt[reason] or 0) then
        r.clericMeleeReportAt[reason]=now+10000
        local tank=tonumber(r:get({},'tankid')) or 0
        r:log('Cleric melee '..status..' tank_hp='..num(TLO.Spawn('id '..tank).PctHPs())..
            ' self_hp='..num(TLO.Me.PctHPs())..' mana='..num(TLO.Me.PctMana())..
            ' aggro='..num(TLO.Me.PctAggro())..' xtargets='..num(TLO.Me.XTarget())..
            ' weapon_damage='..num(TLO.Me.Inventory('mainhand').Damage())..
            ' weapon='..tostring(read(TLO.Me.Inventory('mainhand').Name()))..
            ' attack='..tostring(yes(TLO.Me.Combat()))..
            ' moving='..tostring(yes(TLO.Me.Moving()))..
            ' stick_owned='..tostring(r.clericMelee and r.clericMelee.stick==true)..
            ' distance='..num(TLO.Spawn('id '..tostring(id or num(TLO.Target.ID()))).Distance3D())..
            ' melee_range='..num(TLO.Target.MaxRangeTo())..
            ' mob_heading='..read(TLO.Spawn('id '..tostring(id or num(TLO.Target.ID()))).Heading.Degrees())..
            ' heading_to='..read(TLO.Spawn('id '..tostring(id or num(TLO.Target.ID()))).HeadingTo.Degrees())..
            ' hott='..num(TLO.Me.TargetOfTarget.ID())..
            ' aggro_holder='..num(TLO.Target.AggroHolder.ID()))
    end
end
local function victim(id)
    if num(TLO.Target.ID())==id then
        local current=num(TLO.Me.TargetOfTarget.ID())
        if current>0 then return current end
        current=num(TLO.Target.AggroHolder.ID())
        if current>0 then return current end
    end
    return num(TLO.Spawn('id '..id).TargetOfTarget.ID())
end
local function killFocus(r,list)
    local id=Coord.remote(r)
    if id==nil then
        id=num(TLO.Me.GroupAssistTarget.ID())
        if id<=0 then
            local chosen=Coord.choose(list,r.clericMelee and r.clericMelee.id,r)
            id=chosen and chosen.id or 0
        end
    end
    return id
end
local function candidate(r,acquire)
    local healthy,why=M.meleeSafe(r)
    if not healthy then return nil,why end
    if yes(TLO.Me.Invis()) or yes(TLO.Me.Hovering()) or yes(TLO.Me.Zoning()) or
        yes(TLO.Me.Feigning()) or yes(TLO.Me.Stunned()) or not yes(TLO.Me.Standing()) then return nil,'player-state' end
    if yes(TLO.Navigation.Active()) or yes(TLO.MoveTo.Moving()) or yes(TLO.AdvPath.Following()) then return nil,'other-movement' end
    local s=r.clericMelee
    local settling=s and s.settleUntil and mq.gettime()<s.settleUntil and num(TLO.Target.ID())==s.id
    if yes(TLO.Me.Moving()) and not (s and (s.stick or settling)) then return nil,'manual-movement' end
    if (yes(TLO.Stick.Active()) or read(TLO.Stick.Status())=='ON') and not (s and s.stick) then return nil,'other-stick' end
    local list,seen=Coord.encounterTargets()
    if #list==0 then return nil,'no-encounter-target' end
    if #list>2 then return nil,'large-encounter' end
    local tank=tonumber(r:get({},'tankid')) or 0
    for _,m in ipairs(list) do
        local e=TLO.Spawn('id '..m.id)
        local owner=victim(m.id)
        if Named.isNamed(e) then return nil,'named-encounter' end
        if owner>0 and owner~=tank then return nil,'uncontrolled-mob' end
    end
    local id=killFocus(r,list)
    if not seen[id] then return nil,'waiting-for-kill-target' end
    local e=TLO.Spawn('id '..id)
    local distance=tonumber(e.Distance3D())
    local hp=num(e.PctHPs())
    if not distance or distance>35 then return nil,'out-of-range' end
    if hp<=0 or hp>(r:get({},'AutoAssistAt') or 98) then return nil,'assist-threshold' end
    if not yes(e.LineOfSight()) or not yes(e.Targetable()) then return nil,'line-of-sight-or-targetability' end
    if not inCamp(r,id) then return nil,'camp-boundary' end
    -- Acquisition may select a nearby engaged NPC before its target-of-target
    -- is available. Movement and attack still require confirmed tank ownership.
    if not acquire and victim(id)~=tank then return nil,'waiting-for-tank-target' end
    if num(TLO.Target.ID())==id and num(TLO.Me.PctAggro())>=50 then return nil,'high-aggro' end
    return id
end
function M.guard(r)
    configure(r)
    if r:get({},'UseMelee')==1 and not M.summonedHammer(r) then
        if r.clericMelee and yes(TLO.Me.Combat()) then r.clericMelee.attack=true end
        M.stop(r);M.report(r,'summoned-hammer-required');return
    end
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
    if s.attack and (not behind(id,80) or num(TLO.Target.MaxRangeTo())<=0 or
        num(TLO.Spawn('id '..id).Distance3D())>num(TLO.Target.MaxRangeTo())*0.95) then M.stop(r) end
end
behind=function(id,arc)
    local heading=tonumber(TLO.Spawn('id '..id).Heading.Degrees())
    local toward=tonumber(TLO.Spawn('id '..id).HeadingTo.Degrees())
    if not heading or not toward then return false end
    -- Enter in the rear 120-degree arc. Already engaged swings tolerate
    -- small turns within the rear 160-degree arc, never the frontal half.
    return math.abs((toward-heading+180)%360-180)<=(arc or 60)
end
function M.beforeCommand(r,line)
    local s=r.clericMelee
    if not s or not (s.attack or s.stick) then return end
    local action=line:gsub('^/squelch%s+','')
    if action:match('^/target%s') or action=='/target' or action:match('^/assist%s') or action=='/assist' then
        M.stop(r) -- healing/assist retargets always own the character
    elseif action:match('^/cast%s') or action:match('^/casting%s') or action:match('^/alt%s+act%s') then
        stopMovement(r)
        -- Self buffs and damage casts do not need an attack reset. The
        -- client handles normal spell/swing timing; never move during heals.
        if not s.id or num(TLO.Target.ID())~=s.id or not M.meleeSafe(r) or
            not M.summonedHammer(r) or not behind(s.id,80) or yes(TLO.Me.Moving()) or
            victim(s.id)~=(tonumber(r:get({},'tankid')) or 0) or
            num(TLO.Spawn('id '..s.id).Distance3D())>num(TLO.Target.MaxRangeTo())*0.95 then M.stop(r) end
    end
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
    s.yaulpAt=now+1000
    local spell,useAA,wrapper=Catalog.chooseYaulp(r)
    if not spell then spell=r:get({},'yaulpspell') end
    local choice=tostring(spell)..' via='..(useAA and 'AA' or 'spell')
    if s.yaulpChoice~=choice then s.yaulpChoice=choice;r:log('Cleric Yaulp '..choice..' wrapper='..tostring(wrapper)) end
    if useAA then
        if num(TLO.Me.Buff(spell).ID())>0 or num(TLO.Me.Song(spell).ID())>0 then return false end
        if yes(TLO.Me.AltAbilityReady(489)()) and Buffs.selfStacks(spell) then
            s.yaulpAt=now+5000;stopMovement(r);r.clericDPSCast=true
            local ok,result=pcall(Cast.aa,r,489);r.clericDPSCast=nil
            if not ok then error(result,0) end
            return true
        end
        return false
    end
    if spell and spell~='NULL' and num(TLO.Me.Buff(spell).ID())==0 and
        num(TLO.Me.Song(spell).ID())==0 and num(TLO.Me.Gem(spell)())>0 and
        yes(TLO.Me.SpellReady(spell)()) and Buffs.selfStacks(spell) then
        s.yaulpAt=now+5000;cast(r,spell);return true
    end
    return false
end
function M.tick(r,meleeOnly)
    configure(r)
    if r:get({},'UseMelee')==1 and not M.summonedHammer(r) then
        M.stop(r);M.report(r,'summoned-hammer-required');return
    end
    local id,reason=candidate(r,true)
    if not id or Cast.busy() then
        M.stop(r);M.report(r,reason or 'casting');return
    end
    local s=r.clericMelee or {};r.clericMelee=s
    local now=mq.gettime()
    if num(TLO.Me.Mount.ID())>0 then
        if meleeOnly then return end
        M.stop(r)
        if now>=(s.dismountAt or 0) then cmd(r,'/dismount');s.dismountAt=now+1000 end
        return
    end
    if num(TLO.Target.ID())~=id then
        M.stop(r)
        M.report(r,'acquiring',id)
        if now>=(s.targetAt or 0) then cmd(r,'/squelch /target id '..id);s.targetAt=now+500 end
        return -- require client confirmation before movement or attacking
    end
    local confirmed,why=candidate(r)
    if not confirmed then M.stop(r);M.report(r,why,id);return end
    local weapon=num(TLO.Me.Inventory('mainhand').Damage())
    if weapon<=0 then M.stop(r);M.report(r,'no-melee-weapon',id);return end
    s.id=id
    if yes(TLO.Me.Combat()) then s.attack=true end
    local range=num(TLO.Target.MaxRangeTo())
    local distance=num(TLO.Spawn('id '..id).Distance3D())
    if range<=0 then M.stop(r);M.report(r,'melee-range-unavailable',id);return end
    if not behind(id,s.attack and 80 or 60) or distance>range*(s.attack and 0.95 or 0.85) then
        if meleeOnly then M.stop(r);return end
        M.report(r,'positioning',id)
        if s.attack then cmd(r,'/squelch /attack off');s.attack=nil end
        if yes(TLO.Plugin('MQ2MoveUtils').IsLoaded()) and not s.stick and now>=(s.stickAt or 0) then
            cmd(r,'/stick '..math.min(25,range*0.8)..' behind moveback loose')
            r:logAction('cleric-melee-stick','Cleric melee stick-request target='..id)
            s.stick=true;s.stickAt=now+1000
        end
        return
    end
    -- Swings can start as soon as owned positioning reaches safe rear range.
    -- Do not put the asynchronous movement-stop wait in front of attack on.
    if now>=(s.faceAt or 0) then
        cmd(r,'/face fast id '..id);s.faceAt=now+1000
    end
    if not yes(TLO.Me.Combat()) and now>=(s.attackAt or 0) then
        cmd(r,'/squelch /attack on');s.attack=true;s.attackAt=now+500
        r:logAction('cleric-melee-attack','Cleric melee attack-request target='..id..
            ' weapon='..tostring(read(TLO.Me.Inventory('mainhand').Name())))
    end
    -- Enable swings before short upkeep casts, retaining attack during
    -- stationary Yaulp. Cast waits still interrupt for healing pressure.
    stopMovement(r)
    if yes(TLO.Me.Moving()) then M.report(r,'engaged-waiting-for-stop',id);return end
    if meleeOnly then M.report(r,'resumed-after-heal',id);return end
    if M.healthy(r) and yaulp(r,s,now) then M.report(r,'yaulp',id);return end
    M.report(r,'engaged',id)
    if now<(s.damageAt or 0) or num(TLO.Me.PctMana())<math.max(50,r:get({},'Manatonuke') or 40) then return end
    if not M.healthy(r) then return end
    for _,key in ipairs({'nukeheal1','nukeheal2','stunnuke'}) do
        local spell=r:get({},key)
        if spell and spell~='NULL' and num(TLO.Me.Gem(spell)())>0 and yes(TLO.Me.SpellReady(spell)()) and
            read(TLO.Spell(spell).TargetType())=='Single' and num(TLO.Me.CurrentMana())>num(TLO.Spell(spell).Mana()) then
            s.damageAt=now+3000;cast(r,spell);return
        end
    end
end
-- Called only after a completed healing action, never from its cast wait.
-- Reacquire now instead of waiting for an entirely heal-free main-loop pass.
function M.afterHeal(r)
    if r:get({},'UseMelee')~=1 or r.travel or not M.summonedHammer(r) or Cast.busy() or Tank.healingLock(r) then return end
    local list,seen=Coord.encounterTargets()
    local id=killFocus(r,list)
    if not seen[id] then return end
    if num(TLO.Target.ID())~=id then
        local state=r.clericMelee or {};r.clericMelee=state
        local now=mq.gettime()
        M.stop(r)
        if now>=(state.targetAt or 0) then
            cmd(r,'/squelch /target id '..id);state.targetAt=now+500
            M.report(r,'reacquiring-after-heal',id)
        end
        return -- target confirmation and all DPS gates run on the next pass
    end
    M.tick(r,true)
end
return M
