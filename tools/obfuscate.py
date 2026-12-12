#!/usr/bin/env python3
"""Шифрует leet_gui.lua в leet_obf.lua.

leet_obf.lua содержит зашифрованные байты и маленький расшифровщик.
Запуск: python3 tools/obfuscate.py [исходник] [выход]
"""

import sys

KEY = [0x5A, 0x13, 0xC7, 0x91, 0x2F, 0x6B, 0xD3, 0x08,
       0x77, 0xA4, 0x3C, 0xE1, 0x55, 0x9E, 0x4A, 0xB2]

BLOCK = 60  # байт в строке


def encrypt(data: bytes) -> bytes:
    return bytes((b + KEY[i % len(KEY)] + (i * 7)) % 256 for i, b in enumerate(data))


def decrypt(data: bytes) -> bytes:
    return bytes((b - KEY[i % len(KEY)] - (i * 7)) % 256 for i, b in enumerate(data))


def lua_escape(data: bytes) -> str:
    return "".join("\\%03d" % b for b in data)


def build(src_path: str, out_path: str) -> None:
    src = open(src_path, "rb").read()
    enc = encrypt(src)
    assert decrypt(enc) == src, "round-trip failed"

    esc = lua_escape(enc)
    step = BLOCK * 4
    chunks = [esc[i:i + step] for i in range(0, len(esc), step)]

    lines = [
        "-- SpermaHub: зашифрованный файл. Не редактировать вручную.",
        "-- Пересобрать: python3 tools/obfuscate.py leet_gui.lua leet_obf.lua",
        "local P = {",
    ]
    for c in chunks:
        lines.append('    "%s",' % c)
    lines.append("}")
    lines.append("local K = {%s}" % ",".join(str(b) for b in KEY))
    lines.append("local d = table.concat(P)")
    lines.append("local t = {}")
    lines.append("for i = 1, #d do")
    lines.append("    local v = string.byte(d, i)")
    lines.append("    local k = (K[(i - 1) % #K + 1] + ((i - 1) * 7) % 256) % 256")
    lines.append("    t[i] = string.char((v - k) % 256)")
    lines.append("end")
    lines.append("local f = loadstring(table.concat(t))")
    lines.append('if not f then error("SpermaHub: не удалось распаковать скрипт") end')
    lines.append("f()")
    lines.append("")

    open(out_path, "w", encoding="utf-8").write("\n".join(lines))
    print("ok: %s -> %s (%d байт, %d строк)" % (src_path, out_path, len(enc), len(chunks)))


if __name__ == "__main__":
    src = sys.argv[1] if len(sys.argv) > 1 else "leet_gui.lua"
    out = sys.argv[2] if len(sys.argv) > 2 else "leet_obf.lua"
    build(src, out)
