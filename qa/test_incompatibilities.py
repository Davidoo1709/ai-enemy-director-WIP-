"""Check that both editions declare the enemy-AI mods incompatible and say so."""

from importlib.util import module_from_spec, spec_from_file_location
import json
from pathlib import Path
import unittest

from engines import ENGINES

ROOT = Path(__file__).resolve().parents[1]
spec = spec_from_file_location("publication_archives", ROOT / "qa/publication_archives.py")
archives = module_from_spec(spec)
spec.loader.exec_module(archives)

STATEMENT = ("Built for clean vanilla Factorio. There is no support for other mods for now; "
             "other enemy-AI mods are incompatible.")
# They only change what hostiles target or where expansion parties build.
NOT_BLOCKED = ("Biters_Ignore_Infrastructure", "WePlayPeaceInOurTime", "WePlayStayOffMyLawn")
EDITIONS = (("mod/info.json", "2.0"), ("packaging/Factorio-2.0.json", "2.0"), ("packaging/Factorio-2.1.json", "2.1"))


def manifest(path):
    return json.loads((ROOT / path).read_bytes())


class IncompatibilityTests(unittest.TestCase):
    def test_the_list_names_51_distinct_enemy_ai_mods(self):
        self.assertEqual(len(archives.INCOMPATIBLE), 51)
        self.assertEqual(len(set(archives.INCOMPATIBLE)), 51)
        self.assertEqual(archives.INCOMPATIBLE[-1], "advanced-biters")
        self.assertFalse(set(NOT_BLOCKED) & set(archives.INCOMPATIBLE))

    def test_each_edition_declares_exactly_the_list(self):
        for path, series in EDITIONS:
            with self.subTest(path):
                dependencies = manifest(path)["dependencies"]
                self.assertEqual(dependencies, [f"base >= {ENGINES[series].version}"] + [f"! {name}" for name in archives.INCOMPATIBLE])
                self.assertEqual([dep for dep in dependencies if dep.startswith(("?", "+", "(?)"))], [])
                self.assertEqual([dep for dep in dependencies if any(name in dep for name in NOT_BLOCKED)], [])

    def test_the_game_and_the_manifests_say_so(self):
        shared = manifest("mod/info.json")
        for series in ("2.0", "2.1"):
            with self.subTest(series):
                self.assertIn(STATEMENT, {**shared, **manifest(f"packaging/Factorio-{series}.json")}["description"])
        # The game shows the locale description in place of the manifest's.
        locale = (ROOT / "mod/locale/en/enemy-director.cfg").read_text(encoding="utf-8").splitlines()
        shown = locale[locale.index("[mod-description]") + 1]
        self.assertIn(STATEMENT, shown)
        self.assertNotIn("Recommended with", shown)


if __name__ == "__main__":
    unittest.main()
