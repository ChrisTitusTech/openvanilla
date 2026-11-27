-- Deterministic quest progress, native mimic toggle and GUI visibility.
return function(setup,mock,eq)
    local mq=require('mq')
    local Q=require('automacros.quests')
    local Obs=require('automacros.observer')
    local G=require('automacros.gui')
    local saved=mock.values
    mock.values={}
    local r=setup('mnk');r.character='Dantea';r.gui=G.new(r,'mnk');r.gui.ready=true
    local function value(k,v) mock.values[k]=tostring(v) end
    value('Group.Members',4)
    for i,name in ipairs({'Zeakus','Tums','Mildgyth','Mercenary'}) do
        value('Group.Member['..i..'].Name',name)
    end
    value('Group.Member[4].Mercenary','TRUE')
    local function task(slot,id,title,step,count,required)
        local e='Task['..slot..']'
        value(e..'.ID',id);value(e..'.Title',title);value(e..'.Step.Index',step)
        value(e..'.Step.CurrentCount',count);value(e..'.Step.RequiredCount',required)
        value(e..'.Step.Instruction','Collect expedition supplies')
        for i=1,3 do value(e..'.Objective['..i..'].Index',i) end
    end
    task(2,501,'The expedition',2,2,3)
    task(7,911,'Another quest',1,0,1)
    value('Task[2].WindowIndex',1);value('Task[7].WindowIndex',2)
    value('Window[TaskWnd].Child[TASK_TaskList].GetCurSel',1)
    local oldEnsure,oldRead,oldDrop=Obs.ensure,Obs.read,Obs.drop
    local oldAdd,oldRemove=mq.AddTopLevelObject,mq.RemoveTopLevelObject
    local subscribed,remote,registered={},{},{}
    Obs.ensure=function(_,key,peer,query,identity,multi)
        eq(query,Obs.questQuery,'read-only quest snapshot')
        eq(identity,peer,'quest observer uses character identity across zones')
        assert(multi,'multiple quest peers must coexist');subscribed[key]=true
    end
    Obs.read=function(_,key) return remote[key] end
    Obs.drop=function(_,key) subscribed[key]=nil end
    mq.AddTopLevelObject=function(name,callback) registered[name]=callback;return true end
    mq.RemoveTopLevelObject=function(name) registered[name]=nil end
    local function snapshot(name,payload) remote['quest:'..name:lower()]={'autolua-quests',name,payload,tostring(mock.time)} end
    local function tick() mock.time=mock.time+1100;r:pump() end
    local function issued(before,command)
        for i=before+1,#mock.commands do if mock.commands[i]==command then return true end end
        return false
    end
    tick()
    eq(r.quests.current.id,501,'current quest follows selected journal row')
    eq(r.quests.current.total,3,'count quest objectives')
    eq(next(subscribed),nil,'Quest Mode Off does not subscribe to party')
    local kind,payload=registered.AutoLuaQuestState()
    eq(kind,'string','publish compact read-only snapshot')
    eq(payload,'501:2:2:3;911:1:0:1','include sparse quest slots by task ID')
    snapshot('Zeakus','501:2:2:3');snapshot('Tums','501:1:0:1');snapshot('Mildgyth','501:2:1:3')
    r.gui:queue('questMode',true);r:pump()
    eq(#r.quests.rows,4,'host plus all player group members, no mercenary')
    eq(r.quests.readyCount,2,'only exact quest step and progress match')
    eq(r.quests.rows[3].ready,false,'earlier objective is missing')
    eq(r.quests.rows[4].ready,false,'different count is missing')
    snapshot('Tums','-');remote['quest:mildgyth']=nil;tick()
    eq(r.quests.rows[3].step,'Quest not accepted','fresh empty journal differs from disconnected client')
    eq(r.quests.rows[4].step,'Unavailable','unavailable peer not falsely marked ready')
    snapshot('Tums','501:2:2:3');snapshot('Mildgyth','501:2:2:3');tick()
    eq(r.quests.readyCount,4,'every matching group member ready')
    local labels,colors,noop={},{},function() end
    local imgui={Separator=noop,SameLine=noop,Text=function(s) labels[#labels+1]=s end,
        TextWrapped=function(s) labels[#labels+1]=s end,Button=function(s) labels[#labels+1]=s;return false end,
        Combo=function(_,i) return i,false end,BeginTable=function() return true end,
        TableSetupColumn=noop,TableHeadersRow=noop,TableNextRow=noop,TableSetColumnIndex=noop,EndTable=noop,
        TextColored=function(_,_,_,_,s) colors[#colors+1]=s end}
    r.gui:drawQuests(imgui);eq(#colors,4,'show group status rows when Quest Mode On')
    r.gui:queue('questMode',false);r:pump()
    labels,colors={},{};r.gui:drawQuests(imgui)
    eq(#colors,0,'Quest Mode Off hides entire party table')
    assert(not table.concat(labels,' '):find('Group quest tracker',1,true),'hide party heading too')
    assert(table.concat(labels,' '):find('Mimic Mode: OFF',1,true),'keep mimic control visible')
    eq(next(subscribed),nil,'turn off group observers when not needed')

    -- The known native plugin handles target/hail/say. AutoLua owns the
    -- toggle and waits for all clients to acquire the new task before off.
    value('Plugin[MQ2GroupInfo].IsLoaded','TRUE')
    local before=#mock.commands;r.gui:queue('mimicMode',true);r:pump()
    assert(issued(before,'/groupinfo mimicme on'),'enable native mimic')
    assert(issued(before,'/dggexecute /autolua mimicoff'),'only one mimic host')
    task(5,777,'Newly accepted quest',1,0,1);tick()
    eq(r.quests.current.id,777,'new quest becomes current automatically')
    eq(r.quests.mimic,true,'keep mimic pending peer acceptance')
    snapshot('Zeakus','777:1:0:1');snapshot('Tums','777:1:0:1');snapshot('Mildgyth','-')
    before=#mock.commands;tick()
    assert(not issued(before,'/groupinfo mimicme off'),'do not stop before every peer accepts')
    snapshot('Mildgyth','777:1:0:1');before=#mock.commands;tick()
    assert(issued(before,'/groupinfo mimicme off'),'automatically stop native mimic after group acceptance')
    eq(r.quests.mimic,false,'mimic UI resets automatically')
    eq(next(subscribed),nil,'hidden tracker stops observing after acquisition')
    -- A host who already holds the quest can catch up the party as well.
    snapshot('Tums','-');before=#mock.commands;r.gui:queue('mimicMode',true);r:pump()
    eq(r.quests.acquireId,777,'catch up peers missing the selected existing quest')
    snapshot('Tums','777:1:0:1');before=#mock.commands;tick()
    assert(issued(before,'/groupinfo mimicme off'),'stop mimic after catch-up acceptance')
    value('Me.Zoning','TRUE');r.gui:queue('questMode',true);r:pump()
    eq(r.quests.encoded,'?','publish unavailable instead of stale journal during zoning')
    eq(r.quests.current,nil,'do not query task step during zoning')
    value('Me.Zoning','FALSE');r.gui:queue('questMode',false);r:pump()
    value('Plugin[MQ2GroupInfo].IsLoaded','FALSE');before=#mock.commands
    r.gui:queue('mimicMode',true);r:pump()
    assert(not issued(before,'/groupinfo mimicme on'),'unavailable plugin is not enabled')
    eq(r.quests.mimic,false,'unavailable mimic stays off')
    Q.shutdown(r);eq(registered.AutoLuaQuestState,nil,'remove quest TLO on shutdown')
    Obs.ensure,Obs.read,Obs.drop=oldEnsure,oldRead,oldDrop
    mq.AddTopLevelObject,mq.RemoveTopLevelObject=oldAdd,oldRemove
    mock.values=saved
    print('PASS quests current task, exact party progress, hidden tracker and native mimic auto-off')
end
