-- /lua run automacros
-- /lua run automacros probe  (read-only diagnostics)
local mq = require('mq')
local R = require('automacros.runtime')
local class = (mq.TLO.Me.Class.ShortName() or ''):lower()
local name = mq.TLO.Me.CleanName() or 'unknown'
local supported = {brd=true,clr=true,war=true,mnk=true}
local mode, campArg = ...
if not supported[class] then
    print('[AutoLua] Unsupported class: '..class..'; supported: BRD, CLR, WAR, MNK')
    return
end
if mode == 'probe' then
    print('[AutoLua] Probe: '..name..' class='..class)
    print('[AutoLua] Config directory: '..mq.configDir)
    print('[AutoLua] Lua and TLO access OK; gems='..tostring(mq.TLO.Me.NumGems()))
    local Bus=require('automacros.transport')
    local r=R.new(require('automacros.shared'),require('automacros.'..class),name)
    if Bus.start(r) then
        local result,done
        Bus.send(r,name,{kind='ping'},function(p) result=p and p.character;done=true end)
        mq.delay(2000,function() return done==true end)
        print('[AutoLua] Actors self read: '..(result or 'unavailable'))
        Bus.stop(r)
    end
    return
end
local macro = mq.TLO.Macro.Name()
if macro and macro ~= '' and macro ~= 'NULL' then
    print('[AutoLua] Stop active macro '..macro..' with /endmacro first.')
    return
end
local shared=require('automacros.shared')
local logic=require('automacros.'..class)
local r=R.new(shared,logic,name)
if mode=='reload' then r.reloadCamp=require('automacros.camp').decodeReload(campArg) or {} end
r.contained=true
r:register()
local guiOK,gui=pcall(function() return require('automacros.gui').attach(r,class) end)
if guiOK then
    r.gui=gui
else
    r:log('GUI unavailable: '..tostring(gui))
    print('[AutoLua] GUI unavailable; commands remain available.')
end
r:log('Starting AutoLua 1.5 class='..class)
print('[AutoLua] Starting '..class:upper()..'; /autolua gui | /autolua help | /autolua stop')
-- LuaJIT supports yielding from pcall/xpcall; any unexpected error is logged.
local ok,err=xpcall(function() r:call('main') end,debug.traceback)
if not ok then
    require('automacros.transport').stop(r)
    if r.funcs.onstop then pcall(function() r:call('onstop') end) end
    r:log('ERROR '..tostring(err))
    print('[AutoLua] ERROR '..tostring(err))
elseif r.running then
    r:log('Main returned')
end
