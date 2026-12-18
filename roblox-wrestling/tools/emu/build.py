#!/usr/bin/env python3
"""Сборка веб-эмулятора: код игры + моки в game.json, плюс страница и библиотеки.

    cd <любая папка> && npm i wasmoon@1.16.0 three@0.160.0
    python3 tools/emu/build.py <папка-вывода> <путь к node_modules>

Вывод — статичная папка (index.html, game.json, wasmoon.js, glue.wasm, three.module.min.js),
открывается любым HTTP-сервером: python3 -m http.server в папке вывода.
"""
import json, os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def main():
    out, nm = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    files = {}
    for d in ["src/shared", "src/server", "src/client"]:
        for f in os.listdir(os.path.join(ROOT, d)):
            if f.endswith(".lua"):
                files[f"/g/{d}/{f}"] = open(os.path.join(ROOT, d, f), encoding="utf-8").read()
    for f in ["shim", "mock", "mock_assets"]:
        files[f"/g/tools/lua/{f}.lua"] = open(os.path.join(ROOT, "tools/lua", f + ".lua"), encoding="utf-8").read()
    for f in ["worldgen", "riggen"]:
        files[f"/g/tools/bake/{f}.lua"] = open(os.path.join(ROOT, "tools/bake", f + ".lua"), encoding="utf-8").read()
    files["/g/emu.lua"] = open(os.path.join(HERE, "emu.lua"), encoding="utf-8").read()
    shared = sorted(f[:-4] for f in os.listdir(os.path.join(ROOT, "src/shared")) if f.endswith(".lua"))
    server = sorted(f[:-4] for f in os.listdir(os.path.join(ROOT, "src/server")) if f.endswith(".lua") and not f.endswith(".server.lua"))
    json.dump({"files": files, "shared": shared, "server": server}, open(os.path.join(out, "game.json"), "w"))
    shutil.copy(os.path.join(HERE, "index.html"), out)
    shutil.copy(os.path.join(nm, "wasmoon/dist/index.js"), os.path.join(out, "wasmoon.js"))
    shutil.copy(os.path.join(nm, "wasmoon/dist/glue.wasm"), out)
    shutil.copy(os.path.join(nm, "three/build/three.module.min.js"), out)
    print("emulator ->", out, len(files), "lua files")


if __name__ == "__main__":
    main()
