-- Cleric tank policy. No character names are hardcoded.
local mq=require('mq')
local Obs=require('automacros.observer')
local M={}
local tankClass={WAR=true,PAL=true,SHD=true}
local function read(r,expr) return mq.parse('${'..expr..'}') end
local function num(r,expr) return tonumber(read(r,expr)) or 0 end
local function member(r,base)
    local id=num(r,base..'.ID')
    if id<=0 or num(r,base..'.PctHPs')<=0 or read(r,base..'.Hovering')=='TRUE' or
       read(r,base..'.Type')=='Corpse' then return nil end
    local name=read(r,base..'.Name')
    if name=='NULL' or name=='' then return nil end
    return {id=id,name=name,class=read(r,base..'.Class.ShortName'),level=num(r,base..'.Level')}
end
local function choose(r)
    local mt=member(r,'Group.MainTank')
    if mt then return mt,'group-main-tank' end
    local assist=member(r,'Group.MainAssist')
    -- A deliberate manual selection is a fallback only, never overrides the group role.
    if r.manualTank then
        local chosen=member(r,'Group.Member['..r.manualTank..']')
        if chosen then return chosen,'manual-fallback' end
    end
    if assist and tankClass[assist.class] then return assist,'tank-main-assist' end
    local best
    for i=1,math.min(5,num(r,'Group.Members')) do
        local m=member(r,'Group.Member['..i..']')
        if m and tankClass[m.class] and
           (not best or m.level>best.level or (m.level==best.level and m.class=='WAR' and best.class~='WAR')) then
            best=m
        end
    end
    if best then return best,'highest-level-tank-class' end
    if assist then return assist,'group-main-assist' end
    return {name=read(r,'Me.Name'),id=num(r,'Me.ID'),class=read(r,'Me.Class.ShortName'),level=num(r,'Me.Level')},'self-fallback'
end
local function assign(r,s,m,reason)
    local old=tonumber(r:get(s,'tankid')) or 0
    local name=r:get(s,'tankname')
    if old~=m.id or name~=m.name or r.tankReason~=reason then
        r:set(s,'tankname',m.name)
        r:set(s,'tankid',m.id)
        if old~=m.id then
            -- Cooldowns belong to the previous target, not a newly assigned tank.
            if r:entry(s,'PromisedTimer') then r:set(s,'PromisedTimer',0) end
            r.tankMinimum=nil
        end
        r.tankReason=reason
        local msg='Tank selected='..m.name..' id='..m.id..' class='..m.class..' level='..m.level..' reason='..reason
        r:log(msg);print('[AutoLua] '..msg)
    end
end
local function observeTank(r,s)
    local id=tonumber(r:get(s,'tankid')) or 0
    if id>0 and id~=num(r,'Me.ID') then
        Obs.ensure(r,'tankHP',r:get(s,'tankname'),Obs.hpQuery,id)
    else Obs.drop(r,'tankHP') end
end
local function tankHP(r,id)
    local localHp=num(r,'Spawn[id '..id..'].PctHPs')
    if localHp<=0 then return localHp,'local',localHp,nil end
    local payload,age=Obs.read(r,'tankHP')
    local direct=payload and payload[1]=='autolua-hp' and tonumber(payload[3]) or nil
    if direct and direct>0 and direct<=100 then
        if direct<localHp then return direct,'Actors',localHp,direct,age end
        return localHp,'local',localHp,direct
    end
    return localHp,'local',localHp,nil
end
function M.initialize(r,s)
    r:declare(s,'tankname string outer NULL')
    r:declare(s,'tankid int outer 0')
    local m,reason=choose(r);assign(r,s,m,reason)
    r.tankScanAt=mq.gettime()+1000
    r.tankMonitor=M.monitorWait
    observeTank(r,s)
