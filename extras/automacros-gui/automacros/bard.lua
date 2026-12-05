-- Selo's Sonata is an instant AA trigger; its resulting speed buff has a different name.
local mq=require('mq')
local tlo=require('automacros.tlo')
local Named=require('automacros.named')
local TLO=tlo.TLO
local read,num=tlo.str,tlo.number
local Coord=require('automacros.coordination')
local Buffs=require('automacros.buffs')
local M={}

-- Locally installed spell data: rank I (12712) triggers group 108042,
-- rank II (49586) triggers group 1408042. Trigger lookup by spell group
-- can fail when the AA's triggered spell isn't in the character's spellbook.
local seloNames={
    ["Selo's Sonata I"]="Selo's Accelerando",
    ["Selo's Sonata II"]="Selo's Accelerato",
}

local function effects(r)
    local rank=read(TLO.Me.AltAbility(3704).Spell.Name())
    if r.seloEffects and r.seloRank==rank then return r.seloEffects end
    local names={}
    local function add(n) if n and n~='' and n~='NULL' then names[n]=true end end
    add(seloNames[rank])
    add(read(TLO.Me.AltAbility(3704).Spell.Trigger.Name()))
    for i=1,12 do add(read(TLO.Me.AltAbility(3704).Spell.Trigger(i).Name())) end
    if not next(names) then
        add("Selo's Accelerando")
        add("Selo's Accelerato")
        add("Selo's Sonata")
    end
    r.seloRank=rank
    r.seloEffects=names
    return names
end

function M.selo(r)
    if r.bardEmergency then return false end
    local now=mq.gettime()
    -- A puller waiting on Selo gets it now, not at the next song boundary.
    local pullRefresh=now<(r.pullSeloUntil or 0)
    if now<(r.seloNext or 0) then return false end
    if read(TLO.Me.Invis())=='TRUE' or read(TLO.Me.State())=='FEIGN' then return false end
    local singing=(r:get({},'castready') or 0)>0 or (tonumber(TLO.Me.Casting.ID()) or 0)>0
    if singing and not pullRefresh then return false end
    local remaining,active=0,nil
    for effect in pairs(effects(r)) do
        local ms=tonumber(TLO.Me.BuffDuration('='..effect).Raw()) or 0
        if ms>remaining then remaining,active=ms,effect end
    end
    if remaining>3000 and not pullRefresh then
        -- Recheck periodically, rather than sleeping until the original
        -- expiration: a dispel, zone or canceled buff can remove it early.
        r.seloNext=now+math.min(5000,math.max(1000,remaining-3000))
        if r.seloObserved~=active then
            r:log('Selo buff observed effect='..active..' remaining_ms='..remaining)
            r.seloObserved=active
        end
        return false
    end
    if read(TLO.Me.AltAbilityReady('Selo\'s Sonata')())~='TRUE' and read(TLO.Me.AltAbilityReady(3704)())~='TRUE' then
        r.seloNext=now+1000
        return false
    end
    if pullRefresh then
        -- A resting bard holds its last song and never reaches a song
        -- boundary, so make the slot: stand and release the song.
        if read(TLO.Me.Standing())~='TRUE' then
            r:set({},'enablesit',0)
            r:command({},'/stand')
            mq.delay(1000,function() return TLO.Me.Standing()==true end)
        end
        if (tonumber(TLO.Me.Casting.ID()) or 0)>0 then
            r:command({},'/stopcast')
            mq.delay(500,function() return (tonumber(TLO.Me.Casting.ID()) or 0)==0 end)
        end
        if (tonumber(TLO.Me.Casting.ID()) or 0)>0 then r.seloNext=now+500;return false end
        r:set({},'castready',0)
        r:log('Selo pull request: releasing song for immediate refresh')
    end
    -- Bound failed attempts and allow the server time to populate the buff.
    r.pullSeloUntil=nil
    r.seloNext=now+15000
    r.seloObserved=nil
    r:command({},'/squelch /alt act 3704')
    r:log('Selo refresh requested remaining_ms='..remaining..' retry_ms=15000')
    return true
end
local function known(r,spell)
    return spell and spell~='NULL' and spell~='' and num(TLO.Me.Gem(spell)())>0 and
        num(TLO.Me.GemTimer(spell).Raw())==0 and num(TLO.Me.CurrentMana())>=num(TLO.Spell(spell).Mana())
end
local function castTime(r,spell)
    local ms=num(TLO.Spell(spell).MyCastTime.Raw())
    return ms>0 and ms or 3000
end
local function queue(r,spell,reason,remaining)
    r.songAttempts=r.songAttempts or {}
    r.songAttempts[spell]=mq.gettime()+math.max(7000,castTime(r,spell)+2000)
    r:trace('Song schedule spell='..spell..' reason='..reason..' remaining_ms='..tostring(remaining))
    r:call('songqueue',spell)
end
-- A non-mana melee class reports 0% mana. Only actual mana pools
-- qualify, and Crescendo also restores health and endurance.
local function groupNeedsRecovery(r)
    local count=math.min(5,num(TLO.Group.Members()))
    if count<=0 then return false end
    for i=1,count do
        local e=TLO.Group.Member(i)
        local hp=tonumber(e.PctHPs())
        if num(e.ID())>0 and hp and hp>0 and read(e.Offline())~='TRUE' and read(e.OtherZone())~='TRUE' then
            local mana=tonumber(e.PctMana())
            local endu=tonumber(e.PctEndurance())
            if hp<85 or (num(e.MaxMana())>0 and mana and mana<80) or
               (num(e.MaxEndurance())>0 and endu and endu<80) then return true end
        end
    end
    return num(TLO.Me.PctHPs())<85 or num(TLO.Me.PctEndurance())<80
end
local function encounter(r,maxRange)
    local count=num(TLO.Me.XTarget())
    if count<=0 then return 0,false,{} end
    local slots=math.min(40,math.max(1,count,num(TLO.Me.XTargetSlots())))
    local seen,n,named,occupied={},0,false,0
    local radius=maxRange or (r:get({},'AutoCampRadius') or 60)+20
    for i=1,slots do
        local id=num(TLO.Me.XTarget(i).ID())
        if id>0 then occupied=occupied+1 end
        local e=TLO.Spawn('id '..id)
        if id>0 and not seen[id] and read(e.Type())=='NPC' and
            read(e.Dead())~='TRUE' and num(e.Distance())<=radius then
            seen[id]=true;n=n+1
            if Named.isNamed(e) then named=true end
        end
        if occupied>=count then break end
    end
    return n,named,seen
