-- Share the game's animated/pinnable sidebar instead of following it in viewport space.
local M={}
function M.mount(panel,reference,make,valid)
 local found,host=pcall(function()return reference.CollapsibleRightSidebar.Content end)
 if not found or not valid(host)then return nil,'Native right-sidebar content is unavailable'end
 local original=host:GetContent()
 if not valid(original)then return nil,'Native right-sidebar content is empty'end
 local made,column=pcall(make,'VerticalBox')
 if not made or not valid(column)then return nil,'Native dock container unavailable'end
 local ok,why=pcall(function()
  column:SetVisibility(4)
  panel:RemoveFromParent()
  original:RemoveFromParent()
  host:SetContent(column)
  local native_slot=column:AddChildToVerticalBox(original)
  native_slot:SetSize({Value=1,SizeRule=0});native_slot:SetHorizontalAlignment(0)
  local slot=column:AddChildToVerticalBox(panel)
  slot:SetSize({Value=1,SizeRule=0});slot:SetHorizontalAlignment(0)
  slot:SetPadding({Left=0,Top=44,Right=0,Bottom=0})
 end)
 if not ok then
  pcall(function()panel:RemoveFromParent();original:RemoveFromParent();host:SetContent(original)end)
  return nil,'Native dock attachment failed: '..tostring(why)
 end
 return {host=host,original=original,column=column,panel=panel}
end
function M.unmount(state,valid)
 if not state or state.detached then return end
 state.detached=true
 if valid(state.panel)then state.panel:RemoveFromParent()end
 if valid(state.host)and valid(state.column)then
  local current=state.host:GetContent()
  if valid(current)and current:GetAddress()==state.column:GetAddress()and valid(state.original)then
   state.original:RemoveFromParent()
   state.host:SetContent(state.original)
  end
 end
end
return M
