"""Exercise bake orchestration without a GPU or changing project assets."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class BakeWorkflowTest(unittest.TestCase):
    def run_bake(self, mode="success", override=None):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for directory in ("tools/bake", "tests", "maps/lightmaps", "models/maps", "bin"):
                (root / directory).mkdir(parents=True)
            for name in ("tools/bake_lightmap.sh", "tools/import_project.sh", "tests/lock.sh"):
                shutil.copy2(ROOT / name, root / name)
            (root / "maps/demo.tscn").write_text("scene")
            (root / "models/maps/demo.glb").write_text("model")
            (root / "maps/lightmaps/demo.exr").write_text("original")
            (root / "project.godot").write_text("config_version=5\n")
            git = root / "bin/git"
            git.write_text('''#!/usr/bin/env python3
import os, sys
if sys.argv[1] == 'ls-files':
    for name in ['project.godot', 'maps/demo.tscn', 'models/maps/demo.glb']:
        sys.stdout.buffer.write(name.encode() + b'\\0')
''')
            engine = root / "bin/fake-godot"
            engine.write_text('''#!/usr/bin/env python3
import os, pathlib, sys
args = sys.argv[1:]
root = pathlib.Path.cwd()
with open(os.environ['CALLS'], 'a') as f:
    f.write(str(root) + ' ' + ' '.join(args) + '\\n')
if '-e' in args:
    for name in ['maps/lightmaps/demo.exr', 'maps/lightmaps/demo.lmbake', 'models/maps/demo.glb.unwrap_cache']:
        (root / name).write_text('baked')
    if os.environ['MODE'] == 'missing-output':
        (root / 'maps/lightmaps/demo.lmbake').unlink()
    if os.environ['MODE'] == 'failure':
        sys.exit(7)
    if os.environ['MODE'] == 'engine-error':
        print('ERROR: bake failed')
    if os.environ['MODE'] != 'no-marker':
        print('BAKE demo: SUCCESS')
elif '--import' in args and os.environ['MODE'] == 'import-failure' and root == pathlib.Path(os.environ['CALLS']).parent:
    sys.exit(8)
elif 'write' in args:
    (root / 'maps/lightmaps/demo.stamp').write_text('stamp')
''')
            git.chmod(0o755)
            engine.chmod(0o755)
            env = dict(os.environ, PATH=str(root / "bin") + os.pathsep + os.environ["PATH"],
                       GODOT_BIN="fake-godot", MODE=mode, CALLS=str(root / "calls"))
            # Windows CreateProcess resolves a bare "bash" to System32 before PATH,
            # which starts WSL and ignores this temp directory. shutil.which follows PATH.
            bash = shutil.which("bash", path=env["PATH"]) or "bash"
            args = [bash, "tools/bake_lightmap.sh", "demo"]
            if override:
                args.append(override)
            result = subprocess.run(args, cwd=root, env=env, capture_output=True, text=True)
            image = (root / "maps/lightmaps/demo.exr").read_text()
            calls = (root / "calls").read_text() if (root / "calls").exists() else ""
            logs = list((root / "art/bake_logs").glob("*/bake.log"))
            return result, image, calls, bool(logs), root

    def test_success_imports_result(self):
        result, image, calls, logs, root = self.run_bake()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(image, "baked")
        self.assertIn(str(root) + " --headless --import", calls)
        self.assertTrue(logs)

    def test_failed_bake_keeps_original(self):
        for mode in ("failure", "engine-error", "no-marker", "missing-output"):
            with self.subTest(mode=mode):
                result, image, calls, logs, root = self.run_bake(mode)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(image, "original")
                self.assertNotIn(str(root) + " --headless --import", calls)
                self.assertTrue(logs)

    def test_final_import_failure_is_reported(self):
        result, image, _, logs, _ = self.run_bake("import-failure")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Stage failed: final-import", result.stderr)
        self.assertEqual(image, "baked")
        self.assertTrue(logs)

    def test_invalid_override_stops_before_engine(self):
        result, image, calls, _, _ = self.run_bake(override="sky=oops")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(image, "original")
        self.assertEqual(calls, "")


class ImportGuardTest(unittest.TestCase):
    ORIGINAL = '[remap]\nuid="uid://good"\n[params]\ncompress/mode=2\nmipmaps/generate=true\n'

    def run_import(self, broken_runs, added=""):
        """The fake engine resets the texture settings during its first broken_runs imports."""
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for directory in ("tools", "maps/textures", "bin"):
                (root / directory).mkdir(parents=True)
            shutil.copy2(ROOT / "tools/import_project.sh", root / "tools/import_project.sh")
            settings = root / "maps/textures/plate.png.import"
            settings.write_text(self.ORIGINAL, newline="\n")
            engine = root / "bin/fake-godot"
            engine.write_text('''#!/usr/bin/env bash
n=$(cat runs 2>/dev/null || echo 0); echo $((n + 1)) > runs
if (( n < BROKEN )); then
    printf '[remap]\\nuid="uid://new"\\n[params]\\ncompress/mode=0\\nmipmaps/generate=false\\n' > maps/textures/plate.png.import
else
    printf '%s' "$ADDED" >> maps/textures/plate.png.import
fi
''', newline="\n")
            engine.chmod(0o755)
            env = dict(os.environ, PATH=str(root / "bin") + os.pathsep + os.environ["PATH"], GODOT_BIN="fake-godot",
                       BROKEN=str(broken_runs), ADDED=added)
            bash = shutil.which("bash", path=env["PATH"]) or "bash"
            result = subprocess.run([bash, "tools/import_project.sh"], cwd=root, env=env, capture_output=True, text=True)
            return result, settings.read_text(), int((root / "runs").read_text())

    def test_reset_settings_are_restored_and_imported_again(self):
        result, settings, runs = self.run_import(1)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(settings, self.ORIGINAL)
        self.assertEqual(runs, 2)

    def test_new_settings_are_kept(self):
        result, settings, runs = self.run_import(0, "compress/uastc_level=0\n")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("uastc_level", settings)
        self.assertEqual(runs, 1)

    def test_endless_reset_fails_with_the_original_settings(self):
        result, settings, _ = self.run_import(9)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(settings, self.ORIGINAL)


if __name__ == "__main__":
    program = unittest.main(exit=False)
    if program.result.wasSuccessful():
        print("ALL PASS")
    raise SystemExit(0 if program.result.wasSuccessful() else 1)
