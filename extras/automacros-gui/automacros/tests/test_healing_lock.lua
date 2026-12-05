return function(setup,mock,eq)
    local saved=mock.values
    mock.values={}
    local r=setup('clr')
    local Tank=require('automacros.tank')
    local Survival=require('automacros.cleric_survival')
    local Catalog=require('automacros.ability_catalog')
    mock.values={['Me.ID']='101',['Me.PctHPs']='100',['Me.PctMana']='90',
        ['Me.CurrentMana']='50000',['Me.Casting.ID']='0',['Me.Combat']='FALSE',
        ['Me.XTarget']='1',['Me.XTarget[1].ID']='0',['Me.XTargetSlots']='20',
        ['Me.XTarget[4].ID']='500',['Me.XTarget[4].TargetType']='Auto Hater',['Spawn[id 500].Type']='NPC',
        ['Group.Members']='1',['Group.Member[1].ID']='123',['Group.Member[1].PctHPs']='30',
        ['Group.Member[1].Distance']='10',['Spawn[id 123].Type']='PC',
        ['Spawn[id 123].PctHPs']='30',['Spawn[id 123].Distance']='10',
        ['Me.Gem[Direct Remedy]']='2',['Me.SpellReady[Direct Remedy]']='FALSE',
        ['Me.GemTimer[Direct Remedy].Raw']='0',['Spell[Direct Remedy].Mana']='100',
        ['Me.AltAbilityReady[489]']='TRUE',['Me.AltAbilityReady[706]']='TRUE',
        ['Me.AltAbilityReady[Quiet Miracle]']='TRUE'}
    r:set({},'tankid',123);r:set({},'tankname','Tank');r:set({},'healpoint',80)
    r:set({},'grouphealpoint',75);r:set({},'remedyheal1','Direct Remedy')
    for _,key in ipairs({'patchheal','patchheal2','remedyheal2','bigheal1','bigheal2','groupfastheal'}) do r:set({},key,'NULL') end
    r:set({},'UseMelee',0)
    local funcs={}
    for _,key in ipairs({'tankchangecheck','configheal'}) do funcs[key]=r.funcs[key];r.funcs[key]=function() end end
    local priority,puller,critical,support,refresh=Tank.priorityHeal,Tank.priorityPullerHeal,Survival.critical,Survival.support,Catalog.refresh
    Tank.priorityHeal=function() return false end;Tank.priorityPullerHeal=function() return false end
    Survival.critical=function() return false end
    local optional=0
    Survival.support=function() optional=optional+1;return false end
    Catalog.refresh=function() optional=optional+1;return false end
    r.tankHealHold={id=123,deadline=mock.time-1}
    local before=#mock.commands
    r:call('classmainloop');r:call('classmainloop')
    eq(optional,0,'expired recovery wait never unlocks support/catalog actions at critical HP')
    eq(#mock.commands,before,'critical unready tank never falls through to Yaulp, mana or other upkeep')
    eq(r.clericHealingReason,'critical-tank','healing lock is visible')
    r:call('medtime');r:call('extraheal');r:call('promisedheal');r:call('rezcheck')
    eq(#mock.commands,before,'direct legacy entry points also respect the healing lock')
    local heals=0
    r.funcs.spellqueue=function(_,spell,id)
        eq(spell,'Direct Remedy','only direct heal selected');eq(id,123,'heal targets tank')
        heals=heals+1;return 'CAST_SUCCESS'
    end
    mock.values['Me.SpellReady[Direct Remedy]']='TRUE';r:call('classmainloop')
    eq(heals,1,'healing lock still allows ready direct healing')
    mock.values['Spawn[id 123].PctHPs']='75';mock.values['Group.Member[1].PctHPs']='75'
    eq(Tank.healingLock(r),true,'lock persists through partial tank recovery')
    mock.values['Spawn[id 123].PctHPs']='100';mock.values['Group.Member[1].PctHPs']='100'
    eq(Tank.healingLock(r),false,'health recovery releases the lock')
    mock.values['Spawn[id 500].Named']='TRUE'
    mock.values['Me.XTarget[4].Named']='TRUE';mock.values['Me.XTarget[4].Type']='NPC'
    mock.values['Me.XTarget[9].ID']='501';mock.values['Me.XTarget[9].TargetType']='Auto Hater';mock.values['Spawn[id 501].Type']='NPC'
    mock.values['Spawn[id 501].Named']='TRUE';mock.values['Me.XTarget']='2'
    mock.values['Me.XTarget[2].ID']='500';mock.values['Me.XTarget[2].TargetType']='Current Target'
    eq(Tank.namedCount(),2,'a manual duplicate cannot hide a later Auto Hater slot or inflate named count')
    local active,reason=Tank.healingLock(r)
    eq(active,true,'multiple named mobs trigger healing-only even before HP drops')
    eq(reason,'multiple-named','multiple named emergency is identified')
    mock.values['Spawn[id 123].PctHPs']='90';mock.values['Group.Member[1].PctHPs']='90'
    Tank.lockedHeal(r)
    eq(heals,2,'hard-fight direct fallback heals through the raised tank threshold')
    mock.values['Spawn[id 123].PctHPs']='100';mock.values['Group.Member[1].PctHPs']='100'
    mock.values['Me.XTarget[9].TargetType']='Current Target'
    eq(Tank.namedCount(),1,'unengaged named pin is not counted as an emergency add')
    mock.values['Me.XTarget[9].TargetType']='Auto Hater'
    mock.values['Spawn[id 501].Dead']='TRUE'
    eq(Tank.healingLock(r),false,'dead extra named does not leave the emergency latched')
    mock.values['Zone.ID']='829';mock.values['Spawn[id 501].Dead']='FALSE'
    mock.values['Spawn[id 500].CleanName']='Sergeant Voldeyen'
    mock.values['Spawn[id 501].CleanName']='Adjutant Skjell'
    mock.values['Me.XTarget[4].CleanName']='Sergeant Voldeyen'
    mock.values['Me.XTarget[9].CleanName']='Adjutant Skjell'
    mock.values['Plugin[MQ2SpawnMaster].IsLoaded']='TRUE';mock.values['SpawnMaster']='TRUE'
    mock.values['SpawnMaster.Search']='10'
    mock.values['Spawn[id 500].ID']='500';mock.values['Spawn[id 501].ID']='501'
    mock.values['SpawnMaster.HasSpawn[500]']='FALSE';mock.values['SpawnMaster.HasSpawn[501]']='FALSE'
    mock.values['Me.XTarget[9].Type']='NPC'
    eq(Tank.namedCount(),0,'two capitalized Kael trash mobs do not count as multiple named')
    eq(Tank.hardEncounter(r),false,'cleric hard-fight policy uses the same verified Kael classification')
    eq(Tank.healingLock(r),false,'healthy group is not locked out of optional actions by Kael trash names')
    mock.values['Spawn[id 500].CleanName']='Black Fang';mock.values['Spawn[id 501].CleanName']='Direfang'
    mock.values['SpawnMaster.HasSpawn[500]']='TRUE';mock.values['SpawnMaster.HasSpawn[501]']='TRUE'
    eq(Tank.healingLock(r),true,'two actual Kael rares still trigger the healing-only lock')
    mock.values['Spawn[id 123].PctHPs']='20';Tank.healingLock(r)
    mock.values['Me.XTarget']='0';mock.values['Me.XTarget[4].ID']='0';mock.values['Me.XTarget[9].ID']='0'
    eq(Tank.healingLock(r),false,'combat clear resets emergency recovery')
    Tank.priorityHeal,Tank.priorityPullerHeal,Survival.critical,Survival.support,Catalog.refresh=priority,puller,critical,support,refresh
    for key,f in pairs(funcs) do r.funcs[key]=f end
    mock.values=saved
    print('PASS independent healing-only lock, direct fallback, optional suppression, recovery hysteresis and multiple-named emergency')
end
