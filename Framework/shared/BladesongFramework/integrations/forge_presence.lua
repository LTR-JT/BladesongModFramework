-- Camera presence for the ordinary Creative Forge, independent of ForgeExpanded.
return function(o)
 local F,scripts=o.framework,o.scripts
 local valid=F._valid
 local function find(path)return StaticFindObject(path)end
 local mathlib=find('/Script/Engine.Default__KismetMathLibrary')
 local layout=find('/Script/UMG.Default__WidgetLayoutLibrary')
 local widgets=find('/Script/UMG.Default__WidgetBlueprintLibrary')
 local model=assert(loadfile(scripts..'presence.lua'))()
 local overlay=assert(loadfile(scripts..'viewport_overlay.lua'))()
 local Renderer=assert(loadfile(scripts..'presence_overlay.lua'))(model,overlay)
 local forge,ui,player,renderer,renderHost
 local self={}
 local function clear()if renderer and valid(renderHost)then pcall(renderer.remove,renderer)end;renderer=nil;renderHost=nil end
 local function context()
  local gm=F.GetGameMode();local current=valid(gm)and gm:IsCreativeMode()and gm.ForgeMode or nil
  if not valid(current)or not valid(current:GetPiece())then clear();forge=nil;ui=nil;player=nil;return end
  local frontend=current:GetFrontend();local current_ui=valid(frontend)and frontend.ForgeModeUi
  if not valid(current_ui)then clear();forge=nil;ui=nil;player=nil;return end
  if not forge or forge:GetAddress()~=current:GetAddress()or not ui or ui:GetAddress()~=current_ui:GetAddress()then clear()end
  forge,ui=current,current_ui;player=ui:GetOwningPlayer()
  if not valid(player)or not valid(player.PlayerCameraManager)then return end
  local pivot=forge:GetTranslationPivot();if not valid(pivot)then return end
  return pivot:K2_GetComponentToWorld(),player.PlayerCameraManager
 end
 function self:camera()
  local transform,camera=context();if not transform then return end
  local p=mathlib:InverseTransformLocation(transform,camera:GetCameraLocation())
  local r=mathlib:InverseTransformRotation(transform,camera:GetCameraRotation())
  return o.wire.pose{x=p.X,y=p.Y,z=p.Z,pitch=r.pitch,yaw=r.Yaw,roll=r.Roll}
 end
 function self:presence(peers,local_peer,now)
  local transform,camera=context()
  if not local_peer or not transform then clear();return end
  if not renderer then
   local class=find('/Game/UI/Shared/WBP_Section.WBP_Section_C')
   if not valid(class)then
    local H=require('UEHelpers');class=find('/Script/AssetRegistry.Default__AssetRegistryHelpers'):GetAsset{PackageName=H.FindOrAddFName('/Game/UI/Shared/WBP_Section'),AssetName=H.FindOrAddFName('WBP_Section_C')}
   end
   local host=widgets:Create(ui,class,player);renderHost=host;assert(valid(host),'Camera marker viewport unavailable.')
   local font=ui.AbilityHistoryPlaceholderText.Font;font.Size=22
   local textlib=find('/Script/Engine.Default__KismetTextLibrary')
   renderer=Renderer.new{host=host,font=font,text=function(s)return textlib:Conv_StringToText(s)end,
    make=function(kind)return StaticConstructObject(find('/Script/UMG.'..kind),host.WidgetTree)end,
    viewport=function()return layout:GetViewportSize(ui),layout:GetViewportScale(ui)end,
    project=function(world)local pixel={};if player:ProjectWorldLocationToScreen(world,pixel,false)then return pixel end end,
    distance=function(p)local c=player.PlayerCameraManager:GetCameraLocation();return math.sqrt((p.X-c.X)^2+(p.Y-c.Y)^2+(p.Z-c.Z)^2)end,
    frame=function(value)
     local t=context();assert(t,'Forge closed while drawing camera markers.')
     local p=mathlib:TransformLocation(t,{X=value.x,Y=value.y,Z=value.z})
     local r=mathlib:TransformRotation(t,{pitch=value.pitch,Yaw=value.yaw,Roll=value.roll})
     return p,mathlib:GetForwardVector(r),mathlib:GetRightVector(r),mathlib:GetUpVector(r)
    end}
  end
  renderer:update(peers,local_peer,now)
 end
 function self:clear()clear()end
 return self
end