end
function M.update(r,s)
    local now=mq.gettime()
    if r:get(s,'newtank')==1 then
        r:set(s,'newtank',0)
        local name=read(r,'Target.Name')
        local m=member(r,'Group.Member['..name..']')
        if m and m.id==num(r,'Target.ID') then
            r.manualTank=m.name
            print('[AutoLua] Manual fallback tank='..m.name..'; assigned Main Tank still takes precedence')
        else
            print('[AutoLua] Select a living group member for the manual tank fallback')
        end
        r.tankScanAt=0
    end
    if now >= (r.tankScanAt or 0) then
        local m,reason=choose(r);assign(r,s,m,reason)
        r.tankScanAt=now+1000
        observeTank(r,s)
    end
end
-- While MQ2Cast is yielding, sample tank HP and optionally preempt a long
-- non-tank cast only if the tank is much worse off and an urgent heal is ready.
local function hardEncounter(r)
    if num(r,'Me.XTarget')>=3 or read(r,'Me.XTarget[1].Named')=='TRUE' then return true end
    for i=2,math.min(40,num(r,'Me.XTargetSlots')) do
        local e='Me.XTarget['..i..']'
        if num(r,e..'.ID')>0 and read(r,e..'.Type')=='NPC' and read(r,e..'.Named')=='TRUE' then return true end
    end
    return false
end
function M.hardEncounter(r) return hardEncounter(r) end
-- Combat resurrection of a tank with zero endurance into the same pack
-- caused a second death. Recover corpses only after the encounter clears.
function M.safeRez(r)
    if num(r,'Me.XTarget')>0 or num(r,'Me.XTarget[1].ID')>0 or read(r,'Me.CombatState')=='COMBAT' then return false end
    for i=1,math.min(5,num(r,'Group.Members')) do
        if read(r,'Group.Member['..i..'].Aggressive')=='TRUE' then return false end
    end
    return true
end
-- A controlled, ordinary encounter can offer a non-tank resurrection
-- before the five-minute bind timer expires. Fail closed on unknown hate,
-- named mobs, a large pack, an injured tank or any injured living ally.
function M.safeCombatRez(r,allowCasting)
    local count=num(r,'Me.XTarget')
    local tank=tonumber(r:get({},'tankid')) or 0
    if count<1 or count>2 or hardEncounter(r) or tank<=0 or tank==num(r,'Me.ID') or
       num(r,'Spawn[id '..tank..'].PctHPs')<95 or read(r,'Spawn[id '..tank..'].Type')~='PC' or
       num(r,'Me.PctHPs')<95 or num(r,'Me.PctMana')<35 or (not allowCasting and num(r,'Me.Casting.ID')>0) or
       read(r,'Me.Moving')=='TRUE' or read(r,'Me.Invis')=='TRUE' or read(r,'Me.Hovering')=='TRUE' then return false end
    local seen=0
    for i=1,math.min(40,math.max(count,num(r,'Me.XTargetSlots'))) do
        local e='Me.XTarget['..i..']'
        local id=num(r,e..'.ID')
        if id>0 then
            local mob='Spawn[id '..id..']'
            local hate=tonumber(read(r,e..'.PctAggro'))
            if read(r,mob..'.Type')~='NPC' or read(r,mob..'.Named')=='TRUE' or
               num(r,mob..'.TargetOfTarget.ID')~=tank or not hate or hate<0 or hate>50 then return false end
            seen=seen+1
        end
    end
    if seen~=count then return false end
    for i=1,math.min(5,num(r,'Group.Members')) do
        local hp=num(r,'Group.Member['..i..'].PctHPs')
        if hp>0 and hp<90 then return false end
    end
    return true
end

local function combatRezRecipient(r,corpse)
    local name=read(r,corpse..'.CleanName')
    if not name or name=='NULL' then return false end
    name=name:lower():gsub("'s corpse.*$",'')
    local tankName=tostring(r:get({},'tankname') or ''):lower()
    local assigned=tostring(read(r,'Group.MainTank.Name') or ''):lower()
    if name==tankName or name==assigned then return false end
    for i=1,math.min(5,num(r,'Group.Members')) do
        local m='Group.Member['..i..']'
        local memberName=read(r,m..'.Name')
        local class=read(r,m..'.Class.ShortName')
        if memberName and memberName:lower()==name and class and class~='NULL' and
           not tankClass[class] and (read(r,m..'.Hovering')=='TRUE' or
             read(r,m..'.Type')=='Corpse' or tonumber(read(r,m..'.PctHPs'))==0) then return true end
    end
    return false
