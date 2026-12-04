return function(setup,mock,eq)
    local Survival=require('automacros.cleric_survival')
    local Cast=require('automacros.cast')
    local Buffs=require('automacros.buffs')
    local Tank=require('automacros.tank')
    local saved,time=mock.values,mock.time
    local savedCast,savedAllowed,savedTank=Cast.aa,Buffs.aaAllowed,Tank.priorityHeal
    local values,attempts,result,confirm,allowed
    local function fresh(hp)
        mock.values={}
        local r=setup('clr')
        values={['Me.ID']='101',['Me.PctHPs']=tostring(hp or 35),['Me.PctMana']='50',
            ['Me.CombatState']='COMBAT',['Me.Standing']='TRUE',['Me.XTarget']='1',
            ['Me.XTargetSlots']='13',['Me.XTarget[1].ID']='99',['Target.ID']='123',
            ['Spawn[id 99].Type']='NPC',['Spawn[id 99].TargetOfTarget.ID']='123',
            ['Spawn[id 99].Distance']='10',['Spawn[id 123].PctHPs']='100',
            ['Group.Members']='0'}
        mock.values=values
        attempts={};result='CAST_SUCCESS';confirm=true;allowed=true
        r:set({},'tankid',123);r:set({},'healpoint',80)
        r.funcs.aanow=function() error('survival must not use interrupting/retargeting aanow') end
        return r
    end
    local function ready(id,castTime)
        values['Me.AltAbilityReady['..id..']']='TRUE'
        values['Me.AltAbility['..id..'].Spell.Name']='AA '..id
        values['Me.AltAbility['..id..'].Spell.CastTime.Raw']=tostring(castTime or 0)
    end
    Cast.aa=function(_,id)
        attempts[#attempts+1]=id
        if confirm then values['Me.AltAbilityReady['..id..']']='FALSE' end
        return result
    end
    Buffs.aaAllowed=function() return allowed end

    local r=fresh();ready(396);ready(798)
    eq(Survival.critical(r),true,'critical direct self-heal')
    eq(attempts[1],396,'Sanctuary preferred over mana recovery')
    eq(#attempts,1,'one activation per pulse')
    eq(values['Target.ID'],'123','tank target preserved')
    eq(Survival.critical(r),false,'successful activation paced')
    mock.time=mock.time+1500
    eq(Survival.critical(r),true,'next ready self-heal after pacing')
    eq(attempts[2],798,'Veturika available for low HP even with plenty of mana')

    for _,guard in ipairs({'Me.Casting.ID','Window[CastingWindow].Open','Me.Hovering',
                          'Me.Zoning','Me.Invis','Me.Stunned'}) do
        r=fresh();ready(396);values[guard]=guard=='Me.Casting.ID' and '123' or 'TRUE'
        eq(Survival.critical(r),false,'preserve busy/incapacitated state '..guard)
        eq(#attempts,0,'guard issues no AA')
    end
    r=fresh(0);ready(396);eq(Survival.critical(r),false,'dead cleric cannot activate')
    r=fresh(46);ready(396);eq(Survival.critical(r),false,'moderate HP does not spend critical heal')
    r=fresh();ready(396);values['Me.CombatState']='ACTIVE';values['Me.XTarget[1].ID']='0'
    eq(Survival.critical(r),false,'no automatic cooldown outside combat')
    r=fresh();ready(396,100);ready(798)
    eq(Survival.critical(r),true,'skip noninstant learned rank')
    eq(attempts[1],798,'instant fallback after noninstant rank')
    r=fresh();ready(396);values['Me.AltAbility[396].Spell.CastTime.Raw']=nil
    eq(Survival.critical(r),false,'unknown cast time fails closed')
    r=fresh();ready(396);allowed=false
    eq(Survival.critical(r),false,'stacking rejection does not spend cooldown')

    r=fresh(25);ready(2000);values['Me.PctAggro']='100'
    eq(Survival.critical(r),false,'hate alone is not melee pressure')
    values['Spawn[id 99].TargetOfTarget.ID']='101';values['Spawn[id 99].Distance']='80'
    eq(Survival.critical(r),false,'distant attacker does not spend melee absorption')
    values['Spawn[id 99].Distance']='10'
    eq(Survival.critical(r),true,'critical HP and nearby attacker unlock Armor')
    eq(attempts[1],2000,'veteran absorption chosen')
    r=fresh(35);ready(2000);ready(392);values['Spawn[id 99].TargetOfTarget.ID']='101'
    eq(Survival.critical(r),true,'melee proc available before veteran threshold')
    eq(attempts[1],392,'save Armor above 30 percent')
    r=fresh();ready(464);values['Me.PctAggro']='100';values['Me.PctMana']='7'
    eq(Survival.critical(r),false,'fade mana protected')
    values['Me.PctMana']='8'
    eq(Survival.critical(r),true,'fade remains last-resort high-aggro escape')

    r=fresh();ready(396);ready(798);result='CAST_NOTREADY';confirm=false
    eq(Survival.critical(r),false,'failed activation releases direct healing')
    eq(#attempts,1,'failure cannot waterfall through more AAs this pulse')
    eq(Survival.critical(r),false,'rapid failure retry suppressed')
    eq(#attempts,1,'rejected AA not spammed')
    mock.time=mock.time+1500;result='CAST_SUCCESS';confirm=true
    eq(Survival.critical(r),true,'different ready recovery can get a turn')
    eq(attempts[2],798,'failed Sanctuary held for fifteen seconds')
    mock.time=mock.time+15000
    eq(Survival.critical(r),true,'rejected ability may retry after backoff')
    eq(attempts[3],396,'original ability retried')
    r=fresh();ready(396);confirm=false
    eq(Survival.critical(r),false,'success message without cooldown is unconfirmed')

    for _,id in ipairs({38,1470,255}) do
        r=fresh(65);ready(id)
        eq(Survival.support(r),true,'sustained recovery candidate '..id)
        eq(attempts[1],id,'current activation ID')
    end
    r=fresh(100);ready(38);ready(1470);ready(255)
    eq(Survival.support(r),false,'healthy group saves recovery cooldowns')
    values['Group.Members']='2'
    values['Group.Member[1].ID']='123';values['Group.Member[1].PctHPs']='70'
    values['Group.Member[2].ID']='124';values['Group.Member[2].PctHPs']='70'
    values['Spawn[id 123].PctHPs']='70'
    eq(Survival.support(r),false,'hurt tank receives direct healing first')
    values['Spawn[id 123].PctHPs']='100';values['Group.Member[1].ID']='125'
    values['Group.Member[2].PctHPs']='40'
    eq(Survival.support(r),false,'critical group member blocks optional support')
    values['Group.Member[2].PctHPs']='70'
    eq(Survival.support(r),true,'multiple moderately hurt members unlock group recovery')
    eq(attempts[1],38,'group HoT preferred')
    r=fresh(65);ready(38);ready(1470);ready(255);result='CAST_NOTREADY';confirm=false
    eq(Survival.support(r),false,'failed optional support releases routine healing')
    eq(#attempts,1,'optional failures cannot chain several AA waits')
    eq(Survival.activate(r,38,'legacy-group-path'),false,'legacy path shares failure pacing')
    eq(#attempts,1,'legacy path cannot retry rejected AA in the same pulse')

    -- Exercise the real class loop, not just the isolated policy functions.
    r=fresh();ready(396)
    r.funcs.tankchangecheck=function() end;r.funcs.configheal=function() end
    local tankCalls=0
    Tank.priorityHeal=function() tankCalls=tankCalls+1;return true end
    r:call('classmainloop')
    eq(tankCalls,0,'critical self-save runs before tank healing')
    r=fresh();ready(396);result='CAST_NOTREADY';confirm=false
    tankCalls=0
    r.funcs.tankchangecheck=function() end;r.funcs.configheal=function() end
    r:call('classmainloop')
    eq(tankCalls,1,'failed self-save cannot starve tank healing')

    r=fresh(100);ready(1470)
    r:set({},'numoftargets',3);r:set({},'extrahealcasttime',0)
    r:call('extraheal')
    eq(attempts[1],1470,'hard-fight routine uses current Spire instead of legacy 1472')

    Cast.aa,Buffs.aaAllowed,Tank.priorityHeal=savedCast,savedAllowed,savedTank
    mock.values,mock.time=saved,time
    print('PASS cleric self-preservation priorities, cast/target safety, pressure, pacing and group triage')
end
