-- Warrior-only, nonblocking engagement and discipline scheduling.
local mq=require('mq')
local tlo=require('automacros.tlo')
local Named=require('automacros.named')
local TLO=tlo.TLO
local read,num,yes=tlo.str,tlo.number,tlo.yes
local Obs=require('automacros.observer')
local Coord=require('automacros.coordination')
local Buffs=require('automacros.buffs')
local M={}
local function readyState(spell) return read(TLO.Me.CombatAbilityReady(spell)()) end
local function rawReady(spell) return readyState(spell)=='TRUE' end
local function cmd(r,line) r:command({},line) end
local function state(r)
    if not r.warrior then
        r.warrior={retry={},actions={},failures={},disabled={}}
        r.warriorReady=function(spell) return M.ready(r,spell) end
    end
    return r.warrior
end
local function action(r,key,interval,line)
    local w=state(r);local now=mq.gettime()
    if now<(w.actions[key] or 0) then return false end
    w.actions[key]=now+interval;cmd(r,line);return true
end
function M.ready(r,spell)
    local w=state(r)
    if not spell or spell=='' or spell=='NULL' or w.disabled[spell] or w.pending or
       mq.gettime()<(w.retry[spell] or 0) or read(TLO.Me.ActiveDisc.Name())==spell or
       (spell==r:get({},'defenseac') and num(TLO.Me.BuffDuration(spell).Raw())>0) or not rawReady(spell) then
        return false
    end
    local cost=num(TLO.Spell(spell).EnduranceCost())
    if cost>0 and num(TLO.Me.Endurance())<cost then
        r:logAction('disc-endurance:'..spell,'Discipline deferred spell='..spell..' reason=insufficient_endurance cost='..cost)
        return false
    end
    return true
end
local function defenseDiagnostic(r,spell)
    local w=state(r)
    w.diagnosed=w.diagnosed or {}
    if w.diagnosed[spell] then return end
    w.diagnosed[spell]=true
    if spell~=r:get({},'defenseac') then return end
    r:log('Defense precheck spell='..spell..
        ' active='..read(TLO.Me.ActiveDisc.Name())..
        ' label='..read(tlo.window(TLO.Window('CombatAbilityWnd').Child('CAW_CombatEffectLabel')).Text())..
        ' primary_type='..read(TLO.Me.Inventory('primary').Type())..
        ' secondary_type='..read(TLO.Me.Inventory('secondary').Type())..
        ' stacks='..read(TLO.Spell(spell).Stacks())..
        ' will_land='..read(TLO.Spell(spell).WillLand())..
        ' endurance='..read(TLO.Me.Endurance()))
end
local function request(r,spell,now)
    local w=state(r)
    defenseDiagnostic(r,spell)
    cmd(r,string.format('/doability %q',spell))
    -- The AC defense's active effect can arrive after its readiness update.
    -- A one-second timeout falsely disabled Courageous Defense in live play.
    local confirmationMs=spell==r:get({},'defenseac') and 2500 or 1000
    w.pending={spell=spell,kind='activate',deadline=now+confirmationMs,requested=now}
    w.retry[spell]=now+1000
end
-- Two failed attempts to activate a selected AC defense are enough to
-- suspect it is unusable in this session. Try the next learned rank, not
-- another blind retry of the same command.
local defenseNames=require('automacros.ability_catalog').names('war','defenseac')
local function fail(r,spell)
    local w=state(r)
    w.failures[spell]=(w.failures[spell] or 0)+1
    if spell~=r:get({},'defenseac') or w.failures[spell]<2 then return end
    w.disabled[spell]=true
    local fallback
    for _,base in ipairs(defenseNames) do
        local candidates={read(TLO.Spell(base).RankName()),base..' Rk. III',base..' Rk. II',base}
        for _,candidate in ipairs(candidates) do
            if candidate~='NULL' and candidate~='' and
               not w.disabled[candidate] and candidate~=spell and num(TLO.Me.CombatAbility(candidate)())>0 then
                fallback=candidate;break
            end
        end
        if fallback then break end
    end
    r:set({},'defenseac',fallback or 'NULL')
    r:log('Defense fallback disabled='..spell..' replacement='..(fallback or 'none learned')..' failures='..w.failures[spell])
end
function M.rejection(r,line)
    local w=state(r);local p=w.pending
    if p and p.kind=='activate' and p.rejection~=tostring(line) then
        p.rejection=tostring(line)
        local context=p.rejection:lower():find('taunt',1,true) and 'possibly-unrelated-taunt' or 'unattributed'
        r:log('Discipline client message pending='..p.spell..' context='..context..' line='..p.rejection)
    end
