local integration=assert(...,'Framework integration context required')
local scripts=assert(integration.scripts)
local F=assert(integration.framework)
local root=F.root
local settings_file=loadfile(scripts..'settings.lua')
local layout = assert(loadfile(scripts .. 'layout.lua'))(settings_file and settings_file()or{})
local multiplayer = assert(loadfile(scripts .. 'multiplayer.lua'))()
local direct_placement = assert(loadfile(scripts .. 'direct_placement.lua'))()
local transform_gizmo=assert(loadfile(scripts..'transform_gizmo.lua'))()
local gizmo_overlay=assert(loadfile(scripts..'gizmo_overlay.lua'))()
local forge_sidebar = assert(loadfile(root .. 'integrations/forge_sidebar.lua'))()
local network_bridge=assert(loadfile(scripts..'network_bridge.lua'))(layout)
local json = assert(loadfile(root .. 'json.lua'))()
local library = assert(loadfile(scripts .. 'library.lua'))(json, layout)
local build_preview_image=assert(loadfile(scripts..'build_preview_image.lua'))()
local floor_geometry=assert(loadfile(scripts..'floor_geometry.lua'))()
local floor_surface=assert(loadfile(scripts..'floor_surface.lua'))()
local valid = F._valid
local state
local stop_direct
local queue_pose_save,save_group_poses,begin_design_serialization,keep_above_floor,protect_floor
local actions = {}
local preview_hosts = {}
local forge_probe = 0
local environment_fields = {'CurrentEnvironment', 'LoadingEnvironment', 'CurrentLightEnvironment', 'LoadingLightEnvironment'}

