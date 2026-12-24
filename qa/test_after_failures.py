import unittest

import after_failures as check


def wave(number, tick, x=0, kind='sector', slots=40, **more):
    """A wave of base 2 that dies 500 ticks after it left, by the direct way from a staging point 60 tiles off."""
    return dict(dict(id=number, base=2, tick=tick, slots=slots, animals=20, target=dict(kind=kind, goal=dict(x=x, y=0)),
                     plan=dict(corridor='direct', staging=dict(x=x, y=60)), outcome=dict(what='destroyed', tick=tick + 500)), **more)


def run(*waves, losses=(), groups=()):
    return dict(director=dict(wave_log=dict(waves=list(waves))), values={'boiler': 150, 'stone-wall': 10}, losses=list(losses),
                groups=list(groups))


def changes(*waves, **more):
    return [(row[0]['id'], row[1], row[2]) for row in check.cases(run(*waves, **more))]


class CaseTests(unittest.TestCase):
    def test_what_the_third_wave_does_other_than_the_second(self):
        first, second = wave(1, 1000), wave(2, 2000, x=40)
        for third, changed in ((wave(3, 3000, x=40), 'nothing'), (wave(3, 3000, x=89), 'another place'),
                               (wave(3, 3000, x=88), 'another way'), (wave(3, 3000, x=40, slots=50), 'another size'),
                               (wave(3, 3000, x=40, plan=dict(corridor='left', staging=dict(x=40, y=60))), 'another way')):
            with self.subTest(changed):
                self.assertEqual(changes(first, second, third), [(3, False, changed)])
        self.assertEqual(changes(first, second, wave(3, 3000, x=40, kind='breach', plan=None)), [(3, True, 'nothing')])

    def test_only_two_failures_at_one_place_before_it_make_a_case(self):
        third = wave(3, 3000)
        for name, first, second in (('far apart', wave(1, 1000), wave(2, 2000, x=49)),
                                    ('still fighting', wave(1, 1000), wave(2, 2600)),
                                    ('broke in', wave(1, 1000, broke_in=True), wave(2, 2000)),
                                    ('without an end', wave(1, 1000), wave(2, 2000, outcome=None)),
                                    ('another base', wave(1, 1000), wave(2, 2000, base=3)),
                                    ('joined', wave(1, 1000), wave(2, 2000, outcome=dict(what='joined', tick=2100)))):
            with self.subTest(name):
                self.assertEqual(changes(first, second, third), [])
        # One that followed the smoke in between is no try, and each further failure is a case of its own.
        smoke = wave(9, 2500, target=dict(kind='trail'))
        self.assertEqual([row[0] for row in changes(wave(1, 1000), wave(2, 2000), smoke, third, wave(4, 4000))], [3, 4])

    def test_a_wave_is_worth_what_its_groups_destroyed_without_walls(self):
        waves = wave(1, 1000), wave(2, 2000), wave(3, 3000)
        groups = [dict(id=1), dict(id=7, part_of=1), dict(id=8, part_of=7)]
        walls = [[1100, 'stone-wall', 0, 0, 1]] * 30
        self.assertEqual(len(changes(*waves, losses=walls + [[1100, 'boiler', 0, 0, 8]], groups=groups)), 1)
        both = walls + [[1100, 'boiler', 0, 0, 8], [1101, 'boiler', 0, 0, 7], [1102, 'boiler', 0, 0, 0]]
        self.assertEqual(changes(*waves, losses=both, groups=groups), [])
        self.assertEqual(check.worth(run(*waves, losses=both, groups=groups)), {1: 300})

    def test_the_table_tells_the_share_of_each_change(self):
        rows = [('classic', wave(1, 1), False, 'nothing', 100), ('woods', wave(2, 2), False, 'another way', 0),
                ('woods', wave(3, 2, broke_in=True), False, 'another way', 500)]
        shown = check.text(check.summary(rows))
        self.assertIn('| all | chosen | another way | 2 | 67 % | 12.5 | 1 |', shown)
        self.assertIn('| classic | chosen | nothing | 1 | 100 % | 5.0 | 0 |', shown)


if __name__ == '__main__':
    unittest.main()
