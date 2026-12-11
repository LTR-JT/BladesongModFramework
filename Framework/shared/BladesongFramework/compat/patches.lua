-- Framework-owned JSON patch packs are selected by executable hash, never branch alone.
local root,J=...
local index={
 ['309b3f1c0406e524425c8fdf72a0e71599de09c08c74843225c2e2d311a68acf']='bleedingedge-27260555.json',
 ['8f722530c950e464fee2a49ef17de9073ddc4caac06935d07a7ff783e0614c9e']='bleedingedge-26977097.json',
 ['7e8639a455a57678d8aef90dc72d4b8be2caedf86911f2a3a1e2b1dfe0c2663d']='bleedingedge-26945672.json',
 ['cb6a1687dd2c7c9c5ec8065baf7094f72b098200601f2348816975f384804eb7']='bleedingedge-26892804.json',
 ['10a1e8198a781b50756ff010d03fcec941439ee465da2c3730f78a34edb67963']='bleedingedge-26811434.json',
 ['a5a26d2fbce13ffe87c9ca5cdcc8359c13d517433ad54ef636a54af75ec52aef']='bleedingedge-26590439.json',
 ['a64202ae9a2f62d4e50e53f4b3f5a9df525dfcd0f1d1230531ed600c434268d0']='main-26433453.json',
 ['0928484ccb4accf4a4bf7fa51e438a70ba92b08556d502631cfb3f8c9fa86985']='main-26400894-anchor-test.json',
 ['de710959ec9959eef9904ac4dee3763d94e92994e9b28e63baa5b50bae8993d5']='main-25431485.json',
 ['ab7ef68cf68f04fd8a405e437eec49b979f1f225ac4a799827ba27c776b4721e']='bleedingedge-25940006.json'
}
local P={}
function P.select(identity)
 local hash=tostring(identity.sha256 or ''):lower()
 local file=index[hash]
 if not file then return {schema_version=1,id='unknown',branch='unknown',status='Unrecognized executable; reflected capability probes only',overrides={},native_helpers={}}end
 local f=assert(io.open(root..'compat/builds/'..file,'rb'),'Compatibility patch pack missing')
 local raw=f:read(262145);f:close();assert(#raw<=262144,'Compatibility patch pack too large')
 local patch=J.decode(raw)
 assert(patch.schema_version==1 and patch.sha256==hash,'Compatibility patch fingerprint/schema mismatch')
 assert(patch.branch=='main'or patch.branch=='bleedingedge','Invalid patch branch')
 if identity.branch~='unknown'and identity.branch~=nil and identity.branch~=patch.branch then
  return {schema_version=1,id='unknown',branch=identity.branch,status='Executable and branch evidence disagree',overrides={},native_helpers={}}
 end
 if identity.buildid and patch.buildid and tostring(identity.buildid)~=tostring(patch.buildid)then
  return {schema_version=1,id='unknown',branch=identity.branch,status='Executable and Steam build evidence disagree',overrides={},native_helpers={}}
 end
 for category,values in pairs(patch.overrides or {})do
  assert(({objects=true,classes=true,functions=true,events=true,capabilities=true,properties=true})[category],'Invalid mapping category')
  for key,value in pairs(values)do assert(type(key)=='string'and(type(value)=='string'or value==false),'Invalid mapping override')end
 end
 for name,helper in pairs(patch.native_helpers or {})do
  assert(name:match('^[%w_%-]+%.dll$')and type(helper)=='table','Invalid native helper entry')
  if helper.path then assert(helper.path:match('^native/[%w_%-]+/[%w_%-]+%.dll$'),'Invalid framework helper path')end
 end
 return patch
end
return P
