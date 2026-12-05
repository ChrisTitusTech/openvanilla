-- Level-aware, learned-only selection. No casts are initiated by cataloging.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local read,num,yes=tlo.str,tlo.number,tlo.yes
local data=require('automacros.ability_catalog_data')
local M={data=data}
local function present(n) return n and n~='' and n~='NULL' end
local function base(n) return tostring(n):gsub(' Rk%. I+$','') end
local pairsWith={remedyheal2='remedyheal1',bigheal2='bigheal1',
    healnuke2='healnuke1',nukeheal2='nukeheal1'}
local keys={
    war={'bmdisc','missall','absorball','parryall','aeselfbuff','aehealhate','groupdodge','meleemit',
        'defenseac','groupac','taunt1','aeroar','taunt2','aehitall','shieldhit','endregen','waraura'},
    brd={'song1','song2','song3','song4','song5','bmsong','aurasong','regensong'},
    clr={'wardspell','remedyheal1','remedyheal2','patchheal','patchheal2','groupheal','groupfastheal',
        'yaulpspell','bigheal1','bigheal2','healnuke1','healnuke2','nukeheal1','nukeheal2','stunnuke',
        'promheal','GroupHPBuff','SelfBuff','TankBuff','GroupVieBuff','aurabuff1','aurabuff2',
        'DivineBuff','ReverseDS','SymbolBuff','GroupSymbolBuff','HPBuff'},
}
-- Public read-only role enumeration for live spellbook audits.
function M.roleKeys(cls)
    local result={}
    for _,key in ipairs(keys[cls] or {}) do result[#result+1]=key end
    return result
end
local gemKeys={brd={},clr={wardspell=true,remedyheal1=true,remedyheal2=true,patchheal=true,patchheal2=true,
    groupheal=true,groupfastheal=true,yaulpspell=true,bigheal1=true,healnuke1=true,promheal=true,DivineBuff=true}}
for _,k in ipairs(keys.brd) do gemKeys.brd[k]=true end

-- The client may contain a spell from a future level or an unlearned rank.
-- Book/CombatAbility is the authority; never use Spell.RankName alone.
function M.choose(cls,key,level,lookup,exclude,gemOnly,disabled)
    local family=data[cls][pairsWith[key] or key] or {}
    for _,row in ipairs(family) do
        local name,required=row[1],row[2]
        if required<=level and name~=exclude then
            for _,rank in ipairs({name..' Rk. III',name..' Rk. II',name}) do
                if not (disabled and disabled[rank]) and lookup(rank)>0 and
                    (not gemOnly or gemOnly(rank)>0) then return rank end
            end
        end
    end
end
function M.names(cls,key)
    local names={}
    for _,row in ipairs(data[cls][key] or {}) do names[#names+1]=row[1] end
    return names
end
-- Yaulp AAs are wrappers, not the lasting buff. Resolve native SPA 470
-- Trigger[1] and compare the resulting learned spell with the spellbook.
function M.chooseYaulp(r)
    local best=M.choose('clr','yaulpspell',num(TLO.Me.Level()),function(n) return num(TLO.Me.Book(n)()) end)
    local wrapper=read(TLO.Me.AltAbility(489).Spell.Name())
    local effect
    if num(TLO.Me.AltAbility(489).ID())>0 and present(wrapper) then
        effect=read(TLO.Spell(wrapper).Trigger(1).Name())
        if not present(effect) and wrapper:match('^Yaulp[ %u]*$') and not wrapper:find('Yaulping',1,true) then effect=wrapper end
    end
    local function strength(name)
        if not present(name) then return 0 end
        local family=base(name)
        for i,row in ipairs(data.clr.yaulpspell) do
            if row[1]==family then
                local rank=name:find('Rk. III',1,true) and 3 or name:find('Rk. II',1,true) and 2 or 1
                return (#data.clr.yaulpspell-i+1)*10+rank
            end
        end
        return 0
    end
    if present(effect) and strength(effect)>=strength(best) then return effect,true,wrapper end
    if present(best) then return best,false,wrapper end
    -- Older clients may expose a directly cast buff rather than a wrapper.
    if present(effect) then return effect,true,wrapper end
    return nil,false,wrapper
end
local function pick(r,cls,key)
    local level=num(TLO.Me.Level())
    if cls=='clr' then
        if key=='yaulpspell' then
            local spell,aa=M.chooseYaulp(r)
            if aa then return end
            return spell
        end
        if key=='aurabuff2' and num(TLO.Me.AltAbility('Spirit Mastery').ID())<=0 then return end
    end
    local lookup=function(n) return num(TLO.Me[cls=='war' and 'CombatAbility' or 'Book'](n)()) end
    local gemOnly=cls~='war' and gemKeys[cls][key] and r:get({},'BringYourOwnSpells')==1 and
        function(n) return num(TLO.Me.Gem(n)()) end or nil
    local exclusion=pairsWith[key] and base(r:get({},pairsWith[key])) or nil
    local disabled=cls=='war' and r.warrior and r.warrior.disabled or nil
    if cls=='brd' and key=='song1' then
        if num(TLO.FindItem('Darkened Breath of Harmony').ID())>0 then
            local arcane=M.choose(cls,'arcane',level,lookup,nil,gemOnly)
            if arcane then return arcane end
        end
        return M.choose(cls,key,level,lookup,nil,gemOnly) or M.choose(cls,'arcane',level,lookup,nil,gemOnly)
    end
    if cls=='clr' and key=='patchheal' then
        return M.choose(cls,'ref_DichoHeal',level,lookup,nil,gemOnly) or M.choose(cls,key,level,lookup,nil,gemOnly)
    end
    if cls=='clr' and key=='patchheal2' then
        local first=base(r:get({},'patchheal'))
        for _,row in ipairs(data.clr.ref_DichoHeal) do
            if first==row[1] then return M.choose(cls,key,level,lookup,nil,gemOnly) end
        end
        return
    end
    if cls=='clr' and key=='aurabuff1' then
        local absorb=M.choose(cls,key,level,lookup)
        if absorb and base(absorb)~='Aura of the Pious' and base(absorb)~='Aura of the Zealot' then return absorb end
        return M.choose(cls,'aurabuff2',level,lookup) or absorb
    end
    if cls=='clr' and key=='aurabuff2' then
        local first=base(r:get({},'aurabuff1'))
        for _,row in ipairs(data.clr.aurabuff2) do
            if row[1]==first then return M.choose(cls,'aurabuff1',level,lookup) end
        end
        return M.choose(cls,key,level,lookup)
    end
    return M.choose(cls,key,level,lookup,exclusion,gemOnly,disabled)
end
local auraNames={['Aura of the Reverent']='Reverent Aura',['Aura of the Persistent']='Persistent',
    ['Bastion of Divinity']='Bastion of Divinity'}
local function derived(r,cls,key,name)
    if cls~='clr' then return end
    if key=='GroupHPBuff' or key=='GroupSymbolBuff' then
        r:set({},'GroupBuff',r:get({},r:get({},'usedruid')==1 and 'GroupSymbolBuff' or 'GroupHPBuff'))
    elseif key=='aurabuff1' or key=='aurabuff2' then
        local aura=base(name)
        r:set({},key=='aurabuff1' and 'cleanaura1' or 'cleanaura2',auraNames[aura] or aura)
    elseif key=='patchheal2' then
        if present(name) then r:set({},'patchhealpoint',44);r:set({},'patchheal2point',34) end
    elseif key=='stunnuke' then
        local cap=0
        for i=1,present(name) and 12 or 0 do
            local prefix=TLO.Spell(name)
            if num(prefix.Attrib(i)())==21 then
                cap=math.max(cap,num(prefix.Max(i)()))
            end
        end
        r:set({},'StunLevel',cap)
    end
end
function M.select(r,cls,key)
    local name=pick(r,cls,key) or 'NULL'
    r:set({},key,name)
    derived(r,cls,key,name)
    if present(name) then r:log('Ability catalog '..cls..' '..key..'='..name) end
    return name
end
local function gemLimit(r,cls,key)
    local limit=num(TLO.Me.NumGems())
    if cls=='clr' then
        -- Shared spellqueue needs the final gem for temporary buff/cure
        -- casts. Promised/Divine reserve additional gems only when learned.
        limit=limit-1
        if key~='promheal' and key~='DivineBuff' then
            if (r:get({},'usepromheals')==1 or r:get({},'DivineBuffOn')==1) and pick(r,cls,'promheal') then limit=limit-1 end
            if r:get({},'DivineBuffOn')==1 and pick(r,cls,'DivineBuff') then limit=limit-1 end
        end
    end
    return limit
end
function M.mem(r,key,gem,cls)
    local name=r:get({},key)
    if not present(name) or gem<1 or gem>gemLimit(r,cls,key) or
       r:get({},'BringYourOwnSpells')==1 or num(TLO.Me.Book(name)())<=0 then return false end
    if read(TLO.Me.Gem(gem).Name())~=name then r:call('memspells',name,gem) end
    return num(TLO.Me.Gem(name)())>0
end
-- Stable manual hotkeys for modern clerics. Each role selects its newest
-- learned spell, falling back through older versions of that spell family.
-- mem() protects the temporary buff and enabled Divine/Promised gems.
function M.setupClericCombat(r)
    local roles={'wardspell','remedyheal1','remedyheal2','patchheal','patchheal2',
        'groupheal','groupfastheal','bigheal1','healnuke1','yaulpspell'}
    for gem,key in ipairs(roles) do
        M.select(r,'clr',key)
        M.mem(r,key,gem,'clr')
    end
    for _,key in ipairs({'bigheal2','healnuke2'}) do M.select(r,'clr',key) end
end

local function configuredGem(r,key)
    if key=='promheal' then return r:get({},'usepromheals')==1 or r:get({},'DivineBuffOn')==1 end
    if key=='DivineBuff' then return r:get({},'DivineBuffOn')==1 end
    return true
end
local function idle()
    return num(TLO.Me.XTarget())==0 and num(TLO.Me.XTarget(1).ID())==0 and read(TLO.Me.CombatState())~='COMBAT' and
        not yes(TLO.Me.Combat()) and not yes(TLO.Me.Moving()) and not yes(TLO.Me.Invis()) and
        not yes(TLO.Me.Stunned()) and not yes(TLO.Me.Hovering()) and not yes(TLO.Me.Zoning()) and
        read(TLO.Me.State())~='FEIGN' and num(TLO.Me.Casting.ID())==0
end
-- Publish the resolved *learned* sustained defense. Actors observers can
-- query one exact rank rather than repeatedly expanding every RankName
-- (which scans the client's AA and spell tables).
function M.warDefenseName(r)
    local name=r:get({},'meleemit')
    -- The outer Actors query independently verifies CombatAbility[name].
    -- Keep the TLO callback pure; do not recurse into macro expansion.
    return present(name) and name or 'NULL'
end
function M.stopWarDefense(r)
    if r.warDefenseTLORegistered and type(mq.RemoveTopLevelObject)=='function' then
        mq.RemoveTopLevelObject('AutoLuaWarDefense')
    end
    r.warDefenseTLORegistered=nil
end
function M.complete(r,cls)
    if cls=='war' and r.warDefenseTLORegistered==nil then
        r.warDefenseTLORegistered=type(mq.AddTopLevelObject)=='function' and
            mq.AddTopLevelObject('AutoLuaWarDefense',function(_) return 'string',M.warDefenseName(r) end) or false
    end
    r.catalogProgress={level=num(TLO.Me.Level()),nextScan=mq.gettime()+60000,slots={}}
    for _,key in ipairs(keys[cls]) do
        local name=r:get({},key)
        if present(name) and cls~='war' and gemKeys[cls][key] and configuredGem(r,key) then
            local gem=num(TLO.Me.Gem(name)())
            if gem>0 then r.catalogProgress.slots[key]=gem end
        end
    end
end
-- Refresh only on safe downtime. A new spell replaces its own old gem, never
-- an unrelated spell. If no gem was owned, use a genuinely empty one.
function M.refresh(r,cls)
    M.inventoryTick(r,cls)
    local s=r.catalogProgress
    if not s or not idle() then return false end
    local level,now=num(TLO.Me.Level()),mq.gettime()
    if level==s.level and now<s.nextScan and not s.pending then return false end
    if not s.pending then
        s.pending=1;s.level=level;s.nextScan=now+60000
        if cls=='clr' and num(TLO.Me.NumGems())>1 then
            r:set({},'spellmisc',num(TLO.Me.NumGems()));r:set({},'spellslots',num(TLO.Me.NumGems())-1)
        end
    end
    for i=s.pending,#keys[cls] do
        local key=keys[cls][i]
        local old=r:get({},key)
        local name=pick(r,cls,key)
        s.pending=i+1
        local needsGem=cls~='war' and gemKeys[cls][key] and configuredGem(r,key) and present(name) and
            num(TLO.Me.Gem(name)())==0 and r:get({},'BringYourOwnSpells')~=1
        if present(name) and (name~=old or needsGem) then
            local replace=true
            if cls~='war' and gemKeys[cls][key] and configuredGem(r,key) then
                local gem=num(TLO.Me.Gem(name)())
                if gem==0 and r:get({},'BringYourOwnSpells')~=1 then
                    local slot=present(old) and num(TLO.Me.Gem(old)()) or 0
                    local limit=gemLimit(r,cls,key)
                    if slot>limit then slot=0 end
                    if slot==0 then
                        for j=1,limit do
                            if not present(read(TLO.Me.Gem(j).Name())) then slot=j;break end
                        end
                    end
                    if slot>0 then
                        r:call('memspells',name,slot)
                        gem=num(TLO.Me.Gem(name)())
                    end
                end
                replace=gem>0
                if replace then
                    s.slots[key]=gem
                    if key=='promheal' then r:set({},'promgem',gem)
                    elseif key=='DivineBuff' then r:set({},'divinegem',gem) end
                end
            end
            if replace then
                r:set({},key,name);derived(r,cls,key,name)
                r:log('Ability upgrade '..cls..' '..key..': '..tostring(old)..' -> '..name)
                return true
            end
        elseif not present(name) and present(old) and (key=='yaulpspell' or key=='aurabuff2' or key=='patchheal2') then
            r:set({},key,'NULL')
        end
    end
    s.pending=nil
    return false
end
-- Complete learned inventory, accumulated in small idle-only batches.
-- AA lookups by name iterate the owned AA list internally, so never scan the
-- entire client AA dictionary on startup or on a combat pulse.
local function saveInventory(r,cls,state)
    local paths={r.logPath or '',r.fallbackLog or ''}
    local records={'class\tlevel\tkind\tname\tslot_or_id\trank_or_skill\tmin_level\tcap_or_max_rank\n'}
    for _,kind in ipairs({'book','disc','skills','aa'}) do
        local names={}
        for name in pairs(state[kind]) do names[#names+1]=name end
        table.sort(names)
        for _,name in ipairs(names) do
            local value=state[kind][name]
            local id,rank,minlevel,cap='','','',''
            if kind=='aa' then id,rank,minlevel,cap=value.id,value.rank,value.level,value.maxRank
            elseif kind=='skills' then
                local meta=state.skillProgression[name] or {}
                rank,minlevel,cap=value,meta.minLevel or '',meta.cap or ''
            else id=value end
            records[#records+1]=table.concat({cls:upper(),state.level,kind,name,id,rank,minlevel,cap},'\t')..'\n'
        end
    end
    local unlearned={}
    for name in pairs(state.skillProgression) do
        if not state.skills[name] then unlearned[#unlearned+1]=name end
    end
    table.sort(unlearned)
    for _,name in ipairs(unlearned) do
        local meta=state.skillProgression[name]
        records[#records+1]=table.concat({cls:upper(),state.level,'skill_unlearned',name,'',0,meta.minLevel,meta.cap},'\t')..'\n'
    end
    for _,log in ipairs(paths) do
        if log~='' then
            local path=log:gsub('%.log$','_abilities.tsv')
            if path~=log then
                local f=io.open(path..'.tmp','w')
                if f then
                    local ok=f:write(table.concat(records));local closed=f:close()
                    if ok and closed and os.rename(path..'.tmp',path) then return path end
                    os.remove(path..'.tmp')
                end
            end
        end
    end
end

function M.inventoryTick(r,cls)
    if not idle() then return end
    local now,level=mq.gettime(),num(TLO.Me.Level())
    local state=r.catalogInventoryScan
    if not state or (state.done and (state.level~=level or now>=state.nextScan)) then
        state={level=level,phase=1,index=1,next=now,book={},disc={},skills={},skillProgression={},aa={}}
        r.catalogInventoryScan=state
    end
    if state.done or now<state.next then return end
    state.next=now+1000
    local phases={
        {name='book',limit=1280,batch=64,read=function(i)
            local n=read(TLO.Me.Book(i).Name())
            if present(n) then return n,i end
        end},
        {name='disc',limit=400,batch=64,read=function(i)
            local n=read(TLO.Me.CombatAbility(i).Name())
            if present(n) then return n,i end
        end},
        {name='skills',limit=100,batch=32,read=function(i)
            local prefix=TLO.Skill(i)
            local n=read(prefix.Name())
            if present(n) then
                local value=num(TLO.Me.Skill(i)())
                local minLevel=num(prefix.MinLevel(cls:upper())())
                if value>0 or (minLevel>0 and minLevel<=130) then
                    state.skillProgression[n]={minLevel=minLevel,cap=num(prefix.SkillCap())}
                end
                if value>0 then return n,value end
            end
        end},
    }
    local aa=require('automacros.aa_name_candidates')
    phases[4]={name='aa',limit=#aa,batch=24,read=function(i)
        local n=aa[i];local id=num(TLO.Me.AltAbility(n).ID())
        if id>0 then return n,{id=id,rank=num(TLO.Me.AltAbility(n).Rank()),
            level=num(TLO.Me.AltAbility(n).MinLevel()),maxRank=num(TLO.Me.AltAbility(n).MaxRank())} end
    end}
    local phase=phases[state.phase]
    for i=state.index,math.min(phase.limit,state.index+phase.batch-1) do
        local name,value=phase.read(i)
        if name then state[phase.name][name]=value end
    end
    state.index=state.index+phase.batch
    if state.index>phase.limit then state.phase=state.phase+1;state.index=1 end
    if state.phase>#phases then
        state.done=true;state.nextScan=now+300000
        r.catalogKnown={book=state.book,disc=state.disc,skills=state.skills,skillProgression=state.skillProgression,aa=state.aa}
        local path=saveInventory(r,cls,state)
        if path then r:log('Learned inventory saved: '..path) end
        local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
        r:log(string.format('Learned inventory %s level %d: %d spells, %d disciplines, %d skills, %d AAs',
            cls,state.level,count(state.book),count(state.disc),count(state.skills),count(state.aa)))
    end
end
return M
