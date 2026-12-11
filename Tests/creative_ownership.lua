local root=os.getenv('BMF_TEST_ROOT')or 'BladesongModdingPlatform'
local shared=root..'/Framework/shared/BladesongFramework/'
function RegisterHook()end
local mods,visits={},{count=0}
local F={}
local broker={epoch='test'}
function F._get(k)return broker[k]end
function F._set(k,v)broker[k]=v end
function F._valid(o)return type(o)=='table'end
function F.IsReady()return true end
function F.GetRegisteredMods()return mods end
local host=assert(loadfile(shared..'ui/creative_host.lua'))(F,shared)
assert(_G.pcl151762_create_home==nil,'Default framework host leaked PCL globals')
local names={};for _,tab in ipairs(host.environment.PCL_FOLDER_TABS.list())do names[tab.id]=true end
assert(names.creative and names.story and not names.preconstruction)
host.environment.pcl151762_monitor_home=function()visits.count=visits.count+1 end
host.Tick();assert(visits.count==1)
mods={{id='PreconstructionLibraryProbe',enabled=true}};host.Tick();assert(visits.count==2,'A failed provider must leave the framework fallback menu available')
broker.creative_provider_epoch='test';host.Tick();assert(visits.count==2)
mods={{id='PreconstructionLibraryProbe',enabled=false}};host.Tick();assert(visits.count==3)
local provider=setmetatable({pcl151112_script_dir=function()return 'not-an-installed-mod/'end},{__index=_G})
local addon=assert(loadfile(shared..'ui/creative_host.lua'))(F,shared,provider,{provider=true,is_valid=F._valid,log=function()end})
names={};for _,tab in ipairs(addon.environment.PCL_FOLDER_TABS.list())do names[tab.id]=true end
assert(names.creative and names.story and names.preconstruction)
local p=shared..'integrations/preconstruction_library.lua'
local file=io.open(p,'rb')
if file then
 local source=file:read('*a');file:close()
 assert(not source:find('function pcl151762_create_home',1,true)and not source:find('function pcl151762_mount_folder_tabs',1,true))
 assert(source:find("ui/creative_host.lua",1,true))
end
print('PASS: framework owns Creative/Story UI without PCL; enabled provider adds library tab; disabled PCL leaves core available; PCL runtime contains no Creative layout implementation')

-- Framework-only screens have no provider tab: opacity updates must tolerate it.
host.environment.pcl151762_action_opacity({action_visuals={}},nil,.4)

-- The framework-only UI uses a stock container, never a PCL asset.
local previous_find,previous_all,previous_construct=StaticFindObject,FindAllOf,StaticConstructObject
local class={GetAddress=function()return 101 end}
local frame={GetClass=function()return class end}
FindAllOf=function(name)assert(name=='WBP_MainMenu_C');return {{WBP_OptionsMenu={ScreenModeApplyFrame=frame}}}end
local root_widget={SetVisibility=function()end}
StaticConstructObject=function()return root_widget end
StaticFindObject=function(path)
 assert(not path:find('/Game/PCL/',1,true),'Framework-only Creative UI requests PCL assets')
 if path:find('WidgetBlueprintLibrary',1,true)then return {Create=function()return {WidgetTree={},GetAddress=function()return 102 end,SetVisibility=function()end,SetIsEnabled=function()end}end}end
 return {}
end
assert(host.environment.pcl15171_load_widget_assets())
local container=host.environment.pcl15171_create_widget({GetOwningPlayer=function()end},class)
assert(host.environment.pcl15171_widget_by_name(container,'PCL_EntryRoot')==root_widget)
assert(container.WidgetTree.RootWidget==root_widget)
StaticFindObject,FindAllOf,StaticConstructObject=previous_find,previous_all,previous_construct
print('PASS: framework-only Creative uses stock widget root without cooked PCL assets')

-- Unidentified builds must not register reflected UI hooks or enumerate widgets.
do
 local callback,hook_count,scans=nil,0,0
 local old_hook,old_all=RegisterHook,FindAllOf
 RegisterHook=function()hook_count=hook_count+1 end
 FindAllOf=function()scans=scans+1;return {}end
 local waiting={IsReady=function()return false end,GetCompatibilityProfile=function()return 'unknown'end,CheckGameCompatibility=function()return false,'Game version mismatch'end,Ready=function(fn)callback=fn end}
 local proxy=assert(loadfile(shared..'ui/creative_host.lua'))(waiting,shared)
 proxy.Tick();assert(hook_count==0 and scans==0 and callback)
 waiting.IsReady=function()return true end;callback();proxy.Tick()
 assert(hook_count==0 and scans==0,'Unknown build initialized unsafe UI')
 RegisterHook,FindAllOf=old_hook,old_all
end
print('PASS: unknown executable leaves Creative hooks and widget scans inactive')
