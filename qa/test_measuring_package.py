import json
from pathlib import Path
import sys
import tempfile
import unittest
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'out/lua-python'))

from lupa.lua52 import LuaRuntime

import measuring_package

# What the trace calls stand for in the engine, and the rows they wrote as one text.
WORLD = """
game={tick=900}
storage={fed_combat={bases={[3]={id=3,book={}},[4]={id=4,book={}}}}}
trace=dofile(...)
book=storage.fed_combat.bases[4].book
function rows()
  local list={}
  for i,row in ipairs(storage.fed_trace or {}) do
    local keys={}
    for key,v in pairs(row) do
      keys[#keys+1]=key..'='..(type(v)=='table' and (v.x and v.x..','..v.y or '#'..#v) or tostring(v))
    end
    table.sort(keys)
    list[i]=table.concat(keys,' ')
  end
  return table.concat(list,';')
end
"""


def mod():
    folder = ROOT / 'mod'
    return {path.relative_to(folder).as_posix(): path.read_bytes() for path in folder.rglob('*') if path.is_file()}


class PackageTests(unittest.TestCase):
    def test_every_addition_finds_its_place_in_the_mod(self):
        files, lua = mod(), LuaRuntime()
        for trace in (False, True):
            with self.subTest(trace=trace):
                made = measuring_package.changed(files, trace)
                added = {'qa_interface.lua'} | ({'qa_trace.lua'} if trace else set())
                self.assertEqual(made.keys() - files.keys(), added)
                touched = {change.file for change in measuring_package.LOG + (measuring_package.TRACE if trace else [])} | {'control.lua', 'info.json'}
                self.assertEqual({path for path in files if made[path] != files[path]}, touched)
                info, old = json.loads(made['info.json']), json.loads(files['info.json'])
                self.assertEqual(info, old | dict(title='QA MEASURING BUILD, DO NOT PUBLISH: ' + old['title']))
                for path in touched - {'info.json'} | added:
                    self.assertIs(lua.eval('function(text) return load(text)~=nil end')(made[path].decode()), True, path)

    def test_the_title_is_changed_in_the_file_as_the_build_writes_it(self):
        files = mod()
        files['info.json'] = json.dumps(json.loads(files['info.json']), separators=(',', ':')).encode()
        made = json.loads(measuring_package.changed(files)['info.json'])
        self.assertTrue(made['title'].startswith('QA MEASURING BUILD'), made['title'])

    def test_a_mod_that_moved_on_is_refused(self):
        files = mod()
        files['campaign/wave_log.lua'] = b'-- nothing\n'
        with self.assertRaisesRegex(ValueError, 'wave_log.lua holds this 0 times'):
            measuring_package.changed(files)

    def test_the_package_keeps_its_name_and_never_replaces_its_source(self):
        with tempfile.TemporaryDirectory() as temp:
            source = Path(temp) / 'factorio-enemy-director_9.9.21.zip'
            with ZipFile(source, 'w') as archive:
                for path, data in mod().items():
                    archive.writestr(f'{source.stem}/{path}', data)
            one, two = (measuring_package.make(source, Path(temp) / name, True) for name in ('one', 'two'))
            self.assertEqual(one.name, source.name)
            self.assertEqual(one.read_bytes(), two.read_bytes())
            with ZipFile(one) as archive:
                self.assertIn(f'{source.stem}/qa_trace.lua', archive.namelist())
            with self.assertRaises(ValueError):
                measuring_package.make(source, Path(temp))


class TraceTests(unittest.TestCase):
    def rows(self, code):
        lua = LuaRuntime()
        lua.execute(WORLD, str(measuring_package.SOURCES / 'trace.lua'))
        lua.execute(code)
        return lua.eval('rows()').split(';')

    def test_a_card_is_told_when_it_is_new_or_its_guns_are(self):
        rows = self.rows("""
            local function card(guns) return {id=7,name='boiler',position={x=1.6,y=-3},seen=800,guns=guns,hops=1} end
            trace.card(book,card(2),nil)
            trace.card(book,card(3),card(2))
            trace.card(book,card(0),card(3))
            trace.gun(book,{id=8,name='gun-turret',position={x=0,y=0},seen=5},nil)
            trace.gun(book,{id=8,name='gun-turret',position={x=0,y=0},seen=6},{})""")
        self.assertEqual(rows, ['at=2,-3 base=4 guns=2 hops=1 id=7 name=boiler seen=800 tick=900 what=card',
                                'again=true at=2,-3 base=4 guns=0 hops=1 id=7 name=boiler seen=800 tick=900 what=card',
                                'at=0,0 base=4 id=8 name=gun-turret seen=5 tick=900 what=gun'])

    def test_a_full_trace_says_so(self):
        rows = self.rows("""
            for i=1,20003 do trace.asked({id=4},{}) end""")
        self.assertEqual((len(rows), rows[-2:]), (20001, ['base=4 cards=0 tick=900 what=asked', 'tick=900 what=full']))

    def test_a_wave_tells_why_it_digs_and_where_its_members_stand(self):
        rows = self.rows("""
            local wave={id=5,base=4,phase='dispatched',plan='suppress',group={position={x=10,y=0}},target={seen_turrets=0},ordered=700,
              stands={tick=820},inside={position={x=30,y=0}},members={[12]={valid=true,position={x=31,y=0}},[11]={valid=false},[13]=true}}
            trace.dig(wave,{type='attack_area'},{x=40,y=0},{{name='stone-wall',position={x=12.4,y=0}},{}},true,nil)
            trace.inside(wave)""")
        self.assertEqual(rows, ['at=10,0 base=4 first=stone-wall first_at=12,0 goal=40,0 known=0 order=attack_area ordered=200 '
                                'phase=dispatched plan=suppress stood=80 things=2 tick=900 torn=true wave=5 what=dig',
                                'at=30,0 base=4 members=#1 tick=900 wave=5 what=inside'])


if __name__ == '__main__':
    unittest.main()
