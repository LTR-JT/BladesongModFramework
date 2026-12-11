-- Pure policy: identification must finish before any dependent gameplay runtime starts.
local G={}
function G.check(identity,profile,profiles)
 if identity.ready~=true then return false,'Checking game version','identifying'end
 if not profile or profile.id=='unknown' or not identity.sha256 or profile.sha256~=identity.sha256:lower()then
  return false,'Game version mismatch: no verified compatibility profile for '..tostring(identity.branch or 'unknown')..' build '..tostring(identity.buildid or 'unknown'),'version-mismatch'
 end
 if identity.buildid and profile.buildid and tostring(identity.buildid)~=tostring(profile.buildid)then
  return false,'Game version mismatch: Steam build disagrees with the executable profile','version-mismatch'
 end
 if profiles then
  local found=false
  for _,id in ipairs(profiles)do if id==profile.id then found=true end end
  if not found then return false,'Game version mismatch: this mod has no adapter for '..profile.id,'version-mismatch'end
 end
 return true,nil,'compatible'
end
return G
