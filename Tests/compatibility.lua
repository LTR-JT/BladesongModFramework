local TEST_ROOT=os.getenv('BMF_TEST_ROOT')or 'BladesongModdingPlatform'
local root=TEST_ROOT..'/Framework/shared/BladesongFramework/'
local J=assert(loadfile(root..'json.lua'))()
local shared={};ModRef={}
function ModRef:GetSharedVariable(k)return shared[k]end
function ModRef:SetSharedVariable(k,v)shared[k]=v end
local function object(o)o=o or {};function o:IsValid()return true end;return o end
local sword=object();local forge=object();function forge:GetPiece()return sword end;function forge:GetPieceV2()return sword end
local gm=object();function gm:GetForgeMode()return forge end
function FindFirstOf(name)if name=='BladesongGameMode'then return gm end end
function StaticFindObject()return object()end
local F=assert(loadfile(root..'api.lua'))(root)
local main='de710959ec9959eef9904ac4dee3763d94e92994e9b28e63baa5b50bae8993d5'
local edge='ab7ef68cf68f04fd8a405e437eec49b979f1f225ac4a799827ba27c776b4721e'
local function identify(hash,branch)F._set('status',J.encode({ready=true,sha256=hash,branch=branch}))end
identify(main,'main');assert(F.GetCompatibilityProfile()=='main-25431485'and F.HasCapability('native.pcl'))
assert(F.GetNativeHelper('fixture.dll','legacy/')=='legacy/fixture.dll')
assert(F.GetCompatibilityData('PreconstructionLibraryProbe').reflected_layouts.FSwordPartData.fields.bHasPrimarySlot.offset==0xD9)
identify(edge,'bleedingedge');assert(F.GetCompatibilityProfile()=='bleedingedge-25940006'and not F.HasCapability('native.pcl'))
assert(F.GetNativeHelper('fixture.dll','legacy/')==nil)
assert(F.GetNativeHelper('pcl_blade_library_151761.dll')==root..'native/25940006/pcl_blade_library_151761.dll')
assert(F.GetNativeHelper('pcl_native_seam.dll','legacy/')==nil) -- historical unsupported native paths stay blocked
assert(F.GetCompatibilityData('PreconstructionLibraryProbe').reflected_layouts.FSwordPartData.fields.bHasPrimarySlot.offset==0xDB)
local p=F.GetCompatibilityData();p.id='corrupted';assert(F.GetCompatibilityData().id=='bleedingedge-25940006')
assert(next(F.GetCompatibilityData('ExampleMod'))==nil)
identify('unknown','bleedingedge');assert(F.GetCompatibilityProfile()=='unknown'and not F.HasCapability('native.pcl'))
local current_edge='10a1e8198a781b50756ff010d03fcec941439ee465da2c3730f78a34edb67963'
identify(current_edge,'bleedingedge');assert(F.GetCompatibilityProfile()=='bleedingedge-26811434')
assert(F.GetNativeHelper('pcl_local_cache_151733.dll')==root..'native/26811434/pcl_local_cache_151733.dll')
assert(F.GetNativeHelper('fixture.dll','legacy/')==nil)
identify(current_edge,'main');assert(F.GetCompatibilityProfile()=='unknown')
local latest_edge='cb6a1687dd2c7c9c5ec8065baf7094f72b098200601f2348816975f384804eb7'
identify(latest_edge,'bleedingedge');assert(F.GetCompatibilityProfile()=='bleedingedge-26892804')
assert(F.GetNativeHelper('pcl_local_cache_151733.dll')==root..'native/26892804/pcl_local_cache_151733.dll')
identify(latest_edge,'main');assert(F.GetCompatibilityProfile()=='unknown')
local november_patch='7e8639a455a57678d8aef90dc72d4b8be2caedf86911f2a3a1e2b1dfe0c2663d'
identify(november_patch,'bleedingedge');assert(F.GetCompatibilityProfile()=='bleedingedge-26945672')
for _,name in ipairs({'pcl_local_cache_151733.dll','pcl_blade_library_151761.dll','pcl_anchor_reload_151756.dll','pcl_download_capture_151762.dll'})do
 assert(F.GetNativeHelper(name)==root..'native/26945672/'..name)
end
identify(november_patch,'main');assert(F.GetCompatibilityProfile()=='unknown')
local december_patch='8f722530c950e464fee2a49ef17de9073ddc4caac06935d07a7ff783e0614c9e'
identify(december_patch,'bleedingedge');assert(F.GetCompatibilityProfile()=='bleedingedge-26977097')
for _,name in ipairs({'pcl_local_cache_151733.dll','pcl_blade_library_151761.dll','pcl_anchor_reload_151756.dll','pcl_download_capture_151762.dll'})do
 assert(F.GetNativeHelper(name)==root..'native/26977097/'..name)
end
identify(december_patch,'main');assert(F.GetCompatibilityProfile()=='unknown')
local latest_patch='309b3f1c0406e524425c8fdf72a0e71599de09c08c74843225c2e2d311a68acf'
identify(latest_patch,'bleedingedge');assert(F.GetCompatibilityProfile()=='bleedingedge-27260555')
for _,name in ipairs({'forge_scene.dll','pcl_local_cache_151733.dll','pcl_blade_library_151761.dll','pcl_anchor_reload_151756.dll','pcl_download_capture_151762.dll'})do
 assert(F.GetNativeHelper(name)==root..'native/27260555/'..name)
end
assert(F.GetCompatibilityData('PreconstructionLibraryProbe').reflected_layouts.ABladeInteractionComponent.fields.ExtraControlLineRenderers.offset==0x348)
identify(latest_patch,'main');assert(F.GetCompatibilityProfile()=='unknown')
F._set('status',J.encode({ready=true,sha256=december_patch,branch='bleedingedge',buildid='27260555'}))
assert(F.GetCompatibilityProfile()=='unknown'and not F.GetNativeHelper('pcl_local_cache_151733.dll'),'A conflicting Steam build cannot borrow an old adapter')

identify(main,'bleedingedge');assert(F.GetCompatibilityProfile()=='unknown'and not F.HasCapability('native.pcl'))
-- Controlled JSON-pack update redirects the unchanged dependent mod's API call.
local original_open=io.open
local fixture=J.decode(assert(original_open(root..'compat/builds/bleedingedge-25940006.json','rb')):read('*a'))
fixture.overrides={functions={current_sword='GetPieceV2'}}
fixture.mod_data={ExampleMod={feature='branch-specific'}}
fixture.native_helpers={['fixture.dll']={verified=true,path='native/bleedingedge/fixture.dll'}}
io.open=function(path,mode)
 if path==root..'compat/builds/bleedingedge-25940006.json'then return {read=function()return J.encode(fixture)end,close=function()end}end
 return original_open(path,mode)
end
identify(edge,'bleedingedge');forge.GetPiece=nil
assert(F.GetCurrentSword()==sword)
assert(F.GetCompatibilityData('ExampleMod').feature=='branch-specific')
assert(F.GetNativeHelper('fixture.dll')==root..'native/bleedingedge/fixture.dll')
identify(main,'main');assert(F.GetCurrentSword()==nil and F.GetCompatibilityData('ExampleMod').feature==nil)
io.open=original_open
print('PASS: exact fingerprint/branch selection; cross-branch native fallback denied; isolated mod data; JSON overrides update unchanged dependent adapters')
