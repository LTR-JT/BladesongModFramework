-- Framework-owned Creative menu implementation. Internal legacy names retain compatibility.
PCL151762_HOME=nil
PCL151762_IMPORT=nil
local creative_archive=assert(loadfile(BMF_CREATIVE_ROOT..'ui/creative_archive.lua'))(BMF_CREATIVE_ROOT)
local restore_page_size=16
function pcl151762_text(value)
    if type(value)=='string' then return value end
    local ok,s=pcall(function()return value:ToString()end)
    return ok and type(s)=='string' and s or ''
end
function pcl151762_visible(home)
    return is_valid(home) and home:IsInViewport() and home:IsVisible()
end
function pcl151762_context(state)
    assert(state and PCL151762_HOME==state and pcl151762_visible(state.home),'Creative screen changed')
    local utils=StaticFindObject('/Script/Bladesong.Default__BladesongUtils')
    assert(is_valid(utils),'Game utilities unavailable')
    local gm,gs=utils:GetBladesongGameMode(state.home),utils:GetBladesongGameState(state.home)
    assert(is_valid(gm) and gm:IsCreativeMode() and is_valid(gs),'Open Creative mode first')
    local control=state.home.PieceItemsCollection
    assert(is_valid(control) and is_valid(control.BoundCollection),'Creative inventory unavailable')
    local collection=control.BoundCollection
    assert(is_valid(gs.PieceInventory) and collection:GetAddress()==gs.PieceInventory:GetAddress(),'Creative inventory binding changed')
    assert(not is_valid(gs.RecentStoryModeSwordsInventory) or collection:GetAddress()~=gs.RecentStoryModeSwordsInventory:GetAddress(),'Story inventory is excluded')
    return gs,collection,gm,utils
