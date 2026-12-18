#!/usr/bin/env python3
"""Офлайн-проверки без Studio: логика сервера и клиента в моке Roblox API (Lua 5.4 через lupa).

    pip install lupa
    python3 tools/test.py            # все наборы
    python3 tools/test.py mp client  # выбранные

Наборы:
  syntax  — все .lua в src/ и tools/ компилируются
  server  — бот против бота, 300 с на уровнях 1 и 3 (тейкдауны, ползунок, без ошибок)
  tut     — скриптовый игрок проходит все 10 шагов обучения
  mp      — мультиплеер: лобби, площадки, очередь, рейтинговый матч, реванш, выход, бот, обучение,
            вызов, зритель, отключение, доски, сохранение профиля (на запечённом мире)
  client  — клиент 60 с: позы через Motor6D совпадают с решателем, судья, камера, HUD;
            плюс прогон со своими анимациями в слотах
  menu    — меню лобби: все события и нажатие каждой кнопки, свет локаций
  push    — WASD: удержание направлением, ширина зоны, причины, проход «с угла»
  stamina — «жмёт всё подряд» 40 с: когда выдыхается и как быстро восстанавливается
  walk    — лобби: шаг, бег, повороты, прыжок — ступни не скользят, IK дотягивается, LOD
Не заменяет проверку в Studio: физика, рендер и сеть здесь упрощены.
"""
import glob
import os
import sys

import lupa.lua54 as lupa

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(os.path.dirname(HERE), "src")


def runtime(mocks, script, **globs):
    lua = lupa.LuaRuntime()
    g = lua.globals()
    g.SRC_DIR, g.TOOLS_DIR = SRC, HERE
    for k, v in globs.items():
        g[k] = v
    shared = sorted(f[:-4] for f in os.listdir(os.path.join(SRC, "shared")) if f.endswith(".lua"))
    server = sorted(f[:-4] for f in os.listdir(os.path.join(SRC, "server")) if f.endswith(".lua") and not f.endswith(".server.lua"))
    g.SHARED_LIST, g.SERVER_LIST = lua.table(*shared), lua.table(*server)
    for m in ["shim", "mock", "mock_assets"] + mocks:
        lua.execute(open(os.path.join(HERE, "lua", m + ".lua"), encoding="utf-8").read())
    lua.execute(open(os.path.join(HERE, "test", script + ".lua"), encoding="utf-8").read())
    return g


def syntax():
    lua = lupa.LuaRuntime()
    check = lua.eval('function(p) local f, e = loadfile(p, "t"); return e end')
    bad = 0
    files = glob.glob(os.path.join(SRC, "**", "*.lua"), recursive=True) + glob.glob(os.path.join(HERE, "**", "*.lua"), recursive=True)
    for p in files:
        e = check(p)
        if e:
            print("  ", e)
            bad += 1
    print(f"syntax: {len(files)} files, {bad} errors")
    return bad


def main():
    suites = sys.argv[1:] or ["syntax", "server", "tut", "mp", "client", "menu", "push", "stamina", "walk"]
    errors = 0
    for s in suites:
        print(f"== {s}")
        if s == "syntax":
            errors += syntax()
        elif s == "server":
            for lvl in (1, 3):
                g = runtime([], "simserver", LEVEL=lvl, SIM_SECONDS=300, SEED=lvl)
                errors += int(g.ERRORS or 0)
        elif s == "tut":
            g = runtime([], "simtut", WITH_PLAYER=True, SEED=2, SIM_SECONDS=60)
            errors += int(g.ERRORS or 0)
        elif s == "mp":
            g = runtime(["mock_mp"], "simmp", SEED=3)
            errors += int(g.ERRORS or 0)
        elif s == "client":
            g = runtime([], "simclient", SEED=3, SIM_SECONDS=60)
            errors += int(g.ERRORS or 0)
            g = runtime([], "simclient", SEED=3, SIM_SECONDS=60, SLOTTEST=1)
            errors += int(g.ERRORS or 0)
            g = runtime([], "simclient_tut")
        elif s == "push":
            g = runtime([], "simpush", SEED=3)
            errors += int(g.ERRORS or 0)
        elif s == "stamina":
            for seed in (4, 5, 6):
                runtime([], "simstamina", SEED=seed)
        elif s == "walk":
            g = runtime([], "simwalk", SEED=1, SIM_SECONDS=20, SNAPFILE=os.environ.get("WALK_SNAP"))
            errors += int(g.ERRORS or 0)
        elif s == "menu":
            g = runtime(["mock_mp"], "simmenu")
            errors += int(g.ERRORS or 0)
    print("TOTAL ERRORS:", errors)
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
