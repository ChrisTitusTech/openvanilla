return function(setup,mock,eq)
    local Camp=require('automacros.camp')
    local Fire=require('automacros.campfire')
    local saved={values=mock.values,character=mock.character,time=mock.time}
    local wnd='Window[FellowshipWnd]'
    local tab=wnd..'.Child[FP_Subwindows]'
    local list=wnd..'.Child[FP_CampsiteKitList]'
    local function values()
        mock.character='Dantea'
        mock.values={['Zone.ID']='101',['Me.Y']='10',['Me.X']='20',['Me.Z']='30',
            ['Me.Fellowship.ID']='42',['Me.Fellowship.Campfire']='FALSE',
            ['Me.Fellowship.Member[Dantea].Name']='Dantea',
            ['Me.XTarget']='0',['Me.XTarget[1].ID']='0',['Me.Combat']='FALSE',
            ['Group.Members']='4',[wnd..'.Open']='FALSE',
            [tab..'.CurrentTabIndex']='1',[list..'.Items']='2',
            [list..'.List[1,2]']='Other Campfire',[list..'.List[2,2]']='Fellowship of Honor',
            [list..'.GetCurSel']='0',[wnd..'.Child[FP_CreateCampsite].Enabled']='TRUE'}
        for i,m in ipairs({'Mildgyth','Tums','Zeakus','Mercenary'}) do
            local g='Group.Member['..i..']';local e='Spawn[id '..(100+i)..']'
            mock.values[g..'.Name']=m;mock.values[g..'.ID']=100+i
            mock.values[g..'.Mercenary']=i==4 and 'TRUE' or 'FALSE'
            mock.values[e..'.Type']=i==4 and 'NPC' or 'PC'
            mock.values[e..'.PctHPs']='100';mock.values[e..'.Y']=10+i
            mock.values[e..'.X']='20';mock.values[e..'.Z']='30'
            mock.values['Me.Fellowship.Member['..m..'].Name']=m
        end
    end
    local function tick(r,ms) mock.time=mock.time+(ms or 500);Camp.beforePulse(r) end
    local function last() return mock.commands[#mock.commands] end
    local function count(command,from)
        local n=0
        for i=(from or 0)+1,#mock.commands do if mock.commands[i]==command then n=n+1 end end
        return n
    end
    values()
    local r=setup('war')
    local function setCamp() Camp.request(r,10,20,30,101) end
    local create='/nomodkey /notify FellowshipWnd FP_CreateCampsite leftmouseup'
    local before=#mock.commands
    mock.values['Me.Fellowship.Campfire']='TRUE'
    setCamp();tick(r)
    eq(r.campfire,nil,'existing campfire not queued')
    eq(count('/windowstate FellowshipWnd open',before),0,'existing fire never changes UI')

    mock.values['Me.Fellowship.Campfire']='FALSE'
    mock.values['Me.Fellowship.Member[Tums].Name']='NULL'
    mock.values['Spawn[id 103].Y']='1000'
    setCamp();tick(r)
    eq(r.campfireHold,false,'out of range, mercenary and nonfellowship excluded')
    eq(count('/windowstate FellowshipWnd open',before),0,'requires three nearby fellowship group PCs')
    mock.values['Me.Fellowship.Member[Tums].Name']='Tums'
    tick(r)
    eq(last(),'/windowstate FellowshipWnd open','third nearby member starts creation')
    eq(r.campfireHold,true,'hold pull until creation ends')
    mock.values[wnd..'.Open']='TRUE'
    tick(r);eq(last(),'/nomodkey /notify FellowshipWnd FP_Subwindows tabselect 2','select camp tab')
    mock.values[tab..'.CurrentTabIndex']='2'
    tick(r);eq(last(),'/nomodkey /notify FellowshipWnd FP_RefreshList leftmouseup','refresh kit list')
    tick(r);eq(last(),'/nomodkey /notify FellowshipWnd FP_CampsiteKitList listselect 2','select exact named kit, not first entry')
    tick(r);eq(count(create,before),0,'wait for actual selection')
    mock.values[list..'.GetCurSel']='2'
    tick(r);eq(last(),create,'create correct kit')
    tick(r);eq(count(create,before),1,'one creation click')
    mock.values['Me.Fellowship.Campfire']='TRUE'
    tick(r);eq(r.campfire,nil,'server confirmed creation')
    eq(last(),'/windowstate FellowshipWnd close','restore window opened by macro')
    eq(r.campfireHold,nil,'release waiting puller')

    -- Preserve a campfire appearing on another client while our UI is open.
    values();setCamp();tick(r)
    mock.values[wnd..'.Open']='TRUE'
    mock.values['Me.Fellowship.Campfire']='TRUE'
    tick(r);eq(r.campfire,nil,'peer success cancels local request')
    eq(count(create,before),1,'no duplicate creation after peer success')

    values();setCamp();tick(r)
    mock.values[wnd..'.Open']='TRUE'
    mock.values['Me.Combat']='TRUE'
    tick(r);eq(r.campfire,nil,'interrupt UI work on combat')
    eq(count(create,before),1,'no creation in combat')

    values();mock.values['Me.Fellowship.Campfire']='NULL'
    setCamp();tick(r);eq(r.campfire,nil,'unknown fire state fails closed')
    eq(count(create,before),1,'no creation with unknown state')

    values();mock.values['Me.XTarget[1].ID']='99'
    setCamp();tick(r);eq(r.campfire,nil,'campfire waits for deferred camp')
    mock.values['Me.XTarget[1].ID']='0';tick(r)
    eq(last(),'/windowstate FellowshipWnd open','deferred camp queues fire')
    r:set({},'ReturnToCamp',0);mock.values[wnd..'.Open']='TRUE'
    tick(r);eq(r.campfire,nil,'cancel on camp off')
    eq(last(),'/windowstate FellowshipWnd close','cancel owned window')
    values();r:set({},'ReturnToCamp',1)
    Camp.capture(r);tick(r)
    eq(last(),'/windowstate FellowshipWnd open','local GUI/alias camp capture also queues fire')
    Fire.cancel(r)

    -- Other clients wait their deterministic rank slot instead of racing.
    values();mock.character='Mildgyth'
    mock.values['Group.Member[1].Name']='Dantea'
    setCamp()
    before=#mock.commands
    tick(r,1000)
    eq(count('/windowstate FellowshipWnd open',before),0,'second candidate staggers creation')
    tick(r,12000);eq(last(),'/windowstate FellowshipWnd open','backup candidate after earlier slot')
    Fire.cancel(r)
    mock.values=saved.values;mock.character=saved.character;mock.time=saved.time
    print('PASS Fellowship of Honor campfire eligibility, exact kit, coordination, safety and camp integration')
end
