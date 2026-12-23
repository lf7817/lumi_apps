#!/usr/bin/env python3

from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"
sys.path.insert(0, str(TOOLS))

from lua_minify import analyze, render, tokenize


SOURCE = ROOT / "tools" / "magic-tower-classic" / "main.source.lua"
OUTPUT = ROOT / "apps" / "magic-tower-classic" / "payload" / "main.lua"

COLOR_NAMES = ("PAPER", "SURFACE", "RULE", "LINE", "MUTED", "INK")
GFX_FUNCTIONS = ("fill", "rrect", "ring", "line", "circle", "text")


def optimize_source(source):
    header = (
        "local PAPER,SURFACE,RULE,LINE,MUTED,INK="
        "gfx.G.PAPER,gfx.G.SURFACE,gfx.G.RULE,"
        "gfx.G.LINE,gfx.G.MUTED,gfx.G.INK\n"
        "local fill,rrect,ring,line,circle,text="
        "gfx.fill,gfx.rrect,gfx.ring,gfx.line,gfx.circle,gfx.text\n"
    )
    for name in COLOR_NAMES:
        source = re.sub(rf"\bG\.{name}\b", name, source)
    for name in GFX_FUNCTIONS:
        source = re.sub(rf"\bgfx\.{name}\b", name, source)
    return header + source


def main():
    if not SOURCE.exists():
        print(f"缺少源文件：{SOURCE}", file=sys.stderr)
        return 1
    source = optimize_source(SOURCE.read_text(encoding="utf-8"))
    tokens = tokenize(source)
    resolution, declaration_names, short_names = analyze(tokens)
    output = render(tokens, resolution, short_names)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(output, encoding="utf-8")
    print(
        f"生成 {OUTPUT.relative_to(ROOT)}："
        f"{len(source.encode('utf-8'))} -> {len(output.encode('utf-8'))} 字节，"
        f"{len(declaration_names)} 个局部变量"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