end
function M.updateDisc(r)
    local w=state(r);local now=mq.gettime();local p=w.pending
    if not p then return end
    local active=read(TLO.Me.ActiveDisc.Name())
    if p.kind=='replace' then
        if active=='NULL' or active=='' then
            if rawReady(p.spell) then request(r,p.spell,now)
            else w.pending=nil end
        elseif now>=p.deadline then
            w.pending=nil;w.retry[p.spell]=now+3000
            r:log('Discipline replacement not confirmed spell='..p.spell..' active='..active)
        end
        return
    end
    local ready=readyState(p.spell)
    local recast=num(TLO.Spell(p.spell).RecastTime.Raw())
    local buffActive=num(TLO.Me.BuffDuration(p.spell).Raw())>0
    if active==p.spell or ready=='FALSE' or ready=='0' or buffActive then
        w.pending=nil
        w.failures[p.spell]=0
        w.retry[p.spell]=math.max(now+500,p.requested+recast)
        r:log('Discipline confirmed spell='..p.spell..' active='..active..' ready_after='..tostring(ready)..' hp='..read(TLO.Me.PctHPs())..' endurance='..read(TLO.Me.Endurance())..' elapsed_ms='..(now-p.requested))
    elseif now>=p.deadline then
        w.pending=nil
        w.retry[p.spell]=now+math.max(3000,math.min(recast,12000))
        r:log('Discipline unconfirmed spell='..p.spell..' active='..active..' ready_after='..ready..' retry_ms='..(w.retry[p.spell]-now)..' endurance='..read(TLO.Me.Endurance())..' rejection='..(p.rejection or 'not captured'))
        fail(r,p.spell)
    end
end
function M.discipline(r,spell,replace)
    local w=state(r);local now=mq.gettime()
    if not M.ready(r,spell) or yes(TLO.Me.Casting.ID()) or num(TLO.Me.Casting.ID())>0 then return 'SKIPPED' end
    if not yes(TLO.Me.Standing()) then
        action(r,'stand',500,'/stand');return 'SKIPPED'
    end
    if yes(TLO.Window('SpellBookWnd').Open()) then
        action(r,'book',500,'/book');return 'SKIPPED'
    end
    local active=read(TLO.Me.ActiveDisc.Name())
    if replace and active~='NULL' and active~='' then
        cmd(r,'/stopdisc')
        w.pending={spell=spell,kind='replace',deadline=now+1000}
        return 'PENDING'
    end
    request(r,spell,now)
    return 'PENDING'
end
-- MQ2Melee may handle Field in combat if its own loaded condition
-- checks the short-buff window. Otherwise suspend only the unsafe option.
function M.suspendFieldPlugin(r)
    local spell=r:get({},'groupac')
    if not spell or spell=='' or spell=='NULL' or not yes(TLO.Plugin('MQ2Melee').IsLoaded()) then return end
    local value=num(TLO.meleemvi('fieldarm')())
    if value<=0 then return end
    local w=state(r);local now=mq.gettime()
    local base=spell:gsub(' Rk%. [IVX]+$','')
    local expected=string.format('${If[!${Me.Song[%s].ID},1,0]}',base)
    -- Use the typed TLO, not macro expansion, to read the literal IF.
    local ok,condition=pcall(function() return mq.TLO.meleemvs('fieldarmif')() end)
    if ok and condition==expected then
        if not w.fieldPluginGuarded then
            w.fieldPluginGuarded=true
            r:log('Field Protector: MQ2Melee fieldarm conditional verified; enabled')
        end
        return
    end
    w.fieldPluginGuarded=nil
    if now<(w.fieldPluginNext or 0) then return end
    w.fieldPluginOriginal=w.fieldPluginOriginal or value
    w.fieldPluginNext=now+2000
    cmd(r,'/squelch /melee fieldarm=0')
    r:log('Field Protector: disabled competing MQ2Melee fieldarm scheduler previous='..value)
end
function M.restoreFieldPlugin(r)
    local w=r.warrior
    if w and w.fieldPluginOriginal and yes(TLO.Plugin('MQ2Melee').IsLoaded()) and
       tonumber(TLO.meleemvi('fieldarm')())==0 then
        cmd(r,'/squelch /melee fieldarm='..w.fieldPluginOriginal)
        r:log('Field Protector: restored previous MQ2Melee fieldarm setting')
    end
    if w then w.fieldPluginOriginal=nil;w.fieldPluginNext=nil end
