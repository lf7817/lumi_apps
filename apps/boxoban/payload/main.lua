local raw_gfx = gfx
local floor = math.floor

local function gfx_opt_round(value)
    if value == nil then
        return nil
    end
    return floor(value + 0.5)
end

local gfx = {
    G = raw_gfx.G,
    size = function()
        local width, height = raw_gfx.size()
        return floor(width + 0.5), floor(height + 0.5)
    end,
    clear = function(color)
        if color == nil then
            return raw_gfx.clear()
        end
        return raw_gfx.clear(floor(color + 0.5))
    end,
    fill = function(x, y, width, height, color)
        return raw_gfx.fill(
            floor(x + 0.5),
            floor(y + 0.5),
            floor(width + 0.5),
            floor(height + 0.5),
            color
        )
    end,
    rrect = function(x, y, width, height, radius, color)
        return raw_gfx.rrect(
            floor(x + 0.5),
            floor(y + 0.5),
            floor(width + 0.5),
            floor(height + 0.5),
            floor(radius + 0.5),
            color
        )
    end,
    ring = function(x, y, width, height, radius, stroke, color)
        return raw_gfx.ring(
            floor(x + 0.5),
            floor(y + 0.5),
            floor(width + 0.5),
            floor(height + 0.5),
            floor(radius + 0.5),
            gfx_opt_round(stroke),
            color
        )
    end,
    line = function(x1, y1, x2, y2, stroke, color)
        return raw_gfx.line(
            floor(x1 + 0.5),
            floor(y1 + 0.5),
            floor(x2 + 0.5),
            floor(y2 + 0.5),
            gfx_opt_round(stroke),
            color
        )
    end,
    circle = function(cx, cy, radius, color)
        return raw_gfx.circle(
            floor(cx + 0.5),
            floor(cy + 0.5),
            floor(radius + 0.5),
            color
        )
    end,
    text = function(x, y, content, size, bold, color, align, max_width)
        local ix = floor(x + 0.5)
        local iy = floor(y + 0.5)
        local isize = gfx_opt_round(size)
        if max_width ~= nil then
            return raw_gfx.text(
                ix,
                iy,
                content,
                isize,
                bold,
                color,
                floor((align or 0) + 0.5),
                floor(max_width + 0.5)
            )
        elseif align ~= nil then
            return raw_gfx.text(
                ix,
                iy,
                content,
                isize,
                bold,
                color,
                floor(align + 0.5)
            )
        end
        return raw_gfx.text(ix, iy, content, isize, bold, color)
    end,
    flush = function(mode, x, y, width, height)
        if x == nil then
            return raw_gfx.flush(mode)
        end
        return raw_gfx.flush(
            mode,
            floor(x + 0.5),
            floor(y + 0.5),
            floor(width + 0.5),
            floor(height + 0.5)
        )
    end,
}

if raw_gfx.text_w then
    gfx.text_w = function(content, size, bold)
        return raw_gfx.text_w(content, gfx_opt_round(size), bold)
    end
end

local G = gfx.G

local SAVE_FILE = "save.json"
local SAVE_VERSION = 2
local CHAPTER_COUNT = 12
local LEVELS_PER_CHAPTER = 30
local LEVEL_COUNT = CHAPTER_COUNT * LEVELS_PER_CHAPTER
local UNLOCK_PER_CHAPTER = 20
local GRID_N = 10
local MAP_CHARS = 100
local MAX_UNDO = 3
local FULL_REFRESH_AFTER = 60
local SAVE_THROTTLE_MS = 30000
local SAVE_DIRTY_LIMIT = 20
local GESTURE_DEDUPE_MS = 120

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

local CHAPTERS = {
    {zh = "初入库房", en = "FIRST STEPS"},
    {zh = "窄道练习", en = "NARROW PATHS"},
    {zh = "转角空间", en = "TURNING POINT"},
    {zh = "中央货区", en = "CENTRAL BAY"},
    {zh = "交错站台", en = "CROSSING"},
    {zh = "侧门仓库", en = "SIDE DOORS"},
    {zh = "深巷", en = "DEEP AISLES"},
    {zh = "回廊", en = "GALLERY"},
    {zh = "锁链区", en = "LOCK ZONE"},
    {zh = "重载区", en = "HEAVY FREIGHT"},
    {zh = "终局", en = "ENDGAME"},
    {zh = "大师库房", en = "MASTER VAULT"},
}

