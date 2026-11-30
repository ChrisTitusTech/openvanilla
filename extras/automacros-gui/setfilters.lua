-- Quiet preset for modern EQ. Run: /lua run setfilters
local mq=require('mq')
local function read(e) return mq.parse('${'..e..'}') or '' end
local function num(e) return tonumber(read(e)) or 0 end
local function child(id) return 'Window[OptionsWindow].Child['..id..']' end
local list=child('ONP_ChatSettingsList')
local combo=child('ONP_FilterComboBox')
local function say(s) print('[SetFilters] '..s) end
local hide={'mercenary','misses','missed me','critical','bard song','focus effect','damage shield','damage over time','heal over time','others hits','others\' hits','you miss other','pet hits','pet spells','pet rampage','pet flurry','spam'}
local show={'say','tells','group','guild','raid','group chat','guild chat','raid chat','fellowship messages','out of character','ooc','auction','auctions','shout','shouts','socials','experience','loot','npc emotes','spell failures','stun messages'}
local function desired(label)
    label=label:lower():gsub('^%s+',''):gsub('%s+$','')
    for _,s in ipairs(show) do if label==s then return 'Show' end end
    for _,s in ipairs(hide) do if label:find(s,1,true) then return 'Hide' end end
end
local report
local function waitFor(test,message)
    mq.delay(2000,test)
    assert(test(),message)
end
local function select(id,index)
    assert(index>0,'Missing selection for '..id)
    mq.cmdf('/notify OptionsWindow %s %s %d',id,id=='ONP_ChatSettingsList' and 'listselect' or 'comboselect',index)
    waitFor(function() return num(child(id)..'.SelectedIndex')==index end,'Selection timed out: '..id)
end
local function main()
    if read('Window[OptionsWindow].Open')~='TRUE' then mq.cmd('/keypress alt+o');waitFor(function() return read('Window[OptionsWindow].Open')=='TRUE' end,'Options did not open') end
    assert(read(list..'.ScreenID')=='ONP_ChatSettingsList','Modern chat controls unavailable; open Options > Chat.')
    local all=num(child('ONP_ChatFilterCombobox')..'.List[=All]')
    select('ONP_ChatFilterCombobox',all)
    local count=num(list..'.Items');assert(count>0,'No chat filters found.')
    local name=read('Me.CleanName'):gsub('[^%w_-]','_')
    local path=mq.configDir..'/setfilters-'..name..'-'..os.date('%Y%m%d-%H%M%S')..'.tsv'
    local suffix=0
    while true do
        local existing=io.open(path,'r')
        if not existing then break end
        existing:close();suffix=suffix+1
        path=mq.configDir..'/setfilters-'..name..'-'..os.date('%Y%m%d-%H%M%S')..'-'..suffix..'.tsv'
    end
    report=assert(io.open(path,'w'))
    say('Report: '..path)
    local labels={}
    for i=1,count do labels[i]=read(list..'.List['..i..',1]') end
    local function stable()
        assert(read('Window[OptionsWindow].Open')=='TRUE','Options closed during run.')
        assert(num(child('ONP_ChatFilterCombobox')..'.SelectedIndex')==all,'Filter category changed.')
        assert(num(list..'.Items')==count,'Filter list changed.')
        for i=1,count do assert(read(list..'.List['..i..',1]')==labels[i],'Filter rows changed.') end
    end
    report:write('Filter\tBefore\tRequested\tAfter\tResult\n')
    local applied,failed,unchanged=0,0,0
    local mercSeen=false
    for i=1,count do
        stable()
        local label=labels[i]
        local want=desired(label)
        if label:lower():find('mercenary',1,true) then mercSeen=true end
        assert(read('Window[OptionsWindow].Open')=='TRUE','Options closed during run; rerun to finish.')
        assert(num(list..'.Items')==count,'Filter list changed during run; rerun to finish.')
        if want and read(list..'.List['..i..',3]')~='' then
            local before=read(list..'.List['..i..',3]')
            local ok=before:lower()==want:lower()
            for attempt=1,3 do
                if ok then break end
                -- Force the row's handler to refresh stale dropdown state on retry.
                if attempt>1 and count>1 then select('ONP_ChatSettingsList',i==1 and 2 or i-1) end
                select('ONP_ChatSettingsList',i)
                mq.delay(250)
                stable()
                local option=num(combo..'.List[='..want..']')
                if option>0 then
                    select('ONP_FilterComboBox',option)
                    mq.delay(2000,function() return read(list..'.List['..i..',3]'):lower()==want:lower() end)
                end
                stable()
                ok=option>0 and read(list..'.List['..i..',3]'):lower()==want:lower()
            end
            local after=read(list..'.List['..i..',3]')
            report:write(table.concat({label,before,want,after,ok and 'OK' or 'FAILED'},'\t'),'\n');report:flush()
            if ok then applied=applied+1 else failed=failed+1;say('FAILED: '..label..' requested '..want..', read '..after) end
        else
            unchanged=unchanged+1
            report:write(table.concat({label,read(list..'.List['..i..',3]'),'UNCHANGED',read(list..'.List['..i..',3]'),'SKIPPED'},'\t'),'\n')
        end
    end
    report:close();report=nil
    if not mercSeen then failed=failed+1;say('FAILED: no mercenary filter found; check the All category and UI.') end
    if applied==0 then say('WARNING: no settings were verified.') end
    say(string.format('Verified %d filters; %d failures; %d unrecognized filters preserved. Report: %s',applied,failed,unchanged,path))
end
local ok,err=pcall(main)
if report then report:write('ABORTED\t'..tostring(err):gsub('[\t\r\n]',' ')..'\n');report:close() end
if not ok then say('Stopped: '..tostring(err)) end
