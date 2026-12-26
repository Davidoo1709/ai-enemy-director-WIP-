"""Make a measuring package of the mod from a built game ZIP, for wars that shall tell more than the released mod does.

python -B qa/measuring_package.py GAME_ZIP OUTPUT_FOLDER [--trace]

The package plays the same war as the mod it is made of: what is added reads and writes down, and decides nothing.
- Its wave log keeps 200 waves and trail trips with 64 events each, where the released mod keeps 16 with 8.
- The interface `factorio-enemy-director-qa` tells what the bases know (qa/measuring-package/interface.lua).
- With --trace it writes down who learned what when, why a wave tears at a wall, and where the members of a wave stand
  when the mod calls it inside (qa/measuring-package/trace.lua).
The war map takes both into its record: `known`, `trace` and the long log in `director`. The title of the package says
that it is no release; its file name is that of the package it is made of.

The released mod holds nothing of this, so it costs nothing there. Every addition names the line of the mod it stands
at, and that line must be there exactly once: qa/test_measuring_package.py fails when the mod has moved on.
"""
import argparse
import json
from collections import namedtuple
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

SOURCES = Path(__file__).with_name('measuring-package')
# In the file of the mod, this text gets that one in its place.
Change = namedtuple('Change', 'file old new')

LOG = [
    Change('campaign/wave_log.lua', 'local log={waves=16,trails=16,candidates=3,corridors=7,way=8,names=8,events=8}',
           'local log={waves=200,trails=200,candidates=3,corridors=7,way=8,names=8,events=64}'),
]


def after(file, line, call):
    return Change(file, line, line + call)


def before(file, line, call):
    return Change(file, line, call + line)


# The name and the version stay, or the war would not find the mod. In a list of mods it cannot be taken for the release.
TITLE = 'QA MEASURING BUILD, DO NOT PUBLISH: '

TRACE = [
    before('field/intelligence.lua', '    if not intel.gone(book,card) and record(book.cards,card,math.huge) then filed[#filed+1]=card end\n',
           '    filed[card]=get(book.cards,card.id) or false\n'),
    before('field/intelligence.lua', '    if get(book.cards,card.id)==card then stay[#stay+1]=card end\n',
           '    if get(book.cards,card.id)==card then qa_trace.card(book,card,filed[card] or nil) end\n'),
    after('field/intelligence.lua', '  local old=get(book.defenses,sighting.id)\n', '  qa_trace.gun(book,sighting,old)\n'),
    after('field/intelligence.lua', '  if not best[1] then return false end\n', '  qa_trace.asked(base,best)\n'),
    before('campaign/wave_dig.lua', "  if way[1] then wave_log.event(wave,'dig',way[1].position,#way,tick) end\n",
           '  if way[1] then qa_trace.dig(wave,step,orders.goal(step),way,torn,gained) end\n'),
    before('campaign/wave_steps.lua', "      wave_log.event(wave,'inside',wave.inside.position,nil,tick)\n", '      qa_trace.inside(wave)\n'),
]
# On the first line of a file, which is a comment, so that every line keeps its number.
REQUIRE = "local qa_trace=require('qa_trace') "


def changed(files, trace=False):
    """The files of the mod, as {path: bytes}, with the additions."""
    result = dict(files)
    # The build writes this file anew, so it is read and not searched for a text.
    info = json.loads(result['info.json'])
    result['info.json'] = json.dumps(info | dict(title=TITLE + info['title'])).encode()
    changes = LOG + (TRACE if trace else [])
    for file, old, new in changes:
        text = result[file].decode()
        if text.count(old) != 1:
            raise ValueError(f'{file} holds this {text.count(old)} times instead of once: {old.strip()}')
        result[file] = text.replace(old, new).encode()
    for file in {change.file for change in TRACE} if trace else ():
        if not result[file].startswith(b'--'):
            raise ValueError(f'{file} does not begin with a comment')
        result[file] = REQUIRE.encode() + result[file]
    if trace:
        result['qa_trace.lua'] = (SOURCES / 'trace.lua').read_bytes()
    result['qa_interface.lua'] = (SOURCES / 'interface.lua').read_bytes()
    result['control.lua'] = result['control.lua'].rstrip() + b"\nrequire('qa_interface')\n"
    return result


def make(package, folder, trace=False):
    """The measuring package under the name of the package it is made of."""
    target = folder / package.name
    if target.resolve() == package.resolve():
        raise ValueError('The measuring package would replace the package it is made of')
    with ZipFile(package) as archive:
        entries = [name for name in archive.namelist() if not name.endswith('/')]
        root = entries[0].partition('/')[0]
        files = {name.partition('/')[2]: archive.read(name) for name in entries}
    folder.mkdir(parents=True, exist_ok=True)
    with ZipFile(target, 'w', ZIP_DEFLATED) as archive:
        for path, data in sorted(changed(files, trace).items()):
            # One date, so that the same package always has the same digest.
            archive.writestr(ZipInfo(f'{root}/{path}', (2000, 1, 1, 0, 0, 0)), data, ZIP_DEFLATED)
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('package', type=Path, help='Built game ZIP')
    parser.add_argument('output', type=Path)
    parser.add_argument('--trace', action='store_true')
    args = parser.parse_args()
    print(make(args.package, args.output, args.trace))


if __name__ == '__main__':
    main()
