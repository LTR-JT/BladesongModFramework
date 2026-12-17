local root=assert(os.getenv('BMF_TEST_ROOT'))..'/Framework/shared/BladesongFramework/'
local J=assert(loadfile(root..'json.lua'))()
local now=100;local calls={};local state={ready=true,game='Steam build 27260555',buildid='27260555',branch='bleedingedge',sha256='verified-hash'}
local F={VERSION='fixture',API_VERSION='1.0.0',errors={'PRIVATE ERROR CONTENT'},_json=J}
function F._get()return J.encode(state)end
function F.GetCompatibilityData()return {id='bleedingedge-27260555',buildid='27260555',branch='bleedingedge',native_helpers={['forge_scene.dll']={path='native/27260555/forge_scene.dll',verified=true}}}end
function F.GetRegisteredMods()return {{id='Example',name='Example',version='1.2.3',status='disabled',dependencies={BladesongModFramework='^0.1.29'},settings={secret='PRIVATE SETTINGS'},runtime_compatibility={state='version-mismatch',allowed=false}}}end
local function object(methods)methods.IsValid=function()return true end;return methods end
local env=setmetatable({os={time=function()return now end},FindFirstOf=function()return object({GetProjectVersion=function()return 'Bladesong-labeled-version'end,GetProjectVersionShort=function()return 'short-label'end})end,
 StaticFindObject=function()return object({GetEngineVersion=function()return 'UE-version'end,GetBuildVersion=function()return 'engine-label'end})end},{__index=_G})
function F.StartJob(operation,args,callback)
 calls[#calls+1]={operation=operation,args=args}
 if operation=='diagnostics-inventory'then
  callback({status='complete',mods={{folder='Example',enabled=false},{folder='Ordinary',enabled=true,metadata_json=J.encode({name='Ordinary',version='2.0.0',game_builds={'older-build'},config={token='PRIVATE TOKEN'}})},
   {folder='NoManifest',enabled='unknown'},{folder='Malformed',metadata_json='false'}}})
 else callback({status='complete'})end
end
local D=assert(loadfile(root..'internal/crash_diagnostics.lua','t',env))(F)
D.Tick();assert(#calls==2 and calls[2].operation=='diagnostics')
local report=calls[2].args.report;assert(report.game.project_version=='Bladesong-labeled-version'and report.game.steam_build=='27260555')
assert(report.game.engine_version=='UE-version'and report.native_helpers[1].verified_for_profile)
local indexed={};for _,m in ipairs(report.mods)do indexed[m.folder]=m end
assert(indexed.Example.allowed==false and indexed.Example.enabled==false and indexed.Example.compatibility=='version-mismatch')
assert(#indexed.Example.declared_game_builds==0 and indexed.Example.effective_framework_build=='27260555')
assert(indexed.Ordinary.declared_game_builds[1]=='older-build'and indexed.Ordinary.effective_framework_build=='unknown')
assert(indexed.NoManifest.version=='unknown'and indexed.Malformed.version=='unknown')
local wire=J.encode(report)..D.Render(report);assert(not wire:find('PRIVATE',1,true),'Never serialize arbitrary settings or error strings')
now=102;D.Tick();assert(#calls==2,'Unchanged snapshots must not write every frame')
state.buildid='new-unknown';now=104;D.Tick();assert(#calls==3 and calls[3].args.report.game.steam_build=='new-unknown')
now=165;D.Tick();assert(#calls==5,'Inventory and crash heartbeat refresh at most once per minute')
env.FindFirstOf=function()error('unavailable')end
env.StaticFindObject=function()return object({})end
assert(D.Snapshot().game.project_version=='unknown','Missing reflected labels must not be guessed')
print('PASS: crash diagnostics distinguish declared and effective builds, inventory unregistered mods, preserve unknowns, exclude private configuration and throttle heartbeat writes')
