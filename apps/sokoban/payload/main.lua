local G = gfx.G
local SAVE_FILE = "save.json"
local MAX_UNDO = 50
local FULL_REFRESH_AFTER = 30
local SAVE_THROTTLE_MS = 30000
local SAVE_DIRTY_LIMIT = 20

local is_zh = true
if sys.lang then
    local lang = sys.lang()
    is_zh = type(lang) == "string" and lang:sub(1, 2):lower() == "zh"
end

local function L(zh, en)
    if is_zh then
        return zh
    end
    return en
end

local WAREHOUSE_LEVELS = {
    {
        name_zh = "仓库入口",
        name_en = "Entrance",
        tier = 1,
        map = {
            "#########",
            "# . * . #",
            "#  # #  #",
            "# $   $ #",
            "#   @   #",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "双柱之间",
        name_en = "Pillars",
        tier = 1,
        map = {
            "#########",
            "#       #",
            "# $   $@#",
            "#. # $# #",
            "#   ..  #",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "错位货架",
        name_en = "Shelves",
        tier = 1,
        map = {
            "#########",
            "# .     #",
            "# $. $  #",
            "#  #  # #",
            "#  . $@ #",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "三层货架",
        name_en = "Three Tiers",
        tier = 1,
        map = {
            "#########",
            "#    @  #",
            "# # #$# #",
            "#     . #",
            "#    $ .#",
            "#   $ . #",
            "#########",
        },
    },
    {
        name_zh = "双排货架",
        name_en = "Double Row",
        tier = 2,
        map = {
            "#########",
            "#  .*@  #",
            "#  #  #.#",
            "#  #  # #",
            "# *#$ #$#",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "四方货场",
        name_en = "Four Corners",
        tier = 2,
        map = {
            "#########",
            "##.    ##",
            "#    $  #",
            "#.      #",
            "# $*. $ #",
            "##@    ##",
            "#########",
        },
    },
    {
        name_zh = "回廊",
        name_en = "Gallery",
        tier = 2,
        map = {
            "#########",
            "#       #",
            "# #$# #.#",
            "#  .   *#",
            "#   $$  #",
            "#    @ .#",
            "#########",
        },
    },
    {
        name_zh = "中央货栈",
        name_en = "Depot",
        tier = 2,
        map = {
            "#########",
            "#   . $.#",
            "#.   @$ #",
            "#  #  # #",
            "#    $$ #",
            "#     . #",
            "#########",
        },
    },
    {
        name_zh = "连环柜",
        name_en = "Lockers",
        tier = 3,
        map = {
            "#########",
            "#. @$ . #",
            "# #$#*# #",
            "# $     #",
            "#.  $   #",
            "#  .    #",
            "#########",
        },
    },
    {
        name_zh = "死角",
        name_en = "Dead Corner",
        tier = 3,
        map = {
            "#########",
            "#  @#   #",
            "# $$# $ #",
            "#.$     #",
            "#   #  .#",
            "#.*.#   #",
            "#########",
        },
    },
    {
        name_zh = "迷宫仓",
        name_en = "Maze",
        tier = 3,
        map = {
            "#########",
            "#. ..   #",
            "# *#$ # #",
            "#   $@  #",
            "#$ $  . #",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "最后一箱",
        name_en = "Last Crate",
        tier = 3,
        map = {
            "#########",
            "#  # .$@#",
            "# $# $  #",
            "#   $   #",
            "#   .#* #",
            "#  . #. #",
            "#########",
        },
    },
}

local FACTORY_LEVELS = {
    {
        name_zh = "试机台",
        name_en = "Test Bench",
        tier = 1,
        map = {
            "#########",
            "# . . . #",
            "#   ^   #",
            "# $ $ $ #",
            "#   @   #",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "横向传送",
        name_en = "Side Belt",
        tier = 1,
        map = {
            "#########",
            "#.  $.< #",
            "# < > $ #",
            "#      .#",
            "#@$     #",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "四向校准",
        name_en = "Four-Way",
        tier = 1,
        map = {
            "#########",
            "#.    <^#",
            "#$ #  # #",
            "#  $@   #",
            "#   $v  #",
            "#.  v.  #",
            "#########",
        },
    },
    {
        name_zh = "狭窄皮带",
        name_en = "Narrow Belt",
        tier = 1,
        map = {
            "#########",
            "# . $@  #",
            "#  #  #$#",
            "#    ^ .#",
            "#    $  #",
            "# .<   v#",
            "#########",
        },
    },
    {
        name_zh = "分拣口",
        name_en = "Sorter",
        tier = 2,
        map = {
            "#########",
            "## >. .##",
            "# $     #",
            "#    $ .#",
            "#< @$   #",
            "##     ##",
            "#########",
        },
    },
    {
        name_zh = "中央回转",
        name_en = "Central Turn",
        tier = 2,
        map = {
            "#########",
            "#   #   #",
            "#.  # > #",
            "#>  . $ #",
            "#$ $#^+ #",
            "#   #   #",
            "#########",
        },
    },
    {
        name_zh = "四格料架",
        name_en = "Four Bins",
        tier = 2,
        map = {
            "#########",
            "# *  <  #",
            "#  v@$^ #",
            "#* # <# #",
            "#.$    .#",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "交汇线",
        name_en = "Crossing",
        tier = 2,
        map = {
            "#########",
            "#   #   #",
            "#@$.# <>#",
            "#*  .^v #",
            "# $ #$  #",
            "#.  #   #",
            "#########",
        },
    },
    {
        name_zh = "夹层传送",
        name_en = "Split Level",
        tier = 3,
        map = {
            "#########",
            "##   @ ##",
            "#.*  $$ #",
            "# $>    #",
            "#.$   < #",
            "##>. .v##",
            "#########",
        },
    },
    {
        name_zh = "交错分拣",
        name_en = "Shuffle Line",
        tier = 3,
        map = {
            "#########",
            "#   .. .#",
            "#.<#$ # #",
            "#$  $>.$#",
            "#@   $  #",
            "#>    ^ #",
            "#########",
        },
    },
    {
        name_zh = "回流线",
        name_en = "Return Loop",
        tier = 3,
        map = {
            "#########",
            "#   $+ <#",
            "#.#.# # #",
            "# $     #",
            "#$   $  #",
            "#     >.#",
            "#########",
        },
    },
    {
        name_zh = "总装线",
        name_en = "Final Assembly",
        tier = 3,
        map = {
            "#########",
            "#   #.$ #",
            "#   #** #",
            "# .^  v #",
            "#   #$$.#",
            "#   #@  #",
            "#########",
        },
    },
}

local GATE_LEVELS = {
    {
        name_zh = "单闸入门",
        name_en = "First Gate",
        tier = 1,
        map = {
            "#########",
            "#   #.  #",
            "#.$ #a$ #",
            "#   A *.#",
            "# # #$# #",
            "#   #@ a#",
            "#########",
        },
    },
    {
        name_zh = "双板单门",
        name_en = "Twin Plates",
        tier = 1,
        map = {
            "#########",
            "#   #   #",
            "#   #.* #",
            "# $a# $ #",
            "# @.A   #",
            "#a  # * #",
            "#########",
        },
    },
    {
        name_zh = "横向闸口",
        name_en = "Side Gate",
        tier = 1,
        map = {
            "#########",
            "# .$ $ .#",
            "#       #",
            "####A####",
            "#   .a$@#",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "门后通道",
        name_en = "Behind Gate",
        tier = 1,
        map = {
            "#########",
            "# #a#   #",
            "# @ # * #",
            "# $ A * #",
            "# a # $ #",
            "# . # #.#",
            "#########",
        },
    },
    {
        name_zh = "双闸联动",
        name_en = "Linked Gates",
        tier = 2,
        map = {
            "#########",
            "#   #   #",
            "#.$ A   #",
            "# a*# $.#",
            "#.$@A   #",
            "#   #   #",
            "#########",
        },
    },
    {
        name_zh = "同标双门",
        name_en = "Same Mark",
        tier = 2,
        map = {
            "#########",
            "#   #   #",
            "# $ A   #",
            "# . # $ #",
            "#   Aa@ #",
            "# $.#  .#",
            "#########",
        },
    },
    {
        name_zh = "上下联锁",
        name_en = "Up-Down Lock",
        tier = 2,
        map = {
            "#########",
            "#. a$@  #",
            "# * $ . #",
            "##A###A##",
            "#   a   #",
            "#  $ .  #",
            "#########",
        },
    },
    {
        name_zh = "双线互锁",
        name_en = "Dual Interlock",
        tier = 2,
        map = {
            "#########",
            "#.  # @ #",
            "#$$ Aa$ #",
            "# . #  a#",
            "#.$ A.  #",
            "#   #   #",
            "#########",
        },
    },
    {
        name_zh = "多板回路",
        name_en = "Plate Loop",
        tier = 3,
        map = {
            "#########",
            "#*#.# @ #",
            "# $ # $ #",
            "#.  A a #",
            "# $ # $ #",
            "#   #.#.#",
            "#########",
        },
    },
    {
        name_zh = "窄门高载",
        name_en = "Narrow Haul",
        tier = 3,
        map = {
            "#########",
            "#   #   #",
            "# $ A   #",
            "#.  # $ #",
            "# $.Aa@.#",
            "#   #   #",
            "#########",
        },
    },
    {
        name_zh = "长线总闸",
        name_en = "Long Haul",
        tier = 3,
        map = {
            "#########",
            "# $. .$ #",
            "#       #",
            "####A####",
            "#   $@. #",
            "# .$  a #",
            "#########",
        },
    },
    {
        name_zh = "总控室",
        name_en = "Control Room",
        tier = 3,
        map = {
            "#########",
            "#.  #   #",
            "# $aA $ #",
            "# * # @b#",
            "# $ B * #",
            "#  .#  .#",
            "#########",
        },
    },
}

local SORTING_LEVELS = {
    {
        name_zh = "圆点试拣",
        name_en = "Dot Trial",
        tier = 1,
        map = {
            "#########",
            "#    X  #",
            "#       #",
            "#     x #",
            "#Xx @oO #",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "横纹入列",
        name_en = "Banded Row",
        tier = 1,
        map = {
            "#########",
            "#       #",
            "# # # # #",
            "#       #",
            "# xo Xx@#",
            "# X   O #",
            "#########",
        },
    },
    {
        name_zh = "双口分拣",
        name_en = "Twin Bins",
        tier = 1,
        map = {
            "#########",
            "#    X  #",
            "#     x@#",
            "#  #  #O#",
            "# Xx o  #",
            "#       #",
            "#########",
        },
    },
    {
        name_zh = "错位货架",
        name_en = "Shifted Bins",
        tier = 1,
        map = {
            "#########",
            "#       #",
            "#  #  # #",
            "# O  x  #",
            "#@o     #",
            "#X  x X #",
            "#########",
        },
    },
    {
        name_zh = "四格配对",
        name_en = "Four Pairs",
        tier = 2,
        map = {
            "#########",
            "##     ##",
            "# xXX   #",
            "#   @o  #",
            "# o x O #",
            "##O    ##",
            "#########",
        },
    },
    {
        name_zh = "同类归位",
        name_en = "Same Kind",
        tier = 2,
        map = {
            "#########",
            "## OX  ##",
            "# x  o@ #",
            "# Oo    #",
            "#    x  #",
            "##   X ##",
            "#########",
        },
    },
    {
        name_zh = "交叉分拣",
        name_en = "Cross Sort",
        tier = 2,
        map = {
            "#########",
            "##XO   ##",
            "# x  o@ #",
            "# x o O #",
            "#       #",
            "## X   ##",
            "#########",
        },
    },
    {
        name_zh = "双向通道",
        name_en = "Two Lanes",
        tier = 2,
        map = {
            "#########",
            "#       #",
            "#o x@ X #",
            "#  #xo# #",
            "#OX     #",
            "#   O   #",
            "#########",
        },
    },
    {
        name_zh = "混流货场",
        name_en = "Mixed Yard",
        tier = 3,
        map = {
            "#########",
            "##     ##",
            "#  x   X#",
            "#Oo Xox #",
            "#  Xx@O #",
            "##     ##",
            "#########",
        },
    },
    {
        name_zh = "环形分拣",
        name_en = "Ring Sort",
        tier = 3,
        map = {
            "#########",
            "#   @  X#",
            "#x #x # #",
            "# o#  # #",
            "#X #  # #",
            "#O      #",
            "#########",
        },
    },
    {
        name_zh = "错位目标",
        name_en = "Wrong Bin",
        tier = 3,
        map = {
            "#########",
            "# #     #",
            "#O @    #",
            "# #x# # #",
            "# o  x  #",
            "# #X X  #",
            "#########",
        },
    },
    {
        name_zh = "最终分拣",
        name_en = "Final Sort",
        tier = 3,
        map = {
            "#########",
            "# O  x@X#",
            "#  #x # #",
            "#  #  #o#",
            "# o#X # #",
            "#      O#",
            "#########",
        },
    },
}

local SERIES = {
    warehouse = {
        id = "warehouse",
        name_zh = "仓库系列",
        name_en = "WAREHOUSE PACK",
        short_zh = "仓库",
        short_en = "WAREHOUSE",
        subtitle = "SOKOBAN  /  12 LEVELS",
        tier_labels = {
            {name_zh = "入门", name_en = "BEGINNER"},
            {name_zh = "进阶", name_en = "ADVANCED"},
            {name_zh = "挑战", name_en = "EXPERT"},
        },
        hint_zh = "把箱子推到标记点，完成即可过关",
        hint_en = "Push every crate onto a target",
        levels = WAREHOUSE_LEVELS,
    },
    factory = {
        id = "factory",
        name_zh = "工厂系列",
        name_en = "FACTORY PACK",
        short_zh = "工厂",
        short_en = "FACTORY",
        subtitle = "SOKOBAN  /  FACTORY",
        tier_labels = {
            {name_zh = "试机", name_en = "TEST"},
            {name_zh = "流水线", name_en = "LINE"},
            {name_zh = "高负荷", name_en = "OVERDRIVE"},
        },
        hint_zh = "箱子落到传送带会再送一格，被挡住则停下",
        hint_en = "Conveyors move crates one more tile",
        levels = FACTORY_LEVELS,
    },
    gate = {
        id = "gate",
        name_zh = "闸门系列",
        name_en = "GATE PACK",
        short_zh = "闸门",
        short_en = "GATE",
        subtitle = "SOKOBAN  /  GATE",
        tier_labels = {
            {name_zh = "单闸", name_en = "SINGLE"},
            {name_zh = "联锁", name_en = "INTERLOCK"},
            {name_zh = "总控", name_en = "CONTROL"},
        },
        hint_zh = "箱子压住压力板会打开同标记闸门",
        hint_en = "Crate on plate opens matching gate",
        levels = GATE_LEVELS,
    },
    sorting = {
        id = "sorting",
        name_zh = "分拣系列",
        name_en = "SORTING PACK",
        short_zh = "分拣",
        short_en = "SORTING",
        subtitle = "SOKOBAN  /  SORTING",
        tier_labels = {
            {name_zh = "初拣", name_en = "SORT"},
            {name_zh = "配对", name_en = "PAIR"},
            {name_zh = "混流", name_en = "MIXED"},
        },
        hint_zh = "圆点箱进圆点目标，横纹箱进横纹目标",
        hint_en = "Round to round, banded to banded",
        levels = SORTING_LEVELS,
    },
}

local SERIES_ORDER = {"warehouse", "factory", "gate", "sorting"}
local active_series_id = "warehouse"
local active_series = SERIES[active_series_id]
local LEVELS = active_series.levels
local LEVEL_COUNT = #LEVELS
local SAVE_VERSION = 4
local parsed_levels = {}
local series_states = {}
local records = {}
local last_level = 1
local screen = "select"
local current_level = 1
local level_definition = LEVELS[current_level]
local grid_width = 0
local grid_height = 0
local terrain = {}
local conveyors = {}
local target_kinds = {}
local plates = {}
local gates = {}
local plate_lists = {}
local initial_player = 0
local initial_crates = {}
local player = 0
local crates = {}
local total_targets = 0
local crate_count = 0
local moves = 0
local pushes = 0
local won = false
local undo_stack = {}
local actions_since_full = 0
local save_dirty = false
local save_dirty_at = nil
local save_dirty_count = 0

local hits = {}
local ui = {}
local W, H = 0, 0
local cell = 0
local tile_gap = 0
local press_id = nil
local swipe_from = nil
local last_raw_ms = -10000
local last_fallback_ms = -10000

local function clone_map(source)
    local copy = {}
    for key, value in pairs(source) do
        copy[key] = value
    end
    return copy
end

local function safe_nonneg(value)
    local number = tonumber(value) or 0
    if number ~= number or number < 0 then
        return 0
    end
    return math.floor(number)
end

local function current_ms()
    if sys.millis then
        local ok, value = pcall(sys.millis)
        if ok and type(value) == "number" then
            return value
        end
    end
    return 0
end

local function stop_sound()
    if sys.beep_stop then
        pcall(sys.beep_stop)
    end
end

local function play_win_sound()
    if sys.beep then
        pcall(sys.beep, 1800, 120)
    end
end

local function index_of(row, column)
    return (row - 1) * grid_width + column
end

local function position_of(index)
    local row = math.floor((index - 1) / grid_width) + 1
    local column = (index - 1) % grid_width + 1
    return row, column
end

local function direction_delta(direction)
    if direction == "up" then
        return -1, 0
    elseif direction == "down" then
        return 1, 0
    elseif direction == "left" then
        return 0, -1
    elseif direction == "right" then
        return 0, 1
    end
    return 0, 0
end

local function parse_level(definition)
    local rows = definition.map
    local width = #rows[1]
    local cells = {}
    local level_conveyors = {}
    local level_plates = {}
    local level_gates = {}
    local level_targets = {}
    local start_crates = {}
    local start_player = nil
    local targets = 0
    local boxes = 0
    local target_counts = {0, 0, 0}
    local crate_counts = {0, 0, 0}

    local function add_target(index, kind)
        level_targets[index] = kind
        target_counts[kind] = target_counts[kind] + 1
        targets = targets + 1
    end

    local function add_crate(index, kind)
        if start_crates[index] then
            return false
        end
        start_crates[index] = kind
        crate_counts[kind] = crate_counts[kind] + 1
        boxes = boxes + 1
        return true
    end

    for row = 1, #rows do
        local line = rows[row]
        if #line ~= width then
            return nil
        end
        for column = 1, width do
            local symbol = line:sub(column, column)
            local index = (row - 1) * width + column
            local value = 0
            if symbol == "#" then
                value = 1
            elseif symbol == "." or symbol == "*" or symbol == "+" then
                value = 2
                add_target(index, 1)
            elseif symbol == "O" then
                value = 2
                add_target(index, 2)
            elseif symbol == "X" then
                value = 2
                add_target(index, 3)
            elseif symbol == "^" then
                level_conveyors[index] = "up"
            elseif symbol == "v" then
                level_conveyors[index] = "down"
            elseif symbol == "<" then
                level_conveyors[index] = "left"
            elseif symbol == ">" then
                level_conveyors[index] = "right"
            elseif symbol == "a" then
                level_plates[index] = 1
            elseif symbol == "b" then
                level_plates[index] = 2
            elseif symbol == "A" then
                level_gates[index] = 1
            elseif symbol == "B" then
                level_gates[index] = 2
            end
            cells[index] = value

            if symbol == "@" or symbol == "+" then
                if start_player then
                    return nil
                end
                start_player = index
            end
            if symbol == "$" or symbol == "*" then
                if not add_crate(index, 1) then
                    return nil
                end
            elseif symbol == "o" then
                if not add_crate(index, 2) then
                    return nil
                end
            elseif symbol == "x" then
                if not add_crate(index, 3) then
                    return nil
                end
            end
        end
    end

    if not start_player or boxes == 0 or targets ~= boxes then
        return nil
    end
    for kind = 1, 3 do
        if target_counts[kind] ~= crate_counts[kind] then
            return nil
        end
    end

    local gate_groups = {}
    for _, group in pairs(level_gates) do
        gate_groups[group] = true
    end
    local level_plate_lists = {}
    for index, group in pairs(level_plates) do
        if not level_plate_lists[group] then
            level_plate_lists[group] = {}
        end
        level_plate_lists[group][#level_plate_lists[group] + 1] = index
    end
    for group, list in pairs(level_plate_lists) do
        table.sort(list)
        if not gate_groups[group] then
            return nil
        end
    end
    for group in pairs(gate_groups) do
        if not level_plate_lists[group] or #level_plate_lists[group] == 0 then
            return nil
        end
    end

    return {
        width = width,
        height = #rows,
        cells = cells,
        player = start_player,
        crates = start_crates,
        targets = targets,
        boxes = boxes,
        conveyors = level_conveyors,
        target_kinds = level_targets,
        crate_counts = crate_counts,
        plates = level_plates,
        gates = level_gates,
        plate_lists = level_plate_lists,
    }
end

local function valid_level_index(value, count)
    count = count or LEVEL_COUNT
    local number = tonumber(value)
    if number
        and number == math.floor(number)
        and number >= 1
        and number <= count then
        return number
    end
    return nil
end

local function get_level(series_id, index)
    local cache = parsed_levels[series_id]
    if not cache then
        cache = {}
        parsed_levels[series_id] = cache
    end
    local parsed = cache[index]
    if parsed then
        return parsed
    end
    local series = SERIES[series_id]
    parsed = parse_level(series.levels[index])
    cache[index] = parsed
    return parsed
end

local function get_active_level(index)
    return get_level(active_series_id, index)
end

local function reset_state()
    local parsed = get_active_level(current_level)
    grid_width = parsed.width
    grid_height = parsed.height
    terrain = clone_map(parsed.cells)
    conveyors = clone_map(parsed.conveyors)
    target_kinds = clone_map(parsed.target_kinds)
    plates = clone_map(parsed.plates)
    gates = clone_map(parsed.gates)
    plate_lists = parsed.plate_lists
    initial_player = parsed.player
    initial_crates = clone_map(parsed.crates)
    player = initial_player
    crates = clone_map(initial_crates)
    total_targets = parsed.targets
    crate_count = parsed.boxes
    moves = 0
    pushes = 0
    won = false
    undo_stack = {}
    actions_since_full = 0
end

local function crate_list_from(crate_map, kind)
    local list = {}
    for index, crate_kind in pairs(crate_map) do
        if crate_kind == kind then
            list[#list + 1] = index
        end
    end
    table.sort(list)
    return list
end

local function solved_count_for(parsed, crate_map)
    local count = 0
    for index, kind in pairs(crate_map) do
        if parsed.target_kinds[index] == kind then
            count = count + 1
        end
    end
    return count
end

local function solved_count()
    local count = 0
    for index, kind in pairs(crates) do
        if target_kinds[index] == kind then
            count = count + 1
        end
    end
    return count
end

local function is_solved()
    return solved_count() == crate_count
end

local function gate_group_pressed(group, crate_map)
    local list = plate_lists[group]
    if not list then
        return false
    end
    for index = 1, #list do
        if crate_map[list[index]] then
            return true
        end
    end
    return false
end

local function gate_open_for(index, group, crate_map, player_index)
    if crate_map[index] or player_index == index then
        return true
    end
    return gate_group_pressed(group, crate_map)
end

local function entry_blocked(index, crate_map, player_index)
    if terrain[index] == 1 then
        return true
    end
    local group = gates[index]
    if group and not gate_open_for(index, group, crate_map, player_index) then
        return true
    end
    return false
end

local function validate_state(parsed, saved)
    if type(saved) ~= "table" then
        return nil
    end
    local cell_count = parsed.width * parsed.height
    local saved_player = tonumber(saved.player)
    if not saved_player
        or saved_player ~= math.floor(saved_player)
        or saved_player < 1
        or saved_player > cell_count
        or parsed.cells[saved_player] == 1 then
        return nil
    end
    local next_crates = {}
    local kind_counts = {0, 0, 0}
    local function take_crates(source, kind)
        if source == nil then
            return true
        end
        if type(source) ~= "table" then
            return false
        end
        for index = 1, #source do
            local crate_index = tonumber(source[index])
            if not crate_index
                or crate_index ~= math.floor(crate_index)
                or crate_index < 1
                or crate_index > cell_count
                or parsed.cells[crate_index] == 1
                or crate_index == saved_player
                or next_crates[crate_index] then
                return false
            end
            next_crates[crate_index] = kind
            kind_counts[kind] = kind_counts[kind] + 1
        end
        return true
    end

    if not take_crates(saved.crates, 1)
        or not take_crates(saved.round, 2)
        or not take_crates(saved.stripe, 3) then
        return nil
    end
    for kind = 1, 3 do
        if kind_counts[kind] ~= parsed.crate_counts[kind] then
            return nil
        end
    end

    return {
        player = saved_player,
        crates = next_crates,
        moves = safe_nonneg(saved.moves),
        pushes = safe_nonneg(saved.pushes),
        solved = solved_count_for(parsed, next_crates),
    }
end

local function apply_state(state)
    player = state.player
    crates = clone_map(state.crates)
    moves = state.moves
    pushes = state.pushes
    won = state.solved == crate_count
end

local function state_from_current()
    return {
        player = player,
        crates = clone_map(crates),
        moves = moves,
        pushes = pushes,
        solved = solved_count(),
    }
end

local function new_record()
    return {
        completed = false,
        best = {moves = 0, pushes = 0},
        state = nil,
    }
end

local function new_series_state(series_id)
    local state = {last_level = 1, records = {}}
    local series = SERIES[series_id]
    for index = 1, #series.levels do
        state.records[index] = new_record()
    end
    return state
end

local function ensure_record_in(record_table, index)
    local record = record_table[index]
    if type(record) ~= "table" then
        record = new_record()
        record_table[index] = record
    end
    if type(record.best) ~= "table" then
        record.best = {moves = 0, pushes = 0}
    end
    record.best.moves = safe_nonneg(record.best.moves)
    record.best.pushes = safe_nonneg(record.best.pushes)
    record.completed = record.completed == true
    if type(record.state) ~= "table" then
        record.state = nil
    end
    return record
end

local function ensure_record(index)
    return ensure_record_in(records, index)
end

local function ensure_series_state(series_id)
    local state = series_states[series_id]
    if type(state) ~= "table" then
        state = new_series_state(series_id)
        series_states[series_id] = state
    end
    if type(state.records) ~= "table" then
        state.records = {}
    end
    local series = SERIES[series_id]
    for index = 1, #series.levels do
        ensure_record_in(state.records, index)
    end
    state.last_level = valid_level_index(state.last_level, #series.levels) or 1
    return state
end

local function stash_active_series()
    local state = ensure_series_state(active_series_id)
    state.records = records
    state.last_level = last_level
end

local function bind_active_series(series_id)
    if not SERIES[series_id] then
        series_id = "warehouse"
    end
    active_series_id = series_id
    active_series = SERIES[series_id]
    LEVELS = active_series.levels
    LEVEL_COUNT = #LEVELS
    local state = ensure_series_state(series_id)
    records = state.records
    last_level = state.last_level
end

local function reset_records()
    series_states = {}
    for _, series_id in ipairs(SERIES_ORDER) do
        series_states[series_id] = new_series_state(series_id)
    end
    bind_active_series("warehouse")
end

local function update_record_best(record, move_count, push_count)
    if record.best.moves == 0
        or move_count < record.best.moves
        or (
            move_count == record.best.moves
            and (record.best.pushes == 0 or push_count < record.best.pushes)
        ) then
        record.best.moves = move_count
        record.best.pushes = push_count
    end
end

local function serialize_record(record)
    local saved = {
        completed = record.completed,
        best = {
            moves = record.best.moves,
            pushes = record.best.pushes,
        },
    }
    if record.state then
        saved.state = {
            player = record.state.player,
            crates = crate_list_from(record.state.crates, 1),
            round = crate_list_from(record.state.crates, 2),
            stripe = crate_list_from(record.state.crates, 3),
            moves = record.state.moves,
            pushes = record.state.pushes,
        }
    end
    return saved
end

local function sync_current_record()
    if screen ~= "game" then
        return
    end
    local record = ensure_record(current_level)
    if record.completed then
        record.state = nil
    elseif moves > 0 or pushes > 0 then
        record.state = state_from_current()
    else
        record.state = nil
    end
end

local function save_state(force)
    if not force and not save_dirty then
        return true
    end
    sync_current_record()
    stash_active_series()
    local saved_series = {}
    for _, series_id in ipairs(SERIES_ORDER) do
        local state = ensure_series_state(series_id)
        local saved_records = {}
        local count = #SERIES[series_id].levels
        for index = 1, count do
            saved_records[tostring(index)] = serialize_record(
                ensure_record_in(state.records, index)
            )
        end
        saved_series[series_id] = {
            last_level = state.last_level,
            records = saved_records,
        }
    end
    local data = {
        version = SAVE_VERSION,
        active_series = active_series_id,
        series = saved_series,
    }
    local encoded, raw = pcall(json.encode, data)
    if encoded and type(raw) == "string" then
        local written, result, write_err = pcall(fs.write, SAVE_FILE, raw)
        if written and result ~= false
            and not (result == nil and write_err ~= nil) then
            save_dirty = false
            save_dirty_at = nil
            save_dirty_count = 0
            return true
        end
    end
    save_dirty = true
    if save_dirty_at == nil then
        save_dirty_at = current_ms()
    end
    return false
end

local function mark_dirty()
    save_dirty = true
    save_dirty_count = save_dirty_count + 1
    if save_dirty_at == nil then
        save_dirty_at = current_ms()
    end
end

local function maybe_save()
    if not save_dirty then
        return true
    end
    local now = current_ms()
    local since = save_dirty_at or now
    if save_dirty_count >= SAVE_DIRTY_LIMIT
        or (now > 0 and now - since >= SAVE_THROTTLE_MS) then
        return save_state(false)
    end
    return true
end

local function complete_current_level()
    local record = ensure_record(current_level)
    record.completed = true
    record.state = nil
    update_record_best(record, moves, pushes)
end

local function apply_saved_record(record, parsed, source)
    record.completed = source.completed == true
    if type(source.best) == "table" then
        record.best.moves = safe_nonneg(source.best.moves)
        record.best.pushes = safe_nonneg(source.best.pushes)
    end
    local state = validate_state(parsed, source.state)
    if state and state.solved == parsed.boxes then
        record.completed = true
        update_record_best(record, state.moves, state.pushes)
        record.state = nil
    elseif state and not record.completed
        and (state.moves > 0 or state.pushes > 0) then
        record.state = state
    elseif record.completed then
        record.state = nil
    end
end

local function load_state()
    reset_records()

    local ok, raw = pcall(fs.read, SAVE_FILE)
    if not ok or type(raw) ~= "string" or raw == "" then
        return
    end
    local decoded, data = pcall(json.decode, raw)
    if not decoded or type(data) ~= "table" then
        return
    end

    if type(data.series) == "table" then
        local chosen = "warehouse"
        if type(data.active_series) == "string" and SERIES[data.active_series] then
            chosen = data.active_series
        end
        for _, series_id in ipairs(SERIES_ORDER) do
            local state = ensure_series_state(series_id)
            local source = data.series[series_id]
            if type(source) == "table" then
                local count = #SERIES[series_id].levels
                state.last_level = valid_level_index(source.last_level, count) or 1
                local source_records = type(source.records) == "table"
                    and source.records or {}
                for index = 1, count do
                    local record_source = source_records[tostring(index)]
                        or source_records[index]
                    if type(record_source) == "table" then
                        apply_saved_record(
                            ensure_record_in(state.records, index),
                            get_level(series_id, index),
                            record_source
                        )
                    end
                end
            end
        end
        bind_active_series(chosen)
        return
    end

    bind_active_series("warehouse")
    if type(data.records) == "table" then
        last_level = valid_level_index(data.last_level) or 1
        for index = 1, LEVEL_COUNT do
            local source = data.records[tostring(index)] or data.records[index]
            if type(source) == "table" then
                apply_saved_record(
                    ensure_record(index),
                    get_level("warehouse", index),
                    source
                )
            end
        end
        stash_active_series()
        return
    end

    local legacy_level = valid_level_index(data.level) or 1
    last_level = legacy_level
    local record = ensure_record(legacy_level)
    if type(data.best) == "table" then
        record.best.moves = safe_nonneg(data.best.moves)
        record.best.pushes = safe_nonneg(data.best.pushes)
    end
    local parsed = get_level("warehouse", legacy_level)
    local state = validate_state(parsed, data.state)
    if state and state.solved == parsed.boxes then
        record.completed = true
        update_record_best(record, state.moves, state.pushes)
    elseif record.best.moves > 0 then
        record.completed = true
    elseif state and (state.moves > 0 or state.pushes > 0) then
        record.state = state
    end
    stash_active_series()
end

local function completed_count()
    local count = 0
    for index = 1, LEVEL_COUNT do
        if ensure_record(index).completed then
            count = count + 1
        end
    end
    return count
end

local function best_total()
    local total = 0
    for index = 1, LEVEL_COUNT do
        total = total + ensure_record(index).best.moves
    end
    return total
end

local function continue_target()
    local last_record = ensure_record(last_level)
    if not last_record.completed and last_record.state then
        return last_level, "continue"
    end
    for index = 1, LEVEL_COUNT do
        local record = ensure_record(index)
        if not record.completed and record.state then
            return index, "continue"
        end
    end
    for index = 1, LEVEL_COUNT do
        if not ensure_record(index).completed then
            return index, "start"
        end
    end
    return last_level, "replay"
end

local function series_title(series)
    if is_zh then
        return series.name_zh .. " · " .. tostring(#series.levels) .. " 关"
    end
    return series.name_en
end

local function series_tier_label(series, tier)
    local label = series.tier_labels and series.tier_labels[tier]
    if type(label) == "table" then
        return L(label.name_zh, label.name_en)
    end
    return tostring(tier)
end

local function series_tier_summary(series)
    local labels = {}
    local source = series.tier_labels or {}
    for index = 1, #source do
        labels[#labels + 1] = L(source[index].name_zh, source[index].name_en)
    end
    return table.concat(labels, " / ")
end

local function series_completed_count(series_id)
    if series_id == active_series_id then
        stash_active_series()
    end
    local state = ensure_series_state(series_id)
    local count = 0
    for index = 1, #SERIES[series_id].levels do
        if ensure_record_in(state.records, index).completed then
            count = count + 1
        end
    end
    return count
end

local function series_best_total(series_id)
    if series_id == active_series_id then
        stash_active_series()
    end
    local state = ensure_series_state(series_id)
    local total = 0
    for index = 1, #SERIES[series_id].levels do
        total = total + ensure_record_in(state.records, index).best.moves
    end
    return total
end

local function series_has_progress(series_id)
    if series_id == active_series_id then
        stash_active_series()
    end
    local state = ensure_series_state(series_id)
    for index = 1, #SERIES[series_id].levels do
        local record = ensure_record_in(state.records, index)
        if record.completed or record.state or record.best.moves > 0 then
            return true
        end
    end
    return false
end

local function total_completed()
    local total = 0
    for _, series_id in ipairs(SERIES_ORDER) do
        total = total + series_completed_count(series_id)
    end
    return total
end

local function total_levels()
    local total = 0
    for _, series_id in ipairs(SERIES_ORDER) do
        total = total + #SERIES[series_id].levels
    end
    return total
end

local function add_hit(id, x, y, width, height)
    hits[#hits + 1] = {id = id, x = x, y = y, w = width, h = height}
end

local function add_hit_box(id, box)
    add_hit(id, box.x, box.y, box.w, box.h)
end

local function hit_at(x, y)
    for index = #hits, 1, -1 do
        local item = hits[index]
        if x >= item.x and x <= item.x + item.w
            and y >= item.y and y <= item.y + item.h then
            return item.id
        end
    end
    return nil
end

local function layout_progress_pips(box, count, pip_size, pip_gap)
    local total_width = count * pip_size + (count - 1) * pip_gap
    return {
        x = box.x + box.w - 24 - total_width,
        y = box.y,
        size = pip_size,
        gap = pip_gap,
        count = count,
    }
end

local function layout_overlay()
    local overlay_width = math.min(ui.board.w - 70, 520)
    local overlay_height = 320
    local overlay_x = ui.board.x + math.floor((ui.board.w - overlay_width) / 2)
    local overlay_y = ui.board.y + math.floor((ui.board.h - overlay_height) / 2)
    local inner = 30
    local gap = 12
    local button_width = math.floor((overlay_width - inner * 2 - gap * 2) / 3)
    local button_height = 64
    local button_y = overlay_y + overlay_height - 88
    ui.overlay = {
        x = overlay_x,
        y = overlay_y,
        w = overlay_width,
        h = overlay_height,
    }
    ui.win_undo = {
        x = overlay_x + inner,
        y = button_y,
        w = button_width,
        h = button_height,
    }
    ui.win_restart = {
        x = ui.win_undo.x + button_width + gap,
        y = button_y,
        w = button_width,
        h = button_height,
    }
    ui.win_next = {
        x = ui.win_restart.x + button_width + gap,
        y = button_y,
        w = button_width,
        h = button_height,
    }
end

local function layout_game_landscape()
    local margin_left = 32
    local margin_right = 30
    local right_width = 436
    local column_gap = 16
    local right_x = W - margin_right - right_width
    local board_x = margin_left
    local board_top = 118
    local board_width = right_x - column_gap - board_x
    local board_height = H - board_top - 40

    ui.board = {
        x = board_x,
        y = board_top,
        w = board_width,
        h = board_height,
    }
    tile_gap = 6
    local padding_x = 22
    local padding_y = 20
    local cell_width = math.floor(
        (board_width - padding_x * 2 - (grid_width - 1) * tile_gap) / grid_width
    )
    local cell_height = math.floor(
        (board_height - padding_y * 2 - (grid_height - 1) * tile_gap) / grid_height
    )
    cell = math.max(1, math.min(cell_width, cell_height, 72))

    local board_grid_width = grid_width * cell + (grid_width - 1) * tile_gap
    local board_grid_height = grid_height * cell + (grid_height - 1) * tile_gap
    ui.grid = {
        x = board_x + math.floor((board_width - board_grid_width) / 2),
        y = board_top + math.floor((board_height - board_grid_height) / 2),
        w = board_grid_width,
        h = board_grid_height,
    }

    ui.badge = {x = 250, y = 20, w = 340, h = 64}

    ui.stats = {}
    local stat_gap = 8
    local stat_width = math.floor((right_width - stat_gap * 2) / 3)
    for index = 1, 3 do
        ui.stats[index] = {
            x = right_x + (index - 1) * (stat_width + stat_gap),
            y = 18,
            w = stat_width,
            h = 66,
        }
    end
    ui.stats_region = {x = right_x - 6, y = 12, w = right_width + 12, h = 78}
    ui.mission = {x = right_x, y = 118, w = right_width, h = 166}
    local mission_pip_size = total_targets >= 5 and 24
        or (total_targets == 4 and 30 or 34)
    local mission_pip_gap = total_targets >= 5 and 5
        or (total_targets == 4 and 8 or 10)
    ui.mission_pips = {
        x = ui.mission.x + ui.mission.w - 24
            - (total_targets * mission_pip_size + (total_targets - 1) * mission_pip_gap),
        y = ui.mission.y + 44,
        size = mission_pip_size,
        gap = mission_pip_gap,
    }

    ui.move_label = {x = right_x, y = 304}
    local button_size = 78
    local button_gap = 8
    local dpad_top = 344
    local dpad_left = right_x
    ui.up = {
        x = dpad_left + button_size + button_gap,
        y = dpad_top,
        w = button_size,
        h = button_size,
    }
    ui.left = {
        x = dpad_left,
        y = dpad_top + button_size + button_gap,
        w = button_size,
        h = button_size,
    }
    ui.center = {
        x = dpad_left + button_size + button_gap,
        y = dpad_top + button_size + button_gap,
        w = button_size,
        h = button_size,
    }
    ui.right = {
        x = dpad_left + (button_size + button_gap) * 2,
        y = dpad_top + button_size + button_gap,
        w = button_size,
        h = button_size,
    }
    ui.down = {
        x = dpad_left + button_size + button_gap,
        y = dpad_top + (button_size + button_gap) * 2,
        w = button_size,
        h = button_size,
    }

    local action_radius = 52
    local action_center_x = right_x + right_width - 82
    ui.action_label = {x = action_center_x, y = 304}
    ui.undo_button = {
        cx = action_center_x,
        cy = 414,
        r = action_radius,
        x = action_center_x - action_radius,
        y = 414 - action_radius,
        w = action_radius * 2,
        h = action_radius * 2,
    }
    ui.restart_button = {
        cx = action_center_x,
        cy = 542,
        r = action_radius,
        x = action_center_x - action_radius,
        y = 542 - action_radius,
        w = action_radius * 2,
        h = action_radius * 2,
    }
    ui.footer_y = H - 30
    ui.title_x = 38
    ui.title_y = 8
    ui.subtitle_x = 40
    ui.subtitle_y = 52
    ui.divider_y = 103
    ui.divider_left = 32
    ui.divider_right = W - 32
    ui.footer_x = 40
    ui.footer_right = right_x + right_width
    ui.footer_size = 17
    ui.header_title_size = 36
end

local function layout_game_portrait()
    local margin = 24
    local badge_x = 232
    ui.badge = {x = badge_x, y = 16, w = W - badge_x - margin, h = 62}

    local stat_gap = 10
    local stat_width = math.floor((W - margin * 2 - stat_gap * 2) / 3)
    ui.stats = {}
    for index = 1, 3 do
        ui.stats[index] = {
            x = margin + (index - 1) * (stat_width + stat_gap),
            y = 106,
            w = stat_width,
            h = 82,
        }
    end
    ui.stats_region = {x = margin - 6, y = 100, w = W - (margin - 6) * 2, h = 94}

    local board_x = 20
    local board_y = 204
    local board_width = W - 40
    tile_gap = 6
    local padding_x = 18
    local padding_y = 18
    local cell_width = math.floor(
        (board_width - padding_x * 2 - (grid_width - 1) * tile_gap) / grid_width
    )
    cell = math.max(1, math.min(cell_width, 62))
    local board_grid_width = grid_width * cell + (grid_width - 1) * tile_gap
    local board_grid_height = grid_height * cell + (grid_height - 1) * tile_gap
    local board_height = board_grid_height + padding_y * 2
    ui.board = {
        x = board_x,
        y = board_y,
        w = board_width,
        h = board_height,
    }
    ui.grid = {
        x = board_x + math.floor((board_width - board_grid_width) / 2),
        y = board_y + padding_y,
        w = board_grid_width,
        h = board_grid_height,
    }

    ui.mission = {x = 20, y = ui.board.y + ui.board.h + 16, w = W - 40, h = 116}
    local mission_pip_size = total_targets >= 5 and 24
        or (total_targets == 4 and 28 or 32)
    local mission_pip_gap = total_targets >= 5 and 5
        or (total_targets == 4 and 8 or 10)
    ui.mission_pips = {
        x = ui.mission.x + ui.mission.w - 24
            - (total_targets * mission_pip_size + (total_targets - 1) * mission_pip_gap),
        y = ui.mission.y + 40,
        size = mission_pip_size,
        gap = mission_pip_gap,
    }

    local label_y = ui.mission.y + ui.mission.h + 14
    local button_size = 80
    local button_gap = 8
    local dpad_x = 64
    local dpad_top = label_y + 28
    ui.move_label = {x = dpad_x, y = label_y}
    ui.up = {
        x = dpad_x + button_size + button_gap,
        y = dpad_top,
        w = button_size,
        h = button_size,
    }
    ui.left = {
        x = dpad_x,
        y = dpad_top + button_size + button_gap,
        w = button_size,
        h = button_size,
    }
    ui.center = {
        x = dpad_x + button_size + button_gap,
        y = dpad_top + button_size + button_gap,
        w = button_size,
        h = button_size,
    }
    ui.right = {
        x = dpad_x + (button_size + button_gap) * 2,
        y = dpad_top + button_size + button_gap,
        w = button_size,
        h = button_size,
    }
    ui.down = {
        x = dpad_x + button_size + button_gap,
        y = dpad_top + (button_size + button_gap) * 2,
        w = button_size,
        h = button_size,
    }

    local action_radius = 50
    local action_center_x = W - 118
    local action_block_height = action_radius * 4 + 16
    local dpad_height = button_size * 3 + button_gap * 2
    local action_top = dpad_top + math.floor((dpad_height - action_block_height) / 2)
    local first_center_y = action_top + action_radius
    local second_center_y = first_center_y + action_radius * 2 + 16
    ui.action_label = {x = action_center_x, y = label_y}
    ui.undo_button = {
        cx = action_center_x,
        cy = first_center_y,
        r = action_radius,
        x = action_center_x - action_radius,
        y = first_center_y - action_radius,
        w = action_radius * 2,
        h = action_radius * 2,
    }
    ui.restart_button = {
        cx = action_center_x,
        cy = second_center_y,
        r = action_radius,
        x = action_center_x - action_radius,
        y = second_center_y - action_radius,
        w = action_radius * 2,
        h = action_radius * 2,
    }
    ui.footer_y = H - 30
    ui.title_x = 28
    ui.title_y = 12
    ui.subtitle_x = 30
    ui.subtitle_y = 50
    ui.divider_y = 92
    ui.divider_left = 24
    ui.divider_right = W - 24
    ui.footer_x = 24
    ui.footer_right = W - 24
    ui.footer_size = 16
    ui.header_title_size = 34
end

local function layout_select_landscape()
    local margin_right = 30
    ui.title_x = 38
    ui.title_y = 8
    ui.subtitle_x = 40
    ui.subtitle_y = 52
    ui.header_title_size = 36
    ui.badge = {x = 250, y = 20, w = 300, h = 64}
    ui.exit_button = {x = W - margin_right - 66, y = 18, w = 66, h = 66}

    local stat_gap = 8
    local stat_width = 140
    local stats_total = stat_width * 3 + stat_gap * 2
    local stats_right = ui.exit_button.x - 14
    local stats_left = stats_right - stats_total
    ui.stats = {}
    for index = 1, 3 do
        ui.stats[index] = {
            x = stats_left + (index - 1) * (stat_width + stat_gap),
            y = 18,
            w = stat_width,
            h = 66,
        }
    end

    ui.divider_y = 103
    ui.divider_left = 32
    ui.divider_right = W - 32
    local content_top = 118
    local content_bottom = H - 40
    ui.hero = {
        x = 32,
        y = content_top,
        w = 290,
        h = content_bottom - content_top,
    }
    ui.continue_button = {
        x = ui.hero.x + 24,
        y = ui.hero.y + ui.hero.h - 84,
        w = ui.hero.w - 48,
        h = 60,
    }

    local grid_x = 340
    local grid_y = content_top
    local grid_width = W - margin_right - grid_x
    local grid_height = ui.hero.h
    local gap = 14
    local card_width = math.floor((grid_width - gap * 3) / 4)
    local card_height = math.floor((grid_height - gap * 2) / 3)
    ui.level_cards = {}
    for index = 1, LEVEL_COUNT do
        local column = (index - 1) % 4
        local row = math.floor((index - 1) / 4)
        ui.level_cards[index] = {
            x = grid_x + column * (card_width + gap),
            y = grid_y + row * (card_height + gap),
            w = card_width,
            h = card_height,
        }
    end

    ui.footer_y = H - 30
    ui.footer_x = 40
    ui.footer_right = W - 32
    ui.footer_size = 16
end

local function layout_select_portrait()
    local margin = 24
    ui.title_x = 28
    ui.title_y = 12
    ui.subtitle_x = 30
    ui.subtitle_y = 50
    ui.header_title_size = 34
    ui.badge = {x = 220, y = 16, w = 360, h = 62}
    ui.exit_button = {x = W - margin - 64, y = 16, w = 64, h = 64}

    local stat_gap = 10
    local stat_width = math.floor((W - margin * 2 - stat_gap * 2) / 3)
    ui.stats = {}
    for index = 1, 3 do
        ui.stats[index] = {
            x = margin + (index - 1) * (stat_width + stat_gap),
            y = 106,
            w = stat_width,
            h = 82,
        }
    end

    ui.divider_y = 92
    ui.divider_left = 24
    ui.divider_right = W - 24
    ui.hero = {x = 20, y = 204, w = W - 40, h = 130}
    ui.continue_button = {
        x = ui.hero.x + ui.hero.w - 24 - 228,
        y = ui.hero.y + 32,
        w = 228,
        h = 66,
    }

    local grid_x = 20
    local grid_y = 350
    local grid_width = W - 40
    local gap = 12
    local grid_bottom = H - 48
    local card_width = math.floor((grid_width - gap * 2) / 3)
    local card_height = math.floor((grid_bottom - grid_y - gap * 3) / 4)
    ui.level_cards = {}
    for index = 1, LEVEL_COUNT do
        local column = (index - 1) % 3
        local row = math.floor((index - 1) / 3)
        ui.level_cards[index] = {
            x = grid_x + column * (card_width + gap),
            y = grid_y + row * (card_height + gap),
            w = card_width,
            h = card_height,
        }
    end

    ui.footer_y = H - 30
    ui.footer_x = 24
    ui.footer_right = W - 24
    ui.footer_size = 16
end

local function layout_series_landscape()
    ui.back_button = {x = 32, y = 18, w = 66, h = 66}
    ui.title_x = 120
    ui.title_y = 8
    ui.subtitle_x = 122
    ui.subtitle_y = 52
    ui.header_title_size = 36
    ui.badge = {x = 310, y = 20, w = 400, h = 64}

    local stat_gap = 8
    local stat_width = 140
    local stats_width = stat_width * 3 + stat_gap * 2
    local stats_left = W - 30 - stats_width
    ui.stats = {}
    for index = 1, 3 do
        ui.stats[index] = {
            x = stats_left + (index - 1) * (stat_width + stat_gap),
            y = 18,
            w = stat_width,
            h = 66,
        }
    end

    ui.divider_y = 103
    ui.divider_left = 32
    ui.divider_right = W - 32
    local gap = 16
    local content_top = 118
    local content_bottom = H - 40
    local columns = 2
    local rows = math.ceil(#SERIES_ORDER / columns)
    local card_width = math.floor((W - 32 - 30 - gap * (columns - 1)) / columns)
    local card_height = math.floor(
        (content_bottom - content_top - gap * (rows - 1)) / rows
    )
    ui.series_cards = {}
    for index, series_id in ipairs(SERIES_ORDER) do
        local column = (index - 1) % columns
        local row = math.floor((index - 1) / columns)
        ui.series_cards[index] = {
            id = series_id,
            x = 32 + column * (card_width + gap),
            y = content_top + row * (card_height + gap),
            w = card_width,
            h = card_height,
        }
    end

    ui.footer_y = H - 30
    ui.footer_x = 40
    ui.footer_right = W - 32
    ui.footer_size = 16
end

local function layout_series_portrait()
    local margin = 24
    ui.back_button = {x = W - margin - 64, y = 16, w = 64, h = 64}
    ui.title_x = 28
    ui.title_y = 12
    ui.subtitle_x = 30
    ui.subtitle_y = 50
    ui.header_title_size = 34
    ui.badge = {x = 220, y = 16, w = 360, h = 62}

    local stat_gap = 10
    local stat_width = math.floor((W - margin * 2 - stat_gap * 2) / 3)
    ui.stats = {}
    for index = 1, 3 do
        ui.stats[index] = {
            x = margin + (index - 1) * (stat_width + stat_gap),
            y = 106,
            w = stat_width,
            h = 82,
        }
    end

    ui.divider_y = 92
    ui.divider_left = 24
    ui.divider_right = W - 24
    local gap = 16
    local content_top = 204
    local content_bottom = H - 48
    local count = #SERIES_ORDER
    local card_height = math.floor(
        (content_bottom - content_top - gap * (count - 1)) / count
    )
    ui.series_cards = {}
    for index, series_id in ipairs(SERIES_ORDER) do
        ui.series_cards[index] = {
            id = series_id,
            x = 20,
            y = content_top + (index - 1) * (card_height + gap),
            w = W - 40,
            h = card_height,
        }
    end

    ui.footer_y = H - 30
    ui.footer_x = 24
    ui.footer_right = W - 24
    ui.footer_size = 16
end

local function layout()
    W, H = gfx.size()
    hits = {}
    ui = {}
    if screen == "series" then
        if W > H then
            layout_series_landscape()
        else
            layout_series_portrait()
        end
        add_hit_box("series_back", ui.back_button)
        for _, card in ipairs(ui.series_cards) do
            add_hit_box("series_" .. tostring(card.id), card)
        end
        return
    end

    if screen == "select" then
        if W > H then
            layout_select_landscape()
        else
            layout_select_portrait()
        end
        add_hit_box("select_exit", ui.exit_button)
        add_hit_box("select_continue", ui.hero)
        add_hit_box("open_series", ui.badge)
        for index = 1, LEVEL_COUNT do
            add_hit_box("level_" .. tostring(index), ui.level_cards[index])
        end
        return
    end

    if W > H then
        layout_game_landscape()
    else
        layout_game_portrait()
    end

    add_hit_box("open_select", ui.badge)
    add_hit_box("up", ui.up)
    add_hit_box("left", ui.left)
    add_hit_box("right", ui.right)
    add_hit_box("down", ui.down)
    add_hit_box("undo", ui.undo_button)
    add_hit_box("restart", ui.restart_button)

    if won then
        layout_overlay()
        if #undo_stack > 0 then
            add_hit_box("win_undo", ui.win_undo)
        end
        add_hit_box("win_restart", ui.win_restart)
        add_hit_box("win_next", ui.win_next)
    end
end

local function text_width(content, size, bold)
    if gfx.text_w then
        local ok, width = pcall(gfx.text_w, content, size, bold == true)
        if ok and type(width) == "number" then
            return width
        end
    end
    return math.floor(#tostring(content) * size * 0.56)
end

local function draw_card(box, radius, fill, border, stroke)
    gfx.rrect(box.x, box.y, box.w, box.h, radius, fill)
    if border then
        gfx.ring(box.x, box.y, box.w, box.h, radius, stroke or 2, border)
    end
end

local function draw_arrow(center_x, center_y, direction, arrow_size, color)
    local half_x = math.floor(arrow_size * 0.44)
    local half_y = math.floor(arrow_size * 0.30)
    local stroke = math.max(5, math.floor(arrow_size * 0.22))
    if direction == "up" then
        gfx.line(center_x - half_x, center_y + half_y, center_x, center_y - half_y, stroke, color)
        gfx.line(center_x, center_y - half_y, center_x + half_x, center_y + half_y, stroke, color)
        gfx.line(center_x - half_x, center_y + half_y, center_x + half_x, center_y + half_y, stroke, color)
    elseif direction == "down" then
        gfx.line(center_x - half_x, center_y - half_y, center_x, center_y + half_y, stroke, color)
        gfx.line(center_x, center_y + half_y, center_x + half_x, center_y - half_y, stroke, color)
        gfx.line(center_x - half_x, center_y - half_y, center_x + half_x, center_y - half_y, stroke, color)
    elseif direction == "left" then
        gfx.line(center_x + half_y, center_y - half_x, center_x - half_y, center_y, stroke, color)
        gfx.line(center_x - half_y, center_y, center_x + half_y, center_y + half_x, stroke, color)
        gfx.line(center_x + half_y, center_y - half_x, center_x + half_y, center_y + half_x, stroke, color)
    elseif direction == "right" then
        gfx.line(center_x - half_y, center_y - half_x, center_x + half_y, center_y, stroke, color)
        gfx.line(center_x + half_y, center_y, center_x - half_y, center_y + half_x, stroke, color)
        gfx.line(center_x - half_y, center_y - half_x, center_x - half_y, center_y + half_x, stroke, color)
    end
end

local function draw_direction_button(box, direction, disabled)
    local fill = G.PAPER
    local border = G.INK
    local foreground = G.INK
    if disabled then
        fill = G.SURFACE
        border = G.RULE
        foreground = G.LINE
    end
    gfx.rrect(box.x, box.y, box.w, box.h, 14, fill)
    gfx.ring(box.x, box.y, box.w, box.h, 14, 4, border)
    draw_arrow(
        box.x + math.floor(box.w / 2),
        box.y + math.floor(box.h / 2),
        direction,
        math.min(box.w, box.h) * 0.44,
        foreground
    )
end

local function draw_action_button(button, label, shortcut, primary, disabled)
    local fill = primary and G.INK or G.PAPER
    local border = primary and G.INK or G.INK
    local foreground = primary and G.PAPER or G.INK
    local secondary = primary and G.SURFACE or G.MUTED
    if disabled then
        fill = G.SURFACE
        border = G.RULE
        foreground = G.LINE
        secondary = G.LINE
    end
    gfx.circle(button.cx, button.cy, button.r, fill)
    gfx.ring(
        button.cx - button.r,
        button.cy - button.r,
        button.r * 2,
        button.r * 2,
        button.r,
        4,
        border
    )
    gfx.text(
        button.cx,
        button.cy - 31,
        label,
        24,
        true,
        foreground,
        1,
        button.r * 1.65
    )
    gfx.text(
        button.cx,
        button.cy + 2,
        shortcut,
        14,
        true,
        secondary,
        1,
        button.r
    )
end

local function draw_progress_pips(position, solved, count, size, gap)
    local left = position.x
    local top = position.y
    local radius = math.max(2, math.min(7, math.floor(size * 0.24)))
    local stroke = math.max(2, math.min(3, math.floor(size * 0.12)))
    for index = 1, count do
        local x = left + (index - 1) * (size + gap)
        local filled = index <= solved
        if filled then
            gfx.rrect(x, top, size, size, radius, G.INK)
            gfx.ring(x, top, size, size, radius, stroke, G.INK)
            local check = math.max(3, math.floor(size * 0.10))
            gfx.line(
                x + math.floor(size * 0.22),
                top + math.floor(size * 0.50),
                x + math.floor(size * 0.42),
                top + math.floor(size * 0.70),
                check,
                G.PAPER
            )
            gfx.line(
                x + math.floor(size * 0.42),
                top + math.floor(size * 0.70),
                x + math.floor(size * 0.80),
                top + math.floor(size * 0.28),
                check,
                G.PAPER
            )
        else
            gfx.rrect(x, top, size, size, radius, G.PAPER)
            gfx.ring(x, top, size, size, radius, stroke, G.INK)
            local inner = math.max(6, math.floor(size * 0.24))
            gfx.fill(
                x + math.floor((size - inner) / 2),
                top + math.floor((size - inner) / 2),
                inner,
                inner,
                G.LINE
            )
        end
    end
end

local function draw_header()
    gfx.text(
        ui.title_x,
        ui.title_y,
        L("推箱子", "SOKOBAN"),
        ui.header_title_size,
        true,
        G.INK,
        0,
        ui.badge.x - ui.title_x - 14
    )
    gfx.text(
        ui.subtitle_x,
        ui.subtitle_y,
        active_series.subtitle,
        13,
        true,
        G.MUTED,
        0,
        ui.badge.x - ui.subtitle_x - 14
    )

    draw_card(ui.badge, 12, G.PAPER, G.INK, 4)
    gfx.line(
        ui.badge.x + 23,
        ui.badge.y + 25,
        ui.badge.x + 16,
        ui.badge.y + 32,
        4,
        G.MUTED
    )
    gfx.line(
        ui.badge.x + 16,
        ui.badge.y + 32,
        ui.badge.x + 23,
        ui.badge.y + 39,
        4,
        G.MUTED
    )
    local pip_size = 14
    local pip_gap = 4
    local pip_width = total_targets * pip_size + (total_targets - 1) * pip_gap
    local text_left = ui.badge.x + 40
    local text_limit = ui.badge.w - 40 - 24 - pip_width - 10
    gfx.text(
        text_left,
        ui.badge.y + 8,
        string.format(
            L("关卡 %02d / %02d", "STAGE %02d / %02d"),
            current_level,
            LEVEL_COUNT
        ),
        21,
        true,
        G.INK,
        0,
        text_limit
    )
    gfx.text(
        text_left,
        ui.badge.y + 36,
        L(level_definition.name_zh, level_definition.name_en),
        15,
        false,
        G.MUTED,
        0,
        text_limit
    )
    local progress = layout_progress_pips(
        ui.badge,
        total_targets,
        pip_size,
        pip_gap
    )
    progress.y = ui.badge.y + math.floor((ui.badge.h - pip_size) / 2)
    draw_progress_pips(progress, solved_count(), total_targets, pip_size, pip_gap)

    gfx.line(ui.divider_left, ui.divider_y, ui.divider_right, ui.divider_y, 4, G.INK)
end

local function draw_stat_card(box, label, value)
    draw_card(box, 10, G.SURFACE)
    local compact = box.h < 76
    local label_size = compact and 15 or 16
    local value_size = compact and 28 or 30
    while value_size > 18 and text_width(value, value_size, true) > box.w - 28 do
        value_size = value_size - 2
    end
    local label_top = box.y + (compact and 5 or 8)
    local value_top = box.y + (compact and 24 or 33)
    gfx.text(
        box.x + 14,
        label_top,
        label,
        label_size,
        true,
        G.MUTED,
        0,
        box.w - 26
    )
    gfx.text(
        box.x + 14,
        value_top,
        value,
        value_size,
        true,
        G.INK,
        0,
        box.w - 26
    )
end

local function draw_stats()
    local record = ensure_record(current_level)
    draw_stat_card(ui.stats[1], L("步数", "MOVES"), tostring(moves))
    draw_stat_card(ui.stats[2], L("推动", "PUSHES"), tostring(pushes))
    draw_stat_card(
        ui.stats[3],
        L("最佳", "BEST"),
        record.best.moves > 0 and tostring(record.best.moves) or "--"
    )
end

local function draw_floor_tile(x, y, size)
    gfx.fill(x, y, size, size, G.PAPER)
    gfx.ring(x, y, size, size, 2, 2, G.SURFACE)
    local dot = math.max(3, math.floor(size * 0.07))
    gfx.fill(
        x + math.floor(size * 0.80),
        y + math.floor(size * 0.80),
        dot,
        dot,
        G.SURFACE
    )
    gfx.fill(
        x + math.floor(size * 0.125),
        y + math.floor(size * 0.125),
        dot,
        dot,
        G.SURFACE
    )
end

local function draw_chevron(center_x, center_y, arm, direction, color, stroke)
    if direction == "right" then
        gfx.line(center_x - arm, center_y - arm, center_x, center_y, stroke, color)
        gfx.line(center_x, center_y, center_x - arm, center_y + arm, stroke, color)
    elseif direction == "left" then
        gfx.line(center_x + arm, center_y - arm, center_x, center_y, stroke, color)
        gfx.line(center_x, center_y, center_x + arm, center_y + arm, stroke, color)
    elseif direction == "down" then
        gfx.line(center_x - arm, center_y - arm, center_x, center_y, stroke, color)
        gfx.line(center_x, center_y, center_x + arm, center_y - arm, stroke, color)
    elseif direction == "up" then
        gfx.line(center_x - arm, center_y + arm, center_x, center_y, stroke, color)
        gfx.line(center_x, center_y, center_x + arm, center_y + arm, stroke, color)
    end
end

local function draw_conveyor_tile(x, y, size, direction)
    gfx.rrect(x, y, size, size, 2, G.SURFACE)
    gfx.ring(x, y, size, size, 2, 2, G.LINE)
    local arm = math.max(5, math.floor(size * 0.17))
    local stroke = math.max(4, math.floor(size * 0.09))
    if direction == "left" or direction == "right" then
        local center_y = y + math.floor(size / 2)
        local first_x = x + math.floor(size * 0.34)
        local second_x = x + math.floor(size * 0.68)
        draw_chevron(first_x, center_y, arm, direction, G.MUTED, stroke)
        draw_chevron(second_x, center_y, arm, direction, G.MUTED, stroke)
    else
        local center_x = x + math.floor(size / 2)
        local first_y = y + math.floor(size * 0.34)
        local second_y = y + math.floor(size * 0.68)
        draw_chevron(center_x, first_y, arm, direction, G.MUTED, stroke)
        draw_chevron(center_x, second_y, arm, direction, G.MUTED, stroke)
    end
end

local function draw_wall_tile(x, y, size)
    gfx.fill(x, y, size, size, G.INK)
    local pad = math.floor(size * 0.125)
    local main = math.floor(size * 0.34)
    local shadow = math.floor(size * 0.22)
    local thick = math.max(4, math.floor(size * 0.094))
    local nail = math.max(4, math.floor(size * 0.078))
    local center = math.max(6, math.floor(size * 0.125))

    gfx.fill(x + pad, y + pad, main, thick, G.LINE)
    gfx.fill(x + pad, y + pad, thick, main, G.LINE)
    gfx.fill(x + size - pad - shadow, y + size - pad - thick, shadow, thick, G.MUTED)
    gfx.fill(x + size - pad - thick, y + size - pad - main, thick, main, G.MUTED)
    gfx.fill(x + math.floor(size * 0.17), y + size - math.floor(size * 0.27), nail, nail, G.SURFACE)
    gfx.fill(x + size - math.floor(size * 0.25), y + math.floor(size * 0.17), nail, nail, G.SURFACE)
    gfx.fill(
        x + math.floor((size - center) / 2),
        y + math.floor((size - center) / 2),
        center,
        center,
        G.MUTED
    )
end

local function draw_gate_mark(center_x, center_y, group, radius, color)
    if group == 2 then
        local stroke = math.max(3, math.floor(radius * 0.42))
        gfx.line(center_x, center_y - radius, center_x + radius, center_y, stroke, color)
        gfx.line(center_x + radius, center_y, center_x, center_y + radius, stroke, color)
        gfx.line(center_x, center_y + radius, center_x - radius, center_y, stroke, color)
        gfx.line(center_x - radius, center_y, center_x, center_y - radius, stroke, color)
    else
        gfx.circle(center_x, center_y, math.max(3, math.floor(radius * 0.72)), color)
    end
end

local function draw_pressure_plate(x, y, size, group, pressed)
    local pad = math.max(2, math.floor(size * 0.04))
    local plate_size = size - pad * 2
    local radius = math.max(4, math.floor(size * 0.10))
    gfx.rrect(
        x + pad,
        y + pad,
        plate_size,
        plate_size,
        radius,
        pressed and G.LINE or G.SURFACE
    )
    gfx.ring(
        x + pad,
        y + pad,
        plate_size,
        plate_size,
        radius,
        math.max(3, math.floor(size * 0.06)),
        pressed and G.INK or G.MUTED
    )
    draw_gate_mark(
        x + math.floor(size / 2),
        y + math.floor(size / 2),
        group,
        math.floor(size * 0.18),
        pressed and G.PAPER or G.INK
    )
end

local function draw_gate(x, y, size, group, is_open)
    local pad = math.max(4, math.floor(size * 0.12))
    local gate_size = size - pad * 2
    local radius = math.max(4, math.floor(size * 0.10))
    local center_x = x + math.floor(size / 2)
    local center_y = y + math.floor(size / 2)
    if is_open then
        local post_inset = math.max(2, math.floor(size * 0.05))
        local post_width = math.max(3, math.floor(size * 0.08))
        local post_height = math.floor(size * 0.58)
        local post_y = y + math.floor((size - post_height) / 2)
        gfx.fill(x + post_inset, post_y, post_width, post_height, G.LINE)
        gfx.fill(
            x + size - post_inset - post_width,
            post_y,
            post_width,
            post_height,
            G.LINE
        )
        draw_gate_mark(
            center_x,
            center_y,
            group,
            math.floor(size * 0.17),
            G.LINE
        )
    else
        gfx.rrect(
            x + pad,
            y + pad,
            gate_size,
            gate_size,
            radius,
            G.MUTED
        )
        gfx.ring(
            x + pad,
            y + pad,
            gate_size,
            gate_size,
            radius,
            math.max(3, math.floor(size * 0.06)),
            G.INK
        )
        draw_gate_mark(
            center_x,
            center_y,
            group,
            math.floor(size * 0.18),
            G.PAPER
        )
    end
end

local function draw_target(x, y, size, kind)
    local center_x = x + math.floor(size / 2)
    local center_y = y + math.floor(size / 2)
    if kind == 2 then
        local radius = math.floor(size * 0.29)
        local stroke = math.max(3, math.floor(size * 0.065))
        gfx.circle(center_x, center_y, radius, G.MUTED)
        gfx.circle(
            center_x,
            center_y,
            math.max(2, radius - stroke * 2),
            G.PAPER
        )
        gfx.circle(
            center_x,
            center_y,
            math.max(3, math.floor(size * 0.09)),
            G.LINE
        )
        return
    end
    if kind == 3 then
        local pad = math.max(6, math.floor(size * 0.18))
        local frame = size - pad * 2
        local stroke = math.max(3, math.floor(size * 0.065))
        gfx.ring(x + pad, y + pad, frame, frame, 6, stroke, G.MUTED)
        local bar_width = math.max(8, math.floor(frame * 0.62))
        local bar_height = math.max(3, math.floor(size * 0.06))
        local bar_x = x + math.floor((size - bar_width) / 2)
        local bar_y = y + math.floor(size * 0.35)
        local step = math.max(bar_height + 3, math.floor(size * 0.105))
        gfx.fill(bar_x, bar_y, bar_width, bar_height, G.LINE)
        gfx.fill(bar_x, bar_y + step, bar_width, bar_height, G.LINE)
        gfx.fill(bar_x, bar_y + step * 2, bar_width, bar_height, G.LINE)
        return
    end
    local radius = math.floor(size * 0.30)
    local stroke = math.max(3, math.floor(size * 0.0625))
    local inner = math.max(8, math.floor(size * 0.19))
    gfx.line(center_x, center_y - radius, center_x + radius, center_y, stroke, G.MUTED)
    gfx.line(center_x + radius, center_y, center_x, center_y + radius, stroke, G.MUTED)
    gfx.line(center_x, center_y + radius, center_x - radius, center_y, stroke, G.MUTED)
    gfx.line(center_x - radius, center_y, center_x, center_y - radius, stroke, G.MUTED)
    gfx.fill(
        center_x - math.floor(inner / 2),
        center_y - math.floor(inner / 2),
        inner,
        inner,
        G.LINE
    )
    local tick = math.max(3, math.floor(size * 0.06))
    gfx.fill(x + math.floor(size * 0.125), y + math.floor(size * 0.44), tick, tick * 2, G.LINE)
    gfx.fill(x + size - math.floor(size * 0.125) - tick, y + math.floor(size * 0.44), tick, tick * 2, G.LINE)
    gfx.fill(x + math.floor(size * 0.44), y + math.floor(size * 0.125), tick * 2, tick, G.LINE)
    gfx.fill(x + math.floor(size * 0.44), y + size - math.floor(size * 0.125) - tick, tick * 2, tick, G.LINE)
end

local function draw_crate(x, y, size, settled, kind)
    local inset = math.floor(size * 0.11)
    local box_x = x + inset
    local box_y = y + inset
    local box_size = size - inset * 2
    local outline = math.max(4, math.floor(size * 0.078))
    local inner_inset = inset + math.floor(size * 0.11)
    local inner_x = x + inner_inset
    local inner_y = y + inner_inset
    local inner_size = size - inner_inset * 2
    local beam = math.max(3, math.floor(size * 0.0625))
    local nail = math.max(4, math.floor(size * 0.078))
    local box_fill = settled and G.INK or G.SURFACE
    local inner_fill = settled and G.MUTED or G.PAPER
    local beam_color = settled and G.PAPER or G.INK
    local nail_color = settled and G.SURFACE or G.INK

    if settled then
        local bracket = math.max(3, math.floor(size * 0.0625))
        local span = math.floor(size * 0.22)
        gfx.line(x + 2, y + span, x + 2, y + 2, bracket, G.MUTED)
        gfx.line(x + 2, y + 2, x + span, y + 2, bracket, G.MUTED)
        gfx.line(x + size - span, y + 2, x + size - 2, y + 2, bracket, G.MUTED)
        gfx.line(x + size - 2, y + 2, x + size - 2, y + span, bracket, G.MUTED)
        gfx.line(x + 2, y + size - span, x + 2, y + size - 2, bracket, G.MUTED)
        gfx.line(x + 2, y + size - 2, x + span, y + size - 2, bracket, G.MUTED)
        gfx.line(x + size - span, y + size - 2, x + size - 2, y + size - 2, bracket, G.MUTED)
        gfx.line(x + size - 2, y + size - span, x + size - 2, y + size - 2, bracket, G.MUTED)
    end

    gfx.rrect(box_x, box_y, box_size, box_size, 3, box_fill)
    gfx.ring(box_x, box_y, box_size, box_size, 3, outline, G.INK)
    gfx.rrect(inner_x, inner_y, inner_size, inner_size, 3, inner_fill)
    gfx.ring(inner_x, inner_y, inner_size, inner_size, 3, beam, beam_color)
    if kind == 2 then
        local center_x = inner_x + math.floor(inner_size / 2)
        local center_y = inner_y + math.floor(inner_size / 2)
        local radius = math.max(4, math.floor(inner_size * 0.30))
        gfx.circle(center_x, center_y, radius, beam_color)
        gfx.circle(
            center_x,
            center_y,
            math.max(2, math.floor(radius * 0.42)),
            inner_fill
        )
    elseif kind == 3 then
        local bar_width = math.max(6, inner_size - 10)
        local bar_height = math.max(2, math.floor(inner_size * 0.12))
        local step = math.max(bar_height + 2, math.floor(inner_size * 0.22))
        local stack_height = bar_height + step * 2
        local bar_x = inner_x + math.floor((inner_size - bar_width) / 2)
        local bar_y = inner_y + math.max(2, math.floor((inner_size - stack_height) / 2))
        gfx.fill(bar_x, bar_y, bar_width, bar_height, beam_color)
        gfx.fill(bar_x, bar_y + step, bar_width, bar_height, beam_color)
        gfx.fill(bar_x, bar_y + step * 2, bar_width, bar_height, beam_color)
    else
        gfx.line(
            inner_x + 5,
            inner_y + 5,
            inner_x + inner_size - 5,
            inner_y + inner_size - 5,
            beam,
            beam_color
        )
        gfx.line(
            inner_x + inner_size - 5,
            inner_y + 5,
            inner_x + 5,
            inner_y + inner_size - 5,
            beam,
            beam_color
        )
    end
    gfx.fill(box_x + 3, box_y + 3, nail, nail, nail_color)
    gfx.fill(box_x + box_size - 3 - nail, box_y + 3, nail, nail, nail_color)
    gfx.fill(box_x + 3, box_y + box_size - 3 - nail, nail, nail, nail_color)
    gfx.fill(
        box_x + box_size - 3 - nail,
        box_y + box_size - 3 - nail,
        nail,
        nail,
        nail_color
    )
end

local function draw_player(x, y, size)
    local function at(fraction)
        return math.floor(size * fraction)
    end

    gfx.fill(x + at(0.297), y + at(0.688), at(0.141), at(0.188), G.INK)
    gfx.fill(x + at(0.562), y + at(0.688), at(0.141), at(0.188), G.INK)
    gfx.fill(x + at(0.250), y + at(0.844), at(0.234), at(0.078), G.INK)
    gfx.fill(x + at(0.516), y + at(0.844), at(0.234), at(0.078), G.INK)
    gfx.rrect(x + at(0.172), y + at(0.453), at(0.141), at(0.266), 3, G.PAPER)
    gfx.ring(x + at(0.172), y + at(0.453), at(0.141), at(0.266), 3, 3, G.INK)
    gfx.rrect(x + at(0.688), y + at(0.453), at(0.141), at(0.266), 3, G.PAPER)
    gfx.ring(x + at(0.688), y + at(0.453), at(0.141), at(0.266), 3, 3, G.INK)
    gfx.rrect(x + at(0.297), y + at(0.422), at(0.406), at(0.313), 3, G.MUTED)
    gfx.ring(x + at(0.297), y + at(0.422), at(0.406), at(0.313), 3, 4, G.INK)
    gfx.fill(x + at(0.391), y + at(0.453), at(0.063), at(0.219), G.PAPER)
    gfx.fill(x + at(0.547), y + at(0.453), at(0.063), at(0.219), G.PAPER)
    gfx.fill(x + at(0.344), y + at(0.672), at(0.313), at(0.063), G.INK)
    gfx.rrect(x + at(0.313), y + at(0.156), at(0.375), at(0.297), 3, G.PAPER)
    gfx.ring(x + at(0.313), y + at(0.156), at(0.375), at(0.297), 3, 3, G.INK)
    gfx.rrect(x + at(0.281), y + at(0.078), at(0.438), at(0.141), 2, G.INK)
    gfx.rrect(x + at(0.219), y + at(0.188), at(0.563), at(0.078), 2, G.INK)
    gfx.fill(x + at(0.391), y + at(0.313), at(0.063), at(0.078), G.INK)
    gfx.fill(x + at(0.547), y + at(0.313), at(0.063), at(0.078), G.INK)
    gfx.fill(x + at(0.469), y + at(0.391), at(0.078), at(0.031), G.LINE)
end

local function draw_board()
    draw_card(ui.board, 12, G.SURFACE, G.INK, 4)
    local grid = ui.grid
    local background_x = grid.x - tile_gap
    local background_y = grid.y - tile_gap
    local background_width = grid.w + tile_gap * 2
    local background_height = grid.h + tile_gap * 2
    gfx.rrect(background_x, background_y, background_width, background_height, 4, G.LINE)

    for row = 1, grid_height do
        for column = 1, grid_width do
            local index = index_of(row, column)
            local x = grid.x + (column - 1) * (cell + tile_gap)
            local y = grid.y + (row - 1) * (cell + tile_gap)
            local tile = terrain[index] or 0
            if tile == 1 then
                draw_wall_tile(x, y, cell)
            else
                draw_floor_tile(x, y, cell)
                local conveyor_direction = conveyors[index]
                if conveyor_direction then
                    draw_conveyor_tile(x, y, cell, conveyor_direction)
                end
                if tile == 2 then
                    draw_target(x, y, cell, target_kinds[index])
                end
                local plate_group = plates[index]
                if plate_group then
                    draw_pressure_plate(
                        x,
                        y,
                        cell,
                        plate_group,
                        crates[index] ~= nil
                    )
                end
                local gate_group = gates[index]
                if gate_group then
                    draw_gate(
                        x,
                        y,
                        cell,
                        gate_group,
                        gate_open_for(index, gate_group, crates, player)
                    )
                end
                if crates[index] then
                    local crate_kind = crates[index]
                    draw_crate(
                        x,
                        y,
                        cell,
                        tile == 2 and target_kinds[index] == crate_kind,
                        crate_kind
                    )
                end
                if player == index then
                    draw_player(x, y, cell)
                end
            end
        end
    end
end

local function draw_mission()
    local landscape = W > H
    draw_card(ui.mission, 14, G.SURFACE, G.INK, 4)
    gfx.text(
        ui.mission.x + 24,
        ui.mission.y + (landscape and 14 or 10),
        L("本关目标", "LEVEL GOAL"),
        17,
        true,
        G.MUTED,
        0,
        ui.mission.w - 48
    )
    local progress_text = tostring(solved_count()) .. " / " .. tostring(total_targets)
    local big_size = landscape and 50 or 40
    local big_top = ui.mission.y + (landscape and 38 or 32)
    gfx.text(
        ui.mission.x + 24,
        big_top,
        progress_text,
        big_size,
        true,
        G.INK,
        0,
        210
    )
    local big_width = text_width(progress_text, big_size, true)
    gfx.text(
        ui.mission.x + 24 + math.floor(big_width) + 12,
        ui.mission.y + (landscape and 58 or 47),
        L("个箱子归位", "crates placed"),
        landscape and 20 or 19,
        true,
        G.INK,
        0,
        170
    )

    draw_progress_pips(
        ui.mission_pips,
        solved_count(),
        total_targets,
        ui.mission_pips.size,
        ui.mission_pips.gap
    )

    if landscape then
        gfx.line(
            ui.mission.x + 24,
            ui.mission.y + 112,
            ui.mission.x + ui.mission.w - 24,
            ui.mission.y + 112,
            2,
            G.LINE
        )
        gfx.text(
            ui.mission.x + 24,
            ui.mission.y + 126,
            L(active_series.hint_zh, active_series.hint_en),
            19,
            false,
            G.MUTED,
            0,
            ui.mission.w - 48
        )
    else
        gfx.text(
            ui.mission.x + 24,
            ui.mission.y + 82,
            L(active_series.hint_zh, active_series.hint_en),
            17,
            false,
            G.MUTED,
            0,
            ui.mission.w - 48
        )
    end
end

local function draw_controls()
    local disabled = won
    gfx.text(
        ui.move_label.x,
        ui.move_label.y,
        L("移动", "MOVE"),
        18,
        true,
        G.MUTED,
        0,
        120
    )
    gfx.text(
        ui.action_label.x,
        ui.action_label.y,
        L("操作", "ACTIONS"),
        18,
        true,
        G.MUTED,
        1,
        150
    )

    draw_direction_button(ui.up, "up", disabled)
    draw_direction_button(ui.left, "left", disabled)
    draw_direction_button(ui.right, "right", disabled)
    draw_direction_button(ui.down, "down", disabled)

    local center = ui.center
    local center_border = disabled and G.RULE or G.INK
    local center_foreground = disabled and G.LINE or G.INK
    local center_dot = disabled and G.SURFACE or G.PAPER
    gfx.rrect(center.x, center.y, center.w, center.h, 14, G.SURFACE)
    gfx.ring(center.x, center.y, center.w, center.h, 14, 4, center_border)
    local square = math.max(20, math.floor(center.w * 0.34))
    local square_x = center.x + math.floor((center.w - square) / 2)
    local square_y = center.y + math.floor((center.h - square) / 2)
    gfx.rrect(square_x, square_y, square, square, 4, center_foreground)
    local dot = math.max(6, math.floor(square * 0.30))
    gfx.fill(
        square_x + math.floor((square - dot) / 2),
        square_y + math.floor((square - dot) / 2),
        dot,
        dot,
        center_dot
    )

    draw_action_button(
        ui.undo_button,
        L("撤销", "UNDO"),
        "A",
        false,
        disabled or #undo_stack == 0
    )
    draw_action_button(
        ui.restart_button,
        L("重开", "RESET"),
        "B",
        true,
        disabled
    )
end

local function draw_footer()
    gfx.text(
        ui.footer_x,
        ui.footer_y,
        L("点关卡牌选关  ·  方向键或滑动移动", "Tap the level badge to select  ·  D-pad or swipe"),
        ui.footer_size,
        false,
        G.MUTED,
        0,
        ui.footer_right - ui.footer_x - 120
    )
    gfx.text(
        ui.footer_right,
        ui.footer_y,
        L("自动保存", "AUTOSAVE"),
        ui.footer_size - 1,
        false,
        G.MUTED,
        2,
        120
    )
end

local function draw_pill_button(box, label, primary, disabled, font_size)
    local fill = primary and G.INK or G.PAPER
    local foreground = primary and G.PAPER or G.INK
    local border = G.INK
    if disabled then
        fill = G.SURFACE
        foreground = G.LINE
        border = G.RULE
    end
    local radius = math.min(20, math.floor(box.h / 2))
    gfx.rrect(box.x, box.y, box.w, box.h, radius, fill)
    gfx.ring(box.x, box.y, box.w, box.h, radius, 4, border)
    font_size = font_size or 24
    gfx.text(
        box.x + math.floor(box.w / 2),
        box.y + math.floor((box.h - font_size * 1.15) / 2),
        label,
        font_size,
        true,
        foreground,
        1,
        box.w - 24
    )
end

local function draw_win_overlay()
    local record = ensure_record(current_level)
    draw_card(ui.overlay, 20, G.PAPER, G.INK, 5)
    gfx.text(
        ui.overlay.x + math.floor(ui.overlay.w / 2),
        ui.overlay.y + 24,
        L("过关！", "LEVEL CLEAR!"),
        44,
        true,
        G.INK,
        1,
        ui.overlay.w - 44
    )
    gfx.text(
        ui.overlay.x + math.floor(ui.overlay.w / 2),
        ui.overlay.y + 86,
        L(
            tostring(moves) .. " 步  ·  " .. tostring(pushes) .. " 次推动",
            tostring(moves) .. " moves  ·  " .. tostring(pushes) .. " pushes"
        ),
        23,
        true,
        G.INK,
        1,
        ui.overlay.w - 44
    )
    gfx.text(
        ui.overlay.x + math.floor(ui.overlay.w / 2),
        ui.overlay.y + 122,
        record.best.moves > 0
            and L(
                "最佳纪录  " .. tostring(record.best.moves) .. " 步",
                "Best  " .. tostring(record.best.moves) .. " moves"
            )
            or L("完成本关", "Level complete"),
        18,
        false,
        G.MUTED,
        1,
        ui.overlay.w - 44
    )
    local pip_size = total_targets >= 5 and 26 or 32
    local pip_gap = total_targets >= 5 and 6 or 10
    local pip_total = total_targets * pip_size + (total_targets - 1) * pip_gap
    local pip_x = ui.overlay.x + math.floor((ui.overlay.w - pip_total) / 2)
    draw_progress_pips(
        {x = pip_x, y = ui.overlay.y + 154},
        solved_count(),
        total_targets,
        pip_size,
        pip_gap
    )
    draw_pill_button(
        ui.win_undo,
        L("撤销一步", "Undo"),
        false,
        #undo_stack == 0,
        21
    )
    draw_pill_button(
        ui.win_restart,
        L("重玩本关", "Replay"),
        false,
        false,
        21
    )
    draw_pill_button(
        ui.win_next,
        current_level < LEVEL_COUNT and L("下一关", "Next") or L("返回选关", "Levels"),
        true,
        false,
        21
    )
end

local function level_palette(index, highlighted)
    local tier = LEVELS[index].tier
    if highlighted then
        return {
            fill = G.INK,
            border = G.INK,
            primary = G.PAPER,
            secondary = G.SURFACE,
            tag = G.SURFACE,
            pip_on = G.PAPER,
            pip_off = G.MUTED,
        }
    end
    if tier == 3 then
        return {
            fill = G.MUTED,
            border = G.INK,
            primary = G.PAPER,
            secondary = G.SURFACE,
            tag = G.SURFACE,
            pip_on = G.PAPER,
            pip_off = G.SURFACE,
        }
    end
    if tier == 2 then
        return {
            fill = G.SURFACE,
            border = G.INK,
            primary = G.INK,
            secondary = G.MUTED,
            tag = G.MUTED,
            pip_on = G.INK,
            pip_off = G.PAPER,
        }
    end
    return {
        fill = G.PAPER,
        border = G.INK,
        primary = G.INK,
        secondary = G.MUTED,
        tag = G.MUTED,
        pip_on = G.INK,
        pip_off = G.LINE,
    }
end

local function draw_check_badge(left, top, size, foreground, background, border)
    gfx.rrect(left, top, size, size, 6, background)
    gfx.ring(left, top, size, size, 6, 3, border)
    local stroke = math.max(3, math.floor(size * 0.12))
    gfx.line(
        left + math.floor(size * 0.24),
        top + math.floor(size * 0.52),
        left + math.floor(size * 0.43),
        top + math.floor(size * 0.72),
        stroke,
        foreground
    )
    gfx.line(
        left + math.floor(size * 0.43),
        top + math.floor(size * 0.72),
        left + math.floor(size * 0.80),
        top + math.floor(size * 0.29),
        stroke,
        foreground
    )
end

local function draw_exit_button(box)
    draw_card(box, 16, G.SURFACE, G.INK, 3)
    local door_left = box.x + math.floor(box.w * 0.29)
    local door_top = box.y + math.floor(box.h * 0.24)
    local door_width = math.floor(box.w * 0.30)
    local door_height = math.floor(box.h * 0.48)
    local arrow_y = box.y + math.floor(box.h * 0.50)
    local arrow_start = door_left + math.floor(door_width * 0.25)
    local arrow_end = door_left + math.floor(door_width * 1.15)
    gfx.rrect(door_left, door_top, door_width, door_height, 3, G.SURFACE)
    gfx.ring(door_left, door_top, door_width, door_height, 3, 4, G.INK)
    gfx.line(arrow_start, arrow_y, arrow_end, arrow_y, 4, G.INK)
    gfx.line(arrow_end - 7, arrow_y - 7, arrow_end, arrow_y, 4, G.INK)
    gfx.line(arrow_end - 7, arrow_y + 7, arrow_end, arrow_y, 4, G.INK)
end

local function draw_select_header()
    gfx.text(
        ui.title_x,
        ui.title_y,
        L("推箱子", "SOKOBAN"),
        ui.header_title_size,
        true,
        G.INK,
        0,
        ui.badge.x - ui.title_x - 14
    )
    gfx.text(
        ui.subtitle_x,
        ui.subtitle_y,
        "SOKOBAN  /  SELECT",
        13,
        true,
        G.MUTED,
        0,
        ui.badge.x - ui.subtitle_x - 14
    )

    draw_card(ui.badge, 12, G.PAPER, G.INK, 4)
    gfx.line(
        ui.badge.x + ui.badge.w - 30,
        ui.badge.y + 25,
        ui.badge.x + ui.badge.w - 23,
        ui.badge.y + 32,
        4,
        G.MUTED
    )
    gfx.line(
        ui.badge.x + ui.badge.w - 23,
        ui.badge.y + 32,
        ui.badge.x + ui.badge.w - 30,
        ui.badge.y + 39,
        4,
        G.MUTED
    )
    gfx.text(
        ui.badge.x + 18,
        ui.badge.y + 8,
        series_title(active_series),
        21,
        true,
        G.INK,
        0,
        ui.badge.w - 56
    )
    gfx.text(
        ui.badge.x + 18,
        ui.badge.y + 36,
        series_tier_summary(active_series),
        is_zh and 15 or 14,
        false,
        G.MUTED,
        0,
        ui.badge.w - 56
    )

    draw_exit_button(ui.exit_button)
    local target_index = continue_target()
    draw_stat_card(
        ui.stats[1],
        L("已完成", "DONE"),
        tostring(completed_count()) .. " / " .. tostring(LEVEL_COUNT)
    )
    draw_stat_card(
        ui.stats[2],
        L("当前", "CURRENT"),
        string.format("%02d", target_index)
    )
    draw_stat_card(
        ui.stats[3],
        L("最佳合计", "BEST TOTAL"),
        tostring(best_total()) .. L(" 步", " mv")
    )
    gfx.line(ui.divider_left, ui.divider_y, ui.divider_right, ui.divider_y, 4, G.INK)
end

local function draw_select_hero()
    local target_index, action = continue_target()
    local record = ensure_record(target_index)
    local parsed = get_active_level(target_index)
    local landscape = W > H
    local hero = ui.hero
    draw_card(hero, 14, G.SURFACE, G.INK, 4)
    gfx.text(
        hero.x + 24,
        hero.y + (landscape and 14 or 12),
        L("继续游戏", "CONTINUE"),
        17,
        true,
        G.MUTED,
        0,
        hero.w - 48
    )
    gfx.text(
        hero.x + 24,
        hero.y + (landscape and 38 or 34),
        string.format("%02d", target_index),
        landscape and 60 or 48,
        true,
        G.INK,
        0,
        110
    )
    local detail_x = landscape and hero.x + 24 or hero.x + 108
    gfx.text(
        detail_x,
        hero.y + (landscape and 108 or 32),
        L(LEVELS[target_index].name_zh, LEVELS[target_index].name_en),
        landscape and 26 or 24,
        true,
        G.INK,
        0,
        hero.w - (landscape and 48 or 132)
    )

    local status_text
    local detail_text
    if record.state then
        status_text = L(
            tostring(record.state.solved) .. " / " .. tostring(parsed.boxes) .. " 箱归位",
            tostring(record.state.solved) .. " / " .. tostring(parsed.boxes) .. " crates"
        )
        detail_text = L(
            "已走 " .. tostring(record.state.moves) .. " 步",
            tostring(record.state.moves) .. " moves"
        )
    elseif record.completed then
        status_text = L("已完成", "Complete")
        detail_text = record.best.moves > 0
            and L("最佳 " .. tostring(record.best.moves) .. " 步", "Best " .. tostring(record.best.moves) .. " moves")
            or L("可以重玩", "Ready to replay")
    else
        status_text = L("未开始", "Not started")
        detail_text = L(tostring(parsed.boxes) .. " 个箱子", tostring(parsed.boxes) .. " crates")
    end
    gfx.text(
        detail_x,
        hero.y + (landscape and 148 or 68),
        status_text,
        landscape and 19 or 17,
        true,
        G.INK,
        0,
        hero.w - (landscape and 48 or 132)
    )
    gfx.text(
        detail_x,
        hero.y + (landscape and 176 or 94),
        detail_text,
        landscape and 17 or 16,
        false,
        G.MUTED,
        0,
        hero.w - (landscape and 48 or 132)
    )

    if landscape then
        local solved = record.state and record.state.solved
            or (record.completed and parsed.boxes or 0)
        local pip_size = parsed.boxes >= 5 and 24 or 28
        local pip_gap = parsed.boxes >= 5 and 6 or 8
        draw_progress_pips(
            {x = hero.x + 24, y = hero.y + 212},
            solved,
            parsed.boxes,
            pip_size,
            pip_gap
        )
        local icon_size = 112
        local icon_x = hero.x + math.floor((hero.w - icon_size) / 2)
        local icon_y = hero.y + 300
        draw_floor_tile(icon_x, icon_y, icon_size)
        draw_target(icon_x, icon_y, icon_size)
        draw_crate(icon_x, icon_y, icon_size, record.completed)
    end

    local action_label
    if action == "continue" then
        action_label = L(
            "继续 第 " .. string.format("%02d", target_index) .. " 关",
            "Continue " .. string.format("%02d", target_index)
        )
    elseif action == "replay" then
        action_label = L(
            "重玩 第 " .. string.format("%02d", target_index) .. " 关",
            "Replay " .. string.format("%02d", target_index)
        )
    else
        action_label = L(
            "开始 第 " .. string.format("%02d", target_index) .. " 关",
            "Start " .. string.format("%02d", target_index)
        )
    end
    draw_pill_button(ui.continue_button, action_label, true, false, 24)
end

local function draw_level_card(box, index, compact)
    local record = ensure_record(index)
    local parsed = get_active_level(index)
    local palette = level_palette(index, index == last_level)
    local tier = LEVELS[index].tier
    local tier_label = series_tier_label(active_series, tier)

    draw_card(box, 12, palette.fill, palette.border, 3)
    gfx.text(
        box.x + 14,
        box.y + (compact and 10 or 12),
        tier_label,
        compact and 13 or 14,
        true,
        palette.tag,
        0,
        box.w - 90
    )
    gfx.text(
        box.x + 14,
        box.y + (compact and 30 or 34),
        string.format("%02d", index),
        compact and 42 or 46,
        true,
        palette.primary,
        0,
        box.w - 28
    )
    gfx.text(
        box.x + 14,
        box.y + (compact and 78 or 88),
        L(LEVELS[index].name_zh, LEVELS[index].name_en),
        compact and 17 or 19,
        true,
        palette.primary,
        0,
        box.w - 28
    )

    local footer_top = box.y + box.h - (compact and 30 or 32)
    local footer_text
    if record.state and not record.completed then
        local pill_width = compact and 50 or 54
        local pill_height = compact and 22 or 24
        local pill_x = box.x + box.w - pill_width - 12
        local pill_y = box.y + 11
        local pill_fill = index == last_level and G.PAPER or G.INK
        local pill_text = index == last_level and G.INK or G.PAPER
        gfx.rrect(pill_x, pill_y, pill_width, pill_height, 11, pill_fill)
        gfx.ring(pill_x, pill_y, pill_width, pill_height, 11, 2, pill_fill)
        gfx.text(
            pill_x + math.floor(pill_width / 2),
            pill_y + 3,
            L("继续", "GO"),
            13,
            true,
            pill_text,
            1,
            pill_width - 8
        )
        footer_text = tostring(record.state.moves) .. L("步 · ", " · ")
            .. tostring(record.state.solved) .. "/" .. tostring(parsed.boxes)
    elseif record.completed then
        local check_size = compact and 26 or 28
        local check_left = box.x + box.w - check_size - 12
        local check_top = box.y + 11
        if index == last_level then
            draw_check_badge(check_left, check_top, check_size, G.INK, G.PAPER, G.PAPER)
        else
            draw_check_badge(check_left, check_top, check_size, G.PAPER, G.INK, G.INK)
        end
        footer_text = record.best.moves > 0
            and L(
                "最佳 " .. tostring(record.best.moves) .. " 步",
                "Best " .. tostring(record.best.moves)
            )
            or L("已完成", "Complete")
    else
        footer_text = L("未开始", "Not started")
    end
    gfx.text(
        box.x + 14,
        footer_top,
        footer_text,
        compact and 14 or 15,
        record.state and not record.completed,
        record.state and not record.completed and palette.primary or palette.secondary,
        0,
        box.w - 66
    )

    local pip_size = compact and 6 or 7
    local pip_gap = 4
    local pip_total = pip_size * 3 + pip_gap * 2
    local pip_y = footer_top + (compact and 5 or 6)
    for pip_index = 1, 3 do
        gfx.fill(
            box.x + box.w - 14 - pip_total + (pip_index - 1) * (pip_size + pip_gap),
            pip_y,
            pip_size,
            pip_size,
            pip_index <= tier and palette.pip_on or palette.pip_off
        )
    end
end

local function draw_select_footer()
    gfx.text(
        ui.footer_x,
        ui.footer_y,
        L(
            "点击关卡开始  ·  每关自动保存进度",
            "Tap a level  ·  progress saves per level"
        ),
        ui.footer_size,
        false,
        G.MUTED,
        0,
        ui.footer_right - ui.footer_x - 100
    )
    gfx.text(
        ui.footer_right,
        ui.footer_y,
        tostring(completed_count()) .. " / " .. tostring(LEVEL_COUNT),
        ui.footer_size - 1,
        false,
        G.MUTED,
        2,
        100
    )
end

local function draw_select()
    draw_select_header()
    draw_select_hero()
    for index = 1, LEVEL_COUNT do
        local box = ui.level_cards[index]
        draw_level_card(box, index, box.h < 180)
    end
    draw_select_footer()
end

local function draw_back_button(box)
    draw_card(box, 16, G.SURFACE, G.INK, 3)
    local center_x = box.x + math.floor(box.w / 2)
    local center_y = box.y + math.floor(box.h / 2)
    gfx.line(center_x + 10, center_y - 14, center_x - 6, center_y, 5, G.INK)
    gfx.line(center_x - 6, center_y, center_x + 10, center_y + 14, 5, G.INK)
end

local function draw_series_header()
    gfx.text(
        ui.title_x,
        ui.title_y,
        L("推箱子", "SOKOBAN"),
        ui.header_title_size,
        true,
        G.INK,
        0,
        ui.badge.x - ui.title_x - 14
    )
    gfx.text(
        ui.subtitle_x,
        ui.subtitle_y,
        "SOKOBAN  /  SERIES",
        13,
        true,
        G.MUTED,
        0,
        ui.badge.x - ui.subtitle_x - 14
    )
    draw_card(ui.badge, 12, G.PAPER, G.INK, 4)
    gfx.text(
        ui.badge.x + 18,
        ui.badge.y + 8,
        L("选择系列", "SERIES"),
        21,
        true,
        G.INK,
        0,
        ui.badge.w - 36
    )
    gfx.text(
        ui.badge.x + 18,
        ui.badge.y + 36,
        L("进度按系列独立保存", "Progress is saved per series"),
        15,
        false,
        G.MUTED,
        0,
        ui.badge.w - 36
    )
    draw_back_button(ui.back_button)
    draw_stat_card(
        ui.stats[1],
        L("已完成", "DONE"),
        tostring(total_completed()) .. " / " .. tostring(total_levels())
    )
    draw_stat_card(
        ui.stats[2],
        L("当前系列", "CURRENT"),
        L(active_series.short_zh, active_series.short_en)
    )
    draw_stat_card(
        ui.stats[3],
        L("系列数", "SERIES"),
        tostring(#SERIES_ORDER)
    )
    gfx.line(ui.divider_left, ui.divider_y, ui.divider_right, ui.divider_y, 4, G.INK)
end

local function draw_series_icon(series_id, x, y, size)
    local gap = math.max(5, math.floor(size * 0.08))
    local tile_size = math.floor((size - gap) / 2)
    local tile_y = y + math.floor((size - tile_size) / 2)
    if series_id == "warehouse" then
        draw_floor_tile(x, y, size)
        draw_target(x, y, size, 1)
        draw_crate(x, y, size, true)
    elseif series_id == "factory" then
        draw_conveyor_tile(x, tile_y, tile_size, "right")
        draw_floor_tile(x + tile_size + gap, tile_y, tile_size)
        draw_crate(x + tile_size + gap, tile_y, tile_size, false)
    elseif series_id == "gate" then
        draw_floor_tile(x, tile_y, tile_size)
        draw_pressure_plate(x, tile_y, tile_size, 1, true)
        draw_floor_tile(x + tile_size + gap, tile_y, tile_size)
        draw_gate(x + tile_size + gap, tile_y, tile_size, 1, false)
    else
        draw_floor_tile(x, tile_y, tile_size)
        draw_crate(x, tile_y, tile_size, false, 2)
        draw_floor_tile(x + tile_size + gap, tile_y, tile_size)
        draw_crate(x + tile_size + gap, tile_y, tile_size, false, 3)
    end
end

local function draw_series_card(box, series_id, highlighted)
    local series = SERIES[series_id]
    local count = #series.levels
    local completed = series_completed_count(series_id)
    local best = series_best_total(series_id)
    local has_progress = series_has_progress(series_id)
    local compact = box.h < 240
    local fill = highlighted and G.SURFACE or G.PAPER
    draw_card(box, 14, fill, G.INK, 4)

    local icon_size = compact and 80 or 88
    local icon_x = box.x + 18
    local icon_y = box.y + math.floor((box.h - icon_size) / 2)
    draw_series_icon(series_id, icon_x, icon_y, icon_size)

    local middle_x = box.x + 126
    local right_width = 150
    local right_x = box.x + box.w - 18 - right_width
    local middle_width = right_x - middle_x - 12
    local top = box.y + (compact and 10 or 15)

    if highlighted then
        gfx.text(
            middle_x,
            top,
            L("当前系列", "CURRENT SERIES"),
            12,
            true,
            G.MUTED,
            0,
            middle_width
        )
    elseif has_progress then
        gfx.text(
            middle_x,
            top,
            L("已有进度", "IN PROGRESS"),
            12,
            true,
            G.MUTED,
            0,
            middle_width
        )
    else
        gfx.rrect(middle_x, top - 2, 68, 20, 10, G.INK)
        gfx.ring(middle_x, top - 2, 68, 20, 10, 2, G.INK)
        gfx.text(
            middle_x + 34,
            top + 1,
            L("新系列", "NEW"),
            12,
            true,
            G.PAPER,
            1,
            58
        )
    end

    local title_size = is_zh and 28 or 22
    gfx.text(
        middle_x,
        top + 16,
        L(series.name_zh, series.name_en),
        title_size,
        true,
        G.INK,
        0,
        middle_width
    )
    local subtitle = is_zh
        and (series.name_en .. "  ·  " .. tostring(count) .. " 关")
        or (series.name_en .. "  ·  " .. tostring(count) .. " LEVELS")
    gfx.text(
        middle_x,
        top + 50,
        subtitle,
        12,
        true,
        G.MUTED,
        0,
        middle_width
    )
    gfx.text(
        middle_x,
        top + 67,
        series_tier_summary(series),
        13,
        true,
        G.INK,
        0,
        middle_width
    )
    gfx.text(
        middle_x,
        top + 85,
        L(series.hint_zh, series.hint_en),
        12,
        false,
        G.MUTED,
        0,
        middle_width
    )

    local progress_text
    if completed == 0 and not has_progress then
        progress_text = L("尚未开始", "NOT STARTED")
    elseif completed == 0 then
        progress_text = L(
            "进行中  0 / " .. tostring(count),
            "IN PROGRESS  0 / " .. tostring(count)
        )
    else
        progress_text = L(
            "已完成  " .. tostring(completed) .. " / " .. tostring(count),
            "COMPLETED  " .. tostring(completed) .. " / " .. tostring(count)
        )
    end
    gfx.text(
        middle_x,
        top + 105,
        progress_text,
        15,
        true,
        G.INK,
        0,
        middle_width
    )

    local pip_size = compact and 18 or 15
    local pip_gap = compact and 5 or 4
    local pip_y = top + 130
    for index = 1, count do
        local pip_x = middle_x + (index - 1) * (pip_size + pip_gap)
        if index <= completed then
            draw_check_badge(pip_x, pip_y, pip_size, G.PAPER, G.INK, G.INK)
        else
            gfx.rrect(pip_x, pip_y, pip_size, pip_size, 4, G.PAPER)
            gfx.ring(pip_x, pip_y, pip_size, pip_size, 4, 2, G.INK)
        end
    end
    gfx.text(
        middle_x,
        top + 155,
        best > 0
            and L(
                "最佳合计  " .. tostring(best) .. " 步",
                "BEST TOTAL  " .. tostring(best) .. " moves"
            )
            or L("最佳合计  --", "BEST TOTAL  --"),
        12,
        true,
        G.MUTED,
        0,
        middle_width
    )

    local percent = math.floor(completed * 100 / count + 0.5)
    gfx.text(
        right_x,
        top + 2,
        tostring(percent) .. "%",
        38,
        true,
        G.INK,
        0,
        right_width
    )
    gfx.text(
        right_x,
        top + 48,
        L("完成度", "COMPLETE"),
        12,
        true,
        G.MUTED,
        0,
        right_width
    )

    local action
    if highlighted then
        action = L("进入 " .. series.name_zh, "Enter")
    elseif has_progress then
        action = L("进入 " .. series.name_zh, "Open")
    else
        action = L("开始 " .. series.name_zh, "Start")
    end
    local button = {
        x = right_x,
        y = box.y + box.h - 56,
        w = right_width,
        h = 42,
    }
    draw_pill_button(button, action, not highlighted, false, 17)
end

local function draw_series_footer()
    gfx.text(
        ui.footer_x,
        ui.footer_y,
        L(
            "点击系列卡片切换  ·  进度与最佳记录按系列独立保存",
            "Tap a series  ·  progress and bests are saved separately"
        ),
        ui.footer_size,
        false,
        G.MUTED,
        0,
        ui.footer_right - ui.footer_x - 120
    )
    gfx.text(
        ui.footer_right,
        ui.footer_y,
        L(
            tostring(#SERIES_ORDER) .. " 个系列",
            tostring(#SERIES_ORDER) .. " SERIES"
        ),
        ui.footer_size - 1,
        false,
        G.MUTED,
        2,
        110
    )
end

local function draw_series()
    stash_active_series()
    draw_series_header()
    for _, card in ipairs(ui.series_cards) do
        draw_series_card(card, card.id, card.id == active_series_id)
    end
    draw_series_footer()
end

local function is_landscape()
    return W > H
end

local function left_soft_key()
    return is_landscape() and 2 or 0
end

local function right_soft_key()
    return is_landscape() and 0 or 2
end

local function set_soft_keys(left_label, right_label)
    if not sys.keys then
        return
    end
    if is_landscape() then
        pcall(sys.keys, right_label, left_label)
    else
        pcall(sys.keys, left_label, right_label)
    end
end

local function update_keys()
    if screen == "series" then
        set_soft_keys(L("返回", "Back"), L("进入", "Enter"))
        return
    end
    if screen == "select" then
        local _, action = continue_target()
        local action_label = L("开始", "Start")
        if action == "continue" then
            action_label = L("继续", "Continue")
        elseif action == "replay" then
            action_label = L("重玩", "Replay")
        end
        set_soft_keys(L("退出", "Exit"), action_label)
        return
    end
    local right_label = L("撤销", "Undo")
    if won then
        right_label = current_level < LEVEL_COUNT
            and L("下一关", "Next")
            or L("选关", "Levels")
    end
    set_soft_keys(L("选关", "Levels"), right_label)
end

local function draw_all()
    layout()
    gfx.clear(G.PAPER)
    if screen == "series" then
        draw_series()
    elseif screen == "select" then
        draw_select()
    else
        draw_header()
        draw_stats()
        draw_board()
        draw_mission()
        draw_controls()
        draw_footer()
        if won then
            draw_win_overlay()
        end
    end
    update_keys()
end

local function expand_rect(box, padding)
    return {
        x = box.x - padding,
        y = box.y - padding,
        w = box.w + padding * 2,
        h = box.h + padding * 2,
    }
end

local function clip_rect(box)
    local x = math.max(0, math.floor(box.x))
    local y = math.max(0, math.floor(box.y))
    local right = math.min(W, math.ceil(box.x + box.w))
    local bottom = math.min(H, math.ceil(box.y + box.h))
    if right <= x or bottom <= y then
        return nil
    end
    return {x = x, y = y, w = right - x, h = bottom - y}
end

local function flush_fast(box)
    local clipped = clip_rect(box)
    if clipped then
        gfx.flush("fast", clipped.x, clipped.y, clipped.w, clipped.h)
    end
end

local function snapshot_state()
    return {
        player = player,
        crates = clone_map(crates),
        solved = solved_count(),
        won = won,
    }
end

local function occupant(index, crate_map, player_index)
    if crate_map[index] then
        return 1
    end
    if player_index == index then
        return 2
    end
    return 0
end

local function board_change_rect(before, after)
    local min_x
    local min_y
    local max_x
    local max_y
    for index = 1, grid_width * grid_height do
        local changed = occupant(index, before.crates, before.player)
            ~= occupant(index, after.crates, after.player)
        local group = gates[index]
        if not changed and group then
            changed = gate_open_for(index, group, before.crates, before.player)
                ~= gate_open_for(index, group, after.crates, after.player)
        end
        if changed then
            local row, column = position_of(index)
            local x = ui.grid.x + (column - 1) * (cell + tile_gap)
            local y = ui.grid.y + (row - 1) * (cell + tile_gap)
            min_x = min_x and math.min(min_x, x) or x
            min_y = min_y and math.min(min_y, y) or y
            max_x = max_x and math.max(max_x, x + cell) or x + cell
            max_y = max_y and math.max(max_y, y + cell) or y + cell
        end
    end
    if not min_x then
        return nil
    end
    return {
        x = min_x - tile_gap,
        y = min_y - tile_gap,
        w = max_x - min_x + tile_gap * 2,
        h = max_y - min_y + tile_gap * 2,
    }
end

local function move_player(direction)
    local row, column = position_of(player)
    local row_delta, column_delta = direction_delta(direction)
    if row_delta == 0 and column_delta == 0 then
        return false
    end

    local next_row = row + row_delta
    local next_column = column + column_delta
    if next_row < 1 or next_row > grid_height
        or next_column < 1 or next_column > grid_width then
        return false
    end
    local next_index = index_of(next_row, next_column)
    if entry_blocked(next_index, crates, player) then
        return false
    end

    local crate_destination = nil
    local moved_crate = nil
    if crates[next_index] then
        moved_crate = crates[next_index]
        local beyond_row = next_row + row_delta
        local beyond_column = next_column + column_delta
        if beyond_row < 1 or beyond_row > grid_height
            or beyond_column < 1 or beyond_column > grid_width then
            return false
        end
        local beyond_index = index_of(beyond_row, beyond_column)
        if entry_blocked(beyond_index, crates, player) or crates[beyond_index] then
            return false
        end
        crate_destination = beyond_index
        local conveyor_direction = conveyors[beyond_index]
        if conveyor_direction then
            local slide_row_delta, slide_column_delta =
                direction_delta(conveyor_direction)
            local slide_row = beyond_row + slide_row_delta
            local slide_column = beyond_column + slide_column_delta
            if slide_row >= 1 and slide_row <= grid_height
                and slide_column >= 1 and slide_column <= grid_width then
                local slide_index = index_of(slide_row, slide_column)
                if not entry_blocked(slide_index, crates, player)
                    and not crates[slide_index]
                    and slide_index ~= next_index then
                    crate_destination = slide_index
                end
            end
        end
    end

    undo_stack[#undo_stack + 1] = {
        player = player,
        crates = clone_map(crates),
        moves = moves,
        pushes = pushes,
        won = won,
    }
    if #undo_stack > MAX_UNDO then
        table.remove(undo_stack, 1)
    end

    if crate_destination then
        crates[next_index] = nil
        crates[crate_destination] = moved_crate
        pushes = pushes + 1
    end
    player = next_index
    moves = moves + 1
    won = is_solved()
    return true
end

local function perform_move(direction)
    if won then
        return
    end
    local before = snapshot_state()
    local had_undo = #undo_stack > 0
    if not move_player(direction) then
        return
    end
    local after = snapshot_state()
    if won then
        complete_current_level()
    end
    mark_dirty()
    if won then
        save_state(true)
    else
        maybe_save()
    end
    draw_all()
    actions_since_full = actions_since_full + 1

    if won then
        actions_since_full = 0
        gfx.flush("page")
        play_win_sound()
        return
    end
    if actions_since_full >= FULL_REFRESH_AFTER then
        actions_since_full = 0
        gfx.flush("full")
        return
    end

    local changed = board_change_rect(before, after)
    if changed then
        flush_fast(changed)
    end
    flush_fast(ui.stats_region)
    if before.solved ~= after.solved then
        flush_fast(expand_rect(ui.mission, 2))
    end
    if not had_undo and #undo_stack > 0 then
        flush_fast(expand_rect(ui.undo_button, 2))
    end
end

local function perform_undo(from_overlay)
    if #undo_stack == 0 or (won and not from_overlay) then
        return
    end
    stop_sound()
    local before = snapshot_state()
    local entry = table.remove(undo_stack)
    player = entry.player
    crates = clone_map(entry.crates)
    moves = entry.moves
    pushes = entry.pushes
    won = entry.won
    local after = snapshot_state()
    mark_dirty()
    maybe_save()
    draw_all()
    actions_since_full = actions_since_full + 1

    if before.won then
        actions_since_full = 0
        gfx.flush("page")
        return
    end
    if actions_since_full >= FULL_REFRESH_AFTER then
        actions_since_full = 0
        gfx.flush("full")
        return
    end

    local changed = board_change_rect(before, after)
    if changed then
        flush_fast(changed)
    end
    flush_fast(ui.stats_region)
    if before.solved ~= after.solved then
        flush_fast(expand_rect(ui.mission, 2))
    end
    if #undo_stack == 0 then
        flush_fast(expand_rect(ui.undo_button, 2))
    end
end

local function restart_level()
    stop_sound()
    reset_state()
    mark_dirty()
    save_state(false)
    draw_all()
    gfx.flush("page")
end

local function select_level(index)
    local target = valid_level_index(index)
    if not target then
        return
    end
    stop_sound()
    if screen == "game" then
        save_state()
    end

    current_level = target
    level_definition = LEVELS[target]
    if last_level ~= target then
        last_level = target
        mark_dirty()
    end
    reset_state()

    local record = ensure_record(target)
    if record.completed then
        record.state = nil
    elseif record.state then
        apply_state(record.state)
        if won then
            record.completed = true
            record.state = nil
            update_record_best(record, moves, pushes)
            mark_dirty()
            reset_state()
        end
    end

    undo_stack = {}
    actions_since_full = 0
    screen = "game"
    press_id = nil
    swipe_from = nil
    save_state()
    draw_all()
    gfx.flush("page")
end

local function open_select()
    stop_sound()
    if screen == "game" then
        save_state()
    end
    screen = "select"
    press_id = nil
    swipe_from = nil
    draw_all()
    gfx.flush("page")
end

local function open_series()
    stop_sound()
    if screen == "game" then
        save_state()
    end
    stash_active_series()
    screen = "series"
    press_id = nil
    swipe_from = nil
    draw_all()
    gfx.flush("page")
end

local function select_series(series_id)
    if not SERIES[series_id] then
        return
    end
    stop_sound()
    if screen == "game" then
        save_state()
    end
    stash_active_series()
    local previous_series = active_series_id
    bind_active_series(series_id)
    current_level = last_level
    level_definition = LEVELS[current_level]
    reset_state()
    undo_stack = {}
    actions_since_full = 0
    screen = "select"
    press_id = nil
    swipe_from = nil
    if previous_series ~= series_id then
        mark_dirty()
    end
    save_state()
    draw_all()
    gfx.flush("page")
end

local function next_level()
    if current_level < LEVEL_COUNT then
        select_level(current_level + 1)
    else
        open_select()
    end
end

local leave_app

local function activate(id)
    if id == "series_back" then
        open_select()
    elseif type(id) == "string" and id:sub(1, 7) == "series_" then
        select_series(id:sub(8))
    elseif id == "select_exit" then
        leave_app()
    elseif id == "select_continue" then
        local target = continue_target()
        select_level(target)
    elseif type(id) == "string" and id:sub(1, 6) == "level_" then
        select_level(tonumber(id:sub(7)))
    elseif id == "open_series" then
        open_series()
    elseif id == "open_select" then
        open_select()
    elseif id == "win_restart" then
        restart_level()
    elseif id == "win_undo" then
        perform_undo(true)
    elseif id == "win_next" then
        next_level()
    elseif won then
        return
    elseif id == "restart" then
        restart_level()
    elseif id == "undo" then
        perform_undo(false)
    elseif id == "up" or id == "down" or id == "left" or id == "right" then
        perform_move(id)
    end
end

local function gesture_fallback(direction)
    if screen ~= "game" or won then
        return
    end
    local now_ms = current_ms()
    if now_ms > 0 then
        if now_ms - last_raw_ms < 120 or now_ms - last_fallback_ms < 120 then
            return
        end
        last_fallback_ms = now_ms
    end
    perform_move(direction)
end

leave_app = function()
    save_state()
    stop_sound()
    if sys.exit then
        sys.exit()
    end
end

function on_init()
    load_state()
    save_dirty = false
    save_dirty_at = nil
    save_dirty_count = 0
    current_level = last_level
    level_definition = LEVELS[current_level]
    reset_state()
    screen = "select"
    press_id = nil
    swipe_from = nil
    layout()
    update_keys()
end

function on_draw()
    draw_all()
end

function on_exit()
    save_state()
    stop_sound()
end

function on_wake()
    draw_all()
    gfx.flush("page")
end

function on_key(key)
    layout()
    if screen == "series" then
        if key == left_soft_key() then
            open_select()
        elseif key == right_soft_key() then
            select_series(active_series_id)
        end
        return
    end

    if screen == "select" then
        if key == left_soft_key() then
            leave_app()
        elseif key == right_soft_key() then
            select_level(continue_target())
        end
        return
    end

    if key == left_soft_key() then
        open_select()
    elseif key == right_soft_key() then
        if won then
            next_level()
        else
            perform_undo(false)
        end
    end
end

function on_touch(ev, x, y)
    layout()
    if ev == "down" then
        press_id = hit_at(x, y)
        swipe_from = nil
        if not press_id and screen == "game" and not won then
            swipe_from = {x = x, y = y}
        end
    elseif ev == "up" then
        local pressed = press_id
        press_id = nil
        if pressed then
            swipe_from = nil
            if hit_at(x, y) == pressed then
                activate(pressed)
            end
            return
        end
        local start = swipe_from
        swipe_from = nil
        if not start or screen ~= "game" or won then
            return
        end
        local delta_x = x - start.x
        local delta_y = y - start.y
        local abs_x = math.abs(delta_x)
        local abs_y = math.abs(delta_y)
        local threshold = math.max(28, cell * 0.22)
        if abs_x < threshold and abs_y < threshold then
            return
        end
        local now_ms = current_ms()
        if now_ms > 0
            and (now_ms - last_fallback_ms < 120 or now_ms - last_raw_ms < 120) then
            return
        end
        last_raw_ms = now_ms
        if abs_x >= abs_y then
            perform_move(delta_x > 0 and "right" or "left")
        else
            perform_move(delta_y > 0 and "down" or "up")
        end
    end
end

function on_swipe(dir)
    if type(dir) ~= "number" then
        return
    end
    gesture_fallback(dir < 0 and "right" or "left")
end

function on_vswipe(dir)
    if type(dir) ~= "number" then
        return
    end
    gesture_fallback(dir < 0 and "up" or "down")
end
