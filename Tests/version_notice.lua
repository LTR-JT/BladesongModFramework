local root=assert(os.getenv('BMF_TEST_ROOT'))..'/Framework/shared/BladesongFramework/'
local J=assert(loadfile(root..'json.lua'))()
local identity,allowed,menus={},false,{}
local next_id=100;local made={};local slots={}
local function object(value)
 next_id=next_id+1;value=value or {};value.id=next_id
 function value:GetAddress()return self.id end
 function value:IsA(class)return self.kind==class.path end
 return value
end
function StaticFindObject(path)
 if path:find('KismetTextLibrary',1,true)then return {Conv_StringToText=function(_,v)return v end}end
 return {path=path}
end
function StaticConstructObject(class,owner)
 local v=object({owner=owner,kind=class.path});made[#made+1]=v
 function v:SetBrushColor()end;function v:SetPadding()end;function v:SetFont()end
 function v:SetAutoWrapText()end;function v:SetJustification()end;function v:SetColorAndOpacity()end
 function v:SetVisibility(value)self.visibility=value end
 function v:SetContent(value)self.content=value end
 function v:SetText(value)self.text=value end
 return v
end
function FindAllOf(name)assert(name=='WBP_MainMenu_C');return menus end
function RegisterHook()error('Mismatch notice must not install gameplay hooks')end
local function menu(canvas)
 local version=object({Font={Size=12}});function version:GetText()return 'Game version'end;function version:SetText(v)self.text=v end
 local panel=object({kind=canvas and '/Script/UMG.CanvasPanel'or 'Other'})
 function panel:GetChildrenCount()return 0 end
 function panel:AddChildToCanvas(border)
  local slot={border=border};slots[#slots+1]=slot
  function slot:SetAnchors(v)self.anchors=v end;function slot:SetAlignment()end;function slot:SetPosition()end;function slot:SetSize()end;function slot:SetZOrder(v)self.z=v end
  return slot
 end
 local m=object({VersionText=version,WidgetTree={RootWidget=panel}});function m:IsVisible()return true end
 return m
end
local F={_json=J,_get=function()return J.encode(identity)end,_valid=function(o)return type(o)=='table'and not o.dead end,
 CheckGameCompatibility=function()return allowed end,GetRegisteredMods=function()return {{id='MultiBlade',name='ForgeExpanded',runtime_compatibility={allowed=allowed,state='version-mismatch'}}}end}
local N=assert(loadfile(root..'ui/version_notice.lua'))(F)
menus={menu(true)};N.Tick();assert(#slots==1 and slots[1].border.content.text:find('Checking',1,true))
identity={ready=true,branch='bleedingedge',buildid='27260555'};N.Tick()
assert(#slots==1 and slots[1].border.content.text:find('ForgeExpanded',1,true),'Update a single mounted flag after asynchronous identification')
assert(slots[1].border.visibility==4 and slots[1].border.content.visibility==4,'Notice must not intercept menu input')
allowed=true;N.Tick();assert(slots[1].border.visibility==1,'Hide flag on compatible build')
allowed=false;menus[1].dead=true;menus={menu(true)};N.Tick();assert(#slots==2,'Recreate notice after map travel')
menus={menu(false)};N.Tick();assert(menus[1].VersionText.text:find('MODS DISABLED',1,true),'Use native version label if the layout lacks a canvas')
allowed=true;N.Tick();assert(menus[1].VersionText.text=='Game version','Restore native text after fallback warning')
print('PASS: asynchronous menu flag, no duplicate mount, input-transparent widgets, map travel and native-label fallback')
