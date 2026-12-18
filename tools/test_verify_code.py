import ast
from pathlib import Path
from tempfile import TemporaryDirectory
import textwrap
import unittest

import verify_code as vc

ROOT = Path(__file__).resolve().parent.parent
# Built from pieces so this file does not trip the secret scan itself.
FAKE_OPENAI = "sk-" + "proj-" + "A1b2C3d4E5f6G7h8I9j0K1l2"
FAKE_GITHUB = "ghp" + "_" + "a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8"


def kinds(findings):
    return [f[2] for f in findings]


def py(source):
    return ast.parse(textwrap.dedent(source))


def gd(source):
    return textwrap.dedent(source).replace("    ", "\t")


class SecretTests(unittest.TestCase):
    def test_finds_known_key_formats(self):
        self.assertEqual(kinds(vc.scan_secrets("a.py", f'OPENAI_API_KEY = "{FAKE_OPENAI}"')), ["secret", "secret"])
        self.assertIn("secret", kinds(vc.scan_secrets("a.yml", f"token: {FAKE_GITHUB}")))
        self.assertTrue(vc.scan_secrets("k.txt", "-----BEGIN RSA " + "PRIVATE KEY-----"))

    def test_finds_a_password_written_into_code(self):
        self.assertTrue(vc.scan_secrets("a.cfg", 'keystore/release_password="hunter2hunter2x9"'))  # verify: allow sample

    def test_ignores_names_placeholders_and_plain_words(self):
        for line in ('KEY_ENV = "OPENAI_API_KEY"', 'api_key = "<your-api-key-here>"',
                     'token: ${{ secrets.BUTLER_API_KEY }}', 'max_tokens = "unlimitedtokens"',
                     'password = ""'):
            self.assertEqual(vc.scan_secrets("a.py", line), [], line)

    def test_flags_credential_files_but_not_examples(self):
        for name in (".env", ".env.local", "release.keystore", "credentials.json", "settings.local.json"):
            self.assertTrue(vc.scan_secrets(f"x/{name}", ""), name)
        self.assertEqual(vc.scan_secrets(".env.example", ""), [])


class SecurityTests(unittest.TestCase):
    def test_python_risky_calls(self):
        tree = py("""
            import os, subprocess, requests
            subprocess.run("ls " + name, shell=True)
            eval(text)
            os.system("rm -rf x")
            requests.get(url, verify=False, timeout=5)
        """)
        found = vc.scan_python_security("t.py", tree)
        self.assertEqual([f[1] for f in found], [3, 4, 5, 6])

    def test_network_calls_need_a_timeout(self):
        self.assertEqual(kinds(vc.scan_python_security("t.py", py("request.urlopen(req)"))), ["loop"])
        self.assertEqual(vc.scan_python_security("t.py", py("request.urlopen(req, timeout=9)")), [])

    def test_safe_subprocess_is_fine(self):
        self.assertEqual(vc.scan_python_security("t.py", py('subprocess.run(["git", "status"])')), [])

    def test_gdscript_risky_calls_ignore_comments(self):
        source = gd("""
            func a() -> void:
                OS.execute("cmd", [])
                # OS.execute is not used here
                var data = str_to_var(text)
        """)
        self.assertEqual([f[1] for f in vc.scan_gdscript_security("a.gd", source)], [3, 5])

    def test_workflow_injection_and_triggers(self):
        workflow = textwrap.dedent("""
            on:
              pull_request_target:
            jobs:
              a:
                steps:
                  - run: echo ${{ github.event.issue.title }}
                  - env:
                      TITLE: ${{ github.event.issue.title }}
                    run: |
                      echo "$TITLE"
                      echo ${{ inputs.version }}
                  - name: done
        """)
        self.assertEqual([f[1] for f in vc.scan_workflow("w.yml", workflow)], [3, 7, 12])


class LoopTests(unittest.TestCase):
    def check_gd(self, source):
        return vc.scan_gdscript_loops("a.gd", gd(source))

    def test_gdscript_loop_that_never_changes(self):
        self.assertTrue(self.check_gd("""
            func a() -> void:
                while true:
                    print(1)
        """))
        self.assertTrue(self.check_gd("""
            func a(i: int) -> void:
                while i < 10:
                    print(i)
                i += 1
        """))

    def test_gdscript_loops_that_end(self):
        for source in ("""
            func a(i: int) -> void:
                while i < 10:
                    i += 1
        """, """
            func a() -> void:
                while true:
                    if done:
                        break
        """, """
            func a(items: Array) -> void:
                while items.size() > 0:
                    items.pop_back()
        """, """
            func a() -> void:
                while xp >= xp_next:  # level up
                    xp -= xp_next
        """):
            self.assertEqual(self.check_gd(source), [], source)

    def test_python_loops(self):
        self.assertTrue(vc.scan_python_loops("t.py", py("while True:\n    pass")))
        self.assertTrue(vc.scan_python_loops("t.py", py("while n < 3:\n    print(n)")))
        self.assertTrue(vc.scan_python_loops("t.py", py("while True:\n    for x in y:\n        break")))
        for source in ("while n < 3:\n    n += 1", "while True:\n    if x:\n        break",
                       "while True:\n    raise SystemExit", "while queue:\n    queue.pop()",
                       "while proc.poll() is None:\n    pass"):
            self.assertEqual(vc.scan_python_loops("t.py", py(source)), [], source)


