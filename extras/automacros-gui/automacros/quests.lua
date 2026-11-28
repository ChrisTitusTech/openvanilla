local Bus=require('automacros.transport')
-- Read-only quest journal snapshots and group comparison. Dialogue is
-- mirrored only by the existing, user-controlled MQ2GroupInfo toggle.
local mq=require('mq')
local Obs=require('automacros.observer')
local M={}
local function read(e) return mq.parse('${'..e..'}') end
local function num(e) return tonumber(read(e)) end
local function yes(e) return read(e)=='TRUE' end
local function present(v) return v and v~='' and v~='NULL' end
-- MQ's Window.Child returns an integer 0, not a null window, when the
-- child is missing. Never chain window members onto that result. A real
-- window stringifies to TRUE/FALSE (visible/hidden), including hidden UI.
local function windowExists(e)
    local v=read(e)
    return v=='TRUE' or v=='FALSE'
end
local function windowChild(parent,child,kind)
    if not windowExists(parent) then return end
    local e=parent..'.Child['..child..']'
    if windowExists(e) and (read(e..'.Type') or ''):lower()==kind then return e end
end
local function state(r)
    if not r.quests then r.quests={mode=false,mimic=false,tasks={},rows={},encoded='-',nextScan=0,keys={}} end
    return r.quests
end
local function find(tasks,id)
    for _,task in ipairs(tasks) do if task.id==id then return task end end
end
local function objectives(base)
    local total,required,complete=0,0,true
    for i=1,20 do -- MAX_TASK_ELEMENTS in the installed client
        local e=base..'.Objective['..i..']'
        if (num(e..'.Index') or 0)>0 then
            total=math.max(total,i)
            if not yes(e..'.Optional') then
                required=required+1
                if read(e..'.Status')~='Done' then complete=false end
            end
        end
    end
    return total,required>0 and complete
