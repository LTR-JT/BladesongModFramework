local root=assert(os.getenv('BMF_TEST_ROOT'))..'/Framework/shared/BladesongFramework/'
local file=assert(io.open(root..'integrations/preconstruction_library.lua'));local source=file:read('*a');file:close()
local function body(name,next_name,last)
 local pattern='function '..name..'(.-)\nend\n'..(next_name and '\nfunction '..next_name or '')
 local result
 if last then for found in source:gmatch(pattern)do result=found end else result=source:match(pattern)end
 return assert(result,name)
end
local function widget(id)
 return {GetAddress=function()return id end,SetVisibility=function(self,v)self.visibility=v end}
end
local panel,close,ui,catalogue=widget(1),widget(2),widget(3),widget(4)
local shown=true
function ui:IsInViewport()return shown end;function ui:IsVisible()return shown end
ui.GameplayValuesSection={IsVisible=function()return shown end}
local forge={ForgeModeFrontend={ForgeModeUi=ui},GetAddress=function()return 5 end}
local creations,holds,resizes,resets=0,0,0,0
local previews=0
local env=setmetatable({},{__index=_G})
env.is_valid=function(o)return type(o)=='table'end
env.find_forge=function()return forge end
env.PCL151723_UI={[1]={close=close}}
env.pcl15171_create_panel=function()creations=creations+1;return panel end
env.pcl151723_references=function()return ui end
env.pcl261125_track_forge_widget=function()end
env.pcl151727_draft=function()return nil end
env.pcl151710_library_top=function()return 500 end
env.pcl151710_position_widget=function()end
env.pcl151723_resize=function()resizes=resizes+1 end
env.pcl151737_start_holds=function()holds=holds+1 end
env.pcl15179_schedule=function(_,callback)callback()end
env.pcl151727_queue_previews=function()previews=previews+1 end
env.BMF_PCL_DIRECT_ANCHOR=function()return true end
env.BMF_PCL_NATIVE_DOCK={mount=function()return nil,'fixture viewport fallback'end}
env.log=function()end
env.pcl15177_reset_forge_references=function()resets=resets+1;env.PCL151710_MENU_STATE=nil end
env.pcl151722_create_launcher=function()error('A persistent dock must never construct the PCL toolbar button')end
env.PCL151761_MENU_BASE=function()error('Automatic docking must not select a Forge mode or capture UI-only input')end
env.pcl151761_dismiss_layer=function()error('The dock must not install a full-screen click blocker')end
env.pcl151760_release_input=function()error('The dock must not change normal Forge input when no modal input is held')end
assert(load('function pcl151710_set_menu_visible'..body('pcl151710_set_menu_visible',nil,true)..'\nend','visible','t',env))()
assert(load('function pcl151711_align_launcher'..body('pcl151711_align_launcher','pcl15171_inject_catalogue')..'\nend','align','t',env))()
assert(load('function pcl15171_inject_catalogue'..body('pcl15171_inject_catalogue','pcl15171_active_catalogue')..'\nend','inject','t',env))()
assert(env.pcl15171_inject_catalogue(catalogue))
local state=env.PCL151710_MENU_STATE
assert(state.docked and state.open and state.launcher==nil and panel.visibility==0 and close.visibility==1)
assert(creations==1 and holds==1 and previews==1,'The dock initializes saved previews without a launcher click')
assert(env.pcl15171_inject_catalogue(catalogue)and creations==1 and resets==0,'Repeated monitoring must reuse the dock without a launcher')
env.pcl151710_set_menu_visible(false)
assert(state.open and panel.visibility==0,'Legacy placement/close actions must not permanently dismiss the dock')
local released=0
env.PCL151760_INPUT_LOCKED=true
env.pcl151760_release_input=function()released=released+1;env.PCL151760_INPUT_LOCKED=false;state.open=false;panel:SetVisibility(1)end
env.pcl151710_set_menu_visible(true)
assert(released==1 and state.open and panel.visibility==0,'Release old modal capture before restoring the persistent dock')
shown=false;env.pcl151711_align_launcher(state);assert(not state.open and panel.visibility==1,'Hide with the native Forge UI')
shown=true;env.pcl151711_align_launcher(state);assert(state.open and panel.visibility==0,'Restore with the native Forge UI')
local previous=state
forge.GetAddress=function()return 6 end
assert(env.pcl15171_inject_catalogue(catalogue)and creations==2 and resets==1 and env.PCL151710_MENU_STATE~=previous,'A new Forge visit gets a fresh dock')
print('PASS: persistent right-side PCL dock has no launcher, close/modal blocker, input capture or automatic stage switch; handles repeated monitoring and Forge visits')
