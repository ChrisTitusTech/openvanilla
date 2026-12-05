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
    eq(Tank.priorityHeal(r,{}),false,'zero timer with false readiness gives fallback a chance immediately')
    eq(r.tankHealHold,nil,'unproven recovery does not retain a hold')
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
    local bounded=r.tankHealHold.deadline
    mock.time=bounded+1
    eq(Tank.priorityHeal(r,{}),false,'positive timer stuck beyond deadline releases fallback')
    eq(Tank.priorityHeal(r,{}),false,'expired hold cannot restart on the next pulse')
    eq(r.tankHealHold.deadline,bounded,'expired hold retains its original deadline')
    mock.time=mock.time+500;mock.values['Me.SpellReady[Remedy]']='TRUE'
    eq(Tank.priorityHeal(r,{}),true,'cast fast heal as soon as it becomes ready')
    eq(heals,1,'ready fast heal issued exactly once')
    eq(r.tankHealHold,nil,'successful heal resets hold')
    mock.values['Me.SpellReady[Remedy]']='FALSE';Tank.priorityHeal(r,{})
    mock.values['Spawn[id 123].PctHPs']='100';Tank.priorityHeal(r,{})
    eq(r.tankHealHold,nil,'health recovery releases hold')
    -- The first gem may become unavailable between the ready check and
    -- activation; another ready direct heal must still get a chance.
    mock.values['Spawn[id 123].PctHPs']='30';mock.values['Me.SpellReady[Remedy]']='TRUE'
    mock.values['Me.Gem[Second Remedy]']='3';mock.values['Me.SpellReady[Second Remedy]']='TRUE'
    mock.values['Spell[Second Remedy].Mana']='100';r:set({},'remedyheal2','Second Remedy')
    local requests={}
    r.funcs.spellqueue=function(_,spell)
        requests[#requests+1]=spell
        return spell=='Remedy' and 'CAST_NOTREADY' or 'CAST_SUCCESS'
    end
    eq(Tank.priorityHeal(r,{}),true,'ready second direct heal survives a readiness race')
    eq(requests[1],'Remedy','first direct heal attempted')
    eq(requests[2],'Second Remedy','fallback direct heal attempted in same pass')
    mock.values=saved;mock.time=time
    print('PASS ordinary cleric fast-heal recovery, bounded wait, mana guards and resets')
end
