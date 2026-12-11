local root=assert(os.getenv('BMF_TEST_ROOT'))..'/Framework/shared/BladesongFramework/'
local gate=assert(loadfile(root..'compat/gate.lua'))()
local patch={id='known',sha256='abc',buildid='123'}
local ok,reason,state=gate.check({},patch);assert(not ok and state=='identifying')
ok,reason,state=gate.check({ready=true,sha256='new',branch='bleedingedge',buildid='456'},{id='unknown'})
assert(not ok and state=='version-mismatch'and reason:find('456',1,true))
assert(gate.check({ready=true,sha256='ABC',buildid='123'},patch))
assert(not gate.check({ready=true,sha256='abc',buildid='124'},patch))
assert(not gate.check({ready=true,sha256='abc'},patch,{'other'}))
assert(gate.check({ready=true,sha256='abc'},patch,{'known'}))
local shared={};ModRef={GetSharedVariable=function(_,k)return shared[k]end,SetSharedVariable=function(_,k,v)shared[k]=v end}
function StaticFindObject()return nil end
local F=assert(loadfile(root..'api.lua'))(root)
F._set('epoch','current');F.RegisterMod({id='Example',name='Example mod',version='1.0.0'})
F._set('status',F._json.encode({ready=true,sha256='new',branch='bleedingedge',buildid='27260555'}))
assert(not F.CheckGameCompatibility('Example'))
local mods=F.GetRegisteredMods();assert(mods[1].status=='disabled'and mods[1].runtime_compatibility.state=='version-mismatch')
F._set('epoch','next');assert(F.GetRegisteredMods()[1].runtime_compatibility==nil,'Do not show stale failures from a previous runtime generation')
local notice=assert(loadfile(root..'ui/version_notice.lua'))(F)
local message=notice.Message({ready=true,buildid='27260555',branch='bleedingedge'},mods,false)
assert(message:find('MODS DISABLED',1,true)and message:find('Example mod',1,true)and message:find('27260555',1,true))
assert(not notice.Message({ready=true},{},true),'No warning for compatible mods')
assert(notice.Message({}, {}, false):find('Checking',1,true),'Never claim mods disabled during identification')
assert(notice.Message({ready=true},mods,true),'A mod-specific adapter failure still shows on a supported framework build')
-- Actual unknown-build startup: the PCL runtime and FT network service never load.
for _,fixture in ipairs({{'PreconstructionLibrary','PreconstructionLibraryProbe'},{'ForgedTogether','ForgedTogether'}})do
 local repo=assert(os.getenv('BMF_TEST_ROOT'))
 local file=fixture[1]=='PreconstructionLibrary'and repo..'/../PreconstructionLibrary/Source/PreconstructionLibraryProbe/Scripts/main.lua'or repo..'/../../ForgedTogether/Source/ForgedTogether/Scripts/main.lua'
 local env=setmetatable({},{__index=_G});local runtime_loaded=false
 env.loadfile=function(path)
  if path:match('api.lua$')then return function()return {Ready=function(cb)cb()end,BindMod=function()return true end,CheckGameCompatibility=function()return false,'Game version mismatch'end}end end
  runtime_loaded=true;error('Dependent runtime started on mismatch: '..path)
 end
 assert(loadfile(file,'t',env))();assert(not runtime_loaded)
end
print('PASS: exact identity gate, disabled registry, stale-state isolation, honest menu notice, PCL/FT startup suppression')
