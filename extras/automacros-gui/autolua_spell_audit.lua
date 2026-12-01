-- Read-only live rank audit: no game commands or spell memorization.
local mq=require('mq')
local Catalog=require('automacros.ability_catalog')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local read,num=tlo.str,tlo.number
local name=read(TLO.Me.CleanName())
local class=read(TLO.Me.Class.ShortName()):lower()
local dir=(mq.configDir or '.'):gsub('[^/\\]+[/\\]?$','')
local filename=dir..'Logs/automacros/spell_audit_'..name..'.tsv'
local output=assert(io.open(filename,'w'))
local function row(...)
    local t={...};for i,v in ipairs(t) do t[i]=tostring(v):gsub('[\t\r\n]',' ') end
    output:write(table.concat(t,'\t'),'\n')
end
row('CHAR',name,class,read(TLO.Me.Level()),read(TLO.Zone.ShortName()))
row('STATUS',read(TLO.Me.CombatState()),read(TLO.Me.XTarget()),read(TLO.Me.Moving()),read(TLO.Me.Casting.ID()),read(TLO.Lua.Script('automacros').Status()),read(TLO.Macro.Name()))
for pid in read(TLO.Lua.PIDs()):gmatch('%d+') do row('LUA',pid,read(TLO.Lua.Script(pid).Name()),read(TLO.Lua.Script(pid).Status())) end
local conf={}
local ini=io.open(mq.configDir..'/automacros/Auto_Player_'..name..'.ini','r')
if ini then
 for l in ini:lines() do local k,v=l:match('^([^=]+)=(.-)%s*$');if k then conf[k:lower()]=tonumber(v) or v end end
 ini:close()
end
local r={vars=conf,log=function(_,m) row('LOG',m) end,get=function(self,_,k) return self.vars[k:lower()] end,
 set=function(self,_,k,v) self.vars[k:lower()]=v end,command=function(_,_,_) end}
local ok,err=pcall(function()
 for i=1,num(TLO.Me.NumGems()) do row('GEM',i,read(TLO.Me.Gem(i).Name())) end
 if class=='mnk' then
  require('automacros.mnk').setupspells(r)
  for k,a in pairs(r.monk.abilities.disc) do row('SELECTED',k,a.name,num(TLO.Me.CombatAbility(a.name)()),0) end
  for k,a in pairs(r.monk.abilities.aa) do row('AA',k,a.name,read(TLO.Me.AltAbility(a.name).Rank())) end
 else
  for _,k in ipairs(Catalog.roleKeys(class)) do
   local n=Catalog.select(r,class,k)
   local owner=class=='war' and 'CombatAbility' or 'Book'
   row('SELECTED',k,n,num(TLO.Me[owner](n)()),num(TLO.Me.Gem(n)()))
  end
  if class=='brd' then
   local c=require('automacros.bard').scanControlCatalog(r)
   for k,choices in pairs(c) do
    local n=choices[1]
    if n then row('SELECTED',k,n.name,n.book,num(TLO.Me.Gem(n.name)()),n.score) end
   end
  end
 end
 if class=='brd' or class=='clr' then
  for i=1,1280 do local n=read(TLO.Me.Book(i).Name());if n~='NULL' and n~='' then row('BOOK',i,n) end end
 else
  for i=1,400 do local n=read(TLO.Me.CombatAbility(i).Name());if n~='NULL' and n~='' then row('DISC',i,n) end end
 end
end)
row('RESULT',ok and 'OK' or 'ERROR',err or '')
output:close()
print('[AutoLua] Live spell audit complete: '..name)
