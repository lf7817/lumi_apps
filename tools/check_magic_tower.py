#!/usr/bin/env python3

from collections import deque
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parent.parent
APP_MAIN_FILE = ROOT / "apps" / "magic-tower" / "main.lua"
SOURCE_FILE = ROOT / "tools" / "magic-tower" / "main.source.lua"
MAIN_FILE = SOURCE_FILE if SOURCE_FILE.exists() else APP_MAIN_FILE
GRID = 11
FLOOR_COUNT = 70
MIRROR_FLOOR_COUNT = 100
SUNDIAL_FLOOR_COUNT = 80
OATH_FLOOR_COUNT = 80
LZ_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
LZ_VALUE = {character: index for index, character in enumerate(LZ_ALPHABET)}

ENEMIES = {
    "1": ("苔团", 20, 8, 0, 5),
    "2": ("盲眼蝠", 36, 12, 2, 8),
    "3": ("砂岩俑", 55, 16, 4, 12),
    "4": ("骨笛手", 85, 22, 7, 18),
    "5": ("铁甲虫", 120, 28, 10, 26),
    "6": ("灰袍术士", 170, 36, 14, 36),
    "7": ("熔角兽", 230, 46, 18, 50),
    "8": ("霜骸骑士", 310, 58, 24, 70),
    "9": ("镜影侍从", 420, 72, 32, 100),
    "0": ("塔心守卫", 650, 90, 40, 200),
    "A": ("锁链魔犬", 760, 100, 32, 38),
    "C": ("铜甲卫", 850, 126, 52, 48),
    "D": ("刻印法师", 950, 155, 72, 56),
    "E": ("熔炉巨像", 1050, 188, 94, 66),
    "F": ("无面骑士", 1160, 222, 116, 78),
    "H": ("旧王祭司", 1280, 258, 140, 92),
    "J": ("赤铜龙兽", 1400, 296, 164, 108),
    "K": ("断桥魔像", 1530, 336, 190, 126),
    "L": ("塔冠剑卫", 1660, 378, 216, 146),
    "M": ("锁狱典狱长", 1800, 422, 244, 168),
    "N": ("万象锁灵", 1950, 468, 274, 192),
    "Z": ("万锁之王", 1900, 560, 330, 1200),
    "X": ("镜潮守卫", 650, 95, 36, 250),
    "P": ("潮镜守卫", 2200, 560, 350, 140),
    "U": ("深渊镜灵", 2350, 615, 390, 170),
    "V": ("潮汐巨像", 2500, 660, 425, 200),
    "O": ("镜海祭司", 2650, 700, 460, 230),
    "Q": ("潮汐主宰", 5200, 900, 560, 3000),
    "z": ("机枢领主", 760, 115, 34, 260),
    "w": ("千齿机王", 1900, 540, 330, 1400),
    "v": ("晷火守卫", 900, 155, 52, 260),
    "s": ("烬甲卫", 2100, 505, 295, 160),
    "t": ("日晷祭司", 2250, 545, 330, 180),
    "u": ("熔光巨像", 2420, 590, 365, 205),
    "o": ("永昼戍卫", 2600, 635, 400, 235),
    "x": ("永昼之王", 4200, 760, 470, 3000),
    "l": ("双誓守卫", 1500, 175, 60, 340),
    "&": ("誓约骑士", 2400, 610, 330, 180),
    "!": ("圣誓祭司", 2600, 660, 370, 200),
    "+": ("双誓巨像", 2900, 720, 410, 230),
    "m": ("永誓之王", 5000, 820, 480, 3200),
}

ECONOMY = (
    {
        "max_floor": 12,
        "atk_cost": 24, "def_cost": 24,
        "hp_cost": 18, "hp_gain": 300,
        "small_gold": 20, "large_gold": 50,
    },
    {
        "max_floor": 24,
        "atk_cost": 80, "def_cost": 80,
        "hp_cost": 64, "hp_gain": 500,
        "small_gold": 45, "large_gold": 85,
    },
    {
        "max_floor": 36,
        "atk_cost": 96, "def_cost": 96,
        "hp_cost": 76, "hp_gain": 700,
        "small_gold": 70, "large_gold": 130,
    },
    {
        "max_floor": 48,
        "atk_cost": 128, "def_cost": 128,
        "hp_cost": 100, "hp_gain": 900,
        "small_gold": 95, "large_gold": 175,
    },
    {
        "max_floor": 60,
        "atk_cost": 160, "def_cost": 160,
        "hp_cost": 125, "hp_gain": 1200,
        "small_gold": 125, "large_gold": 230,
    },
    {
        "max_floor": 70,
        "atk_cost": 200, "def_cost": 200,
        "hp_cost": 156, "hp_gain": 1500,
        "small_gold": 155, "large_gold": 285,
    },
    {
        "max_floor": 84,
        "atk_cost": 244, "def_cost": 244,
        "hp_cost": 190, "hp_gain": 1800,
        "small_gold": 190, "large_gold": 350,
    },
    {
        "max_floor": 100,
        "atk_cost": 296, "def_cost": 296,
        "hp_cost": 232, "hp_gain": 2200,
        "small_gold": 230, "large_gold": 430,
    },
)

DIRECTIONS = (
    (-1, 0, "up"),
    (1, 0, "down"),
    (0, -1, "left"),
    (0, 1, "right"),
)

ALLOWED_SYMBOLS = set(
    "#@.<>YBRybrahdgGS0123456789ACDEFHJKLMNOPQUVXZ_WIT~cqpkzwvefstuoxijln&!+m"
)


def economy_for_floor(floor):
    for tier in ECONOMY:
        if floor <= tier["max_floor"]:
            return tier
    return ECONOMY[-1]


def sundial_breaker_cost(floor):
    return 2 + (max(1, floor) - 1) // 3


def lz_decode(blob):
    out = []
    index = 0
    size = len(blob)
    while index < size:
        character = blob[index]
        if character == "^":
            offset = (
                (LZ_VALUE[blob[index + 1]] << 6)
                | LZ_VALUE[blob[index + 2]]
            )
            length = LZ_VALUE[blob[index + 3]] + 6
            for _ in range(length):
                out.append(out[-offset])
            index += 4
        else:
            out.append(character)
            index += 1
    return "".join(out)


def load_tower_levels(tower_id, floor_count):
    source = MAIN_FILE.read_text(encoding="utf-8")
    pattern = (
        r"TOWERS\." + re.escape(tower_id)
        + r"\.map_blob\s*=\s*\"([^\"]*)\""
    )
    match = re.search(pattern, source)
    if not match:
        raise ValueError(f"未找到 {tower_id} 地图数据块")
    blob = match.group(1).replace('\\"', '"').replace("\\\\", "\\")
    packed = lz_decode(blob)
    expected = floor_count * 121
    if len(packed) != expected:
        raise ValueError(
            f"{tower_id} 地图解压长度应为 {expected}，"
            f"实际为 {len(packed)}"
        )
    return [
        [
            packed[offset + row * GRID: offset + (row + 1) * GRID]
            for row in range(GRID)
        ]
        for offset in range(0, expected, 121)
    ]


