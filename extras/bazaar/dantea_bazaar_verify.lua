local mq=require('mq')
assert(mq.TLO.Me.CleanName()=='Dantea','Run on Dantea')
assert(not mq.TLO.Cursor.ID(),'Cursor is not clear')
local f=assert(io.open(mq.configDir..'/Dantea-bazaar-moved.tsv','r'))
local checked=0
for line in f:lines() do
    local name,count,slot,sub,bank,bankSub=line:match('^(.-)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)$')
    assert(name,'Invalid transfer log row')
    local bag=mq.TLO.Me.Bank(tonumber(bank))
    local item=bag.Item(tonumber(bankSub))
    assert(bag.Name()=="Trader's Satchel",'Destination is not a Trader satchel')
    assert(item.Name()==name and item.Stack()==tonumber(count),'Destination mismatch: '..name)
    assert(not mq.TLO.Me.Inventory(tonumber(slot)).Item(tonumber(sub)).ID(),'Source is occupied: '..name)
    checked=checked+1
end
f:close()
local out=assert(io.open(mq.configDir..'/Dantea-bazaar-verified.txt','w'))
out:write('Verified '..checked..' transferred stacks: destination names and quantities match, source slots empty, cursor clear.\n')
out:close()
print('Verified '..checked..' transferred stacks; cursor clear.')
