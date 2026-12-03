return function(setup,mock,eq)
    local Tank=require('automacros.tank')
    local r=setup('clr')
    local saved,time=mock.values,mock.time
    mock.values={['Me.ID']='101',['Me.PctHPs']='100',['Me.Casting.ID']='0',
        ['Me.XTarget']='1',['Me.XTarget[1].ID']='99',['Me.XTarget[1].Named']='FALSE',
        ['Spawn[id 123].PctHPs']='59',['Spawn[id 123].Distance']='10',
        ['Me.CurrentMana']='10000',['Me.Gem[Remedy]']='2',
        ['Me.SpellReady[Remedy]']='FALSE',['Me.GemTimer[Remedy].Raw']='500',
        ['Spell[Remedy].Mana']='100'}
    r:set({},'tankid',123);r:set({},'tankname','Tank');r:set({},'healpoint',80)
    for _,key in ipairs({'patchheal','patchheal2','remedyheal2','bigheal1','bigheal2'}) do r:set({},key,'NULL') end
    r:set({},'remedyheal1','Remedy')
    local heals=0
    r.funcs.spellqueue=function() heals=heals+1;return 'CAST_SUCCESS' end
    eq(Tank.priorityHeal(r,{}),true,'ordinary 59 percent tank waits for imminent fast heal')
    eq(heals,0,'recovering gem is not cast')
    local deadline=r.tankHealHold.deadline
    mock.time=mock.time+100;mock.values['Me.GemTimer[Remedy].Raw']='0'
    eq(Tank.priorityHeal(r,{}),true,'shared cooldown with zero gem timer is held briefly')
    eq(r.tankHealHold.deadline,deadline,'pulses cannot extend the hold forever')
    mock.time=deadline
    eq(Tank.priorityHeal(r,{}),false,'stuck gem cannot starve all fallback actions')
    mock.values['Me.XTarget']='0';mock.values['Me.XTarget[1].ID']='0'
    Tank.priorityHeal(r,{})
    eq(r.tankHealHold,nil,'combat clear resets recovery wait')
    mock.values['Me.XTarget']='1';mock.values['Me.XTarget[1].ID']='99'
    mock.values['Me.GemTimer[Remedy].Raw']='1801'
    eq(Tank.priorityHeal(r,{}),false,'long cooldown does not block fallback')
    mock.values['Me.GemTimer[Remedy].Raw']='500'
    mock.values['Me.CurrentMana']='99'
    eq(Tank.priorityHeal(r,{}),false,'unaffordable fast heal does not block fallback')
    mock.values['Me.CurrentMana']='10000'
    eq(Tank.priorityHeal(r,{}),true,'new wait allowed after combat reset')
    mock.time=mock.time+500;mock.values['Me.SpellReady[Remedy]']='TRUE'
    eq(Tank.priorityHeal(r,{}),true,'cast fast heal as soon as it becomes ready')
    eq(heals,1,'ready fast heal issued exactly once')
    eq(r.tankHealHold,nil,'successful heal resets hold')
    mock.values['Me.SpellReady[Remedy]']='FALSE';Tank.priorityHeal(r,{})
    mock.values['Spawn[id 123].PctHPs']='100';Tank.priorityHeal(r,{})
    eq(r.tankHealHold,nil,'health recovery releases hold')
    mock.values=saved;mock.time=time
    print('PASS ordinary cleric fast-heal recovery, bounded wait, mana guards and resets')
end
