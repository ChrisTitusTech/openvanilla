-- Real Actors delivery with independent client TLO data: the owner chooses,
-- peers wait for an acknowledged snapshot rather than picking local adds.
return function(setup,mock,eq)
    local Coord=require('automacros.coordination')
    local Obs=require('automacros.observer')
    local G=require('automacros.gui')
    local saved,savedClass=mock.values,mock.class
    local clients,classes,ids={},{Zeakus='war',Dantea='mnk',Mildgyth='brd',Tums='clr'},
        {Zeakus=101,Dantea=102,Mildgyth=103,Tums=104}
    for name,class in pairs(classes) do
        mock.values={}
        local r=setup(class);r.character=name;r.gui=G.new(r,class);r.gui.ready=true
        clients[name]=r
    end
    local values={}
    for name in pairs(clients) do
        local v={['Zone.ID']='815',['EverQuest.Server']='erollisi',
            ['Time.MillisecondsSinceEpoch']='1700000000000',
            ['Me.ID']=ids[name],['Me.Class.ShortName']=classes[name]:upper(),
            ['Me.PctHPs']='100',['Group.Members']='3',['Group.MainTank.ID']='101',
            ['Target.ID']='901',['Me.Casting.ID']='0',['Me.XTargetSlots']='20',
            ['Me.XTarget']='3',['Me.XTarget[1].ID']='901',
            ['Me.XTarget[4].ID']='902',['Me.XTarget[9].ID']='903'}
        local slot=0
        for peer in pairs(clients) do
            if peer~=name then
                slot=slot+1;local key='Group.Member['..slot..']'
                v[key..'.ID']=ids[peer];v[key..'.Name']=peer;v[key..'.PctHPs']='100'
                v[key..'.Class.ShortName']=classes[peer]:upper()
            end
        end
        for id,hp in pairs({[901]=5,[902]=60,[903]=40,[999]=1,[998]=2}) do
            v['Spawn[id '..id..'].Type']='NPC'
            v['Spawn[id '..id..'].PctHPs']=hp;v['Spawn[id '..id..'].Distance']='20'
        end
        for _,i in ipairs({1,4,9}) do v['Me.XTarget['..i..'].TargetType']='Auto Hater' end
        -- Low-HP manual noncombat pin and a distant Auto Hater must not win.
        v['Me.XTarget[15].ID']='999';v['Me.XTarget[15].TargetType']='Current Target'
        v['Spawn[id 999].Aggressive']='TRUE';v['Spawn[id 999].TargetOfTarget.ID']='555'
        v['Me.XTarget[16].ID']='998';v['Me.XTarget[16].TargetType']='Auto Hater'
        v['Spawn[id 998].Distance']='200'
        values[name]=v
    end
    -- Peers see different adds, even though all must obey the owner's 903.
    values.Dantea['Me.XTarget[9].ID']='0'
    values.Mildgyth['Me.XTarget[4].ID']='0'
    local function use(name) mock.values=values[name];mock.class=classes[name]:upper() end
    local previous={}
    for name,r in pairs(clients) do
        local sender=name
        previous[r]=r.actor.send
        function r.actor:send(address,p,callback)
            local peer=assert(clients[address.character])
            local oldValues,oldClass=mock.values,mock.class
            use(peer.character)
            peer.actor.handler({content=p,sender={character=sender,server=address.server},
                reply=function(_,reply)
                    mock.values,mock.class=oldValues,oldClass
                    if callback then callback(0,{sender={character=peer.character,server=address.server},content=reply}) end
                    use(peer.character)
                end})
            mock.values,mock.class=oldValues,oldClass
        end
    end
    local before=#mock.commands
    use('Dantea');clients.Dantea.gui:queue('killLast',901);clients.Dantea:pump()
    eq(Coord.remote(clients.Dantea),0,'wait for owner to acknowledge override')
    eq(clients.Dantea:get({},'autotargetid'),0,'no local replacement while owner is pending')
    use('Zeakus');clients.Zeakus:pump()
    eq(clients.Zeakus.killTarget,903,'owner chooses eligible add, skips manual and distant NPCs')
    local list={{id=901,hp=5},{id=902,hp=60},{id=903,hp=40}}
    for name,r in pairs(clients) do
        use(name);r:pump();mock.time=mock.time+600
        eq(Coord.deferred(r),901,'every class receives deferred target')
        eq(Coord.preferred(r,901),903,'different local XTargets still follow one owner')
        eq(Coord.choose(list,901,r).id,903,'all classes use authoritative priority')
    end
    local stopped,switched=false,false
    for i=before+1,#mock.commands do
        if mock.commands[i]=='/squelch /attack off' then stopped=true end
        if mock.commands[i]=='/squelch /target id 903' then switched=true end
    end
    assert(stopped and switched,'immediate attack stop and owner retarget')
    local owner=clients.Zeakus
    use('Zeakus')
    eq(Coord.choose({list[1],list[2]},901,owner).id,902,'remaining add goes first')
    values.Zeakus['Me.XTarget[4].ID']='0';values.Zeakus['Me.XTarget[9].ID']='0'
    Coord.refresh(owner);eq(owner.killTarget,901,'last remaining deferred mob becomes kill target')
    values.Zeakus['Me.XTarget[9].ID']='903'
    Coord.refresh(owner);eq(owner.killTarget,903,'new add preempts deferred mob again')
    assert(Coord.killLast(owner,903,815));eq(owner.killTarget,901,'second click replaces first override')
    assert(Coord.killLast(owner,901,815))
    values.Zeakus['Spawn[id 999].TargetOfTarget.ID']='102'
    Coord.refresh(owner);eq(owner.killTarget,999,'manual pin fighting a group PC is a valid encounter target')
    values.Zeakus['Spawn[id 999].TargetOfTarget.ID']='555'
    Coord.refresh(owner);eq(owner.killTarget,903,'NPC fighting outsiders cannot redirect group DPS')
    eq(Coord.killLast(owner,901,999),false,'wrong zone rejected')
    eq(Coord.killLast(owner,0,815),false,'zero target rejected')
    eq(Coord.killLast(owner,1.5,815),false,'fractional target rejected')

    -- An in-flight cleric damage spell must stop before finishing. Ordinary
    -- queued work stays queued and healing casts are not interrupted.
    local cleric=clients.Tums
    use('Tums');cleric.killLast=nil;cleric.queue={}
    values.Tums['Me.Casting.ID']='123'
    cleric.activeCast={targetId=901};cleric.casting={spell='Damage'}
    cleric:enqueue('@command','status')
    cleric:enqueue('@killlast',901,815)
    eq(cleric:waitCast(2000),'CAST_INTERRUPTED','Kill Last serviced inside cast wait')
    eq(cleric.casting.outcome,'CAST_INTERRUPTED','cast records interruption')
    eq(#cleric.queue,1,'unrelated command was not executed inside cast wait')
    eq(cleric.queue[1].args[1],'status','ordinary queue order preserved')
    cleric.queue={};cleric.killLast=nil;cleric.casting={spell='Damage'}
    cleric.activeCast={targetId=901};values.Tums['Target.ID']='101'
    cleric.gui:queue('killLast',901)
    eq(cleric:waitCast(2000),'CAST_INTERRUPTED','GUI stops original damage cast even after UI target changed')
    cleric.queue={};cleric.killLast=nil;cleric.casting={spell='Heal'}
    cleric.activeCast={targetId=101};values.Tums['Target.ID']='101'
    cleric:enqueue('@killlast',901,815)
    local healBefore=#mock.commands
    cleric:waitCast(20)
    for i=healBefore+1,#mock.commands do assert(mock.commands[i]~='/stopcast','healing cast must continue') end
    cleric.queue={};cleric.activeCast=nil;cleric.casting=nil;values.Tums['Me.Casting.ID']='0'

    use('Zeakus')
    values.Zeakus['Spawn[id 901].Dead']='TRUE'
    eq(Coord.deferred(owner),nil,'death clears override')
    eq(Coord.killLast(owner,901,815),false,'dead target rejected')
    values.Zeakus['Spawn[id 901].Dead']='FALSE'
    assert(Coord.killLast(owner,901,815))
    values.Zeakus['Zone.ID']='999';eq(Coord.deferred(owner),nil,'zone change clears override')
    values.Zeakus['Zone.ID']='815';assert(Coord.killLast(owner,901,815))
    values.Zeakus['Spawn[id 901].Type']='NULL';eq(Coord.deferred(owner),nil,'despawn clears override')
    -- Without a tank, every peer elects the assigned assist, then lowest ID.
    for name,r in pairs(clients) do
        use(name);values[name]['Group.MainTank.ID']='0';values[name]['Group.MainAssist.ID']='102'
        values[name]['Me.Class.ShortName']='MNK'
        for i=1,3 do values[name]['Group.Member['..i..'].Class.ShortName']='MNK' end
        eq(Coord.authority(r).id,102,'no-tank group uses one assigned assist')
        values[name]['Group.MainAssist.ID']='0'
        eq(Coord.authority(r).id,101,'no-assist group elects same lowest ID including self')
    end
    for r,send in pairs(previous) do r.actor.send=send end
    mock.values,mock.class=saved,savedClass
    print('PASS Kill Last native slot IDs, owner snapshots across differing XTargets, encounter filters, in-cast control, cleanup and fallback election')
end