end
-- Never refresh Field Protector while its buff is present, even at
-- zero reported duration. Check both rank and base names.
function M.refreshField(r,spell)
    if not M.ready(r,spell) then return false end
    local w=state(r);local now=mq.gettime()
    if not w.field or w.field.spell~=spell then
        w.field={spell=spell}
    end
    local f=w.field
    local base=spell:gsub(' Rk%. [IVX]+$','')
    local remaining,visible=0,false
    local function observe(name)
        remaining=math.max(remaining,num(TLO.Me.BuffDuration(name).Raw()))
        visible=visible or num(TLO.Me.Buff(name).ID())>0 or num(TLO.Me.Song(name).ID())>0
    end
    observe(spell)
    if base~=spell then observe(base) end
    local present=visible or remaining>0
    local status=remaining>0 and 'observed' or (visible and 'timer-unavailable' or 'missing')
    if f.status~=status then
        f.status=status
        r:log('Field buff check spell='..spell..' status='..status..
            ' remaining_ms='..remaining)
    end
    if present then
        f.seen=true
        return false
    end
    if not Buffs.selfStacks(spell) then return false end
    if f.lastCast and now-f.lastCast<(f.seen and 2000 or 30000) then
        -- Allow time to observe a requested buff, without spending
        -- endurance repeatedly if the client never reports it.
        return false
    end
    if M.discipline(r,spell,false)~='PENDING' then return false end
    f.lastCast=now
    f.seen=false
    r:log('Field refresh request spell='..spell..' reason=missing-buff')
    return true
end
-- Proactive mitigation: the last fight confirmed Pain Doesn't Hurt but
-- showed dangerous HP dips before the legacy 30% emergency threshold.
function M.mitigate(r,hard)
    local hp=num(TLO.Me.PctHPs())
    if hard==nil then hard=r.warriorHardEncounter end
    if hp<=0 or (not hard and hp>75) then return false end
    local w=state(r)
    local active=read(TLO.Me.ActiveDisc.Name())
    local replaceable=active=='NULL' or active=='' or active:find(' Defense',1,true)~=nil
    local function disc(key,limit,replace,emergencyReplace)
        local spell=r:get({},key)
        if hp>limit or not spell or spell=='NULL' or (replace and not replaceable and not emergencyReplace) or not M.ready(r,spell) then return false end
        if M.discipline(r,spell,replace)=='PENDING' then
            r:log('Mitigation request spell='..spell..' hp='..hp..' threshold='..limit)
            return true
        end
        return false
    end
    local function aa(name,id,limit)
        if hp>limit or not yes(TLO.Me.AltAbilityReady(name)()) or not Buffs.aaAllowed(id) or
           num(TLO.Me.Buff(name).ID())>0 or num(TLO.Me.Song(name).ID())>0 then return false end
        if action(r,'mitigation-aa:'..id,5000,'/squelch /alt act '..id) then
            r:log('Mitigation AA request ability='..name..' hp='..hp..' threshold='..limit)
            return true
        end
        return false
    end
    -- Near-death avoidance must precede sustained mitigation and may replace
    -- a failing major defense. A small fight can also overwhelm healing,
    -- and starting another sustained disc costs a pulse.
    if hard and hp<=25 and w.pending and w.pending.spell==r:get({},'defenseac') then
        -- The AC confirmation grace must not hold a ready emergency defense.
        local pending=w.pending
        w.pending=nil
        if disc('missall',25,true,true) then
            r:log('Discipline confirmation preempted spell='..pending.spell..' reason=emergency-avoidance')
            return true
        end
        w.pending=pending
    end
    if hard and hp<=25 and disc('missall',25,true,true) then return true end
    -- Named, three-plus and health-escalated encounters may spend long
    -- cooldowns. Routine fights retain absorption and short Flash of Anger.
    if hard and disc('meleemit',100,true) then return true end
    if hard and aa('Brace for Impact',1686,100) then return true end
    if disc('absorball',hard and 85 or 65,false) then return true end
    if hard and aa("Warlord's Tenacity",300,85) then return true end
    if hard and disc('bmdisc',80,false) then return true end
    if disc('parryall',50,true) then return true end
    if hard and disc('missall',35,true) then return true end
    if hp<=40 then
        r:logAction('mitigation-unavailable','Mitigation critical hp='..hp..' active='..active..
            ' pending='..tostring(w.pending and w.pending.spell or 'none')..
            ' absorb_ready='..tostring(M.ready(r,r:get({},'absorball'))))
    end
    return false
end
function M.aa(r,id)
    if id and tonumber(id) and tonumber(id)>0 then
        action(r,'aa:'..id,1000,'/squelch /alt act '..id)
    end
end
function M.ability(r,name)
    if name=='Taunt' then
        local distance=num(TLO.Target.Distance())
        local maxRange=num(TLO.Target.MaxRangeTo())
        if maxRange<=0 or distance>math.min(30,maxRange) or not yes(TLO.Target.LineOfSight()) then return end
    end
    if name and name~='NULL' then action(r,'ability:'..name,1000,'/squelch /doability '..name) end
end

