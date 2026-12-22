import unittest

from work_phase_times import slots


def log(ticks, handlers=True):
    """The lines the mod writes for a slot every 15 ticks, as in a log of the engine."""
    lines = []
    for tick in range(15, ticks + 1, 15):
        script = '  12.345 Script @__factorio-enemy-director__/campaign/work_phases.lua:140: [enemy-director] '
        lines.append(f'{script}work phase {tick // 15 % 4} tick {tick} Duration: {tick / 100:f}ms')
        if handlers:
            lines.append(f'{script}event handlers until tick {tick} Duration: 0.250000ms')
    return '\n'.join(lines)


class SlotTests(unittest.TestCase):
    def test_slots_and_event_handlers_are_told_apart(self):
        phases, handlers = slots(log(120), 120)
        self.assertEqual(phases, {0: [.6, 1.2], 1: [.15, .75], 2: [.3, .9], 3: [.45, 1.05]})
        self.assertEqual(handlers, [.25] * 8)

    def test_a_log_with_gaps_is_refused(self):
        with self.assertRaises(ValueError):
            slots(log(60), 120)
        with self.assertRaises(ValueError):
            slots(log(120, handlers=False), 120)


if __name__ == '__main__':
    unittest.main()
