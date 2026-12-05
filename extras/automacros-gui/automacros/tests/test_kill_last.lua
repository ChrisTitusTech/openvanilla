return function(setup,mock,eq)
    local Coord=require('automacros.coordination')
    local G=require('automacros.gui')
    local saved=mock.values
    mock.values={['Zone.ID']='815',['EverQuest.Server']='erollisi',
        ['Me.XTarget']='3',['Me.XTargetSlots']='20',['Target.ID']='901',
        ['Spawn[id 901].Type']='NPC',['Spawn[id 901].PctHPs']='5',
        ['Spawn[id 902].Type']='NPC',['Spawn[id 902].PctHPs']='60',
        ['Spawn[id 903].Type']='NPC',['Spawn[id 903].PctHPs']='40',
        ['Me.XTarget[1].ID']='901',['Me.XTarget[4].ID']='902',['Me.XTarget[9].ID']='903'}
    local clients={}
    for name,class in pairs({Zeakus='war',Dantea='mnk',Mildgyth='brd',Tums='clr'}) do
        local r=setup(class);r.character=name
        r.gui=G.new(r,class);r.gui.ready=true
        clients[name]=r
    end
    local function roster(r)
        local slot=0
        mock.values['Group.Members']='3'
        for name in pairs(clients) do
            if name~=r.character then
                slot=slot+1;mock.values['Group.Member['..slot..'].Name']=name
            end
        end
    end
    local origin=clients.Dantea
    local previous=origin.actor.send
    local delivered={}
    function origin.actor:send(address,p,callback)
        eq(p.op,'killlast','GUI sends Kill Last group control')
        local peer=assert(clients[address.character]);delivered[peer.character]=true
        roster(peer)
        peer.actor.handler({content=p,sender={character=origin.character,server=address.server},
            reply=function(_,reply)
                eq(reply.kind,'ack','Kill Last group receiver acknowledges')
                callback(0,{sender={character=peer.character,server=address.server},content=reply})
            end})
        roster(origin)
    end
    local before=#mock.commands
    roster(origin)
    origin.gui:queue('killLast',901);origin:pump()
    origin.actor.send=previous
    local list={{id=901,hp=5},{id=902,hp=60},{id=903,hp=40}}
    for name,r in pairs(clients) do
        if r~=origin then assert(delivered[name],'missing group peer '..name) end
        roster(r);r:pump()
        eq(Coord.deferred(r),901,'every class receives deferred target')
        eq(Coord.choose(list,901,r).id,903,'higher HP adds precede deferred low HP target')
        eq(Coord.preferred(r,901),903,'stale assist cannot restore deferred target')
        eq(Coord.choose({list[1],list[2]},901,r).id,902,'remaining add still goes first')
        eq(Coord.choose({list[1]},902,r).id,901,'deferred mob becomes eligible when last')
        eq(Coord.choose({list[2],{id=904,hp=60}},902,r).id,902,'normal HP ties keep focus')
    end
    local stopped,switched=false,false
    for i=before+1,#mock.commands do
        local cmd=mock.commands[i]
        if cmd=='/squelch /attack off' then stopped=true end
        if cmd=='/squelch /target id 903' then switched=true end
    end
    assert(stopped and switched,'immediate attack stop and retarget')
    local r=origin
    mock.values['Me.XTarget[4].ID']='0';mock.values['Me.XTarget[9].ID']='0'
    eq(Coord.preferred(r,901),901,'last remaining deferred XTarget is attackable')
    mock.values['Me.XTarget[9].ID']='903'
    eq(Coord.preferred(r,901),903,'new add preempts deferred target again')
    eq(Coord.preferred(r,903),903,'other tank focus remains authoritative')
    assert(Coord.killLast(r,903,815))
    eq(Coord.deferred(r),903,'later click replaces prior deferred mob')
    eq(Coord.preferred(r,903),901,'previously deferred mob returns to ordinary priority')
    assert(Coord.killLast(r,901,815))
    eq(Coord.killLast(r,901,999),false,'wrong-zone request rejected')
    eq(Coord.killLast(r,0,815),false,'zero target rejected')
    eq(Coord.killLast(r,1.5,815),false,'fractional target rejected')
    mock.values['Spawn[id 901].Dead']='TRUE'
    eq(Coord.deferred(r),nil,'dead target clears override')
    eq(Coord.killLast(r,901,815),false,'dead target cannot be deferred')
    mock.values['Spawn[id 901].Dead']='FALSE'
    assert(Coord.killLast(r,901,815))
    mock.values['Zone.ID']='999'
    eq(Coord.deferred(r),nil,'zoning clears override')
    mock.values['Zone.ID']='815'
    assert(Coord.killLast(r,901,815))
    mock.values['Spawn[id 901].Type']='NULL'
    eq(Coord.deferred(r),nil,'despawn clears override')
    mock.values=saved
    print('PASS Kill Last GUI, Actors delivery to every class, priority, immediate switch, death/despawn/zone cleanup')
end