class ReferenceTests(unittest.TestCase):
    def setUp(self):
        self.temp = TemporaryDirectory()
        self.root = Path(self.temp.name)
        (self.root / "audio").mkdir()
        (self.root / "audio" / "sfx_hit.wav").write_bytes(b"")
        (self.root / "tools").mkdir()
        (self.root / "tools" / "helper.py").write_text("def real():\n    pass\nVALUE = 1\n")

    def tearDown(self):
        self.temp.cleanup()

    def test_res_paths(self):
        source = ('load("res://audio/sfx_hit.wav")\nload("res://audio/sfx_%s.wav" % n)\n'
                  'load("res://audio/sfx_" + n)\nload("res://audio/missing.wav")\n')
        found = vc.scan_res_paths(self.root, "a.gd", source)
        self.assertEqual([f[1] for f in found], [4])

    def test_python_imports(self):
        tree = py("""
            import json
            import helper
            from helper import real, invented
            import totally_made_up_module
            try:
                import another_missing_module
            except ImportError:
                pass
            helper.VALUE
            helper.imaginary()
        """)
        found = vc.scan_python_imports(self.root, "tools/x.py", tree)
        messages = sorted(f[3] for f in found)
        self.assertEqual(len(messages), 3, messages)
        self.assertTrue(any("invented" in m for m in messages))
        self.assertTrue(any("totally_made_up_module" in m for m in messages))
        self.assertTrue(any("imaginary" in m for m in messages))

    def test_doc_paths(self):
        text = "Run tools/helper.py, then tools/ghost_tool.py.\n"
        self.assertEqual([f[3] for f in vc.scan_doc_paths(self.root, "README.md", text)],
                         ["tools/ghost_tool.py does not exist"])

    def test_allow_marker_on_line_or_line_above(self):
        (self.root / "a.gd").write_text(
            "# verify: allow fixed text\nJavaScriptBridge.eval(\"1\")\n"
            "JavaScriptBridge.eval(\"2\")\nOS.execute(\"x\", [])  # verify: allow test\n")
        self.assertEqual([f[1] for f in vc.scan_file(self.root, "a.gd")], [3])


class StrictTests(unittest.TestCase):
    OUTPUT = textwrap.dedent("""
        SCRIPT ERROR: Parse Error: The method "hurt()" is not present on the inferred type "Variant". (Warning treated as error.)
           at: GDScript::reload (res://scripts/zone.gd:149)
        SCRIPT ERROR: Parse Error: The method "hurt()" is not present on the inferred type "Variant". (Warning treated as error.)
           at: GDScript::reload (res://scripts/zone.gd:149)
        SCRIPT ERROR: Parse Error: Identifier "x" not declared.
           at: GDScript::reload (res://scripts/zone.gd:150)
    """)

    def test_parse_counts_each_warning_once(self):
        found = vc.parse_strict(self.OUTPUT)
        self.assertEqual({(p, line) for p, line, _ in found}, {("scripts/zone.gd", 149)})

    def test_more_untyped_calls_than_the_baseline_fail(self):
        found = {("a.gd", 1, "m"), ("a.gd", 2, "m"), ("b.gd", 1, "m")}
        counts, problems, notes = vc.compare_strict(found, {"a.gd": 1, "b.gd": 3})
        self.assertEqual(counts, {"a.gd": 2, "b.gd": 1})
        self.assertEqual(len(problems), 1)
        self.assertIn("a.gd:2", problems[0])
        self.assertEqual(len(notes), 1)

    def test_strict_settings_join_an_existing_debug_section(self):
        added = vc.make_strict("[application]\nx=1\n")
        self.assertIn("[debug]\n\ngdscript/warnings/unsafe_method_access=2", added)
        merged = vc.make_strict("[debug]\n\nfoo=1\n")
        self.assertEqual(merged.count("[debug]"), 1)
        self.assertIn("unsafe_property_access=2\nfoo=1", merged)


class RepositoryTests(unittest.TestCase):
    def test_this_repository_passes(self):
        self.assertEqual(vc.static_findings(ROOT), [])


if __name__ == "__main__":
    unittest.main()
