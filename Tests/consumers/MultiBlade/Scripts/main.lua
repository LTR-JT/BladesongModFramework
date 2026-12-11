-- Stable entrypoint. Game integration is maintained by the framework.
local scripts=assert(debug.getinfo(1,'S').source:match('^@(.*[\\/])'))
local root=scripts..'../../shared/BladesongFramework/'
local ok,F=pcall(function()return assert(loadfile(root..'api.lua'))(root)end)
if not ok then print('[ForgeExpanded] Framework is required.\n');return end
F.Ready(function()
 assert(F.BindMod('MultiBlade'))
 local started,why=F.StartIntegration('forge.expanded')
 if not started then print('[ForgeExpanded] '..tostring(why)..'\n')end
end)
