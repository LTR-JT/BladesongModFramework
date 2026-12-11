local M={}
function M.mount(ui, panel, make, button, valid)
    local canvas_class=StaticFindObject('/Script/UMG.CanvasPanel')
    local content_class=StaticFindObject('/Script/UMG.ContentWidget')
    local user_class=StaticFindObject('/Script/UMG.UserWidget')
    local branch=valid(ui.AppliedAbilityButtonContainer) and ui.AppliedAbilityButtonContainer or ui.AbilitiesParent
    assert(valid(branch), 'Native Blade Mode panel is unavailable.')
    local function parent_of(widget)
        local parent=widget:GetParent()
        if valid(parent) then return parent end
        -- A UserWidget's root does not report its owning UserWidget as Parent.
        -- Cross that WidgetTree boundary before looking for the layout slot.
        local outer=widget:GetOuter()
        local owner
        if valid(outer) then owner=outer:GetOuter() end
        if valid(owner) and owner~=ui and owner:IsA(user_class) then return owner end
    end
    local parent=parent_of(branch)
    local depth=0
    while valid(parent) and not parent:IsA(canvas_class) and not parent:IsA(content_class) and depth<16 do
        branch=parent;parent=parent_of(branch);depth=depth+1
    end
    assert(valid(parent), 'Native Blade Mode layout host is unavailable: '..branch:GetFullName())
    local add
    if parent:IsA(content_class) then
        add=function(widget) parent:SetContent(widget) end
    else
        assert(parent:IsA(canvas_class), 'Unsupported Blade Mode layout host: '..parent:GetFullName())
        local slot=branch.Slot
        local a=slot.LayoutData
        local original={anchors={Minimum={X=a.Anchors.Minimum.X,Y=a.Anchors.Minimum.Y},Maximum={X=a.Anchors.Maximum.X,Y=a.Anchors.Maximum.Y}},
            alignment={X=a.Alignment.X,Y=a.Alignment.Y},offsets={Left=a.Offsets.Left,Top=a.Offsets.Top,Right=a.Offsets.Right,Bottom=a.Offsets.Bottom},
            auto=slot.bAutoSize,z=slot.ZOrder}
        add=function(widget)
            local target=parent:AddChildToCanvas(widget)
            target:SetAnchors(original.anchors);target:SetAlignment(original.alignment)
            target:SetOffsets(original.offsets);target:SetAutoSize(original.auto);target:SetZOrder(original.z)
        end
    end
    local root=make('VerticalBox')
    local controls,seen={},{ }
    local function retain(widget)
        if not valid(widget) or seen[widget:GetAddress()] then return end
        seen[widget:GetAddress()]=true
        controls[#controls+1]={widget=widget,visibility=widget:GetVisibility()}
    end
    for _,name in ipairs({'AbilityButtons','AbilityCommitButton','AbilityRevertButton','AbilityDeleteButton'}) do retain(ui[name]) end
    local common_class=StaticFindObject('/Script/CommonUI.CommonButtonBase')
    local panel_class=StaticFindObject('/Script/UMG.PanelWidget')
    local vertical_class=StaticFindObject('/Script/UMG.VerticalBox')
    local function collect(widget,depth)
        if not valid(widget) or widget==branch or widget==parent or depth>6 then return end
        if widget:IsA(common_class) then retain(widget);return end
        if widget:IsA(panel_class) then
            for i=0,widget:GetChildrenCount()-1 do collect(widget:GetChildAt(i),depth+1) end
        elseif widget:IsA(user_class) and valid(widget.WidgetTree) then
            collect(widget.WidgetTree.RootWidget,depth+1)
        end
    end
    local surrounding=parent_of(parent)
    for _=1,5 do
        if not valid(surrounding) or surrounding==ui then break end
        if surrounding:IsA(vertical_class) then collect(surrounding,0);break end
        surrounding=parent_of(surrounding)
    end
    local tabs=make('HorizontalBox')
    root:AddChildToVerticalBox(tabs)
    local pages=make('WidgetSwitcher')
    root:AddChildToVerticalBox(pages):SetSize({Value=1,SizeRule=1})
    local abilities,multi
    local function select(index)
        pages:SetActiveWidgetIndex(index)
        abilities:SetIsEnabled(index~=0);multi:SetIsEnabled(index~=1)
        for _,entry in ipairs(controls) do
            if valid(entry.widget) then entry.widget:SetVisibility(index==1 and 1 or entry.visibility) end
        end
    end
    abilities=button(tabs,'Blade abilities',function() select(0) end)
    multi=button(tabs,'ForgeExpanded',function() select(1) end)
    for _,tab in ipairs({abilities,multi}) do tab.Slot:SetSize({Value=1,SizeRule=1}) end
    branch:RemoveFromParent()
    add(root)
    pages:AddChild(branch)
    pages:AddChild(panel)
    select(0)
    return {root=root,native=branch,cleanup=function()
        for _,entry in ipairs(controls) do
            if valid(entry.widget) then entry.widget:SetVisibility(entry.visibility) end
        end
        if valid(branch) and valid(parent) and valid(root) then
            branch:RemoveFromParent();root:RemoveFromParent();add(branch)
        end
    end}
end
return M
