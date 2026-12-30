"""Portable contract/fault tests; Windows CMD/Known Folder execution is separate."""
from __future__ import annotations
import argparse
from contextlib import redirect_stdout
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0,str(Path(__file__).resolve().parent))
import evidence_support as support
import run_evidence as driver


class EvidenceContract(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory(prefix="trackerhud-evidence-test-")
        self.root=Path(self.temp.name)
        self.env=support.clean_environment(self.root/"isolated")
        self.logs=self.root/"logs";self.logs.mkdir()
        self.delivery=self.root/"delivery";self.delivery.mkdir()

    def tearDown(self):
        self.temp.cleanup()

    def repo(self):
        root=self.root/"repo";root.mkdir()
        subprocess.run(["git","init","-q","-b","dev",str(root)],check=True,env=self.env)
        (root/"README").write_text("fixture\n",encoding="utf-8")
        subprocess.run(["git","-C",str(root),"add","README"],check=True,env=self.env)
        subprocess.run(["git","-C",str(root),"-c","user.name=Evidence Test","-c",
                        "user.email=test@example.invalid","commit","-qm","fixture"],check=True,env=self.env)
        return root

    def package(self):
        payload=self.root/"payload";payload.mkdir()
        (payload/"raw.log").write_bytes(b"original\r\nPASS\r\n")
        archive=self.root/"evidence.zip"
        records=support.package_evidence(payload,{"automation_status":"PASS"},archive)
        return archive,records

    def args(self,**kw):
        values=dict(profile="lua-m1",nvim=self.root/"missing-nvim",parser_root=None,
                    output_dir=self.delivery,scratch_dir=self.root/"scratch",stage_timeout=5,log_limit=1024*1024)
        values.update(kw);return argparse.Namespace(**values)

    def read_manifest(self):
        archives=list(self.delivery.glob("*.zip"));self.assertEqual(len(archives),1)
        with zipfile.ZipFile(archives[0]) as archive:
            manifest=json.loads(archive.read("manifest.json"))
        side=Path(str(archives[0])+".sha256").read_bytes()
        self.assertEqual(side,(hashlib.sha256(archives[0].read_bytes()).hexdigest()+"  "+archives[0].name+"\n").encode())
        return manifest

    def test_verified_pair_and_raw_bytes(self):
        archive,records=self.package()
        result=support.publish_pair(archive,records,self.delivery,"unique")
        self.assertEqual(result["status"],"VERIFIED")
        self.assertFalse(result["pair_is_atomic"])
        with zipfile.ZipFile(result["zip"]) as package:
            self.assertEqual(package.read("raw.log"),b"original\r\nPASS\r\n")

    def test_collision_preserves_prior_pair(self):
        archive,records=self.package();support.publish_pair(archive,records,self.delivery,"same")
        before={p.name:p.read_bytes() for p in self.delivery.iterdir()}
        with self.assertRaises(FileExistsError): support.publish_pair(archive,records,self.delivery,"same")
        self.assertEqual(before,{p.name:p.read_bytes() for p in self.delivery.iterdir()})

    def test_partial_delivery_never_overwrites_sidecar(self):
        archive,records=self.package()
        (self.delivery/"same.zip.sha256").write_bytes(b"existing")
        with self.assertRaises(FileExistsError): support.publish_pair(archive,records,self.delivery,"same")
        self.assertTrue((self.delivery/"same.zip").is_file())
        self.assertEqual((self.delivery/"same.zip.sha256").read_bytes(),b"existing")

    def test_recovery_only_completes_matching_pair(self):
        archive,records=self.package()
        support.copy_exclusive(archive,self.delivery/"recover.zip")
        result=support.publish_pair(archive,records,self.delivery,"recover",recover=True)
        self.assertEqual(result["status"],"VERIFIED")
        self.assertEqual(support.publish_pair(archive,records,self.delivery,"recover",recover=True)["sha256"],result["sha256"])

    def test_recovery_rejects_wrong_existing_zip(self):
        archive,records=self.package();(self.delivery/"recover.zip").write_bytes(b"unrelated")
        with self.assertRaises(support.EvidenceError): support.publish_pair(archive,records,self.delivery,"recover",recover=True)
        self.assertEqual((self.delivery/"recover.zip").read_bytes(),b"unrelated")

    def test_zip_member_corruption_is_not_verified(self):
        archive,records=self.package()
        bad=self.root/"bad.zip"
        with zipfile.ZipFile(bad,"w") as z:
            for r in records:z.writestr(r["path"],b"corrupt")
        with self.assertRaises(support.EvidenceError):support.verify_zip(bad,records)

    def test_unsafe_and_duplicate_member_inventory(self):
        archive,records=self.package()
        with self.assertRaises(support.EvidenceError):support.verify_zip(archive,[*records,records[0]])
        for name in ("../secret","/absolute","C:/file","a\\b","./file","a//file"):
            self.assertFalse(support.safe_relative(name))
        self.assertTrue(support.safe_relative("logs/test.stdout.log"))

    @unittest.skipIf(os.name=="nt","Symlink creation privilege not assumed")
    def test_symlink_evidence_refused(self):
        payload=self.root/"payload";payload.mkdir();(payload/"link").symlink_to(__file__)
        with self.assertRaises(support.EvidenceError):support.member_inventory(payload)

    def test_process_red_preserves_exit_and_stderr(self):
        r=support.capture("red",[sys.executable,"-I","-c","import sys;print('reason',file=sys.stderr);sys.exit(7)"],self.root,self.env,self.logs,5,1024)
        self.assertEqual((r["status"],r["exit_code"]),("RED",7))
        self.assertIn(b"reason",(self.logs/r["logs"]["stderr"]).read_bytes())

    def test_timeout_is_bounded_red(self):
        r=support.capture("timeout",[sys.executable,"-I","-c","import time;time.sleep(30)"],self.root,self.env,self.logs,.1,1024)
        self.assertEqual(r["status"],"RED");self.assertEqual(r["reason"],"stage timeout")
        self.assertLess(r["elapsed_seconds"],12)

    def test_noisy_stage_is_capped_and_red(self):
        r=support.capture("noisy",[sys.executable,"-I","-c","print('X'*100000)"],self.root,self.env,self.logs,5,1024)
        self.assertEqual(r["status"],"RED");self.assertTrue(r["output_limited"])
        self.assertLessEqual((self.logs/r["logs"]["stdout"]).stat().st_size,1024)

    def test_log_collision_prevents_execution(self):
        sentinel=self.root/"must-not-exist"
        (self.logs/"reserved.stdout.log").write_bytes(b"original")
        with self.assertRaises(FileExistsError):support.capture("reserved",[sys.executable,"-I","-c",f"open({str(sentinel)!r},'w').write('bad')"],self.root,self.env,self.logs)
        self.assertFalse(sentinel.exists());self.assertEqual((self.logs/"reserved.stdout.log").read_bytes(),b"original")

    def test_clean_source_identity_tuple(self):
        root=self.repo();before=support.source_identity(root,self.env)
        self.assertEqual(before["branch"],"dev");self.assertEqual(len(before["commit"]),40)
        self.assertTrue(support.same_source(before,support.source_identity(root,self.env)))
        for key in ("branch","commit","tree","clean"):
            after=dict(before);after[key]="changed";self.assertFalse(support.same_source(before,after))

    def test_dirty_and_wrong_branch_refuse_without_mutation(self):
        root=self.repo();(root/"README").write_text("dirty")
        with self.assertRaises(support.Blocked):support.source_identity(root,self.env)
        self.assertEqual((root/"README").read_text(),"dirty")
        subprocess.run(["git","-C",str(root),"checkout","-q","--","README"],check=True,env=self.env)
        subprocess.run(["git","-C",str(root),"branch","-m","main"],check=True,env=self.env)
        with self.assertRaises(support.Blocked):support.source_identity(root,self.env)
        self.assertEqual(support.git_output(root,["branch","--show-current"],self.env),"main")

    def test_assume_unchanged_cannot_hide_modified_source(self):
        root=self.repo();subprocess.run(["git","-C",str(root),"update-index","--assume-unchanged","README"],check=True,env=self.env)
        (root/"README").write_text("hidden edit")
        with self.assertRaises(support.Blocked):support.source_identity(root,self.env)

    @unittest.skipIf(os.name=="nt","Symlink creation privilege not assumed")
    def test_tracked_symlink_source_refused(self):
        root=self.repo();(root/"link").symlink_to("README")
        subprocess.run(["git","-C",str(root),"add","link"],check=True,env=self.env)
        subprocess.run(["git","-C",str(root),"-c","user.name=Evidence Test","-c",
                        "user.email=test@example.invalid","commit","-qm","symlink"],check=True,env=self.env)
        with self.assertRaises(support.Blocked):support.source_identity(root,self.env)

    def test_timeout_kills_descendant_before_later_effect(self):
        sentinel=self.root/"late-child-effect"
        child="import time;time.sleep(2);open("+repr(str(sentinel))+",'w').write('bad')"
        parent="import subprocess,sys,time;subprocess.Popen([sys.executable,'-I','-c',"+repr(child)+"]);print('spawned',flush=True);time.sleep(30)"
        result=support.capture("descendant",[sys.executable,"-I","-c",parent],self.root,self.env,self.logs,.5,1024)
        self.assertEqual(result["status"],"RED")
        self.assertEqual(result["reason"],"stage timeout")
        import time
        time.sleep(2.1)
        self.assertFalse(sentinel.exists(),"timed-out child process survived to mutate fixture")

    def test_environment_isolation_removes_injected_paths(self):
        personal=self.root/"personal";personal.mkdir();sentinel=personal/"init.lua";sentinel.write_text("untouched")
        with patch.dict(os.environ,{"HOME":str(personal),"VIMINIT":"evil","LUA_PATH":"evil","GIT_DIR":"evil","NVIM_APPNAME":"personal"}):
            env=support.clean_environment(self.root/"sandbox")
        for name in ("VIMINIT","LUA_PATH","GIT_DIR","NVIM_APPNAME"):self.assertNotIn(name,env)
        for name in ("HOME","USERPROFILE","APPDATA","LOCALAPPDATA","XDG_CONFIG_HOME","XDG_DATA_HOME"):
            self.assertTrue(Path(env[name]).is_relative_to(self.root/"sandbox"))
        self.assertEqual(sentinel.read_text(),"untouched")

    def test_parser_profile_rejected_and_standalone_copied(self):
        bad=self.root/"nvim-data"/"lazy"/"nvim-treesitter";bad.mkdir(parents=True)
        with self.assertRaises(support.Blocked):driver.copy_parsers(bad,self.root/"out")
        root=self.root/"parsers";(root/"parser").mkdir(parents=True)
        (root/"parser"/"lua.so").write_bytes(b"test parser bytes, not an executable qualification")
        (root/"init.lua").write_text("must not load/copy")
        records=driver.copy_parsers(root,self.root/"out")
        self.assertEqual(len(records),1);self.assertFalse((self.root/"out"/"init.lua").exists())
        self.assertEqual((self.root/"out"/"parser"/"lua.so").read_bytes(),(root/"parser"/"lua.so").read_bytes())

    def test_missing_nvim_delivers_blocked_and_not_run(self):
        root=self.repo();before=support.source_identity(root,self.env)
        with redirect_stdout(io.StringIO()):rc=driver.run(self.args(),source=root)
        self.assertEqual(rc,2);manifest=self.read_manifest()
        self.assertEqual(manifest["automation_status"],"BLOCKED")
        self.assertTrue(all(c["status"]=="NOT_RUN" for c in manifest["cases"]))
        self.assertTrue(support.same_source(before,support.source_identity(root,self.env)))
        self.assertEqual(len(manifest["stages"]),0)

    def test_dirty_source_still_delivers_original_failure(self):
        root=self.repo();(root/"README").write_text("dirty")
        with redirect_stdout(io.StringIO()):rc=driver.run(self.args(),source=root)
        self.assertEqual(rc,2);manifest=self.read_manifest()
        self.assertIn("dirty",manifest["failure_reason"])
        self.assertEqual(manifest["automation_status"],"BLOCKED")
        self.assertEqual(manifest["source_preflight"]["branch"],"dev")
        self.assertFalse(manifest["source_preflight"]["clean"])
        self.assertFalse(manifest["source_preflight"]["admitted"])
        self.assertFalse(manifest["source_postflight"]["clean"])
        self.assertEqual((root/"README").read_text(),"dirty")

    def test_source_movement_postflight_cannot_be_green(self):
        root=self.repo();real=support.source_identity;calls=0
        def changed(*args,**kwargs):
            nonlocal calls
            calls+=1
            if calls==2:(root/"README").write_text("concurrent change")
            return real(*args,**kwargs)
        with patch.object(driver,"source_identity",side_effect=changed),redirect_stdout(io.StringIO()):
            rc=driver.run(self.args(),source=root)
        self.assertEqual(rc,1);manifest=self.read_manifest()
        self.assertEqual(manifest["automation_status"],"RED")
        self.assertIn("postflight",manifest["failure_reason"])

    @unittest.skipIf(os.name=="nt","Real Known Folder qualification is a separate native gate")
    def test_no_desktop_is_truthfully_retained_not_claimed(self):
        root=self.repo()
        with redirect_stdout(io.StringIO()):rc=driver.run(self.args(output_dir=None),source=root)
        self.assertEqual(rc,2)
        self.assertEqual(list(self.delivery.glob("*.zip")),[])
        records=list((self.root/"scratch").glob("*/delivery.json"));self.assertEqual(len(records),1)
        record=json.loads(records[0].read_text())
        self.assertEqual(record["delivery"]["status"],"FAILED")
        self.assertTrue((records[0].parent/"evidence.zip").exists())

    def test_git_unavailable_delivers_blocked_with_failure_logs(self):
        root=self.repo()
        env=support.clean_environment(self.root/"no-git");env["PATH"]=""
        with patch.object(driver,"clean_environment",return_value=env),redirect_stdout(io.StringIO()):
            rc=driver.run(self.args(),source=root)
        self.assertEqual(rc,2)
        manifest=self.read_manifest()
        self.assertEqual(manifest["automation_status"],"BLOCKED")
        self.assertTrue(all(c["status"]=="NOT_RUN" for c in manifest["cases"]))
        self.assertTrue(manifest["source_checks"])
        self.assertEqual(manifest["source_checks"][0]["status"],"BLOCKED")

    def test_capture_cannot_resolve_a_tool_from_parent_path(self):
        environment=dict(self.env);environment["PATH"]=""
        marker=self.root/"not-executed"
        result=support.capture("missing-path",["git","--version"],self.root,environment,self.logs)
        self.assertEqual(result["status"],"BLOCKED")
        self.assertIsNone(result["exit_code"])
        self.assertIn("selected PATH",(self.logs/result["logs"]["stderr"]).read_text())
        self.assertFalse(marker.exists())

    def test_wrong_root_does_not_fall_back_to_parent(self):
        root=self.repo();nested=root/"nested";nested.mkdir()
        with self.assertRaisesRegex(support.Blocked,"Wrong worktree root"):
            support.source_identity(nested,self.env)
        self.assertTrue((root/"README").is_file())

    def test_concurrent_same_stem_has_one_verified_winner(self):
        from concurrent.futures import ThreadPoolExecutor
        archive,records=self.package()
        def attempt():
            try:
                return support.publish_pair(archive,records,self.delivery,"race")["status"]
            except FileExistsError:
                return "COLLISION"
        with ThreadPoolExecutor(max_workers=2) as pool:
            results=list(pool.map(lambda _:attempt(),range(2)))
        self.assertEqual(sorted(results),["COLLISION","VERIFIED"])
        support.verify_zip(self.delivery/"race.zip",records)

    def test_delivery_failure_keeps_original_raw_package(self):
        root=self.repo();destination=self.root/"not-directory";destination.write_text("sentinel")
        with redirect_stdout(io.StringIO()):
            rc=driver.run(self.args(output_dir=destination),source=root)
        self.assertEqual(rc,2)
        record=json.loads(next((self.root/"scratch").glob("*/delivery.json")).read_text())
        self.assertEqual(record["delivery"]["status"],"FAILED")
        self.assertEqual(destination.read_text(),"sentinel")
        retained=Path(record["delivery"]["retained_directory"])/"evidence.zip"
        self.assertTrue(retained.is_file())
        with zipfile.ZipFile(retained) as z:
            self.assertEqual(json.loads(z.read("manifest.json"))["automation_status"],"BLOCKED")

    def test_aggregate_byte_cap_refuses_package(self):
        payload=self.root/"bounded";payload.mkdir()
        (payload/"one").write_bytes(b"x"*8);(payload/"two").write_bytes(b"y"*8)
        with patch.object(support,"MAX_PACKAGE",10),self.assertRaises(support.EvidenceError):
            support.member_inventory(payload)

    def test_required_stage_failure_is_red_not_missing_prerequisite(self):
        # Exercise the actual dispatcher to the source/installed guard with
        # deterministic fake tool admission. No fake stage is a native PASS.
        root=self.repo();binary=self.root/"fake-nvim";binary.write_text("test placeholder")
        original_capture=support.capture
        def fake_capture(name,command,cwd,env,logs,*args,**kwargs):
            if name.startswith(("preflight-","postflight-","after-staging-")):
                return original_capture(name,command,cwd,env,logs,*args,**kwargs)
            if name.startswith(("stage-","pin-")):
                record=original_capture(name,command,cwd,env,logs,*args,**kwargs)
                if record["status"]!="PASS":
                    record["reason"]=(logs/record["logs"]["stderr"]).read_text(errors="replace")
                return record
            stdout=b"";code=0
            if name=="isolated-paths":
                stdout=json.dumps({k:str(Path(env[v])/"nvim") for k,v in (
                    ("data","XDG_DATA_HOME"),("config","XDG_CONFIG_HOME"),
                    ("state","XDG_STATE_HOME"),("cache","XDG_CACHE_HOME"))}).encode()
            elif name=="parser-preflight":
                stdout=json.dumps({"runtime":str(self.root),"parsers":[]}).encode()
            elif name=="identity-before":code=1
            for channel,data in (("stdout",stdout),("stderr",b"identity mismatch" if code else b"")):
                (logs/(name+"."+channel+".log")).write_bytes(data)
            return {"name":name,"status":"RED" if code else "PASS","exit_code":code,
                    "reason":None,"logs":{k:name+"."+k+".log" for k in ("stdout","stderr")}}
        # This fake fixture does not contain the production test inventory.
        original_read=Path.read_text
        with patch.object(driver,"capture",side_effect=fake_capture), \
             patch.object(driver,"staged_inputs",return_value=[]), \
             patch.object(driver.Path,"read_text",autospec=True) as read,redirect_stdout(io.StringIO()):
            # Only the count file is absent; preserve ordinary transcript reads.
            read.side_effect=lambda path,*a,**kw: "" if path.name=="run_tests.bat" else original_read(path,*a,**kw)
            rc=driver.run(self.args(nvim=binary),source=root)
        self.assertEqual(rc,1)
        manifest=self.read_manifest()
        self.assertEqual(manifest["automation_status"],"RED")
        self.assertIn("identity guard",manifest["failure_reason"])
        self.assertTrue(all(c["status"]=="NOT_RUN" for c in manifest["cases"]))

    def test_runtime_path_keeps_declared_bundled_parsers_only(self):
        binary=self.root/"standalone"/"bin"/"nvim"
        command=driver.runtime_command(binary)
        script=command[command.index("--cmd")+1]
        self.assertIn(json.dumps(str(binary.parent.parent/"lib"/"nvim")),script)
        self.assertIn("vim.opt.runtimepath=paths",script)
        self.assertNotIn("runtimepath:append",script)
        self.assertIn("--noplugin",command)

    def test_profiles_preserve_cases_and_declare_real_parser_requirements(self):
        from evidence_plan import LUA_M1, CROSS_ADAPTER, PROFILES, validate_profile
        self.assertEqual((len(LUA_M1), len(CROSS_ADAPTER)), (17, 8))
        self.assertEqual(len(set(LUA_M1 + CROSS_ADAPTER)), 25)
        self.assertEqual(PROFILES["lua-m1-cross"]["tests"], LUA_M1 + CROSS_ADAPTER)
        for plan in PROFILES.values():
            validate_profile(plan)
        self.assertNotIn("analysis_snapshot_contract_smoke.lua", LUA_M1)
        self.assertIn("analysis_snapshot_contract_smoke.lua", CROSS_ADAPTER)
        invalid = {"tests": ["analysis_snapshot_contract_smoke.lua"], "parsers": ["lua", "c"]}
        with self.assertRaisesRegex(ValueError, "cpp"):
            validate_profile(invalid)
        with self.assertRaisesRegex(ValueError, "Empty/duplicate"):
            validate_profile({"tests": ["one.lua", "one.lua"], "parsers": ["lua"]})

    def test_dispatch_precedes_legacy_mutations(self):
        source=Path(__file__).resolve().parents[1]
        body=(source/"tracker_full.bat").read_text()
        dispatch=body.index('if /i "%~1"=="evidence" goto :evidence')
        self.assertLess(dispatch,body.index('git pull --ff-only'))
        self.assertLess(dispatch,body.index('Lazy! sync'))
        route=body[body.index('\n:evidence\n'):]
        self.assertNotIn('git pull',route);self.assertNotIn('Lazy!',route)
        self.assertIn('exit /b %errorlevel%',route)
        self.assertNotIn('set /p',route.lower())


if __name__=="__main__":
    unittest.main(verbosity=2)
