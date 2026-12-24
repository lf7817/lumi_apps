local raw_gfx = gfx

local function gfx_int(value)
    return math.floor(tonumber(value) + 0.5)
end

local function gfx_opt_int(value)
    if value == nil then
        return nil
    end
    return gfx_int(value)
end

local gfx = {
    G = raw_gfx.G,
    size = function()
        local width, height = raw_gfx.size()
        return gfx_int(width), gfx_int(height)
    end,
    clear = function(color)
        if color == nil then
            return raw_gfx.clear()
        end
        return raw_gfx.clear(gfx_int(color))
    end,
    fill = function(x, y, width, height, color)
        return raw_gfx.fill(
            gfx_int(x),
            gfx_int(y),
            gfx_int(width),
            gfx_int(height),
            color
        )
    end,
    rrect = function(x, y, width, height, radius, color)
        return raw_gfx.rrect(
            gfx_int(x),
            gfx_int(y),
            gfx_int(width),
            gfx_int(height),
            gfx_int(radius),
            color
        )
    end,
    ring = function(x, y, width, height, radius, stroke, color)
        return raw_gfx.ring(
            gfx_int(x),
            gfx_int(y),
            gfx_int(width),
            gfx_int(height),
            gfx_int(radius),
            gfx_opt_int(stroke),
            color
        )
    end,
    line = function(x1, y1, x2, y2, stroke, color)
        return raw_gfx.line(
            gfx_int(x1),
            gfx_int(y1),
            gfx_int(x2),
            gfx_int(y2),
            gfx_opt_int(stroke),
            color
        )
    end,
    circle = function(cx, cy, radius, color)
        return raw_gfx.circle(
            gfx_int(cx),
            gfx_int(cy),
            gfx_int(radius),
            color
        )
    end,
    text = function(x, y, content, size, bold, color, align, max_width)
        local ix = gfx_int(x)
        local iy = gfx_int(y)
        local isize = gfx_opt_int(size)
        if max_width ~= nil then
            return raw_gfx.text(
                ix,
                iy,
                content,
                isize,
                bold,
                color,
                gfx_int(align or 0),
                gfx_int(max_width)
            )
        elseif align ~= nil then
            return raw_gfx.text(ix, iy, content, isize, bold, color, gfx_int(align))
        end
        return raw_gfx.text(ix, iy, content, isize, bold, color)
    end,
    flush = function(mode, x, y, width, height)
        if x == nil then
            return raw_gfx.flush(mode)
        end
        return raw_gfx.flush(
            mode,
            gfx_int(x),
            gfx_int(y),
            gfx_int(width),
            gfx_int(height)
        )
    end,
}

if raw_gfx.text_w then
    gfx.text_w = function(content, size, bold)
        return raw_gfx.text_w(content, gfx_opt_int(size), bold)
    end
end

local G = gfx.G

local SAVE_FILE = "save.json"
local SAVE_VERSION = 1
local CHAPTER_COUNT = 12
local LEVELS_PER_CHAPTER = 30
local LEVEL_COUNT = CHAPTER_COUNT * LEVELS_PER_CHAPTER
local UNLOCK_PER_CHAPTER = 20
local GRID_N = 10
local MAP_CHARS = 100
local MAX_UNDO = 300
local FULL_REFRESH_AFTER = 30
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
local last_level = 1
local seen_help = false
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

local function ensure_record(level)
    local record = records[level]
    if type(record) ~= "table" then
        record = {}
        records[level] = record
    end
    record.completed = record.completed == true
    record.best_moves = safe_nonneg(record.best_moves)
    record.best_pushes = safe_nonneg(record.best_pushes)
    record.stars = clamp(math.floor(tonumber(record.stars) or 0), 0, 3)
    return record
end

local function record_for(level)
    local record = records[level]
    if type(record) ~= "table" then
        return nil
    end
    return record
end

local function record_completed(level)
    local record = record_for(level)
    return record ~= nil and record.completed == true
end

local function chapter_completed_count(chapter_id)
    local count = 0
    local base = (chapter_id - 1) * LEVELS_PER_CHAPTER
    for local_id = 1, LEVELS_PER_CHAPTER do
        if record_completed(base + local_id) then
            count = count + 1
        end
    end
    return count
end

local function chapter_stars_count(chapter_id)
    local total = 0
    local base = (chapter_id - 1) * LEVELS_PER_CHAPTER
    for local_id = 1, LEVELS_PER_CHAPTER do
        local record = record_for(base + local_id)
        if record and record.completed then
            total = total + clamp(math.floor(tonumber(record.stars) or 0), 0, 3)
        end
    end
    return total
end

local function total_completed()
    local total = 0
    for chapter_id = 1, CHAPTER_COUNT do
        total = total + chapter_completed_count(chapter_id)
    end
    return total
end

local function total_stars()
    local total = 0
    for chapter_id = 1, CHAPTER_COUNT do
        total = total + chapter_stars_count(chapter_id)
    end
    return total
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
    return record_completed(level - 1)
end

local function continue_target()
    if valid_level(last_level)
        and level_unlocked(last_level)
        and not record_completed(last_level) then
        return last_level
    end
    for level = 1, LEVEL_COUNT do
        if level_unlocked(level) and not record_completed(level) then
            return level
        end
    end
    return valid_level(last_level) or 1
end

local function chapter_continue_target(chapter_id)
    local base = (chapter_id - 1) * LEVELS_PER_CHAPTER
    if valid_level(last_level)
        and chapter_of(last_level) == chapter_id
        and level_unlocked(last_level)
        and not record_completed(last_level) then
        return last_level
    end
    for local_id = 1, LEVELS_PER_CHAPTER do
        local level = base + local_id
        if level_unlocked(level) and not record_completed(level) then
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
        player = player,
        crates = {crates[1], crates[2], crates[3], crates[4]},
        moves = moves,
        pushes = pushes,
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
    end
    won = false
    return true
end

local function sync_current_record()
    if not level_ready or screen_id ~= "game" then
        return
    end
    local record = ensure_record(current_level)
    if record.completed then
        record.state = nil
        return
    end
    if moves > 0 and not won then
        record.state = {
            player = player,
            crates = {crates[1], crates[2], crates[3], crates[4]},
            moves = moves,
            pushes = pushes,
        }
    else
        record.state = nil
    end
end

local function save_now()
    sync_current_record()
    local saved_records = {}
    for level, record in pairs(records) do
        if type(record) == "table" then
            if record.completed then
                record.state = nil
            elseif type(record.state) ~= "table" then
                record.state = nil
            end
            saved_records[tostring(level)] = record
        end
    end
    local data = {
        version = SAVE_VERSION,
        last_level = last_level,
        seen_help = seen_help == true,
        records = saved_records,
    }
    local encoded_ok, encoded = pcall(json.encode, data)
    if not encoded_ok or type(encoded) ~= "string" then
        save_dirty = true
        if save_dirty_at == nil then
            save_dirty_at = current_ms()
        end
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
        return false
    end
    save_dirty = false
    save_dirty_at = nil
    save_dirty_count = 0
    return true
end

