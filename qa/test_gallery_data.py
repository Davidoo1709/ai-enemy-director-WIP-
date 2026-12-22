"""Check the scripts that record and write the data of the gallery, as far as they need no engine."""
import json
from pathlib import Path
import unittest
from unittest import mock

import cost_figures
import gallery_ground
import record_ways
import war_runs

ROOT = Path(__file__).resolve().parents[1]
PLACES = [dict(name='main', x=0, y=0, outline=[[-10, -10], [10, -10], [10, 10], [-10, 10]]), dict(name='iron', x=60, y=0, half=5)]


class GroundTests(unittest.TestCase):
    EXPORT = dict(base='corner', seed=3, reach=352, places=PLACES,
        buildings=[dict(name='stone-wall', x=-9.5, y=-9.5), dict(name='inserter', x=0.5, y=0.5, direction='east'),
                   dict(name='underground-belt', x=9.5, y=9.5, direction='south', type='output')],
        ore=[['coal', 1.5, 2.5, 800], ['coal', 90.5, 0, 800]], trees=[['tree-01', 20.123, 0.456]], cliffs={}, enemies=[['biter-spawner', 200, 0]],
        water=[[0, -300, 5, 'water'], [2, 100, 120, 'water'], [99, 0, 1, 'water']])

    def test_the_ground_keeps_what_lies_near_the_buildings(self):
        ground = gallery_ground.ground(self.EXPORT, margin=20)
        self.assertEqual(ground['area'], [-29.5, -29.5, 29.5, 29.5])
        self.assertEqual(ground['buildings'], {'inserter': [[.5, .5, 1]], 'stone-wall': [[-9.5, -9.5]], 'underground-belt': [[9.5, 9.5, 2, 'out']]})
        self.assertEqual((ground['ore'], ground['trees'], ground['cliffs'], ground['enemies']), ({'coal': [[1.5, 2.5]]}, {'tree-01': [[20.1, .5]]}, {}, {}))
        self.assertEqual(ground['water'], [[0, -29.5, 5]])

    def test_the_text_is_json_with_a_line_for_each_key(self):
        value = dict(one=dict(a=[1, 2], b={}), two='x')
        self.assertEqual(json.loads(gallery_ground.text(value, 1)), value)
        self.assertEqual((gallery_ground.text(value).count('\n'), gallery_ground.text(value, 1).count('\n')), (3, 6))

    def test_every_base_of_the_wars_is_in_the_picture(self):
        self.assertEqual(sorted(gallery_ground.BASES), sorted(war_runs.chosen(['all'])))


class WaysTests(unittest.TestCase):
    def test_a_way_keeps_where_a_unit_moved_and_how_long_it_stood(self):
        stood = [[tick, 0, 0] for tick in range(0, 100, 20)]
        path = [*stood, [100, 2, 0], [120, 2.5, 0], [140, 4, 0], [160, 4, 0]]
        self.assertEqual(record_ways.steps(path), [[0, 0, 0], [80, 0, 0], [100, 2, 0], [140, 4, 0], [160, 4, 0]])
        self.assertEqual(record_ways.steps(path[:1]), path[:1])

    def test_only_units_that_came_into_the_main_place_have_a_way(self):
        rows = [dict(tick=tick, units=[[1, 'big-biter', tick / 10 - 30, 0], [2, 'big-biter', 60, 0]]) for tick in range(0, 401, 20)]
        (name, path), = record_ways.tracks(rows, PLACES, 220, 300)
        self.assertEqual((name, path[0][0], path[-1]), ('big-biter', 0, [400, 10, 0]))
        with mock.patch.object(record_ways, 'BEFORE', 60), mock.patch.object(record_ways, 'AFTER', 0):
            (_, path), = record_ways.tracks(rows, PLACES, 220, 300)
        self.assertEqual((path[0][0], path[-1][0]), (160, 300))

    def test_every_recorded_picture_has_its_scenario_and_its_recorder(self):
        for name, (case, variant) in record_ways.SCENES.items():
            with self.subTest(name):
                runs = json.loads((ROOT / 'qa/scenarios' / case / 'run.json').read_bytes())
                self.assertIn(variant, [run['name'] for run in runs])
                self.assertTrue((record_ways.WAYS / f'{name}.lua').is_file())
        self.assertTrue((record_ways.WAYS / f'{record_ways.BREAKTHROUGH}.lua').is_file())

    def test_the_version_of_a_package_goes_without_its_edition(self):
        self.assertEqual(war_runs.edition(Path('out/factorio-enemy-director_0.35.21.zip')), '0.35')


class CostTests(unittest.TestCase):
    def result(self, engine, **changes):
        slots = dict(count=80, mean_ms=2, p50_ms=1, p95_ms=5, p99_ms=6, max_ms=9)
        return dict(dict(engine=engine, mod='0.35', base='large', ticks=1200, difficulty='nightmare',
                         update=dict(runs=dict(base=[dict(mean_ms=3), dict(mean_ms=4)], mod=[dict(mean_ms=5), dict(mean_ms=6)])),
                         script=dict(regular_ms_per_tick=.2, handlers_ms_per_tick=.1, slots=slots)), **changes)

    def test_the_engines_stand_side_by_side(self):
        data = cost_figures.collect([self.result('2.1.28'), self.result('2.0.77')])
        self.assertEqual([engine['engine'] for engine in data['engines']], ['2.0.77', '2.1.28'])
        self.assertEqual(data['engines'][0], dict(engine='2.0.77', update_ms=dict(base=[3, 4], mod=[5, 6]),
                                                  script_ms=dict(regular=.2, handlers=.1), slot_ms=dict(mean=2, p95=5, max=9)))

    def test_results_that_do_not_fit_are_refused(self):
        with self.assertRaisesRegex(ValueError, 'differ in mod, ticks'):
            cost_figures.collect([self.result('2.1.28'), self.result('2.0.77', mod='0.34', ticks=600)])
        with self.assertRaisesRegex(ValueError, 'the same engine'):
            cost_figures.collect([self.result('2.1.28'), self.result('2.1.28')])


if __name__ == '__main__':
    unittest.main()
