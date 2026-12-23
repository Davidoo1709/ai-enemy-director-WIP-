"""Measure the searches that a scout makes on a base of the war map (Linux or WSL). Run it on a quiet machine.

python3 qa/scout_reads.py --engine HEADLESS.tar.xz --save COST/start.zip --output RESULTS

--save is the start.zip that qa/mod_cost.py keeps, of the base `large` by default. The mod itself is not loaded. A probe
stands 26 tiles outside every eighth turret and makes the searches of field/contact_map there, at 40, 60, 80 and 100
tiles: the turrets, the machines with their four quarters where the limit of 48 is full, and the count of the walls. It
reads the number and the place of all it finds, and repeats the round. The time is that of one place.
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import sys
import tarfile
import tempfile

import war_runs
from compat20_scenarios import digest, native_server, stage, write_json
from engines import ENGINES

PROBE, FINISHED, RADII, ROUNDS = 'scout-reads', 'READS-FINISHED', (40, 60, 80, 100), 10
KINDS = 'turrets', 'machines', 'walls'
CONTROL = """local turrets={'ammo-turret','electric-turret','fluid-turret','artillery-turret','turret'}
local machines={'accumulator','assembling-machine','boiler','burner-generator','furnace','fusion-generator','fusion-reactor',
  'generator','lab','mining-drill','reactor','roboport','rocket-silo','solar-panel'}
script.on_init(function() storage.start=game.tick+60 end)

local function places(s)
  local list,middle=s.find_entities_filtered{type=turrets,force='player'},{x=0,y=0}
  for _,e in ipairs(list) do middle.x,middle.y=middle.x+e.position.x/#list,middle.y+e.position.y/#list end
  local result={}
  for i=1,#list,8 do
    local p=list[i].position
    local d=math.max(1,math.sqrt((p.x-middle.x)^2+(p.y-middle.y)^2))
    result[#result+1]={x=p.x+26*(p.x-middle.x)/d,y=p.y+26*(p.y-middle.y)/d}
  end
  return result
end

local function read(list)
  local n=0
  for _,e in ipairs(list) do if e.unit_number and e.position.x then n=n+1 end end
  return n
end
local searches={
  turrets=function(s,p,r) return read(s.find_entities_filtered{position=p,radius=r,type=turrets,force='player',limit=r>40 and 256 or 64}) end,
  machines=function(s,p,r)
    local n=read(s.find_entities_filtered{position=p,radius=r,type=machines,force='player',limit=48})
    for i=0,n<48 and -1 or 3 do
      local x,y=p.x-(i%2)*r,p.y-math.floor(i/2)*r
      n=n+read(s.find_entities_filtered{area={{x,y},{x+r,y+r}},type=machines,force='player',limit=12})
    end
    return n
  end,
  walls=function(s,p,r) return s.count_entities_filtered{position=p,radius=r,type={'wall','gate'},force='player',limit=48} end}

script.on_event(defines.events.on_tick,function(event)
  if event.tick~=storage.start then return end
  local s=game.surfaces.nauvis
  local at=places(s)
  for _,kind in ipairs{KINDS} do
    for _,radius in ipairs{RADII} do
      local found,most=0,0
      local profiler=helpers.create_profiler()
      for _=1,ROUNDS do
        for _,p in ipairs(at) do
          local n=searches[kind](s,p,radius)
          found,most=found+n,math.max(most,n)
        end
      end
      profiler.stop()
      profiler.divide(ROUNDS*#at)
      log{'','SCOUT-READ '..kind..' '..radius..' '..#at..' '..found/(ROUNDS*#at)..' '..most..' ',profiler}
    end
  end
  log('READS-FINISHED')
end)
"""
ROW = re.compile(r'SCOUT-READ (\w+) (\d+) (\d+) ([\d.]+) (\d+) Duration: ([\d.]+)ms')


def control():
    """The script of the probe with its kinds of search, radii and rounds."""
    kinds = ','.join(f"'{kind}'" for kind in KINDS)
    return CONTROL.replace('KINDS', kinds).replace('RADII', ','.join(map(str, RADII))).replace('ROUNDS', str(ROUNDS))


def rows(log):
    """The time of one place for each kind of search and radius, from the log of the probe."""
    found = [dict(kind=kind, radius=int(radius), places=int(places), found=round(float(mean), 1), most=int(most), ms=float(ms))
             for kind, radius, places, mean, most, ms in ROW.findall(log)]
    if len(found) != len(KINDS) * len(RADII):
        raise ValueError(f'The log holds {len(found)} of {len(KINDS) * len(RADII)} measurements')
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--engine', type=Path, required=True, help='Official Linux headless archive')
    parser.add_argument('--save', type=Path, required=True, help='The start.zip of qa/mod_cost.py')
    parser.add_argument('--base', choices=war_runs.BASES, default=war_runs.LARGE, help='That the save is made of')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if not sys.platform.startswith('linux'):
        parser.error('The Linux headless engine requires Linux or WSL.')
    archive = digest(args.engine)
    series = next((series for series, engine in ENGINES.items() if engine.sha256 == archive), None)
    if not series:
        parser.error('The archive is none of the supported official engines.')
    args.output.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory(prefix='fed-reads-') as temp:
        scratch = Path(temp)
        with tarfile.open(args.engine) as files:
            files.extractall(scratch, filter='data')
        command, mods, world, server = stage(scratch / 'factorio', scratch / 'reads')
        war_runs.install(mods, series, 30000, 1000, base=args.base)
        probe = mods / f'{PROBE}_1.0.0'
        probe.mkdir()
        write_json(probe / 'info.json', dict(name=PROBE, version='1.0.0', title='Searches of a scout', author='QA',
            factorio_version=series, dependencies=['base']))
        (probe / 'control.lua').write_text(control())
        listing = json.loads((mods / 'mod-list.json').read_bytes())
        listing['mods'].append(dict(name=PROBE, enabled=True))
        write_json(mods / 'mod-list.json', listing)
        save = world / 'saves/start.zip'
        shutil.copyfile(args.save, save)
        found = rows(native_server(command, save, server, scratch / 'reads.log', FINISHED, seconds=1800))
    write_json(args.output / 'result.json', dict(engine=ENGINES[series].version, base=args.base, reads=found))
    for row in found:
        print(f"{row['kind']} within {row['radius']}: {row['ms']} ms a look, {row['found']} found, {row['most']} at most")


if __name__ == '__main__':
    main()
