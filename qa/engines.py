"""The engines the mod is tested on: the last Factorio 2.0 and the newest 2.1. An older one is never tested.

This is the one place that says which they are. When a new Factorio 2.1 comes out, its entry here moves on, with the
SHA-256 that https://www.factorio.com/download/sha256sums/ lists. test_engines.py then names every line of the
repository that has to follow, such as the oldest Factorio that the 2.1 package accepts.
The archives come from https://factorio.com/get-download/VERSION/headless/linux64.
"""
from collections import namedtuple
from pathlib import Path


class Engine(namedtuple('Engine', 'version sha256')):
    """Wube's official headless engine for Linux: its version and the SHA-256 of its archive."""
    __slots__ = ()

    @property
    def archive(self):
        return f'factorio-headless_linux_{self.version}.tar.xz'

    @property
    def path(self):
        """Where the archive lies when no other place is given."""
        return Path(__file__).resolve().parents[1] / 'out/engines' / self.archive


ENGINES = {
    '2.0': Engine('2.0.77', 'c4efc11529f74d37c96933e291e0db73fd9f5aa4738913d9301b24680b3e947f'),
    '2.1': Engine('2.1.28', '5f207455970c4cfb9eee40c258c08122c7544a2b1f2bcf9d02bb94d901c33cbb'),
}