-- Each of the 360 Boxoban maps is 100 cells: 10 rows of 10 cells, with
-- floor spaces encoded as underscores. The pack below is run-length
-- encoded (symbol followed by an optional hexadecimal repeat count).
local LEVEL_PACK = [=[
#b_#9_2#8_2#8.#._#6_$2_#6._3#6$2.#7_@#1d_2._2$@#5_2$2.#6.2#8_2#8_#9_#_2#6_2$_#6_4#16_7.#2@$_$_.$_#2_#2_5#5._$._#5_2#_2#38_@_#7.$2_#7_._#8_2#8$.#8._#8$_#8_2#18_2._3#4_$_._2#6_$_.#5_3$_#5_2$._#7@#_#8_2#9_#26_#6_2._2#4_$_2$_#3@$.#_$_#2_#_2#2._
#2_#_#2_3#2_5#_.#16_5#5_$.$@#5_3#7.2#8_$#8_.#8_$_#7_3#22_#9_#4_5.#5_@_._#5.$_$_#5._$2_#7_3#9_#19_3#6_$@$_#4_2._.#5_$2_3#4_._4#7_2._#6_4#57._#3_2$@$_2.#2._$_.$_2#23_3#6_3.#4._$_4#3@$_$_4#3_2#._.#4_5$_#6_4#1a_4#5@#_$.#5_#._2#5_._3#5_$_3#5_5#5
_$_$.#5_5#38_#6_5@_#3.2$._2.#3_$2#_$_#4_6#16_2#8_2#8_$#8_.#8_.#8_2#4_#3_$2_3.#3_2._3$@#16_2._2#6_2$2#_2#4_3$@.#3_.2$_#_#4_3#7_#9_#25_4#6@_6#3_4#$2_#4_2#_$.#4_2#_.#6_$._2#5_#2_#6_3.#38_#7@$_._#6_$._._#6$_$_#6_._2#16_3#7_3@_#5.$_2.#5._2$_2#4_
2$_3#4_4$#5_6#7_2.#18.$_3._2#2_#_3.$_#2_@#8$_#8_2#3_#4$_#_4#3._#_4#3_7#1c_3#7$._#7._.#6@$2_#6_$._#7_3#9_#23_@._2#5_2#$_#8_2#8$.#8_2#7_$_#7_2$#7_.2#1a_.#7_2$#8._#4_2#_3.#3_2$_$@_.#3_5#_#6_2#$#7_3#2a_2#_#6._2$_2#4_2$_$@#4_$_2#6.2_2#2_#3_3._3#
30_3#2_2$_3._#2@$_4$_#2.$_#2_._#2_2._#6_4#1a_$._._#4_.2$2_$@#3_#_5#6d_#2._#5_#2_4#3.#2$2_#3_$#2@$_._._2#16_2@#7$2#8_._#7_$_#7_.#8_2.#7.$_2#6_3#3e_#9_#5_6#4.$.$.$_#3_$_@_2.#16_._3#5_$._#6_$_2#_._#2_2$._4#2@$_6#2_3#_3#4f.#3_7#3_.#$2_$@#2_3._2
$_#2_4._#1c.2_2#4_$_4#4_$_.$_#4_6#7_$_#6@._2#7_3#7_3#2a@#9$#9_2#8_$.2#3_#2.$_$_#_2#2_2._5#2a@_#8$2_#7_._#7_3#7_$#2_$.#3._2._2#18._6#3_$_$_2$_#2_7.#2@_5#4_.#.$_#4_2#_2#5_2#8_#24@#9$#6_4#6_2$_#6_#2_#6_2#.#6.$2.#6_2._#16_#9_.#8_2#8._2#7_$2#7._
3#6_$2.#7@_#28_2#8$@#5_2$.#6_#$_2#5_#_.#6_._2#6_$_2._3#17_7#4_2.$2_#4_$_._@#4_2$_3#5_3.2#34_@._3#4_4._2#3_2#2$_$_#2_$#2_4#2_3#_2#4_#3.$#8_.#8_2#18_@_.#_2#3_$2_2$_#3_._._2._#2_2#3_#4_3#7_$_#7_2#8_#4b._#7_$_#3_$.$_3#3@$_._._#35_#@#7_2$#7$2_2#
5_$.2_#5._._2#1c_3#5_#.$_2#4_2.2_#4_3#$_#5_#2_2#4_3#_2#5_#2$_#4_2$.@#1f_#8_.#6_5#7_$_#8_2#4_#2_#.#2_$@.$_$.#2_8#2c_#4_#4_2._3#4_$@$2.#7_._#6_$#_#6_3.#16._2#7_$_2@_#4_2._3#4_3$_2#4_3#$_#4_5#5_3$#6_2.2#1a_5.2_#2_$_2.@_#3_$_.$2_#7_3#3f_@_4#4$2
#_$_#4_2#2_#5$_#_._#4._#8._#8_2#8_.#1e_#9_2#_2#5_$._3#3@$_2$._#7_3#7_3#7.$_#7_._#19_4#6_2._#4_3$_2#4_3$_2#3_._$_$#6._@_#8.#31_2#@#2_2#2_2$2#2._#2_#_2#2_2#2.#2_#2_2#_3#_#2$_#._2$_#2_6#.#16_5#5.$._3#6_#_2#5@$_3#4_4.#5._2$_#5_2$_#8_2#1d_2#5_2#
._2#4._$2_#5_$@_3#4_#3._#4_5._#3_$_5#7_2#1b_3.2#5_$._2#5_$2_2#5_$_._#5_2@#36_2._2#6_4#7_$#7_4#5.@_3#5.#_2.#5_$3_#5_5#19_2#8_$#2_#5_5.2_#2_#_#_$.@#2_#5$#3_#2_5#2_#2_$.#4_6#1a_4._#3_2#_._2#4.$_#_2#4_2$#_2#4_#@.$_#8$_#8_2#20_7#3_._3#5$_#8_$#8.
$_.#6_$_2#6_#._#6_@_#49_#3_2#4._#2_$2._$2_#2_.@_._3#1c_2#7.$.#8_2#7_$_#8@$#8_.#8_$#8._#1c_2#8@$#5_.#$_#5_2$_.#6_4#6_#._#8$_#8_.#1c_2#7@$.#4_2$_._#5_4$#8_.#8$.#8_2#8_2#16_2@_2#5_.$2#9_2#8_2#8_$#8_._#4_2#_2#5_._2$_2.#16_8#2._._._$_#2_#2_$#5_#
2$_#2@#2_2#_4$#2_#3_2#.#2_#5_2#7_3#19_#2._#4._@$_2#4_3$_.#6_$2.#7_3#34_#_2#_#4_3._2$_#2_$_#3$_#3.2#3._#3_2#3$_#8_2#3_4@#_#2_8#44._#5_2#.$#4_$_2$.#2_._4$@#16_3#7_$@#7._2#7$2_#7_2#8_3#7.#_#7.$_._2#30_#5_$._2#_#3@$_$_#.#3_#2._#_2#2_#3.$_2#2_8#
38_@#7_$#5._2#_2#4$2_$._#_#2._2._4#16_4@_3#2_2$2_.$_#3_.#_2$_#3_2#._3#3_2#4_#3_2#4_#3._#4_#3_#5_#25@#8.$_2#6_2$2#7$._#7_3#5_#2_2#4_4.2#16_3#7._$_#6_$2@#6._$#8_.#8_2#9_#2_#5_._4#1b_4#5_$#_2#6.#_.#6_#2_#7_3#5@$_$_#6.$_.#8_2#16._#8_3#7_4#6._#3
_#4_$#2_2#4_2#_$@_#3$#_2$_#4_3._._#23_#7_#_5#3_$_$@$_.#2_#_.2_3#2_#_3$_2#2_2#4_2#2_6._#19_$_._#4_._2$_#4_3#_2#9.#9_#6@$_2#7_$_#6_2._#17_7#3.$_$_$_#6_2#8._#8._#8._3#5_3$_#4_2@_#_#16_7.#2$2#_#_2.#2_2#3_2.#2._#3_$_#2_#5_2#2_#6$#9@#20_3._#5.$_3
#5_2#8_#9_2#8_$._#6.$2_#6_2@#1b_.2_#6_$_4#4_3$_#5_8#3_2$_$_2#4_4.2#7@#25_#9_2#8_2.#_#3_#._4#3_3._3#2_._4$_#3_$2_$_2#3_2@_#19_#_3#5_$_.$#5_#$_._$@#2_2.2_#5_4#6_#2_#6_#5_#3_8#18_3#7_2.#7_3#7_._#8_2#_2#5_#2._#2_$_$2.$_#2_4@_3#26@_#8$_#8_2#7._.
#7_$_#7.$2#4_._4#17_7#3_4.$_#2_2#3_#_#2_3#.@$_#2_2#3_#_#2_2#2_$#4_2#._$_#3_3._4#17_4@_2#4_._2$#8$_#8_2#7_$._#6_2._#7_$_#7._#17_8#2_2$._4#2_$_3@$_#3_2._4#8$_#8_2#8.2#20_7@#2_.2$_3.#2_.$_#3_#2_3#4_#2_$#8_2#8_$#8_3#1e_2$._#6.2$_#8_2#7_$_#7._2#
7_$_#8@#40_#8_$._#6.$_2#6_#$_#_2#3@$_2._._#18_2#6._$@#6_4#6_4#6_$_2#6_3#_2#4.$_$._2.#2_8#3b.#9_#2_@_#4_#2_$_.$_#$#2_$._4.#16_._4@_#3_$_$.2_#6.$_2#8$_#8_2#9_#2a._#8_2#8_2#8_#9_2._#_#4_$3_2.#3$_5._#2@#5_2#2a_2#3@#4_4$2_#3_$._2._#3_2#$.#5.#2_#
_2#3_7#2f_#5_3#.#5_.$_5#2_4@_#_#2_$_$._$_#2_3#_2._#21_3#7_$_$_#4_2._$@#5_5#4_._3#6_2.$#6_4.#18_2#8_$_#7_3#7_$#2.#5._._2#_#3._2$_#_2#6@_$_#5_5#30_2#7_$_#7_2.#7.$_#6_$.$#2_2@_3._#16_5#5@$.#7._#8.$_#7_2#8_$_#7_$_#7._2#1b_4._$_#2_$_$_.2_#3_2#2.
_2#8_2#7@$#8_3#2b_2#8_$_#7._2#7_2#.#@#4_._2$2_#3_2#_2._#4_#3$_#6_4#17_#8_5#5_2$._#5_._$#6_._2#6_@.$_#5_$_2#6_2#1f_5#4_._$_.#5_3#7_._#7_$_#7_._#7_$2#7@_4#16_$_.3_2#2@.$2_2$_#2_4#60_._2#3_#2_3@_4#3_$_#$2_#4_5.#4_2$_3#4._4.#26_2#2_#6_#2_#_._#_
2#2_#_4$_#2_3$.#_@#2_#.$#6_$_.#25.#8._4#5_2$_#6_#_$@#5_.$_#6_$._#6_2#1c_2@_#6$3#7_._#7_$_#7_3#_2#4._._5#2_3#7._2#1b_3#_#2_#2_$_.2_3#2_8#2_4#2_2#3_3$_$_#3_.$_._#8_2#8@_#4a.#_2#@#3_$2_.$2.#2_4._3#1c_2#6_.$@#6_$2_#5_2#_2#5_.2_2#6_4#6._$_#5_5#1
6_5#5_$_.#6_#_$#6_2#_#6_$_2#6_#_.2#5_#$_3#4@._4#18.#9_2#8_#9$_#8_2#5@#2._._$_$_#2_$_#_4#2._#23_#6_3.#5_3._#4@$._$_#5_$2_2#4._2#2_#9_#25_3#7.$_#7_2.#8$.#8_2#8$_#7_.$#4_5@#18_3#7._2#7_$#8_2#9_$_2#5_3@._#4_3$2_#4_.2_3#17_#2_#_2#3_$_@_$.#3_3._$
_#4_._$_2#7_.#8_2#2b_4.#5_$._2#6_#._#6$_2@#6_2$_#6_$_2#5_3._#5_4#1a_2$_._3#2_2._$_$_#2_#2@_2#4_2#8.$#8_2#8_2#9._#1f_@_2#6_$3#2_2#3_3#2_#5_.#2_2#4_2#2_2#2_.2_#2_2.$_2#_#2_#_#_2#33.#9$#4_3#_2#4_$#2_.#2_._3#_$#2_3._2$@#22_#2_3#4_2$.$_#4._#2_2#
3_2#3$_#3_2#3_2#3_$#2.2_#3_@_5#1d_#4_2#3_#3_2$_2._#3_4$_2#2_$#_@#5_4.#6_.$_#6_2._#1d_3@#7_3#9_#2_#6_#2_2#3_#_#2.$.$_2$_#2._5$_#2_._2#1a_7#3_3#._$#6_2$_@#2_._4$_#2_$.2_3#3_2#30_@_2#6$2#8_.#2_2#4.2_6#2_4$2.#8_3#8_2#3_7#16_7#3_$_$_.#4_#4_2#3_#
3_2#4_#3_3#3_#5_#3_#4_3#2.$.@$_2.#2c_#7_7#3_@$._$._#2_2$_3.#3_$_3#.#3_3#20_3#7$_2#3.$_4.#3_2#_._2#3_._#3_#4$#2_$_#4@#2_3#7_3#16_#9_2#8_$_#4_#2_2$_.$_2#2_._._2.@#2_#$_#3_#3_3#2_2#8_2#1b_3#5_2#_2#4_$_3.#4_$#_2.#3@$_5#7_$.#8._#9_#16._4$._#2_$_
$_2@.#6$_3#6._2#9_#35_#9.#9._#8_$_#7_3#7_#9$_$@#2_2#2._3$._2#18_3#9.#9_#9._#8_$_#6_3$_#3_#2_$._#2._5$@#17_@#7_$#9_#8_2#2_._#3_._#_$#4_$_2._#4_$_2#.#4_3#1e_$_2.#4@$_._2#5_#2_2#4_2#2$_#5_#2_.#3_3#2$_#4_2#2._#9_#23@#9$_3#5_2._2#5_4$_#4_6#2_$_2
.#$.#2_3._3#18_4#6._$_#7_3#7._$#5_2#._$_#3_6$_#2_#_._2#_#9@#1a_3#5._3$#3@$_2._2#3_2#$_.$_#2_#2._4#2_2#5_#2_2#5_#2_4#2_2#17_5#5_3$_2#5_@$_#4.$.2_2#4_3#_.#4_2#2_3#4$_#_2#4_5#19_._3$@#3_._.$_#4_$2#7_3#7_.#8_#3d_2#8_2.#7._$_#6_4#7_#6_.$3_#4_2@_
._2#17_3#._#4._5#4._3$_#4_#2_$#5_3$_2#4_.#@#6_$#8_2#1c_2#8_$_#7._#8_._#7_3$._@#3_2#_2#5_#2_$_#4_$_._4#16_.#2_#_@#2_3$._$_#2_$._3$_#2_3#3_#3_2#8_.#8_#9_#22._.#4@$_$2_#5_._3#5_2#$_#5.#2_2#9_#30._#8_2#8._#6_$_2#5_$_._#5_$_$_#5_@#._#8_2#16@#9$_
#8_.#8_$#8_.#8_3#7_$2#7._3.#1f_2#8$_#8_2#7_3#8_2#5_5#3@.$_$_#4_$._._.#18_#7_@_#7_3#_#_#3_3$_4#2_._#3_.#3._#3_2#3_$_#2$2#3._6#16._5._#2._2#_.$_#2_2#4$_#3_2#3_2#2_2#5_#2_2$_#3_#3$_2#3_#3@#_#1c_6#4_$_4#4@#4_#8_2#3_#5_#2_4.#_2#2.$_$_#$.#3_5._#2
5_3#7.$_#8$.#8_2#7_3#4@$_2$.#4_#_2._#19@$_._#5.$_3#8$_#8_2#9.#7_._#7_$_#7_3#30_#5_5#3_2.2_$_2#2._#_#2_2#2$_#2_2$#3_2._3$@#16_2#4_2#2.#4_$@#2_#4_$_#2_#4.$_#2_#3_2.#3_2#3_2#3$_#_2.#4_7#17_6@_#2_$_.$_$_#7_#.#4._5#5_$_#5_._2#7_#9_#1e@._3#5$._$_
#5_3#7_$#8_2.#7_2#8_$#8._4#16_5._2#2_$2_3#_#2_$_2.#6_5#6_@$_#4._3.#5_2#_2#5_#21_4#6_$_2#5_$_2.#5_3#5_#_._#_#2_$_6#2_3$_.2@#2_8#1a_2@_#6_$_2#5_3$_#6._2.#6_2#.#4_$_2#_#4_.$_#_#3_5#18_._3#5._2$#6_2$_@#6_4#5._4#7_$_#6_$_#7._2#1a_8#2_$_.2$_2#5$_
$_2#5_@_2.#9_#9_#9.#9_#16@_._3._#2._$3_$_#2_3#._#_#48_.2#7._@_#6_$_2#6_4#6_4#7.$_#7$2_#7_3#31_2#7_2$#7_3#_#3_#2_2#.#3@._$2_$_#2._._5#20_3#7_$2#7.2_#7_#$_#6_._2#6_#$@#6._6#17_._$_#5_.2_2#5_2#$_#5_$#@#6_.#8_3#7_$#8_2#22_2#7_3#7$_#8_2.#7$_#8_@
.#5_$.$_#5_3._#17_2#8_$#7_3#8_$_#7_2._3#4_$_3$#4_4.@_#3._#_._2#1b_#6_4._#4_$@$_.#8$_#8_2#8_.#8.$#7_3#16_5#5_3#7_$#8_2#8_#9_.$_#6.$_.$@#4_4.#19_5._2#2_2.$_4#2_2#2_$2#3_2#3._#3_#4$_#3._#2_@_#3_2#8_4#1a.$_3._2#2_$_.#_2.#2_$#5_#2@_#5_#9$#8_2#8_
2#8_2#19_._2#6_$2_#5@$_.#_#5_$._2#6_4#8_2#3_#3_3#2_5._2#18_#4_#2_2._$_._#3.$_3$_#2_3#4_#2._2#3_2#2_2#4_2#2_$#5@#2_2#5_#16_8#2_$_$_2@_#3._4#5_3._#6.#2_$_#7.$_#7_3#3e.#3_4#2_4#_$.#2_2$#3$_#2_$_#2_.@#2_._6#16_#9_2#_2#5_.2_2#5_.#_2#5_2$2#6_$_@#
_2#3_#$#3_2#2_4._3#16@$_._2.#3_$_$_$_#3_#3._3#8.#46_#6_#2_#2@.$_._3#2_$_3._.#2_$#_#2_2#2_2#8_$#8_2#3b@#9$_2#6_2$#2_#4_._.2_$_#2_4$_2.#2a_3#7.$_3$_#3._$._._#3_#9_$_#7_7@#1c.#8._2#5@$_._#6.$2_#6_$_2#8_2#8_2#9_#16_#_#2.#_#2_3$_4#2_$_$_3.#3_._5
#9.#6@#2_#6_$_2#6_#_2#34.#_3#5_2$_$_$@#2_2.2_$_#3.#5_#3_7#35.#9_._2#6_$_3$@#3.$_$._#4_2#40_#7_3#6.2$2#6_$._2#2@$_4._#16_#9_2#_#_2#3_2.2_2$_#2_$2_2$.@#2_._#39_4#6_$_$#8_3#8.2_$_#5_2$_2#4_.#3_#4_@_#2.#4_6#19_$_._#5@$_3#8_.#8$_#8.2#8_2#2_#_2#2
$_#2_8#16_._#3_#3$_4$_#3_2#2_#@#3_$#8_2#8_$#3_2#3._#_#_2#3_._2._3#19_2@#7_$2#_#6$._.#6_._2#7_._#7_$_#7_3#9_#16_3#_@#4_2$_._.#3_.$_$_#4_2#2._2#8_2#6_3#4_$_4#4_5#30._2#7_$#_#6_2.$_#5_2$_2#6$_3#5_@.2_#1b_#7_4.#5_$_$_#5_#_3#4.#3_2#4_#4_#3_4$_@#
4_._$_.#1b_2@#8$2#8_.#8.2#8_2#8$2#8_2#2._7#3e_6#4.#_$_#_2#2$2._#2$_#2_2._2@._#16._7#2_3$3._#3_._#_._#4$_#8@#39.$_4.#3_$_2$_2#3_#2._#5@#2_$#7_._#8_#48_#3_$_3._#3_2.$_$_#3.#4_3#2_@_2#2_#3._4$_2#16._6#3_$_$_.#4_2#2_3#3_.#3_2#3_$#3._#3$_#2_2#4@
#4_#25_@_3#4_3$_2#3_.2_.$#4.$_4#4_5$#7_3#6_#_#7_4#17_._2._3#2_$_$_2._#2_$_2$#2.#6_4#6@#2_#9_#2a_2._3$@#2_._2$_$_#2_2#8_$#8_2#8.2#30._3._#4_._$_#5_$_#8_3#6_#_2#6_$.#7_2$_#8@_#1a_8#2$_#$_$_#3@_#_#6.3$_#5_2._2#9_4#6_3#6_4#17_2._5#2_$_4$.#4._2#
.#5_$@$_#6_#_2#35_$_5.#2_$_2._$.#2_#4.$#3@_#3_3#2_2#4_2#2_2#4_#3_2#8_2#1c._2#3_#3.$_4.#3._2$_$@#3_$#8_2#8_#31_.$@._2#3_3$_$_#3_2#8$#9_#9_2#8.#9.#1e_5._#3_$#3_2#2_@_#3_#3_4#2_2#3_3#2_2#2_2$2_#_.#3.2_2#_$#5_#2_2#1a_4#6.3_#6_2#8_2#8.$_#6_3$@#6
$2_#6_5#16_2#8._#2_#.#3_$_6#2_3#$.2_#2_2#@$_$_#2_#3_4#2_3#7_2#1c_2._._$@#2_3#_$#4_2#_.$_#3_#_5#3_._5#3_$_#7_3#32_2#8$_#7_2._#7$_2#7._2#5_$_$_#_#2.@_5.#16_2#2_2@#3_#4$#4_2#3_#4_3#_2#4._3$._#3_3#_._#3_#2_$2#4_2._4#1a_5#4_3.#$#5$_#_.#4_3$._#4_
6#2_#2_#6_2#$_#5._3@#1b_#2@#4_._3$_2#4_#_4#7$_.#7_2.#7$_2#6_$._#6_4#16_3#7.$_#7_2#8.$_3$@#3_3._#5_$#8._#26_2._#2_2#2_._3$._#2_$@$_3#3_$_#2_2.#2_2#4_2#2_#4_3#2b_2#_2#6.2_2#5_2#_2#6_#_3#5_#$_#6_2$_#5_$#$_#5_.2_2@#17_#3.#5_6@#3_$#_$#5_2#_$.#4_
#_4#4_#_3#5_$_._#5_3._#19_3._3#3_2#_$.#8_3#6_$_#8.$_#7_._#5_#_$@#5_5#1c_3#4@$_3.#5$#$_2#4_2#_._#5_#2_2#4_2#3.#4_2.$_2#4_6#16@_#8$#9_.#8_3.#6_$_2#6_#$_2#5.$._#6_4#1c_6#4_$_4#9.#2_._#3_2#2_$@#3$_#2_3#3_2#3$_#3._#3_._5#2b@_#7_$_#_2#4_2#2_$#4_$
_.2_$_#2._2#_4#6_._2#16_4#6_$2_$@#4_2.$_#5_2.#7_2#8_2.#7_._#7_3#22.#6_4#6_2$_#5@#_#_#5$_2#6_.$_#5.$_#_#4_3._2#22@_#8$2#8_2#8_$#3_2#3_2#3_$_#2._#3_2.#2_2.2_3#17_5._2#2._3$_#4_$#8_.#8.$#8_2#8_5$@#3_3#_2#18_._3$@#3._2$.#_#3_2#2._#4_$_2$_#4_2#_
2#55_2#3_.#3_$#4$_#2_2#2_2@_#2_2#_#$2_#2_._3._.#16_5#5_$_$_#5_2#8_#2_@#5_#_2#6_2$.#6.$._#6._#23@#8_$#9_#3_3#2._#3_2#3$_#3_3#2_2#4_$_$_2#4_.2_2.#16._2$@#_#3_2#.$_2#7_$_#7_#8_2#7_.2_2#5_$_3#5_3#19_$_._4#2_$_$_._.#2@_#4_2#8_2#8$.#8_2#9_#40_4._
#4._3$2#4@$_$_2#8_.#8._#18_2#8_5.#5._2$_#2_._5#3_2$_#$_2#2.#4_2#3_#5$_#2_#5@#18._#8_2#8._#7_2$._2#4_$@$_2#7_2#7_$.#5_5#1d_2#8._#7_2$#_#6._#.#5_3#_#5_5#5_$3_#4_2@._2#16_._6#3_4._2#3_$#3_2#3@_#2_$_#3_2#_$_2#2_6$.#3_2.#_3#42_#6@$_3._#4_$_2$_#6
$_#.#5_2.2_#16_2#8_$#_#6_3$_#5_.2_2#8_2#8$.#7_$_.#_#4_5@#16_#6.#2_$_._4#2_.$_$_$_#2_2#5_#2_#5_2#2._7#2_#2_@_2#25_2._#6$#$_#5_3$@#5_3#_#6_#8_._2#6_2#_#3_._3$._#3e_#_#7._3#6_.$2_$_#3_2._.$@#1d_2#8$_#8_2#8$.#8_.#6@#._#5_$2_2#5_3._#2a_2#8_#_4#4
_#2_.#5_$@$_2#4_$.2$#5._5#22.#9_2#8_$#8._2#7_$#8_._3$_#3_4._$@#17_2@_#6_$_2#7_#2_._#3_2#2_$_#3_2#2_$_#4_#3$.#3_2#2_2.#3_5._#16_2._2._2#2_3$_$_#3.$#_2#6@#$_.#7_3#8_#9_#2f_3#5_2$_#6@$_2#7_#2.#5_8#2._2#_2$_#2_2$_2._.#16_8#2_3$_$._#2.2#2_$_2#8_
2#8_#8_._#8$#9@#17_5.2_#2_$_$_3.#8$_#8@_#9_#9_#9_#7.$_#1a_2#7_2#8_$_#7_2.#6_$_.#7_.#7_$2#5_3._@_2#19_2._2#5_$_$_#8_.#8$_#4_2$@.2#5_5#2a_5._2#4$2._3#4@#3_2#4_2#2_.#3_3#2_2#3_$_$_3#4._5#20_3#7@$_.#6_2#8_#_#2_.#3.$_6#2_#_$_$_.#8_2#9_#1a_4#6.$_
@#7$_2#7_$_#7_3#6_#._#6_$.#7_2.#1d_2#3_2#3$_#2_2#4_2#2_3#3._#3$_#3$_#3_3#2_2#2_3.#2$_#2_2.2_3@#19_3._#4_4$_#4.#$_#5_.#_2#5_5#6._2#8$2#8_2@_2#16.#9._2#2_2#3_$#.#_3#2_5$2.#2$_#_2#@#3_2#30_8#2_$@#_4#2_._#2_3#3_2#3_2#3_$.#3_#3_#.$_$_#2_5._2#4_#
1e_3#8$_#8_2#4_3#_2$_#2_.2_$_#_#2_$_#4_#2._#5_#2._#3@_2#1b_2#8_$@#7._#3_#4$_#3_2#3_3#2_$#3$_#3_.#_#_2#3.2_6#16_3#7_$_#7_._2$_#4.#_.$@#7_2#9_#6_#_3$_#2_7.#20_#9_2.#7_._#7_.@#2_2#3_4$_$_#2_$#3.$_#2_8#21_._#7_2$_$_#4_4$@#4_._#7_#_$_#5_3._2#6_2
._#21_#9.#5_#3_5$_2#2_$._$@$_#2._#5_#2.#_#_#2_#2_8#16_#9_.#.#6_4#6._._#6_$#8_4#6$3_#6_@#35_2@#7$2_#7_$#3_#4.2_#2_3#_$_.#2_4._3#35@_#_#_2#2_$2_2$_2#2_5._2#3_$#2._.#3_2#2_._#16_.$@#6_2$_#6_#4_#4_2._3#4.$_2$_#4_.#8_2#8_2#1e_2._3#5._.$_#7_$#6_2
@_#6_#.$#8_2#8_$#8_2#17.2_3._#3_$2_#_@#3_#_3#5_2#_2#5_$_$#6_4#7_.#43@_#2_4#2_$_4$_#3_2.#_2.#5$_#_$#3_3._._#16_$_2._#4._5#4_#2_2#9$#_#6_2$_#6_$@.#6_._#7_2#23_2#8_$_#2_.#3_3$_$_#3_$._2._#3_2#4_#3_2#8@_6.#20_#9_3#2_#4_$._3$_#2._2@#_3#2_#5$_#2_
$_#3_2#2._2#4.#17_6.#3_4#_$#3_2#3._#8$_#8_.#8$_#6_.$_#6_@_2#16_7#3_$_4#4._#2_._#3_#4_2#3_3#_3#3$2_#._#4_#_#_$@#3_._4#19_7#3_6#3_@#8_2#9_._3#5_$_$3_#6_2.2#5_4.#20._#8_3#7_._#8$2_#_#5_._#_#6$_$@#4_4._#18_3._2.@#2_$_$_2._#2_$2_3#.#2_3#43_$_2._
3#2_._3$_#3_2#8_#9._#8_$#8_2$@#6_._2#24_#9_3._4#2_2#_2#_.#2_#5$_#2_#5_2#2_$@$_3.#2_2#_$_._#21._3.#5_$_3#5_2$2#_.#5_2._2#6_#2_#2_2#_$#@_#2_8#17._#7@$_6#2_$_#_#$2#3_2#3_2#3_3#3_#3_.2_4#3_3#_#_#3_2#4.#18_6#5@$2#4_#3$._#3_2.#_3#3_6#4_4$_#4.2#26
_4#_#4.2_2$@#4_2$_#_#4_#9_2#8.$_#7_$_#7_3.#1d_5#2_5@_2#2.#_3#2_#2_2#4._#2$#_#3_2#2_._2._3#3_$#_$2_#3_2#3_2#16_.2_#6_._2#6_3#7.$_#7_#_#7$3@#6_4#27_3@_#2_#4_$.#2_#4_2.#2_2#5_#2_$_#2.#_#2_3$_4#2_$_5.#2_2#5_#2a_#4_#4_5@_2#2.$_.$_$_#2_2#8$_#8_._
3._#17_@_5#3_$_$_$_2#3_2.#2_#8_2#7_3#7_._#7_$_.#7_.#21_3@._#5.#$_#6_3$_#4.2#2_2#4_3#_2#4_$_2$#5_5#19_3._4#2_$_6#4._#3_#5_2#_.#3_@_#3_#2._$_#6_$2_#7_7#16_5#6$2_#6_2._2#5.#_2#6_2$_#6.$_#7_3#7_.@#20_3#7.$_#7_$_#2@_3#_$_#2_._4$_#2_2._3#6_._#7_3
#1f_2#8$_#3@$_5#4_$.2$_#8_2#7.2_#7_3#9_#16@#9_#9_2#4_2#2_5#$_#2_$2.$#_2#2_#_6#4._#_#6._3.#17_8#2_3$_$_#3_2#8_.#_3#4_2#_3$_#2._#2_.$@#2_3#3.#4_7#2d.#6._3#6@_._#6_3#_#2_#2_$2_$_$_#2_2._5#19_2._@#6_.$_#7_2$#8_2#8$_#8_.#8$_#7_2.#16_._2._#4_$_._
2#6_2#8_2#8$.#8_3#7$2#_2#4@_6#16_3#_4#2_2$_.$2_#2_._#_3#3.$@#2_2#3_2#3_#5_#8_.#8_2#1d.@_2#7$2#3_#2_5._2#2_$_3$_2#8_2#9.#6_#_2#2_7.#30_2#7_$_#7$_2#7_3#5_$_.2#3@$_._._#16_7#4_2.$_$_#3_2#4_#2_3#4_#2$_#4_2#2._#4_2#2._@#3$_#3._6#16_6#4_.$_5#2_#_
@_2$_#5_#2_2#5_2#2.#5_2#_2#4_$#2$.#4_5.#17_#4_2#3_#4$_#3_#4_2#3_.#3$_#3_$#3_2#3_2#3_@#3_#2_#$_#2_._.2_3#22_2#7_2$2_#4_2.$._3#2_._#_._#3_2#3$#4_3#2@#4_2#28_2#2_#3@$_2$_3#4_$_.2_#6_2#4_2#2.#5_#2_3#4_2.$_#19@$._.#_#4_$_5#5_3$.#8_#6_$_2#6_5#4_6
#4._5#20_$_.2#5_2$2_#5_$#_2#5@_#_2.#4_#2_2#5_#3._#4_8#19_$_._#5_2.$_#5_.#_2#5_2#_2#6.#$_#8_2#6_#$@#5_5#17_7#3_3._3#6_2#9_#8_.#6_#$_#4@$_3$_2#2_.$_._#1a_6#5_._$.#7$_2#7_2.#7$_#8_.#9$_#8@_#16_3._._2#2_2#_._3#2_#2_2#5_#3.#9$_2#7@$_2#6$2_#7_3#1
7_3._#5_._2$#_2#3$._3$_#3_2#_.$_#8_2#9_#8_@#8_2#16_._3._.#2_$_$_4#2_#5$_#2$#5@#3_2#8_2#8._#8_2#1e_#8_2#8$_#3_@#3_2#_#$_#2_._._2$_#2_3._#_.#8$_#8_2#19_4#6._._#8$_#8_.#8$_#8_2#3@$_6#2_$_3.#1f_#8._#2_$_4$_#2_2#_2#_2#2_._#3$_#3_#4._#2_$#4_2#2_3
.@_3#16_2.@_#5_$2_._#4_.$.$_#4_2#_#_#4_#9_#32_@_#3_#3_$2_.$_#4_2.#_2#4_#4_#3_2$_#_2#3_5._#4_#_4#7_2.#16@_3#6_$2#9_2#2_2#3._5.#3_._2#$_#4_2#2_.#4$#2_#_#4_6#16_2#3_3#2.$_2.2_#3_$_#2_3#2_2#3_$_#2_2#3_2.#2_$#3_3#3@#4_2#8_2#17_2@#7$_4$_#2_5._2#2
._#5_#2_3#3_.#2_#5$_#2$_#2_#_2#2_._6#16_2#8_2._$_$_#2_3#@$_2#2_#5$.#2_2#4_2#2.#6_#2.#2_3#_#2_8#19_5#3@$_3$.#3$_#3_2#2_3#2_2#3_$.#2_2#3_2#4_#3_#5._#2_4._3#16_._3#5_4#7_2#7_2#9_3#2_2#3_._2#$_#4_$_.$_#5_._$@#16_8#2_2._#_$_#2.#._#_3#2_$_#2_3#3$
_#3_2#3_$_#_2#5@_#2._#5_5#16._#_4#3_3$3@#3._#_2$#4_#4_2#3._6#3.#2_#6_#9_#1d_3._2._#2_$_$_._2#3$#5_#2_3#3_2#2_#5$_#2_8#2_2@_3#4._#1c_2#8_3#7_2#8_#9_.#4_.#2_3._$2.#2_2$_3$@#2_3#1e._4#5_2._2#6_#2.#5_$_2.#5_$#$_#5_@#_2#8$_#8_2#16_2#_#_#4_3._2.#
3_4#_3#2_#4_.#3_$@$_3#3_2$_#_2#3_$#8_.#1d_5._#3_2$_2$_#4_#9_2#8_2#7_2#2_3#2@_$#_.$_#2_3._2._#17_#_2#5_$_$@#5_2#_2#5_#_$#6._#_2#5.#_3#5_3._2$_#2_2#_3._#16_.@_5#2._7#2_#5_2#2_._3.$_#2_$_$_$_#3_2#30_4#6_2$_#6_#9_2#8_#9_.#_#3_#2@$_2$_$_#2._._._
3#2b_2#4_#3_$_3$_#3_4#2.#4$#3_2#2._$_@.2_#3_7#1c_.#8$_#7@_2#8$_#8_2#4_#3_2#2_._3.$_#2_$_.#2_2#16_#_2#2_.#2_$.2_4#2@$2_3$_#2_.#8_2#3d_2._.#5_3$_#6.#8_2#_#3._5$_#2_3#_$_2#7_$_#8@#17_3#7_$2#7_4$@#4_._$_#_2#3_2#_#_2#5_.#._#5_5#6_2._#16_2#8.$#8.
_#2._2#3_$_5#3@$#_2.#4_2#8_$#8_6#18._#8_2#8._#8_2#5_#2_$#5_#2_5._2#2_$#_$_$@#2_2#4_.#1d_#8_2#8_.#4_$_3.#2_._2#_._#2_2#2_2$_#2_4$2#4_4#@#1a_2#2_2#2_2.2_2$.#2_5#_.#7_3#8$_#7_3#8$2#8_@#19_2#_#3_2$2_$_#3_3._2$@#2.#5_2#2_2#4_2#2_#5_2#2_2#4_2#2_2
._3._#16._7#2_$2_$_$@#3_#8_2#8._#8_2#8_6#4_.2_3#18_2@_5#2_$_$3_#6_2#9_#9.#5_2#_2.#4_6#4_._._#19_2#2_#5_$2_2.2_#2_2#_5#2._#8_$#8@_#8.$_5#3_2#_2#1f_2#2_#5$_#2._#4_2#2_$2_5#2._#_#.2_#2@_#4_2#2_$#4_2#2_2#5_#b
]=]

