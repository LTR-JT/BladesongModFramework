"""Exercise the real Lua-to-DLL service boundary in a fake game install."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "Framework/BladesongModFramework/Scripts"
SHARED = ROOT / "Framework/shared/BladesongFramework"


class LocalService(unittest.TestCase):
    def test_runtime_services(self):
        with tempfile.TemporaryDirectory(prefix="service fixture ", dir=ROOT / "Tests") as temp:
            base = Path(temp)
            steamapps = base / "steamapps"
            win64 = steamapps / "common/Bladesong/Bladesong/Binaries/Win64"
            mods = win64 / "ue4ss/Mods"
            scripts = mods / "BladesongModFramework/Scripts"
            scripts.mkdir(parents=True)
            shared = mods / "shared/BladesongFramework"
            shared.mkdir(parents=True)
            shutil.copyfile(SCRIPTS / "bmf-local-service.dll", scripts / "bmf-local-service.dll")
            exe = win64 / "Bladesong-Win64-Shipping.exe"
            shutil.copyfile(sys.executable, exe)
            digest = hashlib.sha256(exe.read_bytes()).hexdigest()
            manifest = steamapps / "appmanifest_2305640.acf"
            saves = base / "SaveGames"
            (saves / "profile").mkdir(parents=True)
            (saves / "profile/CreativeMode.sav").write_bytes(b"save")
            (saves / "ignore.txt").write_bytes(b"ignore")
            (saves / "profile/second.SAV").write_bytes(b"save")
            data = scripts.parent / "Data"
            data.mkdir()
            (data / "settings.json").write_text('{"existing":true}')
            ordinary = mods / 'Ordinary'
            ordinary.mkdir()
            (ordinary / 'mod.json').write_text('{"name":"Ordinary","version":"2.0.0","game_builds":["older-build"]}')
            (ordinary / 'enabled.txt').write_text('')
            (mods / 'NoManifest').mkdir()
            (mods / 'mods.txt').write_text('Ordinary : 0\nNoManifest : 1\n')
            script = base / "fixture.lua"
            script.write_text(r"""
