-- The consumer never changes: only framework packs redirect its DLL and event ABI.
local root=assert(os.getenv('BMF_TEST_ROOT'))..'/Framework/shared/BladesongFramework/'
local J=assert(loadfile(root..'json.lua'))();local shared={}
ModRef={GetSharedVariable=function(_,k)return shared[k]end,SetSharedVariable=function(_,k,v)shared[k]=v end}
local old_open=io.open;local callbacks,loaded={},{}
io.open=function(path,mode)
 local file=old_open(path,mode)
 if path:match('compat/builds/bleedingedge%-26977097.json$')then
  local p=J.decode(file:read('*a'));file:close()
  p.overrides={events={forge_serialize='/Script/Fixture.UpdatedForge:SaveV2'}}
  p.event_adapters={forge_serialize={args={{input=2},{input=1}}}}
  return {read=function()return J.encode(p)end,close=function()end}
 end
 return file
end
local original_loadlib=package.loadlib
package.loadlib=function(path,symbol)
 loaded[#loaded+1]={path=path,symbol=symbol}
 if symbol=='multiblade_probe'then return function()return 1 end end
 return function()return path,symbol end
end
function RegisterHook(path,pre,post)callbacks[#callbacks+1]={path=path,pre=pre,post=post};return 10,11 end
local F=assert(loadfile(root..'api.lua'))(root)
local calls={}
local function unchanged_consumer()
 assert(F.CheckGameCompatibility('MultiBlade'))
 local service=assert(F.GetGameService('forge.tools'))
 local path=service.build_tang(1,2)
 assert(F.HookGameEvent('forge_serialize',function(context,a,b)calls[#calls+1]={phase='pre',context=context,a=a,b=b}end,function(context,a,b)calls[#calls+1]={phase='post',context=context,a=a,b=b}end))
 return path
end
F._set('status',J.encode({ready=true,sha256='a64202ae9a2f62d4e50e53f4b3f5a9df525dfcd0f1d1230531ed600c434268d0',branch='main',buildid='26433453'}))
assert(unchanged_consumer()==root..'native/26433453/forge_scene.dll')
assert(callbacks[1].path=='/Script/Bladesong.ForgeMode:SerializeSwordPartActorsToData')
callbacks[1].pre('context','payload',false);callbacks[1].post('context','payload',false)
assert(calls[1].a=='payload'and calls[1].b==false and calls[2].phase=='post')
F._set('status',J.encode({ready=true,sha256='8f722530c950e464fee2a49ef17de9073ddc4caac06935d07a7ff783e0614c9e',branch='bleedingedge',buildid='26977097'}))
assert(unchanged_consumer()==root..'native/26977097/forge_scene.dll')
assert(callbacks[2].path=='/Script/Fixture.UpdatedForge:SaveV2')
callbacks[2].pre('context','payload',false);callbacks[2].post('context','payload',false)
assert(calls[3].a==false and calls[3].b=='payload'and calls[4].phase=='post','Phases and false arguments survive a framework-only event ABI change')
F._set('status',J.encode({ready=true,sha256='future',branch='bleedingedge'}))
assert(not F.CheckGameCompatibility('MultiBlade')and not F.GetGameService('forge.tools')and not F.HookGameEvent('forge_serialize',function()end))
assert(#callbacks==2,'No hook may leak onto an unknown executable')
-- Boot the real, unchanged ForgeExpanded entrypoint against two framework implementations.
local actual_loadfile=loadfile;local starts={}
for _,hash in ipairs({'a64202ae9a2f62d4e50e53f4b3f5a9df525dfcd0f1d1230531ed600c434268d0','8f722530c950e464fee2a49ef17de9073ddc4caac06935d07a7ff783e0614c9e'})do
 local env=setmetatable({},{__index=_G});local client
 env.loadfile=function(path,...)
  if path:match('api.lua$')then return function()return client end end
  if path==root..'integrations/forge_expanded.lua'then return function(context)
   assert(context.scripts:match('[/\\]MultiBlade[/\\]Scripts[/\\]$')and not context.scripts:find('..',1,true))
   starts[#starts+1]=hash
  end end
  return actual_loadfile(path,...)
 end
 client=assert(actual_loadfile(root..'api.lua','t',env))(root)
 client._set('status',J.encode({ready=true,sha256=hash,branch='unknown'}))
 client.RegisterMod({id='MultiBlade',name='ForgeExpanded',version='1.0.0'})
 assert(actual_loadfile(assert(os.getenv('BMF_TEST_ROOT'))..'/Tests/consumers/MultiBlade/Scripts/main.lua','t',env))()
 assert(client.StartIntegration('forge.expanded'))
end
assert(#starts==2 and starts[1]~=starts[2],'Unchanged mod bootstrap must load a new framework implementation exactly once per runtime')
io.open=old_open;package.loadlib=original_loadlib
local source=assert(old_open(assert(os.getenv('BMF_TEST_ROOT'))..'/Tests/consumers/MultiBlade/Scripts/main.lua')):read('*a')
assert(not source:find('native_profiles',1,true)and not source:find('bleedingedge-',1,true)and not source:find('RegisterHook(',1,true),'ForgeExpanded must not own a build list, DLL selection or direct hook registration')
print('PASS: unchanged consumer follows framework-only native path, hook path and argument changes; unknown builds fail closed')