end

-- Prefer the learned resurrection AA's real range, without dragging a
-- corpse through mobs. Alert only after activation is confirmed.
function M.tryRezAA(r,combat)
    local t=mq.gettime()
    local aa='Me.AltAbility[Blessing of Resurrection]'
    local ready='Me.AltAbilityReady[Blessing of Resurrection]'
    if r.rezPending then
        local pending=r.rezPending
        local casting=num(r,'Me.Casting.ID')
        if pending.combat and pending.spellId>0 and casting==pending.spellId and not M.safeCombatRez(r,true) then
            r:command({},'/stopcast')
            r:log('Combat resurrection interrupted: tank/group no longer safe')
            r.rezPending=nil;r.rezNextAttempt=t+3000
        elseif read(r,ready)=='FALSE' and casting==0 then
            r:command({},'/alert add 3 id '..pending.id)
            r:set({},'reztimer','30s')
            r:log('Resurrection AA confirmed corpse='..pending.id)
            r.rezPending=nil
        elseif t>=pending.deadline then
            r:log('Resurrection AA unconfirmed corpse='..pending.id)
            r.rezPending=nil;r.rezNextAttempt=t+3000
        end
        return true
    end
    if t<(r.rezNextAttempt or 0) then return true end
    local cast=read(r,'Cast.Status')
    if num(r,aa..'.ID')<=0 or read(r,ready)~='TRUE' or num(r,'Me.Casting.ID')>0 or
       (cast~='I' and cast~='NULL' and cast~='') or (combat and not M.safeCombatRez(r)) then return false end
    local range=num(r,aa..'.Spell.MyRange')
    if range<=0 then range=num(r,aa..'.Spell.Range') end
    if range<=0 then return false end
    range=math.floor(range)
    local id=num(r,'Spawn[pccorpse noalert 3 group radius '..range..' zradius 50].ID')
    if id<=0 then return false end
    local corpse='Spawn[id '..id..']'
    if read(r,corpse..'.LineOfSight')~='TRUE' or num(r,corpse..'.Distance3D')>range or
       (combat and not combatRezRecipient(r,corpse)) then return false end
    if num(r,'Target.ID')~=id then
        r:command({},'/squelch /target id '..id)
        r:delay({},'5','${Target.ID}=='..id)
    end
    if num(r,'Target.ID')~=id or (combat and not M.safeCombatRez(r)) or (not combat and not M.safeRez(r)) or
       read(r,ready)~='TRUE' or num(r,'Me.Casting.ID')>0 then
        r.rezNextAttempt=t+2000;return true
    end
    r:log('Resurrection AA request corpse='..id..' combat_window='..tostring(combat)..' range='..range)
    r.rezPending={id=id,deadline=t+8000,combat=combat,spellId=num(r,aa..'.Spell.ID')}
    r:call('aanow',tostring(num(r,aa..'.ID')),id)
    return true
end

local function arbitrationSafe(r,id,hp)
    local healthy,critical,seen=0,false,{}
    local function sample(mid,mhp)
        if mid~=id and mid>0 and mhp>0 and not seen[mid] then
            seen[mid]=true
            if mhp>=hp+25 then healthy=healthy+1 end
            if mhp<=35 then critical=true end
        end
    end
    sample(num(r,'Me.ID'),num(r,'Me.PctHPs'))
    for i=1,math.min(5,num(r,'Group.Members')) do
        local e='Group.Member['..i..']';sample(num(r,e..'.ID'),num(r,e..'.PctHPs'))
    end
    return healthy>=2 and not critical
