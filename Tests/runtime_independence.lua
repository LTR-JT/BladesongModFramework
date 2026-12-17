-- Mocked UE4SS lifecycle; actual framework startup runs with optional manager imports forbidden.
local repo=assert(os.getenv('BMF_TEST_ROOT'))
local env=setmetatable({},{__index=_G});env._G=env
local state,operations={},{}
local F={VERSION='0.1.8',API_VERSION='1.0.0',errors={}}
F._json=assert(loadfile(repo..'/Framework/shared/BladesongFramework/json.lua'))()
function F._get(k)return state[k]end
function F._set(k,v)state[k]=v end
function F.BindMod(id)assert(id=='BladesongModFramework')end
function F._applyCompatibility()return{id='fixture',status='verified'}end
function F.GetCompatibilityData()return{id='fixture',status='verified'}end
function F.GetRegisteredMods()return{}end
function F.Poll()end
function F.Ready(callback)callback()end
local compatible=true
function F.CheckGameCompatibility()return compatible end
function F.GetSettings(id)assert(id=='BladesongModFramework');return{}end
function F._valid(object)return type(object)=="table" end
local native_load=loadfile
function env.loadfile(path,...)
 assert(not path:find('BladesongModManager',1,true)and not path:find('manager.lua',1,true),'Runtime imported manager')
 if path:match('api.lua$')then return function()return F end end
 if path:match('worker_client.lua$')then return function()return{StartJob=function(op,args,callback)
  assert(op=='identify'or op=='settings'or op=='diagnostics-inventory'or op=='diagnostics','Runtime attempted management operation');operations[#operations+1]=op
  callback({identity={sha256='fixture',branch='unknown'},status='complete'})
 end,Poll=function()end}end end
 if path:match('creative_host.lua$')then return function()return{Tick=function()end}end end
 if path:match('version_notice.lua$')then return function()return{Tick=function()end}end end
 if path:match('forge_controls.lua$')then return native_load(path,'t',env)end
 return native_load(path,...)
end
function env.ExecuteInGameThreadWithDelay(_,callback)env.tick=callback end
function env.RegisterHook(path)assert(path=='/Script/CommonUI.CommonButtonBase:HandleButtonClicked');env.forge_hook_registered=true end
function env.StaticFindObject()return nil end
function env.FindFirstOf()return nil end
assert(native_load(repo..'/Framework/BladesongModFramework/Scripts/main.lua','t',env))()
assert(env.BMF_MANAGER==nil and env.forge_hook_registered and state.status:find('"ready":true',1,true))
env.tick();assert(operations[1]=='identify'and operations[2]=='diagnostics-inventory'and operations[3]=='diagnostics'and operations[4]=='settings')
assert(not env.BMF_DIAGNOSTIC_ERROR,'Framework-only diagnostics must start with the ordinary runtime')
compatible=false;env.BMF_RUNTIME_STARTED=false;env.forge_hook_registered=false
assert(native_load(repo..'/Framework/BladesongModFramework/Scripts/main.lua','t',env))()
assert(not env.forge_hook_registered,'Unknown game build must not register Forge control hooks')
local manifest=io.open(repo..'/../PreconstructionLibrary/mod.json','rb');if manifest then local m=F._json.decode(manifest:read('*a'));manifest:close();assert(m.dependencies.BladesongModFramework and not m.dependencies.BladesongModManager)end
print('PASS: mocked framework lifecycle and PCL metadata require no manager; no network or deployment operation in runtime startup')