def load_levels():
    return load_tower_levels("copper", FLOOR_COUNT)


def load_mirror_levels():
    return load_tower_levels("mirror", MIRROR_FLOOR_COUNT)


def load_gear_levels():
    return load_tower_levels("gear", 70)


def load_sundial_levels():
    return load_tower_levels("sundial", SUNDIAL_FLOOR_COUNT)


def load_oath_levels():
    return load_tower_levels("oath", OATH_FLOOR_COUNT)


def validate_map(level_index, rows, first_entry="@"):
    errors = []
    if len(rows) != GRID:
        return [f"地图应为 11 行，实际为 {len(rows)} 行"]
    for row_index, row in enumerate(rows, 1):
        if len(row) != GRID:
            errors.append(f"第 {row_index} 行宽度为 {len(row)}")
        invalid = sorted(set(row) - ALLOWED_SYMBOLS)
        if invalid:
            errors.append(f"第 {row_index} 行含未知符号 {invalid}")
    if errors:
        return errors

    entries = []
    exits = []
    for row_index, row in enumerate(rows):
        for column_index, symbol in enumerate(row):
            if symbol in "@<":
                entries.append((row_index, column_index, symbol))
            elif symbol == ">":
                exits.append((row_index, column_index))
    expected_entry = first_entry if level_index == 1 else "<"
    if len(entries) != 1 or entries[0][2] != expected_entry:
        errors.append(f"入口应恰好有一个 {expected_entry}")
    if len(exits) != 1:
        errors.append("出口应恰好有一个 >")
    if errors:
        return errors

    start = entries[0][:2]
    seen = {start}
    queue = deque([start])
    while queue:
        row, column = queue.popleft()
        for row_delta, column_delta, _ in DIRECTIONS:
            next_row = row + row_delta
            next_column = column + column_delta
            position = (next_row, next_column)
            if position in seen:
                continue
            if not (0 <= next_row < GRID and 0 <= next_column < GRID):
                continue
            if rows[next_row][next_column] == "#":
                continue
            seen.add(position)
            queue.append(position)

    for row_index, row in enumerate(rows):
        for column_index, symbol in enumerate(row):
            if symbol != "#" and (row_index, column_index) not in seen:
                errors.append(
                    f"({row_index + 1},{column_index + 1}) 的 {symbol} 不可达"
                )
    return errors


