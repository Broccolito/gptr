import importlib.util
import json
import re
import shutil
import sys
import tempfile
import tomllib
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def script(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


build_brxt = script("build_brxt")
version_py = script("version")


class BundleTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.tmp.cleanup()

    def copy(self) -> Path:
        """This folder, and beside it the marketplace that lists it, as in the repository."""
        repo = Path(self.tmp.name) / "repo"
        shutil.copytree(ROOT.parent / ".claude-plugin", repo / ".claude-plugin")
        work = repo / ROOT.name
        shutil.copytree(ROOT, work, ignore=shutil.ignore_patterns(".git", ".venv", "dist", "__pycache__"))
        return work

    def test_the_bundle_is_reproducible_and_holds_only_the_allowlist(self):
        manifest, files = build_brxt.check(ROOT)
        out = Path(self.tmp.name) / "dist"
        first, _, digest = build_brxt.build(ROOT, out, files, manifest)
        data = first.read_bytes()
        again, versioned, digest2 = build_brxt.build(ROOT, out, files, manifest)
        self.assertEqual(again.read_bytes(), data)
        self.assertEqual(versioned.read_bytes(), data)
        self.assertEqual(digest, digest2)
        with zipfile.ZipFile(first) as archive:
            names = set(archive.namelist())
            for info in archive.infolist():
                # the same bytes on every system that builds it, Windows included
                self.assertEqual((info.create_system, info.external_attr >> 16, info.date_time),
                                 (3, 0o100644, build_brxt.ZIP_TIME), info.filename)
        expected = {"manifest.json", "README.md", "LICENSE", "NOTICE", "pyproject.toml", "uv.lock", "r/attach.R",
                    "skills/gptr-live-r/SKILL.md", "src/gptr_mcp_bridge/__init__.py", "src/gptr_mcp_bridge/__main__.py",
                    "src/gptr_mcp_bridge/server.py", "src/gptr_mcp_bridge/discovery.py", "src/gptr_mcp_bridge/client.py"}
        self.assertEqual(names, expected)
        self.assertIn(f"{digest}  gptragent.brxt", (out / "SHA256SUMS").read_text())

    def test_biorouters_four_structural_checks_pass(self):
        manifest, files = build_brxt.check(ROOT)
        bundle, _, _ = build_brxt.build(ROOT, Path(self.tmp.name) / "dist", files, manifest)
        with zipfile.ZipFile(bundle) as archive:
            names = archive.namelist()
            shipped = json.loads(archive.read("manifest.json"))
        self.assertIn("manifest.json", names)
        self.assertTrue(any(n.lower() == "readme.md" for n in names))
        self.assertIn("pyproject.toml", names)
        self.assertTrue(any(n.startswith("src/") for n in names))
        for key in ("name", "display_name", "description", "version", "entry_point", "repository"):
            self.assertTrue(shipped[key])
        self.assertEqual(shipped["name"], "gptragent")
        self.assertEqual(shipped["tools_count"], 3)
        self.assertEqual(shipped["env_vars"], [])

    def test_a_bundle_under_biorouters_new_name_renames_only_the_extension(self):
        with tempfile.TemporaryDirectory() as work:
            root = build_brxt.renamed(ROOT, "gptr", Path(work))
            manifest, files = build_brxt.check(root)
            bundle, _, _ = build_brxt.build(root, Path(self.tmp.name) / "dist", files, manifest)
        with zipfile.ZipFile(bundle) as archive:
            shipped = json.loads(archive.read("manifest.json"))
            project = tomllib.loads(archive.read("pyproject.toml").decode())["project"]
            skill = archive.read("skills/gptr-live-r/SKILL.md").decode()
            server = archive.read("src/gptr_mcp_bridge/server.py").decode()
        self.assertEqual(bundle.name, "gptr.brxt")
        self.assertIn('"serverInfo": {"name": "gptr", ', server)
        self.assertEqual((shipped["name"], shipped["entry_point"], shipped["display_name"]), ("gptr", "gptragent", "gptr Agent"))
        self.assertEqual(project["name"], "gptr")
        self.assertEqual(project["scripts"], {name: "gptr_mcp_bridge.server:main" for name in ("gptr", "gptragent")})
        self.assertIn("extension: gptr\n", skill)
        self.assertIn("`gptr__r`", skill)
        self.assertNotIn("gptragent", skill)

    def test_versions_agree(self):
        manifest = json.loads((ROOT / "manifest.json").read_text())
        project = tomllib.loads((ROOT / "pyproject.toml").read_text())["project"]
        self.assertEqual(project["version"], manifest["version"])
        self.assertEqual(project["dependencies"], [])

    def test_the_bridge_version_is_independent_of_the_r_package(self):
        work = self.copy()
        (work.parent / "DESCRIPTION").write_text("Package: gptr\nVersion: 123.4.5\n")
        manifest, _ = build_brxt.check(work)
        self.assertNotEqual(manifest["version"], "123.4.5")
        self.assertEqual(manifest["repository"], "https://github.com/Broccolito/gptr")

    def test_the_named_track_compares_with_the_previous_named_bundle(self):
        out = Path(self.tmp.name) / "previous"
        manifest, files = build_brxt.check(ROOT)
        legacy, _, _ = build_brxt.build(ROOT, out, files, manifest)
        with tempfile.TemporaryDirectory() as renamed_dir:
            root = build_brxt.renamed(ROOT, "gptr", Path(renamed_dir))
            manifest, files = build_brxt.check(root)
            named, _, _ = build_brxt.build(root, out, files, manifest)
            with self.assertRaises(build_brxt.Refused) as caught:
                build_brxt.check(root, legacy)
            self.assertIn("manifest name changed", caught.exception.message)
            with self.assertRaises(build_brxt.Refused) as caught:
                build_brxt.check(root, named)
            self.assertIn("does not move forward", caught.exception.message)

    def test_the_named_track_accepts_a_forward_release_with_the_same_entry_point_and_skills(self):
        work = self.copy()
        with tempfile.TemporaryDirectory() as renamed_dir:
            old_root = build_brxt.renamed(work, "gptr", Path(renamed_dir))
            old_manifest, old_files = build_brxt.check(old_root)
            previous, _, _ = build_brxt.build(old_root, Path(self.tmp.name) / "previous", old_files, old_manifest)

        new_version = "999.0.0"
        old_version = version_py.bump(work, new_version)
        lock = work / "uv.lock"
        lock.write_text(lock.read_text().replace(f'version = "{old_version}"', f'version = "{new_version}"'))
        with tempfile.TemporaryDirectory() as renamed_dir:
            root = build_brxt.renamed(work, "gptr", Path(renamed_dir))
            manifest, _ = build_brxt.check(root, previous)
        self.assertEqual(manifest["version"], new_version)
        self.assertEqual(manifest["entry_point"], old_manifest["entry_point"])
        self.assertEqual(manifest["skills"], old_manifest["skills"])

    def test_one_gptr_floor_everywhere_it_is_stated(self):
        sys.path.insert(0, str(ROOT / "src"))
        try:
            from gptr_mcp_bridge import server
        finally:
            sys.path.remove(str(ROOT / "src"))
        floor, plan_floor = server.GPTR_FLOOR, server.GPTR_PLAN_FLOOR
        short = ".".join(floor.split(".")[:2])
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        attach = (ROOT / "r" / "attach.R").read_text(encoding="utf-8")
        self.assertEqual(re.findall(r"gptr package, (\d+\.\d+) or later", readme), [short])
        self.assertIn(f"plan mode needs gptr {plan_floor} or later", readme)
        self.assertEqual(re.findall(r"gptr package \((\d+\.\d+) or later\)", manifest["description"]), [short])
        self.assertEqual(re.findall(r'gptr_floor = "([^"]+)"', attach), [floor])
        self.assertEqual(re.findall(r'plan_floor = "([^"]+)"', attach), [plan_floor])
        self.assertIn(f"gptr's MCP bridge needs gptr {short} or later; plan mode needs gptr {plan_floor} or later.",
                      " ".join(line.lstrip("# ") for line in attach.splitlines()))

    def test_a_wrong_tool_count_is_refused(self):
        work = self.copy()
        manifest = json.loads((work / "manifest.json").read_text())
        manifest["tools_count"] = 4
        (work / "manifest.json").write_text(json.dumps(manifest))
        with self.assertRaises(build_brxt.Refused) as caught:
            build_brxt.check(work)
        self.assertIn("tools_count", caught.exception.message)

    def test_a_dependency_is_refused(self):
        work = self.copy()
        text = (work / "pyproject.toml").read_text().replace("dependencies = []", 'dependencies = ["httpx"]')
        (work / "pyproject.toml").write_text(text)
        with self.assertRaises(build_brxt.Refused):
            build_brxt.check(work)

    def test_disagreeing_versions_are_refused(self):
        work = self.copy()
        init = work / "src/gptr_mcp_bridge/__init__.py"
        init.write_text(init.read_text().replace('__version__ = "', '__version__ = "9'))
        with self.assertRaises(build_brxt.Refused) as caught:
            build_brxt.check(work)
        self.assertIn("disagree", caught.exception.message)

    def test_a_plugin_manifest_at_another_version_is_refused(self):
        work = self.copy()
        version = json.loads((work / "manifest.json").read_text())["version"]
        for name in (".claude-plugin/plugin.json", ".codex-plugin/plugin.json", "../.claude-plugin/marketplace.json"):
            path = work / name
            text = path.read_text()
            path.write_text(text.replace(f'"version": "{version}"', f'"version": "9{version}"'))
            with self.assertRaises(build_brxt.Refused, msg=name) as caught:
                build_brxt.check(work)
            self.assertIn(f"{name!r}: '9{version}'", caught.exception.message)
            path.write_text(text)

    def test_version_py_moves_every_version_the_build_checks(self):
        work = self.copy()
        version_py.bump(work, "9.9.9")
        with self.assertRaises(build_brxt.Refused) as caught:
            build_brxt.check(work)
        # every version agrees, so only uv.lock, which uv lock moves, is left behind
        self.assertIn("uv.lock", caught.exception.message)

    def test_a_previous_release_must_keep_its_skills_and_move_forward(self):
        manifest, files = build_brxt.check(ROOT)
        previous, _, _ = build_brxt.build(ROOT, Path(self.tmp.name) / "prev", files, manifest)
        with self.assertRaises(build_brxt.Refused) as caught:
            build_brxt.check(ROOT, previous)
        self.assertIn("does not move forward", caught.exception.message)

    def test_a_multi_line_skill_description_is_refused(self):
        work = self.copy()
        skill = work / "skills/gptr-live-r/SKILL.md"
        text = skill.read_text()
        start = text.index("description:")
        end = text.index("\n", start)
        skill.write_text(text[:start] + "description:\n  folded over lines" + text[end:])
        with self.assertRaises(build_brxt.Refused):
            build_brxt.check(work)


if __name__ == "__main__":
    unittest.main()