local source,root,manifest,saveRoot,settingsPath,digest=...
local J=assert(loadfile(source..'json.lua'))()
local F={_json=J,errors={}}
local C=assert(loadfile(source..'worker_client.lua'))(root,F)
local function job(operation,args)
 local result
 C.StartJob(operation,args,function(value)result=value end)
 local deadline=os.time()+10
 repeat C.Poll() until result or os.time()>deadline
 assert(result,'Local service timed out: '..operation)
 assert(#F.errors==0,table.concat(F.errors,'\n'))
 return result
end
for beta,branch in pairs({public='main',bleedingedge='bleedingedge',other='unknown'}) do
 local file=assert(io.open(manifest,'wb'))
 file:write('"AppState" { "buildid" "123" "BetaKey" "'..beta..'" }')
 file:close()
 local result=job('identify',{})
 assert(result.status=='complete',result.error)
 assert(result.identity.sha256==digest)
 assert(result.identity.branch==branch and result.identity.buildid=='123')
end
local result=job('list-saves',{source=saveRoot})
assert(result.status=='complete',result.error)
assert(#result.files==2)
for _,entry in ipairs(result.files) do
 assert(entry.source:sub(1,#saveRoot+1)==saveRoot..'/')
 assert(entry.source:lower():match('%.sav$'))
end
assert(job('list-saves',{source=saveRoot..'/profile'}).status=='failed')
local backup=job('prepare-save-backup',{source=saveRoot})
assert(backup.status=='complete',backup.error)
assert(#backup.files==2)
assert(backup.target:match('/BMF_SaveBackups/job_[%w_]+$'))
local output=assert(io.open(backup.target..'/profile/fixture.sav','wb'))
assert(output:close())
assert(job('prepare-save-backup',{source=saveRoot..'/profile'}).status=='failed')
assert(job('install',{}).status=='failed')
for _,value in ipairs({false,true}) do
 local result=job('settings',{settings={existing=value}})
 assert(result.status=='complete',result.error)
 local file=assert(io.open(settingsPath,'rb'))
 assert(J.decode(file:read('*a')).existing==value)
 file:close()
end
local inventory=job('diagnostics-inventory',{})
assert(inventory.status=='complete'and #inventory.mods==3)
assert(inventory.mods[1].folder=='BladesongModFramework')
assert(inventory.mods[2].folder=='NoManifest'and inventory.mods[2].enabled==true)
assert(inventory.mods[3].folder=='Ordinary'and inventory.mods[3].enabled_marker==true and inventory.mods[3].mods_txt_enabled==false)
assert(inventory.mods[3].enabled=='conflicting enablement signals')
local result=job('diagnostics',{report={schema_version=1,game={steam_build='fixture'},mods={}},text='fixture diagnostics\n'})
assert(result.status=='complete'and result.saved_logs_copy==true,J.encode(result))
""", encoding="utf-8")
            local_appdata = base / 'LocalAppData'
            env = os.environ.copy()
            env['LOCALAPPDATA'] = str(local_appdata)
            subprocess.run(
                [
                    os.environ["BMF_TEST_LUA"], str(script), SHARED.as_posix() + "/",
                    shared.as_posix() + "/", manifest.as_posix(), saves.as_posix(),
                    (data / "settings.json").as_posix(), digest,
                ],
                timeout=40, check=True, env=env,
            )
            self.assertEqual(list(scripts.parent.glob("job_*")), [])
            logs = local_appdata / 'Bladesong/Saved/Logs'
            snapshot = json.loads((logs / 'BMF_ModDiagnostics.json').read_text())
            self.assertEqual(snapshot['diagnostics']['game']['steam_build'], 'fixture')
            self.assertIn('process_creation_ticks', snapshot['session'])
            self.assertIn('fixture diagnostics', (logs / 'BMF_ModDiagnostics.txt').read_text())
            crashes = local_appdata / 'Bladesong/Saved/Crashes'
            contexts = {}
            pid = snapshot['session']['process_id']
            for name, process_id, seconds in [('matching', pid, 0), ('other-process', pid + 1, 0), ('reused-pid', pid, 99999), ('existing', pid, 0)]:
                folder = crashes / ('UECC-' + name)
                folder.mkdir(parents=True)
                xml = folder / 'CrashContext.runtime-xml'
                xml.write_text(f'<RuntimeProperties><ProcessId>{process_id}</ProcessId><SecondsSinceStart>{seconds}</SecondsSinceStart></RuntimeProperties>')
                contexts[xml] = xml.read_bytes()
            existing = crashes / 'UECC-existing/BMF_ModDiagnostics.json'
            existing.write_text('existing attachment must survive')
            second = base / 'next_launch.lua'
            second.write_text("""
local source,root=...
local J=assert(loadfile(source..'json.lua'))()
local C=assert(loadfile(source..'worker_client.lua'))(root,{_json=J,errors={}})
local result
C.StartJob('diagnostics',{report={game={steam_build='different-session'}},text='new session'},function(r)result=r end)
local deadline=os.time()+10
repeat C.Poll() until result or os.time()>deadline
assert(result and result.status=='complete'and result.attached_crashes==1)
""", encoding='utf-8')
            subprocess.run([os.environ['BMF_TEST_LUA'], str(second), SHARED.as_posix()+'/', shared.as_posix()+'/'], env=env, check=True, timeout=15)
            attachment = json.loads((crashes / 'UECC-matching/BMF_ModDiagnostics.json').read_text())
            self.assertEqual(attachment['diagnostics']['game']['steam_build'], 'fixture')
            self.assertEqual(attachment['session']['process_id'], pid)
            for name in ['other-process', 'reused-pid']:
                self.assertFalse((crashes / ('UECC-' + name) / 'BMF_ModDiagnostics.json').exists())
            self.assertEqual(existing.read_text(), 'existing attachment must survive')
            for xml, original in contexts.items():
                self.assertEqual(xml.read_bytes(), original, 'Engine crash context must not be modified')


if __name__ == "__main__":
    unittest.main()