local function load_state()
    records = {}
    last_level = 1
    seen_help = false
    local read_ok, raw = pcall(fs.read, SAVE_FILE)
    if not read_ok or type(raw) ~= "string" or raw == "" then
        return
    end
    local decode_ok, data = pcall(json.decode, raw)
    if not decode_ok or type(data) ~= "table" then
        return
    end
    if tonumber(data.version) ~= SAVE_VERSION then
        return
    end
    last_level = valid_level(data.last_level) or 1
    seen_help = data.seen_help == true
    if type(data.records) ~= "table" then
        return
    end
    for key, item in pairs(data.records) do
        local level = valid_level(key)
        if level and type(item) == "table" then
            local record = ensure_record(level)
            record.completed = item.completed == true
            record.best_moves = safe_nonneg(item.best_moves)
            record.best_pushes = safe_nonneg(item.best_pushes)
            record.stars = clamp(math.floor(tonumber(item.stars) or 0), 0, 3)
            if not record.completed and type(item.state) == "table" then
                record.state = item.state
            else
                record.state = nil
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

    undo_stack[#undo_stack + 1] = before
    if #undo_stack > MAX_UNDO then
        table.remove(undo_stack, 1)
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
        had_undo = #undo_stack == 1,
    }
end

local function restore_snapshot(snapshot)
    player = snapshot.player
    crates = {
        snapshot.crates[1],
        snapshot.crates[2],
        snapshot.crates[3],
        snapshot.crates[4],
    }
    moves = snapshot.moves
    pushes = snapshot.pushes
    won = false
end

local function complete_current_level()
    local record = ensure_record(current_level)
    local stars = stars_for(current_level, moves)
    local previous_best = record.best_moves
    local new_best = previous_best == 0 or moves < previous_best
    local chapter_id = chapter_of(current_level)
    local unlocked_chapter = nil
    if local_level(current_level) == UNLOCK_PER_CHAPTER
        and chapter_id < CHAPTER_COUNT
        and not chapter_unlocked(chapter_id + 1) then
        unlocked_chapter = chapter_id + 1
    end
    record.completed = true
    record.state = nil
    record.stars = math.max(record.stars or 0, stars)
    if previous_best == 0 or moves < previous_best then
        record.best_moves = moves
    end
    if record.best_pushes == 0 or pushes < record.best_pushes then
        record.best_pushes = pushes
    end
    win_info = {
        stars = stars,
        new_best = new_best,
        par = current_par,
        moves = moves,
        pushes = pushes,
        best_moves = record.best_moves,
        unlocked_chapter = unlocked_chapter,
    }
    mark_dirty()
    save_now()
end