end
function M.monitorWait(r,canPreempt)
    local now=mq.gettime()
    if now<(r.tankWaitNext or 0) then return false end
    r.tankWaitNext=now+200
    local id=tonumber(r:get({},'tankid')) or 0
    if id<=0 or num(r,'Me.XTarget[1].ID')<=0 then return false end
    local hp,source,localHp,peerHp,age=tankHP(r,id)
    if hp<=0 then return false end
    if not r.tankMinimum or hp<r.tankMinimum then
        r.tankMinimum=hp
        r:log('Tank sample tank='..tostring(r:get({},'tankname'))..' hp='..hp..' source='..source..' local_hp='..localHp..' peer_hp='..tostring(peerHp)..' during_cast=true new_minimum=true')
    end
    -- A stale-low remote sample can drive conservative healing, but never
    -- preempts a cast unless the direct heartbeat is especially fresh.
    if source=='Actors' and (age or 9999)>1500 and localHp>40 then return false end
    local cast=r.activeCast
    local hard=hardEncounter(r)
    if not canPreempt or not cast or hp>(hard and 65 or 40) or num(r,'Cast.Timing')<=1000 or cast.targetId<=0 then return false end
    local retry=r.tankAANext or {}
    local emergency=(hard or (r:get({},'ClickHealTimer') or 0)==0) and
        ((now>=(retry['Burst of Life'] or 0) and read(r,'Me.AltAbilityReady[Burst of Life]')=='TRUE') or
         (hard and now>=(retry['Divine Arbitration'] or 0) and read(r,'Me.AltAbilityReady[Divine Arbitration]')=='TRUE' and arbitrationSafe(r,id,hp)))
    -- A nearly finished or quick tank heal is never interrupted. Only an
    -- extended tank cast at near-death HP may give way to a ready instant AA.
    if cast.targetId==id and not (hp<=(hard and 55 or 25) and num(r,'Cast.Timing')>(hard and 1000 or 1500) and emergency) then return false end
    -- Group heals can aid the tank; do not interrupt them.
    if cast.spell==r:get({},'groupheal') or cast.spell==r:get({},'groupfastheal') then return false end
    local target='Spawn[id '..cast.targetId..']'
    if cast.targetId~=id and read(r,target..'.Type')~='NPC' and num(r,target..'.PctHPs')<hp+15 then return false end
    if not emergency then
        for _,key in ipairs({'patchheal2','patchheal','remedyheal1','remedyheal2'}) do
            local spell=r:get({},key)
            if spell and spell~='NULL' and spell~='Complete Heal' and num(r,'Me.Gem['..spell..']')>0 and
               read(r,'Me.GemTimer['..spell..'].Raw')=='0' and num(r,'Me.CurrentMana')>=num(r,'Spell['..spell..'].Mana') then
                emergency=true;break
            end
        end
    end
    if emergency then
        r:log('Cast preempt spell='..cast.spell..' target_id='..cast.targetId..' tank_hp='..hp..' remaining_ms='..num(r,'Cast.Timing'))
        return true
    end
    return false
end
local function castBusy(r)
    local status=read(r,'Cast.Status')
    return status~='I' and status~='NULL' and status~='',status