def battle_loss(hero, enemy):
    _, enemy_hp, enemy_atk, enemy_def, _ = enemy
    hero_damage = max(1, hero["atk"] - enemy_def)
    hits = max(1, (enemy_hp + hero_damage - 1) // hero_damage)
    return max(0, enemy_atk - hero["def"]) * max(0, hits - 1)


class Floor:
    def __init__(self, rows):
        self.cells = [list(row) for row in rows]
        self.position = None
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == "@":
                    self.position = (row, column)
                    self.cells[row][column] = "."
                elif self.cells[row][column] == "<":
                    self.position = (row, column)

    def inside(self, row, column):
        return 0 <= row < GRID and 0 <= column < GRID

    def open_cell(self, row, column, hero):
        symbol = self.cells[row][column]
        if symbol == "#" or symbol in "<>":
            return False
        if symbol in ENEMIES:
            return battle_loss(hero, ENEMIES[symbol]) < hero["hp"]
        if symbol in "YBR":
            return hero["keys"][symbol.lower()] > 0
        return True

    def path(self, target, hero, allow_exit=False):
        queue = deque([self.position])
        previous = {self.position: None}
        while queue:
            position = queue.popleft()
            if position == target:
                break
            row, column = position
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                next_position = (next_row, next_column)
                if not self.inside(next_row, next_column):
                    continue
                if next_position in previous:
                    continue
                if next_position == target:
                    symbol = self.cells[next_row][next_column]
                    if symbol == "#" or (symbol in "<>" and not allow_exit):
                        continue
                    if (
                        symbol in ENEMIES
                        and battle_loss(hero, ENEMIES[symbol]) >= hero["hp"]
                    ):
                        continue
                    if symbol in "YBR" and hero["keys"][symbol.lower()] <= 0:
                        continue
                elif not self.open_cell(next_row, next_column, hero):
                    continue
                previous[next_position] = position
                queue.append(next_position)

        if target not in previous:
            return None
        path = []
        position = target
        while previous[position] is not None:
            path.append(position)
            position = previous[position]
        path.reverse()

        directions = []
        position = self.position
        for next_position in path:
            row_delta = next_position[0] - position[0]
            column_delta = next_position[1] - position[1]
            if row_delta < 0:
                directions.append("up")
            elif row_delta > 0:
                directions.append("down")
            elif column_delta < 0:
                directions.append("left")
            else:
                directions.append("right")
            position = next_position
        return directions, path

    def apply(self, position, hero, floor_index):
        row, column = position
        symbol = self.cells[row][column]
        self.position = position
        opens_shop = False
        economy = economy_for_floor(floor_index)
        if symbol == "y":
            hero["keys"]["y"] += 1
            self.cells[row][column] = "."
        elif symbol == "b":
            hero["keys"]["b"] += 1
            self.cells[row][column] = "."
        elif symbol == "r":
            hero["keys"]["r"] += 1
            self.cells[row][column] = "."
        elif symbol in "YBR":
            hero["keys"][symbol.lower()] -= 1
            self.cells[row][column] = "."
        elif symbol == "a":
            hero["atk"] += 2
            self.cells[row][column] = "."
        elif symbol == "d":
            hero["def"] += 2
            self.cells[row][column] = "."
        elif symbol == "h":
            hero["hp"] += 300
            self.cells[row][column] = "."
        elif symbol == "g":
            hero["gold"] += economy["small_gold"]
            self.cells[row][column] = "."
        elif symbol == "G":
            hero["gold"] += economy["large_gold"]
            self.cells[row][column] = "."
        elif symbol in ENEMIES:
            enemy = ENEMIES[symbol]
            hero["hp"] -= battle_loss(hero, enemy)
            hero["gold"] += enemy[4]
            self.cells[row][column] = "."
        elif symbol == "S":
            opens_shop = True
        return opens_shop

    def reachable_targets(self, hero):
        queue = deque([self.position])
        seen = {self.position}
        targets = []
        while queue:
            row, column = queue.popleft()
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                position = (next_row, next_column)
                if not self.inside(next_row, next_column) or position in seen:
                    continue
                if not self.open_cell(next_row, next_column, hero):
                    continue
                seen.add(position)
                queue.append(position)
                symbol = self.cells[next_row][next_column]
                if symbol not in ".S<>":
                    targets.append((next_row, next_column, symbol))
                elif symbol == "S" and position != self.position:
                    targets.append((next_row, next_column, symbol))
        return targets

    def exit_path(self, hero):
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == ">":
                    return self.path((row, column), hero, allow_exit=True)
        return None

    def final_boss_alive(self):
        return any("Z" in row for row in self.cells)


def shop_plan(hero, floor_index):
    economy = economy_for_floor(floor_index)
    purchases = []
    while hero["gold"] >= economy["atk_cost"]:
        if hero["atk"] <= hero["def"]:
            hero["gold"] -= economy["atk_cost"]
            hero["atk"] += 2
            purchases.append("atk")
        else:
            hero["gold"] -= economy["def_cost"]
            hero["def"] += 2
            purchases.append("def")
    while hero["gold"] >= economy["hp_cost"]:
        hero["gold"] -= economy["hp_cost"]
        hero["hp"] += economy["hp_gain"]
        purchases.append("hp")
    return purchases


def solve(levels):
    hero = {
        "hp": 1200,
        "atk": 10,
        "def": 10,
        "gold": 0,
        "keys": {"y": 0, "b": 0, "r": 0},
    }
    summary = []
    priority = {
        "y": 0, "b": 0, "r": 0,
        "S": 1, "a": 1, "d": 1,
        "h": 2,
        "g": 3, "G": 3,
    }
    for floor_index, rows in enumerate(levels, 1):
        floor = Floor(rows)
        economy = economy_for_floor(floor_index)
        moves = 0
        shops = 0
        purchases = 0
        for _ in range(400):
            targets = floor.reachable_targets(hero)
            useful = [
                target
                for target in targets
                if target[2] in "ybrgGah"
                or target[2] in ENEMIES
                or (
                    target[2] == "S"
                    and hero["gold"] >= economy["hp_cost"]
                )
            ]
            if useful:
                useful.sort(
                    key=lambda target: (
                        priority.get(target[2], 5),
                        battle_loss(hero, ENEMIES[target[2]])
                        if target[2] in ENEMIES
                        else 0,
                        abs(target[0] - floor.position[0])
                        + abs(target[1] - floor.position[1]),
                    )
                )
                path = floor.path(useful[0][:2], hero)
            else:
                doors = [target for target in targets if target[2] in "YBR"]
                if doors:
                    path = floor.path(doors[0][:2], hero)
                else:
                    if floor_index == len(levels) and floor.final_boss_alive():
                        raise ValueError("最终层出口前仍有万锁之王")
                    path = floor.exit_path(hero)
                    if not path:
                        raise ValueError(
                            f"第 {floor_index} 层无法继续：位置 "
                            f"{floor.position}，生命 {hero['hp']}，"
                            f"攻击 {hero['atk']}，防御 {hero['def']}，"
                            f"钥匙 {hero['keys']}"
                        )
                    directions, positions = path
                    moves += len(directions)
                    for position in positions:
                        if floor.apply(position, hero, floor_index):
                            shops += 1
                            purchases += len(
                                shop_plan(hero, floor_index)
                            )
                    break
            if not path:
                raise ValueError(f"第 {floor_index} 层寻路失败")
            directions, positions = path
            moves += len(directions)
            for position in positions:
                if floor.apply(position, hero, floor_index):
                    shops += 1
                    purchases += len(shop_plan(hero, floor_index))
                if hero["hp"] <= 0:
                    raise ValueError(
                        f"第 {floor_index} 层生命耗尽：{hero}"
                    )
        else:
            raise ValueError(f"第 {floor_index} 层求解步数超过上限")
        summary.append((floor_index, moves, shops, purchases, dict(hero)))
    return summary, hero


class TideFloor:
    def __init__(self, rows):
        self.cells = [list(row) for row in rows]
        self.position = None
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == "@":
                    self.position = (row, column)
                    self.cells[row][column] = "."
                elif self.cells[row][column] == "<":
                    self.position = (row, column)

    def inside(self, row, column):
        return 0 <= row < GRID and 0 <= column < GRID

    def passable(self, row, column, hero, tide):
        symbol = self.cells[row][column]
        if symbol in "#<>":
            return False
        if symbol == "~":
            return tide == 1
        if symbol == "_":
            return tide == 0
        if symbol == "I":
            return hero["seals"] > 0
        if symbol in ENEMIES:
            return battle_loss(hero, ENEMIES[symbol]) < hero["hp"]
        if symbol in "YBR":
            return hero["keys"][symbol.lower()] > 0
        return True

    def path(self, target, hero, start_tide, allow_exit=False):
        start = (self.position[0], self.position[1], start_tide)
        queue = deque([start])
        previous = {start: None}
        goal = None
        while queue:
            state = queue.popleft()
            row, column, tide = state
            if (row, column) == target:
                goal = state
                break
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                next_position = (next_row, next_column)
                if not self.inside(next_row, next_column):
                    continue
                symbol = self.cells[next_row][next_column]
                next_tide = tide
                if next_position == target:
                    if symbol == "#" or (
                        symbol in "<>" and not allow_exit
                    ):
                        continue
                    if symbol == "~" and tide != 1:
                        continue
                    if symbol == "_" and tide != 0:
                        continue
                    if symbol == "I" and hero["seals"] <= 0:
                        continue
                    if (
                        symbol in ENEMIES
                        and battle_loss(hero, ENEMIES[symbol]) >= hero["hp"]
                    ):
                        continue
                    if (
                        symbol in "YBR"
                        and hero["keys"][symbol.lower()] <= 0
                    ):
                        continue
                    if symbol == "T":
                        next_tide = 1 - tide
                else:
                    if not self.passable(
                        next_row, next_column, hero, tide
                    ):
                        continue
                    if symbol == "T":
                        next_tide = 1 - tide
                next_state = (next_row, next_column, next_tide)
                if next_state not in previous:
                    previous[next_state] = state
                    queue.append(next_state)
        if goal is None:
            return None
        states = []
        state = goal
        while previous[state] is not None:
            states.append(state)
            state = previous[state]
        states.reverse()
        directions = []
        previous_row, previous_column, _ = start
        for row, column, _ in states:
            row_delta = row - previous_row
            column_delta = column - previous_column
            if row_delta < 0:
                directions.append("up")
            elif row_delta > 0:
                directions.append("down")
            elif column_delta < 0:
                directions.append("left")
            else:
                directions.append("right")
            previous_row, previous_column = row, column
        return (
            directions,
            [(row, column) for row, column, _ in states],
        )

    def apply(self, position, hero, tide, floor_index):
        row, column = position
        symbol = self.cells[row][column]
        self.position = position
        opens_shop = False
        economy = economy_for_floor(floor_index)
        if symbol in "ybr":
            hero["keys"][symbol] += 1
            self.cells[row][column] = "."
        elif symbol in "YBR":
            hero["keys"][symbol.lower()] -= 1
            self.cells[row][column] = "."
        elif symbol == "W":
            hero["seals"] += 1
            self.cells[row][column] = "."
        elif symbol == "I":
            hero["seals"] -= 1
            self.cells[row][column] = "."
        elif symbol == "T":
            tide = 1 - tide
        elif symbol == "a":
            hero["atk"] += 2
            self.cells[row][column] = "."
        elif symbol == "d":
            hero["def"] += 2
            self.cells[row][column] = "."
        elif symbol == "h":
            hero["hp"] += 300
            self.cells[row][column] = "."
        elif symbol == "g":
            hero["gold"] += economy["small_gold"]
            self.cells[row][column] = "."
        elif symbol == "G":
            hero["gold"] += economy["large_gold"]
            self.cells[row][column] = "."
        elif symbol in ENEMIES:
            enemy = ENEMIES[symbol]
            hero["hp"] -= battle_loss(hero, enemy)
            hero["gold"] += enemy[4]
            self.cells[row][column] = "."
        elif symbol == "S":
            opens_shop = True
        return opens_shop, tide

    def targets(self, hero, tide):
        start = (self.position[0], self.position[1], tide)
        queue = deque([start])
        seen = {start}
        targets = {}
        while queue:
            row, column, current_tide = queue.popleft()
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                symbol = self.cells[next_row][next_column]
                if not self.inside(next_row, next_column):
                    continue
                if not self.passable(
                    next_row, next_column, hero, current_tide
                ):
                    continue
                next_tide = (
                    1 - current_tide if symbol == "T" else current_tide
                )
                state = (next_row, next_column, next_tide)
                if state in seen:
                    continue
                seen.add(state)
                queue.append(state)
                if (
                    symbol not in ".<>T"
                    and (next_row, next_column) != self.position
                ):
                    targets[(next_row, next_column)] = (
                        next_row, next_column, symbol
                    )
        return list(targets.values())

    def exit_path(self, hero, tide):
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == ">":
                    return self.path((row, column), hero, tide, True)
        return None

    def boss_alive(self):
        return any("Q" in row for row in self.cells)


def solve_mirror(levels):
    hero = {
        "hp": 1200,
        "atk": 10,
        "def": 10,
        "gold": 0,
        "keys": {"y": 0, "b": 0, "r": 0},
        "seals": 0,
    }
    priority = {
        "W": 0, "y": 0, "b": 0, "r": 0,
        "S": 1, "I": 1, "a": 1, "d": 1,
        "h": 2,
        "g": 3, "G": 3,
    }
    summary = []
    for floor_index, rows in enumerate(levels, 1):
        floor = TideFloor(rows)
        tide = 0
        economy = economy_for_floor(floor_index)
        moves = 0
        shops = 0
        purchases = 0
        for _ in range(400):
            targets = floor.targets(hero, tide)
            useful = [
                target
                for target in targets
                if target[2] in "WIybrgGah"
                or target[2] in ENEMIES
                or (
                    target[2] == "S"
                    and hero["gold"] >= economy["hp_cost"]
                )
            ]
            if useful:
                useful.sort(
                    key=lambda target: (
                        priority.get(target[2], 5),
                        battle_loss(hero, ENEMIES[target[2]])
                        if target[2] in ENEMIES
                        else 0,
                        abs(target[0] - floor.position[0])
                        + abs(target[1] - floor.position[1]),
                    )
                )
                path = floor.path(useful[0][:2], hero, tide)
            else:
                gates = [
                    target
                    for target in targets
                    if target[2] in "IYBR"
                ]
                if gates:
                    path = floor.path(gates[0][:2], hero, tide)
                else:
                    if floor_index == len(levels) and floor.boss_alive():
                        raise ValueError("镜潮塔出口前仍有潮汐主宰")
                    path = floor.exit_path(hero, tide)
                    if not path:
                        raise ValueError(
                            f"镜潮塔第 {floor_index} 层无法继续："
                            f"位置 {floor.position}，潮位 {tide}，"
                            f"英雄 {hero}"
                        )
                    directions, positions = path
                    moves += len(directions)
                    for position in positions:
                        opens_shop, tide = floor.apply(
                            position, hero, tide, floor_index
                        )
                        if opens_shop:
                            shops += 1
                            purchases += len(
                                shop_plan(hero, floor_index)
                            )
                    break
            if not path:
                raise ValueError(
                    f"镜潮塔第 {floor_index} 层寻路失败"
                )
            directions, positions = path
            moves += len(directions)
            for position in positions:
                opens_shop, tide = floor.apply(
                    position, hero, tide, floor_index
                )
                if opens_shop:
                    shops += 1
                    purchases += len(shop_plan(hero, floor_index))
                if hero["hp"] <= 0:
                    raise ValueError(
                        f"镜潮塔第 {floor_index} 层生命耗尽：{hero}"
                    )
        else:
            raise ValueError(
                f"镜潮塔第 {floor_index} 层求解步数超过上限"
            )
        summary.append(
            (floor_index, moves, shops, purchases, tide, dict(hero))
        )
    return summary, hero


class GearFloor:
    def __init__(self, rows):
        self.cells = [list(row) for row in rows]
        self.position = None
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == "@":
                    self.position = (row, column)
                    self.cells[row][column] = "."
                elif self.cells[row][column] == "<":
                    self.position = (row, column)

    def inside(self, row, column):
        return 0 <= row < GRID and 0 <= column < GRID

    def gates_open(self):
        return any("q" in row for row in self.cells)

    def walkable(self, row, column, hero):
        symbol = self.cells[row][column]
        if symbol in "#<>cq":
            return False
        if symbol == "k":
            return self.gates_open()
        if symbol in ENEMIES:
            return battle_loss(hero, ENEMIES[symbol]) < hero["hp"]
        if symbol in "YBR":
            return hero["keys"][symbol.lower()] > 0
        return True

    def path(self, target, hero, allow_exit=False):
        queue = deque([self.position])
        previous = {self.position: None}
        while queue:
            position = queue.popleft()
            if position == target:
                break
            row, column = position
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                next_position = (next_row, next_column)
                if not self.inside(next_row, next_column):
                    continue
                if next_position in previous:
                    continue
                symbol = self.cells[next_row][next_column]
                if next_position == target:
                    if symbol in "#cq" or (
                        symbol in "<>" and not allow_exit
                    ):
                        continue
                    if symbol == "k" and not self.gates_open():
                        continue
                    if (
                        symbol in ENEMIES
                        and battle_loss(hero, ENEMIES[symbol]) >= hero["hp"]
                    ):
                        continue
                    if (
                        symbol in "YBR"
                        and hero["keys"][symbol.lower()] <= 0
                    ):
                        continue
                elif not self.walkable(next_row, next_column, hero):
                    continue
                previous[next_position] = position
                queue.append(next_position)
        if target not in previous:
            return None
        path = []
        position = target
        while previous[position] is not None:
            path.append(position)
            position = previous[position]
        path.reverse()
        directions = []
        position = self.position
        for next_position in path:
            row_delta = next_position[0] - position[0]
            column_delta = next_position[1] - position[1]
            if row_delta < 0:
                directions.append("up")
            elif row_delta > 0:
                directions.append("down")
            elif column_delta < 0:
                directions.append("left")
            else:
                directions.append("right")
            position = next_position
        return directions, path

    def apply(self, position, hero, floor_index):
        row, column = position
        symbol = self.cells[row][column]
        self.position = position
        opens_shop = False
        economy = economy_for_floor(floor_index)
        if symbol in "ybr":
            hero["keys"][symbol] += 1
            self.cells[row][column] = "."
        elif symbol in "YBR":
            hero["keys"][symbol.lower()] -= 1
            self.cells[row][column] = "."
        elif symbol == "a":
            hero["atk"] += 2
            self.cells[row][column] = "."
        elif symbol == "d":
            hero["def"] += 2
            self.cells[row][column] = "."
        elif symbol == "h":
            hero["hp"] += 300
            self.cells[row][column] = "."
        elif symbol == "g":
            hero["gold"] += economy["small_gold"]
            self.cells[row][column] = "."
        elif symbol == "G":
            hero["gold"] += economy["large_gold"]
            self.cells[row][column] = "."
        elif symbol in ENEMIES:
            enemy = ENEMIES[symbol]
            hero["hp"] -= battle_loss(hero, enemy)
            hero["gold"] += enemy[4]
            self.cells[row][column] = "."
        elif symbol == "S":
            opens_shop = True
        return opens_shop

    def targets(self, hero):
        queue = deque([self.position])
        seen = {self.position}
        targets = []
        while queue:
            row, column = queue.popleft()
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                position = (next_row, next_column)
                if not self.inside(next_row, next_column) or position in seen:
                    continue
                if not self.walkable(next_row, next_column, hero):
                    continue
                seen.add(position)
                queue.append(position)
                symbol = self.cells[next_row][next_column]
                if symbol not in ".pS<>cqk":
                    targets.append((next_row, next_column, symbol))
                elif symbol == "S" and position != self.position:
                    targets.append((next_row, next_column, symbol))
        return targets

    def exit_path(self, hero):
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == ">":
                    return self.path((row, column), hero, True)
        return None

    def push_plan(self):
        start_grid = "".join("".join(row) for row in self.cells)
        start = (start_grid, self.position[0] * GRID + self.position[1])
        queue = deque([start])
        previous = {start: None}
        goal = None
        while queue:
            grid_string, position = queue.popleft()
            cells = [
                list(grid_string[index * GRID:(index + 1) * GRID])
                for index in range(GRID)
            ]
            row, column = divmod(position, GRID)
            if any("q" in current_row for current_row in cells):
                goal = (grid_string, position)
                break
            for row_delta, column_delta, direction in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                if not (0 <= next_row < GRID and 0 <= next_column < GRID):
                    continue
                symbol = cells[next_row][next_column]
                if symbol in "cq":
                    destination_row = next_row + row_delta
                    destination_column = next_column + column_delta
                    if not (
                        0 <= destination_row < GRID
                        and 0 <= destination_column < GRID
                    ):
                        continue
                    destination = cells[destination_row][destination_column]
                    if destination not in ".p":
                        continue
                    new_cells = [current_row[:] for current_row in cells]
                    new_cells[next_row][next_column] = (
                        "." if symbol == "c" else "p"
                    )
                    new_cells[destination_row][destination_column] = (
                        "q" if destination == "p" else "c"
                    )
                    next_grid = "".join(
                        "".join(current_row) for current_row in new_cells
                    )
                    next_state = (
                        next_grid,
                        next_row * GRID + next_column,
                    )
                else:
                    if symbol == "#" or symbol in "<>":
                        continue
                    gates_open = any("q" in current_row for current_row in cells)
                    if symbol == "k" and not gates_open:
                        continue
                    next_state = (grid_string, next_row * GRID + next_column)
                if next_state not in previous:
                    previous[next_state] = (grid_string, position, direction)
                    queue.append(next_state)
        if goal is None:
            return None
        moves = []
        state = goal
        while previous[state] is not None:
            previous_grid, previous_position, direction = previous[state]
            moves.append(direction)
            state = (previous_grid, previous_position)
        moves.reverse()
        return moves

    def push(self, direction):
        row_delta, column_delta = 0, 0
        for delta_row, delta_column, name in DIRECTIONS:
            if name == direction:
                row_delta, column_delta = delta_row, delta_column
                break
        row, column = self.position
        next_row = row + row_delta
        next_column = column + column_delta
        symbol = self.cells[next_row][next_column]
        if symbol in "cq":
            destination_row = next_row + row_delta
            destination_column = next_column + column_delta
            destination = self.cells[destination_row][destination_column]
            self.cells[next_row][next_column] = "." if symbol == "c" else "p"
            self.cells[destination_row][destination_column] = (
                "q" if destination == "p" else "c"
            )
        self.position = (next_row, next_column)


def solve_gear(levels):
    hero = {
        "hp": 1200,
        "atk": 10,
        "def": 10,
        "gold": 0,
        "keys": {"y": 0, "b": 0, "r": 0},
    }
    priority = {
        "y": 0, "b": 0, "r": 0,
        "S": 1, "a": 1, "d": 1,
        "h": 2,
        "g": 3, "G": 3,
    }
    summary = []
    for floor_index, rows in enumerate(levels, 1):
        floor = GearFloor(rows)
        economy = economy_for_floor(floor_index)
        moves = 0
        shops = 0
        purchases = 0
        for _ in range(500):
            targets = floor.targets(hero)
            useful = [
                target
                for target in targets
                if target[2] in "ybrgGah"
                or target[2] in ENEMIES
                or (
                    target[2] == "S"
                    and hero["gold"] >= economy["hp_cost"]
                )
            ]
            if useful:
                useful.sort(
                    key=lambda target: (
                        priority.get(target[2], 5),
                        abs(target[0] - floor.position[0])
                        + abs(target[1] - floor.position[1]),
                    )
                )
                path = floor.path(useful[0][:2], hero)
            else:
                doors = [
                    target
                    for target in targets
                    if target[2] in "YBR"
                ]
                if doors:
                    path = floor.path(doors[0][:2], hero)
                else:
                    path = floor.exit_path(hero)
                    if (
                        path
                        and floor_index == len(levels)
                        and any("w" in row for row in floor.cells)
                    ):
                        raise ValueError("机枢堡出口前仍有千齿机王")
                    if path:
                        directions, positions = path
                        moves += len(directions)
                        for position in positions:
                            if floor.apply(position, hero, floor_index):
                                shops += 1
                                purchases += len(
                                    shop_plan(hero, floor_index)
                                )
                        break
                    if not floor.gates_open():
                        push_moves = floor.push_plan()
                        if not push_moves:
                            raise ValueError(
                                f"机枢堡第 {floor_index} 层推箱失败："
                                f"位置 {floor.position}"
                            )
                        for direction in push_moves:
                            floor.push(direction)
                            moves += 1
                        continue
                    raise ValueError(
                        f"机枢堡第 {floor_index} 层无法继续："
                        f"位置 {floor.position}，英雄 {hero}"
                    )
            if not path:
                raise ValueError(f"机枢堡第 {floor_index} 层寻路失败")
            directions, positions = path
            moves += len(directions)
            for position in positions:
                if floor.apply(position, hero, floor_index):
                    shops += 1
                    purchases += len(shop_plan(hero, floor_index))
                if hero["hp"] <= 0:
                    raise ValueError(
                        f"机枢堡第 {floor_index} 层生命耗尽：{hero}"
                    )
        else:
            raise ValueError(
                f"机枢堡第 {floor_index} 层求解步数超过上限"
            )
        summary.append((floor_index, moves, shops, purchases, dict(hero)))
    return summary, hero


class SundialFloor:
    def __init__(self, rows, floor_index):
        self.cells = [list(row) for row in rows]
        self.position = None
        self.floor_index = floor_index
        self.cost = sundial_breaker_cost(floor_index)
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == "@":
                    self.position = (row, column)
                    self.cells[row][column] = "."
                elif self.cells[row][column] == "<":
                    self.position = (row, column)

    def inside(self, row, column):
        return 0 <= row < GRID and 0 <= column < GRID

    def passable(self, row, column, hero):
        symbol = self.cells[row][column]
        if symbol in "#<>":
            return False
        if symbol == "e":
            return hero["ember"] >= self.cost
        if symbol in ENEMIES:
            return battle_loss(hero, ENEMIES[symbol]) < hero["hp"]
        if symbol in "YBR":
            return hero["keys"][symbol.lower()] > 0
        return True

    def path(self, target, hero, allow_exit=False):
        queue = deque([self.position])
        previous = {self.position: None}
        while queue:
            position = queue.popleft()
            if position == target:
                break
            row, column = position
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                next_position = (next_row, next_column)
                if not self.inside(next_row, next_column):
                    continue
                if next_position in previous:
                    continue
                symbol = self.cells[next_row][next_column]
                if next_position == target:
                    if symbol == "#" or (
                        symbol in "<>" and not allow_exit
                    ):
                        continue
                    if symbol == "e" and hero["ember"] < self.cost:
                        continue
                    if (
                        symbol in ENEMIES
                        and battle_loss(hero, ENEMIES[symbol]) >= hero["hp"]
                    ):
                        continue
                    if (
                        symbol in "YBR"
                        and hero["keys"][symbol.lower()] <= 0
                    ):
                        continue
                elif not self.passable(next_row, next_column, hero):
                    continue
                previous[next_position] = position
                queue.append(next_position)
        if target not in previous:
            return None
        path = []
        position = target
        while previous[position] is not None:
            path.append(position)
            position = previous[position]
        path.reverse()
        directions = []
        position = self.position
        for next_position in path:
            row_delta = next_position[0] - position[0]
            column_delta = next_position[1] - position[1]
            if row_delta < 0:
                directions.append("up")
            elif row_delta > 0:
                directions.append("down")
            elif column_delta < 0:
                directions.append("left")
            else:
                directions.append("right")
            position = next_position
        return directions, path

    def apply(self, position, hero, floor_index):
        row, column = position
        symbol = self.cells[row][column]
        self.position = position
        opens_shop = False
        economy = economy_for_floor(floor_index)
        if symbol == "f":
            hero["ember"] += 1
            self.cells[row][column] = "."
        elif symbol == "e":
            hero["ember"] -= self.cost
            self.cells[row][column] = "."
        elif symbol in "ybr":
            hero["keys"][symbol] += 1
            self.cells[row][column] = "."
        elif symbol in "YBR":
            hero["keys"][symbol.lower()] -= 1
            self.cells[row][column] = "."
        elif symbol == "a":
            hero["atk"] += 2
            self.cells[row][column] = "."
        elif symbol == "d":
            hero["def"] += 2
            self.cells[row][column] = "."
        elif symbol == "h":
            hero["hp"] += 300
            self.cells[row][column] = "."
        elif symbol == "g":
            hero["gold"] += economy["small_gold"]
            self.cells[row][column] = "."
        elif symbol == "G":
            hero["gold"] += economy["large_gold"]
            self.cells[row][column] = "."
        elif symbol in ENEMIES:
            enemy = ENEMIES[symbol]
            hero["hp"] -= battle_loss(hero, enemy)
            hero["gold"] += enemy[4]
            hero["ember"] += 1
            self.cells[row][column] = "."
        elif symbol == "S":
            opens_shop = True
        return opens_shop

    def targets(self, hero):
        queue = deque([self.position])
        seen = {self.position}
        targets = []
        while queue:
            row, column = queue.popleft()
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                position = (next_row, next_column)
                if not self.inside(next_row, next_column) or position in seen:
                    continue
                if not self.passable(next_row, next_column, hero):
                    continue
                seen.add(position)
                queue.append(position)
                symbol = self.cells[next_row][next_column]
                if symbol not in ".e<>":
                    targets.append((next_row, next_column, symbol))
        return targets

    def exit_path(self, hero):
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == ">":
                    return self.path((row, column), hero, True)
        return None

    def boss_alive(self):
        return any("v" in row for row in self.cells)


def solve_sundial(levels):
    hero = {
        "hp": 1200,
        "atk": 10,
        "def": 10,
        "gold": 0,
        "keys": {"y": 0, "b": 0, "r": 0},
        "ember": 0,
    }
    priority = {
        "f": 0, "y": 0, "b": 0, "r": 0,
        "e": 1, "S": 1, "a": 1, "d": 1,
        "h": 2,
        "g": 3, "G": 3,
    }
    summary = []
    for floor_index, rows in enumerate(levels, 1):
        floor = SundialFloor(rows, floor_index)
        economy = economy_for_floor(floor_index)
        moves = 0
        shops = 0
        purchases = 0
        for _ in range(300):
            targets = floor.targets(hero)
            useful = [
                target
                for target in targets
                if target[2] in "feybrgGah"
                or target[2] in ENEMIES
                or (
                    target[2] == "S"
                    and hero["gold"] >= economy["hp_cost"]
                )
            ]
            if useful:
                useful.sort(
                    key=lambda target: (
                        priority.get(target[2], 5),
                        abs(target[0] - floor.position[0])
                        + abs(target[1] - floor.position[1]),
                    )
                )
                path = floor.path(useful[0][:2], hero)
            else:
                gates = [
                    target
                    for target in targets
                    if target[2] in "YBR"
                ]
                if gates:
                    path = floor.path(gates[0][:2], hero)
                else:
                    if (
                        floor_index == len(levels)
                        and floor.boss_alive()
                    ):
                        raise ValueError("晷火塔出口前仍有晷火守卫")
                    path = floor.exit_path(hero)
                    if not path:
                        raise ValueError(
                            f"晷火塔第 {floor_index} 层无法继续："
                            f"位置 {floor.position}，晷火 {hero['ember']}，"
                            f"英雄 {hero}"
                        )
                    directions, positions = path
                    moves += len(directions)
                    for position in positions:
                        if floor.apply(position, hero, floor_index):
                            shops += 1
                            purchases += len(
                                shop_plan(hero, floor_index)
                            )
                    break
            if not path:
                raise ValueError(
                    f"晷火塔第 {floor_index} 层寻路失败"
                )
            directions, positions = path
            moves += len(directions)
            for position in positions:
                if floor.apply(position, hero, floor_index):
                    shops += 1
                    purchases += len(shop_plan(hero, floor_index))
                if hero["hp"] <= 0:
                    raise ValueError(
                        f"晷火塔第 {floor_index} 层生命耗尽：{hero}"
                    )
        else:
            raise ValueError(
                f"晷火塔第 {floor_index} 层求解步数超过上限"
            )
        summary.append((floor_index, moves, shops, purchases, dict(hero)))
    return summary, hero


class OathFloor:
    def __init__(self, rows, floor_index, oath_choice="balanced"):
        self.cells = [list(row) for row in rows]
        self.position = None
        self.floor_index = floor_index
        self.oath_choice = oath_choice
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == "@":
                    self.position = (row, column)
                    self.cells[row][column] = "."
                elif self.cells[row][column] == "<":
                    self.position = (row, column)

    def inside(self, row, column):
        return 0 <= row < GRID and 0 <= column < GRID

    def walkable(self, row, column, hero):
        symbol = self.cells[row][column]
        if symbol in "#<>i":
            return False
        if symbol == "j":
            return hero["sword_oaths"] > 0
        if symbol == "n":
            return hero["shield_oaths"] > 0
        if symbol in ENEMIES:
            return battle_loss(hero, ENEMIES[symbol]) < hero["hp"]
        if symbol in "YBR":
            return hero["keys"][symbol.lower()] > 0
        return True

    def path(self, target, hero, allow_exit=False):
        queue = deque([self.position])
        previous = {self.position: None}
        while queue:
            position = queue.popleft()
            if position == target:
                break
            row, column = position
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                next_position = (next_row, next_column)
                if not self.inside(next_row, next_column):
                    continue
                if next_position in previous:
                    continue
                symbol = self.cells[next_row][next_column]
                if next_position == target:
                    if symbol == "#" or (
                        symbol in "<>" and not allow_exit
                    ):
                        continue
                    if symbol == "j" and hero["sword_oaths"] <= 0:
                        continue
                    if symbol == "n" and hero["shield_oaths"] <= 0:
                        continue
                    if (
                        symbol in ENEMIES
                        and battle_loss(hero, ENEMIES[symbol]) >= hero["hp"]
                    ):
                        continue
                    if (
                        symbol in "YBR"
                        and hero["keys"][symbol.lower()] <= 0
                    ):
                        continue
                elif not self.walkable(next_row, next_column, hero):
                    continue
                previous[next_position] = position
                queue.append(next_position)
        if target not in previous:
            return None
        path = []
        position = target
        while previous[position] is not None:
            path.append(position)
            position = previous[position]
        path.reverse()
        directions = []
        position = self.position
        for next_position in path:
            row_delta = next_position[0] - position[0]
            column_delta = next_position[1] - position[1]
            if row_delta < 0:
                directions.append("up")
            elif row_delta > 0:
                directions.append("down")
            elif column_delta < 0:
                directions.append("left")
            else:
                directions.append("right")
            position = next_position
        return directions, path

    def choose_oath(self, hero):
        if self.oath_choice == "sword":
            take_sword = True
        elif self.oath_choice == "shield":
            take_sword = False
        else:
            take_sword = hero["atk"] <= hero["def"]
        if take_sword:
            hero["atk"] += 5
            hero["sword_oaths"] += 1
        else:
            hero["def"] += 5
            hero["shield_oaths"] += 1

    def apply(self, position, hero, floor_index):
        row, column = position
        symbol = self.cells[row][column]
        self.position = position
        opens_shop = False
        economy = economy_for_floor(floor_index)
        if symbol == "i":
            self.choose_oath(hero)
            self.cells[row][column] = "."
        elif symbol in "ybr":
            hero["keys"][symbol] += 1
            self.cells[row][column] = "."
        elif symbol in "YBR":
            hero["keys"][symbol.lower()] -= 1
            self.cells[row][column] = "."
        elif symbol == "a":
            hero["atk"] += 2
            self.cells[row][column] = "."
        elif symbol == "d":
            hero["def"] += 2
            self.cells[row][column] = "."
        elif symbol == "h":
            hero["hp"] += 300
            self.cells[row][column] = "."
        elif symbol == "g":
            hero["gold"] += economy["small_gold"]
            self.cells[row][column] = "."
        elif symbol == "G":
            hero["gold"] += economy["large_gold"]
            self.cells[row][column] = "."
        elif symbol in ENEMIES:
            enemy = ENEMIES[symbol]
            hero["hp"] -= battle_loss(hero, enemy)
            hero["gold"] += enemy[4]
            self.cells[row][column] = "."
        elif symbol == "S":
            opens_shop = True
        return opens_shop

    def targets(self, hero):
        queue = deque([self.position])
        seen = {self.position}
        targets = []
        while queue:
            row, column = queue.popleft()
            for row_delta, column_delta, _ in DIRECTIONS:
                next_row = row + row_delta
                next_column = column + column_delta
                position = (next_row, next_column)
                if not self.inside(next_row, next_column) or position in seen:
                    continue
                symbol = self.cells[next_row][next_column]
                if symbol == "i":
                    seen.add(position)
                    targets.append((next_row, next_column, symbol))
                    continue
                if not self.walkable(next_row, next_column, hero):
                    continue
                seen.add(position)
                queue.append(position)
                if symbol == "S" or symbol not in ".jn<>":
                    targets.append((next_row, next_column, symbol))
        return targets

    def exit_path(self, hero):
        for row in range(GRID):
            for column in range(GRID):
                if self.cells[row][column] == ">":
                    return self.path((row, column), hero, True)
        return None

    def boss_alive(self):
        return any("m" in row for row in self.cells)


def solve_oath(levels, oath_choice="balanced"):
    hero = {
        "hp": 1200,
        "atk": 10,
        "def": 10,
        "gold": 0,
        "keys": {"y": 0, "b": 0, "r": 0},
        "sword_oaths": 0,
        "shield_oaths": 0,
    }
    priority = {
        "i": 0, "y": 0, "b": 0, "r": 0,
        "S": 1, "a": 1, "d": 1,
        "h": 2,
        "g": 3, "G": 3,
    }
    summary = []
    for floor_index, rows in enumerate(levels, 1):
        floor = OathFloor(rows, floor_index, oath_choice)
        economy = economy_for_floor(floor_index)
        moves = 0
        shops = 0
        purchases = 0
        for _ in range(300):
            targets = floor.targets(hero)
            useful = [
                target
                for target in targets
                if target[2] in "iybrdgGah"
                or target[2] in ENEMIES
                or (
                    target[2] == "S"
                    and hero["gold"] >= economy["hp_cost"]
                )
            ]
            if useful:
                useful.sort(
                    key=lambda target: (
                        priority.get(target[2], 5),
                        abs(target[0] - floor.position[0])
                        + abs(target[1] - floor.position[1]),
                    )
                )
                path = floor.path(useful[0][:2], hero)
            else:
                doors = [
                    target
                    for target in targets
                    if target[2] in "YBR"
                ]
                if doors:
                    path = floor.path(doors[0][:2], hero)
                else:
                    if (
                        floor_index == len(levels)
                        and floor.boss_alive()
                    ):
                        raise ValueError("双誓殿出口前仍有双誓守卫")
                    path = floor.exit_path(hero)
                    if not path:
                        raise ValueError(
                            f"双誓殿第 {floor_index} 层无法继续："
                            f"位置 {floor.position}，"
                            f"剑誓 {hero['sword_oaths']}，"
                            f"盾誓 {hero['shield_oaths']}，英雄 {hero}"
                        )
                    directions, positions = path
                    moves += len(directions)
                    for position in positions:
                        if floor.apply(position, hero, floor_index):
                            shops += 1
                            purchases += len(
                                shop_plan(hero, floor_index)
                            )
                    break
            if not path:
                raise ValueError(
                    f"双誓殿第 {floor_index} 层寻路失败"
                )
            directions, positions = path
            moves += len(directions)
            for position in positions:
                if floor.apply(position, hero, floor_index):
                    shops += 1
                    purchases += len(shop_plan(hero, floor_index))
                if hero["hp"] <= 0:
                    raise ValueError(
                        f"双誓殿第 {floor_index} 层生命耗尽：{hero}"
                    )
        else:
            raise ValueError(
                f"双誓殿第 {floor_index} 层求解步数超过上限"
            )
        summary.append((floor_index, moves, shops, purchases, dict(hero)))
    return summary, hero


def main():
    try:
        levels = load_levels()
        mirror_levels = load_mirror_levels()
        gear_levels = load_gear_levels()
        sundial_levels = load_sundial_levels()
        oath_levels = load_oath_levels()
        errors = []
        for level_index, rows in enumerate(levels, 1):
            errors.extend(
                f"第 {level_index} 层：{error}"
                for error in validate_map(level_index, rows)
            )
        for level_index, rows in enumerate(mirror_levels, 1):
            errors.extend(
                f"镜潮塔第 {level_index} 层：{error}"
                for error in validate_map(level_index, rows, "<")
            )
        for level_index, rows in enumerate(gear_levels, 1):
            errors.extend(
                f"机枢堡第 {level_index} 层：{error}"
                for error in validate_map(level_index, rows)
            )
        for level_index, rows in enumerate(sundial_levels, 1):
            errors.extend(
                f"晷火塔第 {level_index} 层：{error}"
                for error in validate_map(level_index, rows)
            )
        for level_index, rows in enumerate(oath_levels, 1):
            errors.extend(
                f"双誓殿第 {level_index} 层：{error}"
                for error in validate_map(level_index, rows)
            )
        if errors:
            raise ValueError("\n".join(errors))
        summary, hero = solve(levels)
        mirror_summary, mirror_hero = solve_mirror(mirror_levels)
        gear_summary, gear_hero = solve_gear(gear_levels)
        sundial_summary, sundial_hero = solve_sundial(sundial_levels)
        oath_summary, oath_hero = solve_oath(oath_levels)
    except ValueError as error:
        print(f"失败：{error}", file=sys.stderr)
        return 1

    print(f"地图校验通过：{len(levels)} 层，11×11，入口/出口与连通性正常")
    for floor_index, moves, shops, purchases, current in summary:
        print(
            f"F{floor_index:02d} 移动 {moves:3d}  商店 {shops}  "
            f"购买 {purchases}  HP {current['hp']}  "
            f"ATK {current['atk']}  DEF {current['def']}"
        )
    print(
        f"整塔求解通过：HP {hero['hp']}  ATK {hero['atk']}  "
        f"DEF {hero['def']}  GOLD {hero['gold']}  KEYS {hero['keys']}"
    )
    print(
        f"镜潮塔整塔求解通过：{len(mirror_levels)} 层，"
        f"11×11，潮眼/潮位/潮印路线可通关"
    )
    for (
        floor_index,
        moves,
        shops,
        purchases,
        tide,
        current,
    ) in mirror_summary:
        print(
            f"M{floor_index:02d} 移动 {moves:3d}  商店 {shops}  "
            f"购买 {purchases:2d}  潮位 {tide}  HP {current['hp']}  "
            f"ATK {current['atk']}  DEF {current['def']}  "
            f"潮印 {current['seals']}"
        )
    print(
        f"镜潮塔求解结果：HP {mirror_hero['hp']}  "
        f"ATK {mirror_hero['atk']}  DEF {mirror_hero['def']}  "
        f"GOLD {mirror_hero['gold']}  潮印 {mirror_hero['seals']}"
    )
    print(
        f"机枢堡整塔求解通过：{len(gear_levels)} 层，"
        f"11×11，推箱/压力板/联动闸路线可通关"
    )
    for floor_index, moves, shops, purchases, current in gear_summary:
        print(
            f"G{floor_index:02d} 移动 {moves:3d}  商店 {shops}  "
            f"购买 {purchases}  HP {current['hp']}  "
            f"ATK {current['atk']}  DEF {current['def']}"
        )
    print(
        f"机枢堡求解结果：HP {gear_hero['hp']}  "
        f"ATK {gear_hero['atk']}  DEF {gear_hero['def']}  "
        f"GOLD {gear_hero['gold']}"
    )
    print(
        f"晷火塔整塔求解通过：{len(sundial_levels)} 层，"
        f"11×11，晷火/火种/烬火结界路线可通关"
    )
    for floor_index, moves, shops, purchases, current in sundial_summary:
        print(
            f"S{floor_index:02d} 移动 {moves:3d}  商店 {shops}  "
            f"购买 {purchases}  HP {current['hp']}  "
            f"ATK {current['atk']}  DEF {current['def']}  "
            f"晷火 {current['ember']}"
        )
    print(
        f"晷火塔求解结果：HP {sundial_hero['hp']}  "
        f"ATK {sundial_hero['atk']}  DEF {sundial_hero['def']}  "
        f"GOLD {sundial_hero['gold']}  晷火 {sundial_hero['ember']}"
    )
    print(
        f"双誓殿整塔求解通过：{len(oath_levels)} 层，"
        f"11×11，双誓碑/剑誓门/盾誓门路线可通关"
    )
    for floor_index, moves, shops, purchases, current in oath_summary:
        print(
            f"O{floor_index:02d} 移动 {moves:3d}  商店 {shops}  "
            f"购买 {purchases}  HP {current['hp']}  "
            f"ATK {current['atk']}  DEF {current['def']}  "
            f"剑誓 {current['sword_oaths']} 盾誓 {current['shield_oaths']}"
        )
    print(
        f"双誓殿求解结果：HP {oath_hero['hp']}  "
        f"ATK {oath_hero['atk']}  DEF {oath_hero['def']}  "
        f"GOLD {oath_hero['gold']}  "
        f"剑誓 {oath_hero['sword_oaths']} 盾誓 {oath_hero['shield_oaths']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