local TONE = {
    paper = G.PAPER,
    wash = 242,
    mist = 226,
    surface = G.SURFACE,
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

local function draw_card(box, radius, fill, border, stroke)
    gfx.rrect(box.x, box.y, box.w, box.h, radius, fill)
    if border and (stroke or 0) > 0 then
        gfx.ring(box.x, box.y, box.w, box.h, radius, stroke, border)
    end
end

local function draw_hatch(box, step, color)
    local left = math.floor(box.x + 3)
    local right = math.floor(box.x + box.w - 3)
    local y = box.y + step
    while y < box.y + box.h - 3 do
        gfx.line(left, y, right, y, 1, color)
        y = y + step
    end
end

local function draw_progress(x, y, width, height, value, maximum, fill, background, border)
    local ratio = 0
    if maximum and maximum > 0 then
        ratio = clamp(value / maximum, 0, 1)
    end
    gfx.rrect(x, y, width, height, math.floor(height / 2), background)
    if ratio > 0 then
        local inner = math.max(4, math.floor((width - 4) * ratio))
        gfx.rrect(x + 2, y + 2, inner, height - 4, math.max(2, math.floor((height - 4) / 2)), fill)
    end
    if border then
        gfx.ring(x, y, width, height, math.floor(height / 2), 1, border)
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

local function draw_pips(x, y, solved, count, size, gap)
    for index = 1, count do
        local px = x + (index - 1) * (size + gap)
        if index <= solved then
            gfx.rrect(px, y, size, size, 3, TONE.ink)
        else
            gfx.rrect(px, y, size, size, 3, TONE.paper)
            gfx.ring(px, y, size, size, 3, 2, TONE.ink)
        end
    end
end

local function draw_icon_button(box, kind)
    draw_card(box, 13, TONE.wash, TONE.ink, 2)
    local cx = box.x + box.w / 2
    local cy = box.y + box.h / 2
    if kind == "help" then
        gfx.text(cx, box.y + 9, "?", 27, true, TONE.ink, 1)
    elseif kind == "back" then
        local span = math.floor(math.min(box.w, box.h) * 0.18)
        gfx.line(cx + span, cy - span, cx - span, cy, 4, TONE.ink)
        gfx.line(cx - span, cy, cx + span, cy + span, 4, TONE.ink)
    elseif kind == "levels" then
        local tile = math.floor(math.min(box.w, box.h) * 0.16)
        local gap = 5
        local total = tile * 2 + gap
        local left = cx - total / 2
        local top = cy - total / 2
        for row = 0, 1 do
            for col = 0, 1 do
                gfx.rrect(left + col * (tile + gap), top + row * (tile + gap), tile, tile, 2, TONE.ink)
            end
        end
    end
end

local function draw_button(box, label, primary, disabled)
    local fill = primary and TONE.ink or TONE.paper
    local foreground = primary and TONE.paper or TONE.ink
    local border = disabled and TONE.line or TONE.ink
    if disabled then
        fill = TONE.mist
        foreground = TONE.muted
    end
    draw_card(box, 14, fill, border, 2)
    gfx.text(
        box.x + box.w / 2,
        box.y + math.floor((box.h - 28) / 2),
        label,
        22,
        true,
        foreground,
        1,
        box.w - 20
    )
end

local function draw_crate_glyph(x, y, size, filled)
    local body = filled and TONE.ink or TONE.paper
    local border = TONE.ink
    local detail = filled and TONE.paper or TONE.ink
    if not filled then
        gfx.rrect(x, y, size, size, math.max(4, math.floor(size * 0.12)), TONE.surface)
    else
        gfx.rrect(x, y, size, size, math.max(4, math.floor(size * 0.12)), TONE.ink)
    end
    gfx.ring(x, y, size, size, math.max(4, math.floor(size * 0.12)), 3, border)
    local pad = math.max(5, math.floor(size * 0.18))
    gfx.ring(x + pad, y + pad, size - pad * 2, size - pad * 2, 3, 2, detail)
    gfx.line(x + pad + 2, y + pad + 2, x + size - pad - 2, y + size - pad - 2, 2, detail)
    gfx.line(x + size - pad - 2, y + pad + 2, x + pad + 2, y + size - pad - 2, 2, detail)
    local nail = math.max(2, math.floor(size * 0.055))
    local inset = pad + 1
    gfx.fill(x + inset, y + inset, nail, nail, detail)
    gfx.fill(x + size - inset - nail, y + inset, nail, nail, detail)
    gfx.fill(x + inset, y + size - inset - nail, nail, nail, detail)
    gfx.fill(x + size - inset - nail, y + size - inset - nail, nail, nail, detail)
    if filled then
        local core = math.max(3, math.floor(size * 0.11))
        gfx.fill(x + size / 2 - core, y + size / 2 - core, core * 2, core * 2, TONE.paper)
    end
    return body
end

local function draw_brand(box)
    local glyph = math.min(44, box.h)
    draw_crate_glyph(box.x, box.y + math.floor((box.h - glyph) / 2), glyph, true)
    gfx.text(box.x + glyph + 14, box.y + 4, L("箱庭", "BOXOBAN"), 31, true, TONE.ink, 0)
    gfx.text(
        box.x + glyph + 15,
        box.y + 40,
        L("箱庭推箱子 · 360 关", "BOXOBAN · 360 LEVELS"),
        14,
        false,
        TONE.muted,
        0,
        box.w - glyph - 18
    )
end

local function draw_floor_tile(x, y, size)
    gfx.fill(x, y, size, size, TONE.paper)
    gfx.ring(x, y, size, size, 2, 1, TONE.mist)
end

local function draw_wall_tile(x, y, size)
    gfx.rrect(x + 1, y + 1, size - 2, size - 2, 4, TONE.surface)
    gfx.ring(x + 1, y + 1, size - 2, size - 2, 4, 2, TONE.ink)
    local inset = math.max(5, math.floor(size * 0.17))
    gfx.line(x + inset, y + inset, x + size - inset, y + inset, 1, TONE.paper)
    gfx.line(x + inset, y + inset, x + inset, y + size - inset, 1, TONE.paper)
    gfx.line(
        x + size - inset,
        y + inset,
        x + size - inset,
        y + size - inset,
        1,
        TONE.muted
    )
    gfx.line(
        x + inset,
        y + size - inset,
        x + size - inset,
        y + size - inset,
        1,
        TONE.muted
    )
end

local function draw_goal_mark(x, y, size)
    local cx = x + size / 2
    local cy = y + size / 2
    local outer = math.max(7, math.floor(size * 0.25))
    local inner = math.max(3, math.floor(size * 0.11))
    gfx.circle(cx, cy, outer, TONE.wash)
    gfx.circle(cx, cy, outer - 2, TONE.paper)
    gfx.circle(cx, cy, outer - 3, TONE.ink)
    gfx.circle(cx, cy, outer - 5, TONE.paper)
    gfx.circle(cx, cy, inner, TONE.ink)
end

local function draw_crate_tile(x, y, size, settled)
    local pad = math.max(4, math.floor(size * 0.09))
    local body = settled and TONE.line or TONE.surface
    gfx.rrect(x + pad + 3, y + pad + 3, size - pad * 2, size - pad * 2, 6, TONE.muted)
    gfx.rrect(x + pad, y + pad, size - pad * 2, size - pad * 2, 6, body)
    gfx.ring(x + pad, y + pad, size - pad * 2, size - pad * 2, 6, 3, TONE.ink)
    local inner = pad + math.max(5, math.floor(size * 0.11))
    gfx.ring(
        x + inner,
        y + inner,
        size - inner * 2,
        size - inner * 2,
        3,
        2,
        TONE.ink
    )
    gfx.line(x + inner + 2, y + inner + 2, x + size - inner - 2, y + size - inner - 2, 2, TONE.ink)
    gfx.line(x + size - inner - 2, y + inner + 2, x + inner + 2, y + size - inner - 2, 2, TONE.ink)
    local nail = math.max(2, math.floor(size * 0.055))
    local nx = x + inner - nail / 2
    local ny = y + inner - nail / 2
    gfx.fill(nx, ny, nail, nail, TONE.ink)
    gfx.fill(x + size - inner - nail / 2, ny, nail, nail, TONE.ink)
    gfx.fill(nx, y + size - inner - nail / 2, nail, nail, TONE.ink)
    gfx.fill(x + size - inner - nail / 2, y + size - inner - nail / 2, nail, nail, TONE.ink)
    if settled then
        local cx = x + size / 2
        local cy = y + size / 2
        local core = math.max(4, math.floor(size * 0.1))
        gfx.fill(cx - core, cy - core, core * 2, core * 2, TONE.paper)
        gfx.ring(cx - core, cy - core, core * 2, core * 2, 2, 2, TONE.ink)
    end
end

local function draw_player_tile(x, y, size)
    local cx = x + size / 2
    local cy = y + size / 2
    local head = math.max(6, math.floor(size * 0.115))
    local body_w = math.max(13, math.floor(size * 0.34))
    local body_h = math.max(15, math.floor(size * 0.34))
    gfx.circle(cx + 3, cy + size * 0.26, body_w * 0.52, TONE.line)
    gfx.circle(cx, cy - size * 0.18, head, TONE.ink)
    gfx.rrect(
        cx - body_w / 2,
        cy - size * 0.03,
        body_w,
        body_h,
        math.max(4, math.floor(body_w * 0.32)),
        TONE.ink
    )
    gfx.fill(
        cx - body_w / 2 + 3,
        cy + body_h * 0.30,
        body_w - 6,
        3,
        TONE.paper
    )
end

local function board_cell_background(index)
    if walls[index] then
        return "wall"
    elseif goals[index] then
        return "goal"
    end
    return "floor"
end

local function draw_board()
    local board = ui.board
    if not board then
        return
    end
    gfx.rrect(board.x - 5, board.y - 1, board.w + 11, board.h + 11, 14, TONE.surface)
    draw_card(
        {x = board.x - 9, y = board.y - 9, w = board.w + 18, h = board.h + 18},
        14,
        TONE.paper,
        TONE.ink,
        3
    )
    local gap = board.gap
    local size = cell
    for row = 0, GRID_N - 1 do
        for col = 0, GRID_N - 1 do
            local index = row * GRID_N + col + 1
            local tx = board.x + col * (size + gap)
            local ty = board.y + row * (size + gap)
            local kind = board_cell_background(index)
            if kind == "wall" then
                draw_floor_tile(tx, ty, size)
                draw_wall_tile(tx, ty, size)
            elseif kind == "goal" then
                draw_floor_tile(tx, ty, size)
                draw_goal_mark(tx, ty, size)
            else
                draw_floor_tile(tx, ty, size)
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

local function draw_footer(text, right_text)
    local x = ui.footer_x or 30
    local y = ui.footer_y or (H - 56)
    local width = ui.footer_w or (W - x * 2)
    local right_width = 0
    if right_text then
        right_width = math.min(
            140,
            math.max(40, math.ceil(text_width(right_text, 14, false)) + 12)
        )
    end
    local gap = right_text and 8 or 0
    local left_width = width - right_width - gap
    local left_size = 15
    if text_width(text, left_size, false) > left_width then
        left_size = 14
        if text_width(text, left_size, false) > left_width then
            left_size = 13
        end
    end
    gfx.text(x, y, text, left_size, false, TONE.muted, 0, left_width)
    if right_text then
        gfx.text(x + width, y, right_text, 14, false, TONE.muted, 2, right_width)
    end
end

local function layout_campaign()
    ui.landscape = W > H
    if ui.landscape then
        ui.brand = {x = 36, y = 18, w = 286, h = 54}
        ui.help = {x = 388 - 54, y = 20, w = 54, h = 54}
        ui.hero = {x = 36, y = 96, w = 352, h = 198}
        ui.stats = {x = 36, y = 310, w = 352, h = 104}
        ui.grid = {x = 416, y = 94, w = W - 452, h = H - 126}
        ui.footer_x = 36
        ui.footer_y = H - 56
        ui.footer_w = 352
        ui.chapter_cols = 4
        ui.chapter_rows = 3
    else
        ui.brand = {x = 30, y = 16, w = W - 150, h = 56}
        ui.help = {x = W - 84, y = 18, w = 54, h = 54}
        ui.hero = {x = 30, y = 102, w = W - 60, h = 190}
        ui.stats = {x = 30, y = 310, w = W - 60, h = 74}
        ui.grid = {x = 30, y = 402, w = W - 60, h = H - 490}
        ui.footer_x = 30
        ui.footer_y = H - 58
        ui.footer_w = W - 60
        ui.chapter_cols = 3
        ui.chapter_rows = 4
    end
    local gap = 14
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
        ui.back = {x = 36, y = 24, w = 54, h = 54}
        ui.help = {x = 36 + 232, y = 24, w = 54, h = 54}
        ui.left = {x = 36, y = 24, w = 286, h = H - 48}
        ui.summary = {x = 36, y = 232, w = 286, h = 188}
        ui.grid = {x = 350, y = 88, w = W - 384, h = H - 118}
        ui.footer_x = 36
        ui.footer_y = H - 48
        ui.footer_w = 286
        ui.level_cols = 6
        ui.level_rows = 5
    else
        ui.back = {x = 30, y = 24, w = 54, h = 54}
        ui.help = {x = W - 84, y = 24, w = 54, h = 54}
        ui.summary = {x = 30, y = 100, w = W - 60, h = 76}
        ui.grid = {x = 30, y = 196, w = W - 60, h = H - 266}
        ui.footer_x = 30
        ui.footer_y = H - 48
        ui.footer_w = W - 60
        ui.level_cols = 5
        ui.level_rows = 6
    end
    local gap = 12
    local tile_w = math.floor(
        (ui.grid.w - (ui.level_cols - 1) * gap) / ui.level_cols
    )
    local tile_h = math.floor(
        (ui.grid.h - (ui.level_rows - 1) * gap) / ui.level_rows
    )
    ui.level_tiles = {}
    for local_id = 1, LEVELS_PER_CHAPTER do
        local col = (local_id - 1) % ui.level_cols
        local row = math.floor((local_id - 1) / ui.level_cols)
        ui.level_tiles[local_id] = {
            x = ui.grid.x + col * (tile_w + gap),
            y = ui.grid.y + row * (tile_h + gap),
            w = tile_w,
            h = tile_h,
        }
    end
end

local function layout_game()
    ui.landscape = W > H
    tile_gap = 2
    if ui.landscape then
        local max_w = W - 390 - 48
        local max_h = H - 54
        cell = math.floor(
            math.min(63, (max_w - 9 * tile_gap) / GRID_N, (max_h - 9 * tile_gap) / GRID_N)
        )
        cell = math.max(56, cell)
        local side = cell * GRID_N + tile_gap * (GRID_N - 1)
        local board_x = 24
        local board_y = math.floor((H - side) / 2)
        ui.board = {
            x = board_x,
            y = board_y,
            w = side,
            h = side,
            cell = cell,
            gap = tile_gap,
        }
        local panel_x = board_x + side + 24
        local panel_w = W - panel_x - 30
        ui.panel = {x = panel_x, y = 24, w = panel_w, h = H - 48}
        ui.level_button = {x = panel_x, y = 24, w = 54, h = 54}
        ui.help_button = {x = panel_x + panel_w - 54, y = 24, w = 54, h = 54}
        ui.title = {x = panel_x + 64, y = 20, w = panel_w - 128, h = 62}
        ui.identity = {x = panel_x, y = 84, w = panel_w, h = 92}
        local stat_gap = 12
        local stat_w = math.floor((panel_w - stat_gap) / 2)
        ui.stats = {x = panel_x, y = 190, w = panel_w, h = 86}
        ui.stat_cards = {
            {x = panel_x, y = 190, w = stat_w, h = 86},
            {x = panel_x + stat_w + stat_gap, y = 190, w = stat_w, h = 86},
        }
        ui.mission = {x = panel_x, y = 288, w = panel_w, h = 74}
        ui.hint = {x = panel_x, y = 374, w = panel_w, h = 114}
        local button_w = math.floor((panel_w - 12) / 2)
        ui.undo = {x = panel_x, y = H - 126, w = button_w, h = 84}
        ui.restart = {x = panel_x + button_w + 12, y = H - 126, w = button_w, h = 84}
    else
        ui.level_button = {x = 24, y = 20, w = 58, h = 58}
        ui.help_button = {x = W - 82, y = 20, w = 58, h = 58}
        ui.title = {x = 90, y = 18, w = W - 180, h = 64}
        ui.stats = {x = 24, y = 92, w = W - 48, h = 72}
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
        local button_gap = 12
        local button_w = math.floor((W - 48 - button_gap) / 2)
        ui.undo = {x = 24, y = H - 128, w = button_w, h = 86}
        ui.restart = {
            x = 24 + button_w + button_gap,
            y = H - 128,
            w = button_w,
            h = 86,
        }
        ui.mission = {x = 24, y = H - 194, w = W - 48, h = 48}
        ui.hint = ui.mission
        local region_top = 174
        local region_bottom = ui.mission.y - 18
        local max_w = W - 48
        cell = math.floor(
            math.min(
                63,
                (max_w - 9 * tile_gap) / GRID_N,
                (region_bottom - region_top - 9 * tile_gap) / GRID_N
            )
        )
        cell = math.max(56, cell)
        local side = cell * GRID_N + tile_gap * (GRID_N - 1)
        ui.board = {
            x = math.floor((W - side) / 2),
            y = region_top + math.floor((region_bottom - region_top - side) / 2),
            w = side,
            h = side,
            cell = cell,
            gap = tile_gap,
        }
    end
end

local function layout_modal()
    if modal and modal.kind == "help" then
        local card_w = math.min(580, W - 60)
        local card_h = 500
        local card_x = math.floor((W - card_w) / 2)
        local card_y = math.floor((H - card_h) / 2)
        ui.modal_card = {x = card_x, y = card_y, w = card_w, h = card_h}
        ui.modal_primary = {
            x = card_x + 24,
            y = card_y + card_h - 92,
            w = card_w - 48,
            h = 68,
        }
    else
        local card_w = math.min(480, W - 60)
        local card_h = 300
        local card_x = math.floor((W - card_w) / 2)
        local card_y = math.floor((H - card_h) / 2)
        ui.modal_card = {x = card_x, y = card_y, w = card_w, h = card_h}
        ui.modal_primary = {
            x = card_x + 24,
            y = card_y + card_h - 82,
            w = card_w - 48,
            h = 58,
        }
    end
end

local function layout_win()
    local card_w = math.min(560, W - 60)
    local card_h = 430
    local card_x = math.floor((W - card_w) / 2)
    local card_y = math.floor((H - card_h) / 2)
    ui.win_card = {x = card_x, y = card_y, w = card_w, h = card_h}
    local gap = 12
    local button_w = math.floor((card_w - 48 - gap * 2) / 3)
    local button_y = card_y + card_h - 94
    ui.win_undo = {x = card_x + 24, y = button_y, w = button_w, h = 68}
    ui.win_restart = {
        x = card_x + 24 + button_w + gap,
        y = button_y,
        w = button_w,
        h = 68,
    }
    ui.win_next = {
        x = card_x + 24 + (button_w + gap) * 2,
        y = button_y,
        w = button_w,
        h = 68,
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

local function draw_campaign_hero()
    local box = ui.hero
    draw_card(box, 20, TONE.wash, TONE.ink, 3)
    local target = continue_target()
    local all_done = total_completed() >= LEVEL_COUNT
    local inner_x = box.x + 24
    local inner_w = box.w - 48
    local chapter_id = chapter_of(target)
    local local_id = local_level(target)
    if ui.landscape then
        gfx.text(inner_x, box.y + 14, L("继续挑战", "CONTINUE"), 14, false, TONE.muted, 0)
        gfx.text(
            box.x + box.w - 24,
            box.y + 8,
            string.format("%03d / 360", total_completed()),
            24,
            true,
            TONE.ink,
            2,
            150
        )
        if all_done then
            gfx.text(
                inner_x,
                box.y + 44,
                L("全部完成", "ALL CLEAR"),
                27,
                true,
                TONE.ink,
                0,
                inner_w
            )
            gfx.text(
                inner_x,
                box.y + 82,
                L("360 个 Boxoban 关卡已全部通关", "All 360 Boxoban levels cleared"),
                15,
                false,
                TONE.muted,
                0,
                inner_w
            )
        else
            gfx.text(
                inner_x,
                box.y + 42,
                L(
                    string.format("第 %02d 卷 · 第 %02d 关", chapter_id, local_id),
                    string.format("CH %02d · LEVEL %02d", chapter_id, local_id)
                ),
                27,
                true,
                TONE.ink,
                0,
                inner_w
            )
            gfx.text(
                inner_x,
                box.y + 80,
                chapter_name(chapter_id),
                16,
                false,
                TONE.muted,
                0,
                inner_w
            )
        end
    else
        gfx.text(inner_x, box.y + 18, L("继续挑战", "CONTINUE"), 15, false, TONE.muted, 0)
        if all_done then
            gfx.text(
                inner_x,
                box.y + 44,
                L("全部完成", "ALL CLEAR"),
                30,
                true,
                TONE.ink,
                0,
                box.w - 154
            )
            gfx.text(
                inner_x,
                box.y + 86,
                L("360 个 Boxoban 关卡已全部通关", "All 360 Boxoban levels cleared"),
                16,
                false,
                TONE.muted,
                0,
                box.w - 155
            )
        else
            gfx.text(
                inner_x,
                box.y + 44,
                L(
                    string.format("第 %02d 卷 · 第 %02d 关", chapter_id, local_id),
                    string.format("CH %02d · LEVEL %02d", chapter_id, local_id)
                ),
                29,
                true,
                TONE.ink,
                0,
                box.w - 154
            )
            gfx.text(
                inner_x,
                box.y + 86,
                chapter_name(chapter_id),
                18,
                false,
                TONE.muted,
                0,
                box.w - 165
            )
        end
        gfx.text(
            box.x + box.w - 28,
            box.y + 24,
            string.format("%03d", total_completed()),
            46,
            true,
            TONE.ink,
            2
        )
        gfx.text(
            box.x + box.w - 28,
            box.y + 82,
            "/ 360",
            17,
            false,
            TONE.muted,
            2
        )
        gfx.text(
            box.x + box.w - 28,
            box.y + 104,
            L("已完成", "CLEARED"),
            14,
            false,
            TONE.muted,
            2
        )
    end
    local bar_x = inner_x
    local bar_y = box.y + box.h - 44
    local bar_w = box.w - 184
    draw_progress(
        bar_x,
        bar_y,
        bar_w,
        11,
        total_completed(),
        LEVEL_COUNT,
        TONE.ink,
        TONE.surface,
        TONE.ink
    )
    local button = {
        x = box.x + box.w - 142,
        y = box.y + box.h - 64,
        w = 116,
        h = 48,
    }
    draw_button(button, all_done and L("查看", "VIEW") or L("继续", "GO"), true, false)
end

local function draw_campaign_stats()
    local box = ui.stats
    local cards
    if ui.landscape then
        local gap = 8
        local width = math.floor((box.w - gap * 2) / 3)
        cards = {
            {x = box.x, y = box.y, w = width, h = box.h},
            {x = box.x + width + gap, y = box.y, w = width, h = box.h},
            {x = box.x + (width + gap) * 2, y = box.y, w = width, h = box.h},
        }
    else
        local gap = 15
        local width = math.floor((box.w - gap * 2) / 3)
        cards = {
            {x = box.x, y = box.y, w = width, h = box.h},
            {x = box.x + width + gap, y = box.y, w = width, h = box.h},
            {x = box.x + (width + gap) * 2, y = box.y, w = width, h = box.h},
        }
    end
    local values = {
        string.format("%d/%d", total_completed(), LEVEL_COUNT),
        string.format("%d/%d", total_stars(), LEVEL_COUNT * 3),
        string.format("%d/30", chapter_completed_count(chapter_of(continue_target()))),
    }
    local labels = {
        L("已完成", "CLEARED"),
        L("星星", "STARS"),
        L("当前卷", "THIS VOL"),
    }
    for index = 1, 3 do
        local card = cards[index]
        draw_card(card, 14, TONE.paper, TONE.line, 1)
        gfx.text(card.x + 14, card.y + 12, labels[index], 14, false, TONE.muted, 0, card.w - 28)
        gfx.text(
            card.x + card.w / 2,
            card.y + math.floor(card.h * 0.42),
            values[index],
            ui.landscape and 22 or 25,
            true,
            TONE.ink,
            1,
            card.w - 16
        )
    end
end

local function draw_chapter_card(chapter_id, box)
    local unlocked = chapter_unlocked(chapter_id)
    local completed = chapter_completed_count(chapter_id)
    local target_chapter = chapter_of(continue_target())
    local active = target_chapter == chapter_id and unlocked
    local fill = unlocked and (active and TONE.paper or TONE.wash) or TONE.mist
    draw_card(box, 16, fill, unlocked and TONE.ink or TONE.line, active and 4 or 2)
    if not unlocked then
        draw_hatch({x = box.x + 4, y = box.y + 4, w = box.w - 8, h = box.h - 8}, 11, TONE.surface)
    end
    gfx.text(
        box.x + 15,
        box.y + 12,
        string.format("%02d", chapter_id),
        math.min(40, math.floor(box.h * 0.27)),
        true,
        unlocked and TONE.ink or TONE.muted,
        0
    )
    local tier = chapter_tier(chapter_id)
    local pill_w = 64
    local pill = {x = box.x + box.w - pill_w - 12, y = box.y + 13, w = pill_w, h = 24}
    draw_card(pill, 12, unlocked and TONE.ink or TONE.line, nil, 0)
    gfx.text(
        pill.x + pill.w / 2,
        pill.y + 3,
        tier_name(tier),
        13,
        true,
        TONE.paper,
        1,
        pill.w - 4
    )
    local name_y = box.y + math.min(58, math.floor(box.h * 0.37))
    local name_size = ui.landscape and 18 or 19
    local name_max = box.w - 30
    local chapter_title = chapter_name(chapter_id)
    while name_size > 13
        and text_width(chapter_title, name_size, true) > name_max do
        name_size = name_size - 1
    end
    gfx.text(
        box.x + 15,
        name_y,
        chapter_title,
        name_size,
        true,
        unlocked and TONE.ink or TONE.muted,
        0,
        name_max
    )
    local bar_y = box.y + box.h - 34
    draw_progress(
        box.x + 15,
        bar_y,
        box.w - 30,
        8,
        completed,
        LEVELS_PER_CHAPTER,
        unlocked and TONE.ink or TONE.line,
        unlocked and TONE.surface or TONE.line,
        nil
    )
    local status
    if not unlocked then
        status = string.format(L("需前一卷 %d 关", "Need %d clears"), UNLOCK_PER_CHAPTER)
    elseif completed >= LEVELS_PER_CHAPTER then
        status = L("已通关", "CLEARED")
    elseif completed > 0 then
        status = string.format(L("%d / 30 关", "%d / 30"), completed)
    else
        status = L("已解锁", "OPEN")
    end
    gfx.text(
        box.x + 15,
        box.y + box.h - 22,
        status,
        13,
        false,
        unlocked and TONE.muted or TONE.muted,
        0,
        box.w - 30
    )
    if active then
        local tag = {x = box.x + box.w - 58, y = box.y + box.h - 27, w = 44, h = 19}
        draw_card(tag, 9, TONE.ink, nil, 0)
        gfx.text(tag.x + tag.w / 2, tag.y + 1, L("继续", "GO"), 12, true, TONE.paper, 1)
    end
end

local function draw_campaign()
    draw_brand(ui.brand)
    draw_icon_button(ui.help, "help")
    draw_campaign_hero()
    draw_campaign_stats()
    for chapter_id = 1, CHAPTER_COUNT do
        draw_chapter_card(chapter_id, ui.chapter_cards[chapter_id])
    end
    draw_footer(
        L("完成本卷 20 关，解锁下一卷", "Clear 20 · next volume"),
        string.format(L("%d 卷 · %d 关", "%d VOL · %d LV"), CHAPTER_COUNT, LEVEL_COUNT)
    )
end

local function draw_level_tile(level, local_id, box)
    local locked = not level_unlocked(level)
    local record = record_for(level)
    local completed = record ~= nil and record.completed == true
    local active = current_level == level or last_level == level
    local fill = TONE.paper
    local border = TONE.line
    local stroke = 2
    if active then
        fill = TONE.ink
        border = TONE.ink
        stroke = 3
    elseif locked then
        fill = TONE.mist
        border = TONE.line
        stroke = 1
    elseif completed then
        fill = TONE.wash
        border = TONE.ink
        stroke = 3
    end
    draw_card(box, 14, fill, border, stroke)
    if locked then
        draw_hatch({x = box.x + 4, y = box.y + 4, w = box.w - 8, h = box.h - 8}, 10, TONE.surface)
    end
    local number_color = active and TONE.paper or (locked and TONE.muted or TONE.ink)
    gfx.text(
        box.x + 12,
        box.y + 8,
        string.format("%02d", local_id),
        math.min(31, math.floor(box.h * 0.28)),
        true,
        number_color,
        0
    )
    if locked then
        local lock_w = 18
        local cx = box.x + box.w / 2
        local cy = box.y + math.floor(box.h * 0.60)
        gfx.ring(cx - lock_w / 2, cy - lock_w / 2, lock_w, lock_w, 5, 3, TONE.muted)
        gfx.fill(cx - lock_w / 2 - 3, cy, lock_w + 6, lock_w * 0.72, TONE.muted)
        gfx.text(
            box.x + box.w / 2,
            box.y + box.h - 25,
            L("锁定", "LOCKED"),
            12,
            false,
            TONE.muted,
            1,
            box.w - 8
        )
    else
        local stars = completed and clamp(math.floor(tonumber(record.stars) or 0), 0, 3) or 0
        draw_stars(
            box.x + box.w / 2,
            box.y + math.floor(box.h * 0.66),
            stars,
            math.max(7, math.floor(box.w * 0.075)),
            math.max(17, math.floor(box.w * 0.17)),
            active and TONE.paper or TONE.ink
        )
        local status = completed and string.format(L("最佳 %d 步", "BEST %d"), record.best_moves)
            or (local_id == 1 and L("可挑战", "READY") or L("未完成", "OPEN"))
        gfx.text(
            box.x + box.w / 2,
            box.y + box.h - 25,
            status,
            12,
            false,
            active and TONE.paper or TONE.muted,
            1,
            box.w - 8
        )
    end
end

local function draw_levels()
    local base = (chapter - 1) * LEVELS_PER_CHAPTER
    if ui.landscape then
        draw_icon_button(ui.back, "back")
        draw_icon_button(ui.help, "help")
        gfx.text(36, 90, string.format("%02d", chapter), 68, true, TONE.ink, 0)
        gfx.text(36, 176, chapter_name(chapter), 25, true, TONE.ink, 0, 286)
        gfx.text(36, 209, tier_name(chapter_tier(chapter)), 15, false, TONE.muted, 0)
        local summary = ui.summary
        draw_card(summary, 18, TONE.wash, TONE.ink, 2)
        gfx.text(summary.x + 18, summary.y + 18, L("本卷进度", "VOLUME PROGRESS"), 15, false, TONE.muted, 0)
        gfx.text(
            summary.x + 18,
            summary.y + 46,
            string.format(L("%d / 30 关", "%d / 30 CLEAR"), chapter_completed_count(chapter)),
            25,
            true,
            TONE.ink,
            0
        )
        draw_progress(
            summary.x + 18,
            summary.y + 86,
            summary.w - 36,
            11,
            chapter_completed_count(chapter),
            LEVELS_PER_CHAPTER,
            TONE.ink,
            TONE.surface,
            TONE.ink
        )
        gfx.text(
            summary.x + 18,
            summary.y + 110,
            string.format(L("星 %d / 90", "STARS %d / 90"), chapter_stars_count(chapter)),
            18,
            true,
            TONE.ink,
            0
        )
        gfx.text(
            summary.x + 18,
            summary.y + 140,
            L("完成 20 关解锁下一卷", "Clear 20 to unlock next volume"),
            14,
            false,
            TONE.muted,
            0,
            summary.w - 36
        )
    else
        draw_icon_button(ui.back, "back")
        draw_icon_button(ui.help, "help")
        gfx.text(
            102,
            22,
            string.format(L("第 %02d 卷 · %s", "VOL %02d · %s"), chapter, chapter_name(chapter)),
            25,
            true,
            TONE.ink,
            0,
            W - 205
        )
        gfx.text(102, 55, tier_name(chapter_tier(chapter)), 14, false, TONE.muted, 0)
        local summary = ui.summary
        draw_card(summary, 14, TONE.wash, TONE.ink, 2)
        gfx.text(
            summary.x + 16,
            summary.y + 12,
            string.format(L("完成 %d / 30  ·  星 %d / 90", "%d / 30 CLEAR  ·  %d / 90 STARS"), chapter_completed_count(chapter), chapter_stars_count(chapter)),
            17,
            true,
            TONE.ink,
            0,
            summary.w - 32
        )
        draw_progress(
            summary.x + 16,
            summary.y + 43,
            summary.w - 32,
            11,
            chapter_completed_count(chapter),
            LEVELS_PER_CHAPTER,
            TONE.ink,
            TONE.surface,
            TONE.ink
        )
        gfx.text(
            summary.x + summary.w - 16,
            summary.y + 58,
            L("完成 20 关解锁下一卷", "20 clears unlock next volume"),
            12,
            false,
            TONE.muted,
            2,
            summary.w - 32
        )
    end
    for local_id = 1, LEVELS_PER_CHAPTER do
        draw_level_tile(base + local_id, local_id, ui.level_tiles[local_id])
    end
    draw_footer(
        L("滑动操作 · 星数取决于步数效率", "Swipe · moves earn stars"),
        string.format("%d / 30", chapter_completed_count(chapter))
    )
end

local function draw_game_title()
    local chapter_id = chapter_of(current_level)
    local local_id = local_level(current_level)
    if ui.landscape then
        draw_icon_button(ui.level_button, "levels")
        draw_icon_button(ui.help_button, "help")
        gfx.text(ui.title.x + ui.title.w / 2, ui.title.y + 12, L("当前关卡", "NOW PLAYING"), 14, false, TONE.muted, 1)
        local identity = ui.identity
        gfx.text(
            identity.x,
            identity.y,
            string.format("%02d-%02d", chapter_id, local_id),
            51,
            true,
            TONE.ink,
            0
        )
        gfx.text(
            identity.x,
            identity.y + 60,
            chapter_name(chapter_id),
            19,
            true,
            TONE.ink,
            0,
            identity.w
        )
        local record = record_for(current_level)
        if record and record.completed then
            draw_stars(
                identity.x + identity.w - 48,
                identity.y + 28,
                clamp(math.floor(tonumber(record.stars) or 0), 0, 3),
                11,
                28,
                TONE.ink
            )
        end
    else
        draw_icon_button(ui.level_button, "levels")
        draw_icon_button(ui.help_button, "help")
        gfx.text(
            ui.title.x + ui.title.w / 2,
            ui.title.y + 4,
            string.format("%02d-%02d", chapter_id, local_id),
            26,
            true,
            TONE.ink,
            1
        )
        gfx.text(
            ui.title.x + ui.title.w / 2,
            ui.title.y + 36,
            chapter_name(chapter_id),
            14,
            false,
            TONE.muted,
            1,
            ui.title.w
        )
    end
end

local function draw_game_stats()
    if ui.landscape then
        local labels = {L("步数", "MOVES"), L("推箱", "PUSHES")}
        local values = {tostring(moves), tostring(pushes)}
        for index = 1, 2 do
            local card = ui.stat_cards[index]
            draw_card(card, 14, TONE.paper, TONE.line, 1)
            gfx.text(card.x + 14, card.y + 12, labels[index], 14, false, TONE.muted, 0)
            gfx.text(
                card.x + card.w - 14,
                card.y + 26,
                values[index],
                34,
                true,
                TONE.ink,
                2
            )
        end
    else
        local labels = {L("步数", "MOVES"), L("推箱", "PUSHES"), L("参考", "PAR")}
        local values = {
            tostring(moves),
            tostring(pushes),
            current_par > 0 and tostring(current_par) or "—",
        }
        for index = 1, 3 do
            local card = ui.stat_cards[index]
            draw_card(card, 12, TONE.paper, TONE.line, 1)
            gfx.text(card.x + 12, card.y + 10, labels[index], 13, false, TONE.muted, 0)
            gfx.text(
                card.x + card.w - 12,
                card.y + 23,
                values[index],
                28,
                true,
                TONE.ink,
                2
            )
        end
    end
end

local function draw_gesture_motif(x, y, size, color)
    local cx = x + size / 2
    local cy = y + size / 2
    local arm = size * 0.30
    local arrow = size * 0.11
    gfx.line(cx, cy - arm, cx, cy + arm, 2, color)
    gfx.line(cx - arm, cy, cx + arm, cy, 2, color)
    gfx.line(cx, cy - arm, cx - arrow, cy - arm + arrow, 2, color)
    gfx.line(cx, cy - arm, cx + arrow, cy - arm + arrow, 2, color)
    gfx.line(cx, cy + arm, cx - arrow, cy + arm - arrow, 2, color)
    gfx.line(cx, cy + arm, cx + arrow, cy + arm - arrow, 2, color)
    gfx.line(cx - arm, cy, cx - arm + arrow, cy - arrow, 2, color)
    gfx.line(cx - arm, cy, cx - arm + arrow, cy + arrow, 2, color)
    gfx.line(cx + arm, cy, cx + arm - arrow, cy - arrow, 2, color)
    gfx.line(cx + arm, cy, cx + arm - arrow, cy + arrow, 2, color)
end

local function draw_game_mission()
    local solved = solved_count()
    if ui.landscape then
        local card = ui.mission
        draw_card(card, 14, TONE.wash, TONE.ink, 2)
        gfx.text(card.x + 16, card.y + 12, L("归位进度", "ON TARGETS"), 14, false, TONE.muted, 0)
        draw_pips(card.x + 16, card.y + 40, solved, 4, 14, 7)
        gfx.text(
            card.x + card.w - 16,
            card.y + 12,
            string.format("%d / 4", solved),
            18,
            true,
            TONE.ink,
            2
        )
        gfx.text(
            card.x + card.w - 16,
            card.y + 38,
            current_par > 0 and string.format(L("参考 %d 步", "PAR %d"), current_par)
                or L("参考 —", "PAR —"),
            15,
            false,
            TONE.muted,
            2
        )
        local hint = ui.hint
        draw_card(hint, 16, TONE.paper, TONE.line, 1)
        draw_gesture_motif(hint.x + 22, hint.y + 26, 54, TONE.ink)
        gfx.text(hint.x + 96, hint.y + 26, L("滑动棋盘移动", "SWIPE THE BOARD"), 20, true, TONE.ink, 0)
        gfx.text(
            hint.x + 96,
            hint.y + 58,
            L("每次一格 · 只能推，不能拉", "One cell · push, never pull"),
            14,
            false,
            TONE.muted,
            0,
            hint.w - 112
        )
    else
        local bar = ui.mission
        draw_card(bar, 12, TONE.wash, TONE.line, 1)
        draw_gesture_motif(bar.x + 9, bar.y + 6, 36, TONE.ink)
        gfx.text(
            bar.x + 50,
            bar.y + 14,
            L("滑动移动 · 已归位", "SWIPE TO MOVE · TARGETS"),
            15,
            false,
            TONE.muted,
            0,
            bar.w - 190
        )
        gfx.text(
            bar.x + bar.w - 94,
            bar.y + 12,
            string.format("%d/4", solved),
            17,
            true,
            TONE.ink,
            2
        )
        draw_pips(bar.x + bar.w - 80, bar.y + 16, solved, 4, 12, 6)
    end
end

local function draw_game_controls()
    draw_button(ui.undo, L("撤销", "UNDO"), false, #undo_stack == 0)
    draw_button(ui.restart, L("重开", "RESTART"), false, false)
end

local function draw_game()
    draw_game_title()
    draw_game_stats()
    draw_board()
    draw_game_mission()
    draw_game_controls()
end

local function draw_modal_backdrop()
    gfx.fill(0, 0, W, H, TONE.mist)
    local y = 12
    while y < H do
        gfx.line(0, y, W, y, 1, TONE.surface)
        y = y + 18
    end
end

local function draw_help_overlay()
    draw_modal_backdrop()
    local card = ui.modal_card
    gfx.rrect(card.x + 8, card.y + 8, card.w, card.h, 22, TONE.muted)
    draw_card(card, 22, TONE.paper, TONE.ink, 4)
    gfx.text(card.x + 34, card.y + 28, L("怎么玩", "HOW TO PLAY"), 30, true, TONE.ink, 0)
    gfx.text(
        card.x + card.w - 34,
        card.y + 38,
        "BOXOBAN",
        16,
        true,
        TONE.muted,
        2
    )
    gfx.line(card.x + 34, card.y + 78, card.x + card.w - 34, card.y + 78, 2, TONE.ink)
    local lines = is_zh and {
        "1  在棋盘任意位置向四个方向滑动，每次移动一格",
        "2  只能推动箱子，不能拉；被墙或箱子挡住时不会移动",
        "3  把 4 个箱子全部推到目标点即可过关",
        "4  卷内逐关解锁；完成本卷 20 关开启下一卷",
        "5  步数越接近参考值，过关星级越高（最高 3 星）",
        "6  进度自动保存；退出后可继续上次挑战",
    } or {
        "1  Swipe the board to move one cell.",
        "2  Push crates only; never pull.",
        "3  Put all 4 crates on the targets.",
        "4  Clear 20 levels to unlock the next volume.",
        "5  Fewer moves earn up to 3 stars.",
        "6  Progress is saved automatically.",
    }
    local line_y = card.y + 102
    for _, line in ipairs(lines) do
        gfx.text(card.x + 34, line_y, line, 18, false, TONE.ink, 0, card.w - 68)
        line_y = line_y + 36
    end
    gfx.text(
        card.x + 34,
        card.y + card.h - 158,
        L(
            "关卡数据：Google DeepMind Boxoban（Apache-2.0）",
            "Level data: Google DeepMind Boxoban (Apache-2.0)"
        ),
        14,
        false,
        TONE.muted,
        0,
        card.w - 68
    )
    gfx.text(
        card.x + 34,
        card.y + card.h - 134,
        L(
            "360 个原版 10×10 四箱关卡，按难度重新编排",
            "360 original 10×10 four-crate levels, reordered by difficulty"
        ),
        14,
        false,
        TONE.muted,
        0,
        card.w - 68
    )
    draw_button(ui.modal_primary, L("开始挑战", "START"), true, false)
end

local function draw_locked_overlay()
    draw_modal_backdrop()
    local card = ui.modal_card
    gfx.rrect(card.x + 7, card.y + 7, card.w, card.h, 20, TONE.muted)
    draw_card(card, 20, TONE.paper, TONE.ink, 4)
    local lock_w = 44
    local cx = card.x + card.w / 2
    local cy = card.y + 58
    gfx.ring(cx - lock_w / 2, cy - lock_w / 2, lock_w, lock_w, 12, 5, TONE.ink)
    gfx.fill(cx - lock_w / 2 - 8, cy, lock_w + 16, 34, TONE.ink)
    gfx.circle(cx, cy + 12, 5, TONE.paper)
    gfx.text(
        card.x + card.w / 2,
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
        card.x + card.w / 2,
        card.y + 142,
        first or body,
        18,
        false,
        TONE.ink,
        1,
        card.w - 60
    )
    if second then
        gfx.text(
            card.x + card.w / 2,
            card.y + 174,
            second,
            16,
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
    gfx.rrect(card.x + 8, card.y + 8, card.w, card.h, 22, TONE.muted)
    draw_card(card, 22, TONE.paper, TONE.ink, 4)
    gfx.text(card.x + 30, card.y + 24, "LEVEL CLEAR", 15, true, TONE.muted, 0)
    gfx.text(card.x + card.w - 30, card.y + 22, "BOXOBAN", 14, false, TONE.muted, 2)
    local chapter_id = chapter_of(current_level)
    local local_id = local_level(current_level)
    gfx.text(
        card.x + 30,
        card.y + 48,
        string.format("%02d-%02d", chapter_id, local_id),
        42,
        true,
        TONE.ink,
        0
    )
    gfx.text(
        card.x + 30,
        card.y + 98,
        chapter_name(chapter_id),
        17,
        false,
        TONE.muted,
        0,
        card.w - 60
    )
    local info = win_info or {stars = 1, par = current_par, moves = moves, best_moves = moves}
    draw_stars(card.x + card.w / 2, card.y + 146, info.stars, 23, 64, TONE.ink)
    local stat_gap = 12
    local stat_w = math.floor((card.w - 60 - stat_gap * 2) / 3)
    local stat_y = card.y + 190
    local labels = {L("本次", "MOVES"), L("参考", "PAR"), L("最佳", "BEST")}
    local values = {
        tostring(info.moves),
        info.par > 0 and tostring(info.par) or "—",
        tostring(info.best_moves or info.moves),
    }
    for index = 1, 3 do
        local sx = card.x + 30 + (index - 1) * (stat_w + stat_gap)
        draw_card({x = sx, y = stat_y, w = stat_w, h = 66}, 12, TONE.wash, TONE.line, 1)
        gfx.text(sx + 10, stat_y + 9, labels[index], 13, false, TONE.muted, 0)
        gfx.text(sx + stat_w - 10, stat_y + 26, values[index], 25, true, TONE.ink, 2)
    end
    local hint_x = card.x + 30
    local hint_width = card.w - 60
    if info.new_best then
        local badge = {x = card.x + 30, y = card.y + 272, w = 108, h = 28}
        draw_card(badge, 14, TONE.ink, nil, 0)
        gfx.text(badge.x + badge.w / 2, badge.y + 4, L("新纪录", "NEW BEST"), 14, true, TONE.paper, 1)
        hint_x = card.x + 152
        hint_width = card.w - 182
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
    gfx.text(hint_x, card.y + 278, hint, 15, false, TONE.muted, 0, hint_width)
    draw_button(ui.win_undo, L("撤销", "UNDO"), false, #undo_stack == 0)
    draw_button(ui.win_restart, L("重玩", "REPLAY"), false, false)
    local next_label
    if unlocked_chapter then
        next_label = string.format(L("第 %02d 卷", "VOL %02d"), unlocked_chapter)
    elseif current_level >= LEVEL_COUNT then
        next_label = L("完成", "DONE")
    elseif local_level(current_level) >= LEVELS_PER_CHAPTER then
        next_label = L("下一卷", "NEXT VOL")
    else
        next_label = L("下一关", "NEXT")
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
    local right_label = L("撤销", "Undo")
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

local function draw_all()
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
    if before.player ~= after.player then
        add(before.player)
        add(after.player)
    end
    for index = 1, 4 do
        if before.crates[index] ~= after.crates[index] then
            add(before.crates[index])
            add(after.crates[index])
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
    if screen_id ~= "game" or #undo_stack == 0 or (won and not from_overlay) then
        return
    end
    stop_sound()
    local before = snapshot_state()
    local before_solved = solved_count()
    local before_won = won
    local snapshot = table.remove(undo_stack)
    restore_snapshot(snapshot)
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
    if #undo_stack == 0 then
        flush_fast(expand_rect(ui.undo, 2))
    end
end

local function restart_level()
    if screen_id ~= "game" then
        return
    end
    stop_sound()
    local record = ensure_record(current_level)
    if not record.completed then
        record.state = nil
    end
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
    local record = ensure_record(target)
    local saved_state = nil
    if not record.completed then
        saved_state = record.state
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
