-- Inventory report using the search controls used by Derple's Bazaar Helper.
local mq=require('mq')
assert(mq.TLO.Me.CleanName()=='Dantea','Run this on Dantea')
assert(mq.TLO.EverQuest.GameState()=='INGAME','Enter the game first')
assert(not mq.TLO.Lua.Script('bazaar').Status() or mq.TLO.Lua.Script('bazaar').Status()~='RUNNING',
    'Stop bazaar first: /lua stop bazaar (avoid competing searches)')
local items={}
local function inspect(item,slot)
    if not item.ID() or item.ID()==0 or item.NoDrop()~=false or (item.Container() or 0)>0 then return end
    local name=item.Name()
    items[#items+1]={name=name,slot=slot,count=item.Stack() or 1}
end
for i=23,34 do
    local bag=mq.TLO.Me.Inventory(i)
    if (bag.Container() or 0)>0 then
        for j=1,bag.Container() do inspect(bag.Item(j),'inventory '..i..' slot '..j) end
    else inspect(bag,'inventory '..i) end
end
local satchels={}
for i=1,24 do
    local bag=mq.TLO.Me.Bank(i)
    if (bag.Name() or ''):lower():find('trader') and (bag.Container() or 0)>0 then
        satchels[#satchels+1]='bank '..i..': '..bag.Name()..' ('..(bag.Container()-(bag.Items() or 0))..' free)'
    end
end
-- /bazaar toggles the search window; do not close an already open window.
if not mq.TLO.Window('BazaarSearchWnd').Open() then
    mq.cmd('/bazaar')
    mq.delay(2000,function() return mq.TLO.Window('BazaarSearchWnd').Open() end)
end
if not mq.TLO.Window('BazaarSearchWnd').Open() then
    mq.cmd('/windowstate BazaarSearchWnd open')
    mq.delay(2000,function() return mq.TLO.Window('BazaarSearchWnd').Open() end)
end
assert(mq.TLO.Window('BazaarSearchWnd').Open(),'Cannot open Bazaar search')
local w=mq.TLO.Window('BazaarSearchWnd')
w.Child('BZR_Default').LeftMouseUp()
mq.delay(500)
local prices={}
for _,item in ipairs(items) do
    if prices[item.name]==nil then
        assert(w.Child('BZR_QueryButton').Enabled(),'Bazaar search busy')
        w.Child('BZR_ItemNameInput').SetText(item.name)
        mq.delay(500)
        w.Child('BZR_QueryButton').LeftMouseUp()
        mq.delay(500)
        mq.delay(45000,function() return w.Child('BZR_QueryButton').Enabled() end)
        assert(w.Child('BZR_QueryButton').Enabled(),'Bazaar query timed out; report aborted')
        local best
        for row=1,255 do
            local name=w.Child('BZR_ItemList').List(row,2)()
            if name==item.name then
                local price=tonumber((w.Child('BZR_ItemList').List(row,4)() or ''):gsub(',',''))
                if price and price>0 and (not best or price<best) then best=price end
            end
        end
        prices[item.name]=best or false
        mq.delay(3000)
    end
    item.price=prices[item.name] or nil
end
table.sort(items,function(a,b) return (a.price or -1)*a.count>(b.price or -1)*b.count end)
local path=mq.configDir..'/Dantea-bazaar-candidates.tsv'
local f=assert(io.open(path,'w'))
f:write('Item\tLocation\tQuantity\tLowest listing pp\tStack listing value pp\n')
for _,item in ipairs(items) do
    f:write(string.format('%s\t%s\t%d\t%s\t%s\n',item.name,item.slot,item.count,
        tostring(item.price or 'UNKNOWN'),tostring(item.price and item.price*item.count or 'UNKNOWN')))
end
f:write('\nTrader bags (bank)\n'..table.concat(satchels,'\n')..'\n')
f:close()
print('Bazaar scan complete: '..path..'. Listing prices are not completed-sale values. No items moved or listed.')
