"""The window says that the support report holds no player names: the mod reads none it could write there."""
from pathlib import Path
import re
import unittest

MOD = Path(__file__).resolve().parents[1] / "mod"
# Where the engine gives the name of a player: the player itself, who built a thing, who wrote last, the names of radars and labs.
NAMES = re.compile(r"\b(player|owner|viewer|guest)\.name\b|last_user|last_speaker|backer_name|get_player\([^)]*\)\.name|on_console_chat")


class PlayerNames(unittest.TestCase):
    def test_no_module_reads_a_player_name(self):
        found = [f"{path.relative_to(MOD).as_posix()}:{number}" for path in sorted(MOD.rglob("*.lua"))
                 for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1) if NAMES.search(line)]
        self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
