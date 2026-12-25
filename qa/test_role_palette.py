"""Check that the palette check rejects each kind of clash and accepts the real table."""

from importlib.util import module_from_spec, spec_from_file_location
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = spec_from_file_location("role_palette", ROOT / "qa/role_palette.py")
palette = module_from_spec(spec)
spec.loader.exec_module(palette)

TABLE = palette.ROLES.read_text(encoding="utf-8")
CONSTANTS = "\n".join(f"{entry['constant']} = {{{', '.join(str(v) for v in entry['tint'])}}}"
                      for entry in json.loads(palette.FIXTURE.read_text(encoding="utf-8"))["tints"].values())


class RolePaletteTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.path = Path(self.folder.name)

    def failures(self, old=None, new=None, fixture=None, constants=None):
        """The check's findings on the real table with old replaced by new."""
        roles = self.path / "roles.lua"
        if old is not None:
            self.assertEqual(TABLE.count(old), 1, old)
        roles.write_text(TABLE if old is None else TABLE.replace(old, new), encoding="utf-8")
        fixture_path = palette.FIXTURE
        if fixture is not None:
            fixture_path = self.path / "tints.json"
            fixture_path.write_text(json.dumps(fixture), encoding="utf-8")
        data = None
        if constants is not None:
            data = self.path / "data"
            (data / "base/prototypes/entity").mkdir(parents=True)
            (data / "base/prototypes/entity/enemy-constants.lua").write_text(constants, encoding="utf-8")
        return palette.failures(roles, fixture_path, data)

    def test_the_real_table_passes(self):
        self.assertEqual(self.failures(), [])

    def test_the_game_data_matches_the_fixture(self):
        self.assertEqual(self.failures(constants=CONSTANTS), [])

    def test_neighboring_tiers_below_five(self):
        found = self.failures('scout={"#e4f1f5"', 'scout={"#e3f0f4"')
        self.assertEqual(len(found), 1, found)
        self.assertTrue(found[0].startswith("FAIL neighboring tiers: scout T1 #e3f0f4 - scout T2 #ccdadd: dE00 4.98"))

    def test_a_role_tint_on_a_vanilla_tint(self):
        found = self.failures('"#ccdadd","#b6c3c7","#a1adb1"', '"#ccdadd","#cc7300","#a1adb1"')
        self.assertIn("FAIL against vanilla: scout T3 #cc7300 - small-spitter", "\n".join(found))

    def test_a_role_tint_just_under_ten_from_vanilla(self):
        found = self.failures('"#ccdadd","#b6c3c7","#a1adb1"', '"#ccdadd","#af7e2d","#a1adb1"')
        self.assertIn("FAIL against vanilla: scout T3 #af7e2d - small-spitter [0.8, 0.45, 0, 1]: dE00 9.47",
                      "\n".join(found))

    def test_tier_five_accents_alike(self):
        found = self.failures('accent="#b65946"', 'accent="#cd7400"')
        self.assertIn("FAIL tier-5 accents: biter accent #cd7400 - spitter accent #cc7300", "\n".join(found))

    def test_a_tier_five_tint_just_above_twenty(self):
        found = self.failures('biter={[5]="#292220"', 'biter={[5]="#313131"')
        self.assertIn("FAIL tier 5 tint1: biter #313131 has L* 20.3", "\n".join(found))

    def test_a_tier_five_tint_just_below_twenty(self):
        found = self.failures('biter={[5]="#292220"', 'biter={[5]="#303030"')
        self.assertNotIn("FAIL tier 5 tint1", "\n".join(found))

    def test_tier_four_and_five_too_alike(self):
        found = self.failures('"#a1adb1","#1d2527"', '"#22282a","#1d2527"')
        self.assertIn("FAIL neighboring tiers: scout T4 #22282a - scout T5 #1d2527", "\n".join(found))

    def test_a_tier_five_body_on_a_vanilla_tint(self):
        found = self.failures('biter={[5]="#292220"', 'biter={[5]="#3a2a10"')
        self.assertIn("FAIL against vanilla: biter T5 #3a2a10 - behemoth-spitter [0.3, 0.2, 0.06, 1]: dE00 5.549",
                      "\n".join(found))

    def test_an_accent_on_a_vanilla_tint(self):
        found = self.failures('accent="#b65946"', 'accent="#cc7300"')
        self.assertIn("FAIL accent against vanilla: biter accent #cc7300 - small-spitter", "\n".join(found))

    def test_icons_alike_on_one_picture(self):
        found = self.failures('icon="#ff9a84"', 'icon="#c6d4d7"')
        clash = [line for line in found if line.startswith("FAIL icons sharing __base__/graphics/icons/behemoth-biter.png:")]
        self.assertTrue(any("fed-scout-biter-5 #" in line and "fed-biter-5 #" in line for line in clash), found)

    def test_an_icon_too_dark(self):
        self.assertIn("FAIL icon lightness: fed-biter-5 #804030", "\n".join(self.failures('icon="#ff9a84"', 'icon="#804030"')))

    def test_a_unit_the_role_table_does_not_know(self):
        roles = self.path / "roles.lua"
        old = "local owner=owners[name]"
        self.assertEqual(TABLE.count(old), 1)
        roles.write_text(TABLE.replace(old, 'local owner=name~="fed-scout-biter-2" and owners[name]'), encoding="utf-8")
        names = [icon[0] for icon in palette.built_icons(roles)]
        self.assertNotIn("fed-scout-biter-2", names)
        self.assertIn("fed-scout-biter-3", names)

    def test_a_fixture_that_misses_a_vanilla_unit(self):
        fixture = json.loads(palette.FIXTURE.read_text(encoding="utf-8"))
        del fixture["tints"]["behemoth-spitter"]
        self.assertIn("FAIL fixture units", "\n".join(self.failures(fixture=fixture)))

    def test_a_fixture_the_game_data_contradicts(self):
        changed = CONSTANTS.replace("big_biter_tint1 = {0.37, 0.4, 0.72, 1}", "big_biter_tint1 = {0.37, 0.4, 0.7, 1}")
        self.assertNotEqual(changed, CONSTANTS)
        self.assertIn("FAIL fixture big-biter: big_biter_tint1 is [0.37, 0.4, 0.7, 1]",
                      "\n".join(self.failures(constants=changed)))


if __name__ == "__main__":
    unittest.main()
