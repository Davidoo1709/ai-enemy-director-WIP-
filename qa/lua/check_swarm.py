"""Exercise the production Lua 5.2 modules in independent game fixtures.

Every spec has a process of its own, as many at a time as there are cores. All failures are reported.
Name one spec file to run it alone.
"""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import os
import subprocess
import sys

root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / "out/lua-python"))
sys.path.insert(0, str(root / "qa"))
from engines import ENGINES
from lupa.lua52 import LuaRuntime
import role_palette

JOBS = min(os.cpu_count() or 1, 8)


def run(path):
    lua = LuaRuntime()
    lua.execute(f"package.path='mod/?.lua;'..package.path; script={{active_mods={{base='{ENGINES['2.1'].version}'}}}}")
    lua.execute(path.read_text(encoding="utf-8"), name=path.as_posix())


def in_process(path):
    return subprocess.run([sys.executable, "-B", __file__, path], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          encoding="utf-8", errors="replace")


def run_all():
    # The largest files are the longest specs: they start first, so that none is left running alone at the end.
    specs = sorted(Path("qa/lua").glob("*_spec.lua"), key=lambda path: (-path.stat().st_size, path.name))
    failed = []
    with ThreadPoolExecutor(JOBS) as pool:
        runs = {pool.submit(in_process, path): path for path in specs}
        for done in as_completed(runs):
            path, result = runs[done], done.result()
            if result.returncode:
                failed.append(path.name)
            print(result.stdout, end="")
            print("FAIL" if result.returncode else "PASS", path.name, flush=True)
    print(f"{len(specs) - len(failed)} of {len(specs)} specs passed", flush=True)
    if failed:
        print("Failed: " + ", ".join(sorted(failed)), flush=True)

    # The role colors stay distinct (design 5.4.2), checked after the specs.
    return int(bool(role_palette.main([]) or failed or not specs))


if __name__ == "__main__":
    os.chdir(root)
    if len(sys.argv) > 1:
        run(Path(sys.argv[1]))
    else:
        sys.exit(run_all())