-- Four decimal digits of reference minimum moves per level.
local PAR_DATA = [=[
002800260024002900210028003100230021002100240026003200270025003400390023003800310031002900200022003600380034003400210024
002800350042002700340026003000240031002900340038004400440035002600300030002500210026002800320028003000500037003100410039
003600350033003600280044003200340043003700280031003200330033003500420038002900440030002800440033003600510030003200360043
003700290044003900250038003400300035004200330042004100360035004300280039002900280034004600340044003900330035003600340034
003200450046004800370037003400400048003200370043003000340039002800460042003500360034003900470035004700450038004300390046
004200460045005000420037006000530048003600350035003400340038004700370040005100520043003700450046004000420049004500480042
004500430039004700550047003900480049004500460054005300370050004500450040004700530046003700480043004400440038005300620052
005200450044005200450051005800420052004100420049004500540058004700510049006000550044006200600047005500540052004800500053
005500440050003500380062005600520058005500590056004300660053004600500060004900660039004600560065006200440067005700710056
005800560060005300550046005900570053007100580052006200570065005800690053006000570063004900530072007000630056006300590059
004900740063006300590073005100560061005700550062007500640074006300730051007800680052006300610076006800610067008300750052
008300820078008900850088012500980124007801040102008300930096009401120093008901000101007900800152009201150091009900960104
]=]

local PAR = PAR_DATA:gsub("%s+", "")
local PACK_LEVEL_COUNT = LEVEL_COUNT

local CHAPTER_TIERS = {
    {zh = "入门", en = "EASY"},
    {zh = "进阶", en = "HARD"},
    {zh = "挑战", en = "EXPERT"},
}

local records = {}
local states = {}
local last_level = 1
local seen_help = false
local chapter_summary_cache = nil
local progress_version = 0
local continue_cache_version = -1
local continue_cache_last = -1
local continue_cache_value = 1

local function invalidate_progress_cache()
    progress_version = progress_version + 1
    chapter_summary_cache = nil
end
local chapter = 1
local screen_id = "chapters"
local modal = nil
local current_level = 1
local current_par = 0
local walls = {}
local goals = {}
local crates = {0, 0, 0, 0}
local player = 1
local moves = 0
local pushes = 0
local won = false
local win_info = nil
local undo_stack = {}
local undo_remaining = MAX_UNDO
local level_ready = false
local actions_since_full = 0
local save_dirty = false
local save_dirty_at = nil
local save_dirty_count = 0
local press_id = nil
local swipe_from = nil
local last_raw_ms = -10000
local last_fallback_ms = -10000

local hits = {}
local ui = {}
local W, H = 0, 0
local cell = 0
local tile_gap = 2

local function safe_nonneg(value)
    local number = tonumber(value) or 0
    if number ~= number or number < 0 then
        return 0
    end
    return math.floor(number)
end

local function clamp(value, low, high)
    if value < low then
        return low
    elseif value > high then
        return high
    end
    return value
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

local function chapter_of(level)
    return math.floor((level - 1) / LEVELS_PER_CHAPTER) + 1
end

local function local_level(level)
    return (level - 1) % LEVELS_PER_CHAPTER + 1
end

local function global_level(chapter_id, local_id)
    return (chapter_id - 1) * LEVELS_PER_CHAPTER + local_id
end

local function valid_level(value)
    local number = tonumber(value)
    if number
        and number == math.floor(number)
        and number >= 1
        and number <= LEVEL_COUNT then
        return number
    end
    return nil
end

local function chapter_tier(chapter_id)
    if chapter_id <= 4 then
        return 1
    elseif chapter_id <= 8 then
        return 2
    end
    return 3
end

local function chapter_name(chapter_id)
    local item = CHAPTERS[chapter_id] or CHAPTERS[1]
    return L(item.zh, item.en)
end

local function chapter_en(chapter_id)
    local item = CHAPTERS[chapter_id] or CHAPTERS[1]
    return item.en
end

local function tier_name(tier)
    local item = CHAPTER_TIERS[tier] or CHAPTER_TIERS[1]
    return L(item.zh, item.en)
end

local function get_par(level)
    if #PAR >= LEVEL_COUNT * 4 then
        local value = tonumber(PAR:sub((level - 1) * 4 + 1, level * 4))
        if value and value > 0 then
            return math.floor(value)
        end
    end
    return 0
end

local cached_map_level = -1
local cached_map_text = ""

