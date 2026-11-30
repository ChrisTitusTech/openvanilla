-- Move an explicit, reviewed inventory manifest into empty bank Trader's Satchels.
local mq=require('mq')
assert(mq.TLO.Me.CleanName()=='Dantea','Run on Dantea')
assert(mq.TLO.Window('BigBankWnd').Open(),'Open the bank first')
assert(not mq.TLO.Cursor.ID(),'Clear the cursor first')
local manifest=assert(io.open(mq.configDir..'/Dantea-bazaar-move.tsv','r'))
local rows={}
for line in manifest:lines() do
    local name,slot,sub,count=line:match('^(.-)\t(%d+)\t(%d+)\t(%d+)$')
    assert(name,'Invalid manifest row')
    rows[#rows+1]={name=name,slot=tonumber(slot),sub=tonumber(sub),count=tonumber(count)}
end
manifest:close()
local function source(row) return mq.TLO.Me.Inventory(row.slot).Item(row.sub) end
local function trader(bag)
    local name=bag.Name() or ''
    return name=="Trader's Satchel" or name:match('^Large .*Trader.*Satchel')
end
local empty={}
for i=1,24 do
    local bag=mq.TLO.Me.Bank(i)
    if trader(bag) then
        for j=1,bag.Container() or 0 do
            if not bag.Item(j).ID() then empty[#empty+1]={bank=i,sub=j,bagId=bag.ID()} end
        end
    end
end
assert(#empty>=#rows,'Not enough empty Trader satchel slots')
-- Validate the entire manifest before picking up any items.
for _,row in ipairs(rows) do
    local item=source(row)
    assert(row.slot>=23 and row.slot<=34 and row.sub>0,'Invalid inventory location')
    assert(item.Name()==row.name and item.Stack()==row.count and item.NoDrop()==false,'Inventory changed: '..row.name)
    row.id=item.ID()
end
local log=assert(io.open(mq.configDir..'/Dantea-bazaar-moved.tsv','a'))
for n,row in ipairs(rows) do
    local dest=empty[n]
    assert(mq.TLO.Window('BigBankWnd').Open(),'Bank closed; stopping')
    assert(not mq.TLO.Cursor.ID(),'Cursor occupied; stopping')
    local bag=mq.TLO.Me.Bank(dest.bank)
    assert(trader(bag) and bag.ID()==dest.bagId and not bag.Item(dest.sub).ID(),'Destination changed')
    local item=source(row)
    assert(item.ID()==row.id and item.Stack()==row.count and item.NoDrop()==false,'Source changed')
    local pickup=string.format('/itemnotify in pack%d %d leftmouseup',row.slot-22,row.sub)
    mq.cmd('/nomodkey /shiftkey '..pickup)
    mq.delay(1500,function() return mq.TLO.Cursor.ID()==row.id end)
    assert(mq.TLO.Cursor.ID()==row.id and mq.TLO.Cursor.Stack()==row.count,'Pickup failed: '..row.name)
    mq.cmd(string.format('/nomodkey /itemnotify in bank%d %d leftmouseup',dest.bank,dest.sub))
    mq.delay(1500,function() return not mq.TLO.Cursor.ID() end)
    assert(not mq.TLO.Cursor.ID() and bag.Item(dest.sub).ID()==row.id and bag.Item(dest.sub).Stack()==row.count,
        'Drop not confirmed: '..row.name)
    assert(not source(row).ID(),'Source not empty after move')
    log:write(string.format('%s\t%d\t%d\t%d\t%d\t%d\n',row.name,row.count,row.slot,row.sub,dest.bank,dest.sub));log:flush()
    print('Banked for trader: '..row.name..' x'..row.count)
    mq.delay(200)
end
log:close()
print('Trader satchel moves complete: '..#rows..' stacks. No sales started.')
