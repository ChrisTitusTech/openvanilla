-- Quiet preset for modern EQ. Run: /lua run setfilters
local mq=require('mq')
local function read(e) return mq.parse('${'..e..'}') or '' end
local function num(e) return tonumber(read(e)) or 0 end
local function child(id) return 'Window[OptionsWindow].Child['..id..']' end
local list=child('ONP_ChatSettingsList')
local combo=child('ONP_FilterComboBox')
local function say(s) print('[SetFilters] '..s) end
local hide={'mercenary','misses','missed me','critical','bard song','focus effect','damage shield','damage over time','heal over time','others\' hits','pet hits','pet spells','pet rampage','pet flurry','spam'}
local show={'say','tells','group chat','guild chat','raid chat','fellowship messages','out of character','ooc','auction','auctions','shout','shouts','socials','experience','loot','npc emotes','spell failures','stun messages'}
local function desired(label)
    label=label:lower():gsub('^%s+',''):gsub('%s+$','')
    for _,s in ipairs(show) do if label==s then return 'Show' end end
    for _,s in ipairs(hide) do if label:find(s,1,true) then return 'Hide' end end
end
local function select(id,index)
    assert(index>0,'Missing selection for '..id)
    mq.cmdf('/notify OptionsWindow %s listselect %d',id,index)
    mq.delay(150)
end
local function main()
    if read('Window[OptionsWindow].Open')~='TRUE' then mq.cmd('/keypress alt+o');mq.delay(500) end
    assert(num(list..'.ID')>0,'Modern chat controls unavailable; open Options > Chat.')
    local all=num(child('ONP_ChatFilterCombobox')..'.List[=All]')
    select('ONP_ChatFilterCombobox',all)
    local count=num(list..'.Items');assert(count>0,'No chat filters found.')
    local report=assert(io.open(mq.configDir..'/setfilters-last-run.tsv','w'))
    report:write('Filter\tBefore\tRequested\tAfter\tResult\n')
    local applied,failed,unchanged=0,0,0
    local mercSeen=false
    for i=1,count do
        local label=read(list..'.List['..i..',1]')
        local want=desired(label)
        if label:lower():find('mercenary',1,true) then mercSeen=true end
        assert(read('Window[OptionsWindow].Open')=='TRUE','Options closed during run; rerun to finish.')
        assert(num(list..'.Items')==count,'Filter list changed during run; rerun to finish.')
        if want then
            local before=read(list..'.List['..i..',3]')
            select('ONP_ChatSettingsList',i)
            local option=num(combo..'.List[='..want..']')
            if option>0 then select('ONP_FilterComboBox',option) end
            local after=read(list..'.List['..i..',3]')
            local ok=option>0 and after:lower()==want:lower()
            report:write(table.concat({label,before,want,after,ok and 'OK' or 'FAILED'},'\t'),'\n');report:flush()
            if ok then applied=applied+1 else failed=failed+1;say('FAILED: '..label..' requested '..want..', read '..after) end
        else
            unchanged=unchanged+1
            report:write(table.concat({label,read(list..'.List['..i..',3]'),'UNCHANGED',read(list..'.List['..i..',3]'),'SKIPPED'},'\t'),'\n')
        end
    end
    report:close()
    if not mercSeen then failed=failed+1;say('FAILED: no mercenary filter found; check the All category and UI.') end
    if applied==0 then say('WARNING: no settings were verified.') end
    say(string.format('Verified %d filters; %d failures; %d unrecognized filters preserved. Report: %s/setfilters-last-run.tsv',applied,failed,unchanged,mq.configDir))
end
local ok,err=pcall(main)
if not ok then say('Stopped: '..tostring(err)) end
