return function(setup,mock,eq)
    local Buffs=require('automacros.buffs')
    local saved=mock.values
    mock.values={}
    local clr=setup('clr')
    local spell='Unified Hand of Surety Rk. II'
    local surety='Surety Rk. II'
    local piety='Benediction of Piety Rk. II'
    local p='Spell['..spell..']'
    local q='Spell['..surety..']'
    local b='Spell['..piety..']'
    mock.values={['Me.ID']='1',['Target.ID']='1',['Spawn[id 1].ID']='1',
        ['Me.Book['..spell..']']='1',['Me.Gem['..spell..']']='13',['Me.SpellReady['..spell..']']='TRUE',
        ['Me.Casting.ID']='0',
        [p..'.Mana']='7766',[p..'.Stacks']='TRUE',[p..'.NumEffects']='2',
        [p..'.Attrib[1]']='374',[p..'.Attrib[2]']='374',
        [p..'.Trigger[1].Name']=piety,[p..'.Trigger[2].Name']=surety,
        [q..'.Beneficial']='TRUE',[q..'.Duration.TotalSeconds']='9000',[q..'.Stacks']='FALSE',
        [b..'.Beneficial']='TRUE',[b..'.Duration.TotalSeconds']='9000',[b..'.Stacks']='TRUE',
        ['Me.Buff[=Assurance].ID']='55160'}
    clr:set({},'GroupBuff',spell);clr:set({},'SelfBuff','NULL')
    clr:set({},'GroupBuffRecast',0);clr:set({},'BuffRecastTimer',0)
    eq(Buffs.needed(spell,1),false,'Assurance blocks Surety component even if wrapper stacks')
    local before=#mock.commands
    clr:call('buffcheck')
    for i=before+1,#mock.commands do assert(not mock.commands[i]:find(spell,1,true),'blocked Unified Hand must not cast') end
    eq(clr:call('buffqueue',spell,1),'CAST_SKIPPED','direct buff queue also protects self')
    -- A different recipient may still need the group buff, even if the
    -- caster already has stronger Assurance.
    mock.values['Target.ID']='123';mock.values['Target.BuffsPopulated']='TRUE'
    mock.values[q..'.StacksTarget']='TRUE';mock.values[b..'.StacksTarget']='TRUE'
    eq(Buffs.needed(spell,123),true,'eligible recipient independent of caster stacking')
    eq(Buffs.needed(spell,456),false,'never use the wrong target buff cache')
    mock.values['Target.BuffsPopulated']='FALSE'
    eq(Buffs.needed(spell,123),false,'unknown cache does not authorize a routine buff')
    mock.values['Target.BuffsPopulated']='TRUE';mock.values[q..'.StacksTarget']='FALSE'
    eq(Buffs.needed(spell,123),false,'stronger target component blocks wrapper')
    mock.values[q..'.StacksTarget']='TRUE'
    mock.values['Target.Buff[='..surety..'].SpellID']='43137'
    eq(Buffs.needed(spell,123),true,'missing compatible component can still land')
    mock.values['Target.Buff[='..piety..'].SpellID']='43092'
    eq(Buffs.needed(spell,123),false,'both exact effects present')
    mock.values['Target.Buff[='..surety..'].SpellID']=nil;mock.values['Target.Buff[='..piety..'].SpellID']=nil
    local original=clr.funcs.spellqueue;local calls=0
    clr.funcs.spellqueue=function(_,name,id,check)
        eq(name,spell,'selected group buff');eq(id,123,'cast on member who needs it, not caster or tank')
        eq(check,1,'request final pre-cast stack check');calls=calls+1;return 'CAST_TAKEHOLD'
    end
    clr:set({},'GroupBuffRecast',1);clr.groupBuffTarget=123
    clr:set({},'BuffRecastTimer',0);clr:set({},'bufftimer',0)
    clr:call('buffcheck');eq(calls,1,'group buff for needy member')
    eq(clr:call('buffqueue',spell,123),'CAST_SKIPPED','unexpected server take-hold is paced')
    mock.time=mock.time+59999
    eq(clr:call('buffqueue',spell,123),'CAST_SKIPPED','do not retry during backoff')
    mock.time=mock.time+1
    eq(clr:call('buffqueue',spell,123),'CAST_TAKEHOLD','reevaluate after bounded backoff')
    eq(calls,2,'exactly one retry after backoff')
    clr.funcs.spellqueue=original
    -- Recheck at the actual cast boundary, even after memorizing.
    mock.values['Target.ID']='1';mock.values[q..'.Stacks']='TRUE';mock.values['Me.Gem['..spell..']']='0'
    clr.funcs.memspells=function()
        mock.values['Me.Gem['..spell..']']='13';mock.values[q..'.Stacks']='FALSE'
    end
    eq(clr:call('buffqueue',spell,1),'CAST_SKIPPED','stronger buff arriving during memorization prevents cast')
    local heal='Direct Heal'
    mock.values['Me.Gem['..heal..']']='2';mock.values['Me.SpellReady['..heal..']']='TRUE'
    mock.values['Spell['..heal..'].Stacks']='FALSE'
    -- Model the client: the gem stops being ready once /cast is accepted.
    local mq=require('mq');local send=mq.cmd
    mq.cmd=function(line)
        send(line)
        if line=='/cast 2' then mock.values['Me.SpellReady['..heal..']']='FALSE' end
    end
    eq(clr:call('autocastmemorized',heal),'CAST_SUCCESS','direct heal unaffected by stack gate')
    eq(mock.commands[#mock.commands],'/cast 2','heal is cast from its gem')
    -- A client message for the cast decides its outcome.
    mock.values['Me.SpellReady['..heal..']']='TRUE'
    mq.cmd=function(line)
        send(line)
        if line=='/cast 2' then
            for name,event in pairs(mock.events) do
                if name:match('^autolua_cast_') and event.pattern:find('fizzles',1,true) then event.cb() end
            end
        end
    end
    eq(clr:call('autocastmemorized',heal),'CAST_FIZZLE','fizzle reported from the client message')
    -- No start and no message: the request was not accepted.
    mq.cmd=send
    eq(clr:call('autocastmemorized',heal),'CAST_NOTREADY','unaccepted cast is not reported as success')
    -- Songs use a short refresh window rather than rejecting their own
    -- existing near-expiry buff. A blocked song cannot starve other songs.
    mock.values={}
    local bard=setup('brd');local Bard=require('automacros.bard')
    bard:set({},'castready',0);bard:set({},'song3','Blocked Aria');bard:set({},'song2','Ready March')
    bard:set({},'song5','NULL');bard:set({},'song1','NULL');bard:set({},'song4','NULL')
    for _,name in ipairs({'Blocked Aria','Ready March'}) do
        mock.values['Me.Gem['..name..']']='2';mock.values['Spell['..name..'].Beneficial']='TRUE'
        mock.values['Spell['..name..'].Duration.TotalSeconds']='18';mock.values['Spell['..name..'].MyCastTime.Raw']='3000'
    end
    mock.values['Spell[Blocked Aria].Stacks[2]']='FALSE';mock.values['Spell[Ready March].Stacks[2]']='TRUE'
    before=#mock.commands;bard:call('songqueue','Blocked Aria');eq(#mock.commands,before,'blocked song does not stop or cast')
    mock.values['Me.BuffDuration[=Blocked Aria].Raw']='4500'
    eq(Buffs.songAllowed('Blocked Aria'),true,'exact expiring song can refresh even when Stacks reports false')
    mock.values['Me.BuffDuration[=Blocked Aria].Raw']='0'
    local chosen;bard.funcs.songqueue=function(_,name) chosen=name end
    eq(Bard.scheduleCombat(bard,true),true,'other stackable song remains eligible')
    eq(chosen,'Ready March','blocked core song cannot monopolize rotation')
    mock.values={}
    local war=setup('war');local field='Field Protector Rk. II'
    mock.values['Me.CombatAbilityReady['..field..']']='TRUE';mock.values['Spell['..field..'].Stacks']='FALSE'
    eq(require('automacros.warrior').refreshField(war,field),false,'warrior skips conflicting persistent self buff')
    eq(Buffs.selfStacks(field),false,'monk and warrior buff gate rejects explicit nonstacking')
    mock.values=saved
    print('PASS composite buff stacking, recipient validation, take-hold pacing, direct heals and bard/warrior/monk buff gates')
end
