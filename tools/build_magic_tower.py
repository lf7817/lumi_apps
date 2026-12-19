#!/usr/bin/env python3

from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "tools" / "magic-tower" / "main.source.lua"
OUTPUT = ROOT / "apps" / "magic-tower" / "main.lua"

KEYWORDS = {
    "and", "break", "do", "else", "elseif", "end", "false", "for",
    "function", "goto", "if", "in", "local", "nil", "not", "or",
    "repeat", "return", "then", "true", "until", "while",
}


def tokenize(source):
    tokens = []
    index = 0
    size = len(source)
    while index < size:
        char = source[index]
        if char in " \t\r\n":
            index += 1
            continue
        if source.startswith("--", index):
            match = re.match(r"--\[(=*)\[", source[index:])
            if match:
                end = "]" + match.group(1) + "]"
                position = source.find(end, index + len(match.group(0)))
                index = size if position < 0 else position + len(end)
            else:
                position = source.find("\n", index)
                index = size if position < 0 else position + 1
            continue
        if char in "\"'":
            quote = char
            cursor = index + 1
            while cursor < size:
                if source[cursor] == "\\":
                    cursor += 2
                    continue
                if source[cursor] == quote:
                    cursor += 1
                    break
                cursor += 1
            tokens.append(("string", source[index:cursor]))
            index = cursor
            continue
        if char == "[":
            match = re.match(r"\[(=*)\[", source[index:])
            if match:
                end = "]" + match.group(1) + "]"
                position = source.find(end, index + len(match.group(0)))
                position = size if position < 0 else position + len(end)
                tokens.append(("string", source[index:position]))
                index = position
                continue
        if char.isalpha() or char == "_":
            match = re.match(r"[A-Za-z_][A-Za-z0-9_]*", source[index:])
            word = match.group(0)
            tokens.append(
                ("keyword" if word in KEYWORDS else "name", word)
            )
            index += len(word)
            continue
        if char.isdigit() or (
            char == "." and index + 1 < size and source[index + 1].isdigit()
        ):
            match = re.match(
                r"0[xX][0-9a-fA-F]+|"
                r"\d+(?:\.\d*)?(?:[eE][+-]?\d+)?|"
                r"\.\d+(?:[eE][+-]?\d+)?",
                source[index:],
            )
            tokens.append(("number", match.group(0)))
            index += len(match.group(0))
            continue
        for operator in (
            "...", "..", "==", "~=", "<=", ">=", "//", "<<", ">>", "::"
        ):
            if source.startswith(operator, index):
                tokens.append(("symbol", operator))
                index += len(operator)
                break
        else:
            tokens.append(("symbol", char))
            index += 1
    return tokens


class Scope:
    def __init__(self, start):
        self.names = {}
        self.declarations = []
        self.start = start
        self.end = None


