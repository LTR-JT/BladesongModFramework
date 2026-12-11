local scripts = assert(debug.getinfo(1, 'S').source:match('^@(.*[\\/])'))
local mods = scripts .. '../../'

return function(tabs, host)
    local enabled = io.open(mods .. 'MultiBlade/enabled.txt', 'rb')
    if not enabled then return end
    enabled:close()
    local order = io.open(mods .. 'mods.txt', 'rb')
    if order then
        local settings = order:read('*a')
        order:close()
        if ('\n' .. settings .. '\n'):match('\n%s*MultiBlade%s*:%s*0[%s;]') then return end
    end

    local framework_root=mods..'shared/BladesongFramework/'
    local json=assert(loadfile(framework_root..'json.lua'))()
    local settings_file=loadfile(mods..'MultiBlade/Scripts/settings.lua')
    local layout=assert(loadfile(mods..'MultiBlade/Scripts/layout.lua'))(settings_file and settings_file()or{})
    local library=assert(loadfile(mods..'MultiBlade/Scripts/library.lua'))(json,layout)
    local function path(state)
        local gs,_,_,utils=host.context(state)
        local paths=StaticFindObject('/Script/Engine.Default__BlueprintPathsLibrary')
        local ok,value=pcall(library.path,utils,paths,host.text)
        if not ok then gs:SaveGame();value=library.path(utils,paths,host.text)end
        return value
    end
    local render
    render=function(state)
        host.show_forge_page(state,'ForgeExpanded','Choose your swords, name the build, and open it in the Forge.','Start blank build')
        local page=state.folder_page
        local columns=host.new(state,'HorizontalBox');page:AddChild(columns)
        columns.Slot:SetSize({Value=1,SizeRule=1})
        local sidebar=host.new(state,'SizeBox');sidebar:SetWidthOverride(680);columns:AddChild(sidebar)
        sidebar.Slot:SetPadding({Left=8,Top=12,Right=28,Bottom=12})
        local side_scroll=host.new(state,'ScrollBox');sidebar:SetContent(side_scroll)
        local side_body=host.new(state,'VerticalBox');side_scroll:AddChild(side_body)
        local body=host.section(state,side_body,state.multi_edit_group and 'EDIT BUILD' or 'NEW BUILD')
        local choices=host.new(state,'VerticalBox');local choice_frame=host.new(state,'SizeBox');choice_frame:SetWidthOverride(2064);choice_frame:SetContent(choices);columns:AddChild(choice_frame)
        choice_frame.Slot:SetSize({Value=1,SizeRule=1});choice_frame.Slot:SetPadding({Left=8,Top=12,Right=8,Bottom=12})
        local divider=host.new(state,'Border');divider:SetBrushColor({R=.24,G=.21,B=.13,A=.5})
        local line=host.new(state,'SizeBox');line:SetWidthOverride(1);line:SetContent(divider);columns:AddChild(line)
        line.Slot:SetPadding({Left=18,Top=16,Right=18,Bottom=16})
        local builds=host.new(state,'VerticalBox');local build_frame=host.new(state,'SizeBox');build_frame:SetWidthOverride(2064);build_frame:SetContent(builds);columns:AddChild(build_frame)
        build_frame.Slot:SetSize({Value=1,SizeRule=1});build_frame.Slot:SetPadding({Left=8,Top=12,Right=8,Bottom=12})
        local items=host.snapshot(state);local inventory={};for _,item in ipairs(items)do inventory[#inventory+1]=item.piece end
        local store=path(state)
        state.multi_selection=state.multi_selection or {}
        local name=host.new(state,'EditableTextBox');name:SetHintText(host.to_text('ForgeExpanded build name'))
        name:SetText(host.to_text(state.multi_name or 'New ForgeExpanded build'));host.inset(state,body,name)
        local function selected_members()
            local members={}
            for _,piece in ipairs(inventory)do local id=library.id(piece);if state.multi_selection[id]then members[#members+1]={id=id}end end
            return members
        end
        local selection_summary=host.label(state,body,'No swords selected')
        local save_button,open_button
        local function launch(group)
            local _,_,gm=host.context(state)
            local fresh=host.snapshot(state);local pieces={};for _,item in ipairs(fresh)do pieces[#pieces+1]=item.piece end
            local resolved=library.resolve(group,pieces)
            local payload=json.encode({path=store,group=group})
            ModRef:SetSharedVariable('MultiBlade:pending',payload)
            local ok,why=pcall(function()gm:EnterForgeMode(resolved[1])end)
            if not ok then ModRef:SetSharedVariable('MultiBlade:pending','');error(why,0)end
        end
        local function compose()
            local group=library.new(host.text(name:GetText()),selected_members())
            local old=state.multi_edit_group
            if old then
                group.id=old.id;group.kind=old.kind;group.distance=old.distance;group.floor_clearance=old.floor_clearance
                if #group.members==#old.members then
                    local unchanged=true;for i,member in ipairs(group.members)do if member.id~=old.members[i].id then unchanged=false end end
                    if unchanged then group.preview=old.preview end
                end
                local poses={};for _,member in ipairs(old.members)do poses[member.id]=member.pose end
                if group.kind=='custom'then
                    for index,member in ipairs(group.members)do
                        member.pose=poses[member.id]or{x=0,y=(index-1)*120,z=0,pitch=0,yaw=0,roll=0}
                    end
                end
            end
            return library.validate(group)
        end
        save_button=host.button(state,body,'Save build',function()
            state.multi_name=host.text(name:GetText())
            local group=compose();library.write(store,group);state.multi_edit_group=group
            render(state);host.status(state,'ForgeExpanded build saved. Individual swords remain in Creative library.')
        end)
        open_button=host.button(state,body,'Open in Forge',function()
            local group=compose();library.write(store,group);launch(group)
        end)
        host.button(state,body,'New build',function()
            state.multi_selection={};state.multi_edit_group=nil;state.multi_name='New ForgeExpanded build';render(state)
        end)
        local groups=library.read(store)
        local byid={};for _,piece in ipairs(inventory)do byid[library.id(piece)]=piece end
        host.label(state,builds,'FORGEEXPANDED BUILDS')
        host.label(state,builds,tostring(#groups)..(#groups==1 and ' saved build' or ' saved builds'))
        local build_scroll=host.new(state,'ScrollBox');builds:AddChild(build_scroll)
        build_scroll.Slot:SetSize({Value=1,SizeRule=1});build_scroll:SetClipping(1)
        local build_grid=host.grid(state,build_scroll,{cell_width=344,max_columns=12,initial_columns=6,width_parent=columns,reserved_width=812,size_frame=build_frame})
        if #groups==0 then host.label(state,builds,'Select swords and save a build to add it here.')end
        local group_index=1
        local function append_builds()
            if state.folder_page~=page then return end
            local last=host.schedule and math.min(#groups,group_index+3)or #groups
            while group_index<=last do
                local group=groups[group_index]
                local members={}
                for _,member in ipairs(group.members)do members[#members+1]={piece=byid[member.id]}end
                local preview_path=group.preview and (store:gsub('BMF_MultiBuilds%.jsonl$',group.preview))
                local card=host.build_card(state,build_grid.panel,group,members,function()launch(group)end,function()
                    state.multi_selection={};for _,member in ipairs(group.members)do state.multi_selection[member.id]=true end
                    state.multi_edit_group=group;state.multi_name=group.name;render(state)
                end,preview_path,function()
                    state.multi_name=host.text(name:GetText())
                    if state.multi_delete_group~=group.id then
                        state.multi_delete_group=group.id;render(state)
                        host.status(state,'Confirm deletion of this multi-build group. Individual swords will stay in Creative library.')
                        return
                    end
                    library.remove(store,group.id);state.multi_delete_group=nil
                    if state.multi_edit_group and state.multi_edit_group.id==group.id then state.multi_edit_group=nil;state.multi_selection={};state.multi_name='New ForgeExpanded build'end
                    render(state);host.status(state,'Multi-build group deleted. Individual swords remain in Creative library.')
                end)
                build_grid.place(card,group_index)
                group_index=group_index+1
            end
            if group_index<=#groups then host.schedule(16,append_builds)end
        end
        append_builds()
        host.label(state,choices,'CREATIVE LIBRARY')
        local assigned_label=host.label(state,choices,'')
        local function update_count()
            local members=selected_members()
            save_button:SetIsEnabled(#members>0);open_button:SetIsEnabled(#members>0)
            local names={}
            for _,piece in ipairs(inventory)do
                if state.multi_selection[library.id(piece)]and #names<5 then names[#names+1]=tostring(#names+1)..'. '..host.text(piece:GetPieceNameWithFallback())end
            end
            if #members>5 then names[#names+1]='+'..(#members-5)..' more'end
            selection_summary:SetText(host.to_text(#members==0 and 'Select swords from the library.' or table.concat(names,'\n')))
            assigned_label:SetText(host.to_text(tostring(#members)..' selected'..
                (layout.max_swords<math.huge and (' / '..layout.max_swords)or'')..'     '..#inventory..' library swords'))
        end
        update_count()
        local scroll=host.new(state,'ScrollBox');choices:AddChild(scroll)
        scroll.Slot:SetSize({Value=1,SizeRule=1});scroll:SetClipping(1)
        local grid=host.grid(state,scroll,{initial_columns=6,max_columns=12,width_parent=columns,reserved_width=812,size_frame=choice_frame})
        local cards=grid.panel
        if #inventory==0 then host.label(state,choices,'Save a sword in Creative mode to assign it here.')end
        local index=1
        local function append_cards()
            if state.folder_page~=page then return end
            local last=host.schedule and math.min(#inventory,index+15)or #inventory
            while index<=last do
                local piece=inventory[index]
                local id=library.id(piece)
                local handle
                handle=host.card(state,cards,piece,state.multi_selection[id],function()
                    state.multi_name=host.text(name:GetText())
                    if not state.multi_selection[id]then assert(#selected_members()<layout.max_swords,'The configured sword count limit has been reached (MultiBlade/Scripts/settings.lua).')end
                    state.multi_selection[id]=not state.multi_selection[id]or nil
                    handle.set_selected(state.multi_selection[id]);update_count()
                end)
                grid.place(handle.widget,index)
                index=index+1
            end
            if index<=#inventory then host.schedule(16,append_cards)end
        end
        append_cards()

    end
    tabs.register{
        id = 'multi_blade',
        label = 'ForgeExpanded',
        order = 15,
        on_select = render,
    }

end
