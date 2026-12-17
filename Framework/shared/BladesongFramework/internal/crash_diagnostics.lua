-- Framework-only diagnostics. Never read mod settings, relay credentials or saves.
local F=...
local D={inventory={},next_inventory=0,next_snapshot=0}
local function text(value,limit)
 if type(value)~='string'then return 'unknown'end
 return value:gsub('[%z\1-\31]',' '):sub(1,limit or 256)
end
local function strings(value)
 local result={}
 if type(value)=='string'then return {text(value)}end
 if type(value)=='table'then for _,v in ipairs(value)do if #result<32 and type(v)=='string'then result[#result+1]=text(v)end end end
 return result
end
local function label(object,method)
 local ok,value=pcall(function()
  if not object or not object:IsValid()then return nil end
  return object[method](object)
 end)
 if ok and value~=nil then
  if type(value)~='string'then local converted,s=pcall(function()return value:ToString()end);value=converted and s or nil end
  if type(value)=='string'and #value>0 then return text(value)end
 end
 return 'unknown'
end
function D.Snapshot()
 local identity={};pcall(function()identity=F._json.decode(F._get('status')or '{}')end)
 local patch=F.GetCompatibilityData()
 local mods,registered={},{}
 for _,m in ipairs(F.GetRegisteredMods())do registered[m.id]=m end
 local combined={}
 for _,item in ipairs(D.inventory)do combined[item.folder]=item end
 for id in pairs(registered)do combined[id]=combined[id]or {folder=id,enabled='unknown'}end
 for folder,item in pairs(combined)do
  local meta={};if item.metadata_json then pcall(function()meta=F._json.decode(item.metadata_json)end)end
  if type(meta)~='table'then meta={}end
  local m=registered[folder];if m then meta=m end
  local runtime=m and m.runtime_compatibility or {}
  local raw=type(meta.raw_integration)=='table'and meta.raw_integration or {}
  local dependencies=type(meta.dependencies)=='table'and meta.dependencies or {}
  local builds=strings(meta.game_builds or meta.supported_game_builds or raw.game_builds)
  local profiles=strings(meta.supported_profiles)
  local compatibility=runtime.state or (m and 'registered-without-runtime-verdict'or 'not-registered; compatibility unknown')
  mods[#mods+1]={id=text(meta.id or folder,64),folder=text(folder,64),name=text(meta.name or folder),
   version=text(meta.version),enabled=item.enabled,enabled_marker=item.enabled_marker,mods_txt_enabled=item.mods_txt_enabled,
   registered=m~=nil,status=m and text(m.status)or 'not-registered',
   declared_game_builds=builds,declared_profiles=profiles,
   declared_builds_note=#builds==0 and 'Not declared by the mod; do not infer a build from its mod version.'or nil,
   required_framework=text(dependencies.BladesongModFramework),
   compatibility=compatibility,allowed=runtime.allowed,
   effective_framework_profile=m and patch.id or 'unknown',
   effective_framework_build=m and patch.buildid or 'unknown'}
 end
 table.sort(mods,function(a,b)return a.folder<b.folder end)
 local instance,system
 if type(FindFirstOf)=='function'then pcall(function()instance=FindFirstOf('BladesongGameInstance')end)end
 if type(StaticFindObject)=='function'then pcall(function()system=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')end)end
 local helpers={}
 for name,data in pairs(patch.native_helpers or {})do helpers[#helpers+1]={name=text(name),verified_for_profile=data.verified==true,path=text(data.path)}end
 table.sort(helpers,function(a,b)return a.name<b.name end)
 return {schema_version=1,framework=F.VERSION,api=F.API_VERSION,
  game={detected_label=text(identity.game),project_version=label(instance,'GetProjectVersion'),
   project_version_short=label(instance,'GetProjectVersionShort'),engine_version=label(system,'GetEngineVersion'),
   engine_build_label=label(system,'GetBuildVersion'),steam_build=text(identity.buildid),branch=text(identity.branch),
   executable_sha256=text(identity.sha256),identity_ready=identity.ready==true},
  framework_profile={id=text(patch.id),build=text(patch.buildid),branch=text(patch.branch),evidence=text(patch.status,1024)},
  mods=mods,native_helpers=helpers,framework_error_count=#F.errors,
  limitations='Installed/enabled does not prove loaded or causal. Framework verification is distinct from mod-declared build support. No crash handler is replaced. Crash-folder attachments are added on a later launch; original crash files are not modified.'}
end
function D.Render(report)
 local lines={'BLADESONG MOD DIAGNOSTICS','Framework '..report.framework..' / API '..report.api,
  'Game label: '..report.game.project_version..' ('..report.game.project_version_short..')',
  'Steam build: '..report.game.steam_build..' / branch: '..report.game.branch,
  'Engine: '..report.game.engine_version..' / build label: '..report.game.engine_build_label,
  'Executable SHA256: '..report.game.executable_sha256,
  'Framework compatibility profile: '..report.framework_profile.id,'','INSTALLED MODS'}
 for _,m in ipairs(report.mods)do
  lines[#lines+1]=string.format('%s [%s] %s | enabled=%s | %s | %s',m.name,m.id,m.version,tostring(m.enabled),m.status,m.compatibility)
  lines[#lines+1]='  Mod-declared game builds: '..(#m.declared_game_builds>0 and table.concat(m.declared_game_builds,', ')or 'unknown / not declared')
  lines[#lines+1]='  Effective framework build/profile: '..tostring(m.effective_framework_build)..' / '..tostring(m.effective_framework_profile)
 end
 lines[#lines+1]='';lines[#lines+1]=report.limitations
 return table.concat(lines,'\n')..'\n'
end
function D.Tick()
 local now=os.time()
 if now>=D.next_inventory and not D.inventory_pending then
  D.inventory_pending=true;D.next_inventory=now+60
  F.StartJob('diagnostics-inventory',{},function(result)
   D.inventory_pending=false
   if result.status=='complete'then D.inventory=result.mods or {};D.next_snapshot=0 end
  end)
 end
 if D.pending or now<D.next_snapshot then return end
 D.next_snapshot=now+2
 local report=D.Snapshot();local wire=F._json.encode(report)
 if wire==D.last and now<(D.last_saved or 0)+60 then return end
 D.pending=true
 F.StartJob('diagnostics',{report=report,text=D.Render(report)},function(result)
  D.pending=false
  if result.status=='complete'then D.last=wire;D.last_saved=now
  elseif not D.warned then D.warned=true;print('[BMF] Crash diagnostics snapshot could not be written.\n')end
 end)
end
return D