end
-- A puller can be under attack before the cleric acquires an XTarget.
-- Do not require a damaged XTarget or the legacy 50-unit group-heal gate.
function M.priorityPullerHeal(r,s)
    if num(r,'Me.Casting.ID')>0 or read(r,'Me.Moving')=='TRUE' or read(r,'Me.Invis')=='TRUE' or
       read(r,'Me.Hovering')=='TRUE' or castBusy(r) then return false end
    local chosen
    for i=1,math.min(5,num(r,'Group.Members')) do
        local member='Group.Member['..i..']'
        local id=num(r,member..'.ID');local hp=num(r,member..'.PctHPs')
        local d=tonumber(read(r,member..'.Distance'))
        if read(r,member..'.Class.ShortName')=='MNK' and id>0 and hp>0 and hp<=75 and d and
           d<=(r:get(s,'healspellrange') or 200) and read(r,member..'.Hovering')~='TRUE' and
           read(r,member..'.Type')~='Corpse' and read(r,'Spawn[id '..id..'].LineOfSight')=='TRUE' and
           (not chosen or hp<chosen.hp) then chosen={id=id,hp=hp,distance=d} end
    end
    if not chosen then return false end
    -- Do not steal a heal from a more critically injured living ally.
    local selfHp=num(r,'Me.PctHPs')
    if selfHp>0 and selfHp<chosen.hp then return false end
    for i=1,math.min(5,num(r,'Group.Members')) do
        local m='Group.Member['..i..']'
        local hp=num(r,m..'.PctHPs')
        local dist=tonumber(read(r,m..'.Distance'))
        if num(r,m..'.ID')~=chosen.id and hp>0 and hp<chosen.hp and dist and
           dist<=(r:get(s,'healspellrange') or 200) then return false end
    end
    local function range(spell)
        local v=num(r,spell..'.MyRange');if v<=0 then v=num(r,spell..'.Range') end
        return v>0 and chosen.distance<=v
    end
    local aa='Me.AltAbility[Burst of Life]'
    local now=mq.gettime()
    if chosen.hp<=65 and now>=(r.pullerHealAANext or 0) and num(r,aa..'.ID')>0 and
       read(r,'Me.AltAbilityReady[Burst of Life]')=='TRUE' and range(aa..'.Spell') then
        r.pullerHealAANext=now+2000
        r:log('Priority puller AA id='..chosen.id..' hp='..chosen.hp..' Burst of Life')
        r:call('aanow',tostring(num(r,aa..'.ID')),chosen.id);return true
    end
    for _,key in ipairs({'remedyheal1','remedyheal2','patchheal','patchheal2'}) do
        local spell=r:get(s,key)
        if spell and spell~='NULL' and spell~='Complete Heal' and num(r,'Me.Gem['..spell..']')>0 and
           read(r,'Me.SpellReady['..spell..']')=='TRUE' and range('Spell['..spell..']') and
           num(r,'Me.CurrentMana')>=num(r,'Spell['..spell..'].Mana') then
            r:log('Priority puller heal id='..chosen.id..' hp='..chosen.hp..' spell='..spell)
            r:call('spellqueue',spell,chosen.id);return true
        end
    end
    return false
end

