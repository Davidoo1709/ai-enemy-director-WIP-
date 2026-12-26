"""Check that both editions name the expansion and the mods they are adapted to as optional, and the enemy-AI mods and those that replace the nests
as incompatible, and say so."""

from importlib.util import module_from_spec, spec_from_file_location
import json
from pathlib import Path
import unittest

from engines import ENGINES

ROOT = Path(__file__).resolve().parents[1]
spec = spec_from_file_location("publication_archives", ROOT / "qa/publication_archives.py")
archives = module_from_spec(spec)
spec.loader.exec_module(archives)

STATEMENT = ("Works on Nauvis with the base game, and with Space Age, Quality and Elevated Rails. Adapted to mods for "
             "industry, logistics, terrain and weapons: checked with synthetic tests, not played together with them. "
             "Mods with enemies or enemy AI of their own are not supported.")
# They only change what hostiles target or where expansion parties build.
NOT_BLOCKED = ("Biters_Ignore_Infrastructure", "WePlayPeaceInOurTime", "WePlayStayOffMyLawn")
EDITIONS = (("mod/info.json", "2.0"), ("packaging/Factorio-2.0.json", "2.0"), ("packaging/Factorio-2.1.json", "2.1"))


def manifest(path):
    return json.loads((ROOT / path).read_bytes())


class IncompatibilityTests(unittest.TestCase):
    def test_the_list_names_51_distinct_enemy_ai_mods_and_2_that_replace_the_nests(self):
        self.assertEqual(len(archives.INCOMPATIBLE), 53)
        self.assertEqual(len(set(archives.INCOMPATIBLE)), 53)
        self.assertEqual(archives.INCOMPATIBLE[-3:], ("advanced-biters", "bobenemies", "factorioplus"))
        self.assertFalse(set(NOT_BLOCKED) & set(archives.INCOMPATIBLE))

    def test_no_mod_is_both_adapted_to_and_incompatible(self):
        self.assertEqual(len(set(archives.ADAPTED)), 20)
        self.assertFalse(set(archives.ADAPTED) & set(archives.INCOMPATIBLE))

    def test_each_edition_declares_exactly_the_lists(self):
        for path, series in EDITIONS:
            with self.subTest(path):
                dependencies = manifest(path)["dependencies"]
                self.assertEqual(dependencies, [f"base >= {ENGINES[series].version}"] +
                                 [f"? {name}" for name in archives.OFFICIAL[series] + archives.ADAPTED] +
                                 [f"! {name}" for name in archives.INCOMPATIBLE])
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
