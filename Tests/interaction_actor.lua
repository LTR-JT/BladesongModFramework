local root=assert(os.getenv('BMF_TEST_ROOT'))..'/Framework/shared/BladesongFramework/'
local file=assert(io.open(root..'integrations/forge_expanded.lua'));local source=file:read('*a');file:close()
local collect=assert(source:match('local function presentation_actors(.-)\nend\n\nlocal function hide_preview_presentation'))
local hide=assert(source:match('local function hide_preview_presentation(.-)\nend\n\nlocal function hide_preview_environment'))
local actor_class={};local hidden={}
local env={pairs=pairs,ipairs=ipairs,pcall=pcall,valid=function(o)return type(o)=='table'end,
 find=function(path)assert(path=='/Script/Engine.Actor');return actor_class end,
 hide_actor=function(actor)hidden[actor:GetAddress()]=true end}
local collector,hider=assert(load('local presentation_actors=function'..collect..'\nend\nlocal hide_preview_presentation=function'..hide..'\nend\nreturn presentation_actors,hide_preview_presentation','presentation','t',env))()
local function interaction(id,is_actor)
 return {GetAddress=function()return id end,IsA=function(_,class)assert(class==actor_class);return is_actor end}
end
local active,temporary=interaction(1,true),interaction(2,true)
local record={owner={},host={},frontend={BladeInteraction=temporary},actors={},helpers={}}
hider(record,{BladeInteraction=active},{})
assert(hidden[2]and not hidden[1]and record.helpers[2]==temporary,'Quarantine the temporary interaction Actor while preserving the active one')
assert(collector({}, {BladeInteraction=interaction(3,false)})[3]==nil,'Older UObject interactions must not be treated as Actors')
print('PASS: promoted blade interaction Actors are quarantined without hiding active helpers; old UObject profiles remain supported')
