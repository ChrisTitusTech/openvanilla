return function(setup,mock,eq)
    local saved,savedClass=mock.values,mock.class
    mock.values={}
    local monk=setup('mnk')
    monk:set({},'MonkUseAbilities',0);monk:set({},'AutoPull',0)
    local M=require('automacros.mnk')
    mock.values={['Me.PctHPs']='100',['Me.CurrentHPs']='10000',['Me.MaxHPs']='10000',
        ['Me.Standing']='TRUE',['Me.Casting.ID']='0',['Me.CurrentEndurance']='10000'}
    local s=monk.monk
    local a={kind='disc',name='Test Burn',cast=0,ready=function() return true end}
    local at=mock.time
    s.abilityPending={ability=a,requested=at,slot=true,deadline=at+2500}
    M.event_abilityreject(monk,'You cannot use this discipline while recovering.')
    eq(s.abilityPending.rejection,'You cannot use this discipline while recovering.','client rejection attributed to pending disc')
    mock.time=at+1100;M.classmainloop(monk)
    assert(s.abilityPending,'delayed activation not prematurely abandoned at one second')
    mock.time=at+2600;M.classmainloop(monk)
    eq(s.abilityPending,nil,'unconfirmed burn clears after bounded confirmation window')
    assert(s.abilityRetry[a.name]>=mock.time+12000,'failed burn receives longer cooldown backoff')
    assert(table.concat(monk.messages,'\n'):find('rejection=You cannot',1,true),'rejection is included in failure diagnostic')
    s.abilityPending={ability=a,requested=mock.time,slot=true,deadline=mock.time+2500}
    mock.values['Me.ActiveDisc.Name']='Test Burn';M.classmainloop(monk)
    eq(s.lastAbility,'Test Burn','active discipline confirms delayed activation')

    mock.values={}
    local bard=setup('brd')
    local B=require('automacros.bard')
    mock.values={['Me.Standing']='TRUE',['Me.Casting.ID']='0',['Target.ID']='500',
        ['Target.BuffsPopulated']='TRUE',['Target.Slowed.SpellID']='0'}
    local mob={id=500,hp=100,dist=20,los=true,level=100}
    local function pending()
        bard.bardArea=nil
        bard.bardControl={[500]={}}
        bard.bardLastCC={slow={id=500,expires=mock.time+5000}}
        bard.bardCC={id=500,kind='slow',spell='Test Slow',issued=true,verifyAt=mock.time+5000}
        bard:set({},'castready',50)
    end
    pending()
    B.resisted(bard,'Your target resisted the Other Spell spell.','Other Spell')
    eq(bard.bardCC.resisted,nil,'unrelated resist does not alter slow attempt')
    B.resisted(bard,'Your target resisted the Test Slow spell.','Test Slow')
    eq(bard.bardCC.resisted,true,'explicit matching resist captured')
    B.control(bard,mob,{mob})
    eq(bard.bardCC,nil,'explicit resist releases cast/verify wait promptly')
    eq(bard:get({},'castready'),0,'failed slow does not hold stale song timer')
    eq(bard.bardControl[500].slowImmune,nil,'resist is retryable, not permanent immunity')
    eq(bard.bardControl[500].nextTry,mock.time+1000,'first resisted slow gets bounded faster retry')
    pending();B.slowFailure(bard);B.control(bard,mob,{mob})
    eq(bard.bardControl[500].slowImmune,true,'explicit immunity remains permanent for this tracked NPC')
    eq(bard.bardCC,nil,'immunity stops verification promptly')
    mock.values,mock.class=saved,savedClass
    print('PASS monk delayed burn confirmation/rejection backoff and bard scoped resist/immune handling')
end
