"""Check the drawing of the gallery as far as it needs no installed game, and the scripts that write its measured data."""
import contextlib
from importlib.util import find_spec
import io
import json
import math
from pathlib import Path
import re
import sys
import tempfile
import unittest
from unittest import mock

import gallery_ground
import war_figures
import war_comparison
from test_publication import AWAITED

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

    def test_a_unit_stands_between_the_steps_of_its_way(self):
        from figures.breakthrough import place_at
        path = [[100, 0, 0], [140, 4, 0], [180, 4, 2]]
        self.assertEqual(place_at(path, 110), (1, 0, .25))
        self.assertEqual(place_at(path, 180), (4, 2, .5))
        self.assertEqual(place_at(path, 100), (0, 0, .25))
        self.assertIsNone(place_at(path, 99), 'before it came near')
        self.assertIsNone(place_at(path, 181), 'after its death')
        self.assertEqual(place_at(path[:1], 100), (0, 0, 0))

    def test_ways_that_lie_on_each_other_are_brighter(self):
        from PIL import Image
        from figures.breakthrough import flow
        way, other = [(5, 5), (35, 5)], [(20, 5), (20, 35)]
        canvas = flow(Image.new('RGB', (40, 40)), [way, way, other], 3)
        once, twice, none = (canvas.getpixel(spot)[0] for spot in ((20, 30), (10, 5), (5, 30)))
        self.assertTrue(twice > once > none == 0)

    def test_a_turret_looks_out_of_its_place(self):
        from figures.bases import outward
        square = dict(half=10)
        outline = dict(outline=[[-10, -10], [10, -10], [10, 10], [-10, 10]])
        for x, y, side in ((0, -8, 'north'), (8, 1, 'east'), (1, 8, 'south'), (-8, 1, 'west')):
            self.assertEqual((outward(square, x, y), outward(outline, x, y)), (side, side))

    def test_the_place_of_a_sprite_on_its_files(self):
        from figures.game import pictures
        run = dict(filenames=['a', 'b'], width=10, height=20, line_length=8, lines_per_file=8, frame_count=16, direction_count=16, scale=.5)
        sprite, = pictures(run, .25, 9)
        self.assertEqual((sprite.file, sprite.part), ('b', (10, 20, 20, 40)))
        turret = dict(width=10, height=20, frame_count=2, direction_count=64, stripes=[
            dict(filename=name, width_in_frames=2, height_in_frames=16) for name in 'abcd'])
        sprite, = pictures(turret, .5, 1)
        self.assertEqual((sprite.file, sprite.part), ('c', (10, 0, 20, 20)))

    def test_the_picture_of_the_window_has_every_box_of_the_settings(self):
        from figures.window import BOXES
        tab = (ROOT / 'mod/interface/settings_tab.lua').read_text(encoding='utf-8')
        self.assertEqual(list(BOXES), re.findall(r"\{setting='([\w-]+)'", tab))

    def test_a_text_of_the_mod_reads_as_in_the_game(self):
        from figures.game import Game, read_locale
        game = Game.__new__(Game)
        game.locale = read_locale(ROOT / 'mod/locale/en')
        self.assertEqual([game.words('fed-panel.tile-waves', count) for count in (1, 2)], ['wave out', 'waves out'])
        self.assertEqual(game.words('fed-panel.strength-value', 96, 180), '96 of 180')

    def test_every_picture_of_the_gallery_has_its_drawing(self):
        import draw_figures
        awaited = {Path(name).stem for name in AWAITED}
        self.assertEqual({path.stem for path in GALLERY.glob('*.png')} | awaited, set(draw_figures.PICTURES))


class DataTests(unittest.TestCase):
    def rows(self, name, series):
        data = json.loads((GALLERY / name).read_bytes())
        for measured in data['maps'].values():
            self.assertEqual(list(measured), series)
            for measures in measured.values():
                for row in measures.values():
                    self.assertTrue(row['between'][0] <= row['value'] <= row['between'][1])
        return data

    def test_the_comparison_with_the_base_game_has_every_base(self):
        data = self.rows('comparison.json', ['base', 'mod'])
        self.assertEqual(list(data['maps']), list(gallery_ground.BASES))

    @unittest.skipIf('difficulties.json' in AWAITED, 'the wars on the difficulties are not played yet')
    def test_the_comparison_of_difficulties_has_every_level(self):
        data = self.rows('difficulties.json', ['base', *war_comparison.DIFFICULTIES])
        self.assertEqual(list(data['maps']), list(war_comparison.MAPS))


