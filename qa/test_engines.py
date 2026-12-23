"""Check that nothing in the repository names another engine than engines.py does.

Texts about what was measured on an older engine stay as they are: only the lines are read that say what the mod
needs, what the tests run on, or which archive a command takes.
"""
import json
from pathlib import Path
import re
import unittest

from engines import ENGINES

ROOT = Path(__file__).resolve().parents[1]
FOLDERS = ('.github', 'docs', 'host', 'mod', 'packaging', 'qa', 'runtime', 'setup', 'shared')
KINDS = {'.cs', '.json', '.lua', '.md', '.ps1', '.py', '.txt', '.yml'}
VERSION = r'(2\.[01]\.\d+)'
CLAIMS = [re.compile(claim) for claim in (
    r'base >= ' + VERSION,                               # what a package needs
    r'\bbase\s*=\s*[\'"]' + VERSION,                     # the engine a Lua fixture pretends to be
    r'headless_linux_' + VERSION,                        # the archive of a command
    r'-GameVersion["\s,]+' + VERSION,                    # the engine the launcher is told
    r'\("2\.[01]",\s*"' + VERSION + r'"\)',              # a series with its oldest engine, in the C# checks
    VERSION + r'\s+and\s+later\b',                       # the requirement, in the texts
    r'(?:last Factorio 2\.0|newest 2\.1) \((?:now )?' + VERSION,   # the rule itself
    r'(?i:minimum)\w*\s*=\s*"' + VERSION,               # a default of the release script
)]


def claims(text):
    return {match[1] for claim in CLAIMS for match in claim.finditer(text)}


class EngineTests(unittest.TestCase):
    def test_a_claim_about_an_engine_is_found(self):
        for line in ('"base >= 2.1.7"', "script={active_mods={base='2.1.7'}}", 'factorio-headless_linux_2.1.7.tar.xz',
                     '"-GameVersion","2.1.7"', '-GameVersion 2.1.7 for', '("2.1","2.1.7")', '2.1.7\n   and later patches',
                     'minimum="2.1.7"', 'the newest 2.1 (now 2.1.7)'):
            with self.subTest(line):
                self.assertEqual(claims(line), {'2.1.7'})
        self.assertEqual(claims('-- 1.7 tiles deep measured on 2.1.7'), set())

    def test_every_claim_names_an_engine_of_today(self):
        today = {engine.version for engine in ENGINES.values()}
        files = [ROOT / 'README.md'] + [path for folder in FOLDERS for path in (ROOT / folder).rglob('*')
                                       if path.suffix in KINDS and not {'bin', 'obj'} & set(path.parts)]
        # The changelog tells what was true for each release.
        files = [path for path in files if path not in (ROOT / 'mod/changelog.txt', Path(__file__).resolve())]
        others = {path.relative_to(ROOT).as_posix(): sorted(claims(path.read_text(encoding='utf-8-sig')) - today)
                  for path in files}
        self.assertEqual({name: found for name, found in others.items() if found}, {})

    def test_each_package_needs_the_engine_it_is_tested_on(self):
        for series, engine in ENGINES.items():
            with self.subTest(series):
                manifest = json.loads((ROOT / f'packaging/Factorio-{series}.json').read_bytes())
                self.assertEqual(manifest['factorio_version'], series)
                self.assertIn(f'base >= {engine.version}', manifest['dependencies'])


if __name__ == '__main__':
    unittest.main()
