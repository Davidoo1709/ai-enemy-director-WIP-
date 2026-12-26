from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

from mod_cost import made_for_both, scouting, slots, updates
import scout_reads


def slot_log(ticks, handlers=True):
    """The lines the mod writes for a slot every 15 ticks, as in a log of the engine."""
    lines = []
    for tick in range(15, ticks + 1, 15):
        script = '  12.345 Script @__factorio-enemy-director__/campaign/work_phases.lua:140: [enemy-director] '
        lines.append(f'{script}work phase {tick // 15 % 4} tick {tick} Duration: {tick / 100:f}ms')
        if handlers:
            lines.append(f'{script}event handlers until tick {tick} Duration: 0.250000ms')
    return '\n'.join(lines)


def update_log(times, mods=('base', 'war-map')):
    """The lines of the engine's verbose benchmark."""
    return '\n'.join([*(f'   1.234 Checksum of {mod}: 12345' for mod in mods), 'run 1:', 'tick,wholeUpdate,',
                      *(f't{tick},{time},' for tick, time in enumerate(times)), '  checksum: 987'])


class SlotTests(unittest.TestCase):
    def test_slots_and_event_handlers_are_told_apart(self):
        phases, handlers = slots(slot_log(120), 120)
        self.assertEqual(phases, {0: [.6, 1.2], 1: [.15, .75], 2: [.3, .9], 3: [.45, 1.05]})
        self.assertEqual(handlers, [.25] * 8)

    def test_what_the_game_plays_after_the_end_does_not_count(self):
        after = '  12.345 Script @__factorio-enemy-director-qa__/control.lua:8: PHASES-FINISHED\n'
        self.assertEqual(slots(f'{slot_log(120)}\n{after}{slot_log(90)}', 120), slots(slot_log(120), 120))

    def test_the_slots_while_scouts_are_out_are_told_apart(self):
        out = '  12.345 Script @__factorio-enemy-director-qa__/control.lua:7: SCOUTS-OUT {} {}'
        log = '\n'.join([out.format(0, 0), slot_log(120), out.format(60, 2), out.format(120, 0)])
        self.assertEqual(scouting(log, 120), [.6, .75, .9, 1.05])
        self.assertEqual(scouting(slot_log(120) + '\n' + '\n'.join(out.format(tick, 0) for tick in (0, 60, 120)), 120), [])
        with self.assertRaises(ValueError):
            scouting(slot_log(120), 120)

    def test_the_parts_of_a_slot_of_a_large_factory_count_as_steps_and_not_as_slots(self):
        part = slot_log(15).replace('tick 15 ', 'tick 20 ').replace('0.150000ms', '3.000000ms')
        phases, handlers = slots(f'{slot_log(120)}\n{part}', 120)
        self.assertEqual((phases[1], len(handlers)), ([.15, .75, 3], 9))
        with self.assertRaises(ValueError):
            slots(f'{slot_log(60)}\n' + '\n'.join([part] * 4), 120)

    def test_a_log_with_gaps_is_refused(self):
        with self.assertRaises(ValueError):
            slots(slot_log(60), 120)
        with self.assertRaises(ValueError):
            slots(slot_log(120, handlers=False), 120)

    def test_a_clock_that_was_set_back_is_refused(self):
        for time in ('0.600000ms', '0.250000ms'):
            with self.subTest(time), self.assertRaisesRegex(ValueError, 'jumped during the run'):
                slots(slot_log(120).replace(time, '18446744071442.252313ms', 1), 120)


class ReadTests(unittest.TestCase):
    LINE = '  9.1 Script @__scout-reads__/control.lua:55: SCOUT-READ {} {} 25 {} 70 Duration: 0.125000ms'

    def test_each_search_has_the_time_of_one_place(self):
        log = '\n'.join(self.LINE.format(kind, radius, 33.44) for kind in scout_reads.KINDS for radius in scout_reads.RADII)
        found = scout_reads.rows(log)
        self.assertEqual(found[0], dict(kind='turrets', radius=40, places=25, found=33.4, most=70, ms=.125))
        self.assertEqual(len(found), 12)
        with self.assertRaises(ValueError):
            scout_reads.rows(log.partition('\n')[2])


class UpdateTests(unittest.TestCase):
    def test_times_are_in_milliseconds(self):
        self.assertEqual(updates(update_log([1500000, 250000]), 2, ['war-map', 'base']), ([1.5, .25], '987'))

    def test_a_clock_that_was_set_back_is_refused(self):
        # As the engine wrote it under WSL.
        with self.assertRaisesRegex(ValueError, 'jumped during the run: 1 of 2 times'):
            updates(update_log([1500000, 18446744071442252313]), 2, ['war-map', 'base'])

    def test_a_clock_that_was_set_forward_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'jumped during the run: 1 of 2 times'):
            updates(update_log([1500000, 90_000_000_000]), 2, ['war-map', 'base'])

    def test_a_missing_update_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'every update'):
            updates(update_log([1500000, 250000]), 3, ['base', 'war-map'])

    def test_a_run_with_other_mods_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'the engine loaded'):
            updates(update_log([1500000]), 1, ['base', 'factorio-enemy-director', 'war-map'])


class SaveTests(unittest.TestCase):
    def test_only_a_save_of_the_war_map_without_the_mod_fits_both_arms(self):
        with tempfile.TemporaryDirectory() as folder:
            save = Path(folder) / 'save.zip'
            for mods, fits in ((b'base war-map', True), (b'base', False), (b'base war-map factorio-enemy-director', False)):
                with self.subTest(mods):
                    with ZipFile(save, 'w') as archive:
                        archive.writestr('save/level-init.dat', mods)
                    self.assertIs(made_for_both(save), fits)


if __name__ == '__main__':
    unittest.main()