def war(seed, arm, version=None, level='medium', value=100, losses=(), **changes):
    """A result of qa/war_runs.py with what the figures read of it."""
    inside = sum(worth for *_, worth in losses)
    groups = [dict(id=7, inside=dict(main=20))] if losses else []
    mods = {'base': '2.1.28'} | ({'factorio-enemy-director': version} if version else {})
    run = dict(seed=seed, ticks=600, mods=mods, value=dict(total=value + 40, **{'class': dict(walls=40)}), destroyed={'class': dict(turrets=2)}, aliens=dict(lost=value // 2),
               inside=dict(value=inside + 50, main=dict(value=inside, buildings=sum(worth > 0 for *_, worth in losses)), outposts=dict(value=50)), groups=groups,
               places=[dict(name='main', x=0, y=0, half=48)], losses=[[tick, name, x, y, 7] for tick, name, x, y, _ in losses])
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

    def series(self, name, arm, *grounds, seeds=4, **given):
        """A folder with the wars of an arm on some bases. A war of seed 3 is worth 3 more than one of seed 0."""
        value = given.pop('value', 100)
        rows = [war(seed, arm, value=value + seed, **given) | ({} if ground == 'classic' else dict(base=ground))
                for ground in grounds or ('classic',) for seed in range(seeds)]
        (self.root / name).mkdir()
        for row in rows:
            (self.root / name / f"{row.get('base', 'classic')}-{row['seed']}.json").write_text(json.dumps(row))
        return str(self.root / name)


class ComparisonTests(WarFiles):
    SEEDS = range(4)

    def setUp(self):
        super().setUp()
        self.grounds = ('classic', 'corner')
        self.base = self.series('base', 'base', *self.grounds)
        self.mod = self.series('mod', 'alone', *self.grounds, version='0.35.21', level='nightmare', value=300)

    def test_each_base_has_the_base_game_and_the_mod(self):
        result = war_comparison.by_base(self.base, self.mod, self.SEEDS, self.grounds)
        self.assertEqual({key: result[key] for key in ('engine', 'ticks', 'seeds', 'difficulty', 'mod')},
                         dict(engine='2.1.28', ticks=600, seeds=4, difficulty='nightmare', mod='0.35'))
        for ground in self.grounds:
            rows = result['maps'][ground]
            self.assertEqual({name: row['value']['value'] for name, row in rows.items()}, dict(base=101.5, mod=301.5), 'without the walls')
            self.assertEqual((rows['mod']['turrets']['value'], rows['mod']['inside']['value']), (2, 50), 'the outposts count')

    def test_only_the_seeds_that_are_asked_for_are_taken(self):
        result = war_comparison.by_base(self.base, self.mod, range(3), self.grounds)
        self.assertEqual((result['seeds'], result['maps']['corner']['base']['value']['value']), (3, 101))
        with self.assertRaisesRegex(ValueError, r'lacks the seeds \[4\]'):
            war_comparison.by_base(self.base, self.mod, range(5), self.grounds)
        with self.assertRaisesRegex(ValueError, 'must hold runs of the arm base on woods'):
            war_comparison.by_base(self.base, self.mod, self.SEEDS, ('woods',))

    def test_other_start_saves_are_refused(self):
        other = self.series('other', 'alone', *self.grounds, version='0.35.21', level='nightmare', start_world_sha256='other')
        with self.assertRaisesRegex(ValueError, 'differ on classic.*start_world_sha256'):
            war_comparison.by_base(self.base, other, self.SEEDS, self.grounds)

    def test_two_difficulties_in_one_series_are_refused(self):
        mixed = self.series('mixed', 'alone', 'classic', version='0.35.21', level='nightmare')
        for seed in self.SEEDS:
            row = war(seed, 'alone', version='0.35.21', level='easy') | dict(base='corner')
            (self.root / 'mixed' / f'corner-{seed}.json').write_text(json.dumps(row))
        with self.assertRaisesRegex(ValueError, 'several difficulties in mod'):
            war_comparison.by_base(self.base, mixed, self.SEEDS, self.grounds)

    def levels(self, **versions):
        return {level: self.series(level, 'alone', *self.grounds, version=versions.get(level, '0.35.21'), level=level) for level in war_comparison.DIFFICULTIES}

    def test_the_difficulties_stand_beside_the_base_game(self):
        result = war_comparison.by_difficulty(self.base, self.levels(), self.SEEDS, self.grounds)
        self.assertEqual((result['mod'], list(result['maps']['corner'])), ('0.35', ['base', *war_comparison.DIFFICULTIES]))

    def test_a_folder_of_another_difficulty_or_version_is_refused(self):
        levels = self.levels(hard='0.34.21')
        with self.assertRaisesRegex(ValueError, 'several versions'):
            war_comparison.by_difficulty(self.base, levels, self.SEEDS, self.grounds)
        with self.assertRaisesRegex(ValueError, 'on hard, not on easy'):
            war_comparison.by_difficulty(self.base, levels | dict(easy=levels['hard']), self.SEEDS, self.grounds)

    def test_the_figures_bear_the_version_whose_wars_are_equal(self):
        played = self.series('played', 'alone', *self.grounds, version='0.35.21', level='nightmare', value=300, mod_sha256='old', wall_seconds=9)
        release = self.series('release', 'alone', 'corner', 'woods', seeds=2, version='0.40.21', level='nightmare', value=300, mod_sha256='new', wall_seconds=5)
        result = war_comparison.by_base(self.base, played, self.SEEDS, self.grounds, release)
        self.assertEqual(result['mod'], '0.40')
        values = result['played'].pop('equal_values')
        self.assertEqual(result['played'], dict(mod_sha256='old', release_sha256='new', equal_wars=2), 'woods is not among them')
        self.assertEqual(values, 2 * len(war_figures.play(war(0, 'alone', '0.35.21', 'nightmare', mod_sha256='old') | dict(base='corner'))))

    def test_a_version_whose_wars_go_another_way_is_refused(self):
        played = self.series('played', 'alone', *self.grounds, version='0.35.21', level='nightmare', value=300, mod_sha256='old')
        for name, given, said in (('other', dict(value=301), 'goes another way: 1 values differ'), ('easier', dict(value=300, level='hard'), 'holds none of these wars')):
            release = self.series(name, 'alone', 'corner', **dict(dict(version='0.40.21', level='nightmare', mod_sha256='new'), **given))
            with self.subTest(name), self.assertRaisesRegex(ValueError, said):
                war_comparison.by_base(self.base, played, self.SEEDS, self.grounds, release)

    def test_wars_of_two_packages_are_refused(self):
        played = self.series('played', 'alone', *self.grounds, version='0.35.21', level='nightmare', value=300, mod_sha256='old')
        path = self.root / 'played/classic-1.json'
        path.write_text(json.dumps(json.loads(path.read_text()) | dict(mod_sha256='third')))
        release = self.series('release', 'alone', 'corner', version='0.40.21', level='nightmare', value=300, mod_sha256='new')
        with self.assertRaisesRegex(ValueError, 'several packages'):
            war_comparison.by_base(self.base, played, self.SEEDS, self.grounds, release)

    def test_the_command_writes_the_file(self):
        output = self.root / 'difficulties.json'
        arguments = ['war_comparison.py', 'difficulties', '--base', self.base, '--seeds', '0-3', '--map', 'corner', '--output', str(output)]
        for level, folder in self.levels().items():
            arguments += [f'--{level}', folder]
        with mock.patch.object(sys, 'argv', arguments), contextlib.redirect_stdout(io.StringIO()):
            war_comparison.main()
        self.assertEqual(list(json.loads(output.read_bytes())['maps']), ['corner'])


class PlaceTests(unittest.TestCase):
    def test_a_tile_lies_in_a_square_or_in_an_outline(self):
        # An L whose north-eastern quarter is open ground.
        corner = dict(places=[dict(x=100, y=0, outline=[[-10, -10], [0, -10], [0, 0], [10, 0], [10, 10], [-10, 10]])])
        square = dict(places=[dict(x=100, y=0, half=10)])
        for x, y, within in ((95, -5, (True, True)), (105, -5, (False, True)), (105, 5, (True, True)), (89, 0, (False, False))):
            self.assertEqual((war_figures.within(corner, x, y), war_figures.within(square, x, y)), within)


class BreakthroughTests(WarFiles):
    def test_a_long_pause_parts_two_raids(self):
        self.assertEqual([len(raid) for raid in war_figures.raids([[100, 0, 30], [900, 20, 0], [9000, 40, -30]])], [2, 1])

    def test_the_strongest_war_is_told_with_its_counterpart(self):
        fallen = [(21, 'stone-wall', 48, 0, 0), (25, 'gun-turret', 40, 0, 0), (30, 'radar', 20, 0, 90), (40, 'radar', 60, 0, 0)]
        base = self.folder('base', *(war(seed, 'base') for seed in range(3)), *(war(seed, 'alone', '0.34.21') for seed in range(3)))
        alone = self.folder('alone', *(war(seed, 'alone', '0.35.21', 'nightmare', losses=fallen if seed == 2 else ()) for seed in range(3)))
        trace, row = war_figures.strongest(base, alone, 'classic')
        self.assertEqual({key: trace[key] for key in ('mod', 'difficulty', 'base', 'seed', 'runs', 'value', 'base_value', 'median_value', 'losses_inside')},
                         dict(mod='0.35', difficulty='nightmare', base='classic', seed=2, runs=3, value=90, base_value=0, median_value=0,
                              losses_inside=[[30, 20, 0]]))
        self.assertEqual((row['seed'], row['arm'], len(trace['losses'])), (2, 'alone', 4))

    def test_a_folder_without_one_of_the_arms_is_refused(self):
        base = self.folder('base', *(war(seed, 'base') for seed in range(3)))
        with self.assertRaisesRegex(ValueError, 'do not hold wars'):
            war_figures.strongest(base, base, 'classic')


if __name__ == '__main__':
    unittest.main()