local function priorityAA(r,s,id,name,hp,critical)
    local hard=hardEncounter(r) or
        (r.tankMinimum or 100)<=55
    local now=mq.gettime()
    r.tankAANext=r.tankAANext or {}
    local function ready(key,aa)
        return now>=(r.tankAANext[key] or 0) and read(r,'Me.AltAbilityReady['..aa..']')=='TRUE'
    end
    local function activate(key,aa,target,label)
        if castBusy(r) then return true end
        r.tankAANext[key]=now+3000 -- only pace rejected/unconfirmed activations
        r:log('Priority '..label..' AA tank='..name..' hp='..hp..' ability='..key)
        r:call('aanow',tostring(aa),target)
        return true
    end
    -- On a hard fight, use instant lifesaving AAs while there is still room
    -- to survive another hit, rather than waiting for near-death health.
    if hp<=math.max(hardEncounter(r) and 75 or (hard and 55 or 40),r:get(s,'clickhealpoint') or 35) and
       (hard or (r:get(s,'ClickHealTimer') or 0)==0) and ready('Burst of Life','Burst of Life') then
        if castBusy(r) then return true end
        r:set(s,'ClickHealTimer','2s')
        return activate('Burst of Life',7689,id,'emergency')
    end
    if hp>75 and not hard then return false end
    local selfHp=num(r,'Me.PctHPs')
    local hurt,otherCritical=0,false
    local function sample(memberId,memberHp)
        if memberId~=id and memberId>0 and memberHp>0 then
            if memberHp<=75 then hurt=hurt+1 end
            if memberHp<=35 then otherCritical=true end
        end
    end
    sample(num(r,'Me.ID'),selfHp)
    for i=1,math.min(5,num(r,'Group.Members')) do
        local m='Group.Member['..i..']'
        sample(num(r,m..'.ID'),num(r,m..'.PctHPs'))
    end
    if hp<=(hardEncounter(r) and 60 or 35) and arbitrationSafe(r,id,hp) and
       (hard or (r:get(s,'ClickHealTimer') or 0)==0) then
        if ready('Divine Arbitration','Divine Arbitration') then
            if castBusy(r) then return true end
            r:set(s,'ClickHealTimer','2s')
            return activate('Divine Arbitration',169,num(r,'Me.ID'),'emergency')
        elseif read(r,'Me.AltAbilityReady[Divine Arbitration]')~='TRUE' and now>=(r.tankEpicNext or 0) then
            -- The epic must get a turn before direct heals consume this pulse.
            -- Prefer the 2.0 shield if both epic versions are carried.
            for _,item in ipairs({'Aegis of Superior Divinity','Harmony of the Soul'}) do
                local e='FindItem[='..item..']'
                if num(r,e..'.ID')>0 and read(r,e..'.Timer')=='0' and
                   read(r,'Me.ItemReady['..item..']')=='TRUE' then
                    if castBusy(r) then return true end
                    r.tankEpicNext=now+3000
                    r:set(s,'ClickHealTimer','2s')
                    r:log('Priority emergency item tank='..name..' hp='..hp..' item='..item..
                        ' fallback=Divine Arbitration unavailable')
                    r:call('itemnow',item)
                    local confirmed=num(r,e..'.Timer')>0 or read(r,'Me.ItemReady['..item..']')=='FALSE'
                    r:log('Cleric epic '..(confirmed and 'activation confirmed' or 'activation not confirmed')..' item='..item)
                    if not confirmed then r.tankEpicNext=mq.gettime()+3000 end
                    return true
                end
            end
        end
    end
    if hp<=(hard and 85 or 75) and hurt>=1 and ready('Beacon of Life',137) then
        return activate('Beacon of Life',137,num(r,'Me.ID'),'group heal')
    end
    -- Protective/regen AAs must get a turn before a hard fight's tank is
    -- critical. Do not spend that time on cooldowns when a direct heal is urgent.
    if hard and hp>critical and not otherCritical then
        for _,aa in ipairs({{'Divine Guardian',463},{'Focused Celestial Regeneration',1065}}) do
            if ready(aa[1],aa[2]) then return activate(aa[1],aa[2],id,'preventive') end
        end
    end
    return false
