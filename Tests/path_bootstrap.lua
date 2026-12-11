local repository=assert(os.getenv('BMF_TEST_ROOT'))..'/Framework/shared/BladesongFramework/'
local actual_loadfile=loadfile;local actual_open=io.open
local mods='C:/Program Files (x86)/Steam/steamapps/common/Bladesong/Bladesong/Binaries/Win64/ue4ss/Mods/'
local canonical=mods..'shared/BladesongFramework/'
local nested=mods..'PreconstructionLibraryProbe/Scripts/../../shared/BladesongFramework/../../PreconstructionLibraryProbe/Scripts/../../shared/BladesongFramework/'
assert(#(nested..'internal/game_services.lua')>259,'Fixture must reproduce the reported Windows path failure')
local shared={};local captured
local env=setmetatable({},{__index=_G})
env.ModRef={GetSharedVariable=function(_,k)return shared[k]end,SetSharedVariable=function(_,k,v)shared[k]=v end}
env.io=setmetatable({},{__index=io})
env.io.open=function(path,...)
 assert(#path<260,'Unnormalized file path exceeds Windows limit: '..path)
 assert(path:sub(1,#canonical)==canonical,path)
 return actual_open(repository..path:sub(#canonical+1),...)
end
env.loadfile=function(path,...)
 assert(#path<260,'Unnormalized module path exceeds Windows limit: '..path)
 assert(path:sub(1,#canonical)==canonical,path)
 if path==canonical..'integrations/preconstruction_library.lua'then return function(context)
  captured=context.scripts
  -- Re-enter the actual API exactly as the legacy PCL integration does.
  local nested_api=assert(actual_loadfile(repository..'api.lua','t',env))(context.scripts..'../../shared/BladesongFramework/')
  assert(nested_api.root==canonical)
 end end
 return actual_loadfile(repository..path:sub(#canonical+1),'t',env)
end
local F=assert(actual_loadfile(repository..'api.lua','t',env))(nested)
assert(F.root==canonical)
F._set('status',F._json.encode({ready=true,sha256='309b3f1c0406e524425c8fdf72a0e71599de09c08c74843225c2e2d311a68acf',branch='bleedingedge',buildid='27260555'}))
F.RegisterMod({id='PreconstructionLibraryProbe',name='PCL',version='1.0.0'})
assert(F.StartIntegration('pcl.library'))
assert(captured==mods..'PreconstructionLibraryProbe/Scripts/','Integration assets/data must remain in the owning mod folder')
assert(F.GetNativeHelper('pcl_local_cache_151733.dll')==canonical..'native/27260555/pcl_local_cache_151733.dll')
local windows=nested:gsub('/','\\')
assert(assert(actual_loadfile(repository..'api.lua','t',env))(windows).root==canonical)
print('PASS: real nested PCL API bootstrap normalizes Windows paths before file access and preserves mod data/native helper locations')
