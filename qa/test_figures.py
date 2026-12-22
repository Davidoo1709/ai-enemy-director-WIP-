"""Check the drawing of the gallery as far as it needs no installed game, and the scripts that write its measured data."""
import contextlib
from importlib.util import find_spec
import io
import json
import math
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

import war_figures
import war_versions

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'docs/publication'))
GALLERY = ROOT / 'docs/publication/gallery'


@unittest.skipUnless(find_spec('PIL'), 'the drawing needs Pillow')
class DrawingTests(unittest.TestCase):
    def test_a_dashed_way_keeps_its_rhythm_round_a_corner(self):
        from figures.sheet import dashes, length
        pieces = dashes([(0, 0), (10, 0), (10, 10)], 8, 4)
        self.assertEqual([round(length(piece), 6) for piece in pieces], [8, 8])
        self.assertEqual((pieces[1][0], pieces[1][-1]), ((10, 2), (10, 10)))

    def test_a_heading_is_a_share_of_a_turn_from_north_clockwise(self):
        from figures.sheet import along
        way = [(0, 0), (4, 0), (4, 6)]
        self.assertEqual(along(way, 2), ((2, 0), .25))
        self.assertEqual(along(way, 7), ((4, 3), .5))
        self.assertEqual(along(way, 99), ((4, 6), .5))

    def test_the_outline_of_reaches_holds_no_point_inside_another(self):
        from figures.maps import edges
        discs = [((0, 0), 18), ((3, 0), 18), ((0, 16), 18), ((100, 0), 18)]
        points = [point for run in edges(discs) for point in run]
        self.assertTrue(all(math.dist(point, middle) >= reach - 1e-6 for point in points for middle, reach in discs))
        self.assertTrue(any(point[0] > 100 for point in points))

    def test_a_wave_has_a_place_for_every_animal(self):
        from figures.maps import column
        self.assertEqual(len(set(column([(0, 0), (30, 0)], 24))), 24)

    def test_a_long_pause_parts_two_raids_and_each_comes_through_its_own_hole(self):
        from figures.factory import raids, route
        south = [(5, 48.5)]
        first, second = raids([(100, 0, 30), (900, 20, 0), (9000, 40, -30)])
        self.assertEqual((len(first), len(second)), (2, 1))
        walls = [(50, 0, 48), (60, -49, 0), (8500, 48, -30)]
        self.assertEqual(route(first, walls, [], 48)[:2], [(.5, 53.5), (.5, 48.5)])
        self.assertEqual(route(second, walls, south, 48)[:2], [(53.5, -29.5), (48.5, -29.5)])
        self.assertEqual(route(first, [], south, 48)[:2], [(5, 53.5), (5, 48.5)], 'the open road')
        self.assertEqual(route(second, [], [], 48)[:2], [(53.5, -30), (48.5, -30)], 'no opening is known: the nearest side')

    def test_a_raid_to_and_fro_leads_once_through_each_block(self):
        from figures.factory import blocks, route
        # Two rows of eight things, hit by turns, and one thing far from both.
        raid = [(tick, 3 * (tick // 2) + (40 if tick % 2 else 0), 0) for tick in range(16)] + [(16, 20, 30)]
        self.assertEqual([len(block) for block in blocks(raid)], [8, 8, 1])
        self.assertEqual([len(block) for block in blocks(raid, share=.1)], [8, 8])
        self.assertEqual(route(raid, [], [(0, 48.5)], 48)[2:], [(10.5, 0), (50.5, 0), (20, 30)])

    def test_the_place_of_a_sprite_on_its_files(self):
        from figures.game import pictures
        run = dict(filenames=['a', 'b'], width=10, height=20, line_length=8, lines_per_file=8, frame_count=16, direction_count=16, scale=.5)
        sprite, = pictures(run, .25, 9)
        self.assertEqual((sprite.file, sprite.part), ('b', (10, 20, 20, 40)))
        turret = dict(width=10, height=20, frame_count=2, direction_count=64, stripes=[
            dict(filename=name, width_in_frames=2, height_in_frames=16) for name in 'abcd'])
        sprite, = pictures(turret, .5, 1)
        self.assertEqual((sprite.file, sprite.part), ('c', (10, 0, 20, 20)))

    def test_every_picture_of_the_gallery_has_its_drawing(self):
        import draw_figures
        self.assertEqual({path.stem for path in GALLERY.glob('*.png')}, set(draw_figures.PICTURES))


class DataTests(unittest.TestCase):
    def test_the_figures_of_the_versions_have_a_row_for_each_version(self):
        data = json.loads((GALLERY / 'versions.json').read_bytes())
        self.assertEqual(len(data['versions']), 2)
        self.assertEqual(list(data['levels']), ['medium', 'hard', 'nightmare'])
        rows = list(data.get('base', {}).values())
        for level in data['levels'].values():
            for pair in level.values():
                self.assertEqual(len(pair), 2)
                rows += pair
        for row in rows:
            self.assertTrue(row['between'][0] <= row['value'] <= row['between'][1])


def war(seed, arm, version=None, level='medium', value=100, losses=(), **changes):
    """A result of qa/war_runs.py with what the figures read of it."""
    inside = sum(worth for *_, worth in losses)
    groups = [dict(id=7, kinds={'big-biter': 20}, sent=5, hit=dict(tick=10, at='main-west'), inside=dict(main=20))] if losses else []
    mods = {'base': '2.1.28'} | ({'factorio-enemy-director': version} if version else {})
    run = dict(seed=seed, ticks=600, mods=mods, value=dict(total=value), destroyed={'class': dict(turrets=2)}, aliens=dict(lost=value // 2),
               inside=dict(value=inside + 50, main=dict(value=inside, **{'class': dict(power=inside)}), outposts=dict(value=50)), groups=groups,
               places=[dict(half=48, kinds=dict(north='light'))], losses=[[tick, name, x, y, 7] for tick, name, x, y, _ in losses])
    return dict(dict(engine='2.1.28', engine_sha256='e', scene_sha256='s', ticks=600, start_world_sha256=f'w{seed}', arm=arm, seed=seed,
                     settings={} if level == 'medium' else {'fed-difficulty': level}, run=run), **changes)


class WarFiles(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)

    def folder(self, name, *rows):
        (self.root / name).mkdir()
        for row in rows:
            (self.root / name / f"{row['engine']}-{row['arm']}-{row['seed']:04d}.json").write_text(json.dumps(row))
        return str(self.root / name)

    def versions(self, level):
        return [self.folder(f'{level}-{version}', *(war(seed, 'alone', f'{version}.21', level, worth + seed) for seed in range(4)))
                for version, worth in (('0.33', 200), ('0.34', 300))]


class VersionsTests(WarFiles):
    def setUp(self):
        super().setUp()
        self.levels = {level: self.versions(level) for level in war_versions.LEVELS}

    def base(self, *more, **changes):
        return self.folder('base', *(war(seed, 'base', value=100 + seed, **changes) for seed in range(4)), *more)

    def test_the_base_game_stands_once_and_each_level_has_both_versions(self):
        result = war_versions.collect(self.base(), self.levels)
        self.assertEqual((result['engine'], result['seeds'], result['ticks'], result['versions']), ('2.1.28', 4, 600, ['0.33', '0.34']))
        self.assertEqual(result['base']['value']['value'], 101.5)
        for level in war_versions.LEVELS:
            self.assertEqual([row['value'] for row in result['levels'][level]['value']], [201.5, 301.5])
            self.assertEqual([row['value'] for row in result['levels'][level]['turrets']], [2, 2])
            self.assertEqual([row['value'] for row in result['levels'][level]['inside']], [50, 50], 'the outposts count')

    def test_the_folder_of_the_base_game_may_hold_another_arm(self):
        base = self.base(*(war(seed, 'alone', '0.33.21') for seed in range(4)))
        self.assertEqual(war_versions.collect(base, self.levels)['base']['value']['value'], 101.5)

    def test_a_series_that_does_not_fit_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'is not a series on hard'):
            war_versions.collect(self.base(), self.levels | dict(hard=self.levels['nightmare']))
        with self.assertRaisesRegex(ValueError, 'different versions'):
            war_versions.collect(str(self.root / 'base'), self.levels | dict(hard=self.levels['hard'][::-1]))

    def test_other_start_saves_or_seeds_are_refused(self):
        with self.assertRaisesRegex(ValueError, 'start_world_sha256'):
            war_versions.collect(self.base(start_world_sha256='other'), self.levels)
        with self.assertRaisesRegex(ValueError, 'differ in their seeds'):
            war_versions.collect(self.folder('fewer', *(war(seed, 'base') for seed in range(3))), self.levels)

    def test_the_runs_on_another_base_are_a_series_of_their_own(self):
        row = lambda seed, value: war(seed, 'base', value=value, base='corner')
        base = self.base(*(row(seed, 7) | dict(engine='2.1.28-corner') for seed in range(4)))
        self.assertEqual(war_versions.series(base, 'base')[1][0]['run']['value']['total'], 100)
        self.assertEqual(war_versions.series(base, 'base', ground='corner')[1][0]['run']['value']['total'], 7)
        with self.assertRaisesRegex(ValueError, 'must hold runs of the arm base'):
            war_versions.collect(base, self.levels, 'woods')

    def test_the_command_writes_the_file(self):
        output = self.root / 'versions.json'
        arguments = ['war_versions.py', '--base', self.base(), '--output', str(output)]
        for level, pair in self.levels.items():
            arguments += [f'--{level}', *pair]
        with mock.patch.object(sys, 'argv', arguments), contextlib.redirect_stdout(io.StringIO()):
            war_versions.main()
        self.assertEqual(list(json.loads(output.read_bytes())['levels']), list(war_versions.LEVELS))


class PlaceTests(unittest.TestCase):
    def test_a_tile_lies_in_a_square_or_in_an_outline(self):
        # An L whose north-eastern quarter is open ground.
        corner = dict(places=[dict(x=100, y=0, outline=[[-10, -10], [0, -10], [0, 0], [10, 0], [10, 10], [-10, 10]])])
        square = dict(places=[dict(x=100, y=0, half=10)])
        for x, y, within in ((95, -5, (True, True)), (105, -5, (False, True)), (105, 5, (True, True)), (89, 0, (False, False))):
            self.assertEqual((war_figures.within(corner, x, y), war_figures.within(square, x, y)), within)


class BreakthroughTests(WarFiles):
    def test_two_arms_give_the_breakthrough_and_leave_the_results_alone(self):
        fallen = [(21, 'stone-wall', 48, 0, 0), (30, 'radar', 20, 0, 90)]
        base = self.folder('base', *(war(seed, 'base') for seed in range(3)), *(war(seed, 'alone', '0.33.21') for seed in range(3)))
        alone = self.folder('alone', *(war(seed, 'alone', '0.34.21', 'nightmare', losses=fallen if seed == 2 else ()) for seed in range(3)),
                            *(war(seed, 'base', losses=fallen) for seed in range(3)))
        output, results = self.root / 'breakthrough.json', self.root / 'results.json'
        with mock.patch.object(sys, 'argv', ['war_figures.py', '--base', base, '--alone', alone, '--breakthrough', str(output),
                                             '--results', str(results)]), contextlib.redirect_stdout(io.StringIO()):
            war_figures.main()
        trace = json.loads(output.read_bytes())
        self.assertFalse(results.exists())
        self.assertEqual({key: trace[key] for key in ('mod', 'difficulty', 'seed', 'runs', 'units', 'broken', 'buildings', 'value', 'median_value', 'base_value')},
                         dict(mod='0.34', difficulty='nightmare', seed=2, runs=3, units=20, broken=20, buildings=1, value=90, median_value=0, base_value=0))


if __name__ == '__main__':
    unittest.main()