end
function M.priorityHeal(r,s)
    local id=tonumber(r:get(s,'tankid')) or 0
    local name=r:get(s,'tankname')
    local combat=num(r,'Me.XTarget[1].ID')>0
    if not combat then
        if r.tankMinimum then
            r:log('Tank combat end tank='..tostring(name)..' minimum_sampled_hp='..r.tankMinimum)
            r.tankMinimum=nil
        end
        return false
    end
    if id<=0 then return false end
    local base='Spawn[id '..id..']'
    local hp,source,localHp,peerHp=tankHP(r,id)
    if hp<=0 then return false end
    local low=not r.tankMinimum or hp<r.tankMinimum
    if low then r.tankMinimum=hp end
    local sample='Tank sample tank='..tostring(name)..' hp='..hp..' heal_threshold='..tostring(r:get(s,'healpoint'))..' mana='..read(r,'Me.PctMana')..' source='..source..' local_hp='..localHp..' peer_hp='..tostring(peerHp)
    if low then r:log(sample..' new_minimum=true')
    else r:logAction('tank-sample',sample) end
    local threshold=r:get(s,'healpoint') or 80
    if hardEncounter(r) then threshold=math.max(threshold,95) end
    local critical=math.min(threshold,math.max(70,(r:get(s,'bighealpoint') or 60)+10))
    if num(r,'Me.Casting.ID')>0 or read(r,base..'.Hovering')=='TRUE' or
       read(r,base..'.Type')=='Corpse' or num(r,base..'.Distance')>(r:get(s,'healspellrange') or 200) then return false end
    if priorityAA(r,s,id,name,hp,critical) then return true end
    if hp>threshold then return false end
    -- Prevent moderate tank damage from starving a critically injured group member.
    if hp>critical then
        local selfHp=num(r,'Me.PctHPs')
        if selfHp>0 and selfHp<=critical then return false end
        for i=1,math.min(5,num(r,'Group.Members')) do
            local member='Group.Member['..i..']'
            local memberHp=num(r,member..'.PctHPs')
            if num(r,member..'.ID')~=id and memberHp>0 and memberHp<=critical then return false end
        end
    end
    local order={}
    if hp<=math.max(40,r:get(s,'patchheal2point') or 34) then order[#order+1]='patchheal2' end
    if hp<=(r:get(s,'patchhealpoint') or 44) then order[#order+1]='patchheal' end
    order[#order+1]='remedyheal1'; order[#order+1]='remedyheal2'
    -- The pack was dealing a full heal's worth of damage in one round.
    -- Use a ready patch heal instead of falling into a slow ward or nuke.
    if hardEncounter(r) and hp<=critical then
        order[#order+1]='patchheal2';order[#order+1]='patchheal'
    end
    -- If both quick remedies are recovering, use an available big direct heal
    -- before the old reactive Ward or intervention/nuke path at critical HP.
    if hp<=critical and r:get(s,'NoCures')~=1 then
        order[#order+1]='bigheal1';order[#order+1]='bigheal2'
    end
    for _,key in ipairs(order) do
        local spell=r:get(s,key)
        if spell and spell~='NULL' and spell~='Complete Heal' and
           num(r,'Me.Gem['..spell..']')>0 and read(r,'Me.SpellReady['..spell..']')=='TRUE' and
           num(r,'Me.CurrentMana')>=num(r,'Spell['..spell..'].Mana') then
            local busy,castStatus=castBusy(r)
            -- An AA may leave MQ2Cast busy even when the spell gem is ready.
            -- Do not fall through to optional actions while a priority heal is pending.
            if busy then
                r:logAction('priority-cast-busy','Priority tank heal waiting for MQ2Cast status='..castStatus)
                return true
            end
            r:log('Priority tank heal tank='..name..' hp='..hp..' spell='..spell)
            local result=r:call('spellqueue',spell,id)
            if result=='CAST_SUCCESS' or result=='CAST_DISTRACTED' then return true end
            break
        end
    end
    if hp<=40 then
        local readiness={}
        for _,key in ipairs({'patchheal2','patchheal','remedyheal1','remedyheal2','bigheal1','bigheal2'}) do
            local spell=r:get(s,key)
            if spell and spell~='NULL' then
                readiness[#readiness+1]=spell..':'..read(r,'Me.SpellReady['..spell..']')..
                    '/'..read(r,'Me.GemTimer['..spell..'].Raw')
            end
        end
        r:logAction('critical-no-heal','Emergency tank no ready direct heal hp='..hp..
            ' burst='..read(r,'Me.AltAbilityReady[Burst of Life]')..' choices='..table.concat(readiness,';'))
    end
    if hardEncounter(r) and hp<=critical then
        for _,key in ipairs({'patchheal2','patchheal','remedyheal1','remedyheal2'}) do
            local spell=r:get(s,key)
            local timer=spell and tonumber(read(r,'Me.GemTimer['..spell..'].Raw'))
            if spell and spell~='NULL' and num(r,'Me.Gem['..spell..']')>0 and timer and timer<=1800 and
                num(r,'Me.CurrentMana')>=num(r,'Spell['..spell..'].Mana') then
                r:logAction('priority-heal-recovery','Holding optional casts for imminent direct heal tank='..name..' hp='..hp..' spell='..spell..' timer_ms='..timer)
                return true
            end
        end
    end
    -- Original group and emergency-AA routine handles unavailable direct heals.
    return false
end
return M