local function raw_map(level)
    if PACK_LEVEL_COUNT <= 0 then
        return ""
    end
    local index = ((level - 1) % PACK_LEVEL_COUNT) + 1
    if index == cached_map_level then
        return cached_map_text
    end
    local data = LEVEL_PACK:gsub("%s+", "")
    local start_offset = (index - 1) * MAP_CHARS
    local end_offset = start_offset + MAP_CHARS
    local output = {}
    local output_length = 0
    local decoded = 0
    local cursor = 1
    local length = #data
    while cursor <= length and decoded < end_offset do
        local symbol = data:sub(cursor, cursor)
        cursor = cursor + 1
        local digits_start = cursor
        while cursor <= length and data:sub(cursor, cursor):match("[0-9a-f]") do
            cursor = cursor + 1
        end
        local count = 1
        if cursor > digits_start then
            count = tonumber(data:sub(digits_start, cursor - 1), 16) or 1
        end
        local run_end = decoded + count
        if run_end > start_offset then
            local from = math.max(start_offset, decoded)
            local to = math.min(end_offset, run_end)
            if to > from then
                local piece = symbol:rep(to - from)
                output[#output + 1] = piece
                output_length = output_length + #piece
            end
        end
        decoded = run_end
    end
    local result = output_length == MAP_CHARS and table.concat(output) or ""
    cached_map_level = index
    cached_map_text = result
    return result
end

local function pack_record(completed, best_moves, best_pushes, stars)
    local move_value = math.min(safe_nonneg(best_moves), 1048575)
    local push_value = math.min(safe_nonneg(best_pushes), 1048575)
    local star_value = clamp(math.floor(tonumber(stars) or 0), 0, 3)
    local head = (completed == true and 4 or 0) + star_value
    return (head * 1048576 + move_value) * 1048576 + push_value
end

local function unpack_record(value)
    if type(value) ~= "number" or value <= 0 then
        return false, 0, 0, 0
    end
    local number = math.floor(value)
    local best_pushes = number % 1048576
    local head = number // 1048576
    local best_moves = head % 1048576
    head = head // 1048576
    local stars = head % 4
    local completed = head >= 4
    return completed, best_moves, best_pushes, stars
end

local function chapter_summary()
    local cached = chapter_summary_cache
    if cached then
        return cached
    end
    local summary = {}
    local total_count = 0
    local total_star = 0
    for chapter_id = 1, CHAPTER_COUNT do
        local base = (chapter_id - 1) * LEVELS_PER_CHAPTER
        local count = 0
        local stars = 0
        for local_id = 1, LEVELS_PER_CHAPTER do
            local completed, _, _, star_count = unpack_record(
                records[base + local_id]
            )
            if completed then
                count = count + 1
                stars = stars + star_count
            end
        end
        summary[chapter_id] = {completed = count, stars = stars}
        total_count = total_count + count
        total_star = total_star + stars
    end
    summary.total_completed = total_count
    summary.total_stars = total_star
    chapter_summary_cache = summary
    return summary
end

local function chapter_completed_count(chapter_id)
    local item = chapter_summary()[chapter_id]
    return item and item.completed or 0
end

local function chapter_stars_count(chapter_id)
    local item = chapter_summary()[chapter_id]
    return item and item.stars or 0
end

local function total_completed()
    return chapter_summary().total_completed
end

local function total_stars()
    return chapter_summary().total_stars
end

local function chapter_unlocked(chapter_id)
    if chapter_id <= 1 then
        return true
    end
    return chapter_completed_count(chapter_id - 1) >= UNLOCK_PER_CHAPTER
end

local function level_unlocked(level)
    if not valid_level(level) then
        return false
    end
    local chapter_id = chapter_of(level)
    if not chapter_unlocked(chapter_id) then
        return false
    end
    local local_id = local_level(level)
    if local_id <= 1 then
        return true
    end
    return (unpack_record(records[level - 1]))
end

local function continue_target()
    if continue_cache_version == progress_version
        and continue_cache_last == last_level then
        return continue_cache_value
    end
    local result
    if valid_level(last_level)
        and level_unlocked(last_level)
        and not (unpack_record(records[last_level])) then
        result = last_level
    else
        result = valid_level(last_level) or 1
        for level = 1, LEVEL_COUNT do
            if level_unlocked(level) and not (unpack_record(records[level])) then
                result = level
                break
            end
        end
    end
    continue_cache_version = progress_version
    continue_cache_last = last_level
    continue_cache_value = result
    return result
end

local function chapter_continue_target(chapter_id)
    local base = (chapter_id - 1) * LEVELS_PER_CHAPTER
    if valid_level(last_level)
        and chapter_of(last_level) == chapter_id
        and level_unlocked(last_level)
        and not (unpack_record(records[last_level])) then
        return last_level
    end
    for local_id = 1, LEVELS_PER_CHAPTER do
        local level = base + local_id
        if level_unlocked(level) and not (unpack_record(records[level])) then
            return level
        end
    end
    return base + 1
end

local function stars_for(level, move_count)
    local par = get_par(level)
    if par <= 0 then
        return 1
    end
    if move_count <= par then
        return 3
    end
    local allowance = math.max(6, math.ceil(par * 0.25))
    if move_count <= par + allowance then
        return 2
    end
    return 1
end

local function snapshot_state()
    return {
        player,
        crates[1],
        crates[2],
        crates[3],
        crates[4],
        moves,
        pushes,
    }
end

local function solved_count_from(crate_set)
    local count = 0
    for index = 1, #crate_set do
        if goals[crate_set[index]] then
            count = count + 1
        end
    end
    return count
end

local function solved_count()
    return solved_count_from(crates)
end

local function is_solved()
    return solved_count() == #crates
end

local function parse_level(level)
    local raw = raw_map(level)
    if #raw ~= MAP_CHARS then
        return nil
    end
    local parsed = {
        walls = {},
        goals = {},
        crates = {},
        player = nil,
    }
    local goal_count = 0
    for index = 1, MAP_CHARS do
        local symbol = raw:sub(index, index)
        if symbol == "#" then
            parsed.walls[index] = true
        elseif symbol == "$" or symbol == "*" then
            parsed.crates[#parsed.crates + 1] = index
        elseif symbol == "@" or symbol == "+" then
            parsed.player = index
        end
        if symbol == "." or symbol == "*" or symbol == "+" then
            parsed.goals[index] = true
            goal_count = goal_count + 1
        end
    end
    if not parsed.player
        or #parsed.crates ~= 4
        or goal_count ~= 4 then
        return nil
    end
    return parsed
end

local function validate_saved_state(parsed, saved)
    if type(saved) ~= "table" then
        return nil
    end
    local saved_player = math.floor(tonumber(saved.player) or -1)
    if saved_player < 1 or saved_player > MAP_CHARS
        or parsed.walls[saved_player] then
        return nil
    end
    if type(saved.crates) ~= "table" or #saved.crates ~= 4 then
        return nil
    end
    local seen = {}
    local result_crates = {}
    for index = 1, 4 do
        local position = math.floor(tonumber(saved.crates[index]) or -1)
        if position < 1 or position > MAP_CHARS
            or parsed.walls[position]
            or position == saved_player
            or seen[position] then
            return nil
        end
        seen[position] = true
        result_crates[index] = position
    end
    return {
        player = saved_player,
        crates = result_crates,
        moves = safe_nonneg(saved.moves),
        pushes = safe_nonneg(saved.pushes),
        undo_remaining = clamp(
            math.floor(tonumber(saved.undo_remaining) or MAX_UNDO),
            0,
            MAX_UNDO
        ),
    }
end

local function reset_level_state(level, saved)
    local parsed = parse_level(level)
    if not parsed then
        return false
    end
    walls = parsed.walls
    goals = parsed.goals
    player = parsed.player
    crates = {
        parsed.crates[1],
        parsed.crates[2],
        parsed.crates[3],
        parsed.crates[4],
    }
    moves = 0
    pushes = 0
    undo_stack = {}
    undo_remaining = MAX_UNDO
    won = false
    win_info = nil
    current_level = level
    current_par = get_par(level)
    level_ready = true
    local restored = validate_saved_state(parsed, saved)
    if restored then
        player = restored.player
        crates = restored.crates
        moves = restored.moves
        pushes = restored.pushes
        undo_remaining = restored.undo_remaining
    end
    if is_solved() then
        player = parsed.player
        crates = {
            parsed.crates[1],
            parsed.crates[2],
            parsed.crates[3],
            parsed.crates[4],
        }
        moves = 0
        pushes = 0
        undo_remaining = MAX_UNDO
    end
    won = false
    return true
end

local function sync_current_record()
    if not level_ready or screen_id ~= "game" then
        return
    end
    if (unpack_record(records[current_level])) then
        states[current_level] = nil
        return
    end
    if moves > 0 and not won then
        states[current_level] = {
            player = player,
            crates = {crates[1], crates[2], crates[3], crates[4]},
            moves = moves,
            pushes = pushes,
            undo_remaining = undo_remaining,
        }
    else
        states[current_level] = nil
    end
end

local function collect_garbage()
    if collectgarbage then
        pcall(collectgarbage, "collect")
    end
end

local function save_now()
    sync_current_record()
    collect_garbage()
    local highest = 0
    for level = 1, LEVEL_COUNT do
        local value = records[level]
        if type(value) == "number" and value > 0 then
            highest = level
        end
    end
    local saved_records = {}
    for level = 1, highest do
        local value = records[level]
        if type(value) == "number" and value > 0 then
            saved_records[level] = math.floor(value)
        else
            saved_records[level] = 0
        end
    end
    local saved_states = {}
    for level = 1, LEVEL_COUNT do
        local state = states[level]
        if type(state) == "table" and not (unpack_record(records[level])) then
            saved_states[tostring(level)] = state
        end
    end
    local data = {
        version = SAVE_VERSION,
        last_level = last_level,
        seen_help = seen_help == true,
        records = saved_records,
        states = saved_states,
    }
    local encoded_ok, encoded = pcall(json.encode, data)
    if not encoded_ok or type(encoded) ~= "string" then
        save_dirty = true
        if save_dirty_at == nil then
            save_dirty_at = current_ms()
        end
        saved_records = nil
        saved_states = nil
        data = nil
        encoded = nil
        collect_garbage()
        return false
    end
    local written_ok, written, write_err = pcall(fs.write, SAVE_FILE, encoded)
    if not written_ok
        or written == false
        or (written == nil and write_err ~= nil) then
        save_dirty = true
        if save_dirty_at == nil then
            save_dirty_at = current_ms()
        end
        saved_records = nil
        saved_states = nil
        data = nil
        encoded = nil
        collect_garbage()
        return false
    end
    save_dirty = false
    save_dirty_at = nil
    save_dirty_count = 0
    saved_records = nil
    saved_states = nil
    data = nil
    encoded = nil
    collect_garbage()
    return true
end

local function load_state()
    records = {}
    states = {}
    last_level = 1
    seen_help = false
    invalidate_progress_cache()
    local function copy_saved_state(saved)
        if type(saved) ~= "table" or type(saved.crates) ~= "table" then
            return nil
        end
        local player_value = tonumber(saved.player)
        local crate_values = {}
        for index = 1, 4 do
            local value = tonumber(saved.crates[index])
            if not value then
                return nil
            end
            crate_values[index] = math.floor(value)
        end
        if not player_value then
            return nil
        end
        local remaining = tonumber(saved.undo_remaining)
        return {
            player = math.floor(player_value),
            crates = crate_values,
            moves = safe_nonneg(saved.moves),
            pushes = safe_nonneg(saved.pushes),
            undo_remaining = remaining == nil
                and MAX_UNDO
                or clamp(math.floor(remaining), 0, MAX_UNDO),
        }
    end
    local read_ok, raw = pcall(fs.read, SAVE_FILE)
    if not read_ok or type(raw) ~= "string" or raw == "" then
        return
    end
    local decode_ok, data = pcall(json.decode, raw)
    if not decode_ok or type(data) ~= "table" then
        return
    end
    local version = tonumber(data.version)
    if version ~= SAVE_VERSION and version ~= 1 then
        return
    end
    last_level = valid_level(data.last_level) or 1
    seen_help = data.seen_help == true
    if type(data.records) ~= "table" then
        return
    end
    if version == 1 then
        for key, item in pairs(data.records) do
            local level = valid_level(key)
            if level and type(item) == "table" then
                local completed = item.completed == true
                local best_moves = safe_nonneg(item.best_moves)
                local best_pushes = safe_nonneg(item.best_pushes)
                local stars = clamp(math.floor(tonumber(item.stars) or 0), 0, 3)
                if completed
                    or best_moves > 0
                    or best_pushes > 0
                    or stars > 0 then
                    records[level] = pack_record(
                        completed,
                        best_moves,
                        best_pushes,
                        stars
                    )
                end
                if not completed then
                    states[level] = copy_saved_state(item.state)
                end
            end
        end
        return
    end
    for key, value in pairs(data.records) do
        local level = valid_level(key)
        if level and type(value) == "number" then
            local completed, best_moves, best_pushes, stars = unpack_record(value)
            if completed or best_moves > 0 or best_pushes > 0 or stars > 0 then
                records[level] = pack_record(
                    completed,
                    best_moves,
                    best_pushes,
                    stars
                )
            end
        end
    end
    if type(data.states) == "table" then
        for key, item in pairs(data.states) do
            local level = valid_level(key)
            if level and not (unpack_record(records[level])) then
                states[level] = copy_saved_state(item)
            end
        end
    end
end

local function mark_dirty()
    if not save_dirty then
        save_dirty = true
        save_dirty_at = current_ms()
        save_dirty_count = 0
    end
    save_dirty_count = save_dirty_count + 1
end

local function maybe_save()
    if not save_dirty then
        return
    end
    local now = current_ms()
    local elapsed = save_dirty_at and now > 0 and (now - save_dirty_at) or 0
    if save_dirty_count >= SAVE_DIRTY_LIMIT or elapsed >= SAVE_THROTTLE_MS then
        save_now()
    end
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

local function crate_slot_at(position)
    for index = 1, 4 do
        if crates[index] == position then
            return index
        end
    end
    return nil
end

local function try_move(direction)
    if not level_ready or won then
        return nil
    end
    local row_delta, column_delta = direction_delta(direction)
    if row_delta == 0 and column_delta == 0 then
        return nil
    end
    local zero_based = player - 1
    local row = math.floor(zero_based / GRID_N)
    local column = zero_based % GRID_N
    local next_row = row + row_delta
    local next_column = column + column_delta
    if next_row < 0 or next_row >= GRID_N
        or next_column < 0 or next_column >= GRID_N then
        return nil
    end
    local next_index = next_row * GRID_N + next_column + 1
    if walls[next_index] then
        return nil
    end

    local before = snapshot_state()
    local before_solved = solved_count()
    local crate_slot = crate_slot_at(next_index)
    local destination = nil
    if crate_slot then
        local beyond_row = next_row + row_delta
        local beyond_column = next_column + column_delta
        if beyond_row < 0 or beyond_row >= GRID_N
            or beyond_column < 0 or beyond_column >= GRID_N then
            return nil
        end
        destination = beyond_row * GRID_N + beyond_column + 1
        if walls[destination] or crate_slot_at(destination) then
            return nil
        end
    end

    if undo_remaining > 0 then
        undo_stack[#undo_stack + 1] = before
        if #undo_stack > MAX_UNDO then
            table.remove(undo_stack, 1)
        end
    else
        undo_stack = {}
    end
    if crate_slot then
        crates[crate_slot] = destination
        pushes = pushes + 1
    end
    player = next_index
    moves = moves + 1
    won = is_solved()
    local after = snapshot_state()
    return {
        before = before,
        after = after,
        before_solved = before_solved,
        after_solved = solved_count(),
        had_undo = undo_remaining > 0 and #undo_stack == 1,
    }
end

local function restore_snapshot(snapshot)
    player = snapshot[1]
    crates[1] = snapshot[2]
    crates[2] = snapshot[3]
    crates[3] = snapshot[4]
    crates[4] = snapshot[5]
    moves = snapshot[6]
    pushes = snapshot[7]
    won = false
end

local function complete_current_level()
    local _, previous_best, previous_best_pushes, previous_stars =
        unpack_record(records[current_level])
    local stars = stars_for(current_level, moves)
    local new_best = previous_best == 0 or moves < previous_best
    local chapter_id = chapter_of(current_level)
    local unlocked_chapter = nil
    if local_level(current_level) == UNLOCK_PER_CHAPTER
        and chapter_id < CHAPTER_COUNT
        and not chapter_unlocked(chapter_id + 1) then
        unlocked_chapter = chapter_id + 1
    end
    local next_stars = math.max(previous_stars, stars)
    local next_best = previous_best
    local next_best_pushes = previous_best_pushes
    if previous_best == 0 or moves < previous_best then
        next_best = moves
    end
    if previous_best_pushes == 0 or pushes < previous_best_pushes then
        next_best_pushes = pushes
    end
    records[current_level] = pack_record(
        true,
        next_best,
        next_best_pushes,
        next_stars
    )
    states[current_level] = nil
    invalidate_progress_cache()
    win_info = {
        stars = stars,
        new_best = new_best,
        par = current_par,
        moves = moves,
        pushes = pushes,
        best_moves = next_best,
        unlocked_chapter = unlocked_chapter,
    }
    mark_dirty()
    save_now()
end

local TONE = {
    paper = G.PAPER,
    white = G.PAPER,
    wash = 238,
    mist = 226,
    surface = G.SURFACE,
    steel = 188,
    surface2 = 186,
    line = G.LINE,
    muted = G.MUTED,
    ink = G.INK,
}

local function add_hit(id, box)
    hits[#hits + 1] = {
        id = id,
        x = box.x,
        y = box.y,
        w = box.w,
        h = box.h,
    }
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

local function text_width(content, size, bold)
    if gfx.text_w then
        local ok, width = pcall(gfx.text_w, content, size, bold == true)
        if ok and type(width) == "number" then
            return width
        end
    end
    return math.ceil(#tostring(content) * size * 0.56)
end

local function fit_font_size(content, max_width, start_size, min_size)
    local size = start_size
    while size > min_size and text_width(content, size, true) > max_width do
        size = size - 1
    end
    return size
end

local function draw_card(box, radius, fill, border, stroke)
    gfx.rrect(box.x, box.y, box.w, box.h, radius, fill)
    if border and (stroke or 0) > 0 then
        gfx.ring(box.x, box.y, box.w, box.h, radius, stroke, border)
    end
end

local function draw_panel(box, radius, fill, border, stroke, shadow, shadow_color)
    local offset = shadow or 0
    if offset > 0 then
        gfx.rrect(
            box.x + offset,
            box.y + offset,
            box.w,
            box.h,
            radius,
            shadow_color or TONE.surface2
        )
    end
    draw_card(box, radius, fill, border, stroke)
end

local function draw_dashed_rule(x, y, width, color)
    local cursor = x
    while cursor < x + width do
        local segment = math.min(7, x + width - cursor)
        gfx.fill(cursor, y, segment, 2, color)
        cursor = cursor + segment + 6
    end
end

local function draw_milestone_marker(x, y, size, done)
    if done then
        gfx.rrect(x, y, size, size, 5, TONE.ink)
        gfx.line(x + 5, y + 10, x + 9, y + 14, 2, TONE.paper)
        gfx.line(x + 9, y + 14, x + 15, y + 6, 2, TONE.paper)
    else
        gfx.rrect(x, y, size, size, 5, TONE.white)
        gfx.ring(x, y, size, size, 5, 2, TONE.line)
    end
end

local function draw_segbar(x, y, width, height, value, maximum, count, style)
    count = count or 10
    local gap = 3
    local segment_width = math.floor((width - gap * (count - 1)) / count)
    if segment_width < 4 then
        return
    end
    local track = TONE.surface2
    local fill = TONE.ink
    if style == "dark" then
        track = 86
        fill = TONE.paper
    elseif style == "dim" then
        track = TONE.surface2
        fill = TONE.line
    end
    if value <= 0 and style ~= "dark" then
        local bar_height = math.max(3, math.min(4, height - 2))
        gfx.fill(
            x,
            y + math.floor((height - bar_height) / 2),
            width,
            bar_height,
            track
        )
        return
    end
    local per_segment = maximum / count
    for index = 0, count - 1 do
        local segment_x = x + index * (segment_width + gap)
        local amount = 0
        if per_segment > 0 then
            amount = clamp((value - index * per_segment) / per_segment, 0, 1)
        end
        if amount >= 1 then
            gfx.fill(segment_x, y, segment_width, height, fill)
        elseif amount <= 0 then
            gfx.fill(segment_x, y, segment_width, height, track)
        else
            gfx.fill(segment_x, y, segment_width, height, track)
            local inner_width = math.floor((segment_width - 4) * amount)
            if inner_width > 0 then
                gfx.fill(segment_x + 2, y + 2, inner_width, height - 4, fill)
            end
        end
    end
end

local function draw_pip_matrix(x, y, width, cols, rows, filled, cell_height, gap, style, mark)
    local cell_width = math.floor((width - gap * (cols - 1)) / cols)
    if cell_width < 3 then
        return
    end
    local on_color = TONE.ink
    local off_color = TONE.surface
    local mark_color = TONE.ink
    if style == "dark" then
        on_color = TONE.paper
        off_color = 86
        mark_color = TONE.paper
    elseif style == "dim" then
        on_color = TONE.line
        off_color = TONE.surface2
        mark_color = TONE.line
    end
    for index = 1, cols * rows do
        local column = (index - 1) % cols
        local row = math.floor((index - 1) / cols)
        local px = x + column * (cell_width + gap)
        local py = y + row * (cell_height + gap)
        gfx.fill(
            px,
            py,
            cell_width,
            cell_height,
            index <= filled and on_color or off_color
        )
        if mark and index == mark then
            gfx.ring(px, py, cell_width, cell_height, 2, 2, mark_color)
        end
    end
end

local function draw_round_pips(x, y, solved, count, size, gap)
    local radius = math.floor(size / 2)
    for index = 1, count do
        local cx = x + radius + (index - 1) * (size + gap)
        local cy = y + radius
        if index <= solved then
            gfx.circle(cx, cy, radius, TONE.ink)
        else
            gfx.circle(cx, cy, radius, TONE.ink)
            gfx.circle(cx, cy, math.max(2, radius - 4), TONE.paper)
        end
    end
end

local function star_points(cx, cy, radius)
    local points = {}
    for index = 0, 9 do
        local r = index % 2 == 0 and radius or radius * 0.46
        local angle = -math.pi / 2 + index * math.pi / 5
        points[#points + 1] = {
            x = cx + math.cos(angle) * r,
            y = cy + math.sin(angle) * r,
        }
    end
    return points
end

local function draw_star(cx, cy, radius, filled, color)
    local points = star_points(cx, cy, radius)
    if filled then
        local core = math.max(2, radius * 0.34)
        gfx.fill(cx - core, cy - core, core * 2, core * 2, color)
        local spoke = math.max(3, math.floor(radius * 0.38))
        for index = 1, 5 do
            local point = points[index * 2 - 1]
            gfx.line(cx, cy, point.x, point.y, spoke, color)
        end
    else
        for index = 1, 10 do
            local first = points[index]
            local second = points[index == 10 and 1 or index + 1]
            gfx.line(first.x, first.y, second.x, second.y, 2, color)
        end
    end
end

local function draw_stars(cx, cy, stars, radius, gap, color)
    local total = 3
    local width = (total - 1) * gap
    local start_x = cx - width / 2
    for index = 1, total do
        draw_star(
            start_x + (index - 1) * gap,
            cy,
            radius,
            index <= stars,
            index <= stars and color or TONE.line
        )
    end
end

local function draw_icon_button(box, kind)
    draw_panel(box, 15, TONE.white, TONE.ink, 4, 4, TONE.surface2)
    local cx = box.x + box.w / 2
    local cy = box.y + box.h / 2
    if kind == "help" then
        gfx.text(cx, box.y + math.floor((box.h - 30) / 2), "?", 26, true, TONE.ink, 1)
    elseif kind == "back" then
        local span = math.floor(math.min(box.w, box.h) * 0.20)
        gfx.line(cx + span, cy - span, cx - span, cy, 4, TONE.ink)
        gfx.line(cx - span, cy, cx + span, cy + span, 4, TONE.ink)
    elseif kind == "levels" then
        local tile = math.floor(math.min(box.w, box.h) * 0.18)
        local gap = 4
        local total = tile * 2 + gap
        local left = cx - total / 2
        local top = cy - total / 2
        for row = 0, 1 do
            for col = 0, 1 do
                gfx.rrect(
                    left + col * (tile + gap),
                    top + row * (tile + gap),
                    tile,
                    tile,
                    3,
                    TONE.ink
                )
            end
        end
    end
end

local function draw_button(box, label, primary, disabled)
    local fill = primary and TONE.ink or TONE.white
    local foreground = primary and TONE.paper or TONE.ink
    local border = disabled and TONE.line or TONE.ink
    if disabled then
        fill = TONE.surface
        foreground = TONE.muted
    end
    draw_panel(
        box,
        15,
        fill,
        border,
        3,
        disabled and 0 or 4,
        primary and TONE.surface2 or TONE.surface
    )
    local font_size = clamp(math.floor(box.h * 0.32), 15, 21)
    gfx.text(
        box.x + box.w / 2,
        box.y + math.floor((box.h - font_size * 1.15) / 2),
        label,
        font_size,
        true,
        foreground,
        1,
        box.w - 20
    )
end

local function draw_arc(cx, cy, radius, start_degrees, end_degrees, steps, width, color)
    local previous = nil
    for index = 0, steps do
        local angle = math.rad(
            start_degrees + (end_degrees - start_degrees) * index / steps
        )
        local point = {
            x = cx + math.cos(angle) * radius,
            y = cy + math.sin(angle) * radius,
        }
        if previous then
            gfx.line(previous.x, previous.y, point.x, point.y, width, color)
        end
        previous = point
    end
end

local function draw_action_icon(cx, cy, kind, color)
    if kind == "undo" then
        draw_arc(cx, cy, 9, -50, 220, 8, 3, color)
        gfx.line(cx - 9, cy - 11, cx - 2, cy - 11, 3, color)
        gfx.line(cx - 9, cy - 11, cx - 5, cy - 17, 3, color)
    else
        draw_arc(cx, cy, 9, 130, 400, 8, 3, color)
        gfx.line(cx + 9, cy - 11, cx + 2, cy - 11, 3, color)
        gfx.line(cx + 9, cy - 11, cx + 5, cy - 17, 3, color)
    end
end

local function draw_action_button(box, label, kind, primary, disabled)
    local fill = primary and TONE.ink or TONE.white
    local foreground = primary and TONE.paper or TONE.ink
    local border = disabled and TONE.line or TONE.ink
    if disabled then
        fill = TONE.surface
        foreground = TONE.muted
    end
    draw_panel(
        box,
        17,
        fill,
        border,
        3,
        disabled and 0 or 4,
        primary and TONE.surface2 or TONE.surface
    )
    local font_size = clamp(math.floor(box.h * 0.30), 15, 19)
    local label_width = text_width(label, font_size, true)
    local group_width = 22 + 9 + label_width
    local group_x = box.x + math.floor((box.w - group_width) / 2)
    local center_y = box.y + math.floor(box.h / 2)
    draw_action_icon(group_x + 11, center_y, kind, foreground)
    gfx.text(
        group_x + 31,
        box.y + math.floor((box.h - font_size * 1.15) / 2),
        label,
        font_size,
        true,
        foreground,
        0
    )
end

local function draw_crate_outline(x, y, size, color)
    local radius = math.max(5, math.floor(size * 0.16))
    gfx.ring(x, y, size, size, radius, 3, color)
    local pad = math.max(4, math.floor(size * 0.26))
    gfx.ring(x + pad, y + pad, size - pad * 2, size - pad * 2, 3, 2, color)
    gfx.line(x + pad + 2, y + pad + 2, x + size - pad - 2, y + size - pad - 2, 3, color)
    gfx.line(x + size - pad - 2, y + pad + 2, x + pad + 2, y + size - pad - 2, 3, color)
    local nail = math.max(2, math.floor(size * 0.06))
    gfx.fill(x + pad, y + pad, nail, nail, color)
    gfx.fill(x + size - pad - nail, y + pad, nail, nail, color)
    gfx.fill(x + pad, y + size - pad - nail, nail, nail, color)
    gfx.fill(x + size - pad - nail, y + size - pad - nail, nail, nail, color)
end

local function draw_brand(box)
    local glyph = math.min(54, box.h)
    local logo = {
        x = box.x,
        y = box.y + math.floor((box.h - glyph) / 2),
        w = glyph,
        h = glyph,
    }
    draw_panel(logo, 15, TONE.ink, TONE.ink, 4, 4, TONE.surface2)
    draw_crate_outline(logo.x + 7, logo.y + 7, glyph - 14, TONE.paper)
    local title_size = box.h >= 54 and 33 or 28
    gfx.text(
        logo.x + glyph + 12,
        box.y + 1,
        L("推箱子", "SOKOBAN"),
        title_size,
        true,
        TONE.ink,
        0
    )
    gfx.text(
        logo.x + glyph + 13,
        box.y + (box.h >= 54 and 40 or 37),
        "SOKOBAN · 360 LEVELS",
        11,
        false,
        TONE.muted,
        0,
        box.w - glyph - 16
    )
end

local function draw_floor_tile(x, y, size)
    gfx.rrect(x, y, size, size, 6, TONE.paper)
    gfx.ring(x, y, size, size, 6, 1, TONE.wash)
    local dot = 3
    gfx.fill(
        x + math.floor((size - dot) / 2),
        y + math.floor((size - dot) / 2),
        dot,
        dot,
        TONE.surface
    )
end

local function draw_wall_tile(x, y, size)
    gfx.rrect(x, y, size, size, 6, TONE.steel)
    gfx.ring(x, y, size, size, 6, 3, TONE.ink)
    local inset = math.max(7, math.floor(size * 0.14))
    local length = math.max(8, math.floor(size * 0.17))
    local left = x + inset
    local right = x + size - inset
    local top = y + inset
    local bottom = y + size - inset
    gfx.line(left, top, left + length, top, 2, TONE.ink)
    gfx.line(left, top, left, top + length, 2, TONE.ink)
    gfx.line(right, bottom, right - length, bottom, 2, TONE.ink)
    gfx.line(right, bottom, right, bottom - length, 2, TONE.ink)
end

local function draw_goal_mark(x, y, size)
    local cx = x + size / 2
    local cy = y + size / 2
    local outer = math.max(9, math.floor(size * 0.215))
    gfx.circle(cx, cy, outer, TONE.ink)
    gfx.circle(cx, cy, math.max(4, outer - 4), TONE.paper)
    gfx.circle(cx, cy, math.max(2, math.floor(outer * 0.28)), TONE.ink)
end

local function draw_crate_tile(x, y, size, settled)
    local pad = math.max(5, math.floor(size * 0.12))
    local body = size - pad * 2
    local bx = x + pad
    local by = y + pad
    local inner = math.max(5, math.floor(body * 0.26))
    local detail = settled and TONE.paper or TONE.ink
    gfx.rrect(bx + 2, by + 2, body, body, 6, TONE.surface)
    gfx.rrect(bx, by, body, body, 6, settled and TONE.ink or TONE.paper)
    gfx.ring(bx, by, body, body, 6, settled and 2 or 4, settled and TONE.paper or TONE.ink)
    gfx.ring(
        bx + inner,
        by + inner,
        body - inner * 2,
        body - inner * 2,
        3,
        settled and 3 or 2,
        detail
    )
    gfx.line(
        bx + inner + 2,
        by + inner + 2,
        bx + body - inner - 2,
        by + body - inner - 2,
        4,
        detail
    )
    gfx.line(
        bx + body - inner - 2,
        by + inner + 2,
        bx + inner + 2,
        by + body - inner - 2,
        4,
        detail
    )
    local nail = math.max(2, math.floor(body * 0.07))
    local nx = bx + inner - nail
    local ny = by + inner - nail
    gfx.fill(nx, ny, nail, nail, detail)
    gfx.fill(bx + body - inner, ny, nail, nail, detail)
    gfx.fill(nx, by + body - inner, nail, nail, detail)
    gfx.fill(bx + body - inner, by + body - inner, nail, nail, detail)
end

local function draw_player_tile(x, y, size)
    local cx = x + size / 2
    local cy = y + size / 2
    local head = math.max(6, math.floor(size * 0.14))
    local head_y = cy - math.floor(size * 0.22)
    local body_w = math.max(17, math.floor(size * 0.34))
    local body_h = math.max(15, math.floor(size * 0.30))
    local body_top = cy - math.floor(size * 0.04)
    gfx.rrect(cx - body_w / 2, body_top, body_w, body_h, 6, TONE.ink)
    gfx.fill(cx - body_w / 2 + 3, body_top + body_h - 2, 5, 8, TONE.ink)
    gfx.fill(cx + body_w / 2 - 8, body_top + body_h - 2, 5, 8, TONE.ink)
    gfx.circle(cx, head_y, head, TONE.ink)
    gfx.rrect(
        cx - head - 5,
        head_y - head + 1,
        (head + 5) * 2,
        5,
        2,
        TONE.ink
    )
    gfx.fill(cx - 1, head_y - 1, 9, 3, TONE.paper)
    gfx.fill(cx - body_w / 2 + 5, body_top + body_h - 7, body_w - 10, 2, TONE.paper)
end

local function draw_board()
    local board = ui.board
    if not board then
        return
    end
    local frame = {
        x = board.x - 10,
        y = board.y - 10,
        w = board.w + 20,
        h = board.h + 20,
    }
    draw_panel(frame, 20, TONE.surface, TONE.ink, 4, 7, TONE.surface2)
    gfx.text(
        frame.x,
        frame.y - 22,
        L("FLOOR PLAN / 仓库平面", "FLOOR PLAN / WAREHOUSE"),
        13,
        true,
        TONE.muted,
        0
    )
    gfx.text(
        frame.x + frame.w,
        frame.y - 22,
        L("10 × 10 · 4 箱", "10 × 10 · 4 CRATES"),
        13,
        false,
        TONE.muted,
        2
    )
    local gap = board.gap
    local size = cell
    for row = 0, GRID_N - 1 do
        for col = 0, GRID_N - 1 do
            local index = row * GRID_N + col + 1
            local tx = board.x + col * (size + gap)
            local ty = board.y + row * (size + gap)
            if walls[index] then
                draw_wall_tile(tx, ty, size)
            else
                draw_floor_tile(tx, ty, size)
                if goals[index] then
                    draw_goal_mark(tx, ty, size)
                end
            end
            local crate_slot = crate_slot_at(index)
            if crate_slot then
                draw_crate_tile(tx, ty, size, goals[index] == true)
            end
            if player == index then
                draw_player_tile(tx, ty, size)
            end
        end
    end
end

local function draw_barcode(x, y, width, height, color)
    local cursor = x
    local index = 0
    local bars = {2, 1, 3, 1, 2, 2, 1, 3, 1, 2, 1, 2}
    while cursor < x + width and index < #bars * 3 do
        local bar = bars[(index % #bars) + 1]
        gfx.fill(cursor, y, bar, height, color)
        cursor = cursor + bar + ((index % 3 == 0) and 2 or 1)
        index = index + 1
    end
end

local function draw_footer(text, right_text, with_barcode)
    local x = ui.footer_x or 30
    local y = ui.footer_y or (H - 56)
    local width = ui.footer_w or (W - x * 2)
    local right_width = 0
    if right_text then
        right_width = math.min(
            140,
            math.max(40, math.ceil(text_width(right_text, 12, false)) + 10)
        )
    end
    local barcode_width = with_barcode and 54 or 0
    local gap = right_text and 10 or 0
    local left_width = width - right_width - gap - (with_barcode and 68 or 0)
    local left_size = 12
    if text_width(text, left_size, false) > left_width then
        left_size = 11
        if text_width(text, left_size, false) > left_width then
            left_size = 10
        end
    end
    gfx.text(x, y, text, left_size, false, TONE.muted, 0, left_width)
    if with_barcode then
        draw_barcode(x + left_width + 10, y + 1, barcode_width, 10, TONE.muted)
    end
    if right_text then
        gfx.text(x + width, y, right_text, 12, false, TONE.muted, 2, right_width)
    end
end

local function layout_campaign()
    ui.landscape = W > H
    if ui.landscape then
        ui.brand = {x = 24, y = 16, w = 294, h = 52}
        ui.help = {x = 322, y = 18, w = 54, h = 54}
        ui.hero = {x = 24, y = 84, w = 352, h = 198}
        ui.stats = {x = 24, y = 294, w = 352, h = 78}
        ui.volume = {x = 24, y = 384, w = 352, h = H - 428}
        ui.grid = {x = 396, y = 64, w = W - 420, h = H - 84}
        ui.section_x = 396
        ui.section_y = 24
        ui.section_w = ui.grid.w
        ui.footer_x = 24
        ui.footer_y = H - 34
        ui.footer_w = 352
        ui.chapter_cols = 4
        ui.chapter_rows = 3
    else
        ui.brand = {x = 24, y = 18, w = W - 130, h = 56}
        ui.help = {x = W - 78, y = 20, w = 54, h = 54}
        ui.hero = {x = 24, y = 90, w = W - 48, h = 214}
        ui.stats = {x = 24, y = 316, w = W - 48, h = 84}
        ui.grid = {x = 24, y = 448, w = W - 48, h = H - 500}
        ui.section_x = 24
        ui.section_y = 412
        ui.section_w = W - 48
        ui.footer_x = 24
        ui.footer_y = H - 34
        ui.footer_w = W - 48
        ui.chapter_cols = 3
        ui.chapter_rows = 4
    end
    local gap = 12
    local tile_w = math.floor(
        (ui.grid.w - (ui.chapter_cols - 1) * gap) / ui.chapter_cols
    )
    local tile_h = math.floor(
        (ui.grid.h - (ui.chapter_rows - 1) * gap) / ui.chapter_rows
    )
    ui.chapter_cards = {}
    for chapter_id = 1, CHAPTER_COUNT do
        local col = (chapter_id - 1) % ui.chapter_cols
        local row = math.floor((chapter_id - 1) / ui.chapter_cols)
        ui.chapter_cards[chapter_id] = {
            x = ui.grid.x + col * (tile_w + gap),
            y = ui.grid.y + row * (tile_h + gap),
            w = tile_w,
            h = tile_h,
        }
    end
end

local function layout_levels()
    ui.landscape = W > H
    if ui.landscape then
        ui.poster = {x = 24, y = 18, w = 286, h = H - 36}
        ui.back = {x = 38, y = 32, w = 46, h = 46}
        ui.help = {x = 250, y = 32, w = 46, h = 46}
        ui.continue = {
            x = 40,
            y = ui.poster.y + ui.poster.h - 68,
            w = 254,
            h = 52,
        }
        ui.grid = {x = 328, y = 60, w = W - 352, h = H - 80}
        ui.level_cols = 6
        ui.level_rows = 5
    else
        ui.back = {x = 24, y = 20, w = 54, h = 54}
        ui.help = {x = W - 78, y = 20, w = 54, h = 54}
        ui.summary = {x = 24, y = 92, w = W - 48, h = 184}
        ui.continue = {
            x = ui.summary.x + ui.summary.w - 16 - 150,
            y = ui.summary.y + 63,
            w = 150,
            h = 58,
        }
        local grid_y = ui.summary.y + ui.summary.h + 16
        ui.grid = {x = 24, y = grid_y, w = W - 48, h = H - 44 - grid_y}
        ui.footer_x = 24
        ui.footer_y = H - 34
        ui.footer_w = W - 48
        ui.level_cols = 5
        ui.level_rows = 6
    end
    local gap_x = ui.landscape and 10 or 12
    local gap_y = ui.landscape and 10 or 18
    local tile_w = math.floor(
        (ui.grid.w - (ui.level_cols - 1) * gap_x) / ui.level_cols
    )
    local tile_h = math.floor(
        (ui.grid.h - (ui.level_rows - 1) * gap_y) / ui.level_rows
    )
    ui.level_tiles = {}
    for local_id = 1, LEVELS_PER_CHAPTER do
        local col = (local_id - 1) % ui.level_cols
        local row = math.floor((local_id - 1) / ui.level_cols)
        ui.level_tiles[local_id] = {
            x = ui.grid.x + col * (tile_w + gap_x),
            y = ui.grid.y + row * (tile_h + gap_y),
            w = tile_w,
            h = tile_h,
        }
    end
end

local function layout_game()
    ui.landscape = W > H
    tile_gap = 2
    if ui.landscape then
        cell = 58
        local side = cell * GRID_N + tile_gap * (GRID_N - 1)
        ui.board = {
            x = 34,
            y = 50,
            w = side,
            h = side,
            cell = cell,
            gap = tile_gap,
        }
        local board_right = 24 + side + 20
        local panel_x = board_right + 20
        local panel_y = 18
        local panel_w = W - panel_x - 24
        local panel_h = H - 36
        ui.panel = {x = panel_x, y = panel_y, w = panel_w, h = panel_h}
        ui.help_button = {
            x = panel_x + panel_w - 48,
            y = panel_y + 4,
            w = 48,
            h = 48,
        }
        ui.level_button = {
            x = ui.help_button.x - 56,
            y = panel_y + 4,
            w = 48,
            h = 48,
        }
        ui.level_plate = {
            x = panel_x,
            y = panel_y,
            w = ui.level_button.x - panel_x - 10,
            h = 56,
        }
        ui.stats = {
            x = panel_x,
            y = panel_y + 66,
            w = panel_w,
            h = 80,
        }
        local stat_gap = 10
        local stat_w = math.floor((panel_w - stat_gap * 2) / 3)
        ui.stat_cards = {}
        for index = 1, 3 do
            ui.stat_cards[index] = {
                x = panel_x + (index - 1) * (stat_w + stat_gap),
                y = ui.stats.y,
                w = stat_w,
                h = ui.stats.h,
            }
        end
        ui.mission = {
            x = panel_x,
            y = ui.stats.y + ui.stats.h + 10,
            w = panel_w,
            h = 126,
        }
        local action_y = H - 18 - 56
        local button_w = math.floor((panel_w - 12) / 2)
        ui.undo = {x = panel_x, y = action_y, w = button_w, h = 56}
        ui.restart = {
            x = panel_x + button_w + 12,
            y = action_y,
            w = button_w,
            h = 56,
        }
        ui.gesture = {
            x = panel_x,
            y = action_y - 10 - 48,
            w = panel_w,
            h = 48,
        }
        ui.volume = {
            x = panel_x,
            y = ui.mission.y + ui.mission.h + 10,
            w = panel_w,
            h = ui.gesture.y - 10 - (ui.mission.y + ui.mission.h + 10),
        }
    else
        ui.level_button = {x = 24, y = 20, w = 52, h = 52}
        ui.help_button = {x = W - 76, y = 20, w = 52, h = 52}
        ui.level_plate = {
            x = math.floor((W - 280) / 2),
            y = 18,
            w = 280,
            h = 56,
        }
        ui.stats = {x = 24, y = 86, w = W - 48, h = 76}
        local stat_gap = 10
        local stat_w = math.floor((ui.stats.w - stat_gap * 2) / 3)
        local used = stat_w * 3 + stat_gap * 2
        local start_x = ui.stats.x + math.floor((ui.stats.w - used) / 2)
        ui.stat_cards = {}
        for index = 1, 3 do
            ui.stat_cards[index] = {
                x = start_x + (index - 1) * (stat_w + stat_gap),
                y = ui.stats.y,
                w = stat_w,
                h = ui.stats.h,
            }
        end
        local action_y = H - 76
        local button_gap = 12
        local button_w = math.floor((W - 48 - button_gap) / 2)
        ui.undo = {x = 24, y = action_y, w = button_w, h = 60}
        ui.restart = {
            x = 24 + button_w + button_gap,
            y = action_y,
            w = button_w,
            h = 60,
        }
        ui.gesture = {
            x = 24,
            y = action_y - 10 - 60,
            w = W - 48,
            h = 60,
        }
        ui.mission = {
            x = 24,
            y = ui.gesture.y - 10 - 96,
            w = W - 48,
            h = 96,
        }
        cell = 59
        local side = cell * GRID_N + tile_gap * (GRID_N - 1)
        local region_top = ui.stats.y + ui.stats.h + 12
        local region_bottom = ui.mission.y - 16
        local block_height = side + 42
        local block_top = region_top
            + math.floor((region_bottom - region_top - block_height) / 2)
        local board_y = block_top + 32
        ui.board = {
            x = math.floor((W - side) / 2),
            y = board_y,
            w = side,
            h = side,
            cell = cell,
            gap = tile_gap,
        }
    end
end

local function layout_modal()
    if modal and modal.kind == "help" then
        local card_w = math.min(680, W - 48)
        local card_h = 560
        local card_x = math.floor((W - card_w) / 2)
        local card_y = math.floor((H - card_h) / 2)
        ui.modal_card = {x = card_x, y = card_y, w = card_w, h = card_h}
        ui.modal_primary = {
            x = card_x + 22,
            y = card_y + card_h - 86,
            w = card_w - 44,
            h = 64,
        }
    else
        local card_w = math.min(480, W - 48)
        local card_h = 300
        local card_x = math.floor((W - card_w) / 2)
        local card_y = math.floor((H - card_h) / 2)
        ui.modal_card = {x = card_x, y = card_y, w = card_w, h = card_h}
        ui.modal_primary = {
            x = card_x + 22,
            y = card_y + card_h - 80,
            w = card_w - 44,
            h = 58,
        }
    end
end

local function layout_win()
    local card_w = math.min(574, W - 48)
    local card_h = 424
    local card_x = math.floor((W - card_w) / 2)
    local card_y = math.floor((H - card_h) / 2)
    ui.win_card = {x = card_x, y = card_y, w = card_w, h = card_h}
    local gap = 9
    local button_w = math.floor((card_w - 44 - gap * 2) / 3)
    local button_y = card_y + card_h - 72
    ui.win_undo = {x = card_x + 22, y = button_y, w = button_w, h = 54}
    ui.win_restart = {
        x = card_x + 22 + button_w + gap,
        y = button_y,
        w = button_w,
        h = 54,
    }
    ui.win_next = {
        x = card_x + 22 + (button_w + gap) * 2,
        y = button_y,
        w = button_w,
        h = 54,
    }
end

local function layout()
    W, H = gfx.size()
    hits = {}
    ui = {}
    if screen_id == "chapters" then
        layout_campaign()
        add_hit("campaign_help", ui.help)
        add_hit("campaign_continue", ui.hero)
        for chapter_id = 1, CHAPTER_COUNT do
            add_hit("chapter_" .. tostring(chapter_id), ui.chapter_cards[chapter_id])
        end
    elseif screen_id == "levels" then
        layout_levels()
        add_hit("levels_back", ui.back)
        add_hit("levels_help", ui.help)
        add_hit("levels_continue", ui.continue)
        local base = (chapter - 1) * LEVELS_PER_CHAPTER
        for local_id = 1, LEVELS_PER_CHAPTER do
            add_hit("level_" .. tostring(base + local_id), ui.level_tiles[local_id])
        end
    else
        layout_game()
        add_hit("game_levels", ui.level_button)
        add_hit("game_help", ui.help_button)
        add_hit("undo", ui.undo)
        add_hit("restart", ui.restart)
    end
    if modal then
        layout_modal()
        hits = {}
        add_hit("modal_primary", ui.modal_primary)
    elseif screen_id == "game" and won then
        layout_win()
        hits = {}
        add_hit("win_undo", ui.win_undo)
        add_hit("win_restart", ui.win_restart)
        add_hit("win_next", ui.win_next)
    end
end

local function draw_tag(x, y, width, height, label, fill, foreground, font_size)
    gfx.rrect(x, y, width, height, math.floor(height / 2), fill)
    local size = fit_font_size(label, width - 10, font_size or 10, 10)
    gfx.text(
        x + math.floor(width / 2),
        y + math.floor((height - size * 1.15) / 2),
        label,
        size,
        true,
        foreground,
        1,
        width - 8
    )
end

local function draw_lock_icon(cx, cy, size, color)
    local body_w = math.floor(size * 0.78)
    local body_h = math.floor(size * 0.56)
    local body_x = cx - math.floor(body_w / 2)
    local body_y = cy - math.floor(size * 0.10)
    local shackle_w = math.floor(size * 0.52)
    local shackle_h = math.floor(size * 0.46)
    gfx.ring(
        cx - math.floor(shackle_w / 2),
        body_y - math.floor(shackle_h * 0.72),
        shackle_w,
        shackle_h,
        math.floor(shackle_w / 2),
        math.max(3, math.floor(size * 0.09)),
        color
    )
    gfx.rrect(
        body_x,
        body_y,
        body_w,
        body_h,
        math.floor(size * 0.16),
        color
    )
    local hole_w = math.max(2, math.floor(size * 0.09))
    gfx.rrect(
        cx - math.floor(hole_w / 2),
        body_y + math.floor(body_h * 0.30),
        hole_w,
        math.floor(body_h * 0.40),
        1,
        TONE.paper
    )
end

local function draw_campaign_hero()
    local box = ui.hero
    draw_panel(box, 22, TONE.white, TONE.ink, 4, 7, TONE.surface)
    local target = continue_target()
    local all_done = total_completed() >= LEVEL_COUNT
    local target_chapter = chapter_of(target)
    local chapter_id = chapter_of(target)
    local local_id = local_level(target)
    if all_done then
        chapter_id = CHAPTER_COUNT
        local_id = LEVELS_PER_CHAPTER
    end
    local inner_x = box.x + 18
    local inner_w = box.w - 36
    local big_size = ui.landscape and 42 or 50
    local title_size = ui.landscape and 21 or 29
    local title_y = box.y + (ui.landscape and 34 or 38)
    local sub_y = box.y + (ui.landscape and 64 or 82)
    local sub_size = ui.landscape and 12 or 15
    gfx.text(
        inner_x,
        box.y + 12,
        L("继续挑战 / CONTINUE", "CONTINUE / KEEP GOING"),
        11,
        true,
        TONE.muted,
        0,
        inner_w - 110
    )
    gfx.text(
        box.x + box.w - 18,
        box.y + (ui.landscape and 8 or 12),
        string.format("%03d", total_completed()),
        big_size,
        true,
        TONE.ink,
        2,
        110
    )
    gfx.text(
        box.x + box.w - 18,
        box.y + (ui.landscape and 57 or 72),
        "/ 360",
        13,
        true,
        TONE.ink,
        2,
        90
    )
    gfx.text(
        box.x + box.w - 18,
        box.y + (ui.landscape and 75 or 90),
        L("已完成", "CLEARED"),
        11,
        false,
        TONE.muted,
        2,
        96
    )
    local title
    if all_done then
        title = L("全部完成", "ALL CLEAR")
    else
        title = string.format(
            L("第 %02d 卷 · 第 %02d 关", "CH %02d · LEVEL %02d"),
            chapter_id,
            local_id
        )
    end
    title_size = fit_font_size(title, inner_w - 112, title_size, 15)
    gfx.text(
        inner_x,
        title_y,
        title,
        title_size,
        true,
        TONE.ink,
        0,
        inner_w - 112
    )
    local subtitle
    if all_done then
        subtitle = L(
            "360 个 Boxoban 关卡已全部通关",
            "All 360 Boxoban levels cleared"
        )
    elseif is_zh then
        subtitle = chapter_name(chapter_id) .. "  " .. chapter_en(chapter_id)
    else
        subtitle = chapter_en(chapter_id)
    end
    local sub_width = inner_w - 104
    sub_size = fit_font_size(subtitle, sub_width, sub_size, 10)
    gfx.text(
        inner_x,
        sub_y,
        subtitle,
        sub_size,
        is_zh,
        TONE.muted,
        0,
        sub_width
    )
    local cta_width = ui.landscape and 128 or 138
    local bar_x = inner_x
    local bar_y = box.y + box.h - 40
    local bar_width = box.w - 36 - cta_width - 12
    draw_segbar(
        bar_x,
        bar_y,
        bar_width,
        9,
        total_completed(),
        LEVEL_COUNT,
        12,
        nil
    )
    local label_y = bar_y + 13
    gfx.text(
        bar_x,
        label_y,
        string.format(L("总进度 %03d / 360", "TOTAL %03d / 360"), total_completed()),
        11,
        false,
        TONE.muted,
        0,
        bar_width - 76
    )
    gfx.text(
        bar_x + bar_width,
        label_y,
        string.format(
            L("本卷 %d / 30", "VOL %d / 30"),
            chapter_completed_count(target_chapter)
        ),
        11,
        false,
        TONE.muted,
        2,
        76
    )
    local cta = {
        x = box.x + box.w - 18 - cta_width,
        y = box.y + box.h - 62,
        w = cta_width,
        h = 46,
    }
    draw_card(cta, 14, TONE.ink, nil, 0)
    local cta_text = all_done and L("查看 →", "VIEW →") or L("继续挑战 →", "CONTINUE →")
    local cta_size = fit_font_size(cta_text, cta.w - 14, 17, 13)
    gfx.text(
        cta.x + math.floor(cta.w / 2),
        cta.y + math.floor((cta.h - cta_size * 1.15) / 2),
        cta_text,
        cta_size,
        true,
        TONE.paper,
        1,
        cta.w - 10
    )
end

local function draw_campaign_stats()
    local box = ui.stats
    local gap = 10
    local width = math.floor((box.w - gap * 2) / 3)
    local values = {
        string.format("%03d / %d", total_completed(), LEVEL_COUNT),
        string.format("%d / %d", total_stars(), LEVEL_COUNT * 3),
        string.format("%d / 30", chapter_completed_count(chapter_of(continue_target()))),
    }
    local labels
    if ui.landscape then
        labels = {
            L("完成", "CLEARED"),
            L("星章", "STARS"),
            L("当前卷", "VOLUME"),
        }
    else
        labels = {
            L("已完成 / CLEARED", "CLEARED"),
            L("星章 / STARS", "STARS"),
            L("当前卷 / VOLUME", "VOLUME"),
        }
    end
    local fills = {TONE.white, TONE.wash, TONE.steel}
    local foregrounds = {TONE.ink, TONE.ink, TONE.ink}
    local label_colors = {TONE.muted, TONE.muted, TONE.muted}
    local shadows = {TONE.surface, TONE.surface, TONE.surface2}
    for index = 1, 3 do
        local card = {
            x = box.x + (index - 1) * (width + gap),
            y = box.y,
            w = width,
            h = box.h,
        }
        draw_panel(
            card,
            15,
            fills[index],
            TONE.ink,
            3,
            3,
            shadows[index]
        )
        local label_size = fit_font_size(
            labels[index],
            card.w - 18,
            11,
            10
        )
        gfx.text(
            card.x + 11,
            card.y + 8,
            labels[index],
            label_size,
            true,
            label_colors[index],
            0,
            card.w - 18
        )
        local value_size = fit_font_size(
            values[index],
            card.w - 18,
            ui.landscape and 19 or 27,
            13
        )
        gfx.text(
            card.x + 11,
            card.y + card.h - math.floor(value_size * 1.15) - 9,
            values[index],
            value_size,
            true,
            foregrounds[index],
            0,
            card.w - 18
        )
    end
end

local function draw_volume_panel(box)
    local target = continue_target()
    local chapter_id = chapter_of(target)
    local completed = chapter_completed_count(chapter_id)
    local stars = chapter_stars_count(chapter_id)
    local next_unlocked = chapter_id < CHAPTER_COUNT and chapter_unlocked(chapter_id + 1)
    draw_panel(box, 20, TONE.white, TONE.ink, 4, 7, TONE.surface2)
    local x = box.x + 15
    local width = box.w - 30
    local pill_text
    if chapter_id >= CHAPTER_COUNT then
        pill_text = L("最终卷", "FINAL VOLUME")
    elseif next_unlocked then
        pill_text = string.format(
            L("第 %02d 卷已解锁", "VOL %02d OPEN"),
            chapter_id + 1
        )
    else
        pill_text = L("完成 20 关解锁下一卷", "20 CLEARS TO NEXT")
    end
    local pill_width = math.min(
        170,
        math.max(74, math.ceil(text_width(pill_text, 11, true)) + 20)
    )
    local pill_x = box.x + box.w - 15 - pill_width
    gfx.text(
        x,
        box.y + 12,
        L("CURRENT VOLUME / 当前卷", "CURRENT VOLUME"),
        11,
        true,
        TONE.muted,
        0,
        pill_x - x - 8
    )
    draw_tag(pill_x, box.y + 10, pill_width, 24, pill_text, TONE.ink, TONE.paper, 11)
    local number_text = string.format("%02d", chapter_id)
    local number_y = box.y + 38
    gfx.text(x, number_y, number_text, 64, true, TONE.ink, 0)
    local number_width = text_width(number_text, 64, true)
    local name_x = x + number_width + 10
    gfx.text(
        name_x,
        box.y + 47,
        chapter_name(chapter_id),
        21,
        true,
        TONE.ink,
        0,
        box.x + box.w - 15 - name_x
    )
    local subtitle = chapter_en(chapter_id) .. " · " .. tier_name(chapter_tier(chapter_id))
    local sub_size = fit_font_size(subtitle, box.x + box.w - 15 - name_x, 11, 10)
    gfx.text(
        name_x,
        box.y + 74,
        subtitle,
        sub_size,
        true,
        TONE.muted,
        0,
        box.x + box.w - 15 - name_x
    )
    draw_pip_matrix(
        x,
        box.y + 124,
        width,
        10,
        3,
        completed,
        17,
        4,
        nil,
        completed < LEVELS_PER_CHAPTER
            and local_level(chapter_continue_target(chapter_id))
            or nil
    )
    local footer_y = box.y + box.h - 26
    local count_text = string.format("%02d / 30", completed)
    gfx.text(x, footer_y, count_text, 14, true, TONE.ink, 0)
    gfx.text(
        x + text_width(count_text, 14, true) + 6,
        footer_y + 2,
        L("已完成", "CLEARED"),
        11,
        false,
        TONE.muted,
        0
    )
    gfx.text(
        x + width,
        footer_y + 2,
        string.format(L("星章 %d / 90", "STARS %d / 90"), stars),
        11,
        false,
        TONE.muted,
        2
    )
end

local function draw_chapter_card(chapter_id, box)
    local unlocked = chapter_unlocked(chapter_id)
    local completed = chapter_completed_count(chapter_id)
    local target_chapter = chapter_of(continue_target())
    local active = target_chapter == chapter_id and unlocked
    local done = completed >= LEVELS_PER_CHAPTER
    local locked = not unlocked
    local fill = TONE.white
    if locked then
        fill = TONE.surface
    elseif active then
        fill = TONE.white
    else
        fill = TONE.wash
    end
    if locked then
        draw_panel(box, 17, fill, TONE.line, 3, 0)
    else
        draw_panel(
            box,
            17,
            fill,
            TONE.ink,
            4,
            3,
            active and TONE.surface2 or TONE.surface
        )
    end
    local foreground = locked and TONE.muted or TONE.ink
    local number_size = clamp(math.floor(box.h * 0.22), 30, 38)
    gfx.text(
        box.x + 12,
        box.y + 8,
        string.format("%02d", chapter_id),
        number_size,
        true,
        foreground,
        0
    )
    local tier = chapter_tier(chapter_id)
    local pill_width = 64
    local pill_height = 24
    local pill_x = box.x + box.w - 12 - pill_width
    local pill_y = box.y + 9
    local pill_fill = locked and TONE.surface2 or TONE.ink
    local pill_text_color = locked and TONE.muted or TONE.paper
    draw_tag(
        pill_x,
        pill_y,
        pill_width,
        pill_height,
        tier_name(tier),
        pill_fill,
        pill_text_color,
        11
    )
    local name_y = box.y + math.ceil(number_size * 1.15) + 11
    local name_max = box.w - 24 - (locked and 48 or 0)
    local title = chapter_name(chapter_id)
    local name_size = fit_font_size(title, name_max, ui.landscape and 18 or 19, 11)
    gfx.text(
        box.x + 12,
        name_y,
        title,
        name_size,
        true,
        foreground,
        0,
        name_max
    )
    local en_y = name_y + math.ceil(name_size * 1.15) + 2
    local en_title = chapter_en(chapter_id)
    local en_max = box.w - 24 - (locked and 44 or 0)
    gfx.text(
        box.x + 12,
        en_y,
        en_title,
        fit_font_size(en_title, en_max, 11, 10),
        true,
        TONE.muted,
        0,
        en_max
    )
    if locked then
        draw_lock_icon(
            box.x + box.w - 34,
            box.y + math.floor(box.h * 0.47),
            40,
            TONE.muted
        )
    end
    local bar_y = box.y + box.h - 36
    draw_segbar(
        box.x + 12,
        bar_y,
        box.w - 24,
        9,
        completed,
        LEVELS_PER_CHAPTER,
        10,
        locked and "dim" or nil
    )
    local foot_y = box.y + box.h - 20
    if locked then
        local lock_text = string.format(
            L("需前卷 %d 关", "NEED %d CLEARS"),
            UNLOCK_PER_CHAPTER
        )
        gfx.text(
            box.x + 12,
            foot_y,
            lock_text,
            11,
            false,
            TONE.muted,
            0,
            box.w - 24
        )
    else
        local count_text = string.format("%02d / 30", completed)
        gfx.text(
            box.x + 12,
            foot_y,
            count_text,
            11,
            true,
            TONE.muted,
            0,
            80
        )
        local tag_text
        if active then
            tag_text = L("继续", "GO")
        elseif done then
            tag_text = L("已通关", "CLEARED")
        else
            tag_text = L("已解锁", "OPEN")
        end
        local tag_width = math.max(
            42,
            math.ceil(text_width(tag_text, 11, true)) + 16
        )
        local tag_x = box.x + box.w - 12 - tag_width
        local tag_y = box.y + box.h - 24
        draw_tag(
            tag_x,
            tag_y,
            tag_width,
            20,
            tag_text,
            TONE.ink,
            TONE.paper,
            11
        )
    end
end

local function draw_campaign()
    draw_brand(ui.brand)
    draw_icon_button(ui.help, "help")
    draw_campaign_hero()
    draw_campaign_stats()
    local heading = L("卷册", "VOLUMES")
    local heading_size = 21
    gfx.text(
        ui.section_x,
        ui.section_y,
        heading,
        heading_size,
        true,
        TONE.ink,
        0
    )
    if is_zh then
        gfx.text(
            ui.section_x + text_width(heading, heading_size, true) + 8,
            ui.section_y + 8,
            "VOLUMES",
            11,
            true,
            TONE.muted,
            0
        )
    end
    local rule_text = L("完成 20 关解锁下一卷", "20 CLEARS TO NEXT VOL")
    local rule_width = math.min(
        230,
        math.max(84, math.ceil(text_width(rule_text, 11, true)) + 20)
    )
    local rule_x = ui.section_x + ui.section_w - rule_width
    local rule_y = ui.section_y + 1
    draw_card(
        {x = rule_x, y = rule_y, w = rule_width, h = 25},
        11,
        TONE.wash,
        TONE.ink,
        2
    )
    gfx.text(
        rule_x + math.floor(rule_width / 2),
        rule_y + 5,
        rule_text,
        11,
        true,
        TONE.ink,
        1,
        rule_width - 10
    )
    if ui.landscape then
        draw_volume_panel(ui.volume)
    end
    for chapter_id = 1, CHAPTER_COUNT do
        draw_chapter_card(chapter_id, ui.chapter_cards[chapter_id])
    end
    if ui.landscape then
        draw_footer(
            L("进度自动保存", "AUTOSAVE"),
            string.format(
                L("%d 卷 · %d 关", "%d VOL · %d LV"),
                CHAPTER_COUNT,
                LEVEL_COUNT
            ),
            true
        )
    else
        draw_footer(
            L("选择卷册 · 进度自动保存", "CHOOSE A VOLUME · AUTOSAVE"),
            string.format(
                L("%d 卷 · %d 关", "%d VOL · %d LV"),
                CHAPTER_COUNT,
                LEVEL_COUNT
            ),
            true
        )
    end
end

local function draw_level_tile(level, local_id, box)
    local locked = not level_unlocked(level)
    local completed, best_moves, _, best_stars = unpack_record(records[level])
    local current = not locked and not completed and (current_level == level or last_level == level)
    local fill = TONE.white
    local border = TONE.ink
    local stroke = 4
    local shadow = 3
    local shadow_color = TONE.surface
    if locked then
        fill = TONE.surface
        border = TONE.line
        stroke = 3
        shadow = 0
    elseif current then
        fill = TONE.wash
        border = TONE.ink
        shadow = 3
        shadow_color = TONE.surface
    end
    if shadow > 0 then
        draw_panel(box, 14, fill, border, stroke, shadow, shadow_color)
    else
        draw_panel(box, 14, fill, border, stroke, 0)
    end
    local foreground = locked and TONE.muted or TONE.ink
    local number_size = current and 29 or 28
    gfx.text(
        box.x + 10,
        box.y + 8,
        string.format("%02d", local_id),
        number_size,
        true,
        foreground,
        0
    )
    if completed then
        local cx = box.x + box.w - 18
        local cy = box.y + 18
        gfx.circle(cx, cy, 9, TONE.ink)
        gfx.line(cx - 4, cy, cx - 1, cy + 3, 3, TONE.paper)
        gfx.line(cx - 1, cy + 3, cx + 5, cy - 4, 3, TONE.paper)
    elseif current then
        local tag_width = 50
        draw_tag(
            box.x + box.w - tag_width - 8,
            box.y + 8,
            tag_width,
            22,
            "NEXT",
            TONE.ink,
            TONE.paper,
            12
        )
    elseif locked then
        draw_lock_icon(
            box.x + box.w - 19,
            box.y + 18,
            18,
            TONE.muted
        )
    end
    local meta_y = box.y + box.h - 21
    if locked then
        local par = get_par(level)
        local meta = par > 0
            and string.format(L("锁定 · PAR %d", "LOCKED · PAR %d"), par)
            or L("锁定", "LOCKED")
        gfx.text(
            box.x + math.floor(box.w / 2),
            meta_y,
            meta,
            fit_font_size(meta, box.w - 12, 13, 11),
            false,
            TONE.muted,
            1,
            box.w - 12
        )
    else
        local stars = completed and best_stars or 0
        draw_stars(
            box.x + math.floor(box.w / 2),
            box.y + box.h - 43,
            stars,
            math.max(8, math.min(9, math.floor(box.w * 0.07))),
            math.max(16, math.floor(box.w * 0.15)),
            TONE.ink
        )
        local meta
        if completed then
            meta = string.format(L("最佳 %d 步", "BEST %d"), best_moves)
        else
            local par = get_par(level)
            meta = par > 0
                and string.format(L("未完成 · PAR %d", "OPEN · PAR %d"), par)
                or L("未完成", "OPEN")
        end
        gfx.text(
            box.x + math.floor(box.w / 2),
            meta_y,
            meta,
            fit_font_size(meta, box.w - 12, 13, 11),
            false,
            TONE.muted,
            1,
            box.w - 12
        )
    end
end

local function draw_level_legend(right_x, y)
    local items = {
        {label = L("当前", "CURRENT"), kind = "current"},
        {label = L("已完成", "DONE"), kind = "done"},
        {label = L("锁定", "LOCKED"), kind = "locked"},
    }
    local font_size = 13
    local item_widths = {}
    local total = 0
    for index, item in ipairs(items) do
        local width = 18 + text_width(item.label, font_size, true)
        item_widths[index] = width
        total = total + width + (index > 1 and 18 or 0)
    end
    local x = right_x - total
    for index, item in ipairs(items) do
        if item.kind == "current" then
            gfx.rrect(x, y + 1, 14, 14, 2, TONE.ink)
        elseif item.kind == "done" then
            gfx.circle(x + 7, y + 8, 7, TONE.ink)
            gfx.line(x + 3, y + 8, x + 6, y + 11, 2, TONE.paper)
            gfx.line(x + 6, y + 11, x + 11, y + 5, 2, TONE.paper)
        else
            gfx.rrect(x, y + 1, 14, 14, 2, TONE.surface)
            gfx.ring(x, y + 1, 14, 14, 2, 2, TONE.line)
            gfx.line(x + 3, y + 11, x + 11, y + 4, 1, TONE.line)
        end
        gfx.text(x + 18, y, item.label, font_size, true, TONE.muted, 0)
        x = x + item_widths[index] + 18
    end
end

local function draw_levels()
    local base = (chapter - 1) * LEVELS_PER_CHAPTER
    local completed = chapter_completed_count(chapter)
    local stars = chapter_stars_count(chapter)
    local continue_level = chapter_continue_target(chapter)
    if ui.landscape then
        local poster = ui.poster
        draw_panel(poster, 22, TONE.wash, TONE.ink, 4, 7, TONE.surface)
        draw_icon_button(ui.back, "back")
        draw_icon_button(ui.help, "help")
        local tier_text = string.format(
            L("%s · %s", "%s · %s"),
            tier_name(chapter_tier(chapter)),
            chapter_tier(chapter) == 1 and "EASY" or (chapter_tier(chapter) == 2 and "HARD" or "EXPERT")
        )
        local tier_width = math.ceil(text_width(tier_text, 12, true)) + 20
        draw_tag(
            poster.x + 16,
            poster.y + 80,
            tier_width,
            24,
            tier_text,
            TONE.ink,
            TONE.paper,
            12
        )
        gfx.text(
            poster.x + 14,
            poster.y + 108,
            string.format("%02d", chapter),
            88,
            true,
            TONE.ink,
            0
        )
        gfx.text(
            poster.x + 16,
            poster.y + 218,
            chapter_name(chapter),
            26,
            true,
            TONE.ink,
            0,
            poster.w - 32
        )
        local en_text = chapter_en(chapter) .. " / VOL." .. string.format("%02d", chapter)
        local en_size = fit_font_size(en_text, poster.w - 32, 12, 10)
        gfx.text(
            poster.x + 16,
            poster.y + 252,
            en_text,
            en_size,
            true,
            TONE.muted,
            0,
            poster.w - 32
        )
        draw_pip_matrix(
            poster.x + 16,
            poster.y + 280,
            poster.w - 32,
            10,
            3,
            completed,
            15,
            3,
            nil,
            completed < LEVELS_PER_CHAPTER
                and local_level(continue_level)
                or nil
        )
        local stat_gap = 8
        local stat_w = math.floor((poster.w - 32 - stat_gap) / 2)
        local stat_y = poster.y + 346
        local stats = {
            {
                x = poster.x + 16,
                label = L("已完成", "CLEARED"),
                value = string.format("%d / 30", completed),
            },
            {
                x = poster.x + 16 + stat_w + stat_gap,
                label = L("星章", "STARS"),
                value = string.format("%d / 90", stars),
            },
        }
        for _, item in ipairs(stats) do
            local box = {x = item.x, y = stat_y, w = stat_w, h = 56}
            gfx.rrect(box.x, box.y, box.w, box.h, 11, TONE.white)
            gfx.ring(box.x, box.y, box.w, box.h, 11, 2, TONE.ink)
            gfx.text(
                box.x + 9,
                box.y + 7,
                item.label,
                13,
                true,
                TONE.muted,
                0,
                box.w - 18
            )
            local value_size = fit_font_size(item.value, box.w - 18, 21, 13)
            gfx.text(
                box.x + 9,
                box.y + 24,
                item.value,
                value_size,
                true,
                TONE.ink,
                0,
                box.w - 18
            )
        end
        draw_dashed_rule(
            poster.x + 16,
            poster.y + 418,
            poster.w - 32,
            TONE.line
        )
        gfx.text(
            poster.x + 16,
            poster.y + 430,
            L("卷内目标 / MILESTONES", "VOLUME MILESTONES"),
            12,
            true,
            TONE.muted,
            0,
            poster.w - 32
        )
        local milestones = {
            {
                title = chapter < CHAPTER_COUNT
                    and string.format(
                        L("解锁第 %02d 卷", "Unlock volume %02d"),
                        chapter + 1
                    )
                    or L("最终卷 20 关", "Final volume 20"),
                value = string.format("%d / 20", math.min(completed, 20)),
                done = completed >= UNLOCK_PER_CHAPTER,
            },
            {
                title = L("本卷 30 关全通", "Clear all 30 levels"),
                value = string.format("%d / 30", completed),
                done = completed >= LEVELS_PER_CHAPTER,
            },
            {
                title = L("集满 90 星章", "Collect 90 stars"),
                value = string.format("%d / 90", stars),
                done = stars >= LEVELS_PER_CHAPTER * 3,
            },
        }
        local milestone_y = poster.y + 452
        local title_max = poster.w - 32 - 28 - 62
        for index, item in ipairs(milestones) do
            draw_milestone_marker(
                poster.x + 16,
                milestone_y - 1,
                20,
                item.done
            )
            gfx.text(
                poster.x + 44,
                milestone_y,
                item.title,
                fit_font_size(item.title, title_max, 13, 11),
                false,
                TONE.ink,
                0,
                title_max
            )
            gfx.text(
                poster.x + poster.w - 16,
                milestone_y,
                item.value,
                13,
                true,
                item.done and TONE.ink or TONE.muted,
                2,
                60
            )
            if index < #milestones then
                gfx.fill(
                    poster.x + 16,
                    milestone_y + 25,
                    poster.w - 32,
                    1,
                    TONE.surface2
                )
            end
            milestone_y = milestone_y + 31
        end
        local continue_text = string.format(
            L("继续第 %02d 关 →", "LEVEL %02d →"),
            local_level(continue_level)
        )
        draw_button(ui.continue, continue_text, true, false)
        gfx.text(
            ui.grid.x,
            25,
            L("关卡", "LEVELS"),
            21,
            true,
            TONE.ink,
            0
        )
        if is_zh then
            gfx.text(
                ui.grid.x + text_width("关卡", 21, true) + 8,
                33,
                "LEVELS",
                12,
                true,
                TONE.muted,
                0
            )
        end
        draw_level_legend(ui.grid.x + ui.grid.w, 28)
    else
        draw_icon_button(ui.back, "back")
        draw_icon_button(ui.help, "help")
        local title = string.format(
            L("第 %02d 卷 · %s", "VOL %02d · %s"),
            chapter,
            chapter_name(chapter)
        )
        local title_size = fit_font_size(title, W - 196, 23, 16)
        gfx.text(90, 21, title, title_size, true, TONE.ink, 0, W - 196)
        local subtitle = tier_name(chapter_tier(chapter))
            .. "  ·  "
            .. chapter_en(chapter)
        gfx.text(
            90,
            50,
            subtitle,
            fit_font_size(subtitle, W - 196, 13, 10),
            true,
            TONE.muted,
            0,
            W - 196
        )
        local summary = ui.summary
        draw_panel(summary, 18, TONE.white, TONE.ink, 4, 4, TONE.surface)
        local content_x = summary.x + 16
        local content_width = ui.continue.x - content_x - 14
        local micro = string.format(
            L("本卷进度 / VOLUME %02d", "VOLUME %02d PROGRESS"),
            chapter
        )
        gfx.text(
            content_x,
            summary.y + 12,
            micro,
            13,
            true,
            TONE.muted,
            0,
            content_width
        )
        draw_pip_matrix(
            content_x,
            summary.y + 34,
            content_width,
            10,
            3,
            completed,
            16,
            4,
            nil,
            completed < LEVELS_PER_CHAPTER
                and local_level(continue_level)
                or nil
        )
        local count_text = string.format("%02d / 30", completed)
        gfx.text(content_x, summary.y + 104, count_text, 30, true, TONE.ink, 0)
        gfx.text(
            content_x + text_width(count_text, 30, true) + 10,
            summary.y + 114,
            L("已完成", "CLEARED"),
            14,
            true,
            TONE.muted,
            0
        )
        gfx.text(
            content_x + content_width,
            summary.y + 112,
            string.format(L("星章 %d / 90", "STARS %d / 90"), stars),
            14,
            false,
            TONE.muted,
            2
        )
        local next_unlocked = chapter < CHAPTER_COUNT and chapter_unlocked(chapter + 1)
        local hint
        if chapter >= CHAPTER_COUNT then
            hint = L("大师库房 · 最终卷", "Master vault · final volume")
        elseif next_unlocked then
            hint = string.format(
                L("第 %02d 卷已解锁", "Volume %02d unlocked"),
                chapter + 1
            )
        else
            hint = string.format(
                L("再完成 %d 关解锁下一卷", "%d more clears to unlock the next volume"),
                math.max(0, UNLOCK_PER_CHAPTER - completed)
            )
        end
        gfx.text(
            content_x,
            summary.y + 152,
            hint,
            12,
            false,
            TONE.muted,
            0,
            content_width
        )
        draw_button(ui.continue, L("继续挑战 →", "CONTINUE →"), true, false)
    end
    for local_id = 1, LEVELS_PER_CHAPTER do
        draw_level_tile(base + local_id, local_id, ui.level_tiles[local_id])
    end
    if not ui.landscape then
        draw_footer(
            L("滑动操作 · 自动保存", "SWIPE · AUTOSAVE"),
            string.format("%d / 30", completed),
            false
        )
    end
end

local function draw_game_title()
    local chapter_id = chapter_of(current_level)
    local local_id = local_level(current_level)
    draw_icon_button(ui.level_button, "levels")
    draw_icon_button(ui.help_button, "help")
    local plate = ui.level_plate
    draw_panel(plate, 16, TONE.white, TONE.ink, 3, 3, TONE.surface)
    local align = ui.landscape and 0 or 1
    local text_x = ui.landscape and plate.x + 14 or plate.x + math.floor(plate.w / 2)
    local code = string.format("%02d-%02d", chapter_id, local_id)
    gfx.text(text_x, plate.y + 6, code, 27, true, TONE.ink, align)
    local subtitle = L(
        chapter_name(chapter_id) .. " · " .. chapter_en(chapter_id),
        chapter_en(chapter_id)
    )
    local sub_size = fit_font_size(subtitle, plate.w - (ui.landscape and 28 or 18), 12, 11)
    gfx.text(
        text_x,
        plate.y + 36,
        subtitle,
        sub_size,
        true,
        TONE.muted,
        align,
        plate.w - (ui.landscape and 28 or 18)
    )
end

local function draw_game_stats()
    local labels = {
        L("步数 / MOVES", "MOVES"),
        L("推动 / PUSHES", "PUSHES"),
        L("参考 / PAR", "PAR"),
    }
    local values = {
        tostring(moves),
        string.format("%02d", pushes),
        current_par > 0 and tostring(current_par) or "—",
    }
    local fills = {TONE.white, TONE.wash, TONE.steel}
    local foregrounds = {TONE.ink, TONE.ink, TONE.ink}
    local label_colors = {TONE.muted, TONE.muted, TONE.muted}
    local shadows = {TONE.surface, TONE.surface, TONE.surface2}
    for index = 1, 3 do
        local card = ui.stat_cards[index]
        draw_panel(card, 15, fills[index], TONE.ink, 3, 3, shadows[index])
        local label_size = fit_font_size(labels[index], card.w - 18, 12, 11)
        gfx.text(
            card.x + 10,
            card.y + 8,
            labels[index],
            label_size,
            true,
            label_colors[index],
            0,
            card.w - 18
        )
        local value_size = fit_font_size(values[index], card.w - 18, 32, 18)
        gfx.text(
            card.x + 10,
            card.y + card.h - math.floor(value_size * 1.15) - 8,
            values[index],
            value_size,
            true,
            foregrounds[index],
            0,
            card.w - 18
        )
    end
end

local function draw_gesture_motif(x, y, size, color)
    local cx = x + size / 2
    local cy = y + size / 2
    local arm = size * 0.30
    local arrow = size * 0.12
    gfx.line(cx, cy - arm, cx, cy + arm, 3, color)
    gfx.line(cx - arm, cy, cx + arm, cy, 3, color)
    gfx.line(cx, cy - arm, cx - arrow, cy - arm + arrow, 3, color)
    gfx.line(cx, cy - arm, cx + arrow, cy - arm + arrow, 3, color)
    gfx.line(cx, cy + arm, cx - arrow, cy + arm - arrow, 3, color)
    gfx.line(cx, cy + arm, cx + arrow, cy + arm - arrow, 3, color)
    gfx.line(cx - arm, cy, cx - arm + arrow, cy - arrow, 3, color)
    gfx.line(cx - arm, cy, cx - arm + arrow, cy + arrow, 3, color)
    gfx.line(cx + arm, cy, cx + arm - arrow, cy - arrow, 3, color)
    gfx.line(cx + arm, cy, cx + arm - arrow, cy + arrow, 3, color)
end

local function draw_game_mission()
    local box = ui.mission
    local solved = solved_count()
    local large = box.h > 80
    draw_panel(box, 17, TONE.wash, TONE.ink, 4, 3, TONE.surface)
    gfx.text(
        box.x + 14,
        box.y + (large and 14 or 7),
        L("TARGETS / 归位进度", "TARGETS / ON GOAL"),
        13,
        true,
        TONE.muted,
        0,
        box.w - 28
    )
    local count_text = tostring(solved)
    local count_size = large and 48 or 28
    local count_y = box.y + (large and 34 or 21)
    gfx.text(box.x + 14, count_y, count_text, count_size, true, TONE.ink, 0)
    local count_width = text_width(count_text, count_size, true)
    local suffix = "/" .. tostring(#crates)
    gfx.text(
        box.x + 14 + count_width + 2,
        count_y + math.floor(count_size * 0.42),
        suffix,
        16,
        true,
        TONE.muted,
        0
    )
    local suffix_width = text_width(suffix, 16, true)
    if large then
        local pip_size = 30
        local pip_gap = 8
        local pips_width = 4 * pip_size + 3 * pip_gap
        local hint_width = 150
        local pips_x = box.x + box.w - 16 - hint_width - 18 - pips_width
        draw_round_pips(
            pips_x,
            box.y + 50,
            solved,
            4,
            pip_size,
            pip_gap
        )
        local hint_x = box.x + box.w - 16
        gfx.text(
            hint_x,
            box.y + 42,
            L("把 4 个箱子", "Push all 4 crates"),
            13,
            true,
            TONE.muted,
            2,
            hint_width
        )
        gfx.text(
            hint_x,
            box.y + 59,
            L("全部推入目标位", "onto the targets"),
            13,
            false,
            TONE.muted,
            2,
            hint_width
        )
    else
        local pips_x = box.x + 14
            + count_width
            + suffix_width
            + 14
        draw_round_pips(
            pips_x,
            box.y + math.floor((box.h - 22) / 2),
            solved,
            4,
            22,
            6
        )
        local pips_end = pips_x + 4 * 22 + 3 * 6
        local hint_x = box.x + box.w - 14
        gfx.text(
            hint_x,
            box.y + 22,
            L("全部归位即过关", "All targets filled"),
            13,
            false,
            TONE.muted,
            2,
            math.max(40, hint_x - pips_end - 10)
        )
    end
end

local function draw_game_volume()
    local box = ui.volume
    if not box or box.h < 110 then
        return
    end
    local chapter_id = chapter_of(current_level)
    local completed = chapter_completed_count(chapter_id)
    local stars = chapter_stars_count(chapter_id)
    local next_unlocked = chapter_id < CHAPTER_COUNT and chapter_unlocked(chapter_id + 1)
    draw_panel(box, 18, TONE.white, TONE.ink, 4, 3, TONE.surface)
    local x = box.x + 14
    local width = box.w - 28
    local pill_text
    if chapter_id >= CHAPTER_COUNT then
        pill_text = L("最终卷", "FINAL VOLUME")
    elseif next_unlocked then
        pill_text = string.format(
            L("第 %02d 卷已解锁", "VOL %02d OPEN"),
            chapter_id + 1
        )
    else
        pill_text = L("完成 20 关解锁下一卷", "20 CLEARS TO NEXT")
    end
    local pill_width = math.min(
        170,
        math.max(74, math.ceil(text_width(pill_text, 11, true)) + 20)
    )
    local pill_x = box.x + box.w - 14 - pill_width
    gfx.text(
        x,
        box.y + 12,
        L("CURRENT VOLUME / 当前卷", "CURRENT VOLUME"),
        11,
        true,
        TONE.muted,
        0,
        pill_x - x - 8
    )
    draw_tag(pill_x, box.y + 10, pill_width, 24, pill_text, TONE.ink, TONE.paper, 11)
    local number_text = string.format("%02d", chapter_id)
    gfx.text(x, box.y + 36, number_text, 42, true, TONE.ink, 0)
    local number_width = text_width(number_text, 42, true)
    local name_x = x + number_width + 10
    local name_max = box.x + box.w - 14 - name_x
    gfx.text(
        name_x,
        box.y + 44,
        chapter_name(chapter_id),
        19,
        true,
        TONE.ink,
        0,
        name_max
    )
    local subtitle = string.format(
        "%s · %02d / %d",
        chapter_en(chapter_id),
        completed,
        LEVELS_PER_CHAPTER
    )
    gfx.text(
        name_x,
        box.y + 68,
        subtitle,
        fit_font_size(subtitle, name_max, 11, 10),
        true,
        TONE.muted,
        0,
        name_max
    )
    draw_pip_matrix(
        x,
        box.y + 104,
        width,
        10,
        3,
        completed,
        17,
        4,
        nil,
        completed < LEVELS_PER_CHAPTER
            and local_level(chapter_continue_target(chapter_id))
            or nil
    )
    local foot_y = box.y + box.h - 24
    local remaining = math.max(0, LEVELS_PER_CHAPTER - completed)
    local foot_left
    if remaining > 0 then
        foot_left = string.format(
            L("再完成 %d 关打完本卷", "%d CLEARS TO FINISH"),
            remaining
        )
    else
        foot_left = L("本卷已完成", "VOLUME CLEARED")
    end
    gfx.text(x, foot_y, foot_left, 11, false, TONE.muted, 0, width - 110)
    gfx.text(
        x + width,
        foot_y,
        string.format(L("星章 %d / 90", "STARS %d / 90"), stars),
        11,
        true,
        TONE.muted,
        2,
        96
    )
end

local function draw_gesture_band(box)
    draw_card(box, 14, TONE.wash, TONE.ink, 3)
    local icon_size = 30
    draw_gesture_motif(
        box.x + 12,
        box.y + math.floor((box.h - icon_size) / 2),
        icon_size,
        TONE.ink
    )
    local text_x = box.x + 50
    local right_text = L("纯手势 · 无方向键", "GESTURE ONLY")
    local right_size = 13
    local right_width = math.ceil(text_width(right_text, right_size, true))
    local right_x = box.x + box.w - 14
    local label = L("滑动棋盘移动 · 每次一格", "SWIPE THE BOARD · ONE CELL")
    local label_width = right_x - right_width - 14 - text_x
    local label_size = fit_font_size(label, label_width, 17, 13)
    local center_y = box.y + math.floor((box.h - label_size * 1.15) / 2)
    gfx.text(
        text_x,
        center_y,
        label,
        label_size,
        true,
        TONE.ink,
        0,
        label_width
    )
    gfx.text(
        right_x,
        box.y + math.floor((box.h - right_size * 1.15) / 2),
        right_text,
        right_size,
        true,
        TONE.muted,
        2,
        right_width
    )
end

local function draw_game_controls()
    local available = undo_remaining > 0 and #undo_stack > 0
    draw_action_button(
        ui.undo,
        string.format(
            L("撤销 %d/%d", "UNDO %d/%d"),
            undo_remaining,
            MAX_UNDO
        ),
        "undo",
        true,
        not available
    )
    draw_action_button(
        ui.restart,
        L("重开", "RESTART"),
        "restart",
        false,
        false
    )
end

local function draw_game()
    draw_game_title()
    draw_game_stats()
    draw_board()
    draw_game_mission()
    draw_game_volume()
    draw_gesture_band(ui.gesture)
    draw_game_controls()
end

local function draw_modal_backdrop()
    gfx.fill(0, 0, W, H, TONE.surface)
end

local function draw_help_overlay()
    draw_modal_backdrop()
    local card = ui.modal_card
    draw_panel(card, 24, TONE.paper, TONE.ink, 5, 8, TONE.line)
    gfx.text(
        card.x + 28,
        card.y + 22,
        L("怎么玩", "HOW TO PLAY"),
        32,
        true,
        TONE.ink,
        0
    )
    gfx.text(
        card.x + card.w - 28,
        card.y + 34,
        "SOKOBAN / RULES",
        12,
        true,
        TONE.muted,
        2
    )
    gfx.line(
        card.x + 28,
        card.y + 66,
        card.x + card.w - 28,
        card.y + 66,
        2,
        TONE.ink
    )
    local lines = is_zh and {
        "在棋盘任意位置向四个方向滑动，每次移动一格",
        "只能推动箱子，不能拉；被墙或箱子挡住时不会移动",
        "把 4 个箱子全部推到目标点即可过关",
        "卷内逐关解锁；完成本卷 20 关开启下一卷",
        "步数越接近参考值，过关星级越高（最高 3 星）",
        "每关可撤销 3 次；进度自动保存，退出后可续玩",
    } or {
        "Swipe the board in any direction to move one cell.",
        "Push crates only; walls and crates block movement.",
        "Put all 4 crates on the targets to clear the level.",
        "Levels unlock in order; 20 clears open the next volume.",
        "Fewer moves earn up to 3 stars against the par.",
        "Undo up to 3 times per level; progress saves automatically.",
    }
    local row_y = card.y + 82
    for index, line in ipairs(lines) do
        gfx.rrect(
            card.x + 28,
            row_y,
            32,
            32,
            8,
            TONE.ink
        )
        gfx.text(
            card.x + 44,
            row_y + 7,
            tostring(index),
            14,
            true,
            TONE.paper,
            1
        )
        local text_x = card.x + 72
        local max_width = card.x + card.w - 28 - text_x
        local line_size = fit_font_size(line, max_width, 19, 15)
        gfx.text(
            text_x,
            row_y + math.floor((32 - line_size * 1.15) / 2),
            line,
            line_size,
            false,
            TONE.ink,
            0,
            max_width
        )
        row_y = row_y + 42
    end
    local attr_y = card.y + card.h - 156
    local attr1 = L(
        "关卡数据：Google DeepMind Boxoban（Apache-2.0）",
        "Level data: Google DeepMind Boxoban (Apache-2.0)"
    )
    local attr2 = L(
        "360 个原版 10×10 四箱关卡，按难度重新编排",
        "360 original 10×10 four-crate levels, reordered by difficulty"
    )
    local attr_max = card.w - 56
    gfx.text(
        card.x + 28,
        attr_y,
        attr1,
        fit_font_size(attr1, attr_max, 13, 11),
        false,
        TONE.muted,
        0,
        attr_max
    )
    gfx.text(
        card.x + 28,
        attr_y + 22,
        attr2,
        fit_font_size(attr2, attr_max, 13, 11),
        false,
        TONE.muted,
        0,
        attr_max
    )
    draw_button(ui.modal_primary, L("开始挑战 →", "START →"), true, false)
end

local function draw_locked_overlay()
    draw_modal_backdrop()
    local card = ui.modal_card
    draw_panel(card, 24, TONE.paper, TONE.ink, 5, 8, TONE.line)
    local cx = card.x + math.floor(card.w / 2)
    draw_lock_icon(cx, card.y + 58, 58, TONE.ink)
    gfx.text(
        cx,
        card.y + 96,
        L("尚未解锁", "LOCKED"),
        26,
        true,
        TONE.ink,
        1
    )
    local target_chapter = modal and modal.chapter or 1
    local previous = math.max(1, target_chapter - 1)
    local body = is_zh
        and string.format(
            "完成第 %02d 卷的 %d 个关卡后开启。\n当前进度：%d / 30。",
            previous,
            UNLOCK_PER_CHAPTER,
            chapter_completed_count(previous)
        )
        or string.format(
            "Clear %d in volume %02d to unlock.\nProgress: %d / 30.",
            UNLOCK_PER_CHAPTER,
            previous,
            chapter_completed_count(previous)
        )
    local first, second = body:match("^(.-)\n(.*)$")
    gfx.text(
        cx,
        card.y + 142,
        first or body,
        fit_font_size(first or body, card.w - 60, 18, 13),
        false,
        TONE.ink,
        1,
        card.w - 60
    )
    if second then
        gfx.text(
            cx,
            card.y + 174,
            second,
            fit_font_size(second, card.w - 60, 16, 12),
            false,
            TONE.muted,
            1,
            card.w - 60
        )
    end
    draw_button(ui.modal_primary, L("知道了", "GOT IT"), true, false)
end

local function draw_win_overlay()
    draw_modal_backdrop()
    local card = ui.win_card
    draw_panel(card, 24, TONE.paper, TONE.ink, 5, 9, TONE.line)
    local header_height = 95
    gfx.rrect(
        card.x + 5,
        card.y + 5,
        card.w - 10,
        header_height - 5,
        19,
        TONE.wash
    )
    gfx.fill(
        card.x + 5,
        card.y + 54,
        card.w - 10,
        header_height - 54,
        TONE.wash
    )
    draw_dashed_rule(card.x + 22, card.y + header_height + 6, card.w - 44, TONE.line)
    gfx.text(
        card.x + 22,
        card.y + 14,
        L("LEVEL CLEAR / 关卡完成", "LEVEL CLEAR"),
        11,
        true,
        TONE.muted,
        0
    )
    gfx.text(
        card.x + card.w - 22,
        card.y + 15,
        "SOKOBAN",
        11,
        true,
        TONE.muted,
        2
    )
    local chapter_id = chapter_of(current_level)
    local local_id = local_level(current_level)
    gfx.text(
        card.x + 22,
        card.y + 28,
        string.format("%02d-%02d", chapter_id, local_id),
        42,
        true,
        TONE.ink,
        0
    )
    gfx.text(
        card.x + 22,
        card.y + 80,
        L(
            chapter_name(chapter_id) .. " · " .. chapter_en(chapter_id),
            chapter_en(chapter_id)
        ),
        fit_font_size(
            L(
                chapter_name(chapter_id) .. " · " .. chapter_en(chapter_id),
                chapter_en(chapter_id)
            ),
            card.w - 44,
            11,
            10
        ),
        true,
        TONE.muted,
        0,
        card.w - 44
    )
    local info = win_info
        or {stars = 1, par = current_par, moves = moves, best_moves = moves}
    draw_stars(
        card.x + math.floor(card.w / 2),
        card.y + 150,
        info.stars,
        23,
        62,
        TONE.ink
    )
    local sub = info.par > 0
        and string.format(L("最佳路线 · PAR %d", "BEST ROUTE · PAR %d"), info.par)
        or L("最佳路线", "BEST ROUTE")
    gfx.text(
        card.x + math.floor(card.w / 2),
        card.y + 185,
        sub,
        12,
        true,
        TONE.muted,
        1,
        card.w - 44
    )
    local stat_gap = 9
    local stat_w = math.floor((card.w - 44 - stat_gap * 2) / 3)
    local stat_y = card.y + 208
    local labels = {
        L("本次 / MOVES", "MOVES"),
        L("参考 / PAR", "PAR"),
        L("最佳 / BEST", "BEST"),
    }
    local values = {
        tostring(info.moves),
        info.par > 0 and tostring(info.par) or "—",
        tostring(info.best_moves or info.moves),
    }
    local fills = {TONE.white, TONE.wash, TONE.steel}
    local foregrounds = {TONE.ink, TONE.ink, TONE.ink}
    local label_colors = {TONE.muted, TONE.muted, TONE.muted}
    for index = 1, 3 do
        local box = {
            x = card.x + 22 + (index - 1) * (stat_w + stat_gap),
            y = stat_y,
            w = stat_w,
            h = 62,
        }
        draw_card(box, 12, fills[index], TONE.ink, 3)
        local label_size = fit_font_size(labels[index], box.w - 18, 11, 10)
        gfx.text(
            box.x + 9,
            box.y + 8,
            labels[index],
            label_size,
            true,
            label_colors[index],
            0,
            box.w - 18
        )
        gfx.text(
            box.x + box.w - 9,
            box.y + 31,
            values[index],
            24,
            true,
            foregrounds[index],
            2
        )
    end
    local ribbon_y = card.y + 282
    local hint_x = card.x + 22
    local hint_width = card.w - 44
    if info.new_best then
        local badge_text = L("新纪录 / NEW BEST", "NEW BEST")
        local badge_width = math.min(
            150,
            math.max(92, math.ceil(text_width(badge_text, 11, true)) + 20)
        )
        draw_tag(
            hint_x,
            ribbon_y,
            badge_width,
            24,
            badge_text,
            TONE.ink,
            TONE.paper,
            11
        )
        hint_x = hint_x + badge_width + 10
        hint_width = card.x + card.w - 22 - hint_x
    end
    local unlocked_chapter = info.unlocked_chapter
    local hint
    if unlocked_chapter then
        hint = string.format(
            L("第 %02d 卷已解锁", "Volume %02d unlocked"),
            unlocked_chapter
        )
    elseif current_level < LEVEL_COUNT then
        hint = L("下一关已解锁", "The next level is unlocked")
    else
        hint = L("全部 360 关完成", "All 360 levels cleared")
    end
    local hint_size = fit_font_size(hint, hint_width, 12, 10)
    gfx.text(
        hint_x,
        ribbon_y + math.floor((24 - hint_size * 1.15) / 2) + 1,
        hint,
        hint_size,
        true,
        TONE.muted,
        0,
        hint_width
    )
    draw_button(
        ui.win_undo,
        string.format(
            L("撤销 %d/%d", "UNDO %d/%d"),
            undo_remaining,
            MAX_UNDO
        ),
        false,
        undo_remaining <= 0 or #undo_stack == 0
    )
    draw_button(ui.win_restart, L("重玩", "REPLAY"), false, false)
    local next_label
    if unlocked_chapter then
        next_label = string.format(L("第 %02d 卷", "VOL %02d"), unlocked_chapter)
    elseif current_level >= LEVEL_COUNT then
        next_label = L("完成", "DONE")
    elseif local_level(current_level) >= LEVELS_PER_CHAPTER then
        next_label = L("下一卷", "NEXT VOL")
    else
        next_label = L("下一关 →", "NEXT →")
    end
    draw_button(ui.win_next, next_label, true, false)
end
local function is_landscape()
    return W > H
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
    if modal then
        set_soft_keys(L("关闭", "Close"), L("关闭", "Close"))
        return
    end
    if screen_id == "chapters" then
        set_soft_keys(L("退出", "Exit"), L("继续", "Continue"))
        return
    end
    if screen_id == "levels" then
        set_soft_keys(L("卷册", "Volumes"), L("继续", "Continue"))
        return
    end
    local right_label = string.format(L("撤销 %d", "Undo %d"), undo_remaining)
    if won then
        if win_info and win_info.unlocked_chapter then
            right_label = string.format(
                L("第 %02d 卷", "VOL %02d"),
                win_info.unlocked_chapter
            )
        elseif current_level >= LEVEL_COUNT then
            right_label = L("完成", "Done")
        elseif local_level(current_level) >= LEVELS_PER_CHAPTER then
            right_label = L("下一卷", "Next Vol")
        else
            right_label = L("下一关", "Next")
        end
    end
    set_soft_keys(L("选关", "Levels"), right_label)
end

local overlay_keys_hidden = false
local overlay_keys_visible_before = true

local function set_overlay_fullscreen(fullscreen)
    if not sys.keys_visible then
        overlay_keys_hidden = fullscreen
        return
    end
    if fullscreen == overlay_keys_hidden then
        return
    end
    if fullscreen then
        local ok, visible = pcall(sys.keys_visible)
        if ok then
            overlay_keys_visible_before = visible ~= false
        else
            overlay_keys_visible_before = true
        end
        if overlay_keys_visible_before then
            pcall(sys.keys_visible, false)
        end
    elseif overlay_keys_visible_before then
        pcall(sys.keys_visible, true)
    end
    overlay_keys_hidden = fullscreen
end

local function restore_overlay_keys()
    if overlay_keys_hidden and overlay_keys_visible_before and sys.keys_visible then
        pcall(sys.keys_visible, true)
    end
    overlay_keys_hidden = false
end

local function draw_all()
    set_overlay_fullscreen(modal ~= nil or (screen_id == "game" and won))
    layout()
    gfx.clear(G.PAPER)
    if screen_id == "chapters" then
        draw_campaign()
    elseif screen_id == "levels" then
        draw_levels()
    else
        draw_game()
    end
    if modal then
        if modal.kind == "help" then
            draw_help_overlay()
        else
            draw_locked_overlay()
        end
    elseif screen_id == "game" and won then
        draw_win_overlay()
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

local function flush_page()
    gfx.flush("page")
end

local function flush_full()
    gfx.flush("full")
end

local function cell_rect(position)
    local index = position - 1
    local row = math.floor(index / GRID_N)
    local column = index % GRID_N
    local board = ui.board
    return {
        x = board.x + column * (cell + tile_gap),
        y = board.y + row * (cell + tile_gap),
        w = cell,
        h = cell,
    }
end

local function changed_board_rect(before, after)
    local min_x
    local min_y
    local max_x
    local max_y
    local function add(position)
        if not position then
            return
        end
        local rect = cell_rect(position)
        min_x = min_x and math.min(min_x, rect.x) or rect.x
        min_y = min_y and math.min(min_y, rect.y) or rect.y
        max_x = max_x and math.max(max_x, rect.x + rect.w) or rect.x + rect.w
        max_y = max_y and math.max(max_y, rect.y + rect.h) or rect.y + rect.h
    end
    if before[1] ~= after[1] then
        add(before[1])
        add(after[1])
    end
    for index = 2, 5 do
        if before[index] ~= after[index] then
            add(before[index])
            add(after[index])
        end
    end
    if not min_x then
        return nil
    end
    return {
        x = min_x - 5,
        y = min_y - 5,
        w = max_x - min_x + 10,
        h = max_y - min_y + 10,
    }
end

local function perform_move(direction)
    if screen_id ~= "game" or modal or won then
        return
    end
    local result = try_move(direction)
    if not result then
        return
    end
    if won then
        complete_current_level()
    else
        mark_dirty()
        maybe_save()
    end
    draw_all()
    actions_since_full = actions_since_full + 1
    if won then
        actions_since_full = 0
        flush_page()
        play_win_sound()
        return
    end
    if actions_since_full >= FULL_REFRESH_AFTER then
        actions_since_full = 0
        flush_full()
        return
    end
    local changed = changed_board_rect(result.before, result.after)
    if changed then
        flush_fast(changed)
    end
    flush_fast(ui.stats)
    if result.before_solved ~= result.after_solved then
        flush_fast(expand_rect(ui.mission, 2))
    end
    if result.had_undo then
        flush_fast(expand_rect(ui.undo, 2))
    end
end

local function perform_undo(from_overlay)
    if screen_id ~= "game"
        or undo_remaining <= 0
        or #undo_stack == 0
        or (won and not from_overlay) then
        return
    end
    stop_sound()
    local before = snapshot_state()
    local before_solved = solved_count()
    local before_won = won
    local snapshot = table.remove(undo_stack)
    restore_snapshot(snapshot)
    undo_remaining = undo_remaining - 1
    win_info = nil
    local after = snapshot_state()
    local after_solved = solved_count()
    mark_dirty()
    maybe_save()
    draw_all()
    actions_since_full = actions_since_full + 1
    if before_won or from_overlay then
        actions_since_full = 0
        flush_page()
        return
    end
    if actions_since_full >= FULL_REFRESH_AFTER then
        actions_since_full = 0
        flush_full()
        return
    end
    local changed = changed_board_rect(before, after)
    if changed then
        flush_fast(changed)
    end
    flush_fast(ui.stats)
    if before_solved ~= after_solved then
        flush_fast(expand_rect(ui.mission, 2))
    end
    flush_fast(expand_rect(ui.undo, 2))
end

local function restart_level()
    if screen_id ~= "game" then
        return
    end
    stop_sound()
    states[current_level] = nil
    reset_level_state(current_level, nil)
    actions_since_full = 0
    mark_dirty()
    save_now()
    draw_all()
    flush_page()
end

local function open_help()
    modal = {kind = "help"}
    press_id = nil
    swipe_from = nil
    draw_all()
    flush_page()
end

local function close_modal()
    if modal and modal.kind == "help" then
        seen_help = true
        mark_dirty()
        save_now()
    end
    modal = nil
    press_id = nil
    swipe_from = nil
    draw_all()
    flush_page()
end

local function open_chapters()
    if screen_id == "game" and save_dirty then
        save_now()
    end
    undo_stack = {}
    screen_id = "chapters"
    modal = nil
    press_id = nil
    swipe_from = nil
    draw_all()
    flush_page()
end

local function open_levels(chapter_id)
    local target = valid_level(global_level(chapter_id or chapter, 1))
        and chapter_of(global_level(chapter_id or chapter, 1))
        or chapter
    if not chapter_unlocked(target) then
        modal = {kind = "locked", chapter = target}
        draw_all()
        flush_page()
        return
    end
    if screen_id == "game" and save_dirty then
        save_now()
    end
    undo_stack = {}
    chapter = target
    screen_id = "levels"
    modal = nil
    press_id = nil
    swipe_from = nil
    draw_all()
    flush_page()
end

local function select_level(level)
    local target = valid_level(level)
    if not target then
        return
    end
    if not level_unlocked(target) then
        modal = {kind = "locked", chapter = chapter_of(target)}
        draw_all()
        flush_page()
        return
    end
    if screen_id == "game" then
        sync_current_record()
    end
    stop_sound()
    current_level = target
    chapter = chapter_of(target)
    last_level = target
    screen_id = "game"
    modal = nil
    press_id = nil
    swipe_from = nil
    actions_since_full = 0
    local saved_state = nil
    if not (unpack_record(records[target])) then
        saved_state = states[target]
    end
    if not reset_level_state(target, saved_state) then
        return
    end
    mark_dirty()
    save_now()
    draw_all()
    flush_page()
end

local function next_level()
    if won and win_info and win_info.unlocked_chapter then
        select_level(global_level(win_info.unlocked_chapter, 1))
        return
    end
    if current_level < LEVEL_COUNT then
        local target = current_level + 1
        if level_unlocked(target) then
            select_level(target)
        else
            open_chapters()
        end
    else
        open_chapters()
    end
end

local function leave_app()
    if save_dirty then
        save_now()
    end
    stop_sound()
    restore_overlay_keys()
    if sys.drag_mode then
        pcall(sys.drag_mode, false)
    end
    if sys.exit then
        sys.exit()
    end
end

local function activate(id)
    if modal then
        if id == "modal_primary" then
            close_modal()
        end
        return
    end
    if screen_id == "chapters" then
        if id == "campaign_help" then
            open_help()
        elseif id == "campaign_continue" then
            select_level(continue_target())
        elseif type(id) == "string" and id:sub(1, 8) == "chapter_" then
            local target = tonumber(id:sub(9))
            if target then
                open_levels(target)
            end
        end
        return
    end
    if screen_id == "levels" then
        if id == "levels_back" then
            open_chapters()
        elseif id == "levels_continue" then
            select_level(chapter_continue_target(chapter))
        elseif id == "levels_help" then
            open_help()
        elseif type(id) == "string" and id:sub(1, 6) == "level_" then
            select_level(tonumber(id:sub(7)))
        end
        return
    end
    if screen_id == "game" then
        if won then
            if id == "win_undo" then
                perform_undo(true)
            elseif id == "win_restart" then
                restart_level()
            elseif id == "win_next" then
                next_level()
            end
            return
        end
        if id == "game_levels" then
            open_levels(chapter)
        elseif id == "game_help" then
            open_help()
        elseif id == "undo" then
            perform_undo(false)
        elseif id == "restart" then
            restart_level()
        end
    end
end

local function gesture_fallback(direction)
    if screen_id ~= "game" or modal or won then
        return
    end
    local now = current_ms()
    if now > 0 then
        if now - last_raw_ms < GESTURE_DEDUPE_MS
            or now - last_fallback_ms < GESTURE_DEDUPE_MS then
            return
        end
        last_fallback_ms = now
    end
    perform_move(direction)
end

local function left_soft_key()
    return is_landscape() and 2 or 0
end

local function right_soft_key()
    return is_landscape() and 0 or 2
end

function on_init()
    load_state()
    collect_garbage()
    chapter = chapter_of(last_level)
    screen_id = "chapters"
    modal = (not seen_help) and {kind = "help"} or nil
    press_id = nil
    swipe_from = nil
    actions_since_full = 0
    save_dirty = false
    save_dirty_at = nil
    save_dirty_count = 0
    if sys.drag_mode then
        pcall(sys.drag_mode, false)
    end
    layout()
    update_keys()
end

function on_draw()
    draw_all()
end

function on_exit()
    if save_dirty then
        save_now()
    end
    stop_sound()
    restore_overlay_keys()
    if sys.drag_mode then
        pcall(sys.drag_mode, false)
    end
end

function on_wake()
    draw_all()
    flush_page()
end

function on_key(key)
    layout()
    if modal then
        if key == left_soft_key() or key == right_soft_key() then
            close_modal()
        end
        return
    end
    if screen_id == "chapters" then
        if key == left_soft_key() then
            leave_app()
        elseif key == right_soft_key() then
            select_level(continue_target())
        end
        return
    end
    if screen_id == "levels" then
        if key == left_soft_key() then
            open_chapters()
        elseif key == right_soft_key() then
            select_level(chapter_continue_target(chapter))
        end
        return
    end
    if key == left_soft_key() then
        open_levels(chapter)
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
        if not press_id and screen_id == "game" and not modal and not won then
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
        if not start or screen_id ~= "game" or modal or won then
            return
        end
        local delta_x = x - start.x
        local delta_y = y - start.y
        local abs_x = math.abs(delta_x)
        local abs_y = math.abs(delta_y)
        local threshold = math.max(24, cell * 0.22)
        if abs_x < threshold and abs_y < threshold then
            return
        end
        local now = current_ms()
        if now > 0
            and (now - last_raw_ms < GESTURE_DEDUPE_MS
                or now - last_fallback_ms < GESTURE_DEDUPE_MS) then
            return
        end
        if now > 0 then
            last_raw_ms = now
        end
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