end
-- Reserve expensive group bursts for melee endurance deficits or hard
-- encounters. Ignore unavailable endurance data rather than treating it as zero.
local function burstReason(r)
    local n,named=encounter(r)
    if named then return 'named-group-burst' end
    if n>=3 then return 'three-plus-group-burst' end
    if num(TLO.Me.PctEndurance())<=50 then return nil end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i)
        local class=read(e.Class.ShortName())
        if (class=='MNK' or class=='WAR') and num(e.ID())>0 and
            num(e.PctHPs())>0 and read(e.Offline())~='TRUE' and
            read(e.OtherZone())~='TRUE' and read(e.Hovering())~='TRUE' and
            read(e.Type())~='Corpse' and num(e.MaxEndurance())>0 then
            local endu=tonumber(e.PctEndurance())
            if endu and endu>=0 and endu<80 then
                return class=='MNK' and 'monk-endurance-burst' or 'warrior-endurance-burst'
            end
        end
    end
end
local function releaseSong(r)
    if num(TLO.Me.Casting.ID())>0 then
        r:command({},'/stopcast');mq.delay(500,function() return num(TLO.Me.Casting.ID())==0 end)
    end
    return num(TLO.Me.Casting.ID())==0
end
-- Optional song clickies must fit one known cast budget. The shared item
-- helper may retry the command, which can consume a core song's deadline.
function M.songItem(r,item)
    if r.bardEmergency then return false end
    if r.bardSongItem or read(TLO.Me.Standing())~='TRUE' or read(TLO.Me.ItemReady(item)())~='TRUE' or
       read(TLO.Window('SpellBookWnd').Open())=='TRUE' or not releaseSong(r) then return false end
    local cast=num(TLO.FindItem(item).CastTime.Raw())
    local effect="Item Benefit: Doben's Spry Sonata Rk. II"
    r.bardSongItem={name=item,effect=effect,before=num(TLO.Me.BuffDuration(effect).Raw()),
        deadline=mq.gettime()+cast+1500}
    r:command({},'/useitem "'..item..'"')
    r:set({},'castready',tostring(cast/100+5))
    r:set({},'darkswordtimer','15s')
    return true
end
function M.updateSongItem(r)
    local p=r.bardSongItem
    if not p then return end
    local now=mq.gettime()
    local confirmed=read(TLO.Me.ItemReady(p.name)())=='FALSE' or
        num(TLO.Me.BuffDuration(p.effect).Raw())>p.before
    if num(TLO.Me.Casting.ID())>0 and now<p.deadline then return end
    if not confirmed and now<p.deadline then return end
    r:log('Bard song item '..(confirmed and 'confirmed' or 'unconfirmed')..' item='..p.name)
    r.bardSongItem=nil
end
local function aa(r,name,id,target,slack,reason)
    local now=mq.gettime()
    r.bardAANext=r.bardAANext or {}
    if now<(r.bardAANext[name] or 0) or
        (read(TLO.Me.AltAbilityReady(name)())~='TRUE' and read(TLO.Me.AltAbilityReady(id)())~='TRUE') then return false end
    if not target and not Buffs.aaAllowed(id) then return false end
    local cast=num(TLO.Me.AltAbility(id).Spell.MyCastTime.Raw())
    if slack<cast+1500 then return false end
    r.bardAANext[name]=now+3000
    -- castready has expired; stop only the held/repeating song before an AA.
    if not releaseSong(r) then return false end
    r:log('Bard AA request='..name..' reason='..reason..' target='..tostring(target or 0))
    r:call('aanow',tostring(id),target or 0)
    return true
end
function M.defense(r)
    if (r:get({},'castready') or 0)>0 or read(TLO.Me.Invis())=='TRUE' or
        read(TLO.Me.Stunned())=='TRUE' or read(TLO.Me.State())=='STUN' or read(TLO.Me.State())=='FEIGN' then return false end
    local hp=num(TLO.Me.PctHPs())
    if num(TLO.Me.XTarget(1).ID())>0 and hp>0 and hp<=70 then
        return aa(r,'Shield of Notes',361,nil,math.huge,'low-health-defense')
    end
    return false
end
-- Use a single-target lullaby in the old area-mez gem. An area mez can
-- sleep the kill target and nearby unengaged NPCs, then be broken by melee.
local function mezCap(r,spell)
    if not spell or spell=='NULL' then return 0 end
    local effects=num(TLO.Spell(spell).NumEffects())
    for i=1,effects>0 and math.min(40,effects) or 12 do
        if num(TLO.Spell(spell).Attrib(i)())==31 then
            local cap=num(TLO.Spell(spell).Max(i)())
            if cap>0 then return cap end
        end
    end
    return 0
end
local function spellRange(r,e)
    local range=num(e.MyRange())
    return range>0 and range or num(e.Range())
end
-- A spellbook-backed control catalog: actual learned rank and effect
-- strength determine selection, never character level alone.
local controlLines={
    mez={var='mezsong',mez=true,names={
        'Slumber of Keftlik','Lullaby of the Sundered','Slumber of Suja','Lullaby of the Forgotten',
        'Slumber of the Diabo','Lullaby of Nightfall','Slumber of Zburator','Lullaby of Zburator',
        'Slumber of Jembel','Lullaby of Jembel','Slumber of Silisia','Lullaby of Silisia',
        'Slumber of Motlak','Lullaby of the Forsaken','Slumber of Kolain','Lullaby of the Forlorn',
        'Slumber of Sionachie','Lullaby of the Lost','Slumber of the Mindshear','Serenity of Oceangreen',
        'Command of Queen Veneneu',"Amber's Last Lullaby","Queen Eletyl's Screech","Aelfric's Last Lullaby",
        "Vulka's Lullaby",'Creeping Dreams',"Luvwen's Lullaby",'Lullaby of Morell','Dreams of Terris',
        'Dreams of Thule','Ancient: Lullaby of Shadow','Dreams of Ayonae','Song of Twilight',
        "Sionachie's Dreams","Crission's Pixie Strike","Kelin's Lucid Lullaby"}},
    slow={var='slowsong',names={'Requiem of Time',"Tallongast's Assonant Binding","Angstlich's Assonance","Largo's Assonant Binding","Selo's Consonant Chain"}},
    areaSlow={var='aeslowsong',newest=true,names={"Zinnia's Melodic Binding","Radiwol's Melodic Binding",
        "Dekloaz's Melodic Binding","Protan's Melodic Binding","Zuriki's Song of Shenanigans","Melody of Mischief",
        "Selo's Assonant Strain","Selo's Chords of Cessation","Largo's Melodic Binding"}},
    -- Catalog AE mez too, but do not blanket-mez the active kill target.
    areaMez={mez=true,names={'Wave of Slumber X','Wave of Stupor','Wave of Nocturn','Wave of Sleep',
        'Wave of Somnolence','Wave of Torpor','Wave of Quietude','Wave of the Conductor','Wave of Dreams','Wave of Slumber'}},
}
local function slowScore(r,rank)
    local prefix=TLO.Spell(rank)
    local score=num(prefix.SlowPct())
    for i=1,math.min(12,num(prefix.NumEffects())) do
        score=math.max(score,num(prefix.Trigger(i).SlowPct()))
    end
    return score
