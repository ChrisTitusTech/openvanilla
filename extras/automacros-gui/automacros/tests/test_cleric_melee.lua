return function(setup,mock,eq)
    local Melee=require('automacros.cleric_melee')
    local Tank=require('automacros.tank')
    local Coord=require('automacros.coordination')
    local Buffs=require('automacros.buffs')
    local Cast=require('automacros.cast')
    local saved=mock.values
    mock.values={}
    local r=setup('clr')
    local safe={
        ['Me.ID']='1',['Me.PctHPs']='100',['Me.PctMana']='100',['Me.CurrentMana']='50000',
        ['Me.Standing']='TRUE',['Me.Combat']='FALSE',['Me.Casting.ID']='0',
        ['Me.XTarget']='1',['Me.XTargetSlots']='13',['Me.XTarget[4].ID']='500',
        ['Me.XTarget[4].TargetType']='Auto Hater',['Group.Members']='1',
        ['Group.Member[1].ID']='123',['Group.Member[1].PctHPs']='100',
        ['Spawn[id 123].Type']='PC',['Spawn[id 123].PctHPs']='100',
        ['Spawn[id 500].Type']='NPC',['Spawn[id 500].PctHPs']='70',
        ['Spawn[id 500].Distance']='15',['Spawn[id 500].Distance3D']='15',
        ['Spawn[id 500].TargetOfTarget.ID']='123',['Spawn[id 500].LineOfSight']='TRUE',
        ['Spawn[id 500].Targetable']='TRUE',['Spawn[id 500].Heading.Degrees']='0',
        ['Spawn[id 500].HeadingTo.Degrees']='0',['Target.ID']='500',['Target.MaxRangeTo']='20',
        ['Me.Inventory[primary].Damage']='100',['Zone.ID']='815',
    }
    local protection,remote,stacks=Tank.protectionSafe,Coord.remote,Buffs.selfStacks
    Tank.protectionSafe=function() return true end
    Coord.remote=function() return 500 end
    Buffs.selfStacks=function() return true end
    local function reset()
        mock.values={};for k,v in pairs(safe) do mock.values[k]=v end
        r.clericMelee=nil;r.clericDPSCast=nil
        r:set({},'UseMelee',1);r:set({},'ReturnToCamp',0);r:set({},'tankid',123)
        r:set({},'yaulpspell','NULL')
    end
    local function issued(before,line)
        for i=before+1,#mock.commands do if mock.commands[i]==line then return true end end
        return false
    end
    reset()
    local before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /attack on'),'melee starts behind a safe tank-controlled mob')
    assert(issued(before,'/face fast id 500'),'face the melee target')
    for _,change in ipairs({
        {'Me.PctHPs','80'},{'Spawn[id 123].PctHPs','80'},{'Group.Member[1].PctHPs','80'},
        {'Me.PctAggro','50'},{'Spawn[id 500].Named','TRUE'},{'Me.Invis','TRUE'},
        {'Spawn[id 500].TargetOfTarget.ID','1'},{'Spawn[id 500].Distance3D','50'},
        {'Spawn[id 500].LineOfSight','FALSE'},{'Me.PctMana','20'},
        {'Spawn[id 500].HeadingTo.Degrees','180'},
        {'Navigation.Active','TRUE'},{'AdvPath.Following','TRUE'},
        {'Group.Member[1].Hovering','TRUE'},{'Spawn[id 500].Dead','TRUE'}
    }) do
        reset();r.clericMelee={id=500,attack=true,stick=true}
        mock.values[change[1]]=change[2]
        before=#mock.commands;Melee.guard(r);Melee.tick(r)
        assert(issued(before,'/squelch /attack off'),'unsafe state drops autoattack: '..change[1])
        assert(issued(before,'/stick off'),'unsafe state drops movement: '..change[1])
        assert(not issued(before,'/squelch /attack on'),'unsafe state cannot reengage: '..change[1])
    end
    reset();r:set({},'UseMelee',0)
    before=#mock.commands;Melee.tick(r);eq(#mock.commands,before,'disabled mode leaves manual actions alone')
    reset();r.clericMelee={id=500,attack=true,stick=true};r:set({},'UseMelee',0)
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/squelch /attack off') and issued(before,'/stick off'),'toggle off releases owned actions')
    reset();mock.values['Spawn[id 500].HeadingTo.Degrees']='180'
    before=#mock.commands;Melee.tick(r)
    assert(not issued(before,'/squelch /attack on'),'never attack from frontal position')
    local positioned=false
    for i=before+1,#mock.commands do if mock.commands[i]:find(' behind moveback loose',1,true) then positioned=true end end
    assert(positioned,'request behind positioning with native stick')
    reset();mock.values['Me.Moving']='TRUE'
    before=#mock.commands;Melee.tick(r);eq(#mock.commands,before,'manual movement is not commandeered')
    reset();mock.values['Target.ID']='123'
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/squelch /target id 500'),'request authoritative target')
    assert(not issued(before,'/squelch /attack on'),'target confirmation precedes attack')
    reset();r.clericMelee={id=500,attack=true,stick=true}
    before=#mock.commands;r:command({},'/target id 123')
    assert(issued(before,'/squelch /attack off') and issued(before,'/stick off'),'healing retarget releases melee immediately')
    reset();mock.values['Me.Mount.ID']='10'
    local mount=r:get({},'mountitem')
    before=#mock.commands;Melee.tick(r)
    assert(issued(before,'/dismount'),'mounted cleric dismounts before melee')
    eq(r:get({},'mountitem'),mount,'saved mount choice retained')
    reset();r:set({},'ReturnToCamp',1);r:set({},'AutoCampZone',815)
    r:set({},'AutoCampY',0);r:set({},'AutoCampX',0);r:set({},'AutoCampZ',0);r:set({},'AutoCampRadius',30)
    mock.values['Me.Y']='0';mock.values['Me.X']='0';mock.values['Me.Z']='0'
    mock.values['Spawn[id 500].Y']='40';mock.values['Spawn[id 500].X']='0';mock.values['Spawn[id 500].Z']='0'
    before=#mock.commands;Melee.tick(r)
    assert(not issued(before,'/squelch /attack on'),'camp boundary prevents pursuit')
    reset();Coord.remote=function() return 0 end
    before=#mock.commands;Melee.tick(r);eq(#mock.commands,before,'pending Kill Last owner does not fall back')
    Coord.remote=function() return 500 end

    -- Yaulp runs at full mana, is paced, and does not recast an existing buff.
    reset();r:set({},'yaulpspell','Yaulp XVIII')
    mock.values['Me.Gem[Yaulp XVIII]']='8';mock.values['Me.SpellReady[Yaulp XVIII]']='TRUE'
    local auto=r.funcs.autocastmemorized
    local spells={}
    r.funcs.autocastmemorized=function(_,spell) spells[#spells+1]=spell end
    Melee.tick(r);eq(spells[#spells],'Yaulp XVIII','maintain Yaulp at full mana')
    mock.values['Me.Buff[Yaulp XVIII].ID']='99'
    local count=#spells;mock.time=mock.time+6000;Melee.tick(r);eq(#spells,count,'existing Yaulp is retained')
    r:set({},'nukeheal1','Contravention')
    mock.values['Me.Gem[Contravention]']='9';mock.values['Me.SpellReady[Contravention]']='TRUE'
    mock.values['Spell[Contravention].TargetType']='Single';mock.values['Spell[Contravention].Mana']='100'
    Melee.tick(r);eq(spells[#spells],'Contravention','memorized single-target damage is supplemental')
    r.funcs.autocastmemorized=auto
    -- Existing cast wait preempts an optional DPS spell for group healing.
    reset();r.clericDPSCast=true;mock.values['Me.Casting.ID']='99';mock.values['Group.Member[1].PctHPs']='70'
    before=#mock.commands
    eq(r:waitCast(1000),'CAST_INTERRUPTED','healing pressure interrupts supplemental spell')
    assert(issued(before,'/stopcast'),'interrupt optional DPS cast for healing')
    r.clericDPSCast=nil

    reset();mock.values['Melee.Enable']='TRUE'
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/melee off'),'native melee controller suspended while mode enabled')
    mock.values['Melee.Enable']='FALSE';r:set({},'UseMelee',0)
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/melee on'),'previous controller setting restored on disable')
    reset();mock.values['Me.Sitting']='TRUE'
    before=#mock.commands;Melee.guard(r)
    assert(issued(before,'/stand'),'stand before healing with sparse combat slots')
    reset();mock.values['Me.PctMana']='70';r:set({},'enablesit',0)
    before=#mock.commands;r:call('medtime')
    assert(not issued(before,'/sit'),'sparse XTarget combat never causes meditation sitting')
    eq(r:get({},'enablesit'),0,'combat meditation disabled without losing mana support')
    local G=require('automacros.gui')
    r.gui=G.new(r,'clr');r.gui.ready=true
    r:set({},'UseMelee',0);r.gui:apply('UseMelee',true)
    eq(r:get({},'UseMelee'),1,'cleric GUI enables mode')
    eq(mock.ini['General/UseMelee'],'1','mode is persisted through existing INI setting')
    r.gui:apply('UseMelee',false)
    eq(mock.ini['General/UseMelee'],'0','GUI disables and persists mode')

    -- Exercise the actual cleric main loop: all healing paths run before
    -- supplemental DPS, and any cast request consumes this pass.
    reset()
    local Survival=require('automacros.cleric_survival')
    local Catalog=require('automacros.ability_catalog')
    local critical,support,refresh,priority,puller,tick=
        Survival.critical,Survival.support,Catalog.refresh,Tank.priorityHeal,Tank.priorityPullerHeal,Melee.tick
    Survival.critical=function() return false end;Survival.support=function() return false end
    Catalog.refresh=function() return false end;Tank.priorityPullerHeal=function() return false end
    local called=0;Melee.tick=function() called=called+1 end
    local routines={}
    for _,name in ipairs({'tankchangecheck','configheal','extraheal','aggrocheck','healxt','healgroup','rezcheck','medtime','buffcheck','buffgroup'}) do
        routines[name]=r.funcs[name];r.funcs[name]=function() end
    end
    Tank.priorityHeal=function() return true end
    r:call('classmainloop');eq(called,0,'priority heal preempts optional melee')
    Tank.priorityHeal=function() return false end
    r.funcs.healgroup=function() r.counts.castRequests=r.counts.castRequests+1 end
    r:call('classmainloop');eq(called,0,'group heal cast preempts melee for the entire pass')
    r.funcs.healgroup=function() end
    r:call('classmainloop');eq(called,1,'quiet healing pass permits optional melee')
    for name,f in pairs(routines) do r.funcs[name]=f end
    Survival.critical,Survival.support,Catalog.refresh,Tank.priorityHeal,Tank.priorityPullerHeal,Melee.tick=
        critical,support,refresh,priority,puller,tick

    Tank.protectionSafe,Coord.remote,Buffs.selfStacks=protection,remote,stacks
    mock.values=saved
    print('PASS cleric opt-in melee, rear positioning, health/aggro/camp guards, target confirmation, heal retarget, Yaulp and DPS interruption')
end
