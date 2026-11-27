#!/usr/bin/env python3
"""Translate the restored AutoMacro routines to native Lua control flow.

Usage: python convert.py /path/to/macros/automacros /path/to/lua/automacros
Preserves source expressions through the Lua MQ adapter, not the macro engine.
"""
import argparse
from pathlib import Path
import re

def q(s):
    level = '='
    while ']'+level+']' in s:
        level += '='
    return '['+level+'['+s+']'+level+']'

def condition(line):
    assert line.startswith('/if (') or line.startswith('/if('), line
    start=line.index('('); depth=1; d=0
    for pos in range(start+1,len(line)):
        if line.startswith('${',pos):d+=1
        if line[pos]=='}' and d:d-=1
        if d:continue
        if line[pos]=='(':depth+=1
        elif line[pos]==')':depth-=1
        if depth==0:return line[start+1:pos],line[pos+1:].strip()
    raise ValueError('Unclosed condition: '+line)

def convert(src, outfile):
    lines=src.read_text().splitlines()
    out=['-- Generated from '+src.name+'; original class selections retained.',
         '-- Native Lua functions, branches and loops with a shared MQ TLO adapter.',
         'local M = {}','M.events = {}','M.binds = {}','M.chat = {}','']
    level=0; in_sub=False; loops=[]; nloop=0; subs=[]; calls=[]
    def emit(s):out.append('    '*level+s)
    def cmd(line):
        nonlocal level
        if line.startswith('/if'):
            cond,body=condition(line)
            emit('if r:condition(s, '+q(cond)+') then')
            level+=1
            if body!='{':
                cmd(body);level-=1;emit('end')
        elif line.lower().startswith('/return'):
            value=line[7:].strip()
            emit('do return '+('r:expand(s, '+q(value)+')' if value else 'nil')+' end')
        elif line.lower().startswith('/goto '):
            emit('goto '+line.split(':',1)[1].lower())
        elif line.startswith(':'):
            emit('::'+line[1:].lower()+'::')
        elif line.lower().startswith('/declare '):
            emit('r:declare(s, '+q(line[9:].strip())+')')
        elif line.lower().startswith('/varset '):
            emit('r:assign(s, '+q(line[8:].strip())+', false)')
        elif line.lower().startswith('/varcalc '):
            emit('r:assign(s, '+q(line[9:].strip())+', true)')
        elif line.lower().startswith('/call '):
            name,*args=line[6:].strip().split(None,1)
            calls.append(name.lower())
            emit('r:invoke(s, '+q(name.lower())+', '+q(args[0] if args else '')+')')
        elif line.lower().startswith('/delay '):
            t,*expr=line[7:].strip().split(None,1)
            emit('r:delay(s, '+q(t)+', '+q(expr[0] if expr else '')+')')
        elif line.lower().startswith('/for '):
            nonlocal nloop
            m=re.fullmatch(r'/for\s+(\w+)\s+(.+?)\s+to\s+(.+)',line,re.I)
            assert m,line
            name,start,stop=m.groups();nloop+=1; idx='_i'+str(nloop)
            emit('for '+idx+' = r:number(s, '+q(start)+'), r:number(s, '+q(stop)+') do')
            level+=1;loops.append(name.lower())
            emit('r:set(s, '+q(name)+', '+idx+')')
        elif line.lower().startswith('/next '):
            assert loops.pop()==line.split()[1].lower(),line
            level-=1;emit('end')
        else:
            assert line.startswith('/'),line
            emit('r:command(s, '+q(line)+')')
    for lineno,raw in enumerate(lines,1):
        l=raw.strip()
        # Correct source-level legacy bugs in the Lua version only.
        l=l.replace('${ChatSender.Right[-2].Left[-1]}','${ChatSender}')
        if l.startswith('/dquery '): l=l.replace('-t 5','-t 1s')
        l=re.sub(r'(/declare\s+DurationMod\s+)int(\s+outer)',r'\1float\2',l)
        if l.startswith('/varset Pearls '):
            l=l.replace('=Emerald','=Pearl')
        if not l:continue
        if l.startswith('|'):
            if in_sub:emit('-- '+l[1:].strip())
            continue
        if l.startswith('#'):
            if m:=re.match(r'#Event\s+(\w+)\s+"(.*)"',l,re.I):
                emit('M.events[#M.events+1] = {'+q(m[1].lower())+', '+q(m[2])+'}')
            elif m:=re.match(r'#bind\s+(\w+)\s+/(\w+)',l,re.I):
                emit('M.binds[ '+q(m[2].lower())+' ] = '+q('bind_'+m[1].lower()))
            elif m:=re.match(r'#Chat\s+(\w+)',l,re.I):emit('M.chat[#M.chat+1] = '+q(m[1].lower()))
            else:assert l.lower().startswith('#include'),l
            continue
        if m:=re.match(r'Sub\s+(\w+)(?:\((.*)\))?$',l,re.I):
            if in_sub:
                assert level==1 and not loops,(src,lineno,level,loops)
                level=0;emit('end');emit('')
            name=m[1].lower();subs.append(name)
            params=[]
            if m[2]:
                for param in m[2].split(','):
                    p=param.strip().split()
                    params.append([p[-1],p[0] if len(p)>1 else 'string'])
            emit('function M.'+name+'(r, ...)');level=1;in_sub=True
            emit('local s = r:frame({'+', '.join('{'+q(n)+', '+q(t)+'}' for n,t in params)+'}, ...)')
            continue
        assert in_sub,(src,lineno,l)
        try:
            if l.startswith('} else /if'):
                expr,body=condition(l[7:].strip());assert body=='{',l
                level-=1;emit('elseif r:condition(s, '+q(expr)+') then');level+=1
            elif l=='} else {':
                level-=1;emit('else');level+=1
            elif l=='}':level-=1;emit('end')
            else:cmd(l)
            assert level>=1,(src,lineno,l)
        except Exception as e:raise RuntimeError(f'{src.name}:{lineno}: {l}') from e
    assert in_sub and level==1 and not loops
    level=0;emit('end');emit('');emit('return M')
    assert len(subs)==len(set(subs))
    generated='\n'.join(out)+'\n'
    if src.name=='auto_CLR.mac':
        generated=generated.replace('local M = {}', "local Tank = require('automacros.tank')\nlocal M = {}",1)
        start=generated.index('    -- -Set Main Tank')
        stop=generated.index('    -- -Declare spell variables',start)
        generated=generated[:start]+'    Tank.initialize(r, s)\n'+generated[stop:]
        start=generated.index('function M.tankchangecheck(r, ...)')
        stop=generated.index('\nreturn M',start)
        generated=generated[:start]+'function M.tankchangecheck(r, ...)\n    Tank.update(r, r:frame({}, ...))\nend\n'+generated[stop:]
        point='    r:invoke(s, [=[configheal]=], [=[]=])\n'
        assert generated.count(point)==1
        generated=generated.replace(point,point+'    if Tank.priorityHeal(r, s) then return end\n')
    if src.name=='auto_WAR.mac':
        generated=generated.replace('local M = {}',"local War = require('automacros.warrior')\nlocal M = {}",1)
        start=generated.index('function M.classmainloop(r, ...)')
        stop=generated.index('function M.classvarsetup',start)
        generated=generated[:start]+'function M.classmainloop(r, ...)\n    War.tick(r)\nend\n\n'+generated[stop:]
        start=generated.index('function M.checkaggro(r, ...)')
        stop=generated.index('function M.downtimediscs',start)
        block=generated[start:stop]
        defense=block.index('    -- --Defensive setup')
        aggro=block.index('    -- --Aggro management')
        reaction=block.index('    -- --Reaction Discs')
        finish=block.index('    do return nil end',reaction)
        d=block[defense:aggro]
        a=block[aggro:reaction]
        reactivity=block[reaction:finish]
        # Replace the legacy hardcoded Dichotomic Shield ID and wait with the selected discipline.
        d=re.sub(r'        r:command\(s, \[=\[/docommand /disc 49000\]=\]\)\n        r:delay[^\n]*\n        r:command[^\n]*\n','        r:invoke(s, [=[discnow]=], [=["${bmdisc}"]=])\n',d)
        header='function M.checkaggro(r, ...)\n    local s = r:frame({}, ...)\n    r:declare(s, [=[badaggro int local 0]=])\n    r:set(s, "badaggro", r.warriorBadAggro or 0)\n'
        tail='    if r:condition(s, [=[${Me.PctHPs}<30]=]) then defensive(); aggro() else aggro(); defensive() end\n'
        header+='    if War.mitigate(r) then return end\n'
        generated=generated[:start]+header+'    local function defensive()\n'+d+'    end\n    local function aggro()\n'+a+'    end\n'+tail+reactivity+'end\n\n'+generated[stop:]
        generated=generated.replace('\nreturn M','\nfunction M.discqueue(r,spell) return War.discipline(r,spell,true) end\nfunction M.discnow(r,spell) return War.discipline(r,spell,false) end\nfunction M.aanow(r,id) return War.aa(r,id) end\nfunction M.abilitynow(r,name) return War.ability(r,name) end\n\nreturn M')
    if src.name=='auto_WAR.mac':
        patterns=['You cannot #*#','You can not #*#','You can only #*#','You must #*#',
                  'You do not have #*#','You do not seem to have ability #*#',
                  'You have not recovered #*#','You are not #*#','You are too #*#',
                  'Your discipline #*#','Your ability #*#']
        additions='\n'.join('M.events[#M.events+1] = {'+q('discreject')+', '+q(pattern)+'}' for pattern in patterns)
        generated=generated.replace('M.chat = {}','M.chat = {}\n'+additions,1)
        generated=generated.replace('\nreturn M','\nfunction M.event_discreject(r,line) return War.rejection(r,line) end\n\nreturn M',1)
    if src.name=='auto_BRD.mac':
        generated=generated.replace('local M = {}',"local Bard = require('automacros.bard')\nlocal M = {}",1)
        start=generated.index("    elseif r:condition(s, [=[${Spell[Selo's Sonata].Stacks}")
        stop=generated.index('    end\n',start)
        generated=generated[:start]+"    else\n        Bard.selo(r)\n"+generated[stop:]
        block=generated.index('function M.combatsongs(r, ...)')
        start=generated.index('    if r:condition(s, [=[${Target.Type.Equal[NPC]}',block)
        stop=generated.index('    do return nil end',start)
        generated=generated[:start]+'    Bard.scheduleCombat(r)\n'+generated[stop:]
        point='    r:command(s, [=[/cast ${Me.Gem[${nextsong}]}]=])\n'
        assert generated.count(point)==1
        generated=generated.replace(point,'    Bard.beforeSong(r, r:get(s, "nextsong"))\n'+point)
    outfile.write_text(generated)
    return set(subs),set(calls)

def main():
    p=argparse.ArgumentParser();p.add_argument('source',type=Path);p.add_argument('destination',type=Path)
    a=p.parse_args();a.destination.mkdir(parents=True,exist_ok=True)
    shared,shared_calls=convert(a.source/'auto_subs.inc',a.destination/'shared.lua')
    for c in ('CLR','BRD','WAR'):
        subs,calls=convert(a.source/f'auto_{c}.mac',a.destination/f'{c.lower()}.lua')
        missing=(calls|shared_calls)-(subs|shared)
        assert not missing,(c,missing)
        print(c,len(subs),'class functions;',len(shared),'shared functions')
if __name__=='__main__':main()
