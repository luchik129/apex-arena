#!/usr/bin/env python3
"""Запекание мира и шаблонов персонажей в assets/*.rbxmx (инструмент разработки).

Запускает генераторы tools/bake/worldgen.lua и riggen.lua в офлайн-моке Roblox (Lua 5.4 через lupa),
сохраняет деревья как JSON-модели Rojo и конвертирует их Rojo в .rbxmx.

    pip install lupa
    ROJO=/path/to/rojo python3 tools/bake.py            # всё
    python3 tools/bake.py world                         # только мир
    python3 tools/bake.py rigs                          # только персонажи и эффекты

ВНИМАНИЕ: перезаписывает assets/world/*.rbxmx и assets/rigs/*.rbxmx. Если ты уже правил эти модели
в Studio и сохранил поверх — не запускай для них bake (см. CLAUDE.md).
"""
import base64
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile

import lupa.lua54 as lupa

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "src")
ASSETS = os.path.join(ROOT, "assets")


def rojo_bin():
    r = os.environ.get("ROJO") or shutil.which("rojo")
    if not r:
        sys.exit("rojo not found: set ROJO=/path/to/rojo or put rojo in PATH")
    return r


def _strip_rojo_attrs(blob):
    """AttributesSerialize без служебных Rojo_Id / Rojo_Target_* (Rojo оставляет их в файле)."""
    data = base64.b64decode(blob)
    n, = struct.unpack_from("<I", data, 0)
    pos, keep = 4, []
    for _ in range(n):
        ln, = struct.unpack_from("<I", data, pos)
        name = data[pos + 4:pos + 4 + ln].decode()
        start = pos
        pos += 4 + ln
        t = data[pos]
        pos += 1
        if t == 0x02:  # string
            sl, = struct.unpack_from("<I", data, pos)
            pos += 4 + sl
        elif t == 0x03:  # bool
            pos += 1
        elif t == 0x06:  # double
            pos += 8
        elif t == 0x05:  # float
            pos += 4
        else:
            return blob  # незнакомый тип — не трогаем
        if not name.startswith("Rojo_"):
            keep.append(data[start:pos])
    if not keep:
        return None
    return base64.b64encode(struct.pack("<I", len(keep)) + b"".join(keep)).decode()


def clean_rbxmx(path):
    text = open(path, encoding="utf-8").read()

    def fix(m):
        out = _strip_rojo_attrs(m.group(2))
        return "" if out is None else m.group(1) + out + m.group(3)

    text = re.sub(r'(\s*<BinaryString name="AttributesSerialize">)([^<]*)(</BinaryString>)', fix, text)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def main():
    what = set(sys.argv[1:]) or {"world", "rigs"}
    lua = lupa.LuaRuntime()
    g = lua.globals()
    g.SRC = SRC
    g.SHARED_LIST = lua.table(*sorted(f[:-4] for f in os.listdir(os.path.join(SRC, "shared")) if f.endswith(".lua")))
    for f in ("shim.lua", "mock.lua"):
        lua.execute(open(os.path.join(HERE, "lua", f), encoding="utf-8").read())
    serialize = lua.execute(open(os.path.join(HERE, "bake", "serialize.lua"), encoding="utf-8").read())
    setup = lua.execute(
        """
        math.randomseed(20241)
        local RS = game:GetService("ReplicatedStorage")
        local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
        for _, n in ipairs(SHARED_LIST) do makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua") end
        return Shared
        """
    )
    Config = lua.eval("require")(setup.Config)
    Locations = lua.eval("require")(setup.Locations)
    load = lua.eval("function(p) return dofile(p) end")
    jobs = []  # (name, tree, out path)
    if "world" in what:
        WG = load(os.path.join(HERE, "bake", "worldgen.lua"))(Config, Locations)
        parent = lua.eval('Instance.new("Folder")')
        for d in (Locations.List[i] for i in range(1, len(Locations.List) + 1)):
            tree = WG.Location(d, parent) if d.style else WG.Lobby(d, parent)
            jobs.append((d.folder, tree, os.path.join(ASSETS, "world", d.folder + ".rbxmx")))
    if "rigs" in what:
        RG = load(os.path.join(HERE, "bake", "riggen.lua"))(setup, Config)
        jobs.append(("Wrestler", RG.Wrestler(), os.path.join(ASSETS, "rigs", "Wrestler.rbxmx")))
        jobs.append(("Referee", RG.Referee(), os.path.join(ASSETS, "rigs", "Referee.rbxmx")))
        jobs.append(("FX", RG.FX(), os.path.join(ASSETS, "rigs", "FX.rbxmx")))

    rojo = rojo_bin()
    with tempfile.TemporaryDirectory() as tmp:
        for name, tree, out in jobs:
            js, unknown = serialize(tree)
            js = js.replace('"name":%s,' % ('"' + str(tree.Name) + '"'), "", 1)  # имя задаёт файл/проект
            if len(unknown):
                print("  ! skipped unknown property types:", ", ".join(unknown.values()))
            mj = os.path.join(tmp, name + ".model.json")
            with open(mj, "w", encoding="utf-8") as f:
                f.write(js)
            proj = os.path.join(tmp, name + ".project.json")
            with open(proj, "w", encoding="utf-8") as f:
                f.write('{"name": "%s", "tree": {"$path": "%s"}}' % (name, name + ".model.json"))
            os.makedirs(os.path.dirname(out), exist_ok=True)
            subprocess.run([rojo, "build", proj, "-o", out], check=True, stdout=subprocess.DEVNULL)
            clean_rbxmx(out)
            count = js.count('"className"')
            print(f"{os.path.relpath(out, ROOT)}: {count} instances, {os.path.getsize(out) // 1024} KB")


if __name__ == "__main__":
    main()
