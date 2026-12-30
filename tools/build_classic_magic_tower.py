#!/usr/bin/env python3

from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"
sys.path.insert(0, str(TOOLS))

from lua_minify import analyze, render, tokenize


SOURCE = ROOT / "tools" / "magic-tower-classic" / "main.source.lua"
DATA_SOURCE = ROOT / "tools" / "magic-tower-classic" / "data.source.lua"
OUTPUT = ROOT / "apps" / "magic-tower-classic" / "src" / "main.lua"
DATA_OUTPUT = ROOT / "apps" / "magic-tower-classic" / "src" / "lib" / "tower_data.lua"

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


def compile_source(source):
    tokens = tokenize(source)
    resolution, declaration_names, short_names = analyze(tokens)
    output = render(tokens, resolution, short_names)
    return output, len(declaration_names)


def main():
    for path in (SOURCE, DATA_SOURCE):
        if not path.exists():
            print(f"缺少源文件：{path}", file=sys.stderr)
            return 1

    source = optimize_source(SOURCE.read_text(encoding="utf-8"))
    output, declarations = compile_source(source)
    data_source = DATA_SOURCE.read_text(encoding="utf-8")
    data_output, data_declarations = compile_source(data_source)

    for path, content in ((OUTPUT, output), (DATA_OUTPUT, data_output)):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    print(
        f"生成 {OUTPUT.relative_to(ROOT)}："
        f"{len(source.encode('utf-8'))} -> {len(output.encode('utf-8'))} 字节，"
        f"{declarations} 个局部变量"
    )
    print(
        f"生成 {DATA_OUTPUT.relative_to(ROOT)}："
        f"{len(data_source.encode('utf-8'))} -> {len(data_output.encode('utf-8'))} 字节，"
        f"{data_declarations} 个局部变量"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