end
function pcl151762_snapshot(state)
    local gs,collection=pcl151762_context(state)
    local list,ids={},{}
    local items=collection.Items or collection:GetItems()
    local function visit(_,value)
        local piece=pcl151114_unwrap(value);assert(is_valid(piece),'Creative inventory changed')
        local id=piece:GetAddress();assert(not ids[id],'Duplicate Creative inventory object')
        ids[id]=true;list[#list+1]={piece=piece,id=id}
    end
    if type(items)=='table' and type(items.ForEach)~='function'then
        for index,value in ipairs(items)do visit(index,value)end
    else items:ForEach(visit)end
    assert(#list<=6000,'Creative inventory is too large for multi-delete')
    local keys={};for _,item in ipairs(list)do keys[#keys+1]=tostring(item.id)end
    return list,table.concat(keys,','),gs,collection
end
function pcl151762_status(state,message)
    if state and is_valid(state.message)then
        local visible=message and message~=''
        state.message:SetText(pcl15171_to_text(message or ''));state.message:SetVisibility(visible and 0 or 1)
        if is_valid(state.tools)then state.tools:SetVisibility((state.open or (visible and not state.story_open)) and 0 or 1)end
    end
    log('PCL15_17_62_HOME '..tostring(message or ''))
end
function pcl151762_button(state,parent,caption,kind,extra)
    local button=pcl151723_button(state.panel,caption,state.rendering_rows and 44 or 56)
    local action=extra or {};action.kind=kind;action.home_state=state;action.panel=state.panel
    pcl15171_bind_button(button,action)
    local list=state.rendering_rows and state.row_buttons or state.buttons;list[#list+1]=button
    if parent then pcl151723_hadd(parent,button,true,2)end
    return button
end
function pcl151762_forget_buttons(buttons)
    for _,button in ipairs(buttons or {})do
        local id=button:GetAddress()
        PCL15171_ACTIONS[id]=nil;PCL15171_BOUND[id]=nil;PCL15171_LAST_CLICK[id]=nil;PCL151723_NATIVE_BUTTONS[id]=nil
        if PCL151762_CHROMELESS then PCL151762_CHROMELESS[id]=nil end
        if PCL15176_BUTTONS then PCL15176_BUTTONS[id]=nil end
    end
end
function pcl151762_load_cached_build(code)
    local saveclass=StaticFindObject('/Script/Bladesong.CreativeModeSave')
    if not is_valid(saveclass) or not pcl151726_has_cache(code)then return end
    local save=gameplay_statics_15():LoadGameFromSlot(pcl151726_slot(code),0)
    if is_valid(save) and save:GetClass():GetAddress()==saveclass:GetAddress() and #save.Pieces==1 then return save,saveclass end
end
function pcl151762_preview_from_cache(code,panel,save,saveclass)
    if not save then save,saveclass=pcl151762_load_cached_build(code)end
    if not save then return end
    local piececlass=StaticFindObject('/Script/Bladesong.Piece')
    assert(is_valid(piececlass),'Preview data class unavailable')
    local piece=StaticConstructObject(piececlass,panel);pcl151731_fresh(piece);assert(is_valid(piece),'Preview data allocation failed')
    assert(pcl151726_bridge().restore(save:GetAddress(),piece:GetAddress(),saveclass:GetAddress(),piececlass:GetAddress())==1,'Preview data restore refused')
    local texture=piece:GetPreviewImage()
    if is_valid(texture)then PCL151724_PREVIEWS[code]={owner=panel,piece=piece,texture=texture}end
end
function pcl151762_card_part_count(state,view,piece)
    if not is_valid(view) or not is_valid(piece) or state.story_open then return end
    local count
    if state.open and state.view~='delete'then
        local entry=state.piece_entries and state.piece_entries[piece:GetAddress()]
        local counts=entry and state.part_counts and state.part_counts[entry.mode]
        count=counts and counts[entry.code]
    else
        local design=piece.WeaponDesignDefinition
        if design and design.AppliedSwordParts then count=#design.AppliedSwordParts end
    end
    local title=view.NameText
    if not is_valid(title)then return end
    state.part_labels=state.part_labels or {}
    local id=view:GetAddress()
    local entry=state.part_labels[id]
    if count~=nil and not entry then
        local ok,result=pcall(pcl151762_mount_part_label,view,title)
        if ok then entry=result;state.part_labels[id]=entry
        else log('BMF_CARD_PART_LABEL_UNAVAILABLE '..tostring(result));state.part_labels[id]=false end
    end
    if entry and is_valid(entry.label) and entry.count~=count then
        entry.count=count
        if count~=nil then
            entry.label:SetText(pcl15171_to_text(tostring(count)..(count==1 and ' part' or ' parts')))
        end
        entry.label:SetVisibility(count==nil and 1 or 3)
    end
end
function pcl151762_refresh_part_counts(state)
    if state.story_open then return end
    local control=state.home.PieceItemsCollection
    if not is_valid(control) or not is_valid(control.ItemPanel)then return end
    for index=0,control.ItemPanel:GetChildrenCount()-1 do
        local view=control:GetChildAt(index)
        if is_valid(view)then pcl151762_card_part_count(state,view,view.BoundPiece)end
    end
end
function pcl151762_selected_count(state)
    local n=0;for _ in pairs(state.selected or {})do n=n+1 end;return n
end
function pcl151762_mode(state,mode)
    if mode~='delete'then state.last_library_view=mode end
    assert(not state.busy and not state.confirm and not PCL151762_IMPORT,'Finish the current operation first')
    state.restore_open=nil
    if mode=='all'then state.view='all';state.page=1;state.form:SetVisibility(1);pcl151762_render(state);pcl151762_status(state,'');return end
    if mode~='delete'then
        assert(mode=='parts' or mode=='blades','Unknown library tab')
        state.preview_cache=state.preview_cache or {};state.preview_cache[PCL151761_MODE]=state.preview_cache[PCL151761_MODE]or PCL151724_PREVIEWS or {}
        PCL151761_MODE=mode;PCL15171_LIBRARY_DIR=mode=='blades' and PCL151761_BLADE_DIR or PCL151761_PARTS_DIR
        PCL15171_LIBRARY_PATH=mode=='blades' and (PCL15171_LIBRARY_DIR..'library.index') or PCL151761_PARTS_PATH
        state.preview_cache=state.preview_cache or {};state.preview_cache[mode]=state.preview_cache[mode]or {}
        PCL151724_PREVIEWS=state.preview_cache[mode]
        local entries=BMF_CREATIVE_LIBRARY_CACHE.entries(mode,PCL15171_LIBRARY_DIR,PCL15171_LIBRARY_PATH)
        PCL15171_LIBRARY={};for _,entry in ipairs(entries)do PCL15171_LIBRARY[#PCL15171_LIBRARY+1]=entry.code end
        pcl151724_load_metadata()
    end
    state.view=mode;state.page=1;state.form:SetVisibility(1);pcl151762_render(state);pcl151762_status(state,'')
end
function pcl151762_input(state,open)
    local player=state.home:GetOwningPlayer();local lib=pcl15171_widget_library()
    if is_valid(player) and is_valid(lib)then
        if open==nil then lib:SetInputMode_GameAndUIEx(player,nil,0,false,false)
        else lib:SetInputMode_UIOnlyEx(player,open and state.panel or state.home,0,false)end
    end
end
local function creative_save_candidates(state)
    local _,_,_,utils=pcl151762_context(state)
    local paths=StaticFindObject('/Script/Engine.Default__BlueprintPathsLibrary')
    assert(is_valid(paths),'Save paths unavailable; nothing deleted')
    local profile=pcl151762_text(utils:GetCurrentProfileSavegameDir()):gsub('\\','/'):gsub('/$','')
    local saved=pcl151762_text(paths:ProjectSavedDir()):gsub('\\','/'):gsub('/$','')
    return {profile..'/CreativeMode.sav',saved..'/SaveGames/'..profile..'/CreativeMode.sav',saved..'/'..profile..'/CreativeMode.sav'}
end
local function creative_save_path(candidates)
    for _,name in ipairs(candidates)do
        local file=io.open(name,'rb')
        if file then local header=file:read(4);file:close();if header=='GVAS'then return name end end
    end
end
local function creative_archive_path(state)
    local candidates=creative_save_candidates(state)
    local source=creative_save_path(candidates)
    if source then return (source:gsub('CreativeMode%.sav$','BMF_DeletedSwords.jsonl'))end
    for _,candidate in ipairs(candidates)do
        local path=candidate:gsub('CreativeMode%.sav$','BMF_DeletedSwords.jsonl')
        local file=io.open(path,'rb')
        if file then file:close();return path end
    end
end
function pcl151762_backup(state,gs)
    gs:SaveGame()
    local source=assert(creative_save_path(creative_save_candidates(state)),'Creative save backup unavailable; nothing deleted')
    local target=PCL151761_PARTS_DIR..'creative_before_delete_'..os.date('%Y%m%d_%H%M%S')..'_'..math.floor(os.clock()*1000)..'.sav'
    local input=assert(io.open(source,'rb'));local output=assert(io.open(target,'wb'));local total=0
    local ok,err=pcall(function()
        while true do local chunk=input:read(1024*1024);if not chunk then break end;assert(output:write(chunk));total=total+#chunk end
        assert(total>=4 and output:close());output=nil;input:close();input=nil
        local original=assert(io.open(source,'rb'));local backup=assert(io.open(target,'rb'));local same=true
        while true do local a,b=original:read(1024*1024),backup:read(1024*1024);if a~=b then same=false;break end;if not a then break end end
        original:close();backup:close();assert(same,'Backup verification failed; nothing deleted')
    end)
    if input then input:close()end;if output then output:close()end
    assert(ok,tostring(err));return target
end
function pcl151762_review_delete(state)
    assert(state.view=='delete' and not state.busy,'Multi-delete is unavailable')
    local list,fingerprint,gs,collection=pcl151762_snapshot(state)
    assert(fingerprint==state.fingerprint,'Inventory changed. Reopen Multi-delete and select again.')
    local selected={};for _,item in ipairs(list)do if state.selected[item.id]then selected[#selected+1]=item end end
    assert(#selected>0,'Select at least one Creative sword')
    state.confirm={items=selected,fingerprint=fingerprint,gs=gs,collection=collection}
    pcl151762_status(state,'Delete '..#selected..' selected Creative swords? You can restore each one from Deleted swords.');pcl151762_controls(state)
end
function pcl151762_commit_delete(state)
    if PCL151762_SAVE_BACKUP then pcl151762_require_save_backup()end
    local request=assert(state.confirm,'Review the selected swords first')
    local inventory,fingerprint,gs,collection=pcl151762_snapshot(state)
    assert(fingerprint==request.fingerprint and gs:GetAddress()==request.gs:GetAddress() and collection:GetAddress()==request.collection:GetAddress(),'Inventory changed; nothing deleted')
    local services=bmf_creative_archive_services()
    local ids={}
    for _,item in ipairs(inventory)do
        local ok,id=pcall(creative_archive.id,item.piece)
        if ok then ids[id]=(ids[id] or 0)+1 end
    end
    for _,item in ipairs(request.items)do assert(ids[creative_archive.id(item.piece)]==1,'A selected sword has a duplicate ID; nothing deleted')end
    request.backup=pcl151762_backup(state,gs)
    local archive_path=assert(creative_archive_path(state),'Sword archive location unavailable; nothing deleted')
    state.busy=true;state.confirm=nil;request.deleted=0;state.deleting=request;pcl151762_controls(state)
    local function finish(message)
        if is_valid(gs)then pcall(function()gs:SaveGame()end)end
        state.busy=false;state.deleting=nil;state.selected={}
        if PCL151762_HOME==state and pcl151762_visible(state.home)then pcl151762_render(state);pcl151762_status(state,message)end
        log('PCL15_17_62_BULK_DELETE deleted='..request.deleted..' backup='..request.backup)
    end
    local function step()
        local ok,err=pcall(function()
            local current,_,current_gs,current_collection=pcl151762_snapshot(state)
            assert(current_gs:GetAddress()==gs:GetAddress() and current_collection:GetAddress()==collection:GetAddress(),'Creative inventory changed')
            local present={};for _,item in ipairs(current)do present[item.id]=item.piece end
            for i=1,4 do
                local item=request.items[request.deleted+1];if not item then break end
                assert(is_valid(item.piece) and present[item.id] and present[item.id]:GetAddress()==item.piece:GetAddress(),'Selected sword changed; deletion stopped')
                gs:RemovePiece(item.piece)
                local remaining=pcl151762_snapshot(state)
                present={}
                for _,other in ipairs(remaining)do assert(other.id~=item.id,'Game did not remove the selected sword');present[other.id]=other.piece end
                request.deleted=request.deleted+1
            end
        end)
        if not ok then finish('Deleted '..request.deleted..' swords; stopped: '..tostring(err)..'. Backup kept.');return end
        if request.deleted==#request.items then finish('Deleted '..request.deleted..' Creative swords. Restore them from Deleted swords.');return end
        pcl151762_status(state,'Deleting '..request.deleted..' / '..#request.items..' Creative swords...');pcl15179_schedule(33,step)
    end
    local archived=0
    local function archive_step()
        local ok,err=pcall(function()
            local _,current_fingerprint,current_gs,current_collection=pcl151762_snapshot(state)
            assert(current_fingerprint==request.fingerprint and current_gs:GetAddress()==gs:GetAddress() and
                current_collection:GetAddress()==collection:GetAddress(),'Creative inventory changed')
            creative_archive.store(archive_path,services,request.items[archived+1].piece)
            archived=archived+1
        end)
        if not ok then finish('Nothing deleted. Sword archive failed: '..tostring(err));return end
        if archived==#request.items then pcl15179_schedule(1,step);return end
        pcl151762_status(state,'Backing up '..archived..' / '..#request.items..' Creative swords...')
        pcl15179_schedule(16,archive_step)
    end
    pcl151762_status(state,'Backing up selected Creative swords...')
    pcl15179_schedule(1,archive_step)
end
local function deleted_swords(state)
    local inventory,_,gs,collection=pcl151762_snapshot(state)
    local live={}
    for _,item in ipairs(inventory)do
        local ok,id=pcall(creative_archive.id,item.piece)
        if ok then live[id]=true end
    end
    return creative_archive.available(creative_archive_path(state),live),gs,collection
end

local function render_deleted_swords(state)
    local entries=deleted_swords(state)
    state.restore_pages=math.max(1,math.ceil(#entries/restore_page_size))
    state.restore_page=math.max(1,math.min(state.restore_page or 1,state.restore_pages))
    pcl151762_forget_buttons(state.restore_buttons)
    state.restore_buttons={}
    state.restore_rows:ClearChildren()
    if #entries==0 then
        pcl151723_vadd(state.restore_rows,pcl151723_label(state.home,'No deleted Creative swords to restore.',24,false),12,0)
    end
    local start=(state.restore_page-1)*restore_page_size+1
    for index=start,math.min(#entries,start+restore_page_size-1)do
        local entry=entries[index]
        local row=pcl151723_new(state.home,'HorizontalBox')
        local name=entry.name~='' and entry.name or 'A Nameless Sword'
        local count=tostring(entry.parts)..(entry.parts==1 and ' part' or ' parts')
        local caption=name..'  |  '..count..'  |  '..os.date('%b %d, %Y %H:%M',entry.time)
        pcl151723_hadd(row,pcl151723_label(state.home,caption,24,false),true,12)
        local button=pcl151723_button(state.panel,'Restore sword',44)
        pcl15171_bind_button(button,{kind='home_restore_sword',home_state=state,panel=state.panel,entry=entry})
        state.restore_buttons[#state.restore_buttons+1]=button
        pcl151723_hadd(row,button,false,0);pcl151723_vadd(state.restore_rows,row,6,6)
    end
    pcl151762_controls(state)
end

local function restore_deleted_sword(state,selected)
    assert(state.restore_open and not state.busy,'Open Deleted swords first')
    local entries,gs,collection=deleted_swords(state)
    local entry
    for _,candidate in ipairs(entries)do
        if candidate.id==selected.id and candidate.slot==selected.slot then entry=candidate;break end
    end
    assert(entry,'This sword is already in your library or its archive changed')
    local piece=creative_archive.load(bmf_creative_archive_services(),gs,entry)
    local ok,err=pcall(function()collection:AddObject(piece);gs:SaveGame()end)
    if not ok then
        pcall(function()collection:RemoveObject(piece)end)
        error('Could not save the restored sword: '..tostring(err),0)
    end
    render_deleted_swords(state)
    pcl151762_status(state,'Restored '..(entry.name~='' and entry.name or 'sword')..' to Creative Library.')
end

function pcl151762_import_done(request,message)
    if PCL151762_IMPORT~=request then return end
    PCL151762_IMPORT=nil
    for _,widget in ipairs({request.service,request.holder})do if is_valid(widget)then pcall(function()widget:RemoveFromParent()end)end end
    if PCL151762_HOME==request.state then
        if request.mode~='creative' and request.state.open then pcl151762_render(request.state)end
        pcl151762_status(request.state,message);pcl151762_controls(request.state)
    end
end
function pcl151762_start_import(state,raw,creative)
    if creative then
        assert(not state.open and not state.story_open,'Open the Creative library first')
    else
        assert(state.view=='parts' or state.view=='blades','Select a library first')
    end
    assert(not PCL151762_IMPORT and not PCL151719_IMPORT and not PCL151725_UPLOAD_PENDING,'An import or upload is already running')
    local gs,collection,gm=pcl151762_context(state)
    local code=pcl15171_trim(raw):lower();assert(code:match('^%a+%-%a+%-%a+$'),'Enter a valid Magic Word')
    if not creative and pcl151726_has_cache(code)then assert(pcl15171_add_code(code));pcl151762_render(state);pcl151762_status(state,'Already saved in this library.');return end
    local bridge,why
    if creative then bridge=state.download_bridge else bridge,why=pcl151719_bridge()end
    assert(bridge,why or 'Creative download adapter unavailable')
    assert(bridge.status()~=1 and bridge.status()~=-9,'The previous download is still pending')
    local service=pcl15171_create_widget(state.home,state.home:GetClass())
    local holder=pcl15171_create_widget(state.home,state.home.PieceItemsCollection.ItemTemplate)
    local entryclass=StaticFindObject('/Script/Bladesong.UWPieceInventoryEntry');local piececlass=StaticFindObject('/Script/Bladesong.Piece')
    assert(is_valid(service) and is_valid(holder) and is_valid(entryclass) and holder:IsA(entryclass) and is_valid(piececlass),'Library download data objects unavailable')
    holder:SetVisibility(1);service:SetVisibility(1);state.hidden:AddChild(holder);state.hidden:AddChild(service)
    local request={state=state,service=service,holder=holder,bridge=bridge,code=code,mode=creative and 'creative' or state.view,started=os.time(),auto_load=creative and BMF_CREATIVE_AUTO_LOAD==true}
    local armed=bridge.arm_home(service:GetAddress(),gm:GetAddress(),holder:GetAddress(),holder:GetClass():GetAddress(),piececlass:GetAddress())
    if armed~=1 then
        service:RemoveFromParent();holder:RemoveFromParent()
        error('Download could not start ('..tostring(armed)..')',0)
    end
    PCL151762_IMPORT=request
    local sent,send_err=pcall(function()service:DownloadPiece(code)end)
    if not sent then bridge.cancel();pcl151762_import_done(request,'Download could not start.');error(tostring(send_err))end
    state.form:SetVisibility(1);pcl151762_status(state,creative and 'Conjuring sword...' or ('Importing into the '..state.view..' library...'));pcl151762_controls(state)
    local function poll()
        if PCL151762_IMPORT~=request then return end
        local ok,err=pcall(function()
            if PCL151762_HOME~=state or not pcl151762_visible(state.home)then bridge.cancel();pcl151762_import_done(request,'Import cancelled: Creative screen changed.');return end
            if request.failed then pcl151762_import_done(request,'Magic Word download failed.');return end
            local status=bridge.status()
            if status==1 then assert(os.time()-request.started<125,'Download timed out');pcl15179_schedule(50,poll);return end
            assert(status==2,'Download stopped ('..tostring(status)..')')
            local source=holder.BoundPiece;assert(is_valid(source),'Downloaded data unavailable');local piece=source
            if creative then
                local current_gs,current_collection,current_gm=pcl151762_context(state)
                assert(current_gs:GetAddress()==gs:GetAddress() and current_collection:GetAddress()==collection:GetAddress() and current_gm:GetAddress()==gm:GetAddress(),'Creative inventory changed')
                local started=os.clock()
                collection:AddObject(source)
                local saved,save_error=pcall(function()gs:SaveGame()end)
                if not saved then
                    collection:RemoveObject(source)
                    error(save_error,0)
                end
                pcall(function()
                    if pcl15171_trim(pcl15171_from_text(state.input:GetText())):lower()==code then
                        state.input:SetText(pcl15171_to_text(''))
                    end
                end)
                pcl151762_import_done(request,'Sword added to your Creative library.')
                if request.auto_load then
                    local opened,why=pcall(function()gm:EnterForgeMode(source)end)
                    if not opened then
                        pcl151762_status(state,'Sword saved. Could not open the Forge.')
                        log('BMF_CREATIVE_AUTO_LOAD_FAILED '..tostring(why))
                    end
                    return
                end
                bmf_creative_queue_share_cards(state)
                log('BMF_CREATIVE_CONJURE_MS '..math.floor((os.clock()-started)*1000)..' forge_opened=false')
                return
            end
            if request.mode=='blades'then
                piece=pcl151761_fresh_piece(holder,source)
                assert(pcl151761_bridge().snapshot(source:GetAddress(),piece:GetAddress(),source:GetClass():GetAddress())==1,'Blade extraction failed')
                piece.Name=pcl15171_to_text(pcl15171_from_text(source:GetRawPieceName()));holder.BoundPiece=piece
            end
            local saved,save_err=pcl151726_save(code,piece);assert(saved,tostring(save_err))
            assert(pcl15171_add_code(code),'Could not update the library index')
            PCL151724_META[code]={original=pcl15171_from_text(piece:GetRawPieceName()),custom=''};assert(pcl151724_save_metadata())
            if request.mode=='parts' or #source.WeaponDesignDefinition.AppliedSwordParts==0 then
                local texture=source:GetPreviewImage()
                if is_valid(texture)then PCL151724_PREVIEWS[code]={owner=holder,texture=texture};pcl151727_save_preview(code,texture,state.panel)end
            end
            pcl151762_import_done(request,'Added to your '..request.mode..' library.')
            log('PCL15_17_62_HOME_IMPORTED mode='..request.mode..' code='..code..' forge_opened=false creative_inventory_added=false')
        end)
        if not ok then bridge.cancel();pcl151762_import_done(request,'Import stopped: '..tostring(err))end
    end
    pcl15179_schedule(50,poll)
end
-- Hide the stock layout during construction until the mod has mounted.
-- Restore the original opacity on failure or if the widget never enters view.
function pcl151762_release_home_mask(home)
    local mask=PCL151762_HOME_MASK
    if not mask or (home and mask.address~=home:GetAddress()) then return end
    PCL151762_HOME_MASK=nil
    if is_valid(mask.home) then mask.home:SetRenderOpacity(mask.opacity) end
end

function pcl151762_install_home_construct_hook()
    if PCL151762_HOME_CONSTRUCT_HOOK then return end
    local path='/Game/UI/CreativeMode/WBP_CreativeModeHome.WBP_CreativeModeHome_C:Construct'
    if not is_valid(StaticFindObject(path)) then return end
    local ok=pcall(function()
        RegisterHook(path,function(context)
            local home=pcl15171_unwrap(context)
            if not is_valid(home) or (PCL151762_HOME and PCL151762_HOME.home:GetAddress()==home:GetAddress()) then return end
            pcl151762_release_home_mask()
            local mask={home=home,address=home:GetAddress(),opacity=home:GetRenderOpacity()}
            PCL151762_HOME_MASK=mask
            home:SetRenderOpacity(0)
            pcl15179_schedule(1,pcl151762_monitor_home)
            pcl15179_schedule(250,function()
                if PCL151762_HOME_MASK==mask then pcl151762_release_home_mask() end
            end)
        end)
    end)
    if ok then
        PCL151762_HOME_CONSTRUCT_HOOK=true
        log('PCL_CREATIVE_CONSTRUCT_HOOK installed=true')
    end
end

function pcl151762_monitor_home()
    pcl151762_install_home_construct_hook()
    pcl151762_start_save_backup()
    local state=PCL151762_HOME
    if state and not pcl151762_visible(state.home)then pcl151762_cleanup_home();state=nil end
    if state then pcall(pcl151762_align_toolbar,state);return end
    for _,home in pairs(FindAllOf('WBP_CreativeModeHome_C') or {})do
        if pcl151762_visible(home) and is_valid(home.ForgeButton) and is_valid(home.DownloadButton) then
            local address=home:GetAddress()
            if PCL151762_FAILED_HOME==address and os.time()<(PCL151762_HOME_RETRY_AT or 0) then return end
            if not pcl15171_load_widget_assets(home) then return end
            local ok,err=pcall(pcl151762_create_home,home)
            pcl151762_release_home_mask(home)
            if ok then
                PCL151762_FAILED_HOME=nil
                PCL151762_HOME_RETRY_AT=nil
            else
                PCL151762_FAILED_HOME=address
                PCL151762_HOME_RETRY_AT=os.time()+2
                local cleaned,cleanup_error=pcall(pcl151762_cleanup_home)
                if not cleaned then
                    log('PCL15_17_62_HOME_CLEANUP_ERROR '..tostring(cleanup_error))
                end
                log('PCL15_17_62_HOME_UI_ERROR '..tostring(err))
            end
            return
        end
    end
    PCL151762_FAILED_HOME=nil
    PCL151762_HOME_RETRY_AT=nil
end
function pcl151762_library_delete(state)
    assert(state.library_selecting and state.open and state.view~='delete'and not state.busy,'Library selection changed')
    assert(not PCL151762_IMPORT and not PCL151719_IMPORT and not PCL151725_UPLOAD_PENDING,'Finish the current import/upload first')
    pcl151762_context(state)
    if not state.confirm then
        local selected={}
        for _,entry in ipairs(state.library_items or {})do if state.selected[entry.id]then selected[#selected+1]=entry end end
        assert(#selected>0,'Select at least one library entry')
        local files={}
        for _,entry in ipairs(selected)do
            assert(entry.mode=='parts'or entry.mode=='blades','Unknown library type')
            local path=entry.mode=='parts'and PCL151761_PARTS_PATH or(PCL151761_BLADE_DIR..'library.index')
            local file=files[path]
            if not file then
                local input=assert(io.open(path,'rb'));local data=input:read('*a');input:close();file={path=path,before=data,codes={}};files[path]=file
            end
            file.codes[entry.code]=true
        end
        for _,file in pairs(files)do
            local remaining,found={},{}
            for line in (file.before..'\n'):gmatch('(.-)\r?\n')do
                if file.codes[line]then found[line]=true elseif line~=''then remaining[#remaining+1]=line end
            end
            for code in pairs(file.codes)do assert(found[code],'Library changed; select again')end
            file.after=table.concat(remaining,'\n')..'\n'
        end
        state.confirm={library=true,files=files,count=#selected}
        pcl151762_status(state,'Remove '..#selected..' selected library entries? Library index backups will be kept.');pcl151762_controls(state);return
    end
    local request=state.confirm;assert(request.library,'Selection type changed')
    local ordered={};for _,file in pairs(request.files)do
        local input=assert(io.open(file.path,'rb'));local current=input:read('*a');input:close();assert(current==file.before,'Library changed; nothing removed');ordered[#ordered+1]=file
    end
    table.sort(ordered,function(a,b)return a.path<b.path end)
    local stamp=os.date('%Y%m%d_%H%M%S')..'_'..math.floor(os.clock()*1000000)
    -- Prepare and verify every backup before replacing either index. Cached build
    -- data is retained, so removing a library entry cannot delete Creative saves.
    for _,file in ipairs(ordered)do
        file.backup=file.path..'.before_multi_delete_'..stamp..'.bak'
        local existing=io.open(file.backup,'rb');if existing then existing:close();error('Backup path already exists')end
        local out=assert(io.open(file.backup,'wb'));assert(out:write(file.before));assert(out:close())
        local check=assert(io.open(file.backup,'rb'));local data=check:read('*a');check:close();assert(data==file.before,'Backup verification failed')
        file.temp=file.path..'.multi_delete_'..stamp..'.tmp';out=assert(io.open(file.temp,'wb'));assert(out:write(file.after));assert(out:close())
    end
    local committed={}
    local ok,err=pcall(function()
        for _,file in ipairs(ordered)do
            local original=file.path..'.multi_delete_'..stamp..'.old';assert(os.rename(file.path,original),'Could not stage library index')
            local success,why=os.rename(file.temp,file.path)
            if not success then assert(os.rename(original,file.path),'Could not restore library index');error(tostring(why))end
            file.original=original;committed[#committed+1]=file
        end
    end)
    if not ok then
        for i=#committed,1,-1 do local file=committed[i];assert(os.remove(file.path));assert(os.rename(file.original,file.path),'Could not restore library index; backup kept at '..file.backup)end
        error(tostring(err))
    end
    for _,file in ipairs(committed)do os.remove(file.original)end
    state.confirm=nil;state.selected={};pcl151762_mode(state,state.view)
    pcl151762_status(state,'Removed '..request.count..' library entries. Backups kept.')
end

function pcl151762_exit_to_main(state)
 assert(not state.busy and not state.confirm and not PCL151762_IMPORT and not state.share_request,'Finish the current operation first')
 local player=state.home:GetOwningPlayer();assert(is_valid(player),'Creative player is unavailable')
 -- Creative Home has no active Forge operation. Travel directly to the game's
 -- MainMenu map rather than opening a pause widget and synthesizing its click.
 local statics=gameplay_statics_15();assert(is_valid(statics),'Game navigation is unavailable')
 local level=require('UEHelpers').FindOrAddFName('MainMenu')
 pcl151762_cleanup_home()
 statics:OpenLevel(player,level,true,'')
end
local function finish_creative_share(state,request,message)
    if state.share_request~=request then return end
    state.share_request=nil
    if is_valid(request.widget)then request.widget:RemoveFromParent()end
    if PCL151762_HOME==state then pcl151762_status(state,message);pcl151762_controls(state)end
end

function bmf_creative_share(state,action)
    assert(not state.open and not state.story_open and not state.share_request and not PCL151762_IMPORT,'Finish the current operation first')
    local piece,view=action.piece,action.view
    assert(is_valid(view) and is_valid(piece) and is_valid(view.BoundPiece) and view.BoundPiece:GetAddress()==piece:GetAddress(),'Sword card changed')
    local _,_,gm=pcl151762_context(state)
    local bridge=assert(state.share_bridge,'Sharing from Creative is unavailable')
    local class=StaticFindObject('/Script/Bladesong.UWForgeMode')
    assert(is_valid(class) and is_valid(gm.ForgeModeClass),'Sword sharing is unavailable')
    local widget=pcl15171_create_widget(state.home,class)
    assert(is_valid(widget),'Could not create the sword sharing service')
    local request={widget=widget}
    state.share_request=request
    local host
    local ok,err=pcall(function()
        widget:SetVisibility(1);state.hidden:AddChild(widget)
        local transform={Rotation={X=0,Y=0,Z=0,W=1},Translation={X=0,Y=0,Z=0},Scale3D={X=1,Y=1,Z=1}}
        -- Only the saved Piece is needed. Leave the actor deferred so it never
        -- constructs the Forge, spawns part actors, or runs BeginPlay.
        host=gameplay_statics_15():BeginDeferredActorSpawnFromClass(state.home,gm.ForgeModeClass,transform,1,nil,2)
        assert(is_valid(host),'Could not prepare the sword data')
        host.Piece=piece;widget.ForgeMode=host
        local sent=bridge.send(widget:GetAddress(),host:GetAddress(),piece:GetAddress())
        assert(sent==1,'Sword sharing could not start ('..tostring(sent)..')')
    end)
    if is_valid(host)then
        pcall(function()widget.ForgeMode=nil end)
        pcall(function()host:K2_DestroyActor()end)
    end
    if not ok then finish_creative_share(state,request,'Could not share this sword.');error(err,0)end
    pcl151762_status(state,'Generating Magic Words...');pcl151762_controls(state)
    local deadline=os.time()+125
    local function poll()
        if PCL151762_HOME~=state or state.share_request~=request then return end
        if not is_valid(widget) or not pcl151762_visible(state.home)then
            finish_creative_share(state,request,'')
            return
        end
        local address=widget:GetAddress()
        local status=bridge.status(address)
        if status==1 then
            if os.time()<deadline then pcl15179_schedule(100,poll)
            else finish_creative_share(state,request,'Sharing timed out. Try again.')end
            return
        end
        if status<2 or status>129 then
            finish_creative_share(state,request,'Could not generate Magic Words. Try again.')
            return
        end
        local chars={}
        for i=0,status-2 do
            local byte=bridge.byte(address,i)
            if byte<1 or byte>127 then break end
            chars[#chars+1]=string.char(byte)
        end
        local code=pcl15171_trim(table.concat(chars))
        if #chars~=status-1 or not code:match('^%a+%-%a+%-%a+$')then
            finish_creative_share(state,request,'Could not generate Magic Words. Try again.')
            return
        end
        local args={#code}
        for i=1,#code do args[#args+1]=code:byte(i)end
        local ok,copied=pcall(bridge.copy,table.unpack(args))
        finish_creative_share(state,request,(ok and copied==1 and 'Copied Magic Words: ' or 'Magic Words: ')..code)
    end
    pcl15179_schedule(100,poll)
end

local function clear_folder_page(state)
    if not state.folder_page then return end
    if is_valid(state.folder_page_host) then
        state.folder_page_host:SetVisibility(1)
        state.folder_page_host:ClearChildren()
    end
    pcl151762_forget_buttons(state.extension_buttons);state.extension_buttons=nil
    state.folder_page=nil
    if is_valid(state.frame_content) then state.frame_content:SetVisibility(state.folder_page_visibility) end
    if is_valid(state.forge_label) then state.forge_label:SetText(pcl15171_to_text('Forge Blade')) end
    state.folder_page_visibility=nil
end

local function show_forge_folder_page(state,title,description,forge_caption)
    clear_folder_page(state)
    pcl151762_close(state)
    local content=state.frame_content
    assert(is_valid(content) and is_valid(state.folder_page_host),'Native library frame unavailable')
    local page=pcl151723_new(state.home,'VerticalBox')
    local header=pcl151723_label(state.home,title,34,false)
    local detail=pcl151723_label(state.home,description,24,false)
    pcl151723_vadd(page,header,18,8)
    pcl151723_vadd(page,detail,0,0)
    state.folder_page_host:SetContent(page)
    state.folder_page=page
    state.folder_page_visibility=content:GetVisibility()
    content:SetVisibility(1)
    state.folder_page_host:SetVisibility(4)
    if is_valid(state.forge_label) then state.forge_label:SetText(pcl15171_to_text(forge_caption)) end
end

function pcl151762_dispatch(action)
    if not action.kind or action.kind:sub(1,5)~='home_'then return false end
    local state=action.home_state or PCL151762_HOME
    if not state or state~=PCL151762_HOME then return true end
    local ok,err=pcall(function()
        pcl151762_context(state)
        local kind=action.kind
        if kind=='home_extension' then
            assert(state.folder_page==action.page,'Library page changed')
            action.run();return
        end
        if kind=='home_conjure'then pcl151762_start_import(state,pcl15171_from_text(state.input:GetText()),true);return end
        if kind=='home_share'then bmf_creative_share(state,action);return end
        if (PCL151762_IMPORT and PCL151762_IMPORT.mode=='creative') or state.share_request then return end
        if kind=='home_auto_load'then
            if not state.open and not state.story_open then
                BMF_CREATIVE_AUTO_LOAD=not BMF_CREATIVE_AUTO_LOAD
                pcl151762_controls(state)
            end
            return
        end
        if kind=='home_folder_tab'then
            if state.busy or state.confirm or PCL151762_IMPORT then return end
            clear_folder_page(state)
            PCL_FOLDER_TABS.select(action.tab_id,state);pcl151762_controls(state);return
        end
        if kind=='home_exit'then pcl151762_exit_to_main(state);return end
        if kind=='home_close'then pcl151762_close(state);return end
        if kind=='home_libraries'then pcl151762_open(state,state.last_library_view or 'all');return end
        if kind=='home_multi_delete'then
            assert(not state.busy and not PCL151762_IMPORT,'Finish the current operation first')
            if state.open and state.view~='delete'then
                state.library_selecting=not state.library_selecting;state.selected={};state.confirm=nil;pcl151762_render(state);return
            elseif state.open and state.view=='delete'then
                state.selected={};state.confirm=nil;pcl151762_status(state,'');pcl151762_close(state)
            else
                state.active_tab_id='creative';if state.story_open then pcl151762_close(state)end
                state.selected={};pcl151762_open(state,'delete')
            end
            return
        end
        if not state.open or state.busy then return end
        if kind=='home_deleted_swords'then
            assert(state.view=='delete' and not state.confirm,'Finish the current operation first')
            if state.restore_open then
                state.restore_open=nil;pcl151762_render(state);pcl151762_status(state,'')
            else
                state.restore_page=1;state.restore_open=true
                local shown,why=pcall(render_deleted_swords,state)
                if not shown then state.restore_open=nil;pcl151762_controls(state);error(why,0)end
                pcl151762_status(state,'')
            end
            return
        end
        if state.restore_open then
            if kind=='home_restore_sword'then restore_deleted_sword(state,action.entry)
            elseif kind=='home_restore_previous' or kind=='home_restore_next'then
                state.restore_page=state.restore_page+(kind=='home_restore_next' and 1 or -1)
                render_deleted_swords(state)
            end
            return
        end
        if kind=='home_all'or kind=='home_parts' or kind=='home_blades'then pcl151762_mode(state,kind=='home_all'and 'all'or(kind=='home_parts'and 'parts'or 'blades'))
        elseif kind=='home_copy'then
            pcl151726_slot(action.code);local args={#action.code};for i=1,#action.code do args[#args+1]=action.code:byte(i)end
            assert(pcl151726_bridge().copy_word(table.unpack(args))==1,'Clipboard is busy; try again.');pcl151762_status(state,'Magic Word copied.')
        elseif kind=='home_previous' or kind=='home_next'then if not state.confirm then state.page=state.page+(kind=='home_next'and 1 or -1);pcl151762_render(state)end
        elseif kind=='home_select'then
            if not state.confirm then assert(is_valid(action.piece)and ((action.library and state.library_selecting and state.piece_entries[action.piece:GetAddress()]and (state.piece_entries[action.piece:GetAddress()].mode..':'..state.piece_entries[action.piece:GetAddress()].code)==action.id)or(not action.library and action.piece:GetAddress()==action.id)),'Selected entry changed');state.selected[action.id]=not state.selected[action.id]or nil;pcl151762_controls(state)end
        elseif kind=='home_select_all'then if not state.confirm then for _,item in ipairs(state.library_selecting and state.library_items or state.inventory or {})do state.selected[item.id]=true end;pcl151762_controls(state)end
        elseif kind=='home_clear'then if not state.confirm then state.selected={};pcl151762_controls(state)end
        elseif kind=='home_delete'then if state.library_selecting then pcl151762_library_delete(state)elseif state.confirm then pcl151762_commit_delete(state)else pcl151762_review_delete(state)end
        elseif kind=='home_cancel_confirm'then state.confirm=nil;pcl151762_status(state,'');pcl151762_controls(state)
        elseif kind=='home_import_form'then if not PCL151762_IMPORT then state.form:SetVisibility(0);state.input:SetText(pcl15171_to_text(''));state.input:SetKeyboardFocus()end
        elseif kind=='home_cancel_import'then state.form:SetVisibility(1)
        elseif kind=='home_submit'then pcl151762_start_import(state,pcl15171_from_text(state.input:GetText()))end
    end)
    if not ok then pcl151762_status(state,tostring(err))end
    return true
end
pcall(function()
    RegisterHook('/Script/Bladesong.UWCreativeMode:OnPieceDownloadFailed',function(context)
        local request=PCL151762_IMPORT;local widget=pcl15171_unwrap(context)
        if request and is_valid(widget) and widget:GetAddress()==request.service:GetAddress()then request.bridge.failed(widget:GetAddress());request.failed=true end
    end,function()end)
end)

-- Reuse the game's UItemsControl and its native Creative card template.
function pcl151762_class(widget,name)
    local class=StaticFindObject('/Script/UMG.'..name)
    return is_valid(widget) and is_valid(class) and widget:IsA(class)
end
function pcl151762_margin(value)
    return {Left=value.Left,Top=value.Top,Right=value.Right,Bottom=value.Bottom}
end
function pcl151762_slot_spec(widget)
    local parent=widget:GetParent();assert(is_valid(parent),'Native button parent unavailable')
    local slot=widget.Slot;local spec={parent=parent}
    if pcl151762_class(parent,'CanvasPanel')then
        spec.kind='canvas';local a=slot:GetAnchors();local align=slot:GetAlignment()
        spec.anchors={Minimum={X=a.Minimum.X,Y=a.Minimum.Y},Maximum={X=a.Maximum.X,Y=a.Maximum.Y}}
        spec.offsets=pcl151762_margin(slot:GetOffsets());spec.alignment={X=align.X,Y=align.Y};spec.auto=slot:GetAutoSize();spec.z=slot:GetZOrder()
    elseif pcl151762_class(parent,'ContentWidget')then spec.kind='content'
    else
        for _,entry in ipairs({{'Overlay','overlay'},{'VerticalBox','vertical'},{'HorizontalBox','horizontal'}})do
            if pcl151762_class(parent,entry[1])then spec.kind=entry[2];break end
        end
        assert(spec.kind,'Unsupported native button parent: '..safe_full_name(parent))
        spec.padding=pcl151762_margin(slot.Padding);spec.h=slot.HorizontalAlignment;spec.v=slot.VerticalAlignment
        if spec.kind~='overlay'then spec.size={Value=slot.Size.Value,SizeRule=slot.Size.SizeRule}end
    end
    return spec
end
function pcl151762_attach_slot(widget,spec)
    local parent=spec.parent;local slot
    if spec.kind=='content'then parent:SetContent(widget);return end
    if spec.kind=='canvas'then
        slot=parent:AddChildToCanvas(widget);slot:SetAnchors(spec.anchors);slot:SetOffsets(spec.offsets);slot:SetAlignment(spec.alignment);slot:SetAutoSize(spec.auto);slot:SetZOrder(spec.z);return
    elseif spec.kind=='overlay'then slot=parent:AddChildToOverlay(widget)
    elseif spec.kind=='vertical'then slot=parent:AddChildToVerticalBox(widget)
    else slot=parent:AddChildToHorizontalBox(widget)end
    slot:SetPadding(spec.padding);slot:SetHorizontalAlignment(spec.h);slot:SetVerticalAlignment(spec.v)
    if spec.size then slot:SetSize(spec.size)end
end
function pcl151762_swap_button(original,replacement)
    local spec=pcl151762_slot_spec(original)
    original:RemoveFromParent();pcl151762_attach_slot(replacement,spec)
    return {original=original,replacement=replacement,spec=spec}
end
function pcl151762_restore_swap(swap)
    if not swap then return end
    if is_valid(swap.replacement)then swap.replacement:RemoveFromParent()end
    if is_valid(swap.original) and is_valid(swap.spec.parent)then pcl151762_attach_slot(swap.original,swap.spec)end
end
-- Replace a widget without moving the title behind the card's footer.
function pcl151762_replace_ordered(original,replacement)
    local spec=pcl151762_slot_spec(original)
    local tail={}
    if spec.kind=='vertical' or spec.kind=='horizontal' or spec.kind=='overlay'then
        for index=spec.parent:GetChildIndex(original)+1,spec.parent:GetChildrenCount()-1 do
            local widget=spec.parent:GetChildAt(index)
            tail[#tail+1]={widget=widget,spec=pcl151762_slot_spec(widget)}
        end
    end
    replacement:RemoveFromParent()
    original:RemoveFromParent()
    for _,entry in ipairs(tail)do entry.widget:RemoveFromParent()end
    pcl151762_attach_slot(replacement,spec)
    for _,entry in ipairs(tail)do pcl151762_attach_slot(entry.widget,entry.spec)end
end
function pcl151762_mount_part_label(view,title)
    local stack=pcl151723_new(view,'VerticalBox')
    local label=pcl151723_new(view,'TextBlock')
    local style=title.bOverrideDefaultStyle and title.DefaultTextStyleOverride or title.DefaultTextStyle
    label:SetFont(style.Font);label:SetColorAndOpacity(style.ColorAndOpacity)
    label:SetJustification(1);label:SetRenderOpacity(.82);label:SetVisibility(1)
    pcl151762_replace_ordered(title,stack)
    local title_slot=stack:AddChildToVerticalBox(title);title_slot:SetHorizontalAlignment(0)
    local count_slot=stack:AddChildToVerticalBox(label);count_slot:SetHorizontalAlignment(0)
    count_slot:SetPadding({Left=0,Top=4,Right=0,Bottom=0})
    return {stack=stack,title=title,label=label}
end
function pcl151762_context(state)
    assert(state and PCL151762_HOME==state and pcl151762_visible(state.home),'Creative screen changed')
    local utils=StaticFindObject('/Script/Bladesong.Default__BladesongUtils');assert(is_valid(utils),'Game utilities unavailable')
    local gm,gs=utils:GetBladesongGameMode(state.home),utils:GetBladesongGameState(state.home)
    assert(is_valid(gm) and gm:IsCreativeMode() and is_valid(gs) and is_valid(gs.PieceInventory),'Open Creative mode first')
    local bound=state.home.PieceItemsCollection.BoundCollection
    local original=gs.PieceInventory
    assert(is_valid(bound) and (bound:GetAddress()==original:GetAddress() or (state.story_open and is_valid(gs.RecentStoryModeSwordsInventory)and bound:GetAddress()==gs.RecentStoryModeSwordsInventory:GetAddress())or (is_valid(state.library_collection) and bound:GetAddress()==state.library_collection:GetAddress())),'Creative inventory binding changed')
    assert(not is_valid(gs.RecentStoryModeSwordsInventory) or original:GetAddress()~=gs.RecentStoryModeSwordsInventory:GetAddress(),'Story inventory is excluded')
    return gs,original,gm,utils
end
local function remove_card_overlay(record,widget)
    if is_valid(widget)then widget:RemoveFromParent()end
    local swap=record.card_overlay
    if swap and is_valid(swap.original)then swap.original:RemoveFromParent()end
    pcl151762_restore_swap(swap)
    record.card_overlay=nil
end
function pcl151762_remove_selection_hit(record)
    remove_card_overlay(record,record.selection_hit)
    record.selection_hit=nil
end
function pcl151762_restore_cards(state)
    state.card_patch_key=nil
    for _,entry in ipairs(state.native_cards or {})do
        pcall(pcl151762_remove_selection_hit,entry)
        pcall(pcl151762_restore_swap,entry.swap)
        pcall(function()if is_valid(entry.remove)then entry.remove:SetIsInteractionEnabled(entry.remove_interaction)end end)
        pcall(function()if is_valid(entry.button)then entry.button.bApplyAlphaOnDisable=entry.apply_alpha;entry.button:SetIsInteractionEnabled(entry.interaction);entry.button:SetIsFocusable(entry.focusable);entry.button:SetRenderOpacity(entry.opacity or 1)end end)
    end
    pcl151762_forget_buttons(state.row_buttons);state.row_buttons={};state.native_cards={};state.selection_buttons={}
    for _,record in pairs(state.share_cards or {})do bmf_creative_restore_share_card(record)end
    state.share_cards=nil
end
function pcl151762_mount_selection_hit(record,hit,corner_size)
    local tree=record.view.WidgetTree
    local root=tree and tree.RootWidget
    if pcl151762_class(root,'CanvasPanel')then
        local slot=root:AddChildToCanvas(hit)
        if corner_size then
            slot:SetAnchors({Minimum={X=1,Y=0},Maximum={X=1,Y=0}})
            slot:SetAlignment({X=1,Y=0})
            slot:SetOffsets({Left=-10,Top=10,Right=corner_size,Bottom=corner_size})
        else
            slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
            slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
        end
        slot:SetZOrder(1000)
    else
        local overlay=root
        if not pcl151762_class(root,'Overlay')then
            assert(pcl151762_class(root,'ContentWidget'),'Unsupported Creative card root')
            local content=root:GetContent()
            assert(is_valid(content),'Creative card content unavailable')
            overlay=pcl151723_new(record.view,'Overlay')
            record.card_overlay=pcl151762_swap_button(content,overlay)
            local visual=overlay:AddChildToOverlay(content)
            visual:SetHorizontalAlignment(0);visual:SetVerticalAlignment(0)
        end
        local slot=overlay:AddChildToOverlay(hit)
        slot:SetHorizontalAlignment(corner_size and 3 or 0);slot:SetVerticalAlignment(corner_size and 1 or 0)
        if corner_size then slot:SetPadding({Left=0,Top=10,Right=10,Bottom=0})end
    end
end
function bmf_creative_restore_share_card(record)
    pcall(remove_card_overlay,record,record.icon)
    if is_valid(record.button)then
        pcl151762_forget_buttons({record.button})
        record.button:RemoveFromParent()
    end
end

local function share_card_icon(state,view,piece)
    local size=72
    local button=pcl151723_button(state.panel,'',0)
    button:SetStyle(state.share_style);button:SetMinDimensions(0,0)
    button:SetIsEnabled(not state.share_request and not PCL151762_IMPORT)
    local icon=pcl151723_new(view,'Image')
    icon:SetBrushFromTexture(state.share_texture,false)
    icon:SetDesiredSizeOverride({X=44,Y=44});icon:SetVisibility(3)
    local face=pcl151723_new(view,'Overlay')
    local hit=face:AddChildToOverlay(button);hit:SetHorizontalAlignment(0);hit:SetVerticalAlignment(0)
    local art=face:AddChildToOverlay(icon);art:SetHorizontalAlignment(2);art:SetVerticalAlignment(2)
    local box=pcl151723_new(view,'SizeBox')
    box:SetWidthOverride(size);box:SetHeightOverride(size);box:SetContent(face)
    local record={piece=piece:GetAddress(),view=view,button=button,icon=box}
    local mounted,why=pcall(pcl151762_mount_selection_hit,record,box,size)
    if not mounted then bmf_creative_restore_share_card(record);error(why,0)end
    pcl15171_bind_button(button,{kind='home_share',home_state=state,panel=state.panel,piece=piece,view=view})
    return record
end

function bmf_creative_update_share_cards(state)
    if not is_valid(state.share_style)then
        state.share_style=pcl15174_load_object('/Game/UI/Style/ButtonStyle_Round.ButtonStyle_Round_C')
    end
    if not is_valid(state.share_texture)then
        state.share_texture=pcl15174_load_object('/Game/UI/ForgeMode/Icons/T_SwordmakingFeatureIcon_Share.T_SwordmakingFeatureIcon_Share')
    end
    assert(is_valid(state.share_style) and is_valid(state.share_texture),'Native share icon assets unavailable')
    local control=state.home.PieceItemsCollection
    local cards=state.share_cards or {}
    state.share_cards=cards
    local visible={}
    for index=0,control.ItemPanel:GetChildrenCount()-1 do
        local view=control:GetChildAt(index)
        local piece=is_valid(view) and view.BoundPiece
        if is_valid(piece) and is_valid(view.RemoveButton)then
            local id,address=view:GetAddress(),piece:GetAddress()
            visible[id]=true
            local record=cards[id]
            if record and record.piece~=address then
                bmf_creative_restore_share_card(record)
                record=nil;cards[id]=nil
            end
            if not record then
                cards[id]=share_card_icon(state,view,piece)
            end
        end
    end
    for id,record in pairs(cards)do
        if not visible[id]then bmf_creative_restore_share_card(record);cards[id]=nil end
    end
end

function bmf_creative_queue_share_cards(state)
    if not state.share_bridge or state.share_refresh_queued then return end
    state.share_refresh_queued=true
    pcl15179_schedule(1,function()
        state.share_refresh_queued=false
        if PCL151762_HOME==state and pcl151762_visible(state.home) and not state.open and not state.story_open then
            local ok,err=pcall(bmf_creative_update_share_cards,state)
            if not ok then log('BMF_CREATIVE_SHARE_CARDS_UNAVAILABLE '..tostring(err))end
        end
    end)
end

function pcl151762_patch_cards(state)
    if not state.open or state.patching then return end
    local control=state.home.PieceItemsCollection
    local identity={state.view,tostring(state.library_selecting)}
    for i=0,control.ItemPanel:GetChildrenCount()-1 do
     local view=control:GetChildAt(i);local piece=is_valid(view)and view.BoundPiece
     identity[#identity+1]=is_valid(view)and tostring(view:GetAddress())or '?'
     identity[#identity+1]=is_valid(piece)and tostring(piece:GetAddress())or '?'
    end
    local patch_key=table.concat(identity,':')
    if state.card_patch_key==patch_key then return end
    state.patching=true
    local ok,err=pcall(function()
        pcl151762_restore_cards(state)
        state.rendering_rows=true
        local models=state.home.PieceItemsCollection.InstantiatedViewModels
        local key_by_view={}
        models:ForEach(function(key,value)
            local view=pcl151114_unwrap(value)
            if is_valid(view)then key_by_view[view:GetAddress()]=pcl151114_unwrap(key)end
        end)
        -- The map can retain detached models from the previous collection.
        -- Only the views actually displayed by the existing ItemPanel are cards.
        local control=state.home.PieceItemsCollection
        for index=0,control.ItemPanel:GetChildrenCount()-1 do
            local view=control:GetChildAt(index)
            local piece=is_valid(view)and view.BoundPiece or nil
            local key_piece=is_valid(view)and key_by_view[view:GetAddress()]or nil
            if not is_valid(piece)then piece=key_piece end
            assert(is_valid(piece)and is_valid(view),'Native card data unavailable')
            local button,remove=view.Button,view.RemoveButton
            assert(is_valid(button)and is_valid(remove),'Native Creative card controls unavailable')
            local code=state.piece_codes and (state.piece_codes[piece:GetAddress()]or (is_valid(key_piece)and state.piece_codes[key_piece:GetAddress()]))
            local record={code=code,piece=piece,button=button,apply_alpha=button.bApplyAlphaOnDisable,opacity=button:GetRenderOpacity(),interaction=button:IsInteractionEnabled(),focusable=button:GetIsFocusable(),view=view,remove=remove,remove_interaction=remove:IsInteractionEnabled()}
            state.native_cards[#state.native_cards+1]=record
            button.bApplyAlphaOnDisable=false;button:SetIsInteractionEnabled(false);button:SetIsFocusable(false);button:SetRenderOpacity(1);remove:SetIsInteractionEnabled(false)
        end
        -- Disable every stock card action before replacing individual controls.
        -- A layout mismatch must leave the entire library unable to open Forge.
        for _,record in ipairs(state.native_cards)do
            local id=record.piece:GetAddress();local code=record.code
            local replacement
            if state.view=='delete'or state.library_selecting then
                if state.library_selecting then local entry=state.piece_entries[record.piece:GetAddress()];id=entry.mode..':'..entry.code end
                local action={id=id,piece=record.piece,library=state.library_selecting}
                replacement=pcl151762_button(state,nil,'[ ] Select','home_select',action)
                local hit=pcl151762_button(state,nil,'','home_select',action)
                record.selection_hit=hit
                hit:SetStyle(pcl151762_transparent_style())
                pcl151762_remove_native_chrome(hit)
                hit:SetRenderOpacity(.001);hit:SetMinDimensions(0,0)
                state.selection_buttons[id]={label=replacement,hit=hit}
            else
                assert(code,'Unknown library card data for '..safe_full_name(record.piece))
                state.view_codes=state.view_codes or {};state.view_codes[record.view:GetAddress()]=code
                replacement=pcl151762_button(state,nil,'Copy Magic Word','home_copy',{code=code})
                local preview=(state.piece_previews and state.piece_previews[record.piece:GetAddress()])or PCL151724_PREVIEWS[code]
                if preview and is_valid(preview.texture)and is_valid(record.view.Image)then
                    record.view.Image:SetVisibility(0);record.view.Image:SetBrushFromTexture(preview.texture,true);pcl151751_image_tooltip(state.panel,record.view.Image,preview.texture)
                end
            end
            record.swap=pcl151762_swap_button(record.remove,replacement)
            if is_valid(record.selection_hit)then
                local mounted,why=pcall(pcl151762_mount_selection_hit,record,record.selection_hit)
                if mounted then
                    replacement:SetVisibility(3)
                else
                    pcl151762_remove_selection_hit(record)
                    state.selection_buttons[id].hit=replacement
                    log('BMF_CARD_SELECTION_HIT_UNAVAILABLE '..tostring(why))
                end
            end
        end
        state.rendering_rows=false;pcl151762_controls(state)
    end)
    state.rendering_rows=false;state.patching=false
    if ok then state.card_patch_key=patch_key else pcl151762_status(state,'Card update stopped: '..tostring(err))end
end
function pcl151762_controls(state)
    local deleting=state.open and (state.view=='delete'or state.library_selecting);local locked=state.busy or state.confirm~=nil
    local restoring=state.open and state.view=='delete' and state.restore_open
    local creative_busy=(PCL151762_IMPORT and PCL151762_IMPORT.mode=='creative') or state.share_request
    for _,button in ipairs({state.all,state.parts,state.blades})do pcl151762_action_visibility(state,button,state.open and not deleting and not state.story_open and 0 or 1);button:SetIsEnabled(not PCL151762_IMPORT and not locked)end
    for _,button in ipairs({state.select_all,state.clear,state.remove})do pcl151762_action_visibility(state,button,deleting and not restoring and 0 or 1);button:SetIsEnabled(not locked)end
    pcl151762_action_visibility(state,state.cancel_confirm,deleting and state.confirm and 0 or 1)
    if is_valid(state.deleted_swords)then
        pcl151762_action_visibility(state,state.deleted_swords,state.open and state.view=='delete' and not state.confirm and 0 or 1)
        pcl151762_action_caption(state,state.deleted_swords,restoring and 'Back to multi-delete' or 'Deleted swords')
        state.deleted_swords:SetIsEnabled(not locked)
        pcl151762_action_visibility(state,state.restore_previous,restoring and state.restore_pages>1 and 0 or 1)
        pcl151762_action_visibility(state,state.restore_next,restoring and state.restore_pages>1 and 0 or 1)
        state.restore_previous:SetIsEnabled(restoring and state.restore_page>1 or false)
        state.restore_next:SetIsEnabled(restoring and state.restore_page<state.restore_pages or false)
    end
    if is_valid(state.restore_panel)then
        state.restore_panel:SetVisibility(restoring and 0 or 1)
        if restoring and state.restore_content_visibility==nil then
            state.restore_content_visibility=state.frame_content:GetVisibility();state.frame_content:SetVisibility(1)
        elseif not restoring and state.restore_content_visibility~=nil then
            state.frame_content:SetVisibility(state.restore_content_visibility);state.restore_content_visibility=nil
        end
    end
    if is_valid(state.tools)then state.tools:SetVisibility((state.open or (not state.story_open and is_valid(state.message) and state.message:GetVisibility()==0)) and 0 or 1)end
    local n=pcl151762_selected_count(state)
    pcl151762_action_caption(state,state.remove,state.confirm and ('Confirm delete '..n)or ('Delete selected ('..n..')'))
    state.remove:SetIsEnabled(not state.busy and n>0)
    if is_valid(state.exit_button)then state.exit_button:SetIsEnabled(not locked and not PCL151762_IMPORT and not state.share_request)end
    state.close:SetIsEnabled(not state.busy and not creative_busy);if is_valid(state.nav_library)then state.nav_library:SetIsEnabled(not locked and not PCL151762_IMPORT and not state.share_request)end
    pcl151762_action_opacity(state,state.close,(not state.open or deleting)and 1 or .40)
    pcl151762_action_opacity(state,state.nav_library,state.open and not deleting and 1 or .40)
    state.tab_opacity_dirty=true
    if is_valid(state.all)then pcl151762_action_opacity(state,state.all,state.view=='all'and 1 or .40)end
    pcl151762_action_opacity(state,state.parts,state.view=='parts'and 1 or .40);pcl151762_action_opacity(state,state.blades,state.view=='blades'and 1 or .40)
    pcl151762_magic_footer_visibility(state)
    state.nav_delete:SetIsEnabled(not state.busy and not PCL151762_IMPORT and not state.share_request and not state.story_open and not state.folder_page)
    for _,stroke in ipairs(state.trash_strokes or {})do stroke:SetVisibility(deleting and 1 or 3)end
    for _,stroke in ipairs(state.cancel_strokes or {})do stroke:SetVisibility(deleting and 3 or 1)end
    state.nav_delete:SetToolTipText(pcl15171_to_text(''))
    pcl151762_action_opacity(state,state.nav_delete,state.story_open and .40 or 1)
    pcl151762_update_folder_tabs(state)
    if is_valid(state.import_submit)then state.import_submit:SetIsEnabled(not locked and not PCL151762_IMPORT and not state.share_request)end
    if is_valid(state.conjure_submit)then state.conjure_submit:SetIsEnabled(not creative_busy)end
    if is_valid(state.auto_load_button)then
        pcl151762_action_caption(state,state.auto_load_button,BMF_CREATIVE_AUTO_LOAD and 'Auto-load: On' or 'Auto-load: Off')
        state.auto_load_button:SetIsEnabled(not creative_busy)
    end
    for _,record in pairs(state.share_cards or {})do
        if is_valid(record.button)then record.button:SetIsEnabled(not creative_busy)end
    end
    for id,selection in pairs(state.selection_buttons or {})do
        selection.label:SetCaption(pcl15171_to_text(state.selected[id]and '[x] Selected'or '[ ] Select'))
        selection.hit:SetIsEnabled(not locked)
    end
end
local function restore_creative_conjure(state)
    pcl151762_restore_swap(state.conjure_swap)
    state.conjure_swap=nil
end

local function mount_creative_conjure(state)
    if not state.download_bridge or not state.download_face or state.conjure_swap then return end
    if not is_valid(state.conjure_submit)then
        state.conjure_submit=pcl151762_button(state,nil,'Conjure','home_conjure')
        pcl151762_remove_native_chrome(state.conjure_submit)
        state.conjure_submit:SetRenderOpacity(.001)
    end
    state.conjure_swap=pcl151762_swap_button(state.home.DownloadButton,state.conjure_submit)
end

function pcl151762_native_view(state,show)
    if show then
        if state.download_face then state.download_face.widget:SetVisibility(0);state.download_face.label:SetText(pcl15171_to_text('Conjure'))end
        if state.story_open then state.story_open=false;state.home.PieceItemsCollection.ItemTemplate=state.creative_template end
        pcl151762_restore_cards(state)
        if is_valid(state.original_collection)then state.home.PieceItemsCollection:Bind(state.original_collection)end
        pcl151762_refresh_part_counts(state)
        pcl151762_restore_swap(state.import_swap);state.import_swap=nil
        if state.download_interaction~=nil then state.home.DownloadButton:SetIsInteractionEnabled(state.download_interaction);state.home.DownloadButton:SetIsFocusable(state.download_focusable)end
        if is_valid(state.import_submit)then state.import_submit:RemoveFromParent();state.import_submit:SetVisibility(1)end
        for name,visibility in pairs(state.native_visibility or {})do local widget=state.home[name];if is_valid(widget)then widget:SetVisibility(visibility)end end
        if state.original_heading then state.heading:SetText(state.original_heading)end
        if PCL151762_HOME==state then mount_creative_conjure(state);bmf_creative_queue_share_cards(state)else restore_creative_conjure(state)end
    else
        restore_creative_conjure(state)
        if state.download_face then state.download_face.widget:SetVisibility(0);if state.view=='delete'then state.download_face.label:SetText(pcl15171_to_text('Conjure'))end end
        if state.view=='delete'and state.import_swap then pcl151762_restore_swap(state.import_swap);state.import_swap=nil;state.import_submit:SetVisibility(1)end
        for _,name in ipairs({'DownloadButton','MagicWordTextBox'})do
            local widget=state.home[name]
            if is_valid(widget)then
                if state.native_visibility[name]==nil then state.native_visibility[name]=widget:GetVisibility()end
                widget:SetVisibility(state.native_visibility[name])
                if state.view=='delete'and name=='DownloadButton'and state.download_interaction~=nil then widget:SetIsInteractionEnabled(state.download_interaction);widget:SetIsFocusable(state.download_focusable)end
            end
        end
        if state.view~='delete' and not state.import_swap then
            if state.download_interaction==nil then state.download_interaction=state.home.DownloadButton:IsInteractionEnabled();state.download_focusable=state.home.DownloadButton:GetIsFocusable()end
            state.home.DownloadButton:SetIsInteractionEnabled(false);state.home.DownloadButton:SetIsFocusable(false)
            state.import_submit=pcl151762_button(state,nil,'Add to library','home_submit');pcl151762_remove_native_chrome(state.import_submit)
            if state.download_face then state.import_submit:SetRenderOpacity(.001);state.download_face.label:SetText(pcl15171_to_text('Add to library'))end
            state.import_swap=pcl151762_swap_button(state.home.DownloadButton,state.import_submit)
        end
    end
end
function pcl151762_render(state)
    pcl151762_restore_cards(state)
    local _,original=pcl151762_context(state);state.original_collection=original
    local control=state.home.PieceItemsCollection
    if state.view=='delete'then
        state.inventory,state.fingerprint=pcl151762_snapshot(state)
        state.heading:SetText(pcl15171_to_text('CREATIVE MODE SWORDS / MULTI-DELETE'))
        control:Bind(original)
    else
        local entries=pcl151762_display_entries(state)
        local fingerprint={};for _,entry in ipairs(entries)do fingerprint[#fingerprint+1]=entry.mode..':'..#entry.code..':'..entry.code..':'..#entry.name..':'..entry.name end
        fingerprint=table.concat(fingerprint,'\n')
        state.collection_cache=state.collection_cache or {};local cached=state.collection_cache[state.view]
        if cached and cached.fingerprint==fingerprint and is_valid(cached.collection)then
         state.library_collection=cached.collection;state.piece_codes=cached.codes;state.view_codes={};state.piece_entries=cached.entries;state.library_items=cached.items;state.piece_previews=cached.previews
        else
         local collection=StaticConstructObject(StaticFindObject('/Script/Bladesong.ObservableCollection'),state.home);pcl151731_fresh(collection)
         assert(is_valid(collection),'Library display collection unavailable')
         local piececlass=StaticFindObject('/Script/Bladesong.Piece');assert(is_valid(piececlass),'Library display data unavailable')
         state.piece_codes={};state.view_codes={};state.piece_previews={};state.piece_entries={};state.library_items={};state.library_collection=collection
         for _,entry in ipairs(entries)do
          local code=entry.code;local piece=StaticConstructObject(piececlass,collection);pcl151731_fresh(piece);assert(is_valid(piece),'Library display entry unavailable')
          piece.Name=pcl15171_to_text(entry.name);state.piece_codes[piece:GetAddress()]=code;state.piece_entries[piece:GetAddress()]=entry
          state.library_items[#state.library_items+1]={id=entry.mode..':'..code,code=code,mode=entry.mode};state.piece_previews[piece:GetAddress()]=entry.preview
          collection:AddObject(piece)
         end
         state.collection_cache[state.view]={fingerprint=fingerprint,collection=collection,codes=state.piece_codes,entries=state.piece_entries,items=state.library_items,previews=state.piece_previews}
        end
        for address,entry in pairs(state.piece_entries)do
         state.piece_previews[address]=state.preview_cache and state.preview_cache[entry.mode]and state.preview_cache[entry.mode][entry.code]or entry.preview
        end
        pcl151762_queue_previews(state,entries)
        state.heading:SetText(pcl15171_to_text('PRECONSTRUCTION LIBRARY / '..state.view:upper()))
        state.patching=true
        local bound,why=pcall(function()control:Bind(state.library_collection)end)
        state.patching=false;assert(bound,why)
    end
    pcl151762_patch_cards(state);pcl151762_controls(state);pcl151762_refresh_part_counts(state)
    pcl15179_schedule(1,function()if PCL151762_HOME==state then pcl151762_refresh_native_images(state)end end)
end
function pcl151762_open(state,mode)
    local started=os.clock()
    if state.story_open then pcl151762_close(state)end
    pcl151762_context(state);state.open=true
    if PCL151762_IMPORT then mode=PCL151762_IMPORT.mode else pcl151762_mode(state,mode)end
    pcl151762_native_view(state,false);pcl151762_input(state,true)
    log('BMF_LIBRARY_OPEN_MS '..math.floor((os.clock()-started)*1000)..' view='..tostring(state.view))
end
function pcl151762_close(state)
    if state.busy then return end
    state.open=false;state.confirm=nil;state.library_selecting=nil;state.restore_open=nil;state.selected={};pcl151762_native_view(state,true);state.form:SetVisibility(1);pcl151762_controls(state);pcl151762_input(state,false)
end
function pcl151762_create_home(home)
    local toolbar=pcl15171_create_widget(home,PCL15171_ENTRY_CLASS_OBJ);assert(is_valid(toolbar),'Creative toolbar unavailable')
    local reference={LeaveForgeModeButton=home.DownloadButton,AbilityHistoryPlaceholderText=home.PieceItemsCollectionHeadline}
    assert(is_valid(reference.LeaveForgeModeButton)and is_valid(reference.AbilityHistoryPlaceholderText),'Creative styles unavailable')
    local state={home=home,catalogue=home,panel=home,toolbar=toolbar,buttons={},row_buttons={},selected={},native_cards={},native_visibility={},view=PCL151761_MODE,open=false}
    local download_ok,download=pcall(bmf_creative_download_bridge)
    if download_ok then state.download_bridge=download end
    local share_ok,share=pcall(bmf_creative_share_bridge)
    if share_ok then state.share_bridge=share end
    PCL151762_HOME=state;PCL151723_UI[home:GetAddress()]={reference=reference,controls={}}
    state.heading=home.PieceItemsCollectionHeadline;state.original_heading=state.heading:GetText();state.input=home.MagicWordTextBox
    local root=pcl15171_widget_by_name(toolbar,'PCL_EntryRoot');root:SetWidthOverride(1200);root:SetMaxDesiredWidth(1200)
    local body=pcl151723_new(home,'VerticalBox');root:SetContent(body)
    local navigation=pcl151723_new(home,'CanvasPanel')
    state.folder_tabs={}
    local tab_width=0
    for _,definition in ipairs(PCL_FOLDER_TABS.list())do
        local button=pcl151762_folder_tab(state,navigation,definition.label,'home_folder_tab',tab_width,definition)
        if definition.id=='creative'then state.close=button elseif definition.id=='preconstruction'then state.nav_library=button end
        tab_width=tab_width+definition.width
    end
    root:SetWidthOverride(tab_width);root:SetMaxDesiredWidth(tab_width)
    pcl151762_create_delete_action(state)
    local tabbox=pcl151723_new(home,'SizeBox');tabbox:SetHeightOverride(80);tabbox:SetContent(navigation)
    pcl151723_vadd(body,tabbox,0,0)
    local controls=pcl151723_new(home,'HorizontalBox')
    state.all=pcl151762_outline_action(state,controls,'All','home_all',180)
    state.parts=pcl151762_outline_action(state,controls,'Parts','home_parts',180);state.blades=pcl151762_outline_action(state,controls,'Blades','home_blades',180)
    state.select_all=pcl151762_outline_action(state,controls,'Select all','home_select_all',210);state.clear=pcl151762_outline_action(state,controls,'Clear selection','home_clear',260)
    state.remove=pcl151762_outline_action(state,controls,'Delete selected (0)','home_delete',340);state.cancel_confirm=pcl151762_outline_action(state,controls,'Cancel review','home_cancel_confirm',260)
    state.deleted_swords=pcl151762_outline_action(state,controls,'Deleted swords','home_deleted_swords',270)
    state.restore_previous=pcl151762_outline_action(state,controls,'Previous','home_restore_previous',160)
    state.restore_next=pcl151762_outline_action(state,controls,'Next','home_restore_next',160)
    local tools=pcl15171_create_widget(home,PCL15171_ENTRY_CLASS_OBJ);state.tools=tools
    local toolsroot=pcl15171_widget_by_name(tools,'PCL_EntryRoot');toolsroot:SetWidthOverride(1200);toolsroot:SetMaxDesiredWidth(1200)
    local toolsbody=pcl151723_new(home,'VerticalBox');toolsroot:SetContent(toolsbody)
    pcl151723_vadd(toolsbody,controls,0,4)
    state.message=pcl151723_label(home,'',20,false);pcl151723_vadd(toolsbody,state.message,0,0)
    state.form=pcl151723_label(home,'Enter a Magic Word in the existing field below, then choose Add to library.',20,false);state.form:SetVisibility(1);pcl151723_vadd(toolsbody,state.form,0,0)
    state.hidden=pcl151723_new(home,'VerticalBox');state.hidden:SetVisibility(1);pcl151723_vadd(body,state.hidden,0,0)
    tools:SetVisibility(1)
    state.heading_opacity=state.heading:GetRenderOpacity();state.heading_visibility=state.heading:GetVisibility();state.heading:SetVisibility(2)
    toolbar:AddToViewport(91);toolbar:SetDesiredSizeInViewport({X=1200,Y=84});toolbar:SetPositionInViewport({X=0,Y=0},false);toolbar:SetAnchorsInViewport({Minimum={X=.10,Y=.035},Maximum={X=.10,Y=.035}});toolbar:SetAlignmentInViewport({X=0,Y=0})
    pcl151762_controls(state);pcl151762_mount_folder_tabs(state);pcall(pcl151762_align_toolbar,state)
    pcl151762_refresh_part_counts(state)
    bmf_creative_queue_share_cards(state)
    if BMF_CREATIVE_HAS_PROVIDER then
     pcl15179_schedule(1,function()
      if PCL151762_HOME~=state then return end
      local view=state.view;state.view='all';local entries=pcl151762_display_entries(state);state.view=view
      pcl151762_queue_previews(state,entries)
     end)
    end
    log('PCL15_17_62_CREATIVE_TOOLS_READY native_grid=true separate_library_collection=true story_unchanged=true')
    return state
end
function pcl151762_cleanup_home()
    local state=PCL151762_HOME;if not state then return end
    PCL151762_HOME=nil
    clear_folder_page(state)
    if state.restore_content_visibility~=nil and is_valid(state.frame_content)then
        pcall(function()state.frame_content:SetVisibility(state.restore_content_visibility)end)
    end
    pcl151762_forget_buttons(state.restore_buttons)
    for _,entry in pairs(state.part_labels or {})do
        if entry and is_valid(entry.stack) and is_valid(entry.title)then
            pcall(pcl151762_replace_ordered,entry.stack,entry.title)
        end
    end
    state.part_labels=nil
    for _,key in ipairs({'forge_viewport','toolbar','tools','delete_toolbar'}) do
        local widget=state[key]
        if is_valid(widget) then
            pcall(function() widget:SetVisibility(1);widget:RemoveFromParent() end)
        end
    end
    local request=PCL151762_IMPORT
    if request and request.state==state then PCL151762_IMPORT=nil;pcall(request.bridge.cancel) end
    if state.share_request then pcall(finish_creative_share,state,state.share_request,'')end
    state.open=false;pcall(pcl151762_native_view,state,true);pcall(pcl151762_input,state,nil)
    local restored,err=pcall(pcl151762_restore_home_layout,state)
    if not restored then log('PCL15_17_62_HOME_RESTORE_ERROR '..tostring(err)) end
    pcl151762_forget_buttons(state.buttons);pcl151762_forget_buttons(state.row_buttons)
    if is_valid(state.toolbar)then state.toolbar:RemoveFromParent()end
    if is_valid(state.section_heading)then state.section_heading:SetVisibility(state.section_heading_visibility or 0)end
    if state.section_layout and is_valid(state.section_layout.widget)then
        local entry=state.section_layout
        if entry.spec.padding then entry.widget.Slot:SetPadding(entry.spec.padding);if entry.spec.size then entry.widget.Slot:SetSize(entry.spec.size)end elseif entry.spec.kind=='canvas'then entry.widget.Slot:SetAnchors(entry.spec.anchors);entry.widget.Slot:SetOffsets(entry.spec.offsets)end
    end
    if state.search_swap then
        if is_valid(state.search_swap.original)then state.search_swap.original:RemoveFromParent()end
        pcall(pcl151762_restore_swap,state.search_swap)
    end
    if state.frame_content and state.frame_swap and is_valid(state.frame_swap.original)then
        state.frame_content:RemoveFromParent();state.frame_swap.original:SetContent(state.frame_content)
    end
    if state.frame_swap then
        if is_valid(state.frame_swap.original)then state.frame_swap.original:RemoveFromParent()end
        pcall(pcl151762_restore_swap,state.frame_swap)
    end
    if is_valid(state.tools)then state.tools:RemoveFromParent()end
    if is_valid(state.delete_toolbar)then state.delete_toolbar:RemoveFromParent()end
    if is_valid(state.heading)then state.heading:SetRenderOpacity(state.heading_opacity or 1);state.heading:SetVisibility(state.heading_visibility or 0)end
    if is_valid(state.home) then PCL151723_UI[state.home:GetAddress()]=nil end
end
function pcl151762_native_changed(context)
    local state=PCL151762_HOME;if not state or state.patching then return end
    local control=pcl15171_unwrap(context)
    if is_valid(control)and control:GetAddress()==state.home.PieceItemsCollection:GetAddress()then
        if state.open then pcl151762_patch_cards(state)else bmf_creative_queue_share_cards(state)end
        pcl151762_refresh_part_counts(state)
    end
end
function pcl151762_install_native_grid_hooks()
for _,path in ipairs({'/Script/Bladesong.ItemsControl:OnBound','/Script/Bladesong.UWPieceInventory:SetFilter'})do
    local ok,err=pcall(function()RegisterHook(path,function()end,pcl151762_native_changed)end)
    log('PCL15_17_62_NATIVE_GRID_HOOK path='..path..' installed='..tostring(ok)..(not ok and (' error='..tostring(err))or ''))
end
end
pcl151762_install_native_grid_hooks()

function pcl151762_refresh_native_images(state)
    if not state or not state.open or state.view=='delete'then return end
    state.home.PieceItemsCollection.InstantiatedViewModels:ForEach(function(_,value)
        local view=pcl151114_unwrap(value);local piece=is_valid(view)and view.BoundPiece or nil
        if not is_valid(piece)then return end
        local code=(state.piece_codes and state.piece_codes[piece:GetAddress()])or (state.view_codes and state.view_codes[view:GetAddress()])
        local preview=(is_valid(piece)and state.piece_previews and state.piece_previews[piece:GetAddress()])or(code and PCL151724_PREVIEWS[code])
        if preview and is_valid(preview.texture)and is_valid(view.Image)then view.Image:SetVisibility(0);view.Image:SetBrushFromTexture(preview.texture,true)end
    end)
end
pcall(function()
    RegisterHook('/Script/Bladesong.ViewModel:NotifyChanged',function()end,function(context)
        local state=PCL151762_HOME
        if state and state.open and state.view~='delete'then
            local view=pcl151114_unwrap(context);local piece=is_valid(view)and view.BoundPiece or nil
            local code=(is_valid(piece)and state.piece_codes and state.piece_codes[piece:GetAddress()])or (is_valid(view)and state.view_codes and state.view_codes[view:GetAddress()])
            local preview=(is_valid(piece)and state.piece_previews and state.piece_previews[piece:GetAddress()])or(code and PCL151724_PREVIEWS[code])
            if preview and is_valid(preview.texture)and is_valid(view.Image)then view.Image:SetVisibility(0);view.Image:SetBrushFromTexture(preview.texture,true)end
        end
    end)
end)

-- Follow the existing menu heading instead of floating at the top of the screen.
function pcl151762_align_toolbar(state)
    state.heading:SetVisibility(2)
    pcl151762_position_forge(state)
    if is_valid(state.section_heading)then state.section_heading:SetVisibility(1)end
end

-- Folder lips share the native panel's upper rule. Only the selected lip opens
-- into the panel; the others retain a bottom rule and sit eighteen units lower.
function pcl151762_tab_rect(state,parent,x,y,w,h,color,angle)
    local rect=pcl151723_new(state.home,'Border');rect:SetBrushColor(color);rect:SetVisibility(3)
    if state.forge_canvas and parent==state.forge_canvas then
        local list=color.R<.05 and state.forge_faces or state.forge_rules;list[#list+1]=rect
    end
    local slot=parent:AddChildToCanvas(rect);slot:SetPosition({X=x,Y=y});slot:SetSize({X=w,Y=h})
    if angle then rect:SetRenderTransformPivot({X=0,Y=0});rect:SetRenderTransformAngle(angle)end
    return rect,slot
end
function pcl151762_folder_tab(state,parent,caption,kind,x,definition)
    local width=definition and definition.width or 400
    local canvas=pcl151723_new(state.home,'CanvasPanel');local slot=parent:AddChildToCanvas(canvas)
    slot:SetPosition({X=x,Y=18});slot:SetSize({X=width,Y=62})
    local bg={R=.008,G=.008,B=.006,A=1};local edge={R=.20,G=.19,B=.13,A=1}
    -- Fill the entire chamfered cap, including the triangles under both slopes.
    for y=0,18,2 do pcl151762_tab_rect(state,canvas,20-y,y,width-40+2*y,2,bg)end
    local fill,fill_slot=pcl151762_tab_rect(state,canvas,0,20,width,42,bg)
    pcl151762_tab_rect(state,canvas,20,0,width-40,2,edge)
    pcl151762_tab_rect(state,canvas,0,20,29,2,edge,-45)
    pcl151762_tab_rect(state,canvas,width-20,0,29,2,edge,45)
    local left,left_slot=pcl151762_tab_rect(state,canvas,0,20,2,42,edge)
    local right,right_slot=pcl151762_tab_rect(state,canvas,width-2,20,2,42,edge)
    local bottom,bottom_slot=pcl151762_tab_rect(state,canvas,0,60,width,2,edge)
    local button,visual=pcl151762_visual_action(state,caption,kind,definition and {tab_id=definition.id}or nil)
    state.action_visuals[button:GetAddress()].folder_tab=true
    local button_slot=canvas:AddChildToCanvas(visual);button_slot:SetPosition({X=0,Y=0});button_slot:SetSize({X=width,Y=62})
    state.folder_tabs[#state.folder_tabs+1]={kind=kind,id=definition and definition.id,width=width,x=x,slot=slot,fill=fill_slot,left=left_slot,right=right_slot,bottom=bottom,bottom_slot=bottom_slot,button=button,button_slot=button_slot}
    return button
end
function pcl151762_update_folder_tabs(state)
    local active=(not state.open or state.view=='delete')and 'home_close'or 'home_libraries'
    for _,tab in ipairs(state.folder_tabs or {})do
        local selected=tab.id and PCL_FOLDER_TABS.is_active(tab.id,state)or(not tab.id and tab.kind==active)
        local hovered=is_valid(tab.button)and tab.button:IsHovered()
        local height=selected and 80 or(hovered and 64 or 54);local width=tab.width or 400
        if state.tab_opacity_dirty or tab.drawn_height~=height or tab.drawn_selected~=selected then
            tab.drawn_height=height;tab.drawn_selected=selected
            tab.slot:SetPosition({X=tab.x or(tab.kind=='home_close'and 0 or(tab.kind=='home_libraries'and 400 or 800)),Y=80-height})
            tab.slot:SetSize({X=width,Y=height})
            tab.fill:SetSize({X=width,Y=height-18});tab.left:SetSize({X=2,Y=height-20});tab.right:SetSize({X=2,Y=height-20})
            tab.bottom_slot:SetPosition({X=0,Y=height-2});tab.bottom:SetVisibility(selected and 1 or 3)
            tab.button_slot:SetPosition({X=0,Y=0});tab.button_slot:SetSize({X=width,Y=height})
            pcl151762_action_opacity(state,tab.button,selected and 1 or(hovered and .70 or .40))
        end
    end
    state.tab_opacity_dirty=false
end

function pcl151762_create_delete_action(state)
    local widget=pcl15171_create_widget(state.home,PCL15171_ENTRY_CLASS_OBJ);state.delete_toolbar=widget
    local root=pcl15171_widget_by_name(widget,'PCL_EntryRoot');root:SetWidthOverride(84);root:SetMaxDesiredWidth(84);root:SetHeightOverride(80)
    local canvas=pcl151723_new(state.home,'CanvasPanel');root:SetContent(canvas)
    state.nav_delete=pcl151762_text_action(state,nil,'','home_multi_delete');state.nav_delete:SetToolTipText(pcl15171_to_text(''))
    local hit=canvas:AddChildToCanvas(state.action_visuals[state.nav_delete:GetAddress()].widget);hit:SetPosition({X=0,Y=24});hit:SetSize({X=84,Y=56})
    local bg={R=.008,G=.008,B=.006,A=1};local edge={R=.20,G=.19,B=.13,A=1};local ink={R=.56,G=.51,B=.35,A=1}
    -- Decorative, non-interactive strokes stay above the transparent native hit area.
    pcl151762_tab_rect(state,canvas,12,24,60,2,edge);pcl151762_tab_rect(state,canvas,0,36,17,2,edge,-45);pcl151762_tab_rect(state,canvas,72,24,17,2,edge,45)
    pcl151762_tab_rect(state,canvas,0,36,2,44,edge);pcl151762_tab_rect(state,canvas,82,36,2,44,edge)
    state.trash_strokes={};state.cancel_strokes={}
    for _,line in ipairs({{28,44,28,2},{35,39,14,2},{35,39,2,6},{47,39,2,6},{31,48,2,21},{51,48,2,21},{31,68,22,2},{38,52,2,12},{44,52,2,12}})do
        state.trash_strokes[#state.trash_strokes+1]=pcl151762_tab_rect(state,canvas,line[1],line[2],line[3],line[4],ink)
    end
    for _,angle in ipairs({45,-45})do
        local stroke=pcl151762_tab_rect(state,canvas,25,54,34,2,ink,angle);stroke:SetRenderTransformPivot({X=.5,Y=.5});stroke:SetVisibility(1);state.cancel_strokes[#state.cancel_strokes+1]=stroke
    end
end

-- Attach the lips to the actual native frame, so viewport scaling or a later
-- native layout pass cannot open a gap between the tabs and the panel.
function pcl151762_mount_folder_tabs(state)
    local frame=state.home.PieceItemsCollection:GetParent()
    for _=1,24 do
        if not is_valid(frame)then break end
        if pcl151762_class(frame,'Border')then break end
        frame=frame:GetParent()
    end
    assert(is_valid(frame)and pcl151762_class(frame,'Border'),'Native library frame unavailable for folder tabs')
    local section=frame:GetOuter():GetOuter()
    if is_valid(section)and is_valid(section.HeadlineText)then
        state.section_heading=section.HeadlineText;state.section_heading_visibility=section.HeadlineText:GetVisibility();section.HeadlineText:SetVisibility(1)
        local spec=pcl151762_slot_spec(section);state.section_layout={widget=section,spec=spec}
        -- Allocate the tab strip upward, keeping the native panel's bottom and
        -- card space. The whole section owns the tab hit region.
        if spec.padding then
            local padding=pcl151762_margin(spec.padding);padding.Top=padding.Top-56
            section.Slot:SetPadding(padding)
        elseif spec.kind=='canvas'then
            local offsets=pcl151762_margin(spec.offsets);offsets.Top=offsets.Top-56
            if spec.anchors.Minimum.Y==spec.anchors.Maximum.Y then offsets.Bottom=offsets.Bottom+56 end
            section.Slot:SetOffsets(offsets)
        end
    end
    local layer=pcl151723_new(state.home,'Overlay');state.forge_layer=layer
    local overlay=pcl151723_new(state.home,'VerticalBox')
    local body=layer:AddChildToOverlay(overlay);body:SetHorizontalAlignment(0);body:SetVerticalAlignment(0)
    state.frame_swap=pcl151762_swap_button(frame,layer)
    state.toolbar:RemoveFromParent()
    local head=pcl151723_new(state.home,'HorizontalBox')
    pcl151723_hadd(head,state.toolbar,false,0);pcl151723_hadd(head,pcl151723_new(state.home,'Spacer'),true,0);pcl151723_hadd(head,state.delete_toolbar,false,0)
    pcl151723_vadd(overlay,head,0,0)
    local content=overlay:AddChildToVerticalBox(frame);content:SetSize({Value=1,SizeRule=1});content:SetHorizontalAlignment(0)
    state.toolbar:SetRenderTranslation({X=0,Y=2})
    state.frame_content=frame:GetContent()
    assert(is_valid(state.frame_content),'Native frame content unavailable')
    state.frame_content:RemoveFromParent()
    local stack=pcl151723_new(state.home,'VerticalBox');frame:SetContent(stack)
    pcl151723_vadd(stack,state.tools,12,8)
    local content_slot=stack:AddChildToVerticalBox(state.frame_content);content_slot:SetSize({Value=1,SizeRule=1});content_slot:SetHorizontalAlignment(0)
    state.folder_page_host=pcl151723_new(state.home,'SizeBox');state.folder_page_host:SetVisibility(1)
    local page_slot=stack:AddChildToVerticalBox(state.folder_page_host);page_slot:SetSize({Value=1,SizeRule=1})
    page_slot:SetHorizontalAlignment(0);page_slot:SetPadding({Left=24,Top=0,Right=24,Bottom=0})
    state.restore_panel=pcl151723_new(state.home,'ScrollBox');state.restore_panel:SetVisibility(1)
    state.restore_rows=pcl151723_new(state.home,'VerticalBox');state.restore_panel:AddChild(state.restore_rows)
    local restore_slot=stack:AddChildToVerticalBox(state.restore_panel);restore_slot:SetSize({Value=1,SizeRule=1});restore_slot:SetHorizontalAlignment(0)
    pcl151762_mount_home_footer(state,overlay,stack,section)
    pcl151762_hide_story_sidebar(state)
    log('PCL15_17_62_FOLDER_TABS native_frame_attached=true frame='..safe_full_name(frame))
end

-- Keep real native click events while the visible face contains text only.
function pcl151762_visual_action(state,caption,kind,extra)
    local button=pcl151762_button(state,nil,'',kind,extra);button:SetStyle(pcl151762_transparent_style());pcl151762_remove_native_chrome(button);button:SetRenderOpacity(.001);button:SetMinDimensions(0,44);button:SetToolTipText(pcl15171_to_text(''))
    local visual=pcl151723_new(state.home,'Overlay')
    local hit=visual:AddChildToOverlay(button);hit:SetHorizontalAlignment(0);hit:SetVerticalAlignment(0)
    local label=pcl151723_label(state.home,caption,24,false);label:SetAutoWrapText(false);label:SetJustification(1);label:SetVisibility(3)
    local text=visual:AddChildToOverlay(label);text:SetHorizontalAlignment(2);text:SetVerticalAlignment(2)
    state.action_visuals=state.action_visuals or {};state.action_visuals[button:GetAddress()]={widget=visual,label=label,button=button,rest_opacity=.55}
    label:SetRenderOpacity(.55)
    return button,visual
end
function pcl151762_action_opacity(state,button,opacity)
    if not is_valid(button)then return end
    local visual=state.action_visuals and state.action_visuals[button:GetAddress()]
    if visual then button:SetRenderOpacity(.001);visual.rest_opacity=opacity;visual.hover_opacity=nil;visual.label:SetRenderOpacity(opacity)else button:SetRenderOpacity(opacity)end
end
function pcl151762_text_action(state,parent,caption,kind)
    local button,visual=pcl151762_visual_action(state,caption,kind)
    if parent then
        local box=pcl151723_new(state.home,'SizeBox');box:SetWidthOverride(180);box:SetHeightOverride(44);box:SetContent(visual)
        pcl151723_hadd(parent,box,false,16);state.action_visuals[button:GetAddress()].container=box
    end
    return button
end

function pcl151762_action_visibility(state,button,visibility)
    local face=state.action_visuals and state.action_visuals[button:GetAddress()]
    local target=face and (face.container or face.widget)or button;target:SetVisibility(visibility)
end
function pcl151762_action_caption(state,button,caption)
    button:SetCaption(pcl15171_to_text(caption))
    local face=state.action_visuals and state.action_visuals[button:GetAddress()]
    if face then face.label:SetText(pcl15171_to_text(caption))end
end
function pcl151762_outline_action(state,parent,caption,kind,width)
    local button,visual=pcl151762_visual_action(state,caption,kind)
    local box=pcl151723_new(state.home,'SizeBox');box:SetWidthOverride(width);box:SetHeightOverride(56)
    box:SetContent(pcl151762_input_outline(state,visual,width,56,true));pcl151723_hadd(parent,box,false,12)
    state.action_visuals[button:GetAddress()].container=box
    return button
end

BMF_CREATIVE_LIBRARY_CACHE=assert(loadfile(BMF_CREATIVE_ROOT..'ui/library_cache.lua'))()
function pcl151762_display_entries(state)
 local entries={};local snapshots={}
 for _,mode in ipairs(state.view=='all'and {'parts','blades'}or {state.view})do
  local directory=mode=='blades'and PCL151761_BLADE_DIR or PCL151761_PARTS_DIR
  local list,snapshot=BMF_CREATIVE_LIBRARY_CACHE.entries(mode,directory,mode=='parts'and PCL151761_PARTS_PATH or directory..'library.index')
  snapshots[#snapshots+1]=snapshot
  state.preview_cache=state.preview_cache or {};state.preview_cache[mode]=state.preview_cache[mode]or {}
  for _,entry in ipairs(list)do
   local preview=state.preview_cache[mode][entry.code]
   if not preview and PCL151761_MODE==mode then preview=PCL151724_PREVIEWS[entry.code]end
   if preview and is_valid(preview.texture)then state.preview_cache[mode][entry.code]=preview end
   entries[#entries+1]={code=entry.code,mode=mode,name=entry.name..(state.view=='all'and(mode=='blades'and ' [Blade]'or ' [Parts]')or ''),preview=preview}
  end
 end
 state.library_snapshots=snapshots
 return entries
end
function pcl151762_queue_previews(state,entries)
 state.preview_cache=state.preview_cache or {};state.preview_queued=state.preview_queued or {};state.preview_jobs=state.preview_jobs or {}
 state.part_counts=state.part_counts or {parts={},blades={}}
 for _,entry in ipairs(entries)do
  local key=entry.mode..':'..entry.code
  local preview=state.preview_cache[entry.mode]and state.preview_cache[entry.mode][entry.code]
  if (state.part_counts[entry.mode][entry.code]==nil or not preview or not is_valid(preview.texture))and not state.preview_queued[key]then
   state.preview_queued[key]=true;state.preview_jobs[#state.preview_jobs+1]=entry
  end
 end
 if state.preview_loading or #state.preview_jobs==0 then return end;state.preview_loading=true
 local function step()
  if PCL151762_HOME~=state or not pcl151762_visible(state.home)then state.preview_loading=false;return end
  local entry=table.remove(state.preview_jobs,1)
  if not entry then state.preview_loading=false;state.preview_queued={};return end
  local cache=state.preview_cache[entry.mode]or {};state.preview_cache[entry.mode]=cache
  local preview=cache[entry.code]
  local counts=state.part_counts[entry.mode]
  local needs_preview=not preview or not is_valid(preview.texture)
  if counts[entry.code]==nil or needs_preview then
   local names={'PCL151761_MODE','PCL15171_LIBRARY_DIR','PCL15171_LIBRARY_PATH','PCL151724_PREVIEWS'};local saved={}
   for _,name in ipairs(names)do saved[name]=_G[name]end
   PCL151761_MODE=entry.mode;PCL15171_LIBRARY_DIR=entry.mode=='blades'and PCL151761_BLADE_DIR or PCL151761_PARTS_DIR
   PCL15171_LIBRARY_PATH=entry.mode=='parts'and PCL151761_PARTS_PATH or PCL15171_LIBRARY_DIR..'library.index';PCL151724_PREVIEWS=cache
   local started=os.clock()
   local ok,why=pcall(function()
    local missing_preview=needs_preview and not pcl151727_load_preview(entry.code,state.home)
    if counts[entry.code]==nil or missing_preview then
     local save,saveclass=pcl151762_load_cached_build(entry.code)
     if save then
      save.Pieces:ForEach(function(_,value)
       counts[entry.code]=#value:get().WeaponDesignDefinition.AppliedSwordParts
      end)
      if missing_preview then pcl151762_preview_from_cache(entry.code,state.home,save,saveclass)end
     end
    end
   end)
   preview=cache[entry.code]
   for _,name in ipairs(names)do _G[name]=saved[name]end
   if not ok then log('BMF_PREVIEW_LOAD_FAILED '..tostring(why))end
   local elapsed=(os.clock()-started)*1000;if elapsed>20 then log('BMF_PREVIEW_LOAD_MS '..math.floor(elapsed)..' mode='..entry.mode)end
  end
  if preview and is_valid(preview.texture)then
   for address,record in pairs(state.piece_entries or {})do if record.code==entry.code and record.mode==entry.mode then state.piece_previews[address]=preview end end
  end
  for _,record in ipairs(state.native_cards or {})do
   local item=state.piece_entries and state.piece_entries[record.piece:GetAddress()]
   if item and item.code==entry.code and item.mode==entry.mode then
    if preview and is_valid(preview.texture)and is_valid(record.view.Image)then
     record.view.Image:SetBrushFromTexture(preview.texture,true);record.view.Image:SetVisibility(0)
     pcl151751_image_tooltip(state.panel,record.view.Image,preview.texture)
    end
    pcl151762_card_part_count(state,record.view,record.piece)
   end
  end
  pcl15179_schedule(16,step)
 end
 pcl15179_schedule(1,step)
end

function pcl151762_show_story(state)
    pcl151762_close(state)
    local gs=pcl151762_context(state);local control=state.home.PieceItemsCollection
    local story=state.home.RecentStoryModeSwordsItemsCollection
    assert(is_valid(story)and is_valid(gs.RecentStoryModeSwordsInventory),'Story swords unavailable')
    state.creative_template=state.creative_template or control.ItemTemplate
    state.original_collection=gs.PieceInventory
    state.story_open=true;control.ItemTemplate=story.ItemTemplate
    control:Bind(gs.RecentStoryModeSwordsInventory)
    pcl151762_controls(state)
end
function pcl151762_hide_story_sidebar(state)
    local story=state.home.RecentStoryModeSwordsItemsCollection
    if not is_valid(story)then return end
    local frame=story:GetParent()
    for _=1,24 do if not is_valid(frame)or pcl151762_class(frame,'Border')then break end;frame=frame:GetParent()end
    if not is_valid(frame)then return end
    local section=frame:GetOuter():GetOuter();if not is_valid(section)or not is_valid(section.HeadlineText)then return end
    local target=section
    while is_valid(target:GetParent())and pcl151762_class(target:GetParent(),'SizeBox')do target=target:GetParent()end
    state.story_sidebar=target;state.story_sidebar_visibility=target:GetVisibility();target:SetVisibility(1)
    local main=state.section_layout and state.section_layout.widget
    if is_valid(main)and is_valid(main:GetParent())and is_valid(target:GetParent())and main:GetParent():GetAddress()==target:GetParent():GetAddress()then
        local spec=state.section_layout.spec
        if spec.kind=='horizontal'then
            main.Slot:SetSize({Value=1,SizeRule=1});state.expanded_main=true
        elseif spec.kind=='canvas'then
            local story_spec=pcl151762_slot_spec(target)
            local anchors={Minimum=spec.anchors.Minimum,Maximum={X=story_spec.anchors.Maximum.X,Y=spec.anchors.Maximum.Y}}
            local offsets=pcl151762_margin(main.Slot:GetOffsets());offsets.Right=story_spec.offsets.Right
            main.Slot:SetAnchors(anchors);main.Slot:SetOffsets(offsets);state.expanded_main=true
        end
    end
    log('PCL15_17_62_STORY_SIDEBAR hidden=true widget='..safe_full_name(target))
end
function pcl151762_footer_move(state,widget,parent,width,height)
    assert(is_valid(widget),'Native footer control unavailable')
    local spec=pcl151762_slot_spec(widget)
    local placeholder=pcl151723_new(state.home,'SizeBox');placeholder:SetHeightOverride(0);placeholder:SetWidthOverride(0)
    widget:RemoveFromParent();pcl151762_attach_slot(placeholder,spec)
    state.footer_moves=state.footer_moves or {};state.footer_moves[#state.footer_moves+1]={original=widget,replacement=placeholder,spec=spec}
    if width then
        local box=pcl151723_new(state.home,'SizeBox');box:SetWidthOverride(width);if height then box:SetHeightOverride(height)end
        if widget:GetAddress()==state.home.DownloadButton:GetAddress()then
            local face=pcl151762_native_text_face(state,widget,'Conjure');state.download_face=face
            box:SetContent(pcl151762_input_outline(state,face.widget,width,height or 64,true))
        elseif widget:GetAddress()==state.home.MagicWordTextBox:GetAddress()or widget:GetAddress()==state.home.FilterText:GetAddress()or widget:GetAddress()==state.home.ClearButton:GetAddress()then
            box:SetContent(pcl151762_input_outline(state,widget,width,height or 64,widget:GetAddress()==state.home.ClearButton:GetAddress()))
        else box:SetContent(widget)end
        if widget:GetAddress()==state.home.DownloadButton:GetAddress()or widget:GetAddress()==state.home.MagicWordTextBox:GetAddress()then
            state.magic_footer_boxes=state.magic_footer_boxes or {};state.magic_footer_boxes[#state.magic_footer_boxes+1]=box
            if widget:GetAddress()==state.home.MagicWordTextBox:GetAddress()then pcl151762_move_magic_tip(state,box)end
        elseif widget:GetAddress()==state.home.FilterText:GetAddress()or widget:GetAddress()==state.home.ClearButton:GetAddress()then
            state.search_footer_boxes=state.search_footer_boxes or {};state.search_footer_boxes[#state.search_footer_boxes+1]=box
        end
        pcl151723_hadd(parent,box,false,12)
    else pcl151723_hadd(parent,widget,false,12)end
    return widget
end
function pcl151762_move_magic_tip(state,fieldbox)
    local anchor=state.home.MagicWordTooltipAnchor
    if not is_valid(anchor)then return end
    state.magic_tip_placement=anchor.Placement;state.magic_tip_visibility=anchor:GetVisibility()
    local placeholder=pcl151723_new(state.home,'SizeBox');placeholder:SetWidthOverride(0);placeholder:SetHeightOverride(0)
    local swap=pcl151762_swap_button(anchor,placeholder);state.footer_moves[#state.footer_moves+1]=swap
    local field=fieldbox:GetContent();field:RemoveFromParent()
    local overlay=pcl151723_new(state.home,'Overlay')
    local content=overlay:AddChildToOverlay(field);content:SetHorizontalAlignment(0);content:SetVerticalAlignment(0)
    local tip=overlay:AddChildToOverlay(anchor);tip:SetHorizontalAlignment(0);tip:SetVerticalAlignment(0)
    anchor:SetVisibility(4);anchor:SetPlacement(5) -- Native right-hand callout, beside the relocated input.
    fieldbox:SetContent(overlay)
end
function pcl151762_magic_footer_visibility(state)
    for _,box in ipairs(state.magic_footer_boxes or {})do box:SetVisibility((state.story_open or state.restore_open or state.folder_page) and 1 or 0)end
    for _,box in ipairs(state.search_footer_boxes or {})do box:SetVisibility(state.folder_page and 1 or 0)end
    if is_valid(state.auto_load_button)then
        pcl151762_action_visibility(state,state.auto_load_button,(state.open or state.story_open or state.folder_page) and 1 or 0)
    end
    if (state.story_open or state.restore_open or state.folder_page) and is_valid(state.home.MagicWordTooltipAnchor)then state.home.MagicWordTooltipAnchor:Close()end
end

function pcl151762_mount_home_footer(state,outer,inside,section)
    local bar=pcl151723_new(state.home,'VerticalBox');state.footer_bar=bar
    local rule=pcl151723_new(state.home,'Border');rule:SetBrushColor({R=.20,G=.19,B=.13,A=1});rule:SetVisibility(3)
    local line=pcl151723_new(state.home,'SizeBox');line:SetHeightOverride(2);line:SetContent(rule);pcl151723_vadd(bar,line,0,0)
    local row=pcl151723_new(state.home,'HorizontalBox')
    local row_area=pcl151723_new(state.home,'Overlay');local row_slot=row_area:AddChildToOverlay(row);row_slot:SetHorizontalAlignment(0);row_slot:SetVerticalAlignment(2)
    row:SetRenderTranslation({X=0,Y=14})
    local row_fill=pcl151723_vadd(bar,row_area,0,0);row_fill:SetSize({Value=1,SizeRule=1})
    pcl151762_style_magic_words(state)
    if state.download_bridge then
        local button=pcl151762_outline_action(state,row,BMF_CREATIVE_AUTO_LOAD and 'Auto-load: On' or 'Auto-load: Off','home_auto_load',232)
        local label_slot=state.action_visuals[button:GetAddress()].label.Slot
        label_slot:SetHorizontalAlignment(0)
        label_slot:SetPadding({Left=12,Top=0,Right=12,Bottom=0})
        state.auto_load_button=button
    end
    pcl151762_footer_move(state,state.home.DownloadButton,row,220,64)
    mount_creative_conjure(state)
    pcl151762_footer_move(state,state.home.MagicWordTextBox,row,560,64)
    local spacer=pcl151723_new(state.home,'Spacer');pcl151723_hadd(row,spacer,true,0)
    pcl151762_footer_move(state,state.home.FilterText,row,320,64)
    state.clear_tooltip=state.home.ClearButton.ToolTipText;state.home.ClearButton:SetToolTipText(pcl15171_to_text(''))
    pcl151762_footer_move(state,state.home.ClearButton,row,64,64)
    local barbox=pcl151723_new(state.home,'SizeBox');barbox:SetHeightOverride(104);barbox:SetContent(bar)
    pcl151723_vadd(inside,barbox,0,0)
    -- Match the requested broad, plain folder lip: a dark field, strong label,
    -- one muted gold outline and clipped lower corners, meeting the footer rule.
    local canvas=pcl151723_new(state.home,'CanvasPanel');local box=pcl151723_new(state.home,'SizeBox');box:SetWidthOverride(1120);box:SetHeightOverride(208);box:SetContent(canvas)
    local reserve=pcl151723_new(state.home,'SizeBox');reserve:SetHeightOverride(208);pcl151723_vadd(outer,reserve,0,0)
    local exit_row=pcl151723_new(state.home,'HorizontalBox');reserve:SetContent(exit_row)
    pcl151723_hadd(exit_row,pcl151723_new(state.home,'Spacer'),true,0)
    state.exit_button=pcl151762_outline_action(state,exit_row,'Main menu','home_exit',240)
    local exit_box=state.action_visuals[state.exit_button:GetAddress()].container
    exit_box.Slot:SetVerticalAlignment(1);exit_box.Slot:SetPadding({Left=0,Top=24,Right=0,Bottom=0})
    -- Draw and hit-test Forge last, above the frame/footer that it overlaps.
    local lip=state.forge_layer:AddChildToOverlay(box);lip:SetHorizontalAlignment(2);lip:SetVerticalAlignment(3);box:SetRenderTranslation({X=0,Y=-132})
    local native=state.home.ForgeButton;state.forge_opacity=native:GetRenderOpacity();state.forge_style=native:GetStyle():GetClass()
    state.forge_content_visibility=native.Content:GetVisibility();native.Content:SetVisibility(1)
    native:SetStyle(pcl151762_transparent_style());native:SetRenderOpacity(.001)
    local holder=pcl151723_new(state.home,'HorizontalBox');pcl151762_footer_move(state,native,holder)
    native:RemoveFromParent();local hit=canvas:AddChildToCanvas(native);hit:SetPosition({X=0,Y=0});hit:SetSize({X=1120,Y=208})
    state.forge_canvas=canvas;state.forge_faces={};state.forge_rules={}
    local bg={R=.008,G=.008,B=.006,A=1};local edge={R=.20,G=.19,B=.13,A=1}
    pcl151762_tab_rect(state,canvas,0,0,1120,164,bg)
    for inset=0,42,2 do pcl151762_tab_rect(state,canvas,inset+1,164+inset,1118-2*inset,2,bg)end
    pcl151762_tab_rect(state,canvas,0,0,1120,3,edge)
    pcl151762_tab_rect(state,canvas,0,0,3,164,edge);pcl151762_tab_rect(state,canvas,1117,0,3,164,edge)
    pcl151762_tab_rect(state,canvas,0,164,63,3,edge,45);pcl151762_tab_rect(state,canvas,1076,208,63,3,edge,-45)
    pcl151762_tab_rect(state,canvas,44,205,1032,3,edge)
    local label=pcl151723_label(state.home,'Forge Blade',72,false);label:SetAutoWrapText(false);label:SetJustification(1);label:SetVisibility(3)
    state.forge_label=label
    local font=label.Font;font.TypefaceFontName=FName('Bold',EFindName.FNAME_Find);label:SetFont(font)
    local text=canvas:AddChildToCanvas(label);text:SetPosition({X=50,Y=44});text:SetSize({X=1020,Y=112})
    -- Use the space formerly occupied by the native footer beneath the panel.
    if state.section_layout then
        local spec=state.section_layout.spec
        if spec.padding then
            local padding=pcl151762_margin(section.Slot.Padding);padding.Bottom=padding.Bottom-312;section.Slot:SetPadding(padding)
        elseif spec.kind=='canvas'then
            local offsets=pcl151762_margin(section.Slot:GetOffsets())
            if spec.anchors.Minimum.Y==spec.anchors.Maximum.Y then offsets.Bottom=offsets.Bottom+312 else offsets.Bottom=offsets.Bottom-312 end
            section.Slot:SetOffsets(offsets)
        end
    end
    pcl151762_float_forge(state,box,canvas)
    pcl151762_start_forge_hover(state)
    log('PCL15_17_62_HOME_FOOTER native_controls_moved=true downward_forge_lip=true')
end
function pcl151762_restore_home_layout(state)
    if is_valid(state.forge_viewport)then state.forge_viewport:RemoveFromParent()end
    pcl151762_restore_magic_words(state)
    if state.story_open then state.story_open=false;state.home.PieceItemsCollection.ItemTemplate=state.creative_template end
    if is_valid(state.story_sidebar)then state.story_sidebar:SetVisibility(state.story_sidebar_visibility or 0)end
    if state.forge_opacity~=nil and is_valid(state.home.ForgeButton)then
        state.home.ForgeButton:SetRenderOpacity(state.forge_opacity)
        if is_valid(state.forge_style)then state.home.ForgeButton:SetStyle(state.forge_style)end
        if state.forge_content_visibility~=nil then state.home.ForgeButton.Content:SetVisibility(state.forge_content_visibility)end
    end
    for i=#(state.footer_moves or {}),1,-1 do
        local swap=state.footer_moves[i]
        if is_valid(swap.original)then swap.original:RemoveFromParent()end
        pcall(pcl151762_restore_swap,swap)
    end
    state.footer_moves={}
end

function pcl151762_transparent_style()
    if is_valid(PCL151762_TRANSPARENT_STYLE)then return PCL151762_TRANSPARENT_STYLE end
    local path='/Game/UI/Style/ButtonStyle_Transparent.ButtonStyle_Transparent_C'
    local style=StaticFindObject(path)
    if not is_valid(style)then style=pcl15174_load_object(path)end
    assert(is_valid(style),'Native transparent button style unavailable')
    PCL151762_TRANSPARENT_STYLE=style;return style
end

function pcl151762_style_magic_words(state)
    local input=state.home.MagicWordTextBox;local style=input.WidgetStyle
    state.magic_style_backup={padding=pcl151762_margin(style.Padding),brushes={}}
    for _,name in ipairs({'BackgroundImageNormal','BackgroundImageHovered','BackgroundImageFocused','BackgroundImageReadOnly'})do
        state.magic_style_backup.brushes[name]=style[name].DrawAs;style[name].DrawAs=0
    end
    style.Padding.Left=0;style.Padding.Top=0;style.Padding.Right=0;style.Padding.Bottom=0
    state.magic_justification=input.Justification;input:SetJustification(0)
    state.search_translation={X=state.home.FilterText.RenderTransform.Translation.X,Y=state.home.FilterText.RenderTransform.Translation.Y}
    state.home.FilterText:SetRenderTranslation({X=state.search_translation.X,Y=state.search_translation.Y+6})
    state.search_justification=state.home.FilterText.Justification;state.home.FilterText:SetJustification(0)
    state.magic_hint=input.HintText;input:SetHintText(pcl15171_to_text('Magic Words...'))
    state.download_style=state.home.DownloadButton:GetStyle():GetClass();state.download_opacity=state.home.DownloadButton:GetRenderOpacity()
    state.home.DownloadButton:SetStyle(pcl151762_transparent_style());pcl151762_remove_native_chrome(state.home.DownloadButton)
end
function pcl151762_restore_magic_words(state)
    if state.search_translation and is_valid(state.home.FilterText)then state.home.FilterText:SetRenderTranslation(state.search_translation)end
    if state.magic_tip_placement~=nil and is_valid(state.home.MagicWordTooltipAnchor)then state.home.MagicWordTooltipAnchor:Close();state.home.MagicWordTooltipAnchor:SetPlacement(state.magic_tip_placement);state.home.MagicWordTooltipAnchor:SetVisibility(state.magic_tip_visibility)end
    if state.clear_tooltip~=nil and is_valid(state.home.ClearButton)then state.home.ClearButton:SetToolTipText(state.clear_tooltip)end
    if state.magic_style_backup and is_valid(state.home.MagicWordTextBox)then
        local style=state.home.MagicWordTextBox.WidgetStyle
        for name,value in pairs(state.magic_style_backup.brushes)do style[name].DrawAs=value end
        for name,value in pairs(state.magic_style_backup.padding)do style.Padding[name]=value end
        state.home.MagicWordTextBox:SetHintText(state.magic_hint)
        state.home.MagicWordTextBox:SetJustification(state.magic_justification or 0)
        if is_valid(state.home.FilterText)then state.home.FilterText:SetJustification(state.search_justification or 0)end
    end
    if is_valid(state.home.DownloadButton)then
        if is_valid(state.download_style)then state.home.DownloadButton:SetStyle(state.download_style)end
        if state.download_opacity~=nil then state.home.DownloadButton:SetRenderOpacity(state.download_opacity)end
        if PCL151762_CHROMELESS then PCL151762_CHROMELESS[state.home.DownloadButton:GetAddress()]=nil end
    end
end

function pcl151762_input_outline(state,input,width,height,button_face)
    local overlay=pcl151723_new(state.home,'Overlay')
    local inset=pcl151723_new(state.home,'Border');inset:SetBrushColor({R=0,G=0,B=0,A=0});inset:SetPadding(button_face and {Left=0,Top=0,Right=0,Bottom=0}or {Left=12,Top=4,Right=12,Bottom=4});inset:SetHorizontalAlignment(0);inset:SetVerticalAlignment(0);inset:SetContent(input)
    if input:GetAddress()==state.home.FilterText:GetAddress()then
        -- UEditableText fills its old native height even when its parent is centered.
        -- Give the line an explicit font-sized height, then center that line in the frame.
        input:RemoveFromParent()
        local line=pcl151723_new(state.home,'SizeBox');line:SetHeightOverride(math.ceil(input:GetFont().Size*1.35));line:SetContent(input)
        inset:SetContent(line);inset:SetVerticalAlignment(2)
    end
    local content=overlay:AddChildToOverlay(inset);content:SetHorizontalAlignment(0);content:SetVerticalAlignment(0)
    local lines=pcl151723_new(state.home,'CanvasPanel');lines:SetVisibility(3)
    local edge={R=.20,G=.19,B=.13,A=1}
    for _,spec in ipairs({
        {0,0,1,0,{Left=0,Top=0,Right=0,Bottom=2}},
        {0,1,1,1,{Left=0,Top=-2,Right=0,Bottom=2}},
        {0,0,0,1,{Left=0,Top=0,Right=2,Bottom=0}},
        {1,0,1,1,{Left=-2,Top=0,Right=2,Bottom=0}},
    })do
        local line=pcl151723_new(state.home,'Border');line:SetBrushColor(edge);line:SetVisibility(3)
        local slot=lines:AddChildToCanvas(line)
        slot:SetAnchors({Minimum={X=spec[1],Y=spec[2]},Maximum={X=spec[3],Y=spec[4]}});slot:SetOffsets(spec[5])
    end
    local strokes=overlay:AddChildToOverlay(lines);strokes:SetHorizontalAlignment(0);strokes:SetVerticalAlignment(0)
    return overlay
end

function pcl151762_remove_native_chrome(button)
    for _,name in ipairs({'NormalStyle','SelectedStyle','DisabledStyle','LockedStyle'})do
        for _,brush in ipairs({'Normal','Hovered','Pressed','Disabled'})do button[name][brush].DrawAs=0 end
    end
    local root=button.WidgetTree and button.WidgetTree.RootWidget
    if is_valid(root)and pcl151762_class(root,'Button')then
        for _,brush in ipairs({'Normal','Hovered','Pressed','Disabled'})do root.WidgetStyle[brush].DrawAs=0 end
    end
    PCL151762_CHROMELESS=PCL151762_CHROMELESS or {};PCL151762_CHROMELESS[button:GetAddress()]=button
end
function pcl151762_install_chrome_hooks()
    for _,path in ipairs({'/Script/CommonUI.CommonButtonBase:BP_OnHovered','/Script/CommonUI.CommonButtonBase:BP_OnUnhovered'})do
        pcall(function()RegisterHook(path,function()end,function(context)
            local button=pcl151114_unwrap(context)
            if is_valid(button)and PCL151762_CHROMELESS and PCL151762_CHROMELESS[button:GetAddress()]then pcl151762_remove_native_chrome(button)end
        end)end)
    end
end
pcl151762_install_chrome_hooks()

function pcl151762_native_text_face(state,button,caption)
    -- A positive sub-pixel opacity keeps native Slate hit testing enabled while
    -- making its blueprint-refreshed rectangular brush visually negligible.
    button:SetRenderOpacity(.001);button:SetToolTipText(pcl15171_to_text(''))
    local overlay=pcl151723_new(state.home,'Overlay')
    local hit=overlay:AddChildToOverlay(button);hit:SetHorizontalAlignment(0);hit:SetVerticalAlignment(0)
    local label=pcl151723_label(state.home,caption,24,false);label:SetAutoWrapText(false);label:SetJustification(1);label:SetVisibility(3)
    local text=overlay:AddChildToOverlay(label);text:SetHorizontalAlignment(2);text:SetVerticalAlignment(2)
    label:SetRenderOpacity(.55)
    return {widget=overlay,label=label,button=button}
end

function pcl151762_update_action_hover(state)
    for _,face in pairs(state.action_visuals or {})do
        if is_valid(face.button)and not face.folder_tab then
            local active=face.button:IsHovered()and face.button:GetIsEnabled()
            local opacity=face.rest_opacity or .55
            if face.button==state.all or face.button==state.parts or face.button==state.blades then
                -- Selected filter stays bright; the others brighten on hover.
                opacity=math.min(opacity,.55)
                if (face.button==state.all and state.view=='all')or(face.button==state.parts and state.view=='parts')or(face.button==state.blades and state.view=='blades')then opacity=1 end
            elseif face.button~=state.close and face.button~=state.nav_library then opacity=.55 end
            if active then opacity=1 end
            if face.hover_opacity~=opacity then face.label:SetRenderOpacity(opacity);face.hover_opacity=opacity end
        end
    end
    if state.download_face then
        local button=state.import_swap and state.import_submit or (state.conjure_swap and state.conjure_submit or state.home.DownloadButton)
        local opacity=button:IsHovered()and button:GetIsEnabled()and 1 or .55
        if state.download_face.hover_opacity~=opacity then state.download_face.label:SetRenderOpacity(opacity);state.download_face.hover_opacity=opacity end
    end
    if is_valid(state.nav_delete)then
        local opacity=state.nav_delete:IsHovered()and state.nav_delete:GetIsEnabled()and 1 or .55
        if state.trash_hover_opacity~=opacity then
            for _,list in ipairs({state.trash_strokes or {},state.cancel_strokes or {}})do for _,stroke in ipairs(list)do stroke:SetRenderOpacity(opacity)end end
            state.trash_hover_opacity=opacity
        end
    end
end

function pcl151762_float_forge(state,placeholder,canvas)
    -- The native frame's border straddles this lip. Give the existing button its
    -- own viewport surface, so no sibling or ancestor in that frame can eat hits.
    local host=pcl15171_create_widget(state.home,PCL15171_ENTRY_CLASS_OBJ)
    assert(is_valid(host),'Forge button viewport unavailable')
    local root=pcl15171_widget_by_name(host,'PCL_EntryRoot')
    root:SetWidthOverride(1120);root:SetMaxDesiredWidth(1120);root:SetHeightOverride(208)
    canvas:RemoveFromParent();root:SetContent(canvas)
    placeholder:SetVisibility(4);state.forge_placeholder=placeholder;state.forge_viewport=host
    host:SetDesiredSizeInViewport({X=1120,Y=208});host:SetAnchorsInViewport({Minimum={X=0,Y=0},Maximum={X=0,Y=0}});host:SetAlignmentInViewport({X=0,Y=0})
    local layout=StaticFindObject('/Script/UMG.Default__WidgetLayoutLibrary');assert(is_valid(layout),'Viewport layout unavailable')
    local viewport,scale=layout:GetViewportSize(state.home),layout:GetViewportScale(state.home)
    host:SetPositionInViewport({X=viewport.X/scale*.5-580,Y=viewport.Y/scale*.9-276},false)
    host:SetVisibility(0);host:AddToViewport(92)
end
function pcl151762_position_forge(state)
    if not is_valid(state.forge_viewport)or not is_valid(state.forge_placeholder)then return end
    local slate=StaticFindObject('/Script/UMG.Default__SlateBlueprintLibrary')
    local layout=StaticFindObject('/Script/UMG.Default__WidgetLayoutLibrary')
    assert(is_valid(slate)and is_valid(layout),'Forge layout libraries unavailable')
    local geometry=state.footer_bar:GetCachedGeometry();local size=slate:GetLocalSize(geometry)
    if size.X<=0 or size.Y<=0 then return end
    local point=slate:LocalToAbsolute(geometry,{X=size.X/2-560,Y=0})
    local position=slate:AbsoluteToLocal(layout:GetViewportWidgetGeometry(state.home),point)
    if state.forge_position_x~=position.X or state.forge_position_y~=position.Y then
        state.forge_viewport:SetPositionInViewport(position,false);state.forge_position_x=position.X;state.forge_position_y=position.Y
    end
    state.forge_viewport:SetVisibility(0)
    if not state.forge_position_logged then state.forge_position_logged=true;log('PCL_FORGE_VIEWPORT_READY x='..position.X..' y='..position.Y)end
end

function pcl151762_start_forge_hover(state)
    local function tick()
        if PCL151762_HOME~=state or not is_valid(state.home)or not state.home:IsVisible()then return end
        local ok,err=pcall(function()
            pcl151762_position_forge(state)
            pcl151762_update_folder_tabs(state)
            pcl151762_update_action_hover(state)
            local hovered=state.home.ForgeButton:IsHovered()
            if state.forge_hovered==hovered then return end
            state.forge_hovered=hovered
            local fill=hovered and {R=.018,G=.018,B=.012,A=1}or {R=.008,G=.008,B=.006,A=1}
            local edge=hovered and {R=.50,G=.44,B=.27,A=1}or {R=.20,G=.19,B=.13,A=1}
            local text=hovered and {R=.86,G=.79,B=.55,A=1}or {R=.56,G=.51,B=.35,A=1}
            for _,rect in ipairs(state.forge_faces or {})do if is_valid(rect)then rect:SetBrushColor(fill)end end
            for _,rect in ipairs(state.forge_rules or {})do if is_valid(rect)then rect:SetBrushColor(edge)end end
            if is_valid(state.forge_label)then state.forge_label:SetColorAndOpacity({SpecifiedColor=text,ColorUseRule=0})end
        end)
        if not ok then log('PCL_FORGE_HOVER_ERROR '..tostring(err));return end
        pcl15179_schedule(50,tick)
    end
    pcl15179_schedule(50,tick)
end
-- Separate, versioned save snapshots; never modify the source saves.
PCL151762_SAVE_BACKUP=nil
function pcl151762_start_save_backup()
    if PCL151762_SAVE_BACKUP then return end
    local request={status='starting',files={},index=1,bytes=0};PCL151762_SAVE_BACKUP=request
    local ok,err=pcall(function()
        local paths=StaticFindObject('/Script/Engine.Default__BlueprintPathsLibrary');assert(is_valid(paths),'Save path utilities unavailable')
        local saved=pcl151762_text(paths:ProjectSavedDir())
        saved=pcl151762_text(paths:ConvertRelativePathToFull(saved,'')):gsub('\\','/'):gsub('/$','')
        assert(saved~=''and not saved:find('["&|<>%%!%^\r\n]'),'Unsupported save directory')
        request.source=saved..'/SaveGames'
        request.status='listing'
    end)
    local function fail(message)
        if request.input then request.input:close();request.input=nil end
        if request.output then request.output:close();request.output=nil end
        if request.verify then request.verify:close();request.verify=nil end
        request.status='failed';request.error=tostring(message)
        log('PCL15_17_62_SAVE_BACKUP_FAILED '..request.error)
    end
    if not ok then fail(err);return end
    local function step()
        local success,message=pcall(function()
            local file=request.files[request.index]
            if not file then
                local manifest=assert(io.open(request.target..'/BACKUP_COMPLETE.txt','wb'))
                assert(manifest:write('Bladesong Mod Framework verified save backup\r\nSource: '..request.source..'\r\n'))
                for _,entry in ipairs(request.files)do assert(manifest:write(entry.relative..'\t'..entry.bytes..' bytes\r\n'))end
                assert(manifest:close());request.status='complete'
                log('PCL15_17_62_SAVE_BACKUP_COMPLETE files='..#request.files..' bytes='..request.bytes..' path='..request.target);return
            end
            if not request.input then
                local target=request.target..'/'..file.relative
                local existing=io.open(target,'rb');if existing then existing:close();error('Refusing to overwrite an existing backup')end
                request.input=assert(io.open(file.source,'rb'));request.output=assert(io.open(target,'wb'));file.target=target;file.bytes=0
            end
            if request.status=='copying'then
                local chunk=request.input:read(1024*1024)
                if chunk then assert(request.output:write(chunk));file.bytes=file.bytes+#chunk;return end
                assert(request.output:close());request.output=nil;request.input:close()
                request.input=assert(io.open(file.source,'rb'));request.verify=assert(io.open(file.target,'rb'));request.status='verifying'
            end
            local source,copy=request.input:read(1024*1024),request.verify:read(1024*1024)
            assert(source==copy,'Source changed or backup verification failed: '..file.relative)
            if not source then
                request.input:close();request.verify:close();request.input=nil;request.verify=nil
                request.bytes=request.bytes+file.bytes;request.index=request.index+1;request.status='copying'
            end
        end)
        if not success then fail(message);return end
        if request.status~='complete'then pcl15179_schedule(5,step)end
    end
    BMF_CREATIVE_FRAMEWORK.StartJob('prepare-save-backup',{source=request.source},function(response)
        local success,why=pcall(function()
            assert(response.status=='complete',response.error or 'Could not enumerate saves')
            for _,entry in ipairs(response.files or {})do
                local name=entry.source:gsub('\\','/')
                assert(name:sub(1,#request.source+1):lower()==(request.source..'/'):lower(),'Save enumeration escaped SaveGames')
                request.files[#request.files+1]={source=name,relative=name:sub(#request.source+2)}
            end
            assert(#request.files>0,'No existing save files found')
            request.target=assert(response.target,'Save backup directory unavailable')
            request.status='copying'
            pcl15179_schedule(1,step)
        end)
        if not success then fail(why)end
    end)
end
function pcl151762_require_save_backup()
    pcl151762_start_save_backup()
    local backup=PCL151762_SAVE_BACKUP
    assert(backup and backup.status=='complete',backup and backup.status=='failed'and ('Save backup failed: '..backup.error)or 'Creating a safety backup of your saves. Try again in a moment.')
end
function pcl151762_register_folder_tabs()
PCL_FOLDER_TABS=PCL_FOLDER_TABS or assert(loadfile(BMF_CREATIVE_ROOT..'ui/folder_tabs.lua'))()
PCL_FOLDER_TABS.register{id='creative',label='Creative library',order=0,on_select=function(state)pcl151762_close(state)end,is_active=function(state)return (not state.active_tab_id or state.active_tab_id=='creative'or state.active_tab_id=='preconstruction')and not state.story_open and(not state.open or state.view=='delete')end}
PCL_FOLDER_TABS.register{id='story',label='Story swords',order=5,on_select=function(state)pcl151762_show_story(state)end,is_active=function(state)return state.story_open end}
if BMF_CREATIVE_HAS_PROVIDER then PCL_FOLDER_TABS.register{id='preconstruction',label='Preconstruction Library',order=10,on_select=function(state)pcl151762_open(state,state.last_library_view or 'all')end,is_active=function(state)return (not state.active_tab_id or state.active_tab_id=='creative'or state.active_tab_id=='preconstruction')and state.open and state.view~='delete'end} end
if not PCL_FOLDER_TABS_ADAPTERS_LOADED then
    PCL_FOLDER_TABS_ADAPTERS_LOADED=true
    local ok,modules=pcall(function()return assert(loadfile(BMF_CREATIVE_ROOT..'../../BladesongModFramework/Scripts/creative_tabs_config.lua'))()end)
    if ok and type(modules)=='table'then
        for _,name in ipairs(modules)do
            local success,message=pcall(function()assert(type(name)=='string'and name:match('^[%w_%-]+$'),'Invalid adapter module name');assert(loadfile(BMF_CREATIVE_ROOT..'../../BladesongModFramework/Scripts/'..name..'.lua'))()(PCL_FOLDER_TABS,{
                show_forge_page=show_forge_folder_page,
                context=pcl151762_context,snapshot=pcl151762_snapshot,text=pcl151762_text,to_text=pcl15171_to_text,
                status=pcl151762_status,
                new=function(state,class)
                    local item=pcl151723_new(state.home,class)
                    if class=='EditableTextBox' then
                        local style=item.WidgetStyle
                        style.TextStyle.Font.FontObject=state.home.PieceItemsCollectionHeadline.Font.FontObject
                        style.TextStyle.Font.Size=24
                        item:SetForegroundColor({R=.56,G=.51,B=.35,A=1})
                        for _,field in ipairs({'BackgroundImageNormal','BackgroundImageHovered','BackgroundImageFocused','BackgroundImageReadOnly'})do style[field].DrawAs=0 end
                    end
                    return item
                end,
                label=function(state,parent,caption)
                    local item=pcl151723_label(state.home,caption,24,false);item:SetAutoWrapText(true)
                    pcl151723_vadd(parent,item,4,4);return item
                end,
                schedule=pcl15179_schedule,
                grid=function(state,scroll,options)
                    options=options or {}
                    local cell_width=options.cell_width or 344
                    local max_columns=options.max_columns or 8
                    local columns=math.min(options.initial_columns or 4,max_columns)
                    local page=state.folder_page
                    local panel=pcl151723_new(state.home,'UniformGridPanel')
                    panel:SetSlotPadding({Left=12,Top=12,Right=12,Bottom=12})
                    local width_box=pcl151723_new(state.home,'SizeBox');width_box:SetWidthOverride(columns*cell_width);width_box:SetContent(panel)
                    scroll:AddChild(width_box);width_box.Slot:SetHorizontalAlignment(1)
                    local items={}
                    local function position(widget,index)
                        widget.Slot:SetRow(math.floor((index-1)/columns));widget.Slot:SetColumn((index-1)%columns)
                        widget.Slot:SetHorizontalAlignment(1);widget.Slot:SetVerticalAlignment(1)
                    end
                    local function resize()
                        if state.folder_page~=page then return end
                        local slate=StaticFindObject('/Script/UMG.Default__SlateBlueprintLibrary')
                        if is_valid(slate)and is_valid(scroll)then
                            local measured=options.width_parent or scroll
                            local size=slate:GetLocalSize(measured:GetCachedGeometry())
                            local width=size.X
                            -- UE4SS can return zero when opaque FGeometry is
                            -- round-tripped. Use the viewport/DPI allocation then.
                            if width<=0 then
                                local layout=StaticFindObject('/Script/UMG.Default__WidgetLayoutLibrary')
                                if is_valid(layout)then
                                    local viewport=layout:GetViewportSize(state.home);local scale=layout:GetViewportScale(state.home)
                                    if scale and scale>0 then width=viewport.X/scale*(options.width_parent and .94 or .30)end
                                end
                            end
                            if options.width_parent then width=math.max(0,(width-(options.reserved_width or 0))/2)end
                            if width>0 then
                                if options.size_frame then options.size_frame:SetWidthOverride(width)end
                                local next_columns=math.max(1,math.min(max_columns,math.floor(width/cell_width)))
                                if next_columns~=columns then
                                    columns=next_columns; width_box:SetWidthOverride(columns*cell_width)
                                    for index,widget in ipairs(items)do position(widget,index)end
                                end
                            end
                        end
                        pcl15179_schedule(200,resize)
                    end
                    pcl15179_schedule(16,resize)
                    return {panel=panel,place=function(widget,index)items[index]=widget;position(widget,index)end}
                end,
                section=function(state,parent,title)
                    local frame=pcl151723_new(state.home,'VerticalBox')
                    local rule=pcl151723_new(state.home,'Border');rule:SetBrushColor({R=.28,G=.25,B=.15,A=.8})
                    local line=pcl151723_new(state.home,'SizeBox');line:SetHeightOverride(1);line:SetContent(rule)
                    pcl151723_vadd(frame,line,0,14)
                    local label=pcl151723_label(state.home,title,24,false);pcl151723_vadd(frame,label,0,12)
                    local surface=pcl151723_new(state.home,'Border')
                    surface:SetBrushColor({R=.006,G=.006,B=.004,A=.55});surface:SetPadding({Left=12,Top=8,Right=12,Bottom=12})
                    local body=pcl151723_new(state.home,'VerticalBox');surface:SetContent(body)
                    pcl151723_vadd(frame,surface,0,0);pcl151723_vadd(parent,frame,0,24)
                    return body
                end,
                inset=function(state,parent,child)
                    local frame=pcl151723_new(state.home,'Border')
                    frame:SetBrushColor({R=.024,G=.023,B=.018,A=1});frame:SetPadding({Left=12,Top=8,Right=12,Bottom=8})
                    frame:SetContent(child);pcl151723_vadd(parent,frame,4,12)
                end,
                card=function(state,parent,piece,selected,run)
                    -- Selection owns plain preview widgets, never a stock inventory
                    -- ViewModel. Keep the initialized hit-button style unchanged.
                    local content=pcl151723_new(state.home,'VerticalBox')
                    local preview=pcl151723_new(state.home,'Overlay')
                    local image=pcl151723_new(state.home,'Image')
                    local texture=piece.CachedPreviewImage
                    local has_preview=is_valid(texture)
                    if has_preview then image:SetBrushFromTexture(texture,true)end
                    image:SetVisibility(has_preview and 3 or 1)
                    local art_slot=preview:AddChildToOverlay(image);art_slot:SetHorizontalAlignment(0);art_slot:SetVerticalAlignment(0)
                    if not has_preview then
                        local placeholder=pcl151723_label(state.home,'No preview',20,true);placeholder:SetVisibility(3)
                        local slot=preview:AddChildToOverlay(placeholder);slot:SetHorizontalAlignment(2);slot:SetVerticalAlignment(2)
                    end
                    local art=pcl151723_new(state.home,'SizeBox');art:SetHeightOverride(292);art:SetClipping(1);art:SetContent(preview)
                    pcl151723_vadd(content,art,0,8)
                    local title=pcl151723_label(state.home,pcl151762_text(piece:GetPieceNameWithFallback()),22,false)
                    title:SetJustification(1);title:SetAutoWrapText(true);title:SetVisibility(3)
                    local title_box=pcl151723_new(state.home,'SizeBox');title_box:SetHeightOverride(72);title_box:SetClipping(1);title_box:SetContent(title)
                    pcl151723_vadd(content,title_box,0,2)
                    local count=pcl151723_label(state.home,tostring(#piece.WeaponDesignDefinition.AppliedSwordParts)..' parts',20,true)
                    count:SetJustification(1);count:SetVisibility(3);pcl151723_vadd(content,count,0,4)
                    local caption=pcl151723_label(state.home,'',18,false)
                    caption:SetJustification(1);caption:SetVisibility(3);pcl151723_vadd(content,caption,0,0)
                    local surface=pcl151723_new(state.home,'Border')
                    surface:SetBrushColor({R=.008,G=.008,B=.006,A=1});surface:SetPadding({Left=8,Top=8,Right=8,Bottom=8});surface:SetContent(content)
                    local face=pcl151723_new(state.home,'Overlay')
                    local visual=face:AddChildToOverlay(surface);visual:SetHorizontalAlignment(0);visual:SetVerticalAlignment(0)
                    local hit=pcl151762_button(state,nil,'','home_extension',{run=run,page=state.folder_page})
                    table.remove(state.buttons)
                    state.extension_buttons=state.extension_buttons or {};state.extension_buttons[#state.extension_buttons+1]=hit
                    hit:SetRenderOpacity(.001)
                    local target=face:AddChildToOverlay(hit);target:SetHorizontalAlignment(0);target:SetVerticalAlignment(0)
                    local border=pcl151723_new(state.home,'Border');border:SetPadding({Left=2,Top=2,Right=2,Bottom=2});border:SetContent(face)
                    local box=pcl151723_new(state.home,'SizeBox');box:SetWidthOverride(320);box:SetHeightOverride(464);box:SetClipping(1);box:SetContent(border)
                    parent:AddChild(box)
                    local function set_selected(value)
                        border:SetBrushColor(value and {R=.58,G=.51,B=.30,A=1}or {R=.19,G=.17,B=.11,A=1})
                        caption:SetText(pcl15171_to_text(value and 'ASSIGNED' or ''))
                    end
                    set_selected(selected)
                    return {widget=box,set_selected=set_selected}
                end,

                build_card=function(state,parent,group,members,open,edit,preview_path,remove)
                    local body=pcl151723_new(state.home,'VerticalBox')
                    local missing=0
                    for _,member in ipairs(members)do if not is_valid(member.piece)then missing=missing+1 end end
                    local frame=pcl151723_new(state.home,'Border')
                    frame:SetBrushColor({R=.003,G=.003,B=.002,A=1});frame:SetPadding({Left=0,Top=0,Right=0,Bottom=0})
                    local texture
                    if preview_path then
                        local file=io.open(preview_path,'rb')
                        if file then
                            file:close()
                            local rendering=StaticFindObject('/Script/Engine.Default__KismetRenderingLibrary')
                            local ok,value=pcall(function()return rendering:ImportFileAsTexture2D(state.home,preview_path)end)
                            if ok and is_valid(value)then texture=value end
                        end
                    end
                    if is_valid(texture)then
                        local image=pcl151723_new(state.home,'Image');image:SetBrushFromTexture(texture,true);image:SetVisibility(3);frame:SetContent(image)
                    else
                        local label=pcl151723_label(state.home,'Save in Forge for preview',18,true)
                        label:SetJustification(1);label:SetVisibility(3);frame:SetContent(label)
                    end
                    local preview=pcl151723_new(state.home,'SizeBox');preview:SetHeightOverride(292);preview:SetClipping(1);preview:SetContent(frame)
                    pcl151723_vadd(body,preview,0,8)
                    local title=pcl151723_label(state.home,group.name,22,false);title:SetJustification(1);title:SetAutoWrapText(true);title:SetVisibility(3)
                    local heading=pcl151723_new(state.home,'SizeBox');heading:SetHeightOverride(80);heading:SetClipping(1);heading:SetContent(title)
                    pcl151723_vadd(body,heading,0,2)
                    local summary=pcl151723_label(state.home,tostring(#members)..' swords'..(missing>0 and (' / '..missing..' missing')or''),20,true)
                    summary:SetJustification(1);summary:SetVisibility(3);pcl151723_vadd(body,summary,0,8)
                    local row=pcl151723_new(state.home,'HorizontalBox')
                    local actions={{caption='Open',run=open},{caption='Edit',run=edit}}
                    for _,action in ipairs(actions)do
                        local button=pcl151762_button(state,nil,action.caption,'home_extension',{run=action.run,page=state.folder_page})
                        table.remove(state.buttons)
                        state.extension_buttons=state.extension_buttons or {};state.extension_buttons[#state.extension_buttons+1]=button
                        button:SetMinDimensions(0,44)
                        if action.caption=='Open'then button:SetIsEnabled(missing==0)end
                        pcl151723_hadd(row,button,true,4)
                    end
                    pcl151723_vadd(body,row,0,2)
                    if remove then
                        local button=pcl151762_button(state,nil,state.multi_delete_group==group.id and 'Confirm delete' or 'Delete group','home_extension',{run=remove,page=state.folder_page})
                        table.remove(state.buttons)
                        state.extension_buttons[#state.extension_buttons+1]=button
                        button:SetMinDimensions(0,44)
                        pcl151723_vadd(body,button,0,2)
                    end
                    local surface=pcl151723_new(state.home,'Border');surface:SetBrushColor({R=.008,G=.008,B=.006,A=1})
                    surface:SetPadding({Left=10,Top=10,Right=10,Bottom=10});surface:SetContent(body)
                    local active=state.multi_edit_group and state.multi_edit_group.id==group.id
                    local border=pcl151723_new(state.home,'Border')
                    border:SetBrushColor(active and {R=.58,G=.51,B=.30,A=1}or {R=.24,G=.21,B=.13,A=1})
                    border:SetPadding({Left=2,Top=2,Right=2,Bottom=2});border:SetContent(surface)
                    local box=pcl151723_new(state.home,'SizeBox');box:SetWidthOverride(320);box:SetHeightOverride(remove and 552 or 504);box:SetClipping(1);box:SetContent(border)
                    parent:AddChild(box)
                    return box
                end,

                button=function(state,parent,caption,run)
                    local button=pcl151762_button(state,nil,caption,'home_extension',{run=run,page=state.folder_page})
                    table.remove(state.buttons) -- extension lifetime follows the folder page
                    state.extension_buttons=state.extension_buttons or {};state.extension_buttons[#state.extension_buttons+1]=button
                    local frame=pcl151723_new(state.home,'Border');frame:SetBrushColor({R=.20,G=.18,B=.12,A=1});frame:SetPadding({Left=1,Top=1,Right=1,Bottom=1})
                    local surface=pcl151723_new(state.home,'Border');surface:SetBrushColor({R=.016,G=.016,B=.012,A=1});surface:SetPadding({Left=0,Top=0,Right=0,Bottom=0})
                    surface:SetContent(button);frame:SetContent(surface);pcl151723_vadd(parent,frame,4,6);return button
                end,
            })end)
            if not success then log('PCL_FOLDER_TAB_ADAPTER_ERROR '..tostring(message))end
        end
    end
end

end
pcl151762_register_folder_tabs()
