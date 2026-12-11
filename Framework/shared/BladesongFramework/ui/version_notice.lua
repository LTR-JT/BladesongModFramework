-- Engine-only menu notice stays available when game-specific mod features are gated.
local F=...
local N={};local entries={};local last_error
function N.Message(identity,mods,allowed,reason)
 if not identity.ready then return 'Checking mod compatibility with the game version...'end
 local names={}
 for _,mod in ipairs(mods)do
  local status=mod.runtime_compatibility
  if mod.id~='BladesongModFramework'and status and not status.allowed and status.state=='version-mismatch'then names[#names+1]=mod.name end
 end
 table.sort(names)
 if allowed and #names==0 then return nil end
 local build=tostring(identity.buildid or 'unknown')
 return 'MODS DISABLED - GAME VERSION MISMATCH\nBladesong '..tostring(identity.branch or 'unknown')..' build '..build..
  '\n'..(#names>0 and table.concat(names,', ')or 'Framework gameplay features')..
  '\nUpdate mods and framework for this build.'
end
local function text(value)return StaticFindObject('/Script/Engine.Default__KismetTextLibrary'):Conv_StringToText(value)end
local function canvas(widget,class,seen)
 if not F._valid(widget)or seen[widget:GetAddress()]then return end
 seen[widget:GetAddress()]=true
 if widget:IsA(class)then return widget end
 local ok,count=pcall(function()return widget:GetChildrenCount()end)
 if ok then for i=0,math.min(count,256)-1 do local found=canvas(widget:GetChildAt(i),class,seen);if found then return found end end end
end
local function mount(menu)
 local panel=canvas(menu.WidgetTree.RootWidget,StaticFindObject('/Script/UMG.CanvasPanel'),{})
 if not panel then
  assert(F._valid(menu.VersionText),'No supported main menu notice anchor')
  return {owner=menu,label=menu.VersionText,original=menu.VersionText:GetText(),fallback=true}
 end
 local border=StaticConstructObject(StaticFindObject('/Script/UMG.Border'),menu.WidgetTree)
 local label=StaticConstructObject(StaticFindObject('/Script/UMG.TextBlock'),menu.WidgetTree)
 border:SetBrushColor({R=.10,G=.015,B=.01,A=.96});border:SetPadding({Left=16,Top=10,Right=16,Bottom=10})
 if F._valid(menu.VersionText)then local font=menu.VersionText.Font;font.Size=18;label:SetFont(font)end
 label:SetAutoWrapText(true);label:SetJustification(1)
 label:SetColorAndOpacity({SpecifiedColor={R=1,G=.76,B=.36,A=1},ColorUseRule=0})
 label:SetVisibility(4);border:SetVisibility(4);border:SetContent(label)
 local slot=panel:AddChildToCanvas(border)
 slot:SetAnchors({Minimum={X=.5,Y=1},Maximum={X=.5,Y=1}})
 slot:SetAlignment({X=.5,Y=1});slot:SetPosition({X=0,Y=-24});slot:SetSize({X=860,Y=132});slot:SetZOrder(10000)
 return {owner=menu,label=label,border=border}
end
function N.Tick()
 local allowed,reason=F.CheckGameCompatibility('BladesongModFramework')
 local raw=F._get('status');local identity=raw and F._json.decode(raw)or {}
 local message=N.Message(identity,F.GetRegisteredMods(),allowed,reason)
 for id,entry in pairs(entries)do
  if not F._valid(entry.owner)or not F._valid(entry.label)then entries[id]=nil end
 end
 for _,menu in pairs(FindAllOf('WBP_MainMenu_C')or {})do
  if F._valid(menu)and menu:IsVisible()then
   local ok,err=pcall(function()
    local id=menu:GetAddress();local entry=entries[id]
    if message and not entry then entry=mount(menu);entries[id]=entry end
    if entry then
     if message~=entry.message then
      entry.label:SetText(message and text(message)or(entry.fallback and entry.original or text('')))
      entry.message=message
     end
     if entry.border then entry.border:SetVisibility(message and 4 or 1)end
    end
   end)
   if not ok and tostring(err)~=last_error then last_error=tostring(err);print('[BMF Version Notice] '..last_error..'\n')end
  end
 end
end
return N