def analyze(tokens):
    scopes = [Scope(0)]
    declaration_count = 0
    resolution = [None] * len(tokens)
    declaration_names = {}
    globals_seen = set()
    declaration_scope = {}

    def declare(name, token_index):
        nonlocal declaration_count
        declaration_count += 1
        scopes[-1].names[name] = declaration_count
        scopes[-1].declarations.append(declaration_count)
        declaration_names[declaration_count] = name
        declaration_scope[declaration_count] = scopes[-1]
        resolution[token_index] = ("decl", declaration_count)

    def pop_scope():
        if len(scopes) > 1:
            scopes.pop().end = index

    def lookup(name):
        for scope in reversed(scopes):
            if name in scope.names:
                return scope.names[name]
        return None

    def is_name(position):
        return 0 <= position < len(tokens) and tokens[position][0] == "name"

    delimiters = []
    pending_for = None
    index = 0
    while index < len(tokens):
        kind, value = tokens[index]
        if kind == "symbol":
            if value in "{([":
                delimiters.append(value)
            elif value in "})]":
                if delimiters:
                    delimiters.pop()
            index += 1
            continue
        if kind != "keyword":
            if kind == "name":
                previous = tokens[index - 1][1] if index > 0 else None
                following = tokens[index + 1][1] if index + 1 < len(tokens) else None
                at_table_level = delimiters and delimiters[-1] == "{"
                if previous in (".", ":"):
                    index += 1
                    continue
                if (
                    at_table_level
                    and following == "="
                    and previous in ("{", ",", ";")
                ):
                    index += 1
                    continue
                declaration = lookup(value)
                if declaration is None:
                    globals_seen.add(value)
                else:
                    resolution[index] = ("ref", declaration)
            index += 1
            continue

        if value == "local":
            if is_name(index + 1) and tokens[index + 1][1] == "function":
                if is_name(index + 2):
                    declare(tokens[index + 2][1], index + 2)
                    index += 1
                else:
                    index += 2
                continue
            cursor = index + 1
            while cursor < len(tokens) and tokens[cursor][0] == "name":
                declare(tokens[cursor][1], cursor)
                cursor += 1
                if cursor < len(tokens) and tokens[cursor][1] == "<":
                    while cursor < len(tokens) and tokens[cursor][1] != ">":
                        cursor += 1
                    cursor += 1
                if cursor < len(tokens) and tokens[cursor][1] == ",":
                    cursor += 1
                    continue
                break
            index = cursor
            continue

        if value == "function":
            cursor = index + 1
            while cursor < len(tokens) and tokens[cursor][1] != "(":
                cursor += 1
            scopes.append(Scope(index))
            cursor += 1
            expect_name = True
            while cursor < len(tokens) and tokens[cursor][1] != ")":
                if tokens[cursor][0] == "name" and expect_name:
                    declare(tokens[cursor][1], cursor)
                    expect_name = False
                elif tokens[cursor][1] == ",":
                    expect_name = True
                cursor += 1
            index = cursor + 1
            continue

        if value == "for":
            pending_for = []
            cursor = index + 1
            while cursor < len(tokens) and tokens[cursor][1] not in ("=", "in"):
                if tokens[cursor][0] == "name":
                    declaration_count += 1
                    pending_for.append(
                        (cursor, tokens[cursor][1], declaration_count)
                    )
                cursor += 1
            index = cursor
            continue

        if value == "do":
            scopes.append(Scope(index))
            if pending_for:
                for position, name, declaration in pending_for:
                    scopes[-1].names[name] = declaration
                    scopes[-1].declarations.append(declaration)
                    declaration_names[declaration] = name
                    declaration_scope[declaration] = scopes[-1]
                    resolution[position] = ("decl", declaration)
                pending_for = None
            index += 1
            continue

        if value in ("then", "else"):
            if value == "else":
                pop_scope()
            scopes.append(Scope(index))
            index += 1
            continue

        if value == "elseif":
            pop_scope()
            index += 1
            continue

        if value == "end":
            pop_scope()
            index += 1
            continue

        index += 1

    forbidden = globals_seen | KEYWORDS
    pool = short_name_pool(forbidden)
    order = sorted(
        declaration_names,
        key=lambda declaration: (
            declaration_scope[declaration].start,
            declaration,
        ),
    )
    active = []
    short_names = {}
    for declaration in order:
        start = declaration_scope[declaration].start
        active = [
            (pool_index, end)
            for pool_index, end in active
            if end > start
        ]
        used = {pool_index for pool_index, _ in active}
        chosen = None
        for pool_index in range(len(pool)):
            if pool_index not in used:
                chosen = pool_index
                break
        if chosen is None:
            raise RuntimeError("not enough short local names")
        end = declaration_scope[declaration].end
        if end is None:
            end = len(tokens) + 1
        active.append((chosen, end))
        short_names[declaration] = pool[chosen]
    return resolution, declaration_names, short_names


def short_name_pool(forbidden):
    letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    digits = "0123456789"
    names = list(letters)
    names.extend(letter + digit for letter in letters for digit in digits)
    names.extend(
        letter + first + second
        for letter in letters
        for first in digits
        for second in digits
    )
    return [
        name for name in names
        if name not in forbidden and name not in KEYWORDS
    ]


def render(tokens, resolution, short_names):
    parts = []
    for index, (kind, value) in enumerate(tokens):
        if kind == "name" and resolution[index]:
            _, declaration = resolution[index]
            value = short_names[declaration]
        if parts:
            previous = parts[-1]
            need_space = False
            if (
                (previous[-1].isalnum() or previous[-1] == "_")
                and (value[0].isalnum() or value[0] == "_")
            ):
                need_space = True
            if previous[-1].isdigit() and value[0] == ".":
                need_space = True
            if previous[-1] == "-" and value[0] == "-":
                need_space = True
            if (
                previous[-1] in "+-*/%^#<>=~"
                and value[0] in "+-*/%^#<>=~"
                and (previous[-1] + value[0]) in (
                    "--", "..", "==", "~=", "<=", ">=", "//", "<<", ">>"
                )
            ):
                need_space = True
            if need_space:
                parts.append(" ")
        parts.append(value)
    return "".join(parts)


def main():
    if not SOURCE.exists():
        print(f"缺少源文件：{SOURCE}", file=sys.stderr)
        return 1
    source = SOURCE.read_text(encoding="utf-8")
    tokens = tokenize(source)
    resolution, declaration_names, short_names = analyze(tokens)
    output = render(tokens, resolution, short_names)
    OUTPUT.write_text(output, encoding="utf-8")
    print(
        f"生成 {OUTPUT.relative_to(ROOT)}："
        f"{len(source.encode('utf-8'))} -> {len(output.encode('utf-8'))} 字节，"
        f"{len(declaration_names)} 个局部变量"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