local function hostiles(r)
    local list={}
    local count=num(TLO.Me.XTarget())
    if count<=0 and num(TLO.Me.XTarget(1).ID())<=0 then return list end
    local slots=math.min(40,math.max(count,1,num(TLO.Me.XTargetSlots())))
    local seen,ids=0,{};local me=num(TLO.Me.ID())
    for i=1,slots do
        local e=TLO.Me.XTarget(i)
        local id=num(e.ID())
        if id>0 then seen=seen+1 end
        if id>0 and not ids[id] and read(e.Type())=='NPC' then
            ids[id]=true
            local hp,dist=num(e.PctHPs()),num(e.Distance())
            if read(TLO.Spawn('id '..id).Dead())~='TRUE' and
                read(TLO.Spawn('id '..id).Type())~='Corpse' and dist<=100 then
                local aggro=num(e.PctAggro())
                local victim=num(TLO.Spawn('id '..id).TargetOfTarget.ID())
                -- Hate values can lag a real switch of the NPC's victim.
                if victim>0 and me>0 and victim~=me and aggro>=100 then aggro=99 end
                list[#list+1]={id=id,hp=hp,distance=dist,aggro=aggro,victim=victim,
                    named=Named.isNamed(e),source='xtarget'}
            end
        end
        if count>0 and seen>=count then break end
    end
    return list
end
-- The usual 60-unit gate must not strand the tank when an actual
-- encounter stops slightly farther away but remains within camp. Keep the
-- existing 100-unit hostile scan cap; never extend pursuit based solely on
-- distance from the warrior or an unvalidated camp anchor.
local function inCampEngagement(r,chosen)
    if r:get({},'ReturnToCamp')~=1 or r:get({},'AutoCampZone')~=num(TLO.Zone.ID()) or
        num(TLO.Zone.ID())<=0 or not yes(TLO.Target.LineOfSight()) then return false end
    local y,x,z=tonumber(TLO.Target.Y()),tonumber(TLO.Target.X()),tonumber(TLO.Target.Z())
    local cy,cx,cz=r:get({},'AutoCampY'),r:get({},'AutoCampX'),r:get({},'AutoCampZ')
    if not (y and x and z and cy and cx and cz) then return false end
    local radius=math.min(100,math.max(60,(r:get({},'AutoCampRadius') or 30)+40))
    return chosen.distance<=100 and (y-cy)^2+(x-cx)^2+(z-cz)^2<=radius^2