end
local function scan(r,q)
    local tasks,ids,parts={},{},{}
    local taskList=windowChild('Window[TaskWnd]','TASK_TaskList','listbox')
    local selectedRow=taskList and num(taskList..'.GetCurSel') or 0
    local gameSelected
    -- Slot 30 exists only when a shared task occupies slot 1.
    local slots=(num('Task[1].ID') or 0)>0 and read('Task[1].Type')=='Shared' and 30 or 29
    for i=1,slots do
        local base='Task['..i..']'
        local id=num(base..'.ID')
        if id and id>0 and not ids[id] then
            local title=read(base..'.Title')
            if present(title) then
                local step=num(base..'.Step.Index')
                local current,required
                if step and step>0 then
                    current,required=num(base..'.Step.CurrentCount'),num(base..'.Step.RequiredCount')
                end
                local task={id=id,title=title,base=base,step=-1,current=-1,required=-1}
                if step and step>0 and current and current>=0 and required and required>=0 then
                    task.step,task.current,task.required=step,current,required
                    task.instruction=read(base..'.Step.Instruction')
                else
                    local total,complete=objectives(base)
                    task.total=total
                    if complete then task.step,task.current,task.required=0,0,0 end
                end
                tasks[#tasks+1]=task;ids[id]=true
                parts[#parts+1]=string.format('%d:%d:%d:%d',id,task.step,task.current,task.required)
                if selectedRow>0 and num(base..'.WindowIndex')==selectedRow then gameSelected=id end
            end
        end
    end
    q.tasks,q.encoded=tasks,#parts>0 and table.concat(parts,';') or '-'
    if gameSelected and gameSelected~=q.lastGameSelected and not q.acquireId then q.selectedID=gameSelected end
    q.lastGameSelected=gameSelected
    if q.mimicOwned and q.acquireKind~='new' then
        for _,task in ipairs(tasks) do
            if not q.baseline[task.id] then q.acquireId=task.id;q.acquireKind='new';q.selectedID=task.id;break end
        end
    end
    if not find(tasks,q.selectedID) then q.selectedID=gameSelected or (tasks[1] and tasks[1].id) end
    q.current=find(tasks,q.selectedID)
    if q.current and not q.current.total then q.current.total=objectives(q.current.base) end
    if q.registered==nil then
        q.registered=type(mq.AddTopLevelObject)=='function' and
            mq.AddTopLevelObject('AutoLuaQuestState',function(_) return 'string',q.encoded end) or false
    end
end
local function decode(payload)
    if payload=='-' then return {} end
    if type(payload)~='string' then return end
    local tasks={}
    for part in payload:gmatch('[^;]+') do
        local id,step,current,required=part:match('^(%d+):([%-]?%d+):([%-]?%d+):([%-]?%d+)$')
        if not id then return end
        tasks[tonumber(id)]={step=tonumber(step),current=tonumber(current),required=tonumber(required)}
    end
    return tasks
end
local function dropPeers(r,q)
    for key in pairs(q.keys) do Obs.drop(r,key) end
    q.keys={}
end
local function peers(r,q)
    local list,keys={},{}
    for i=1,math.min(5,num('Group.Members') or 0) do
        local e='Group.Member['..i..']'
        local name=read(e..'.Name')
        if present(name) and name:match('^[%w_%-]+$') and name:lower()~=r.character:lower() and not yes(e..'.Mercenary') then
            local key='quest:'..name:lower();keys[key]=true
            Obs.ensure(r,key,name,Obs.questQuery,name,true)
            local observed=Obs.read(r,key)
            list[#list+1]={name=name,tasks=observed and decode(observed[3]) or nil}
        end
    end
    for key in pairs(q.keys) do if not keys[key] then Obs.drop(r,key) end end
    q.keys=keys
    return list
end
local function stepText(task)
    if not task then return 'Quest not accepted' end
    if task.step<0 then return 'Progress unavailable' end
    if task.step==0 then return 'Complete' end
    return string.format('Step %d | %d/%d',task.step,task.current,task.required)
end
local function compare(r,q,party)
    local current=q.current
    local rows={{name=r.character..' (host)',step=current and stepText(current) or 'No quest selected',ready=current and current.step>=0 or false}}
    local ready=rows[1].ready and 1 or 0
    for _,peer in ipairs(party) do
        local task=current and peer.tasks and peer.tasks[current.id]
        local matched=task and task.step>=0 and current.step>=0 and task.step==current.step and
            task.current==current.current and task.required==current.required or false
        rows[#rows+1]={name=peer.name,step=not peer.tasks and 'Unavailable' or (current and stepText(task) or 'No quest selected'),ready=matched}
        if matched then ready=ready+1 end
    end
    q.rows,q.readyCount=rows,ready
end
function M.setMode(r,on)
    local q=state(r);q.mode=on==true;q.nextScan=0
    if not q.mode then q.rows={};if not q.mimicOwned then dropPeers(r,q) end end
end
function M.select(r,id)
    local q=state(r)
    if find(q.tasks,id) then
        q.selectedID=id;q.nextScan=0
        if q.mimicOwned then q.acquireId=id;q.acquireKind='selected' end
    end
end
function M.setMimic(r,on)
    local q=state(r)
    if on then
        if not yes('Plugin[MQ2GroupInfo].IsLoaded') then return 'MQ2GroupInfo is not loaded.' end
        if yes('Me.Zoning') or yes('Me.Hovering') then return 'Wait for the quest journal to become available.' end
        scan(r,q);q.baseline={};for _,task in ipairs(q.tasks) do q.baseline[task.id]=true end
        q.acquireId=nil;q.acquireKind=nil;q.mimicOwned=true
        -- Only the character enabling mimic is the sender. No peer should
        -- independently mirror dialogue back into the group.
        Bus.broadcast(r,'mimicoff',{})
        r:command({},'/groupinfo mimicme on')
        q.mimic=true;q.nextScan=0
    else
        if yes('Plugin[MQ2GroupInfo].IsLoaded') then r:command({},'/groupinfo mimicme off') end
        q.mimic=false;q.mimicOwned=false;q.acquireId=nil;q.acquireKind=nil;q.baseline=nil
        if not q.mode then dropPeers(r,q) end
    end
    q.mimicCheckAt=mq.gettime()+1000
end
function M.tick(r)
    local q=state(r);local t=mq.gettime()
    if t<(q.nextScan or 0) then return end
    q.nextScan=t+1000
    if yes('Me.Zoning') or yes('Me.Hovering') then
        q.encoded='?';q.current=nil;q.tasks={};q.unavailable=true;q.readyCount=0
        for _,row in ipairs(q.rows) do row.ready=false;row.step='Unavailable' end
        return
    end
    q.unavailable=false
    scan(r,q)
    if not yes('Plugin[MQ2GroupInfo].IsLoaded') then
        q.mimic=false;q.mimicOwned=false;q.acquireId=nil;q.acquireKind=nil;q.baseline=nil
    elseif t>=(q.mimicCheckAt or 0) then
        -- GroupInfo creates this button dynamically; some UI skins omit it.
        -- Its control name and screen ID differ. If neither is available,
        -- retain the state of the native command we last issued.
        local button=windowChild('Window[GroupWindow]','MimicMeButton','button') or
            windowChild('Window[GroupWindow]','GW_MimicMeButton','button')
        local checked=button and read(button..'.Checked')
        if checked=='TRUE' or checked=='FALSE' then
            q.mimic=checked=='TRUE'
            if not q.mimic then q.mimicOwned=false;q.acquireId=nil;q.acquireKind=nil;q.baseline=nil end
        end
    end
    if not q.mode and not q.mimicOwned then dropPeers(r,q);return end
    local party=peers(r,q)
    if q.mode then compare(r,q,party) end
    -- If the host already has the current quest, allow mimic to catch up
    -- missing peers too. A newly accepted host quest takes precedence.
    if q.mimicOwned and not q.acquireId and q.current then
        for _,peer in ipairs(party) do
            if peer.tasks and not peer.tasks[q.current.id] then
                q.acquireId=q.current.id;q.acquireKind='existing';break
            end
        end
    end
    -- Stop the existing mimic plugin only once the newly accepted quest is
    -- present on every party character. Stale or absent data is not success.
    if q.mimicOwned and q.acquireId then
        local acquired=find(q.tasks,q.acquireId)~=nil
        for _,peer in ipairs(party) do if not peer.tasks or not peer.tasks[q.acquireId] then acquired=false;break end end
        if acquired then
            M.setMimic(r,false)
            r:log('Quest accepted by group; Mimic Mode off')
            if r.gui then r.gui.message='Quest accepted by group; Mimic Mode off.' end
        end
    end
end
function M.shutdown(r)
    local q=r.quests;if not q then return end
    if q.mimicOwned then M.setMimic(r,false) end
    dropPeers(r,q)
    if q.registered and type(mq.RemoveTopLevelObject)=='function' then mq.RemoveTopLevelObject('AutoLuaQuestState') end
end
return M
