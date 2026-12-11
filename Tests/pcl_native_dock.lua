local root=assert(os.getenv('BMF_TEST_ROOT'))..'/Framework/shared/BladesongFramework/'
local M=assert(loadfile(root..'ui/pcl_native_dock.lua'))()
local id=0
local function widget()
 id=id+1;local w={id=id,children={}}
 function w:GetAddress()return self.id end
 function w:RemoveFromParent()
  local parent=self.parent
  if parent then
   if parent.content==self then parent.content=nil end
   for i,child in ipairs(parent.children)do if child==self then table.remove(parent.children,i);break end end
  end
  self.parent=nil
 end
 function w:GetContent()return self.content end
 function w:SetContent(child)
  if self.content then self.content:RemoveFromParent()end
  child:RemoveFromParent();self.content=child;child.parent=self
 end
 function w:SetVisibility(value)self.visibility=value end
 function w:AddChildToVerticalBox(child)
  child:RemoveFromParent();self.children[#self.children+1]=child;child.parent=self
  local slot={}
  function slot:SetSize(value)self.size=value end
  function slot:SetHorizontalAlignment(value)self.alignment=value end
  function slot:SetPadding(value)self.padding=value end
  child.slot=slot;return slot
 end
 return w
end
local valid=function(value)return type(value)=='table'and not value.dead end
local host,ratings,panel=widget(),widget(),widget();host:SetContent(ratings)
local sidebar={Content=host,pinned=false,animation='native'}
local ui={CollapsibleRightSidebar=sidebar}
local function make(class)assert(class=='VerticalBox');return widget()end
local state=assert(M.mount(panel,ui,make,valid))
assert(host.content==state.column and ratings.parent==state.column and panel.parent==state.column,'Ratings and PCL must share the exact native animated/pinned content hierarchy')
assert(sidebar.pinned==false and sidebar.animation=='native','Do not modify native pin or animation state')
assert(panel.slot.padding.Top==44 and panel.slot.size.SizeRule==0 and state.column.visibility==4)
M.unmount(state,valid);assert(host.content==ratings and not panel.parent,'Teardown restores original sidebar content')
M.unmount(state,valid);assert(host.content==ratings,'Repeated teardown is harmless')
state=assert(M.mount(panel,ui,make,valid));local replacement=widget();host:SetContent(replacement)
M.unmount(state,valid);assert(host.content==replacement,'Never overwrite content replaced by the game')
assert(not M.mount(panel,{},make,valid),'Unsupported sidebar layouts retain the viewport fallback')
host:SetContent(ratings)
local function broken_make()local w=widget();w.AddChildToVerticalBox=function()error('slot unavailable')end;return w end
assert(not M.mount(panel,ui,broken_make,valid)and host.content==ratings,'A failed attachment restores the native panel')
print('PASS: PCL shares native pin/animation hierarchy, preserves native controls and restores content on teardown or attachment failure')