end
local function catalog(r,key)
    local spec=controlLines[key]
    local candidates={}
    for _,name in ipairs(spec.names) do
        for _,rank in ipairs({name..' Rk. III',name..' Rk. II',name}) do
            local book=num(TLO.Me.Book(rank)())
            if book>0 then
                local score=spec.mez and mezCap(r,rank) or slowScore(r,rank)
                candidates[#candidates+1]={name=rank,score=score,book=book,order=#candidates+1}
            end
        end
    end
    -- Follow the current AE slow line as it upgrades; newer AE songs
    -- include their era's other debuffs even when nominal slow is lower.
    table.sort(candidates,function(a,b)
        if spec.newest or a.score==b.score then return a.order<b.order end
        return a.score>b.score
    end)
    r.bardSpellCatalog=r.bardSpellCatalog or {};r.bardSpellCatalog[key]=candidates
    r.bardCatalogSignatures=r.bardCatalogSignatures or {}
    local summary={}
    for _,c in ipairs(candidates) do
        summary[#summary+1]=c.name..' (book '..c.book..', '..(spec.mez and 'cap ' or 'slow ')..c.score..')'
    end
    local signature=table.concat(summary,'; ')
    if r.bardCatalogSignatures[key]~=signature then
        r.bardCatalogSignatures[key]=signature
        r:log('Bard control catalog '..key..': '..(signature~='' and signature or 'none learned'))
    end
    return candidates,spec
end
function M.configureControl(r,key,refresh)
    local candidates,spec=catalog(r,key)
    if not spec.var then return false end
    r.bardControlSlots=r.bardControlSlots or {}
    local old=r:get({},spec.var)
    local gem=refresh and r.bardControlSlots[key] or r:get({},'spellgem')
    if refresh and not r.bardControlSlots[key] then
        gem=num(TLO.Me.Gem(tostring(old))())
        if gem<=0 then
            gem=nil
            for i=1,num(TLO.Me.NumGems()) do
                if read(TLO.Me.Gem(i).Name())=='NULL' then gem=i;break end
            end
        end
    end
    for _,choice in ipairs(candidates) do
        local rank=choice.name
        local actual=num(TLO.Me.Gem(rank)())
        if r:get({},'BringYourOwnSpells')~=1 and gem and gem>0 and gem<=num(TLO.Me.NumGems()) and
            (actual<=0 or (not refresh and actual~=gem)) then
            r:call('memspells',rank,gem)
            actual=num(TLO.Me.Gem(rank)())
        end
        if actual>0 then
            r:set({},spec.var,rank);r.bardControlSlots[key]=actual
            if not refresh then r:set({},'spellgem',(gem or actual)+1) end
            if not refresh or old~=rank then
                local label=key=='mez' and 'single-target mez' or key
                r:log('Bard '..label..'='..rank..' gem='..actual..' '..(spec.mez and 'level_cap=' or 'slow_pct=')..
                    choice.score..' range='..spellRange(r,TLO.Spell(rank)))
            end
            return old~=rank
        end
        if not refresh or old~=rank then r:log('Bard control spell not memorized: '..rank) end
    end
    if not refresh then r:log('Bard '..key..' song unavailable') end
    return false
end
function M.configureMez(r) return M.configureControl(r,'mez',false) end
local function catalogAA(r)
    local id=num(TLO.Me.AltAbility('Dirge of the Sleepwalker').ID())
    local spell=read(TLO.Me.AltAbility('Dirge of the Sleepwalker').Spell.Name())
    local signature=id..':'..spell
    if r.bardAACatalog~=signature then
        r.bardAACatalog=signature
        r:log('Bard mez AA catalog: '..(id>0 and (spell..' id='..id..' level_cap='..mezCap(r,spell)) or 'not learned'))
    end
end
function M.scanControlCatalog(r)
    for _,key in ipairs({'mez','slow','areaSlow','areaMez'}) do catalog(r,key) end
    catalogAA(r)
    return r.bardSpellCatalog
end
function M.controlSetupComplete(r)
    catalog(r,'areaMez');catalogAA(r)
    r.bardControlLevel=num(TLO.Me.Level());r.bardNextControlScan=mq.gettime()+60000
end
function M.refreshControl(r)
    local now,level=mq.gettime(),num(TLO.Me.Level())
    if level==r.bardControlLevel and now<(r.bardNextControlScan or 0) then return false end
    if read(TLO.Me.CombatState())=='COMBAT' or num(TLO.Me.XTarget())>0 or read(TLO.Me.Invis())=='TRUE' or
        read(TLO.Me.Moving())=='TRUE' or read(TLO.Me.Stunned())=='TRUE' or read(TLO.Me.State())=='FEIGN' then return false end
    r.bardControlLevel=level;r.bardNextControlScan=now+60000
    local changed=false
    for _,key in ipairs({'mez','slow','areaSlow'}) do
        if M.configureControl(r,key,true) then changed=true end
    end
    catalog(r,'areaMez');catalogAA(r)
    return changed
end
local function stopMelee(r)
    if read(TLO.Me.Combat())=='TRUE' then r:command({},'/squelch /attack off') end
    if read(TLO.Stick.Active())=='TRUE' or read(TLO.Stick.Status())=='ON' then r:command({},'/stick off') end
end
local function enemies(r,remote)
    local count=num(TLO.Me.XTarget());local list,seen={},{}
    local function add(id,source)
        local e=TLO.Spawn('id '..id)
        if id<=0 or seen[id] or read(e.Type())~='NPC' or read(e.Dead())=='TRUE' or
            read(e.Targetable())=='FALSE' or read(e.CanEngage())=='FALSE' or
            read(e.Master.Type())=='PC' then return end
        local hp,dist=num(e.PctHPs()),tonumber(e.Distance3D()) or num(e.Distance())
        if dist<=150 then
            seen[id]=true;list[#list+1]={id=id,hp=hp,dist=dist,named=Named.isNamed(e),
                los=read(e.LineOfSight())=='TRUE',level=num(e.Level()),
                name=read(e.CleanName()),animation=tonumber(e.Animation()),source=source}
        end
    end
    if count>0 then
        for i=1,math.min(40,math.max(count,num(TLO.Me.XTargetSlots()),1)) do
            add(num(TLO.Me.XTarget(i).ID()),'xtarget')
        end
    end
    if remote then add(remote,'tank-focus') end
    -- Hostiles attacking another group member may not have hit the bard's
    -- XTarget yet. Count only NPCs with a confirmed party victim; do not
    -- scan neutral mobs or another group's encounter into the CC list.
    local group={[num(TLO.Me.ID())]=true}
    local active=count>0 or remote~=nil
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local g=TLO.Group.Member(i);local id=num(g.ID())
        if id>0 then group[id]=true end
        if read(g.Aggressive())=='TRUE' then active=true end
    end
    group[0]=nil
    if active then
        local now=mq.gettime()
        if now>=(r.bardNextGroupScan or 0) then
            r.bardNextGroupScan=now+500;r.bardGroupScan={}
            local search='npc targetable playerstate 4 radius 150 zradius 50'
            for i=1,math.min(80,num(TLO.SpawnCount(search)())) do
                local id=num(TLO.NearestSpawn(i..','..search).ID())
                if id>0 then r.bardGroupScan[#r.bardGroupScan+1]=id end
            end
        end
        for _,id in ipairs(r.bardGroupScan or {}) do
            if group[num(TLO.Spawn('id '..id).TargetOfTarget.ID())] then add(id,'party-victim') end
        end
        -- A successful mez can temporarily remove that mob's victim or
        -- XTarget. Retain known sleeping adds while the group is fighting.
        for id,e in pairs(r.bardControl or {}) do
            if now<(e.mezExpires or 0) then add(id,'tracked-mez') end
        end
    else r.bardGroupScan=nil;r.bardNextGroupScan=nil end
    return list,seen
end
function M.updateEmergency(r,list)
    local count=0
    for _,mob in ipairs(list) do
        local control=r.bardControl and r.bardControl[mob.id]
        if (mob.named or Named.isNamed(TLO.Spawn('id '..mob.id))) and control and control.immune then count=count+1 end
    end
    local was=r.bardEmergency
    r.bardEmergency=count>=2 and 'Multiple named mobs are mez-immune: optional upkeep paused; control, defense and core songs remain active.' or nil
    if r.bardEmergency and not was and mq.gettime()>=(r.bardEmergencyNoticeAt or 0) then
        r.bardEmergencyNoticeAt=mq.gettime()+10000
        r:log('EMERGENCY '..r.bardEmergency)
        print('[AutoLua] EMERGENCY '..r.bardEmergency)
    end
    return r.bardEmergency~=nil
end
function M.updateFocus(r)
    local remote=Coord.remote(r)
    local list,seen=enemies(r,remote)
    r.bardControl=r.bardControl or {}
    for id in pairs(r.bardControl) do if not seen[id] then r.bardControl[id]=nil end end
    M.updateEmergency(r,list)
    if #list==0 then
        if r.bardFocus or r.bardCC or r.bardArea then stopMelee(r) end
        if (r.bardCC and r.bardCC.issued) or r.bardArea then releaseSong(r);r:set({},'castready',0) end
        r.bardFocus=nil;r.bardCC=nil;r.bardArea=nil;r.bardLastCC=nil;r:set({},'autotargetid',0)
        return nil,list
    end
    local chosen
    if remote then
        for _,m in ipairs(list) do if m.id==remote then chosen=m;break end end
    else chosen=Coord.choose(list,r.bardFocus or num(TLO.Me.GroupAssistTarget.ID()),r) end
    local id=chosen and chosen.id
    if id~=r.bardFocus then
        stopMelee(r);r.bardFocus=id;r:log('Bard kill focus id='..tostring(id or 0))
    end
    r:set({},'autotargetid',id or 0)
    return chosen,list
end
local function buffRemaining(r,kind,spell)
    local member=kind=='mez' and TLO.Target.Mezzed or TLO.Target.Slowed
    if num(member.SpellID())>0 then return math.max(1000,num(member.Duration.Raw())) end
    if spell and num(TLO.Target.Buff(spell).SpellID())>0 then
        return math.max(1000,num(TLO.Target.Buff(spell).Duration.Raw()))
    end
    return 0
end
local function refreshLead(r,kind,spell)
    if kind~='mez' then return 2500 end
    -- A due refresh can arrive just after an ordinary song starts. Reserve
    -- that song, the mez cast, and retarget/pulse margin before the add wakes.
    local ordinary=0
    for _,key in ipairs({'song1','song2','song3','song4','song5','bmsong','regensong'}) do
        local name=r:get({},key)
        if name and name~='NULL' then ordinary=math.max(ordinary,castTime(r,name)) end
    end
    local budget=ordinary+castTime(r,spell or r:get({},'mezsong'))+1500
    return math.max(6000,math.ceil(budget/1000)*1000)
end
local function rememberControl(r,e,kind,spell,duration,now)
    local lead=refreshLead(r,kind,spell)
    e[kind..'Lead']=lead
    e[kind..'Until']=now+math.max(500,duration-lead)
    if kind=='mez' then e.mezExpires=now+duration;e.failures=0 end
end
local function markAttempt(r,p,untilTime)
    r.bardLastCC=r.bardLastCC or {}
    r.bardLastCC[p.kind]={id=p.id,expires=untilTime}
    p.issued=true
end
local function immune(r,kind)
    local a=r.bardLastCC and r.bardLastCC[kind]
    if not a or mq.gettime()>a.expires then return end
    local e=r.bardControl and r.bardControl[a.id]
    if not e then return end
    if kind=='mez' then e.immune=true;e.mezExpires=nil;e.mezUntil=nil
    else e.slowImmune=true;e.slowUntil=nil end
    if r.bardCC and r.bardCC.id==a.id and r.bardCC.kind==kind then r.bardCC.failed=true end
    r:log('Bard '..kind..' immune id='..a.id..(kind=='mez' and '; falling back to slow' or '; skipping repeated slow'))
end
function M.mezFailure(r) immune(r,'mez') end
function M.slowFailure(r) immune(r,'slow') end
function M.resisted(r,line,spell)
    local p=r.bardCC
    if not p or not p.issued or p.kind~='slow' or not p.spell then return end
    if spell and spell~=p.spell then return end
    if not spell and not tostring(line):find(p.spell,1,true) then return end
    p.resisted=true;p.rejection=tostring(line)
    r:log('Bard slow resisted id='..p.id..' spell='..p.spell..' line='..p.rejection)
end
function M.mezBroken(r,name,breaker)
    local function normalized(n) return tostring(n or ''):lower():gsub('_',' '):match('^%s*(.-)%s*$') end
    for id,e in pairs(r.bardControl or {}) do
        if normalized(e.name or read(TLO.Spawn('id '..id).CleanName()))==normalized(name) then
            e.mezUntil=nil;e.mezExpires=nil;e.nextTry=nil;e.brokenAt=mq.gettime()
            r:log('Bard mez broken id='..id..' by='..tostring(breaker)..'; rechecking')
        end
    end
end
-- A point-blank slow is useful against a pack that cannot be mezzed:
-- Requiem has a 12-second recast. Never bring an idle NPC into an
-- encounter or cast the area song over a sleeping add.
local awakeAnimations={[1]=true,[5]=true,[6]=true,[27]=true,[43]=true,[44]=true,[45]=true,
    [80]=true,[82]=true,[112]=true,[134]=true,[135]=true}
function M.areaSlowChoice(r,focus,list)
    local now=mq.gettime()
    if #list<3 or r:get({},'UseSlow')~=1 or now<(r.bardAreaNext or 0) then return end
    local spell=r:get({},'aeslowsong')
    if not known(r,spell) then return end
    local e=TLO.Spell(spell)
    local delivery=read(e.TargetType())
    local radius=num(e.AERange())
    if (delivery~='PB AE' and delivery~='Caster PB NPC') or radius<=0 or num(e.SlowPct())<=0 then return end
    local byId={}
    for _,m in ipairs(list) do byId[m.id]=m end
    -- The cushion accounts for movement during the client cast request.
    local search='npc targetable radius '..math.ceil(radius+2)
    local count=num(TLO.SpawnCount(search)())
    if count<3 or count>40 then return end
    local due,seen={},{}
    for i=1,count do
        local id=num(TLO.NearestSpawn(i..','..search).ID())
        local m=byId[id];local control=r.bardControl[id] or {}
        if id<=0 or seen[id] or not m or not m.los or not awakeAnimations[m.animation] or
            now<(control.mezExpires or 0) or now<(control.mezUntil or 0) then return end
        seen[id]=true
        if r:get({},'UseMez')==1 and (not focus or id~=focus.id) and
            not control.immune and control.mezPossible~=false then return end
        if m.dist<=radius and not control.slowImmune and now>=(control.slowUntil or 0) and now>=(control.nextTry or 0) then
            control.name=m.name or control.name;r.bardControl[id]=control
            due[#due+1]=id
        end
    end
    if #due>=2 then return {spell=spell,ids=due} end
end
local function processAreaSlow(r,list,now)
    local p=r.bardArea
    if not p then return false end
    if now>=p.expires then releaseSong(r);r.bardArea=nil;return false end
    if p.stage=='cast' then
        if (r:get({},'castready') or 0)>0 or now<p.verifyAt then return true end
        if not releaseSong(r) then return true end
        p.stage='verify'
    end
    local id=p.ids[p.index]
    if not id then r.bardArea=nil;return false end
    local live=false
    for _,m in ipairs(list) do if m.id==id then live=true;break end end
    local e=r.bardControl[id]
    if not live or not e then p.index=p.index+1;p.selected=nil;return true end
    if p.selected~=id then
        stopMelee(r)
        if num(TLO.Target.ID())~=id then r:command({},'/squelch /target id '..id) end
        p.selected=id;p.checkUntil=now+1500
        return true
    end
    local duration=num(TLO.Target.ID())==id and buffRemaining(r,'slow',p.spell) or 0
    if duration>0 then
        rememberControl(r,e,'slow',p.spell,duration,now)
        r:log('Bard area slow confirmed id='..id..' duration_ms='..duration)
    elseif now<p.checkUntil then return true
    else
        e.nextTry=now+2000
        r:log('Bard area slow not confirmed id='..id..'; checking single-target slow')
    end
    p.index=p.index+1;p.selected=nil
    return true
end
function M.control(r,focus,list)
    M.updateEmergency(r,list)
    local now=mq.gettime()
    if read(TLO.Me.Invis())=='TRUE' or read(TLO.Me.Stunned())=='TRUE' or read(TLO.Me.State())=='FEIGN' then
        return r.bardCC~=nil or r.bardArea~=nil
    end
    if r.bardArea and processAreaSlow(r,list,now) then return true end
    local p=r.bardCC
    if p then
        local target
        for _,m in ipairs(list) do if m.id==p.id then target=m;break end end
        if not target or (p.kind=='mez' and focus and p.id==focus.id) then
            if p.issued then releaseSong(r) end
            r.bardCC=nil;return false
        end
        local e=r.bardControl[p.id]
        if p.issued then
            if not p.failed and not p.resisted and ((r:get({},'castready') or 0)>0 or now<p.verifyAt) then return true end
            local duration=num(TLO.Target.ID())==p.id and buffRemaining(r,p.kind,p.spell) or 0
            if duration>0 then
                if p.kind=='slow' then e.slowFailures=0 end
                rememberControl(r,e,p.kind,p.spell,duration,now)
                r:log('Bard '..p.kind..' confirmed id='..p.id..' duration_ms='..duration..
                    (p.kind=='mez' and ' refresh_lead_ms='..e.mezLead or ''))
            else
                e.nextTry=now+3500
                if p.kind=='slow' then
                    e.slowFailures=(e.slowFailures or 0)+1
                    local retry=p.resisted and math.min(8000,1000*e.slowFailures) or 2500
                    e.nextTry=now+retry
                    r:log('Bard slow unconfirmed id='..p.id..' target_id='..num(TLO.Target.ID())..
                        ' buffs_populated='..read(TLO.Target.BuffsPopulated())..' retry_ms='..retry..
                        ' reason='..(p.failed and 'immune' or p.resisted and 'resisted' or 'effect-not-observed')..
                        ' failures='..e.slowFailures)
                end
                if p.kind=='mez' then
                    e.failures=(e.failures or 0)+1
                    if e.failures>=2 or p.failed then
                        -- Only explicit immunity is permanent for this NPC.
                        -- Resists or a late buff cache get another chance.
                        e.mezRetryAt=now+15000;e.nextTry=now
                        r:log('Bard mez unconfirmed id='..p.id..'; checking slow before retry')
                    end
                end
            end
            -- Targeted songs repeat if not explicitly stopped. Never let a
            -- mezzing song continue after switching to the kill target.
            releaseSong(r);r:set({},'castready',0);r.bardCC=nil
            return true
        end
        if now>=p.deadline then e.nextTry=now+2000;r.bardCC=nil;return false end
        if num(TLO.Target.ID())~=p.id then return true end
        if (r:get({},'castready') or 0)>0 then return true end
        if p.kind=='mez' and e.brokenAt and now-e.brokenAt<500 then return true end
        local duration=buffRemaining(r,p.kind,p.spell)
        if duration>refreshLead(r,p.kind,p.spell) then rememberControl(r,e,p.kind,p.spell,duration,now);r.bardCC=nil;return false end
        if p.aa then
            p.verifyAt=now+1500
            markAttempt(r,p,p.verifyAt+2000)
            if not aa(r,'Dirge of the Sleepwalker',p.aa,p.id,math.huge,'single-add-mez') then
                r.bardLastCC[p.kind]=nil;e.nextTry=now+2000;r.bardCC=nil;return false
            end
        else
            if not known(r,p.spell) then e.nextTry=now+1000;r.bardCC=nil;return false end
            if p.kind=='slow' and Buffs.targetBlocked(p.spell) then e.nextTry=now+5000;r.bardCC=nil;return false end
            p.verifyAt=now+castTime(r,p.spell)+1000
            markAttempt(r,p,p.verifyAt+2000)
            queue(r,p.spell,p.kind=='mez' and 'single-add-mez' or 'encounter-slow',0)
        end
        r:log('Bard CC request kind='..p.kind..' id='..p.id..' ability='..tostring(p.spell or p.aa))
        return true
    end
    if read(TLO.Me.Standing())~='TRUE' then return false end
    local castingFor=r:get({},'castready') or 0
    if castingFor>0 and (#list<3 or castingFor<=12) then return false end
    local mez=r:get({},'mezsong');local slow=r:get({},'slowsong')
    if r.mezCapSpell~=mez then r.mezCapSpell=mez;r.mezCap=mezCap(r,mez) end
    local cap=r.mezCap or 0;local dirge=num(TLO.Me.AltAbility('Dirge of the Sleepwalker').ID())
    local function candidate(m)
        local e=r.bardControl[m.id] or {};r.bardControl[m.id]=e;e.name=m.name or e.name
        if not m.los or now<(e.nextTry or 0) then return nil end
        local isAdd=not focus or focus.id~=m.id
        e.mezPossible=false
        if isAdd and r:get({},'UseMez')==1 and not e.immune then
            local range=spellRange(r,TLO.Spell(tostring(mez)))
            local levelOK=cap==0 or m.level<=cap
            local gem=num(TLO.Me.Gem(tostring(mez))())
            local songPossible=levelOK and gem>0 and range>0 and m.dist<=range
            local aaPossible=false
            if dirge>0 then
                local aaSpell=read(TLO.Me.AltAbility('Dirge of the Sleepwalker').Spell.Name())
                if r.mezAACapSpell~=aaSpell then r.mezAACapSpell=aaSpell;r.mezAACap=mezCap(r,aaSpell) end
                local aaCap=r.mezAACap or 0
                local aaRange=spellRange(r,TLO.Me.AltAbility('Dirge of the Sleepwalker').Spell)
                aaPossible=(aaCap==0 or m.level<=aaCap) and aaRange>0 and m.dist<=aaRange
            end
            e.mezPossible=songPossible or aaPossible
            if now<(e.mezUntil or 0) then return nil end
            if now>=(e.mezRetryAt or 0) then
                -- Prefer the short cast AA if its own cap reaches this mob.
                if aaPossible and read(TLO.Me.AltAbilityReady('Dirge of the Sleepwalker')())=='TRUE' and
                    now>=((r.bardAANext or {})['Dirge of the Sleepwalker'] or 0) then
                    return {id=m.id,kind='mez',aa=dirge}
                end
                if songPossible and known(r,mez) then return {id=m.id,kind='mez',spell=mez} end
            end
            local reason=not levelOK and 'level-cap' or gem<=0 and 'not-memorized' or
                (range<=0 or m.dist>range) and 'range' or 'not-ready'
            local detail=reason..' mob_level='..m.level..' cap='..cap..' gem='..gem..' aa_cap='..(r.mezAACap or 0)
            if e.mezDiagnostic~=detail then
                e.mezDiagnostic=detail;r:log('Bard mez deferred id='..m.id..' '..detail..'; checking slow')
            end
        end
        if r:get({},'UseSlow')==1 and not e.slowImmune and now>=(e.slowUntil or 0) and known(r,slow) and
            m.dist<=spellRange(r,TLO.Spell(slow)) then
            return {id=m.id,kind='slow',spell=slow}
        end
    end
    -- Adds get control first; the actual kill target only ever gets slowed.
    local nextAction,fallback
    for _,m in ipairs(list) do
        if not focus or m.id~=focus.id then
            local action=candidate(m)
            if action and action.kind=='mez' then nextAction=action;break end
            fallback=fallback or action
        end
    end
    nextAction=nextAction or fallback
    if not nextAction and focus then nextAction=candidate(focus) end
    if castingFor==0 and (not nextAction or nextAction.kind~='mez') then
        local area=M.areaSlowChoice(r,focus,list)
        if area then
            stopMelee(r)
            if r.bardLastCC then r.bardLastCC.slow=nil end
            local cast=castTime(r,area.spell)
            r.bardArea={spell=area.spell,ids=area.ids,index=1,stage='cast',verifyAt=now+cast+1000,
                expires=now+cast+2000+#area.ids*2000}
            r.bardAreaNext=now+5000
            queue(r,area.spell,'safe-encounter-area-slow',0)
            r:log('Bard area slow request targets='..table.concat(area.ids,','))
            return true
        end
    end
    if not nextAction then return false end
    if castingFor>0 then
        -- Only interrupt a long ordinary song for a ready mez on a fresh
        -- add during a dangerous pack. Never interrupt a pending control
        -- cast or an almost-finished song just to recast a slow.
        if nextAction.kind~='mez' or not releaseSong(r) then return false end
        r:set({},'castready',0)
        r:log('Bard preempted ordinary song for urgent add mez id='..nextAction.id)
    end
    nextAction.deadline=now+2000;r.bardCC=nextAction
    if not focus or nextAction.id~=focus.id then stopMelee(r) end
    if num(TLO.Target.ID())~=nextAction.id then
        r:command({},'/squelch /target id '..nextAction.id)
        return true
    end
    return M.control(r,focus,list)
end
function M.engageFocus(r,focus)
    if r:get({},'UseMelee')~=1 then stopMelee(r);return false end
    if not focus then stopMelee(r);return false end
    if num(TLO.Target.ID())~=focus.id then
        stopMelee(r);r:command({},'/squelch /target id '..focus.id);return true
    end
    local range=(r:get({},'AutoCampRadius') or 60)+20
    -- Nearby melee engagement does not require spell line of sight, matching
    -- the tank. Camp controls positioning; keep range and assist gates here.
    if r:get({},'UseMelee')==1 and focus.dist<=range and focus.hp<=(r:get({},'AutoAssistAt') or 100) then
        if read(TLO.Me.Combat())~='TRUE' then r:command({},'/squelch /attack on');return true end
        if read(TLO.Stick.Status())=='OFF' then
            local stick=num(TLO.Target.MaxRangeTo())*0.8
            if stick>0 then r:command({},'/stick '..math.min(stick,25)..' moveback loose uw') end
        end
    end
    return false
end
function M.urgent(r)
    if (r:get({},'castready') or 0)>0 or read(TLO.Me.Invis())=='TRUE' or
        read(TLO.Me.Stunned())=='TRUE' or read(TLO.Me.State())=='STUN' or read(TLO.Me.State())=='FEIGN' then return false end
    local n,named=encounter(r,200)
    if n>=3 or named then
        local reason=named and 'incoming-named' or 'incoming-three-plus'
        -- Group crit/heal support and haste matter before the pull reaches
        -- the tank; these two AAs outrank an ordinary song refresh on entry.
        if aa(r,'Fierce Eye',3506,nil,math.huge,reason) then return true end
        if aa(r,'Quick Time',3702,nil,math.huge,reason) then return true end
    end
    return false
end
local function burn(r,slack)
    local n,named,seen=encounter(r)
    if not named and n<3 then return false end
    local reason=named and 'named' or 'three-plus-mobs'
    local id=num(TLO.Target.ID())
    local target=seen[id] and id or nil
    -- Group support first increases damage and healing before the encounter
    -- gets dangerous. Targeted damage AAs require an actual encounter NPC.
    for _,a in ipairs({{'Fierce Eye',3506},{'Quick Time',3702},{'Dance of Blades',359},
        {'Funeral Dirge',777,true},{'Bladed Song',669,true},{'Song of Stone',544,true}}) do
        if (not a[3] or target) and aa(r,a[1],a[2],a[3] and target or nil,slack,reason) then return true end
    end
    -- Preserve the existing epic and discipline, one action per safe slot.
    local epic=r:get({},'epicsword')
    local now=mq.gettime()
    r.bardAANext=r.bardAANext or {}
    if epic and epic~='NULL' and num(TLO.FindItem(epic).ID())>0 and
        read(TLO.Me.ItemReady(epic)())=='TRUE' and
        now>=(r.bardAANext[epic] or 0) and slack>num(TLO.FindItem(epic).CastTime.Raw())+1500 then
        r.bardAANext[epic]=now+3000
        if not releaseSong(r) then return false end
        r:log('Bard burn item='..epic..' reason='..reason)
        r:call('itemnow',epic);return true
    end
    if target and num(TLO.Me.PctEndurance())>20 and read(TLO.Me.CombatAbilityReady('Thousand Blades')())=='TRUE' and
        now>=(r.bardAANext['Thousand Blades'] or 0) and slack>1500 then
        r.bardAANext['Thousand Blades']=now+3000
        if not releaseSong(r) then return false end
        r:log('Bard burn discipline=Thousand Blades reason='..reason)
        r:call('discnow','Thousand Blades');return true
    end
    return false
end
-- Essential group buffs get the first available cast before expiry. The
-- remaining-time deadline includes the *next* song's cast budget, not only
-- the current song, so a later slot cannot hide an earlier deadline.
function M.scheduleCombat(r,downtime)
    if (r:get({},'castready') or 0)>0 then return false end
    local now=mq.gettime()
    if read(TLO.Me.Stunned())=='TRUE' or read(TLO.Me.State())=='STUN' then return false end
    if downtime and read(TLO.Me.Sitting())=='TRUE' then
        -- The legacy sitcheck only stands on movement or combat; when
        -- recovery completes at camp, stand so core support can resume.
        if num(TLO.Me.PctHPs())>=90 and num(TLO.Me.PctMana())>80 and num(TLO.Me.PctEndurance())>80
            and now>=(r.bardStandAt or 0) then
            r.bardStandAt=now+500
            r:set({},'enablesit',0)
            r:command({},'/stand')
            r:log('Bard recovered; standing to maintain core songs')
            return true
        end
        return false
    end
    if downtime and read(TLO.Me.Standing())~='TRUE' then return false end
    if not downtime and M.defense(r) then return true end
    r.songAttempts=r.songAttempts or {}
    local slow=r:get({},'slowsong')
    local targetId=num(TLO.Target.ID())
    local targetValid=targetId>0 and read(TLO.Target.Type())=='NPC' and num(TLO.Target.Distance())<150
    local slowEligible=not r.bardFocus and not downtime and targetValid and r:get({},'UseSlow')==1 and known(r,slow) and
        num(TLO.Target.Buff(slow).SpellID())==0 and not Buffs.targetBlocked(slow)
    local slowDue=slowEligible and now>=(r.songAttempts[slow] or 0)
    local newSlow=slowEligible and r.slowTarget~=targetId
    if newSlow then
        r.slowTarget=targetId
        r.slowNext=now+12000
        queue(r,slow,'initial-target-slow',0)
        return true
    end
    -- Aria, War March and Pulse are the core group's sustained support.
    local order={{'song3',1,true},{'song2',2,true},{'song5',3,true},{'song1',4,false},{'song4',5,false}}
    local bestCore,bestOther,earliestCore
    local deadlines={}
    local coreSlack=math.huge
    for _,entry in ipairs(order) do
        local spell=r:get({},entry[1])
        if spell and spell~='NULL' and num(TLO.Me.Gem(spell)())>0 then
            local remaining=num(TLO.Me.BuffDuration(spell).Raw())
            local time=castTime(r,spell)
            local slack=remaining-time
            local allowed=Buffs.songAllowed(spell)
            -- A core deadline still exists while its gem recovers or its
            -- last request is awaiting observation. Optional casts must not
            -- treat that temporary ineligibility as unlimited free time.
            if entry[3] and (remaining>0 or allowed) then
                coreSlack=math.min(coreSlack,slack)
                deadlines[#deadlines+1]={remaining=remaining,cast=time}
            end
            -- Do not retry a missing song before its prior request has had
            -- time to land; keep its deadline reserved during that guard.
            if known(r,spell) and allowed and now>=(r.songAttempts[spell] or 0) then
                local candidate={spell=spell,remaining=remaining,slack=slack,rank=entry[2]}
                if entry[3] and (not earliestCore or slack<earliestCore.slack or
                    (slack==earliestCore.slack and candidate.rank<earliestCore.rank)) then
                    earliestCore=candidate
                end
                if remaining<=math.max(5000,time+2500) then
                    local current=entry[3] and bestCore or bestOther
                    if not current or slack<current.slack or (slack==current.slack and candidate.rank<current.rank) then
                        if entry[3] then bestCore=candidate else bestOther=candidate end
                    end
                end
            end
        end
    end
    -- Optional work must leave time for every approaching core refresh,
    -- including back-to-back expirations, not just the first deadline.
    table.sort(deadlines,function(a,b) return a.remaining<b.remaining end)
    local reserved,optionalSlack=0,math.huge
    for _,deadline in ipairs(deadlines) do
        reserved=reserved+deadline.cast+500 -- normal inter-song guard
        optionalSlack=math.min(optionalSlack,deadline.remaining-reserved)
    end
    if bestCore and bestCore.slack<=coreSlack then queue(r,bestCore.spell,downtime and 'downtime-core' or 'core-expiry',bestCore.remaining);return true end
    if optionalSlack<=2500 and earliestCore and earliestCore.slack<=coreSlack then
        -- Do not idle into a collision of core expirations merely because
        -- there is currently no secondary song or item requesting a slot.
        queue(r,earliestCore.spell,'core-refresh-budget',earliestCore.remaining);return true
    end
    -- Keep essential songs warm while the puller is recovering, without
    -- touching targets or spending periodic combat-only bursts.
    if downtime then
        local regen=r:get({},'regensong')
        if known(r,regen) and now>=(r.songAttempts[regen] or 0) and num(TLO.Me.PctMana())>80 and groupNeedsRecovery(r) then
            if optionalSlack>castTime(r,regen)+750 then
                queue(r,regen,'downtime-regen',0);return true
            elseif earliestCore and earliestCore.slack<=coreSlack then
                queue(r,earliestCore.spell,'core-before-regen',earliestCore.remaining);return true
            end
        end
        return false
    end
    if r.bardEmergency then return false end -- core songs above still have priority
    if burn(r,optionalSlack) then return true end
    local burst=r:get({},'bmsong')
    if known(r,burst) and (r:get({},'bmsongtimer') or 0)==0 and optionalSlack>castTime(r,burst)+750 and
        num(TLO.Me.CurrentEndurance())>=num(TLO.Spell(burst).EnduranceCost()) then
        local reason=burstReason(r)
        if reason then
            queue(r,burst,reason,0)
            r:set({},'bmsongtimer','1m')
            return true
        end
    end
    if slowDue and now>=(r.slowNext or 0) and optionalSlack>castTime(r,slow)+750 then
        r.slowTarget=targetId;r.slowNext=now+12000
        queue(r,slow,'slow-retry',0)
        return true
    end
    if bestOther then
        if optionalSlack>castTime(r,bestOther.spell)+750 then
            queue(r,bestOther.spell,'secondary-expiry',bestOther.remaining);return true
        elseif earliestCore and earliestCore.slack<=coreSlack then
            -- Refresh a core song early if a secondary would consume its
            -- final safe casting window, rather than let it expire.
            queue(r,earliestCore.spell,'core-before-secondary',earliestCore.remaining);return true
        end
    end
    local item=r:get({},'darksword')
    if item and item~='NULL' and num(TLO.FindItem(item).ID())>0 and
       read(TLO.Me.ItemReady(item)())=='TRUE' and (r:get({},'darkswordtimer') or 0)==0 and
       Buffs.songAllowed("Item Benefit: Doben's Spry Sonata Rk. II") and
       num(TLO.Me.BuffDuration('Item Benefit: Doben\'s Spry Sonata Rk. II').Raw())<4000 and
       optionalSlack>math.max(4000,num(TLO.FindItem(item).CastTime.Raw())+1500) then
        local issued=r:call('songitem',item)
        if issued then
            r:log('Song item request='..item..' reason=core-buffs-have-time cast_time_ms='..
                num(TLO.FindItem(item).CastTime.Raw())..' core_slack_ms='..optionalSlack)
        end
        return issued
    end
    return false
end
function M.beforeSong(r,spell)
    local gem=tonumber(TLO.Me.Gem(spell)()) or 0
    local source='self'
    local remaining=read(TLO.Me.BuffDuration(spell).Raw())
    if spell==r:get({},'slowsong') or spell==r:get({},'mezsong') then
        source='target'
        remaining=read(TLO.Target.Buff(spell).Duration.Raw())
    end
    local time=read(TLO.Spell(spell).MyCastTime.Raw())
    r:trace('Song request='..spell..' gem='..gem..' remaining_ms='..remaining..' cast_time_ms='..time..' source='..source)
end
return M