end
-- Inspect the union of the NPCs around the tank and selected target.
-- Never assume raw nearby spawn counts are all engaged enemies. The scan
-- fails closed if positions or the native spawn API are unavailable.
local function nearbyNPCs(r,radius)
    local w=state(r);local now=mq.gettime();local id=num(TLO.Target.ID())
    local cached=w.nearby
    if cached and cached.id==id and cached.radius==radius and now<cached.untilTime then return cached.ids end
    if type(mq.getFilteredSpawns)~='function' then return nil end
    local mx,my,mz=tonumber(TLO.Me.X()),tonumber(TLO.Me.Y()),tonumber(TLO.Me.Z())
    local tx,ty,tz=tonumber(TLO.Target.X()),tonumber(TLO.Target.Y()),tonumber(TLO.Target.Z())
    if not (mx and my and mz and tx and ty and tz) then return nil end
    local rr=radius^2
    local ok,near=pcall(mq.getFilteredSpawns,function(sp)
        if sp.Type()~='NPC' then return false end
        local x,y,z=sp.X(),sp.Y(),sp.Z()
        return x and y and z and ((x-mx)^2+(y-my)^2+(z-mz)^2<=rr or (x-tx)^2+(y-ty)^2+(z-tz)^2<=rr)
    end)
    if not ok or type(near)~='table' then return nil end
    local ids={};local seen={}
    for _,sp in ipairs(near) do
        local sid=sp.ID()
        if sid and sid>0 and not seen[sid] then seen[sid]=true;ids[#ids+1]=sid end
    end
    w.nearby={id=id,radius=radius,ids=ids,untilTime=now+500}
    return ids
end
function M.safeAreaAggro(r)
    -- Area taunts remain useful on existing packs, but never acquire
    -- bystanders. Use a conservative 60-unit union around both centers.
    if (r.warriorHostileCount or 0)<2 then return false end
    local ids=nearbyNPCs(r,60)
    if not ids or #ids<2 then return false end
    for _,id in ipairs(ids) do if not (r.warriorXTIds and r.warriorXTIds[id]) then return false end end
    return true
end
local function pickup(r,chosen,threatOnly)
    if chosen.source~='xtarget' or num(TLO.Target.ID())~=chosen.id or
        not yes(TLO.Me.Standing()) or num(TLO.Me.Casting.ID())>0 or
        not yes(TLO.Target.LineOfSight()) then return false end
    local w=state(r);local t=mq.gettime()
    w.pickupNext=w.pickupNext or {}
    if t<(w.pickupNext[chosen.id] or 0) then return false end
    local distance=tonumber(TLO.Target.Distance3D()) or chosen.distance
    local melee=num(TLO.Target.MaxRangeTo())
    if melee<=0 then return false end
    local outside=distance>math.min(30,melee)
    local needHate=(chosen.aggro>=0 and chosen.aggro<100) or num(TLO.Me.SecondaryPctAggro())>70
    if not outside and not needHate then return false end
    local safe
    local function safePickup()
        if not outside or threatOnly then return true end
        if safe~=nil then return safe end
        -- Do not tag remotely into a three-mob cluster, even when the
        -- primary target is on XTarget. Normal camp engagement can proceed.
        local near=nearbyNPCs(r,45)
        local found=false
        for _,id in ipairs(near or {}) do if id==chosen.id then found=true;break end end
        safe=found and #near<3 and (r.warriorHostileCount or 0)<3
        if not safe then
            r:logAction('pickup-crowd','Warrior ranged pickup deferred target='..chosen.id..' nearby='..(near and #near or 'unknown'))
        end
        return safe
    end
    local function issued(name)
        w.pickupNext[chosen.id]=t+1200
        r:log('Warrior pickup request ability='..name..' target='..chosen.id..' distance='..string.format('%.1f',distance)..' aggro='..chosen.aggro)
        return true
    end
    local function aa(name)
        local base=TLO.Me.AltAbility(name)
        local id=num(base.ID())
        local range=num(base.Spell.MyRange())
        if range<=0 then range=num(base.Spell.Range()) end
        if id<=0 or range<=0 or distance>range or not yes(TLO.Me.AltAbilityReady(name)()) then return false end
        if not safePickup() then return false end
        if action(r,'pickup-aa:'..id,3000,'/squelch /alt act '..id) then return issued(name) end
        return false
    end
    local function disc(key)
        local spell=r:get({},key)
        if not spell or spell=='NULL' or not M.ready(r,spell) then return false end
        local range=num(TLO.Spell(spell).MyRange())
        if range<=0 then range=num(TLO.Spell(spell).Range()) end
        if range<=0 or distance>range or not safePickup() then return false end
        if M.discipline(r,spell,false)=='PENDING' then return issued(spell) end
        return false
    end
    -- A learned grasp actually pulls a straggler closer; use targeted hate
    -- as the fallback. Never spend either on a non-XTarget NPC.
    -- Normal stick positioning can leave a mob just outside weapon range.
    -- Reserve forced movement for a real straggler; nearby lost hate can
    -- still use the targeted threat abilities below.
    if not threatOnly and distance>math.max(30,melee) and
        (aa("Warlord's Grasp") or aa('Grappling Strike')) then return true end
    if not needHate then return false end
    if not outside and yes(TLO.Me.AbilityReady('Taunt')()) and action(r,'ability:Taunt',1000,'/squelch /doability Taunt') then return issued('Taunt') end
    -- A sleeping add must never receive damage or forced movement.
    if threatOnly and num(TLO.Target.Mezzed.SpellID())>0 then return aa('Ageless Enmity') end
    return aa('Blast of Anger') or disc('taunt1') or disc('taunt2') or aa('Ageless Enmity')
end
-- Camp recovery owns movement only while returning. Face the kill target
-- and move relative to it, so returning never turns the tank's back on mobs.
function M.stopCampReturn(r)
    local w=r.warrior
    if not w then return end
    if w.campReturnKey then
        cmd(r,'/keypress '..w.campReturnKey)
        w.campReturnKey=nil
    end
    w.returningToCamp=nil
end

function M.returnToCamp(r, targetId)
    local w=state(r)
    if r:get({},'ReturnToCamp')~=1 or r:get({},'AutoCampZone')~=num(TLO.Zone.ID()) or
        yes(TLO.Me.Dead()) or yes(TLO.Me.Hovering()) or yes(TLO.Me.Zoning()) or
        yes(TLO.Me.Stunned()) or read(TLO.Me.Standing())=='FALSE' or
        not targetId or targetId<=0 then
        M.stopCampReturn(r);return false
    end
    local function coordinate(name) return tonumber(name()) end
    local y,x,z=coordinate(TLO.Me.Y),coordinate(TLO.Me.X),coordinate(TLO.Me.Z)
    local cy,cx,cz=r:get({},'AutoCampY'),r:get({},'AutoCampX'),r:get({},'AutoCampZ')
    local target=TLO.Spawn('id '..targetId)
    local ty,tx=coordinate(target.Y),coordinate(target.X)
    if not (y and x and z and cy and cx and cz and ty and tx) then
        M.stopCampReturn(r);return false
    end
    local dy,dx=cy-y,cx-x
    local distance=math.sqrt(dy*dy+dx*dx)
    if distance<=5 or (not w.returningToCamp and distance<=40) then
        M.stopCampReturn(r);return false
    end
    -- Direct combat recovery is limited to the camp's floor. Sloped ground
    -- is allowed: the height tolerance grows with distance, up to 30 units.
    if math.abs(z-cz)>math.max(10,math.min(30,distance*0.5)) then
        M.stopCampReturn(r)
        r:logAction('camp-return-floor','Warrior camp return blocked: different floor')
        return false
    end
    local now=mq.gettime()
    if not w.returningToCamp and now<(w.campReturnRetryAt or 0) then return false end
    if w.returningToCamp and distance<(w.campReturnDistance or distance)-1 then
        w.campReturnDistance=distance;w.campReturnProgressAt=now
    end
    if w.returningToCamp and now-(w.campReturnProgressAt or now)>5000 then
        M.stopCampReturn(r);w.campReturnRetryAt=now+5000
        r:logAction('camp-return-stuck','Warrior camp return stopped: no progress toward anchor')
        return false
    end
    if not w.returningToCamp then
        w.campReturnDistance=distance;w.campReturnProgressAt=now
        cmd(r,'/stick off')
        if yes(TLO.Navigation.Active()) then cmd(r,'/nav stop') end
        if yes(TLO.MoveTo.Moving()) then cmd(r,'/moveto off') end
        w.returningToCamp=true;w.threat=nil
        r:log('Warrior returning to camp: distance='..string.format('%.1f',distance))
    end
    if num(TLO.Target.ID())~=targetId then
        if w.campReturnKey then cmd(r,'/keypress '..w.campReturnKey);w.campReturnKey=nil end
        cmd(r,'/squelch /target id '..targetId);return true
    end
    cmd(r,'/face fast id '..targetId)
    local fy,fx=ty-y,tx-x
    local length=math.sqrt(fy*fy+fx*fx)
    if length<0.1 then M.stopCampReturn(r);return true end
    -- Project the camp direction onto forward and right relative to the mob.
    local forward=(dy*fy+dx*fx)/length
    -- EQ coordinates increase toward north (Y) and west (X).
    local right=(dy*fx-dx*fy)/length
    local key
    if math.abs(forward)>=math.abs(right) then
        key=forward>=0 and 'forward' or 'back'
    else key=right>=0 and 'strafe_right' or 'strafe_left' end
    if key~=w.campReturnKey then
        if w.campReturnKey then cmd(r,'/keypress '..w.campReturnKey) end
        cmd(r,'/keypress '..key..' hold');w.campReturnKey=key
    end
    return true
end

function M.tick(r)
    local w=state(r);local now=mq.gettime()
    M.suspendFieldPlugin(r)
    M.updateDisc(r)
    local list=hostiles(r)
    local assistId=num(TLO.Me.GroupAssistTarget.ID())
    local assistOwner=num(TLO.Group.MainAssist.ID())
    local assistName=read(TLO.Group.MainAssist.Name())
    local source='group-assist'
    if assistOwner>0 and assistOwner~=num(TLO.Me.ID()) and assistName~='NULL' then
        Obs.ensure(r,'assistTarget',assistName,Obs.assistQuery,assistOwner)
    else Obs.drop(r,'assistTarget') end
    -- Direct observation is a fallback, never a command to the remote peer.
    -- A local assist already in our hostile list remains authoritative.
    local localListed=false
    for _,m in ipairs(list) do if m.id==assistId then localListed=true;break end end
    local localInvalid=assistId<=0
    if not localInvalid and not localListed then
        local e=TLO.Spawn('id '..assistId)
        localInvalid=read(e.Type())~='NPC' or not yes(e.Targetable()) or
            not yes(e.LineOfSight()) or yes(e.Dead()) or num(e.Distance())>100
    end
    if localInvalid then
        local direct=Obs.read(r,'assistTarget')
        if direct and direct[1]=='autolua-assist' and
           (direct[4]=='TRUE' or (tonumber(direct[5]) or 0)>0) then
            local observed=tonumber(direct[3]) or 0
            if observed>0 then
                if assistId>0 and observed~=assistId then
                    r:logAction('assist-local-invalid','Assist local target invalid id='..assistId..' using_peer_candidate='..observed)
                end
                assistId=observed
                source='actors-assist'
            end
        end
    end
    local assistListed=false
    for _,m in ipairs(list) do if m.id==assistId then assistListed=true;break end end
    if assistId>0 and assistOwner>0 and assistOwner~=num(TLO.Me.ID()) then
        local base=TLO.Spawn('id '..assistId)
        local hp,dist=num(base.PctHPs()),num(base.Distance())
        local reason='eligible'
        if read(base.Type())~='NPC' then reason='not-npc'
        elseif not yes(base.Targetable()) then reason='not-targetable'
        elseif not yes(base.LineOfSight()) then reason='no-line-of-sight'
        elseif yes(base.Dead()) then reason='dead-or-unavailable'
        elseif hp>(r:get({},'AutoAssistAt') or 100) then reason='above-assist-threshold'
        elseif dist>100 then reason='out-of-range' end
        local key=tostring(assistId)..':'..source..':'..reason..':'..tostring(assistListed)
        if w.assistKey~=key then
            w.assistKey=key
            r:log('Assist candidate id='..assistId..' source='..source..' reason='..reason..' distance='..dist..' hp='..hp..' in_xtarget='..tostring(assistListed))
        end
        if reason=='eligible' and not assistListed then
            list[#list+1]={id=assistId,hp=hp,distance=dist,aggro=100,named=Named.isNamed(base),source=source}
        end
    else w.assistKey=nil end
    r.warriorHostileCount=#list
    r.warriorXTIds={}
    for _,mob in ipairs(list) do if mob.source=='xtarget' then r.warriorXTIds[mob.id]=true end end
    if #list==0 then
        M.stopCampReturn(r)
        if w.firstHostile then r:log('Engagement ended');w.firstHostile=nil;w.confirmed=nil end
        r.warriorBadAggro=0;r.warriorHardEncounter=false;w.threat=nil;w.threatRetry={};w.pickupNext={}
        w.criticalSince=nil;w.healthEscalated=nil
        Coord.publish(r,0)
        if not yes(TLO.Me.Combat()) and num(TLO.Me.XTarget(1).ID())==0 then r:call('downtimediscs') end
        r:call('sitcheck')
        return
    end
    w.firstHostile=w.firstHostile or now
    -- Latch danger until combat clears. One transient dip preserves long
    -- cooldowns, but two critical samples 1-10s apart (even across a heal)
    -- or a single near-death sample must unlock them on small encounters.
    local hp=num(TLO.Me.PctHPs())
    if hp>0 and not w.healthEscalated then
        local reason
        if hp<=15 then reason='near-death'
        elseif hp<=35 then
            if not w.criticalSince or now-w.criticalSince>10000 then w.criticalSince=now
            elseif now-w.criticalSince>=1000 then reason='repeated-critical-health' end
        end
        if reason then
            w.healthEscalated=true
            r:log('Warrior defense escalation reason='..reason..' hp='..hp..' hostile_count='..#list)
        end
    end
    local hard=#list>=3 or w.healthEscalated==true
    for _,mob in ipairs(list) do if mob.named then hard=true;break end end
    if r.warriorHardEncounter~=hard then
        r:log('Warrior defense policy hard='..tostring(hard)..' hostile_count='..#list)
    end
    r.warriorHardEncounter=hard
    local currentId=num(TLO.Target.ID())
    local badCount=0
    for _,m in ipairs(list) do if m.aggro>=0 and m.aggro<100 then badCount=badCount+1 end end
    r.warriorBadAggro=badCount
    local combat=yes(TLO.Me.Combat())
    local chosen=Coord.choose(list,(r.killTarget or 0)>0 and r.killTarget or assistId,r)
    if not chosen then
        Coord.publish(r,0)
        if yes(TLO.Me.Combat()) then cmd(r,'/squelch /attack off') end
        return
    end
    Coord.publish(r,chosen.id)
    local returningToCamp=M.returnToCamp(r,chosen.id)
    -- Do not delay lifesaving defense while temporarily taunting an add.
    if w.threat and num(TLO.Me.PctHPs())<=35 then
        w.threatRetry=w.threatRetry or {};w.threatRetry[w.threat.id]=now+4000
        w.threat=nil
    end
    -- Start defense before target/attack setup when a pack reaches range.
    if not w.threat and hard and M.mitigate(r,true) then return end
    if returningToCamp then
        -- Recovery must not bypass lifesaving defense on ordinary encounters.
        if not hard then M.mitigate(r) end
        -- An interrupted taunt detour may have turned attack off. Resume
        -- damage only after the kill target is confirmed on this client.
        if num(TLO.Target.ID())==chosen.id and r:get({},'UseMelee')==1 and
            chosen.hp<=(r:get({},'AutoAssistAt') or 100) and not yes(TLO.Me.Combat()) and
            yes(TLO.Me.Standing()) then
            action(r,'attack',500,'/squelch /attack on')
        end
        return
    end
    -- Retarget each low-hate add briefly with autoattack and stick OFF.
    -- The advertised kill target never changes during the taunt detour.
    w.threatRetry=w.threatRetry or {}
    if w.threat then
        local add
        for _,m in ipairs(list) do if m.id==w.threat.id and m.id~=chosen.id then add=m;break end end
        if add and now<w.threat.deadline and currentId~=add.id then return end
        if add and currentId==add.id and now<w.threat.deadline then
            if w.threat.issuedAt then
                if now-w.threat.issuedAt<250 or w.pending or num(TLO.Me.Casting.ID())>0 then return end
            elseif pickup(r,add,true) then
                w.threat.issuedAt=now;return
            end
            w.threatRetry[add.id]=now+4000
            r:log('Warrior add threat check id='..add.id..' focus='..chosen.id..' aggro='..add.aggro)
        end
        w.threat=nil
        if currentId~=chosen.id then cmd(r,'/squelch /target id '..chosen.id);return end
    end
    r:set({},'autotargetid',chosen.id)
    if currentId~=chosen.id then
        if action(r,'target:'..chosen.id,250,'/squelch /target id '..chosen.id) then
            r:log('Engagement target request id='..chosen.id..' elapsed_ms='..(now-w.firstHostile)..' assist_id='..assistId..' source='..(chosen.source or 'xtarget')..' distance='..chosen.distance)
        end
        return
    end
    -- A nearby target can still be outside camp. Never let stick turn
    -- initial pickup into unlimited pursuit of a fleeing mob.
    local campPursuit=true
    if r:get({},'ReturnToCamp')==1 and r:get({},'AutoCampZone')==num(TLO.Zone.ID()) then
        local cy,cx,cz=r:get({},'AutoCampY'),r:get({},'AutoCampX'),r:get({},'AutoCampZ')
        local radius=(r:get({},'AutoCampRadius') or 30)+40
        for _,prefix in ipairs({TLO.Me,TLO.Target}) do
            local y,x,z=tonumber(prefix.Y()),tonumber(prefix.X()),tonumber(prefix.Z())
            if not (y and x and z and cy and cx and cz) or
                (y-cy)^2+(x-cx)^2+(z-cz)^2>radius^2 then campPursuit=false end
        end
        if not campPursuit then
            if yes(TLO.Stick.Active()) or read(TLO.Stick.Status())=='ON' then cmd(r,'/stick off') end
            r:logAction('camp-pursuit','Warrior holding pursuit at camp boundary')
        end
    end
    if r:get({},'UseMelee')==1 and chosen.hp<=(r:get({},'AutoAssistAt') or 100) then
        pickup(r,chosen)
        if not combat and (chosen.distance<60 or inCampEngagement(r,chosen)) then
            if not yes(TLO.Me.Standing()) then action(r,'stand',500,'/stand');return end
            if action(r,'attack',500,'/squelch /attack on') then
                r:log('Engagement attack request id='..chosen.id..' elapsed_ms='..(now-w.firstHostile)..' source='..(chosen.source or 'xtarget')..' distance='..chosen.distance)
            end
            -- Do not spend the Lua instruction budget on optional abilities
            -- before the next pulse can confirm the attack request.
            return
        elseif not combat then
            r:logAction('engage-range','Engagement waiting reason=range id='..chosen.id..' distance='..chosen.distance)
            return
        elseif combat then
            if not w.confirmed then
                w.confirmed=true
                r:log('Engagement confirmed id='..chosen.id..' elapsed_ms='..(now-w.firstHostile))
            end
            if campPursuit and read(TLO.Stick.Status())~='ON' then
                local distance=num(TLO.Target.MaxRangeTo())*0.8
                if distance>0 then
                    action(r,'stick',500,'/stick '..(distance>29 and 25 or distance)..' loose uw')
                end
            end
        end
    end
    -- Respect the configured assist threshold before dispatching threat abilities.
    if not combat and r:get({},'UseMelee')==1 then return end
    -- Prioritize actual lost add threat over optional reaction discs.
    -- The primary mob's pickup cooldown must not delay taunting another.
    if combat and r:get({},'UseMelee')==1 and #list>1 and not w.pending and num(TLO.Me.PctHPs())>35 then
        local add
        for _,m in ipairs(list) do
            if m.id~=chosen.id and m.source=='xtarget' and m.aggro>=0 and m.aggro<100 and m.distance<=80 and
                now>=(w.threatRetry[m.id] or 0) and now>=((w.pickupNext or {})[m.id] or 0) and
                (not add or m.aggro<add.aggro) then add=m end
        end
        if add and (yes(TLO.Me.AbilityReady('Taunt')()) or yes(TLO.Me.AltAbilityReady('Blast of Anger')()) or
            yes(TLO.Me.AltAbilityReady('Ageless Enmity')()) or M.ready(r,r:get({},'taunt1')) or M.ready(r,r:get({},'taunt2'))) then
            w.threatRetry[add.id]=now+4000;w.threat={id=add.id,deadline=now+1500}
            cmd(r,'/squelch /attack off');cmd(r,'/stick off');cmd(r,'/squelch /target id '..add.id)
            r:log('Warrior add threat target id='..add.id..' focus='..chosen.id..' aggro='..add.aggro)
            return
        end
    end
    if r:get({},'UseMelee')==1 and combat and campPursuit then
        action(r,'face:'..chosen.id,500,'/face fast id '..chosen.id)
    end
    r:call('checkaggro')
    r:call('sitcheck')
end
return M
