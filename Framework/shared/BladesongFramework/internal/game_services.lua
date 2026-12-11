-- Stable mod-facing services; only framework packs choose executable-specific code.
local root,F=...
local requirements={MultiBlade={'forge_scene.dll','pcl_local_cache_151733.dll','pcl_blade_library_151761.dll','pcl_download_capture_151762.dll'}}
local S={}
function S.check(mod_id)
 for _,name in ipairs(requirements[mod_id]or{})do
  local path,why=F.GetNativeHelper(name)
  if not path then return false,why end
 end
 return true
end
function S.get(name)
 if name=='game.clock'then return function()
  return StaticFindObject('/Script/Engine.Default__GameplayStatics'):GetRealTimeSeconds(require('UEHelpers').GetWorld())
 end end
 if name=='forge.presence'then return assert(loadfile(root..'integrations/forge_presence.lua'))()end
 if name~='forge.tools'then return nil,'Unknown game service '..tostring(name)end
 local path,why=F.GetNativeHelper('forge_scene.dll');if not path then return nil,why end
 local metadata=F.GetCompatibilityData().native_helpers['forge_scene.dll']
 local tools={}
 for _,export in ipairs({'build_tang','focus','refresh_abilities'})do
  local fn,err=package.loadlib(path,'multiblade_'..export)
  if not fn then return nil,'Forge service export unavailable: '..export..': '..tostring(err)end
  tools[export]=fn
 end
 if metadata.probe~=false then
  local probe,err=package.loadlib(path,'multiblade_probe')
  if not probe then return nil,'Forge service probe unavailable: '..tostring(err)end
  if probe()~=1 then return nil,'Forge native service guard verification failed'end
 end
 return tools
end
return S