local function find(path) return StaticFindObject(path) end
local function same(a, b) return valid(a) and valid(b) and a:GetAddress() == b:GetAddress() end
local function vec(x, y, z) return {X = x, Y = y, Z = z} end
local function add(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
local function subtract(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
local function scale(v, n) return vec(v.X * n, v.Y * n, v.Z * n) end
local function copy(value) return vec(value.X, value.Y, value.Z) end
local function text(value) return find('/Script/Engine.Default__KismetTextLibrary'):Conv_StringToText(value) end
local function string_value(value) return type(value) == 'string' and value or value:ToString() end
local function schedule(ms, callback) ExecuteInGameThreadWithDelay(ms, callback) end
local function report(s, message)
    if s and valid(s.status) then s.status:SetText(text((message:gsub('^[^\n]-%.lua:%d+: ', '')))) end
    print('[ForgeExpanded] ' .. message .. '\n')
end
local function safe(callback)
    local ok, err = pcall(callback)
    if not ok then report(state, tostring(err)) end
end

local function helper(name, prefix, exports)
    local path, why = F.GetNativeHelper(name)
    assert(path, why)
    local bridge = {}
    for _, export in ipairs(exports) do bridge[export] = assert(package.loadlib(path, prefix .. export)) end
    return bridge
end

local function context()
    local gm = F.GetGameMode()
    if not valid(gm) or not gm:IsCreativeMode() then return end
    local forge = gm.ForgeMode
    if not valid(forge) or forge.bSupressFrontendUpdate or not valid(forge:GetPiece()) then return end
    local frontend = forge:GetFrontend()
    if not valid(frontend) or not valid(frontend.ForgeModeUi) then return end
    return gm, forge, frontend
end
local function current(s)
    return state == s and valid(s.gm) and same(s.gm.ForgeMode, s.forge)
        and valid(s.frontend) and same(s.frontend.ForgeModeUi, s.ui) and same(s.forge:GetPiece(), s.active.piece)
end

local function blade_stage(ui)
    local stages = ui.SwordmakingStageButtonContainer
    local stage_class = find('/Script/Bladesong.UWSwordmakingStageButton')
    if not valid(stages) or not valid(stage_class) then return end
    for i = 0, stages:GetChildrenCount() - 1 do
        local stage = stages:GetChildAt(i)
        if valid(stage) and stage:IsA(stage_class) and string_value(stage.Title):lower():find('blade', 1, true) then
            return stage
        end
    end
end

local function asset(path)
    local object = find(path)
    if valid(object) then return object end
    local package_name, name = path:match('^(.-)%.([^%.]+)$')
    local H = require('UEHelpers')
    return find('/Script/AssetRegistry.Default__AssetRegistryHelpers'):GetAsset({
        PackageName = H.FindOrAddFName(package_name), AssetName = H.FindOrAddFName(name)
    })
end
local function widget(s, class)
    assert(valid(class), 'Game widget class unavailable.')
    local item = s.widgets:Create(s.ui, class, s.player)
    assert(valid(item), 'Could not create the ForgeExpanded widget.')
    return item
end
local function element(s, class)
    return StaticConstructObject(find('/Script/UMG.' .. class), s.ui.WidgetTree)
end
local function input_box(s, parent)
    local input = element(s, 'EditableTextBox')
    local style = input.WidgetStyle
    local font=style.TextStyle.Font
    font.FontObject=s.ui.AbilityHistoryPlaceholderText.Font.FontObject
    font.TypefaceFontName=FName('Regular',EFindName.FNAME_Find);font.Size=24
    input:SetForegroundColor({R=.56,G=.51,B=.35,A=1})
    for _, field in ipairs({'BackgroundImageNormal', 'BackgroundImageHovered', 'BackgroundImageFocused', 'BackgroundImageReadOnly'}) do
        style[field].DrawAs = 0
    end
    local frame = element(s, 'Border')
    frame:SetBrushColor({R = .014, G = .013, B = .010, A = 1})
    frame:SetPadding({Left = 7, Top = 3, Right = 7, Bottom = 3})
    frame:SetContent(input)
    parent:AddChild(frame)
    return input
end
local function remove(object)
    if valid(object) then object:RemoveFromParent() end
end
local function hide_actor(actor)
    if valid(actor) then actor:SetActorHiddenInGame(true); actor:SetActorEnableCollision(false); actor:SetActorTickEnabled(false) end
end
local function destroy(actor)
    if valid(actor) then pcall(function() actor:K2_DestroyActor() end) end
end

local function presentation_actors(forge, frontend)
    local actors = {}
    local function add(actor)
        if valid(actor) then actors[actor:GetAddress()] = actor end
    end
    local function pool(owner, field)
        owner[field]:ForEach(function(_, value)
            local ok, actor = pcall(function() return value:get() end)
            add(ok and actor or value)
        end)
    end
    local function fields(owner, names)
        if valid(owner) then for _, name in ipairs(names) do add(owner[name]) end end
    end
    fields(forge, {'TutorialBladeShape', 'PreviewImageCapture', 'SwordOutlineCapture'})
    fields(forge.TutorialBladeShape, {'LineLeft', 'LineRight'})
    if not valid(frontend) then return actors end
    local manager = frontend.InteractableManager
    if valid(manager) then
        add(manager)
        pool(manager, 'InteractableElements')
    end
    local handling = frontend.SwordPartHandling
    if valid(handling) then
        pool(handling, 'SwordPartSlotActorPool')
        fields(handling, {'BendLineRenderer', 'MaterialPreviewActor', 'MaterialNotAllowedActor'})
    end
    local interaction=frontend.BladeInteraction
    local actor_class=find('/Script/Engine.Actor')
    if valid(interaction)and valid(actor_class)and interaction:IsA(actor_class)then add(interaction)end
    fields(frontend.BladeInteraction, {'IntensityLineRenderer', 'DragLineRenderer',
        'InteractableRangeX', 'InteractableRangeY', 'InteractableBlendX', 'InteractableBlendY'})
    return actors
end

local function hide_preview_presentation(record, active_frontend, protected_swords)
    local protected = presentation_actors(record.owner, active_frontend)
    local actors = presentation_actors(record.host, record.frontend)
    local sword_ids = {}
    for _, actor in ipairs(record.actors) do sword_ids[actor:GetAddress()] = true end
    for id, actor in pairs(actors) do
        if not protected[id] and not protected_swords[id] and not sword_ids[id] then
            hide_actor(actor)
            record.helpers[id] = actor
        end
    end
end

local function hide_preview_environment(record)
    if not valid(record.host) or not valid(record.owner) then return end
    for _, name in ipairs(environment_fields) do
        local level = record.host[name]
        if valid(level) then
            local shared = false
            for _, field in ipairs(environment_fields) do
                if same(level, record.owner[field]) then shared = true; break end
            end
            if not shared then
                level:SetShouldBeVisible(false)
                level:SetShouldBeLoaded(false)
                level:SetIsRequestingUnloadAndRemoval(true)
            end
        end
    end
end

local function clean_sword(record)
    if record.multiplayer then record.multiplayer:Forget(record) end
    pcall(hide_preview_environment, record)
    if record.host_id then preview_hosts[record.host_id] = nil end
    for i = #record.actors, 1, -1 do destroy(record.actors[i]) end
    destroy(record.frontend)
    destroy(record.host)
    for _, actor in pairs(record.helpers) do destroy(actor) end
end

local function sword_actors(forge, actors, protected)
    local seen, blade = {}, forge:GetBladeMesh()
    local function add_actor(value)
        local ok, object = pcall(function() return value:get() end)
        local actor = ok and object or value
        if not valid(actor) then return end
        local id = actor:GetAddress()
        if seen[id] then return end
        assert(not protected or not protected[id], 'Preview shares an actor with the active sword.')
        assert(#actors < 6002, 'Sword exceeds the preview part limit.')
        seen[id] = true
        actors[#actors + 1] = actor
    end
    add_actor(blade)
    add_actor(forge:GetRootSwordPartActor())
    if valid(blade) then blade.SwordParts:ForEach(add_actor) end
    local index = 1
    while index <= #actors do
        local actor = actors[index]
        if not same(actor, blade) then
            actor.SlotChildParts:ForEach(function(_, child) add_actor(child) end)
            actor.FreeChildParts:ForEach(add_actor)
        end
        index = index + 1
    end
    return seen, blade
end

local function collect_sword(forge, record, protected)
    record.actors = {}
    local seen, blade = sword_actors(forge, record.actors, protected)
    assert(valid(blade) and #record.actors > 0, 'Sword preview could not be constructed.')
    record.blade, record.root = blade, forge:GetRootSwordPartActor()
    record.roots, record.visible, record.collision = {}, {}, {}
    for _, actor in ipairs(record.actors) do
        local parent = actor:GetAttachParentActor()
        if not valid(parent) or not seen[parent:GetAddress()] then
            record.roots[#record.roots + 1] = {actor = actor}
        end
        record.visible[actor:GetAddress()] = not actor.bHidden
        record.collision[actor:GetAddress()] = actor:GetActorEnableCollision()
    end
end

local function blade_frame(mathlib, blade)
    local mesh = blade.ProceduralMeshComponent
    local pose = mesh:K2_GetComponentToWorld()
    local bounds, mesh_scale = mesh.LocalBounds, pose.Scale3D
    local extent = bounds.BoxExtent
    return {
        pose = pose,
        rotation = mesh:K2_GetComponentRotation(),
        center = mathlib:TransformLocation(pose, copy(bounds.Origin)),
        extent = vec(math.abs(extent.X * mesh_scale.X), math.abs(extent.Y * mesh_scale.Y), math.abs(extent.Z * mesh_scale.Z)),
    }
end

local function capture_sword(s, forge, record, protected)
    record.multiplayer = s.multiplayer
    s.multiplayer:Track(record)
    collect_sword(forge, record, protected)
    local frame = blade_frame(s.mathlib, record.blade)
    if not record.editor_frame then
        local location=record.blade.ProceduralMeshComponent:K2_GetComponentLocation()
        record.editor_frame={location=copy(location),rotation={pitch=frame.rotation.pitch,Yaw=frame.rotation.Yaw,Roll=frame.rotation.Roll},scale=copy(frame.pose.Scale3D)}
    end
    record.extent = frame.extent
    record.ground_bounds=nil
    if not record.blade_local_rotation then
        local rotation = record.blade.RootComponent.RelativeRotation
        record.blade_local_rotation = {pitch = rotation.pitch, Yaw = rotation.Yaw, Roll = rotation.Roll}
    end
    for _, root_actor in ipairs(record.roots) do
        local actor = root_actor.actor
        root_actor.offset = s.mathlib:LessLess_VectorRotator(subtract(actor:K2_GetActorLocation(), frame.center), frame.rotation)
        root_actor.rotation = s.mathlib:InverseTransformRotation(frame.pose, actor:K2_GetActorRotation())
    end
    return frame
end

local function sword_visibility(record, visible, collision_enabled)
    for _, actor in ipairs(record.actors or {}) do
        if valid(actor) then
            local address = actor:GetAddress()
            actor:SetActorHiddenInGame(not (visible and record.visible[address]))
            actor:SetActorEnableCollision(visible and collision_enabled and record.collision[address] or false)
        end
    end
end

local function restore_preview_collision(record)
    for _, entry in ipairs(record.preview_collision or {}) do
        if valid(entry.shape) then entry.shape:K2_DestroyComponent(record.blade) end
        if valid(entry.mesh) then entry.mesh:SetCollisionEnabled(entry.mode) end
    end
    record.preview_collision = nil
end

local function preview_collision(s, record, mode)
    if record.preview_collision then
        for _, entry in ipairs(record.preview_collision) do
            if valid(entry.shape) then entry.shape:SetCollisionEnabled(mode) end
        end
        return
    end
    record.preview_collision = {}
    local ok, err = pcall(function()
        for _, field in ipairs({'ProceduralMeshComponent', 'TangProceduralMeshComponent'}) do
            local mesh = record.blade[field]
            -- Empty/hidden blade sections are valid for blanks and part-only
            -- weapons. Inspect each mesh independently: an empty blade must not
            -- prevent a valid tang (or the rest of the build) from loading.
            local visible_sections={}
            if valid(mesh) then
                for i=1,#mesh.ProcMeshSections do
                    local section=mesh.ProcMeshSections[i]
                    if section.bSectionVisible and #section.ProcIndexBuffer>=3 and #section.ProcVertexBuffer>=3 then
                        visible_sections[#visible_sections+1]={index=i-1,section=section}
                    end
                end
            end
            if #visible_sections>0 then
                local identity = s.mathlib:MakeTransform(vec(0, 0, 0), {pitch=0,Yaw=0,Roll=0}, vec(1, 1, 1))
                local shape = record.blade:AddComponentByClass(find('/Script/ProceduralMeshComponent.ProceduralMeshComponent'), true, identity, true)
                assert(valid(shape), 'Could not create blade triangle collision.')
                record.preview_collision[#record.preview_collision + 1] = {
                    shape = shape, mesh = mesh, mode = mesh:GetCollisionEnabled(),
                }
                -- Keep the original render mesh untouched. A separate hidden
                -- component cooks its exact triangles once when leaving edit mode.
                -- A box or convex hull fills empty space around curved blades.
                shape.bUseComplexAsSimpleCollision = true
                shape.bUseAsyncCooking = false
                shape:SetVisibility(false, false)
                shape:SetHiddenInGame(true, false)
                shape:SetCollisionEnabled(0)
                for channel = 0, 31 do
                    shape:SetCollisionResponseToChannel(channel, mesh:GetCollisionResponseToChannel(channel))
                end
                shape:SetCollisionResponseToChannel(3, 2) -- Visibility, Block
                for _,visible in ipairs(visible_sections)do
                    local section=visible.section
                    local vertices,triangles={},{}
                    for v=1,#section.ProcVertexBuffer do vertices[v]=copy(section.ProcVertexBuffer[v].position)end
                    for t=1,#section.ProcIndexBuffer do triangles[t]=section.ProcIndexBuffer[t]end
                    shape:CreateMeshSection(visible.index,vertices,triangles,{},{},{},{},true)
                end
                record.blade:FinishAddComponent(shape, true, identity)
                assert(shape:K2_AttachToComponent(mesh, FName('None', EFindName.FNAME_Find), 0, 0, 0, false),
                    'Could not attach blade triangle collision.')
                -- Identity relative transform makes blade and collider share
                -- the same local vertices, including rotation and scale.
                mesh:SetCollisionEnabled(0)
                shape:SetCollisionEnabled(mode) -- authority physics or client queries
            end
        end
    end)
    if not ok then
        restore_preview_collision(record)
        error(err, 0)
    end
end

local function show_inactive_sword(s, record, collision_enabled)
    local mode = collision_enabled and s.multiplayer:CollisionMode(record) or 0
    -- Tear down before restoring actor flags so a disabled preview cannot
    -- become the next active sword with temporary collision still attached.
    if mode == 0 then restore_preview_collision(record) end
    sword_visibility(record, true, mode ~= 0)
    if mode ~= 0 and valid(record.blade) then
        preview_collision(s, record, mode)
        record.blade:SetActorEnableCollision(true)
    end
end

local function build_preview(s, piece, source)
    assert(current(s), 'The active Forge changed.')
    local protected = sword_actors(s.forge, {})
    local record = {piece = piece, source = source, actors = {}, helpers = {}, owner = s.forge}
    local spawn = find('/Script/Engine.Default__GameplayStatics')
    local transform = s.forge:GetTransform()
    local ok, err = pcall(function()
        record.host = spawn:BeginDeferredActorSpawnFromClass(s.forge, s.forge:GetClass(), transform, 1, nil, 2)
        assert(valid(record.host), 'Could not prepare a preview Forge.')
        record.host_id = record.host:GetAddress()
        preview_hosts[record.host_id] = record
        record.host.bSupressFrontendUpdate = true
        hide_actor(record.host)
        spawn:FinishSpawningActor(record.host, transform, 2)
        if not same(s.gm.ForgeMode, s.forge) then s.gm.ForgeMode = s.forge end
        record.host.Piece = piece
        local code = s.cache.rebuild(record.host:GetAddress(), piece:GetAddress(), s.forge:GetAddress(), s.gm:GetAddress())
        record.frontend = record.host:GetFrontend()
        assert(code == 1, 'Sword preview rebuild refused (' .. tostring(code) .. ').')
        assert(current(s), 'The active Forge changed while building a preview.')
        local rebuilt = s.blade_refresh(record.host:GetAddress(), piece:GetAddress())
        assert(rebuilt == 1, 'Could not regenerate the blade mesh (' .. tostring(rebuilt) .. ').')
        local tang_status = s.build_tang(record.host:GetAddress(), piece:GetAddress())
        assert(tang_status == 1, 'Could not generate the tang (' .. tostring(tang_status) .. ').')
        hide_actor(record.host)
        if valid(record.frontend) and not same(record.frontend, s.frontend) then
            hide_actor(record.frontend)
            remove(record.frontend.ForgeModeUi)
            remove(record.frontend.WatermarkUi)
            for _, field in ipairs({'CameraHandling', 'SwordPartHandling'}) do
                local component = record.frontend[field]
                if valid(component) and not same(component, s.frontend[field]) then
                    component:SetComponentTickEnabled(false)
                    component:SetActive(false, false)
                end
            end
        else
            record.frontend = nil
        end
        hide_preview_environment(record)
        capture_sword(s, record.host, record, protected)
        local tang = record.blade.TangProceduralMeshComponent
        if valid(tang) then
            tang:SetVisibility(true, false)
            tang:SetHiddenInGame(false, false)
            local sections = tang:GetNumSections()
            for section = 0, sections - 1 do tang:SetMeshSectionVisible(section, true) end
            print(('[ForgeExpanded] Sword mesh ready, tang sections=%d.\n'):format(sections))
        end
        sword_visibility(record, false, false)
        hide_preview_presentation(record, s.frontend, protected)
    end)
    if not ok then
        if valid(s.gm) and valid(s.forge) and same(s.gm.ForgeMode, record.host) then s.gm.ForgeMode = s.forge end
        if same(record.frontend, s.frontend) then record.frontend = nil end
        if #record.actors == 0 and valid(record.host) then pcall(sword_actors, record.host, record.actors, protected) end
        clean_sword(record)
        error(err, 0)
    end
    for _, delay in ipairs({100, 750}) do
        schedule(delay, function()
            if current(s) and preview_hosts[record.host_id] == record and valid(record.host) then
                safe(function() hide_preview_presentation(record, s.frontend, protected) end)
            end
        end)
    end
    return record
end

local function build_blank(s)
    local piece = StaticConstructObject(s.piece_class, s.gm)
    assert(valid(piece) and not same(piece, s.primary), 'Could not create a sword blank.')
    piece:ManualFixup()
    local design = piece.WeaponDesignDefinition
    if string_value(design.BladeMaterial) == 'None' then
        design.BladeMaterial = s.primary.WeaponDesignDefinition.BladeMaterial
    end
    return build_preview(s, piece, layout.blank)
end

local function lineup_basis(s)
    local mathlib = s.mathlib
    local blade = s.forge:GetBladeMesh()
    local mesh = blade.ProceduralMeshComponent
    local bounds = mesh.LocalBounds
    local origin, extent = bounds.Origin, bounds.BoxExtent
    local tang = blade.TangProceduralMeshComponent
    local base = vec(0, 0, 0)
    if valid(tang) and tang:GetNumSections() > 0 then
        local center = mathlib:TransformLocation(tang:K2_GetComponentToWorld(), copy(tang.LocalBounds.Origin))
        base = mathlib:InverseTransformLocation(mesh:K2_GetComponentToWorld(), center)
    end
    return layout.blade_axes(origin, extent, base)
end

local function sword_pivot(s, record, forge_pivot)
    if not valid(record.pivot) then
        local identity = s.mathlib:MakeTransform(vec(0, 0, 0), {pitch = 0, Yaw = 0, Roll = 0}, vec(1, 1, 1))
        local owner = record.host or s.forge
        local component = owner:AddComponentByClass(find('/Script/Engine.SceneComponent'), true, identity, true)
        assert(valid(component), 'Could not create the sword placement pivot.')
        owner:FinishAddComponent(component, true, identity)
        assert(component:K2_AttachToComponent(forge_pivot, FName('None', EFindName.FNAME_Find), 0, 0, 0, false),
            'Could not attach the sword placement pivot.')
        record.pivot = component
    end
    return record.pivot
end

local function place_sword(s, record, center, rotation, pivot, exact, group)
    local mathlib = s.mathlib
    if s.plane_lock and not exact then
        local pose=pivot:K2_GetComponentToWorld()
        local local_position=subtract(mathlib:InverseTransformLocation(pose,center),s.placement_origin)
        center=mathlib:TransformLocation(pose,add(s.placement_origin,layout.project_plane(local_position,s.plane_lock)))
    end
    -- The native tang builder uses the blade root's rotation relative to its parent.
    -- Put the lineup rotation on the parent so it stays out of the tang geometry.
    local parent = sword_pivot(s, record, pivot)
    local blade_root
    for _, root_actor in ipairs(record.roots) do
        if same(root_actor.actor, record.blade) then blade_root = root_actor; break end
    end
    local parent_rotation = rotation
    if blade_root then
        local local_pose = mathlib:MakeTransform(vec(0, 0, 0), record.blade_local_rotation, vec(1, 1, 1))
        local inverse_local = mathlib:InverseTransformRotation(local_pose, {pitch = 0, Yaw = 0, Roll = 0})
        local blade_rotation = mathlib:ComposeRotators(blade_root.rotation, rotation)
        parent_rotation = mathlib:ComposeRotators(inverse_local, blade_rotation)
    end
    parent:K2_SetWorldLocationAndRotation(center, parent_rotation, false, {}, true)
    for _, root_actor in ipairs(record.roots) do
        local actor = root_actor.actor
        assert(valid(actor), 'A sword preview expired.')
        if not same(actor.RootComponent:GetAttachParent(), parent) then
            assert(actor:K2_AttachToComponent(parent, FName('None', EFindName.FNAME_Find), 1, 1, 1, false),
                'Could not attach a sword preview to the Forge pivot.')
        end
        local location = add(center, mathlib:GreaterGreater_VectorRotator(root_actor.offset, rotation))
        local facing = mathlib:ComposeRotators(root_actor.rotation, rotation)
        actor:K2_SetActorLocationAndRotation(location, facing, false, {}, true)
        if root_actor == blade_root then
            actor.RootComponent:K2_SetRelativeRotation(record.blade_local_rotation, false, {}, true)
        end
    end
    -- Keep the requested mesh centre fixed even when restoring native root
    -- rotation changes a component's pivot/relative transform.
    local actual=blade_frame(mathlib,record.blade).center
    local correction=subtract(center,actual)
    if correction.X^2+correction.Y^2+correction.Z^2>1e-8 then parent:K2_AddWorldOffset(correction,false,{},true)end
    -- Placement is authoritative, including deliberate floating or embedded
    -- set pieces. Floor clearance is an explicit selected-sword action only;
    -- never run it while restoring, loading, rotating or switching swords.
end

local function placement_frame(s)
    local pivot = s.forge:GetTranslationPivot()
    assert(valid(pivot), 'Forge translation pivot is unavailable.')
    local pose = pivot:K2_GetComponentToWorld()
    if not s.placement_origin then
        local blade = s.original and s.original.blade or s.forge:GetBladeMesh()
        s.placement_origin = s.mathlib:InverseTransformLocation(pose, blade_frame(s.mathlib, blade).center)
    end
    return pose, s.placement_origin
end

local function arrange(s, entries, kind, distance, basis, editor)
    if kind == 'custom' then
        local pivot = s.forge:GetTranslationPivot()
        assert(valid(pivot), 'Forge translation pivot is unavailable.')
        local pose, origin = placement_frame(s)
        for _, record in ipairs(entries) do
            local p = assert(layout.pose(record.placement), 'Sword placement is unavailable.')
            local position = layout.project_plane(vec(p.x,p.y,p.z), s.plane_lock)
            p.x,p.y,p.z=position.X,position.Y,position.Z
            record.placement=p
            place_sword(s, record,
                s.mathlib:TransformLocation(pose, add(origin, vec(p.x, p.y, p.z))),
                s.mathlib:TransformRotation(pose, {pitch=p.pitch, Yaw=p.yaw, Roll=p.roll}), pivot,nil,entries)
        end
        return
    end
    local offsets = layout.offsets(kind, distance, #entries)
    local mathlib = s.mathlib
    local first_blade = entries[1].blade or s.forge:GetBladeMesh()
    local anchor = editor or blade_frame(mathlib, first_blade)
    local pivot = s.forge:GetTranslationPivot()
    assert(valid(pivot), 'Forge translation pivot is unavailable.')
    local tip = mathlib:GreaterGreater_VectorRotator(basis.tip, anchor.rotation)
    local across = mathlib:GreaterGreater_VectorRotator(basis.across, anchor.rotation)
    local normal = mathlib:Cross_VectorVector(tip, across)
    local length_axis = vec(math.abs(basis.tip.X), math.abs(basis.tip.Y), math.abs(basis.tip.Z))
    local anchor_half = mathlib:Dot_VectorVector(anchor.extent, length_axis)
    local first_half = editor and mathlib:Dot_VectorVector(entries[1].extent, length_axis) or anchor_half
    local origin = add(anchor.center, scale(tip, first_half - anchor_half))
    for i, record in ipairs(entries) do
        if i ~= 1 or editor then
            local slot = offsets[i]
            local rotation = anchor.rotation
            local side = scale(across, slot.across)
            local displacement
            if kind == 'circle' then
                local turn = mathlib:RotatorFromAxisAndAngle(normal, slot.turn)
                rotation = mathlib:ComposeRotators(rotation, turn)
                displacement = add(side, scale(tip, slot.along))
            else
                displacement = add(side, scale(tip, mathlib:Dot_VectorVector(record.extent, length_axis) - first_half))
            end
            local center = add(origin, displacement)
            place_sword(s, record, center, rotation, pivot,nil,entries)
            local actual_rotation = record.blade.ProceduralMeshComponent:K2_GetComponentRotation()
            local actual_tip = mathlib:GreaterGreater_VectorRotator(basis.tip, actual_rotation)
            local expected_tip = mathlib:GreaterGreater_VectorRotator(basis.tip, rotation)
            assert(mathlib:Dot_VectorVector(actual_tip, expected_tip) > .999,
                'The Forge did not rotate the sword preview to its lineup position.')
        end
    end
end

local function read_placement(s, record)
    local frame = blade_frame(s.mathlib, record.blade or s.forge:GetBladeMesh())
    local pose, origin = placement_frame(s)
    local position = subtract(s.mathlib:InverseTransformLocation(pose, frame.center), origin)
    local rotation = s.mathlib:InverseTransformRotation(pose, frame.rotation)
    return assert(layout.pose({x=position.X, y=position.Y, z=position.Z,
        pitch=rotation.pitch, yaw=rotation.Yaw, roll=rotation.Roll}),
        ('Placement is outside the supported range: position=%s,%s,%s rotation=%s,%s,%s.'):format(
            tostring(position.X),tostring(position.Y),tostring(position.Z),
            tostring(rotation.pitch),tostring(rotation.Yaw),tostring(rotation.Roll)))
end

local function move_record(record,delta)
    if valid(record.pivot)then record.pivot:K2_AddWorldOffset(delta,false,{},true)
    else for _,root in ipairs(record.roots or {})do if valid(root.actor)then root.actor:K2_AddActorWorldOffset(delta,false,{},true)end end end
end
keep_above_floor=function(s,record,pivot,group)
    if s.design_serializing then return end
    local frame=blade_frame(s.mathlib,record.blade)
    if record.ground_bounds==nil then
        local bounds,stats=floor_geometry.collect(record,frame,s.mathlib,find,valid);record.ground_bounds=bounds
        print(('[ForgeExpanded] FLOOR_BOUNDS points=%d local_boxes=%d fallback_actors=%d\n'):format(bounds and #bounds or 0,stats.local_boxes,stats.fallback_actors))
    end
    local minimum,maximum=floor_geometry.vertical(record.ground_bounds,frame,s.mathlib)
    if not minimum then return end
    local members,seen={},{}
    for _,list in ipairs({s.entries or {},group or {}})do for _,entry in ipairs(list)do
        if not seen[entry]and valid(entry.blade)then seen[entry]=true;members[#members+1]=entry end
    end end
    local center=blade_frame(s.mathlib,record.blade).center
    local environment=s.forge.CurrentEnvironment
    local light=s.forge.CurrentLightEnvironment
    local environment_id=tostring(valid(environment)and environment:GetAddress()or 0)..':'..tostring(valid(light)and light:GetAddress()or 0)
    if s.floor_environment~=environment_id then s.floor_environment=environment_id;s.floor_z=nil;s.floor_trace_time=nil;s.floor_logged=nil end
    if s.floor_z==nil then
        local now=os.clock();if s.floor_trace_time and now-s.floor_trace_time<.5 then return end;s.floor_trace_time=now
        local ignore={};for _,entry in ipairs(members)do for _,actor in ipairs(entry.actors or {})do ignore[#ignore+1]=actor end end
        local hit={};local system=find('/Script/Engine.Default__KismetSystemLibrary')
        local baseline=record.editor_frame and record.editor_frame.location.Z or maximum
        if not valid(system)then return end
        local query_ok,found=pcall(function()return system:LineTraceSingleForObjects(s.forge,vec(center.X,center.Y,math.max(maximum,baseline)+25),vec(center.X,center.Y,minimum-10000),{0,1},true,ignore,0,hit,true,{R=0,G=0,B=0,A=0},{R=0,G=0,B=0,A=0},0)end)
        local normal,point=hit.ImpactNormal,hit.ImpactPoint
        if query_ok and found and normal and point and type(normal.Z)=='number'and type(point.Z)=='number'and normal.Z>.65 then s.floor_z=point.Z end
        if s.floor_z==nil then
            local diagnose=function(message)
                s.floor_diagnostics=s.floor_diagnostics or {}
                local key=environment_id..':'..message
                if not s.floor_diagnostics[key]then
                    s.floor_diagnostics[key]=true
                    print('[ForgeExpanded] FLOOR_CANDIDATE '..message..'\n')
                end
            end
            local height,mesh=floor_surface.find(environment,center,s.mathlib,FindAllOf,valid,baseline,diagnose)
            if not height then height,mesh=floor_surface.find(s.forge.CurrentLightEnvironment,center,s.mathlib,FindAllOf,valid,baseline,diagnose)end
            if height then
                s.floor_z=height
                print(('[ForgeExpanded] FLOOR_SURFACE height=%.6f mesh=%s\n'):format(height,mesh))
            end
        end
        if not s.floor_logged or s.floor_z then
            print(('[ForgeExpanded] FLOOR_GUARD query=%s floor=%s minimum=%s\n'):format(tostring(query_ok),tostring(s.floor_z),tostring(minimum)));s.floor_logged=true
        end
    end
    if not s.floor_z then return end
    local lift=s.floor_z+.5-minimum;if lift<=.001 then return end
    local delta=vec(0,0,lift)
    if s.plane_lock then
        local normal=s.mathlib:TransformDirection(pivot:K2_GetComponentToWorld(),s.plane_lock.normal)
        local projected=layout.project_plane(delta,{origin=vec(0,0,0),normal=normal})
        if projected.Z>.05*lift then delta=vec(projected.X*lift/projected.Z,projected.Y*lift/projected.Z,lift)
        else return false,'Plane lock prevents floor clearance. Turn it off to tilt farther.' end
    end
    local local_delta=s.mathlib:InverseTransformDirection(pivot:K2_GetComponentToWorld(),delta)
    local function lift_record(entry)
        move_record(entry,delta)
        if entry.placement then
            local p=assert(layout.pose(entry.placement));p.x=p.x+local_delta.X;p.y=p.y+local_delta.Y;p.z=p.z+local_delta.Z;entry.placement=p
        else entry.placement=read_placement(s,entry)end
    end
    lift_record(record)
    s.pose_dirty=true
    return true

end
protect_floor=function(s,record,previous)
    if s.prevent_floor_clipping==false then return true end
    local ok,why=keep_above_floor(s,record,s.forge:GetTranslationPivot())
    if ok==false and previous then
        record.placement=assert(layout.pose(previous));arrange(s,{record},'custom')
        report(s,why)
        return false
    end
    if record.ground_bounds and s.floor_z==nil and s.floor_notice_env~=s.floor_environment then
        s.floor_notice_env=s.floor_environment
        report(s,'No floor surface detected yet; floor clearance is unavailable in this environment.')
    end
    record.placement=read_placement(s,record)
    return true
end
-- Serialize individual designs in their native editing frame. Group transforms
-- belong only to BMF_MultiBuilds metadata, never to the individual piece design.
begin_design_serialization=function(s)
    local record=s.active
    if s.design_serializing or not record or not record.editor_frame or not valid(record.blade)then return end
    s.design_serializing=true
    local current_frame=blade_frame(s.mathlib,record.blade)
    capture_sword(s,s.forge,record)
    local editor=record.editor_frame
    local native=s.mathlib:MakeTransform(editor.location,editor.rotation,editor.scale)
    local native_center=s.mathlib:TransformLocation(native,copy(record.blade.ProceduralMeshComponent.LocalBounds.Origin))
    local pivot=s.forge:GetTranslationPivot()
    local ok,why=pcall(function()
        place_sword(s,record,native_center,editor.rotation,pivot,true)
        -- Native design serialization reads relative actor transforms. Its
        -- reference must be the Forge pivot, not a multi-build placement pivot.
        for _,root in ipairs(record.roots)do
            assert(root.actor:K2_AttachToComponent(pivot,FName('None',EFindName.FNAME_Find),1,1,1,false),'Could not restore the native design parent.')
        end
    end)
    if not ok then pcall(place_sword,s,record,current_frame.center,current_frame.rotation,pivot,true);s.design_serializing=false;error(why,0)end
    return function()
        local restored,err=pcall(place_sword,s,record,current_frame.center,current_frame.rotation,pivot,true)
        s.design_serializing=false
        assert(restored,err)
    end
end

local function set_placement(s, value)
    assert(not s.job, 'Wait for the current operation.')
    assert(s.multiplayer:CanEdit(s.active), 'This sword belongs to another player.')
    local pose = assert(layout.pose(value), 'Use positions within +/-10000 cm and angles within +/-360 degrees.')
    capture_sword(s, s.forge, s.active)
    local old_kind = s.kind
    if s.kind ~= 'custom' then
        for _, record in ipairs(s.entries) do record.placement = read_placement(s, record) end
    end
    local previous = s.active.placement or read_placement(s, s.active)
    s.active.placement = pose
    local ok, err = pcall(arrange, s, {s.active}, 'custom')
    if not ok then
        s.active.placement = previous
        pcall(arrange, s, {s.active}, 'custom')
        s.kind = old_kind
        error(err, 0)
    end
    local protected=protect_floor(s,s.active,previous)
    s.kind = 'custom'
    s.basis = s.basis or lineup_basis(s)
    if queue_pose_save then queue_pose_save(s,true)end
    if protected~=false then report(s, 'Selected sword placed. Other swords stay in position.')end
end

local function placement_input(s)
    local pose = {}
    for _, field in ipairs(layout.pose_fields) do
        pose[field] = string_value(s.placement_inputs[field]:GetText())
    end
    return assert(layout.pose(pose), 'Enter valid position and rotation numbers.')
end

local function refresh_tang(s, forge, record)
    local status = s.build_tang(forge:GetAddress(), record.piece:GetAddress())
    assert(status == 1, 'Could not regenerate the tang (' .. tostring(status) .. ').')
end

local function focus_sword(s, entries, record)
    local mathlib = s.mathlib
    local first = entries[1].blade or s.forge:GetBladeMesh()
    local offset = subtract(blade_frame(mathlib, record.blade or first).center, blade_frame(mathlib, first).center)
    local delta = subtract(offset, s.focus)
    local x, y, z = math.floor(delta.X + .5), math.floor(delta.Y + .5), math.floor(delta.Z + .5)
    if x == 0 and y == 0 and z == 0 then return end
    local camera = s.frontend.CameraHandling
    if valid(camera) and s.focus_native(s.frontend:GetAddress(), camera:GetAddress(), x, y, z) == 1 then
        s.focus = add(s.focus, vec(x, y, z))
    end
end

local function bind_sword(s, record)
    assert(valid(record.piece) and valid(record.blade) and valid(record.root), 'The selected sword is unavailable.')
    restore_preview_collision(record)
    s.forge.Piece, s.forge.BladeMesh, s.forge.RootSwordPartActor = record.piece, record.blade, record.root
    s.frontend.Piece = record.piece
    s.active = record
    sword_visibility(record, true, true)
end

local function refresh_editor(s)
    local frontend = s.frontend
    -- The stock interaction object binds to the current blade when it is created.
    frontend:SwapToNextBladeInteraction(frontend.CurrentBladeInteractionClassIndex)
    frontend:SetAppliedAbilityToEdit(-1, false)
    s.ui.AppliedAbilityButtonContainer:ClearChildren()
    s.ui:EnsureCorrectNumAppliedAbilities()
    local status = s.refresh_abilities(s.forge:GetAddress(), s.ui:GetAddress(), s.active.piece:GetAddress())
    assert(status == 1, 'Could not refresh the available blade abilities (' .. tostring(status) .. ').')
    pcall(function() s.ui:UpdateBladeButtons() end)
end

local function switch_sword(s, entries, selected, kind, distance, basis, reanchor)
    local target, previous = entries[selected], s.active
    local target_pose=target.placement or read_placement(s,target)
    if target == previous then return end
    -- Native interaction setup can recenter the shared Forge pivot and level
    -- inactive swords as well as the selected blade. Preserve the entire scene
    -- before serialization/setup, rather than restoring only the new selection.
    local pivot=s.forge:GetTranslationPivot()
    local pivot_location=copy(pivot:K2_GetComponentLocation())
    local pivot_rotation=pivot:K2_GetComponentRotation()
    pivot_rotation={pitch=pivot_rotation.pitch,Yaw=pivot_rotation.Yaw,Roll=pivot_rotation.Roll}
    local scene_rotation=s.forge:GetRotationPivot()
    local scene_location=copy(scene_rotation:K2_GetComponentLocation())
    local scene_facing=scene_rotation:K2_GetComponentRotation()
    scene_facing={pitch=scene_facing.pitch,Yaw=scene_facing.Yaw,Roll=scene_facing.Roll}
    local function floor_material()
        local ok,values=pcall(function()
            local collection=s.forge.MaterialParameterCollection
            local materials=find('/Script/Engine.Default__KismetMaterialLibrary')
            if not valid(collection)or not valid(materials)then return end
            local result={}
            for _,name in ipairs({'Offset','Rotation'})do
                local value=materials:GetVectorParameterValue(s.forge,collection,FName(name,EFindName.FNAME_Find))
                result[name]={R=value.R,G=value.G,B=value.B,A=value.A}
            end
            return result
        end)
        return ok and values or nil
    end
    local floor_before=floor_material()
    local snapshots={}
    for _,record in ipairs(entries)do
        local frame=blade_frame(s.mathlib,record.blade)
        snapshots[record]={center=copy(frame.center),extent=copy(frame.extent),rotation={pitch=frame.rotation.pitch,Yaw=frame.rotation.Yaw,Roll=frame.rotation.Roll}}
    end
    local function restore_placements()
        pivot:K2_SetWorldLocationAndRotation(pivot_location,pivot_rotation,false,{},true)
        for _,record in ipairs(entries)do
            local snapshot=snapshots[record]
            -- Selection must not re-project a blade onto a locked plane or
            -- reconstruct it through a native pivot that has just recentered.
            place_sword(s,record,snapshot.center,snapshot.rotation,pivot,true)
        end
        for _,record in ipairs(entries)do record.placement=read_placement(s,record)end
    end
    s.frontend:SetAppliedAbilityToEdit(-1, false)
    s.forge:SerializeSwordPartActorsToData()
    local editor = capture_sword(s, s.forge, previous)
    if s.kind == 'custom' then previous.placement = read_placement(s, previous) end
    if previous.host then refresh_tang(s, s.forge, previous) end
    local ok, err = pcall(function()
        if reanchor then arrange(s, entries, kind, distance, basis, editor) end
        sword_visibility(previous, false, false)
        bind_sword(s, target)
        refresh_editor(s)
        if reanchor then target.placement=target_pose;arrange(s,{target},'custom')
        else restore_placements()end
        for _, record in ipairs(entries) do
            if record ~= target then show_inactive_sword(s, record, s.inactive_collision) end
        end
    end)
    if not ok then
        sword_visibility(target, false, false)
        bind_sword(s, previous)
        pcall(refresh_editor, s)
        pcall(restore_placements)
        for _, record in ipairs(s.entries) do
            if record ~= previous then show_inactive_sword(s, record, s.inactive_collision) end
        end
        error(err, 0)
    end
    if not reanchor then
        local function placement_check(label)
            local max_shift,max_turn,max_extent=0,0,0
            for _,record in ipairs(entries)do
                if valid(record.blade)then
                    local expected=snapshots[record];local actual=blade_frame(s.mathlib,record.blade)
                    local d=subtract(actual.center,expected.center)
                    max_shift=math.max(max_shift,math.sqrt(d.X*d.X+d.Y*d.Y+d.Z*d.Z))
                    for _,field in ipairs({'pitch','Yaw','Roll'})do max_turn=math.max(max_turn,math.abs((actual.rotation[field]-expected.rotation[field]+180)%360-180))end
                    for _,field in ipairs({'X','Y','Z'})do max_extent=math.max(max_extent,math.abs(actual.extent[field]-expected.extent[field]))end
                end
            end
            local actual_scene=scene_rotation:K2_GetComponentRotation()
            local scene_turn=0
            for _,field in ipairs({'pitch','Yaw','Roll'})do scene_turn=math.max(scene_turn,math.abs((actual_scene[field]-scene_facing[field]+180)%360-180))end
            local material_delta=0
            local floor_now=floor_material()
            if floor_before and floor_now then
                for _,name in ipairs({'Offset','Rotation'})do for _,field in ipairs({'R','G','B','A'})do material_delta=math.max(material_delta,math.abs(floor_now[name][field]-floor_before[name][field]))end end
            end
            local scene_delta=subtract(scene_rotation:K2_GetComponentLocation(),scene_location)
            local scene_shift=math.sqrt(scene_delta.X^2+scene_delta.Y^2+scene_delta.Z^2)
            print(('[ForgeExpanded] SWITCH_POSE %s sword=%d max_shift_cm=%.6f max_turn_deg=%.6f max_extent_cm=%.6f scene_shift_cm=%.6f scene_turn_deg=%.6f floor_material_delta=%.6f material_checked=%s\n'):format(label,selected,max_shift,max_turn,max_extent,scene_shift,scene_turn,material_delta,tostring(floor_before~=nil and floor_now~=nil)))
        end
        placement_check('immediate')
        if schedule then schedule(100,function()if state==s and s.active==target and current(s)then safe(function()placement_check('after_tick')end)end end)end
    end
    target.edited = true
    if queue_pose_save then queue_pose_save(s)end
    print(('[ForgeExpanded] Editing sword %d, abilities=%d, material=%s. Previous abilities=%d, material=%s.\n'):format(
        selected, target.piece:GetNumAppliedAbilities(), string_value(target.piece.WeaponDesignDefinition.BladeMaterial),
        previous.piece:GetNumAppliedAbilities(), string_value(previous.piece.WeaponDesignDefinition.BladeMaterial)))
end

local function button(s, parent, caption, action)
    local item = widget(s, s.reference:GetClass())
    item:SetStyle(s.reference:GetStyle():GetClass())
    item:SetCaption(text(caption))
    item:SetMinDimensions(0, 42)
    local slot=parent:AddChild(item)
    if parent:IsA(find('/Script/UMG.VerticalBox')) then slot:SetPadding({Left=0,Top=3,Right=0,Bottom=3}) end
    local id = item:GetAddress()
    actions[id] = {owner = s, widget = item, run = action}
    return id
end
local function refresh(s)
    if s.floor_button and actions[s.floor_button]then actions[s.floor_button].widget:SetCaption(text(s.prevent_floor_clipping==false and 'Floor clipping: Allow' or 'Floor clipping: Prevent'))end
    for _, id in ipairs(s.sword_buttons) do actions[id] = nil end
    s.sword_buttons = {}
    s.list:ClearChildren()
    s.layout_label:SetText(text(s.kind == 'custom' and 'Free placement (cm / degrees)' or
        (s.kind == 'row' and 'Row spacing (cm)' or 'Circle radius (cm)')))
    if s.placement_inputs then
        local pose = read_placement(s, s.active)
        for _, field in ipairs(layout.pose_fields) do s.placement_inputs[field]:SetText(text(('%.3f'):format(pose[field]))) end
    end
    for index, record in ipairs(s.entries) do
        local name = record.source == layout.blank and 'Sword blank' or string_value(record.piece:GetPieceNameWithFallback())
        local title = (s.selected == index and '> ' or '') .. index .. '. ' .. name
        s.sword_buttons[#s.sword_buttons + 1] = button(s, s.list, title, function()
            assert(not s.job, 'Wait for the current operation.')
            if index == s.selected then return end
            switch_sword(s, s.entries, index, s.kind, s.distance, s.basis)
            s.selected = index
            -- Selection changes edit ownership, not the user's camera framing.
            -- Native interaction refresh already updates its own camera target;
            -- adding our relative offset here can pan below the display floor.
            refresh(s)
        end)
    end
end

local function cancel_job(s)
    local job = s.job
    if not job then return end
    s.job = nil
    if job.service then pcall(s.download.cancel) end
    remove(job.service); remove(job.holder); remove(job.share)
    for _, record in ipairs(job.staged or {}) do clean_sword(record) end
end
local function close(s)
    if save_group_poses then safe(function()save_group_poses(s)end)end
    if stop_direct then stop_direct(s) end
    -- Capture final network poses before destroying any preview components.
    if s.multiplayer_stop then pcall(s.multiplayer_stop);s.multiplayer_stop=nil end
    cancel_job(s)
    if current(s) and s.active ~= s.original then
        switch_sword(s, {s.original}, 1, s.kind, s.distance, s.basis)
        focus_sword(s, {s.original}, s.original)
    end
    if save_group_poses then safe(function()save_group_poses(s)end)end
    if begin_design_serialization then safe(function()begin_design_serialization(s)end)end
    if s.design_serializing and valid(s.original.pivot)then s.original.pivot:K2_DestroyComponent(s.forge);s.original.pivot=nil end
    restore_preview_collision(s.original)
    sword_visibility(s.original, true, true)
    for _, record in ipairs(s.entries) do if record.host then clean_sword(record) end end
    s.multiplayer:Close()
    if s.sidebar then s.sidebar.cleanup() end
    for id, action in pairs(actions) do if action.owner == s then actions[id] = nil end end
    remove(s.panel)
    if state == s then state = nil end
end

local function clear_lineup(s)
    assert(not s.network_connected,'Disconnect from Forged Together before clearing the lineup.')
    assert(not s.job, 'Wait for the current operation.')
    if s.active ~= s.original then
        switch_sword(s, {s.original}, 1, s.kind, s.distance, s.basis)
        focus_sword(s, {s.original}, s.original)
    end
    for _, record in ipairs(s.entries) do if record.host then clean_sword(record) end end
    s.entries = {s.original}
    s.selected = 1
    s.basis = nil
    s.kind = 'row'
    s.original.placement = nil
    s.plane_lock = nil
    if s.plane_button and actions[s.plane_button] then actions[s.plane_button].widget:SetCaption(text('Off')) end
    refresh(s)
    report(s, 'Lineup cleared.')
end
local function guard_job(s, job, fn)
    if s.job ~= job then return end
    if not current(s) then close(s); return end
    local ok, err = pcall(fn)
    if not ok then
        cancel_job(s)
        if job.failed then pcall(job.failed,tostring(err))end
        if s.basis then pcall(arrange, s, s.entries, s.kind, s.distance, s.basis) end
        report(s, tostring(err))
    end
end

local function load_swords(s, sources, replacement, complete, failed)
    assert(not s.network_connected or s.network_importing,'Disconnect from Forged Together before changing the lineup.')
    assert(not s.job, 'Wait for the current operation.')
    assert(#sources >= 1 and #sources + (replacement and 0 or #s.entries) <= layout.max_swords, 'The configured sword count limit has been reached (MultiBlade/Scripts/settings.lua).')
    local distance = replacement and replacement.distance or
        assert(layout.distance(string_value(s.distance_input:GetText())), layout.distance_message)
    local basis = s.basis or lineup_basis(s)
    local job = {index = 1, staged = {},complete=complete,failed=failed}
    s.job = job
    local next_word
    next_word = function()
        guard_job(s, job, function()
            if job.index > #sources then
                if not replacement and s.kind == 'custom' then
                    capture_sword(s, s.forge, s.active)
                    for _, record in ipairs(s.entries) do record.placement = read_placement(s, record) end
                end
                local entries, kind = {}, s.kind
                if replacement then kind = replacement.layout
                else for _, record in ipairs(s.entries) do entries[#entries + 1] = record end end
                for _, record in ipairs(job.staged) do entries[#entries + 1] = record end
                if kind == 'custom' then
                    for index, record in ipairs(entries) do
                        if replacement then
                            record.placement = assert(layout.pose(replacement.placements[index]), 'Invalid shared sword placement.')
                        elseif not record.placement then
                            local previous = entries[index - 1]
                            local pose = read_placement(s, record)
                            if previous and previous.placement then
                                pose = assert(layout.pose(previous.placement))
                                pose.x = pose.x + distance
                            end
                            record.placement = assert(layout.pose(pose), 'New sword placement exceeds the supported range.')
                        end
                    end
                end
                local selected = replacement and 1 or s.selected
                if replacement then
                    switch_sword(s, entries, selected, kind, distance, basis, true)
                else
                    if selected ~= 1 then capture_sword(s, s.forge, s.active) end
                    arrange(s, entries, kind, distance, basis)
                end
                focus_sword(s, entries, entries[selected])
                for _, record in ipairs(job.staged) do
                    if record ~= s.active then show_inactive_sword(s, record, s.inactive_collision) end
                end
                if replacement then for _, record in ipairs(s.entries) do if record.host then clean_sword(record) end end end
                s.entries, s.kind, s.distance, s.selected, s.basis, s.job = entries, kind, distance, selected, basis, nil
                if replacement then s.distance_input:SetText(text(tostring(distance))) end
                refresh(s); report(s, 'Lineup ready.')
                if job.complete then job.complete()end
                return
            end
            local source = sources[job.index]
            if source == layout.blank then
                job.staged[#job.staged + 1] = build_blank(s)
                job.index = job.index + 1
                schedule(1, next_word)
                return
            end
            assert(s.download.status() ~= 1 and s.download.status() ~= -9, 'Another Magic Word download is pending.')
            job.service, job.holder = widget(s, s.download_class), widget(s, s.holder_class)
            s.hidden:AddChild(job.service); s.hidden:AddChild(job.holder)
            local armed = s.download.arm_home(job.service:GetAddress(), s.gm:GetAddress(), job.holder:GetAddress(),
                job.holder:GetClass():GetAddress(), s.piece_class:GetAddress())
            assert(armed == 1, 'Magic Word download refused (' .. tostring(armed) .. ').')
            job.service:DownloadPiece(source)
            report(s, ('Loading sword %d of %d...'):format(job.index, #sources))
            local deadline = os.time() + 120
            local function poll()
                guard_job(s, job, function()
                    local status = s.download.status()
                    if status == 1 then
                        assert(os.time() < deadline, 'Magic Word download timed out.')
                        schedule(75, poll); return
                    end
                    assert(status == 2 and valid(job.holder.BoundPiece), 'Magic Word download failed.')
                    job.staged[#job.staged + 1] = build_preview(s, job.holder.BoundPiece, source)
                    remove(job.service); remove(job.holder)
                    job.service, job.holder, job.index = nil, nil, job.index + 1
                    schedule(1, next_word)
                end)
            end
            schedule(75, poll)
        end)
    end
    next_word()
end

local function output_bundle(s, words)
    local placements
    if s.kind == 'custom' then
        placements = {}
        for i, record in ipairs(s.entries) do
            record.placement = read_placement(s, record)
            placements[i] = record.placement
        end
    end
    s.input:SetText(text(layout.encode(s.kind, s.distance, words, placements)))
    s.input:SetKeyboardFocus()
    report(s, 'Bundle ready. Copy it from the Magic Word field.')
end
local function share_lineup(s,complete)
    assert(not s.job, 'Wait for the current operation.')
    local job = {selected = s.selected, index = 1, words = {}}
    s.job = job
    local function next_sword()
        local record = s.entries[job.index]
        while record and record.source and not record.edited do
            job.words[job.index] = record.source
            job.index = job.index + 1
            record = s.entries[job.index]
        end
        if not record then
            if s.selected ~= job.selected then
                switch_sword(s, s.entries, job.selected, s.kind, s.distance, s.basis)
                s.selected = job.selected
                refresh(s)
            end
            output_bundle(s, job.words)
            s.job = nil
            if complete then complete(job.words)end
            return
        end
        if s.selected ~= job.index then
            switch_sword(s, s.entries, job.index, s.kind, s.distance, s.basis)
            s.selected = job.index
            refresh(s)
        end
        local service = widget(s, find('/Script/Bladesong.UWForgeMode'))
        job.share = service
        s.hidden:AddChild(service)
        s.forge:SerializeSwordPartActorsToData()
        service.ForgeMode = s.forge
        local sent = s.share.send(service:GetAddress(), s.forge:GetAddress(), record.piece:GetAddress())
        pcall(function() service.ForgeMode = nil end)
        assert(sent == 1, 'Could not share the active sword (' .. tostring(sent) .. ').')
        report(s, ('Generating Magic Word for sword %d of %d...'):format(job.index, #s.entries))
        local deadline = os.time() + 120
        local function poll()
            guard_job(s, job, function()
                local address = service:GetAddress()
                local status = s.share.status(address)
                if status == 1 then
                    assert(os.time() < deadline, 'Magic Word generation timed out.')
                    schedule(100, poll); return
                end
                assert(status >= 2 and status <= 129, 'Magic Word generation failed.')
                local bytes = {}
                for i = 0, status - 2 do bytes[#bytes + 1] = string.char(s.share.byte(address, i)) end
                job.words[job.index] = assert(layout.word(table.concat(bytes)), 'Server returned an invalid Magic Word.')
                remove(service)
                job.share = nil
                job.index = job.index + 1
                next_sword()
            end)
        end
        schedule(100, poll)
    end
    guard_job(s, job, next_sword)
end

local function change_layout(s, kind)
    assert(not s.network_connected,'Disconnect from Forged Together before changing the lineup layout.')
    assert(not s.job, 'Wait for the current operation.')
    local distance = assert(layout.distance(string_value(s.distance_input:GetText())), layout.distance_message)
    if kind == 'custom' then
        s.distance = distance
        report(s, 'Spacing for new swords updated. Custom positions kept.')
        return
    end
    local basis = s.basis or lineup_basis(s)
    local ok, err = pcall(function()
        if s.selected ~= 1 then capture_sword(s, s.forge, s.active) end
        arrange(s, s.entries, kind, distance, basis)
        focus_sword(s, s.entries, s.active)
    end)
    if not ok then
        if s.basis then pcall(arrange, s, s.entries, s.kind, s.distance, s.basis) end
        error(err, 0)
    end
    s.kind, s.distance, s.basis = kind, distance, basis
    for _, record in ipairs(s.entries) do record.placement = nil end
    if queue_pose_save then queue_pose_save(s,true)end
    refresh(s)
    report(s, ('%s set to %d cm.'):format(kind == 'row' and 'Row spacing' or 'Circle radius', distance))
end

stop_direct = function(s)
    local mode = s.direct
    if not mode then return end
    s.direct = nil
    if mode.overlay then pcall(function()mode.overlay:remove()end)end
    for _, item in ipairs(mode.ticks) do
        if valid(item.object) then pcall(item.restore, item.object, item.enabled) end
    end
    restore_preview_collision(s.active)
    sword_visibility(s.active, true, true)
    for _, record in ipairs(s.entries) do
        if record ~= s.active then show_inactive_sword(s, record, s.inactive_collision) end
    end
    local action = actions[s.direct_button]
    if action and valid(action.widget) then action.widget:SetCaption(text('Move / rotate')) end
    if queue_pose_save then queue_pose_save(s)end
end

local function start_direct(s)
    assert(not s.job and current(s), 'Wait for the current operation.')
    assert(valid(s.stage) and s.stage:IsStageActive(), 'Switch to Blade mode first.')
    assert(s.multiplayer:CanEdit(s.active), 'This sword belongs to another player.')
    local camera = s.player.PlayerCameraManager
    assert(valid(camera), 'The placement camera is unavailable.')
    s.frontend:SetAppliedAbilityToEdit(-1, false)
    capture_sword(s, s.forge, s.active)
    for _, record in ipairs(s.entries) do record.placement = read_placement(s, record) end
    s.kind = 'custom'
    s.basis = s.basis or lineup_basis(s)
    local mode = {ticks={}, widgets={}, keys={}}
    s.direct = mode
    local function prepare_queries()
        for _, record in ipairs(s.entries) do
            preview_collision(s, record, 1)
            record.blade:SetActorEnableCollision(true)
        end
    end
    local ok, err = pcall(function()
        -- Suspend stock forging and orbit input during placement, then restore
        -- the exact tick flags on exit. Never change the piece's blade geometry.
        for _, actor in ipairs({s.frontend, s.frontend.InteractableManager}) do
            if valid(actor) then
                mode.ticks[#mode.ticks+1] = {object=actor,enabled=actor:IsActorTickEnabled(),
                    restore=function(object,enabled) object:SetActorTickEnabled(enabled) end}
                actor:SetActorTickEnabled(false)
            end
        end
        for _, component in ipairs({s.frontend.CameraHandling, s.frontend.SwordPartHandling}) do
            if valid(component) then
                mode.ticks[#mode.ticks+1] = {object=component,enabled=component:IsComponentTickEnabled(),
                    restore=function(object,enabled) object:SetComponentTickEnabled(enabled) end}
                component:SetComponentTickEnabled(false)
            end
        end
        for _, class in ipairs({'EditableTextBox','EditableText','CommonButtonBase','Button','Slider','ScrollBox'}) do
            for _, item in ipairs(FindAllOf(class) or {}) do
                mode.widgets[#mode.widgets+1]={object=item,text=(class=='EditableTextBox'or class=='EditableText')}
            end
        end
        for _, key in ipairs({'W','A','S','D','Q','E','LeftShift','RightShift','LeftMouseButton','RightMouseButton','Escape'}) do
            mode.keys[key] = {KeyName=require('UEHelpers').FindOrAddFName(key)}
        end
        prepare_queries()
        -- FGeometry is opaque to UE4SS on this build: round-tripping the
        -- cached struct produces a zero-size canvas and NaN coordinates.
        -- Own a viewport surface and use pixels / viewport DPI throughout.
        local host=widget(s,asset('/Game/UI/Shared/WBP_Section.WBP_Section_C'))
        mode.overlay=gizmo_overlay.new(nil,function(class)
            return StaticConstructObject(find('/Script/UMG.'..class),host.WidgetTree)
        end,host)
        mode.viewport_layout=find('/Script/UMG.Default__WidgetLayoutLibrary')
        mode.controller = transform_gizmo.new({
            axes=function()return {vec(1,0,0),vec(0,1,0),vec(0,0,1)}end,
            rotation_axes=function()
                local rotation=blade_frame(s.mathlib,s.active.blade).rotation
                return {s.mathlib:GetForwardVector(rotation),s.mathlib:GetRightVector(rotation),s.mathlib:GetUpVector(rotation)}
            end,
            commit=function()if queue_pose_save then queue_pose_save(s)end end,
            snapshot=function()assert(s.multiplayer:CanEdit(s.active),'This sword belongs to another player.');mode.angle=nil;return assert(layout.pose(s.active.placement))end,
            restore=function(pose)
                assert(s.multiplayer:CanEdit(s.active),'This sword belongs to another player.')
                s.active.placement=assert(layout.pose(pose));arrange(s,{s.active},'custom');mode.angle=nil
                if queue_pose_save then queue_pose_save(s,true)end
            end,
            rotate=function(axis,angle,original)
                assert(s.multiplayer:CanEdit(s.active),'This sword belongs to another player.')
                if mode.angle==angle then return end
                local pivot=placement_frame(s)
                local local_axis=s.mathlib:InverseTransformDirection(pivot,axis)
                local turn=s.mathlib:RotatorFromAxisAndAngle(local_axis,angle)
                local rotation=s.mathlib:ComposeRotators({pitch=original.pitch,Yaw=original.yaw,Roll=original.roll},turn)
                local pose=assert(layout.pose(original));pose.pitch,pose.yaw,pose.roll=rotation.pitch,rotation.Yaw,rotation.Roll
                if not layout.pose(pose)then return end
                s.active.placement=pose;arrange(s,{s.active},'custom');protect_floor(s,s.active,original);mode.angle=angle
                if queue_pose_save then queue_pose_save(s,true)end
            end,
            project=function(world)
                local pixel={}
                if not s.player:ProjectWorldLocationToScreen(world,pixel,false)then return nil end
                return gizmo_overlay.viewport_point(pixel,mode.viewport_scale)
            end,
            paint=function(parts,selected)mode.stroke_count=#parts;mode.overlay:paint(parts,selected)end,
            plane=function()
                if not s.plane_lock then return nil end
                local pose,origin=placement_frame(s)
                return {origin=s.mathlib:TransformLocation(pose,add(origin,s.plane_lock.origin)),
                    normal=s.mathlib:TransformDirection(pose,s.plane_lock.normal)}
            end,
            position=function() return blade_frame(s.mathlib,s.active.blade).center end,
            pick=function(ray)
                local selected, nearest
                for index, record in ipairs(s.entries) do
                    if s.multiplayer:CanEdit(record) then
                        for _, entry in ipairs(record.preview_collision or {}) do
                            local location, hit = {}, {}
                            local found = entry.shape:K2_LineTraceComponent(ray.origin,
                                add(ray.origin,scale(ray.direction,100000)),true,false,false,location,{}, {},hit)
                            if found and location.X then
                                local distance = s.mathlib:Dot_VectorVector(subtract(location,ray.origin),ray.direction)
                                if distance >= 0 and (not nearest or distance < nearest) then selected,nearest=index,distance end
                            end
                        end
                    end
                end
                return selected
            end,
            select=function(index)
                if index ~= s.selected then
                    restore_preview_collision(s.active)
                    switch_sword(s,s.entries,index,s.kind,s.distance,s.basis)
                    s.selected=index
                    capture_sword(s,s.forge,s.active)
                    prepare_queries()
                    refresh(s)
                end
                s.widgets:SetFocusToGameViewport()
            end,
            move=function(position)
                assert(s.multiplayer:CanEdit(s.active), 'This sword belongs to another player.')
                local delta=subtract(position,blade_frame(s.mathlib,s.active.blade).center)
                if s.mathlib:Dot_VectorVector(delta,delta)<.00000001 then return end
                local pivot, origin = placement_frame(s)
                local local_position = subtract(s.mathlib:InverseTransformLocation(pivot,position), origin)
                local pose = assert(layout.pose(s.active.placement))
                pose.x,pose.y,pose.z=local_position.X,local_position.Y,local_position.Z
                if not layout.pose(pose) then return end
                local previous=read_placement(s,s.active)
                s.active.placement=pose
                arrange(s,{s.active},'custom')
                protect_floor(s,s.active,previous)
                if queue_pose_save then queue_pose_save(s,true)end
            end,
        },direct_placement)
        mode.time=find('/Script/Engine.Default__GameplayStatics'):GetRealTimeSeconds(s.forge)
        s.widgets:SetFocusToGameViewport()
        actions[s.direct_button].widget:SetCaption(text('Done (Esc)'))
        report(s,'Select a sword. Drag arrows to move, rings to rotate, or the center ball to move in view. Right-click cancels; Esc finishes.')
        refresh(s)
    end)
    if not ok then stop_direct(s); error(err,0) end
    local function update()
        if s.direct ~= mode or state ~= s then return end
        local success, problem = pcall(function()
            if not current(s) or not valid(s.stage) or not s.stage:IsStageActive() then stop_direct(s); return end
            local function down(key) return s.player:IsInputKeyDown(mode.keys[key]) end
            local focused, over_ui = false, s.panel:IsHovered()
            for _, entry in ipairs(mode.widgets) do
                local widget=entry.object
                if valid(widget) and widget:IsVisible() then
                    if entry.text and widget:HasKeyboardFocus() then focused=true end
                    if widget:IsHovered() then over_ui=true end
                end
            end
            local left = down('LeftMouseButton')
            local ray
            if not focused and not over_ui then
                local origin,direction = {},{}
                if s.player:DeprojectMousePositionToWorld(origin,direction) then
                    ray={origin=origin,direction=direction}
                end
            end
            local rotation=camera:GetCameraRotation()
            local now=find('/Script/Engine.Default__GameplayStatics'):GetRealTimeSeconds(s.forge)
            local viewport=mode.viewport_layout:GetViewportSize(s.ui)
            mode.viewport_scale=mode.viewport_layout:GetViewportScale(s.ui)
            local view_size=assert(gizmo_overlay.viewport_point(viewport,mode.viewport_scale),'Viewport size is unavailable.')
            mode.overlay:resize(view_size)
            local running=mode.controller:update({dt=now-mode.time,left=left,escape=down('Escape'),right_click=down('RightMouseButton'),camera=camera:GetCameraLocation(),view_width=view_size.X,view_height=view_size.Y,
                focused=focused,over_ui=over_ui,ray=ray,
                right=s.mathlib:GetRightVector(rotation),up=s.mathlib:GetUpVector(rotation),
                forward=s.mathlib:GetForwardVector(rotation),
                keys={W=down('W'),A=down('A'),S=down('S'),D=down('D'),Q=down('Q'),E=down('E'),
                    Shift=down('LeftShift') or down('RightShift')}})
            mode.frames=(mode.frames or 0)+1
            if mode.frames==1 or mode.frames==60 then
                local center=blade_frame(s.mathlib,s.active.blade).center
                local pixel,local_point={},{}
                local projected=s.player:ProjectWorldLocationToScreen(center,pixel,false)
                if projected then local_point=gizmo_overlay.viewport_point(pixel,mode.viewport_scale) or {} end
                print(('[ForgeExpanded] GIZMO_STATE strokes=%s viewport=%s,%s text_focus=%s over_ui=%s projected=%s pixel=%s,%s local=%s,%s\n'):format(
                    tostring(mode.stroke_count),tostring(view_size.X),tostring(view_size.Y),tostring(focused),tostring(over_ui),
                    tostring(projected),tostring(pixel.X),tostring(pixel.Y),tostring(local_point.X),tostring(local_point.Y)))
            end
            mode.time=now
            if not running then stop_direct(s); refresh(s); report(s,'Sword placement finished.') end
        end)
        if not success then stop_direct(s); report(s,tostring(problem)); return end
        if s.direct == mode then schedule(16,update) end
    end
    schedule(16,update)
end

local function library_services(s)
    local utils=find('/Script/Bladesong.Default__BladesongUtils')
    local gs=utils:GetBladesongGameState(s.ui)
    assert(valid(gs) and valid(gs.PieceInventory), 'Creative inventory unavailable.')
    local collection=gs.PieceInventory
    local paths=find('/Script/Engine.Default__BlueprintPathsLibrary')
    local found,path=pcall(library.path,utils,paths,string_value)
    if not found then gs:SaveGame();path=library.path(utils,paths,string_value)end
    local function inventory()
        local result={}
        collection.Items:ForEach(function(_,value)result[#result+1]=value:get()end)
        return result
    end
    local statics=find('/Script/Engine.Default__GameplayStatics')
    local saveclass=find('/Script/Bladesong.CreativeModeSave')
    local dll=assert(F.GetNativeHelper('pcl_local_cache_151733.dll'))
    local store=assert(package.loadlib(dll,'bmf_creative_archive_store'))
    local restore=assert(package.loadlib(dll,'bmf_creative_archive_restore'))
    local function clone(piece,id)
        local save=statics:CreateSaveGameObject(saveclass)
        assert(valid(save) and store(save:GetAddress(),piece:GetAddress(),saveclass:GetAddress(),s.piece_class:GetAddress())==1,'Could not capture sword data.')
        local copy=StaticConstructObject(s.piece_class,gs)
        assert(valid(copy) and restore(save:GetAddress(),copy:GetAddress(),saveclass:GetAddress(),s.piece_class:GetAddress())==1,'Could not copy sword data.')
        copy.PieceId=assert(math.tointeger(id));copy.Name=piece.Name
        assert(#copy.WeaponDesignDefinition.AppliedSwordParts==#piece.WeaponDesignDefinition.AppliedSwordParts,'Sword copy verification failed.')
        return copy
    end
    local function save(expected)
        gs:SaveGame()
        -- Read the actual normal-library save back through Unreal, not just its header.
        local slot=path:gsub('/BMF_MultiBuilds%.jsonl$','/CreativeMode')
        local _,last=slot:lower():find('/savegames/',1,true)
        if last then slot=slot:sub(last+1)end
        local saved=statics:LoadGameFromSlot(slot,0)
        assert(valid(saved) and saved:GetClass():GetAddress()==saveclass:GetAddress(),'Creative library save could not be read back.')
        local ids={};saved.Pieces:ForEach(function(_,value)local p=value:get();ids[library.id(p)]=p end)
        for _,piece in ipairs(expected or inventory())do
            local data=assert(ids[library.id(piece)],'A sword is missing from the saved Creative library.')
            assert(#data.WeaponDesignDefinition.AppliedSwordParts==#piece.WeaponDesignDefinition.AppliedSwordParts,'Saved sword data differs from the Forge.')
        end
    end
    return {inventory=inventory,clone=clone,save=save,
        add=function(piece)collection:AddObject(piece)end,
        remove=function(piece)collection:RemoveObject(piece)end},path
end

save_group_poses=function(s)
    if not s.library_group or not s.library_path or not s.pose_dirty or s.job or s.network_connected then return end
    local path=s.library_path
    local members={}
    for _,record in ipairs(s.entries)do
        local id=record.library_id
        if not id then return end
        members[#members+1]={id=id,pose=read_placement(s,record)}
    end
    local changed=library.update_poses(path,s.library_group,members,s.distance)
    s.pose_dirty=false;return changed
end
queue_pose_save=function(s,dirty)
    if dirty then s.pose_dirty=true end
    if not s.pose_dirty then return end
    if not s.library_group or s.network_connected then return end
    s.pose_save_generation=(s.pose_save_generation or 0)+1;local generation=s.pose_save_generation
    schedule(250,function()if state==s and current(s)and s.pose_save_generation==generation then safe(function()save_group_poses(s)end)end end)
end

local function save_build(s)
    assert(not s.network_connected,'Disconnect from Forged Together before saving the shared build locally.')
    assert(not s.job, 'Wait for the current operation.')
    for _,record in ipairs(s.entries)do assert(s.multiplayer:CanEdit(record),'A sword belongs to another player.')end
    s.forge:SerializeSwordPartActorsToData()
    capture_sword(s,s.forge,s.active)
    for _,record in ipairs(s.entries)do record.placement=read_placement(s,record)end
    local services,path=library_services(s)
    local name=string_value(s.build_name:GetText())
    -- Validate before touching the normal library.
    local group=library.new(name,{{id='1'}})
    if s.library_group then group.id=s.library_group end
    group.kind='custom';group.distance=s.distance;group.floor_clearance=s.prevent_floor_clipping~=false
    group.members=library.commit(services,s.entries)
    for _,record in ipairs(s.entries)do record.piece.PieceId=assert(math.tointeger(record.library_id))end
    local captured,preview=pcall(build_preview_image.capture,s,path,group,find,valid)
    if captured then group.preview=preview end
    library.write(path,group);s.library_group=group.id;s.library_path=path;s.pose_dirty=false
    if not captured then report(s,'Build saved; preview unavailable: '..tostring(preview));return end
    report(s, ('Saved %d swords to Creative library and assigned them to %s.'):format(#s.entries,name))
end

local function restore_build(s)
    local payload=ModRef:GetSharedVariable('MultiBlade:pending')
    if type(payload)~='string' or payload==''then return end
    ModRef:SetSharedVariable('MultiBlade:pending','') -- consume once, including failed launches
    local request=json.decode(payload);local group=library.validate(request.group)
    local services,path=library_services(s)
    assert(request.path==path,'ForgeExpanded build belongs to another profile.')
    assert(library.id(s.primary)==group.members[1].id,'The opened sword does not match this ForgeExpanded build.')
    local pieces=library.resolve(group,services.inventory())
    s.prevent_floor_clipping=group.floor_clearance~=false
    capture_sword(s,s.forge,s.original)
    local original_pose=read_placement(s,s.original)
    local staged={}
    local ok,why=pcall(function()
        s.original.library_id=group.members[1].id
        for index=2,#pieces do
            local piece=services.clone(pieces[index],group.members[index].id)
            local record=build_preview(s,piece,'library')
            staged[#staged+1]=record;record.library_id=group.members[index].id
        end
        local entries={s.original};for _,record in ipairs(staged)do entries[#entries+1]=record end
        for index,record in ipairs(entries)do record.placement=group.members[index].pose end
        local basis=lineup_basis(s)
        arrange(s,entries,group.kind,group.distance,basis)
        s.entries=entries;s.kind=group.kind;s.distance=group.distance;s.basis=basis
        for _,record in ipairs(entries)do protect_floor(s,record)end
        for _,record in ipairs(staged)do show_inactive_sword(s,record,s.inactive_collision)end
        focus_sword(s,entries,s.original)
        s.library_group=group.id;s.library_path=path
        local function retry_floor(attempt)
            schedule(attempt==1 and 750 or 1500,function()
            if state==s and current(s)and s.library_group==group.id and not s.job then safe(function()
                if s.floor_z~=nil then return end
                s.floor_trace_time=nil
                for _,record in ipairs(s.entries)do protect_floor(s,record)end
                if queue_pose_save then queue_pose_save(s)end
                if s.floor_z==nil and attempt<8 then retry_floor(attempt+1)end
            end)end
            end)
        end
        if s.floor_z==nil then retry_floor(1)end
        if queue_pose_save then queue_pose_save(s)end
        s.build_name:SetText(text(group.name));s.distance_input:SetText(text(tostring(group.distance)));refresh(s)
        report(s,('Opened %s (%d swords).'):format(group.name,#entries))
    end)
    if not ok then
        for _,record in ipairs(staged)do clean_sword(record)end
        s.entries={s.original};s.kind='row';s.distance=layout.default_distance;s.basis=nil;s.library_group=nil
        s.original.placement=original_pose
        pcall(arrange,s,s.entries,'custom',s.distance,nil)
        pcall(refresh,s)
        error(why,0)
    end
end

local function open(gm, forge, frontend, stage)
    local ui = frontend.ForgeModeUi
    local s = {
        gm = gm, forge = forge, frontend = frontend, ui = ui, stage = stage, primary = forge:GetPiece(),
        player = ui:GetOwningPlayer(), widgets = find('/Script/UMG.Default__WidgetBlueprintLibrary'),
        mathlib = find('/Script/Engine.Default__KismetMathLibrary'),
        reference = ui.LeaveForgeModeButton, entries = {}, sword_buttons = {}, selected = 1,
        kind = 'row', distance = layout.default_distance, focus = vec(0, 0, 0),
    }
    s.original = {piece = s.primary}
    s.active = s.original
    s.inactive_collision = true
    s.multiplayer = multiplayer.new(function()
        -- Adapter changes are applied on the game thread. Cooking is reused
        -- across authority changes; only off/active/edit transitions remove it.
        schedule(1, function() safe(function()
            if state ~= s or not current(s) then return end
            if s.direct and not s.multiplayer:CanEdit(s.active) then stop_direct(s) end
            for _, record in ipairs(s.entries) do
                if record ~= s.active then show_inactive_sword(s, record, s.inactive_collision) end
            end
        end) end)
    end)
    s.multiplayer:Track(s.original)
    assert(valid(s.player) and valid(s.widgets) and valid(s.reference), 'Forge widgets are unavailable.')
    local blade = forge:GetBladeMesh()
    assert(valid(blade), 'The active sword is unavailable.')
    s.download = helper('pcl_download_capture_151762.dll', 'pcl_download_', {'arm_home', 'status', 'cancel', 'failed'})
    s.share = helper('pcl_download_capture_151762.dll', 'bmf_creative_share_', {'send', 'status', 'byte'})
    s.cache = helper('pcl_local_cache_151733.dll', 'pcl_cache_', {'rebuild'})
    s.blade_refresh = helper('pcl_blade_library_151761.dll', 'pcl_blade_', {'refresh'}).refresh
    local tools=assert(F.GetGameService('forge.tools'))
    s.build_tang=tools.build_tang
    s.focus_native=tools.focus
    s.refresh_abilities=tools.refresh_abilities
    s.download_class = asset('/Game/UI/CreativeMode/WBP_CreativeModeHome.WBP_CreativeModeHome_C')
    s.holder_class = asset('/Game/UI/CreativeMode/WBP_PieceInventoryEntry_Creative.WBP_PieceInventoryEntry_Creative_C')
    s.piece_class = find('/Script/Bladesong.Piece')
    assert(valid(s.download_class) and valid(s.holder_class) and valid(s.piece_class), 'Magic Word data widgets are unavailable.')
    state = s
    local ok, err = pcall(function()
        local border, body = element(s, 'Border'), element(s, 'VerticalBox')
        s.panel = border
        border:SetBrushColor({R = 0, G = 0, B = 0, A = 0})
        border:SetPadding({Left = 8, Top = 12, Right = 8, Bottom = 12})
        border:SetContent(body)
        local function label(parent,value)
            local item=element(s,'TextBlock')
            local font=item.Font
            font.FontObject=ui.AbilityHistoryPlaceholderText.Font.FontObject
            font.Size=20;font.TypefaceFontName=FName('Regular',EFindName.FNAME_Find)
            item:SetFont(font);item:SetText(text(value))
            item:SetColorAndOpacity({SpecifiedColor={R=.56,G=.51,B=.35,A=1},ColorUseRule=0})
            parent:AddChild(item)
            return item
        end
        label(body,'SWORDS')
        s.list = element(s, 'VerticalBox'); body:AddChild(s.list)
        local primary_actions=element(s,'HorizontalBox');body:AddChild(primary_actions)
        button(s, primary_actions, '+ Add sword', function() load_swords(s, {layout.blank}) end)
        local plane_row=element(s,'HorizontalBox');body:AddChild(plane_row)
        label(plane_row,'Lock to same plane')
        local plane_button
        plane_button=button(s,plane_row,'Off',function()
            assert(not s.network_connected,'Plane lock is unavailable during a shared session.')
            assert(not s.job, 'Wait for the current operation.')
            if s.plane_lock then
                s.plane_lock=nil
            else
                for _,record in ipairs(s.entries) do assert(s.multiplayer:CanEdit(record), 'A sword belongs to another player.') end
                capture_sword(s,s.forge,s.active)
                for _,record in ipairs(s.entries) do record.placement=read_placement(s,record) end
                local basis=lineup_basis(s)
                local rotation=blade_frame(s.mathlib,s.active.blade).rotation
                local normal=s.mathlib:Cross_VectorVector(
                    s.mathlib:GreaterGreater_VectorRotator(basis.tip,rotation),
                    s.mathlib:GreaterGreater_VectorRotator(basis.across,rotation))
                local pose=placement_frame(s)
                local p=s.active.placement
                s.plane_lock={origin=vec(p.x,p.y,p.z),normal=s.mathlib:InverseTransformDirection(pose,normal)}
                s.kind='custom'
                s.basis=s.basis or basis
                arrange(s,s.entries,'custom')
            end
            actions[plane_button].widget:SetCaption(text(s.plane_lock and 'On' or 'Off'))
            refresh(s)
            report(s,s.plane_lock and 'Sword centres locked to the selected blade plane. Rotation remains editable.' or 'Plane lock disabled.')
        end)
        s.plane_button=plane_button
        s.direct_button = button(s,primary_actions,'Move / rotate',function()
            if s.direct then stop_direct(s); refresh(s) else start_direct(s) end
        end)
        local secondary_actions=element(s,'HorizontalBox');body:AddChild(secondary_actions)
        local placement_panel = element(s, 'VerticalBox'); placement_panel:SetVisibility(1)
        button(s, secondary_actions, 'Transform', function()
            placement_panel:SetVisibility(placement_panel:IsVisible() and 1 or 4)
            refresh(s)
        end)
        body:AddChild(placement_panel)
        s.placement_inputs = {}
        local steps = element(s, 'VerticalBox'); placement_panel:AddChild(steps)
        local move_row=element(s,'HorizontalBox');steps:AddChild(move_row)
        local turn_row=element(s,'HorizontalBox');steps:AddChild(turn_row)
        label(move_row,'Move step (cm)')
        s.move_step = input_box(s, move_row); s.move_step:SetText(text('10'))
        label(turn_row,'Turn step (deg)')
        s.turn_step = input_box(s, turn_row); s.turn_step:SetText(text('15'))
        for index, field in ipairs(layout.pose_fields) do
            local row = element(s, 'HorizontalBox'); placement_panel:AddChild(row)
            label(row,field:upper())
            local input = input_box(s, row); input.MinimumDesiredWidth = 95
            input.SelectAllTextWhenFocused = true
            s.placement_inputs[field] = input
            local function nudge(direction)
                local pose = placement_input(s)
                local step = tonumber(string_value((index <= 3 and s.move_step or s.turn_step):GetText()))
                assert(step and step > 0 and step <= (index <= 3 and 1000 or 360), 'Enter a positive move or turn step.')
                pose[field] = pose[field] + direction * step
                if index > 3 then pose[field] = (pose[field] + 180) % 360 - 180 end
                set_placement(s, pose)
                refresh(s)
            end
            button(s, row, '-', function() nudge(-1) end)
            button(s, row, '+', function() nudge(1) end)
        end
        button(s, placement_panel, 'Apply position / rotation', function()
            set_placement(s, placement_input(s))
            refresh(s)
        end)
        button(s, placement_panel, 'Lift above floor', function()
            assert(not s.job, 'Wait for the lineup to finish loading.')
            assert(s.multiplayer:CanEdit(s.active), 'Choose Edit selected sword before moving it.')
            assert(not s.plane_lock, 'Turn off Lock to same plane before lifting one sword.')
            stop_direct(s)
            local before=read_placement(s,s.active)
            keep_above_floor(s,s.active,s.forge:GetTranslationPivot(),{s.active})
            assert(s.floor_z~=nil, 'No floor collision was found here. Use the Z control to set the height.')
            s.kind='custom'
            s.active.placement=read_placement(s,s.active)
            queue_pose_save(s,true)
            refresh(s)
            report(s,s.active.placement.z>before.z+.001 and 'Selected sword lifted clear of the floor.' or 'Selected sword already clears the floor; placement kept.')
        end)
        local options = element(s, 'VerticalBox'); options:SetVisibility(1)
        button(s, secondary_actions, 'Settings', function()
            options:SetVisibility(options:IsVisible() and 1 or 4)
        end)
        body:AddChild(options)
        local floor_button
        floor_button=button(s,options,'Floor clipping: Prevent',function()
            s.prevent_floor_clipping=s.prevent_floor_clipping==false
            actions[floor_button].widget:SetCaption(text(s.prevent_floor_clipping and 'Floor clipping: Prevent' or 'Floor clipping: Allow'))
            if s.library_path and s.library_group then
                save_group_poses(s)
                for _,group in ipairs(library.read(s.library_path))do
                    if group.id==s.library_group then group.floor_clearance=s.prevent_floor_clipping;library.write(s.library_path,group);break end
                end
            end
            report(s,s.prevent_floor_clipping and 'Only swords crossing the floor are lifted. Floating placements stay put.' or 'Floor clipping allowed for intentional set placement.')
        end)
        s.floor_button=floor_button
        local collision_id
        collision_id = button(s, options, 'Inactive collision: On', function()
            assert(not s.job, 'Wait for the lineup to finish loading.')
            s.inactive_collision = not s.inactive_collision
            for _, record in ipairs(s.entries) do
                if record ~= s.active then show_inactive_sword(s, record, s.inactive_collision) end
            end
            local label = s.inactive_collision and 'On' or 'Off'
            actions[collision_id].widget:SetCaption(text('Inactive collision: ' .. label))
            report(s, ('Inactive sword collision %s (%d inactive swords).'):format(label:lower(), #s.entries - 1))
        end)
        s.layout_label=label(options,'')
        local layout_row = element(s, 'HorizontalBox'); options:AddChild(layout_row)
        s.distance_input = input_box(s, layout_row); s.distance_input:SetText(text(tostring(s.distance)))
        s.distance_input.SelectAllTextWhenFocused = true
        button(s, layout_row, 'Apply', function() change_layout(s, s.kind) end)
        button(s, layout_row, 'Row', function() change_layout(s, 'row') end)
        button(s, layout_row, 'Circle', function() change_layout(s, 'circle') end)
        s.input = input_box(s, options); s.input:SetHintText(text('Paste Magic Word or lineup bundle')); s.input.SelectAllTextWhenFocused = true
        local controls = element(s, 'VerticalBox'); options:AddChild(controls)
        button(s, controls, 'Import sword', function()
            local code = assert(layout.word(string_value(s.input:GetText())), 'Enter one Magic Word.')
            load_swords(s, {code:lower()})
        end)
        button(s, controls, 'Load bundle', function()
            local bundle, why = layout.decode(string_value(s.input:GetText()))
            assert(bundle, why)
            load_swords(s, bundle.words, bundle)
        end)
        button(s, controls, 'Share lineup', function() share_lineup(s) end)
        button(s, options, 'Clear lineup', function() clear_lineup(s) end)
        s.status=label(body,'');s.status:SetAutoWrapText(true)
        s.hidden = element(s, 'VerticalBox'); s.hidden:SetVisibility(1); body:AddChild(s.hidden)
        local pin = widget(s, s.holder_class)
        pin.BoundPiece = s.primary
        s.hidden:AddChild(pin)
        s.entries[1] = s.original
        s.build_name=input_box(s,body);s.build_name:SetHintText(text('ForgeExpanded build name'));s.build_name:SetText(text('New ForgeExpanded build'))
        button(s,body,'Save ForgeExpanded build',function()save_build(s)end)
        refresh(s)
        local scroll=element(s,'ScrollBox');scroll:AddChild(border)
        s.sidebar=forge_sidebar.mount(ui,scroll,function(class) return element(s,class) end,
            function(parent,caption,callback)
                local id=button(s,parent,caption,callback)
                return actions[id].widget
            end,valid)
        s.sidebar.root:SetVisibility(stage:IsStageActive() and 4 or 1)
        safe(function()restore_build(s)end)
        -- Optional network adapters are initialized only after the Forge controls
        -- and sword list exist. Legacy one-argument adapters remain compatible.
        local adapter_file=io.open(scripts..'multiplayer_adapter.lua','rb')
        if adapter_file then
            adapter_file:close()
            local bridge=network_bridge.new(s,{
                pose=function(entry)return read_placement(s,entry)end,
                arrange=function(entry)arrange(s,{entry},'custom')end,
                stop=function()stop_direct(s)end,
                status=function(message)report(s,message)end,
                share=function(done)share_lineup(s,done)end,
                load=function(words,replace,done,failed)load_swords(s,words,replace,done,failed)end,
                cancel=function()cancel_job(s)end,
                planeCaption=function(on)if s.plane_button and actions[s.plane_button]then actions[s.plane_button].widget:SetCaption(text(on and 'On' or 'Off'))end end,
                section=function(title)
                    local toggle=element(s,'VerticalBox');toggle:SetVisibility(1)
                    button(s,body,title,function()toggle:SetVisibility(toggle:IsVisible()and 1 or 4)end)
                    body:AddChild(toggle)
                    return toggle
                end,
                label=function(parent,value)local item=label(parent,value);item:SetAutoWrapText(true);return item end,
                input=function(parent,hint)local item=input_box(s,parent);item:SetHintText(text(hint));return item end,
                button=function(parent,caption,callback)local id=button(s,parent,caption,callback);return actions[id].widget end,
                text=text,string=string_value,
                now=function()return find('/Script/Engine.Default__GameplayStatics'):GetRealTimeSeconds(s.forge)end,
                pause=function()
                    local flags={}
                    local function restore()
                        for i=#flags,1,-1 do local entry=flags[i];if valid(entry.object)then pcall(entry.apply,entry.object,entry.value)end end
                    end
                    local ok,why=pcall(function()
                        for _,actor in ipairs({s.frontend,s.frontend.InteractableManager})do
                            if valid(actor)then flags[#flags+1]={object=actor,value=actor:IsActorTickEnabled(),apply=function(o,v)o:SetActorTickEnabled(v)end};actor:SetActorTickEnabled(false)end
                        end
                        local handling=s.frontend.SwordPartHandling
                        if valid(handling)then flags[#flags+1]={object=handling,value=handling:IsComponentTickEnabled(),apply=function(o,v)o:SetComponentTickEnabled(v)end};handling:SetComponentTickEnabled(false)end
                        local widgets={s.sidebar.native}
                        for _,field in ipairs({'AbilityButtons','AbilityCommitButton','AbilityRevertButton','AbilityDeleteButton','SwordmakingStageButtonContainer','SwordPartCatalogueParent','CommitButton','SellButton','CraftAllButton','BladeInteractionParent','MaterialPolishSlider'})do
                            if valid(ui[field])then widgets[#widgets+1]=ui[field]end
                        end
                        for _,item in ipairs(widgets)do
                            if valid(item)then flags[#flags+1]={object=item,value=item:GetIsEnabled(),apply=function(o,v)o:SetIsEnabled(v)end};item:SetIsEnabled(false)end
                        end
                    end)
                    if not ok then restore();error(why,0)end
                    return restore
                end,
            })
            local adapter=assert(loadfile(scripts..'multiplayer_adapter.lua'))()
            assert(type(adapter)=='function','Multiplayer adapter must return a function.')
            s.multiplayer_stop=adapter(s.multiplayer,bridge)
            assert(s.multiplayer_stop==nil or type(s.multiplayer_stop)=='function','Multiplayer cleanup must be a function.')
        end
        print('[ForgeExpanded] Blade mode controls ready.\n')
    end)
    if not ok then close(s); error(err, 0) end
    local function watch()
        if state ~= s then return end
        if not current(s) then close(s); return end
        local visible = not not (valid(stage) and stage:IsStageActive())
        local panel=s.sidebar and s.sidebar.root or s.panel
        if panel:IsVisible() ~= visible then panel:SetVisibility(visible and 4 or 1) end
        schedule(250, watch)
    end
    schedule(250, watch)
end

local function prepare_forge()
    forge_probe = forge_probe + 1
    local probe = forge_probe
    local function wait_for_ui(attempt)
        if probe ~= forge_probe or (state and current(state)) then return end
        local gm, forge, frontend = context()
        local stage = frontend and blade_stage(frontend.ForgeModeUi)
        if valid(stage) then
            if state then close(state) end
            open(gm, forge, frontend, stage)
        elseif attempt < 30 then
            schedule(150, function() safe(function() wait_for_ui(attempt + 1) end) end)
        end
    end
    schedule(1, function() safe(function() wait_for_ui(1) end) end)
end

F.Ready(function()
    assert(F.BindMod('MultiBlade'))
    local compatible,reason=F.CheckGameCompatibility('MultiBlade')
    if not compatible then report(nil,reason);return end
    assert(F.GetGameService('forge.tools'))
    local function hook(event,pre,post)assert(F.HookGameEvent(event,pre,post))end
    hook('common_button', function(context_object)
        local item = context_object:get()
        local s = state
        if s and same(item, s.reference) and current(s) then safe(function() close(s) end) end
        local action = valid(item) and actions[item:GetAddress()]
        if action then schedule(1, function()
            if state == action.owner and valid(action.widget) and actions[action.widget:GetAddress()] == action then
                safe(function()
                    assert(current(state), 'The active Forge changed.')
                    if state.direct and action.widget:GetAddress() ~= state.direct_button then stop_direct(state) end
                    action.run()
                end)
            end
        end) end
    end, function() end)
    local serialization_stack={}
    hook('forge_serialize',function(context_object)
        local frame={};serialization_stack[#serialization_stack+1]=frame
        local s=state
        if s and same(context_object:get(),s.forge)and current(s)and not s.design_serializing then
            frame.state=s;safe(function()frame.restore=begin_design_serialization(s)end)
        end
    end,function()
        local frame=table.remove(serialization_stack)
        if frame and frame.restore then safe(frame.restore);if queue_pose_save then queue_pose_save(frame.state)end end
    end)
    for _, name in ipairs({'Exit', 'Commit'}) do
        hook('forge_' .. name:lower(), function(context_object)
            local s = state
            if s and same(context_object:get(), s.forge) and current(s) then
                safe(function() close(s) end)
            end
        end, function() end)
    end
    local function failed(context_object)
        local s = state
        local item = context_object:get()
        if s and s.job and same(item, s.job.service) then s.download.failed(item:GetAddress()) end
    end
    for _, path in ipairs({
        'creative_download_failed',
        'creative_download_failed_blueprint'
    }) do F.HookGameEvent(path, failed, function() end) end
    for _, name in ipairs({'EnvironmentLoaded', 'LightEnvironmentLoaded'}) do
        F.HookGameEvent('forge_'..name, function() end, function(context_object)
            local host = context_object:get()
            local record = valid(host) and preview_hosts[host:GetAddress()]
            if record then pcall(hide_preview_environment, record) end
        end)
    end
    hook('forge_enter', function() end, prepare_forge)
    hook('forge_ui_ready', function() end, prepare_forge)
    prepare_forge()
    print('[ForgeExpanded] Blade mode integration loaded.\n')
end)
