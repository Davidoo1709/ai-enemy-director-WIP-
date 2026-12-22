"""Check the drawing of the gallery as far as it needs no installed game: ways, reach outlines, raids and sprite places."""
from importlib.util import find_spec
from pathlib import Path
import json
import math
import sys
import unittest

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
        first, second = raids([(100, 0, 0), (900, 20, 0), (9000, 40, -30)])
        self.assertEqual((len(first), len(second)), (2, 1))
        walls = [(50, 0, 48), (60, -49, 0), (8500, 48, -30)]
        self.assertEqual(route(first, walls, 48)[:2], [(.5, 53.5), (.5, 48.5)])
        self.assertEqual(route(second, walls, 48)[:2], [(53.5, -29.5), (48.5, -29.5)])
        self.assertEqual(route(second, [], 48)[:2], [(53.5, -30), (48.5, -30)], 'no wall fell: the nearest side')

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
    def test_the_figures_of_the_versions_have_a_row_for_each_arm(self):
        data = json.loads((GALLERY / 'versions.json').read_bytes())
        self.assertIn(len(data['arms']), (2, 3))
        self.assertEqual(list(data['levels']), ['medium', 'hard', 'nightmare'])
        for level in data['levels'].values():
            for rows in level.values():
                self.assertEqual(len(rows), len(data['arms']))
                for row in filter(None, rows):
                    self.assertTrue(row['between'][0] <= row['value'] <= row['between'][1])


if __name__ == '__main__':
    unittest.main()
