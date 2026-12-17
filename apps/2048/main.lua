local G = gfx.G
local N = 4
local COUNT = N * N
local MAX_UNDO = 20
local SAVE_FILE = "save.json"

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

local grid = {}
local score = 0
local best = 0
local undo_stack = {}
local won = false
local won_ack = false
local over = false
local moves_since_full = 0
local hits = {}
local ui = {}
local press_id = nil
local swipe_from = nil
local last_raw_ms = -10000
local last_fallback_ms = -10000
local W, H = 0, 0
local board_x, board_y, board_size, cell, tile_gap = 0, 0, 0, 0, 0

local function clone_grid(source)
    local out = {}
    for i = 1, COUNT do
        out[i] = source[i] or 0
    end
    return out
end

local function clear_grid()
    grid = {}
    for i = 1, COUNT do
        grid[i] = 0
    end
end

local function has_2048()
    for i = 1, COUNT do
        if (grid[i] or 0) >= 2048 then
            return true
        end
    end
    return false
end

local function can_move()
    for i = 1, COUNT do
        if (grid[i] or 0) == 0 then
            return true
        end
    end
    for row = 0, N - 1 do
        for col = 0, N - 1 do
            local idx = row * N + col + 1
            local value = grid[idx]
            if col < N - 1 and value == grid[idx + 1] then
                return true
            end
            if row < N - 1 and value == grid[idx + N] then
                return true
            end
        end
    end
    return false
end

local function save_state()
    local data = {
        grid = clone_grid(grid),
        score = score,
        best = best,
        won = won,
        won_ack = won_ack,
    }
    local ok, raw = pcall(json.encode, data)
    if ok and raw then
        pcall(fs.write, SAVE_FILE, raw)
    end
end

local function load_state()
    local ok, raw = pcall(fs.read, SAVE_FILE)
    if not ok or type(raw) ~= "string" or raw == "" then
        return false
    end
    local decoded, obj = pcall(json.decode, raw)
    if not decoded or type(obj) ~= "table" or type(obj.grid) ~= "table" then
        return false
    end
    if #obj.grid ~= COUNT then
        return false
    end
    local next_grid = {}
    local non_empty = 0
    for i = 1, COUNT do
        local value = tonumber(obj.grid[i]) or 0
        if value < 0 then
            value = 0
        end
        next_grid[i] = value
        if value ~= 0 then
            non_empty = non_empty + 1
        end
    end
    if non_empty == 0 then
        return false
    end
    grid = next_grid
    score = math.max(0, tonumber(obj.score) or 0)
    best = math.max(best, tonumber(obj.best) or 0, score)
    won = obj.won == true and has_2048()
    won_ack = obj.won_ack == true
    over = not can_move()
    undo_stack = {}
    moves_since_full = 0
    return true
end

local function add_random_tile()
    local empty = {}
    for i = 1, COUNT do
        if (grid[i] or 0) == 0 then
            empty[#empty + 1] = i
        end
    end
    if #empty == 0 then
        return false
    end
    local idx = empty[math.random(1, #empty)]
    grid[idx] = math.random() < 0.90 and 2 or 4
    return true
end

local function new_game()
    clear_grid()
    score = 0
    won = false
    won_ack = false
    over = false
    undo_stack = {}
    moves_since_full = 0
    add_random_tile()
    add_random_tile()
    over = not can_move()
    save_state()
end

local function merge_line(a, b, c, d)
    local values = {a, b, c, d}
    local packed = {}
    for i = 1, 4 do
        if values[i] ~= 0 then
            packed[#packed + 1] = values[i]
        end
    end
    local out = {}
    local gain = 0
    local i = 1
    while i <= #packed do
        if i < #packed and packed[i] == packed[i + 1] then
            local merged = packed[i] * 2
            out[#out + 1] = merged
            gain = gain + merged
            i = i + 2
        else
            out[#out + 1] = packed[i]
            i = i + 1
        end
    end
    while #out < 4 do
        out[#out + 1] = 0
    end
    return out[1], out[2], out[3], out[4], gain
end

local function move(dir)
    if over or (won and not won_ack) then
        return false
    end
    local before = clone_grid(grid)
    local old_score = score
    local old_won = won
    local old_won_ack = won_ack
    local old_over = over
    local gain = 0

    local function apply(i1, i2, i3, i4)
        local a, b, c, d, merged_score = merge_line(grid[i1], grid[i2], grid[i3], grid[i4])
        grid[i1], grid[i2], grid[i3], grid[i4] = a, b, c, d
        gain = gain + merged_score
    end

    if dir == "left" then
        for row = 0, N - 1 do
            local base = row * N + 1
            apply(base, base + 1, base + 2, base + 3)
        end
    elseif dir == "right" then
        for row = 0, N - 1 do
            local base = row * N + 1
            apply(base + 3, base + 2, base + 1, base)
        end
    elseif dir == "up" then
        for col = 1, N do
            apply(col, col + N, col + N * 2, col + N * 3)
        end
    elseif dir == "down" then
        for col = 1, N do
            apply(col + N * 3, col + N * 2, col + N, col)
        end
    else
        return false
    end

    local changed = false
    for i = 1, COUNT do
        if grid[i] ~= before[i] then
            changed = true
            break
        end
    end
    if not changed then
        return false
    end

    undo_stack[#undo_stack + 1] = {
        grid = before,
        score = old_score,
        won = old_won,
        won_ack = old_won_ack,
        over = old_over,
    }
    while #undo_stack > MAX_UNDO do
        table.remove(undo_stack, 1)
    end

    score = score + gain
    if score > best then
        best = score
    end
    add_random_tile()

    local just_won = false
    if has_2048() then
        if not won then
            won = true
            won_ack = false
            just_won = true
        end
    end
    over = not can_move()
    moves_since_full = moves_since_full + 1
    save_state()

    if sys.beep then
        if over then
            pcall(sys.beep, 2200, 100)
        elseif just_won then
            pcall(sys.beep, 1800, 80)
        end
    end
    return true
end

local function undo_move()
    if #undo_stack == 0 then
        return false
    end
    local item = table.remove(undo_stack)
    grid = clone_grid(item.grid)
    score = item.score or 0
    won = item.won == true
    won_ack = item.won_ack == true
    over = item.over == true
    save_state()
    return true
end

local function add_hit(id, x, y, w, h)
    hits[#hits + 1] = {id = id, x = x, y = y, w = w, h = h}
end

local function hit_at(x, y)
    for i = #hits, 1, -1 do
        local h = hits[i]
        if x >= h.x and x <= h.x + h.w and y >= h.y and y <= h.y + h.h then
            return h.id
        end
    end
    return nil
end

local function layout()
    W, H = gfx.size()
    hits = {}
    ui = {back = {x = 20, y = 18, w = 60, h = 56}}

    if W > H then
        local edge = 8
        local edge_right = 40
        local panel_x = 20
        board_size = math.min(H - 16, math.floor(W * 0.62), 560)
        tile_gap = math.max(5, math.floor(board_size * 0.012))
        cell = math.floor((board_size - tile_gap * (N + 1)) / N)
        if cell < 44 then
            cell = 44
        end
        board_size = cell * N + tile_gap * (N + 1)
        board_x = W - edge_right - board_size
        board_y = math.floor((H - board_size) / 2)

        local panel_w = board_x - panel_x - 28
        if panel_w < 240 then
            panel_w = 240
        end
        local score_y = 78
        local score_h = 56
        local score_gap = 10
        local score_w = math.floor((panel_w - score_gap) / 2)
        ui.score = {x = panel_x, y = score_y, w = score_w, h = score_h}
        ui.best = {x = panel_x + score_w + score_gap, y = score_y, w = score_w, h = score_h}

        local btn_y = 142
        local btn_h = 46
        ui.new = {x = panel_x, y = btn_y, w = score_w, h = btn_h}
        ui.undo = {x = panel_x + score_w + score_gap, y = btn_y, w = score_w, h = btn_h}
        add_hit("new", ui.new.x, ui.new.y, ui.new.w, ui.new.h)
        add_hit("undo", ui.undo.x, ui.undo.y, ui.undo.w, ui.undo.h)

        local dp_cell = 100
        local dp_gap = 8
        local dp_total = dp_cell * 3 + dp_gap * 2
        local dp_x = panel_x + math.floor((panel_w - dp_total) / 2)
        local dp_y = math.max(btn_y + btn_h + 10, board_y + board_size - dp_total)
        ui.dpad = {mode = "grid", x = dp_x, y = dp_y, cell = dp_cell, gap = dp_gap, total = dp_total}
        add_hit("up", dp_x + dp_cell + dp_gap, dp_y, dp_cell, dp_cell)
        add_hit("left", dp_x, dp_y + dp_cell + dp_gap, dp_cell, dp_cell)
        add_hit("right", dp_x + 2 * (dp_cell + dp_gap), dp_y + dp_cell + dp_gap, dp_cell, dp_cell)
        add_hit("down", dp_x + dp_cell + dp_gap, dp_y + 2 * (dp_cell + dp_gap), dp_cell, dp_cell)

    else
        local edge = 8
        local side = 14
        ui.back = {x = 14, y = 14, w = 60, h = 56}
        local score_y = 74
        local score_h = 84
        local score_gap = 8
        local score_w = math.floor((W - side * 2 - score_gap) / 2)
        ui.score = {x = side, y = score_y, w = score_w, h = score_h}
        ui.best = {x = side + score_w + score_gap, y = score_y, w = score_w, h = score_h}

        local bottom_limit = H - 36
        local dp_cell = 100
        local dp_gap = 8
        local dp_total = dp_cell * 3 + dp_gap * 2
        local dp_y = bottom_limit - dp_total

        local top = score_y + score_h + 40
        board_size = math.min(W - edge * 2, dp_y - 12 - top, 560)
        if board_size < 260 then
            board_size = 260
        end
        tile_gap = math.max(5, math.floor(board_size * 0.012))
        cell = math.floor((board_size - tile_gap * (N + 1)) / N)
        if cell < 44 then
            cell = 44
        end
        board_size = cell * N + tile_gap * (N + 1)
        board_x = math.floor((W - board_size) / 2)
        board_y = top

        local dp_x = board_x
        ui.dpad = {mode = "grid", x = dp_x, y = dp_y, cell = dp_cell, gap = dp_gap, total = dp_total}
        add_hit("up", dp_x + dp_cell + dp_gap, dp_y, dp_cell, dp_cell)
        add_hit("left", dp_x, dp_y + dp_cell + dp_gap, dp_cell, dp_cell)
        add_hit("right", dp_x + 2 * (dp_cell + dp_gap), dp_y + dp_cell + dp_gap, dp_cell, dp_cell)
        add_hit("down", dp_x + dp_cell + dp_gap, dp_y + 2 * (dp_cell + dp_gap), dp_cell, dp_cell)

        local btn_h = 56
        local btn_gap = 12
        local btn_gap_x = 14
        local action_right = W - side
        local action_avail = action_right - (dp_x + dp_total + btn_gap_x)
        local btn_w = math.min(140, math.max(112, action_avail - 12))
        local btn_x = dp_x + dp_total + btn_gap_x + math.floor((action_avail - btn_w) / 2)
        local btn_y = dp_y + math.floor((dp_total - (btn_h * 2 + btn_gap)) / 2)
        ui.new = {x = btn_x, y = btn_y, w = btn_w, h = btn_h}
        ui.undo = {x = btn_x, y = btn_y + btn_h + btn_gap, w = btn_w, h = btn_h}
        add_hit("new", ui.new.x, ui.new.y, ui.new.w, ui.new.h)
        add_hit("undo", ui.undo.x, ui.undo.y, ui.undo.w, ui.undo.h)
    end

    ui.board_region = {
        x = math.max(0, board_x - 4),
        y = math.max(0, board_y - 4),
        w = board_size + 8,
        h = board_size + 8,
    }
    add_hit("back", ui.back.x, ui.back.y, ui.back.w, ui.back.h)

    if over or (won and not won_ack) then
        local ow = math.min(board_size - 32, 360)
        if ow < 220 then
            ow = board_size - 16
        end
        local oh = math.min(190, board_size - 32)
        if oh < 140 then
            oh = board_size - 20
        end
        local ox = board_x + math.floor((board_size - ow) / 2)
        local oy = board_y + math.floor((board_size - oh) / 2)
        local bw = ow - 44
        local bh = 48
        local btn = {x = ox + 22, y = oy + oh - bh - 16, w = bw, h = bh}
        ui.overlay = {x = ox, y = oy, w = ow, h = oh, btn = btn}
        add_hit("overlay", btn.x, btn.y, btn.w, btn.h)
    else
        ui.overlay = nil
    end
end

local function draw_metric(box, label, value, accent)
    local fill = accent and G.INK or G.SURFACE
    local label_color = accent and G.PAPER or G.MUTED
    local value_color = accent and G.PAPER or G.INK
    gfx.rrect(box.x, box.y, box.w, box.h, 18, fill)
    if not accent then
        gfx.ring(box.x, box.y, box.w, box.h, 18, 1.4, G.LINE)
    end
    if box.h >= 80 then
        local label_size = 22
        local value_size = box.h >= 86 and 38 or 34
        gfx.text(box.x + 16, box.y + 8, label, label_size, true, label_color, 0, box.w - 32)
        gfx.text(
            box.x + box.w - 16,
            box.y + box.h - value_size * 1.12 - 8,
            tostring(value),
            value_size,
            true,
            value_color,
            2,
            box.w - 32
        )
    else
        local label_size = 20
        local value_size = box.h >= 60 and 30 or 26
        gfx.text(
            box.x + 14,
            box.y + (box.h - label_size * 1.15) * 0.5,
            label,
            label_size,
            true,
            label_color,
            0,
            box.w * 0.44
        )
        gfx.text(
            box.x + box.w - 14,
            box.y + (box.h - value_size * 1.15) * 0.5,
            tostring(value),
            value_size,
            true,
            value_color,
            2,
            box.w * 0.54
        )
    end
end

local function tile_style(value)
    if value == 2 then
        return G.SURFACE, G.INK, G.LINE
    elseif value == 4 then
        return G.RULE, G.INK, nil
    elseif value == 8 then
        return G.LINE, G.INK, nil
    elseif value <= 32 then
        return G.MUTED, G.PAPER, nil
    elseif value >= 2048 then
        return G.INK, G.PAPER, G.PAPER
    end
    return G.INK, G.PAPER, nil
end

local function draw_tile(x, y, value)
    local radius = math.max(8, math.floor(cell * 0.14))
    if value == 0 then
        gfx.rrect(x, y, cell, cell, radius, G.PAPER)
        return
    end
    local fill, fg, border = tile_style(value)
    gfx.rrect(x, y, cell, cell, radius, fill)
    if border then
        gfx.ring(x, y, cell, cell, radius, 1.6, border)
    end
    if value >= 2048 then
        gfx.ring(x + 5, y + 5, cell - 10, cell - 10, math.max(4, radius - 4), 1.8, G.PAPER)
    end
    local text = tostring(value)
    local digits = #text
    local scale = 0.40
    if digits == 3 then
        scale = 0.33
    elseif digits == 4 then
        scale = 0.27
    elseif digits == 5 then
        scale = 0.23
    elseif digits >= 6 then
        scale = 0.19
    end
    local font_size = math.max(16, math.floor(cell * scale))
    gfx.text(
        x + cell * 0.5,
        y + (cell - font_size * 1.15) * 0.5,
        text,
        font_size,
        true,
        fg,
        1,
        cell - 8
    )
end

local function draw_arrow(cx, cy, dir, color, size)
    local width = 3.2
    local tip = size * 0.46
    local tail = size * 0.42
    local wing = size * 0.40
    if dir == "left" then
        gfx.line(cx + tail, cy, cx - tip, cy, width, color)
        gfx.line(cx - tip, cy, cx - tip + wing, cy - wing, width, color)
        gfx.line(cx - tip, cy, cx - tip + wing, cy + wing, width, color)
    elseif dir == "right" then
        gfx.line(cx - tail, cy, cx + tip, cy, width, color)
        gfx.line(cx + tip, cy, cx + tip - wing, cy - wing, width, color)
        gfx.line(cx + tip, cy, cx + tip - wing, cy + wing, width, color)
    elseif dir == "up" then
        gfx.line(cx, cy + tail, cx, cy - tip, width, color)
        gfx.line(cx, cy - tip, cx - wing, cy - tip + wing, width, color)
        gfx.line(cx, cy - tip, cx + wing, cy - tip + wing, width, color)
    else
        gfx.line(cx, cy - tail, cx, cy + tip, width, color)
        gfx.line(cx, cy + tip, cx - wing, cy + tip - wing, width, color)
        gfx.line(cx, cy + tip, cx + wing, cy + tip - wing, width, color)
    end
end

local function draw_button(box, label, primary, disabled)
    local fill = primary and (disabled and G.SURFACE or G.INK) or G.SURFACE
    local fg = primary and (disabled and G.LINE or G.PAPER) or (disabled and G.LINE or G.INK)
    gfx.rrect(box.x, box.y, box.w, box.h, 20, fill)
    if not primary or disabled then
        gfx.ring(box.x, box.y, box.w, box.h, 20, 1.6, G.LINE)
    end
    local font_size = box.h >= 80 and 30 or 22
    if box.w < 150 then
        font_size = math.min(font_size, 24)
    end
    gfx.text(
        box.x + box.w * 0.5,
        box.y + (box.h - font_size * 1.15) * 0.5,
        label,
        font_size,
        true,
        fg,
        1,
        box.w - 12
    )
end

local function draw_dpad()
    local dp = ui.dpad
    if not dp then
        return
    end
    local radius = dp.mode == "row" and 22 or 18
    local function draw_one(x, y, width, height, dir)
        gfx.rrect(x, y, width, height, radius, G.SURFACE)
        gfx.ring(x, y, width, height, radius, 1.6, G.LINE)
        draw_arrow(x + width * 0.5, y + height * 0.5, dir, G.INK, math.min(width, height) * 0.34)
    end
    if dp.mode == "row" then
        local dirs = {"left", "up", "down", "right"}
        for i, dir in ipairs(dirs) do
            draw_one(dp.x + (i - 1) * (dp.w + dp.gap), dp.y, dp.w, dp.h, dir)
        end
    else
        local function button(col, row, dir)
            local x = dp.x + col * (dp.cell + dp.gap)
            local y = dp.y + row * (dp.cell + dp.gap)
            draw_one(x, y, dp.cell, dp.cell, dir)
        end
        button(1, 0, "up")
        button(0, 1, "left")
        button(2, 1, "right")
        button(1, 2, "down")
        local cx = dp.x + dp.cell + dp.gap + dp.cell * 0.5
        local cy = dp.y + dp.cell + dp.gap + dp.cell * 0.5
        gfx.text(cx, cy - 11, "2048", 18, true, G.MUTED, 1, dp.cell - 4)
    end
end

local function draw_overlay()
    local o = ui.overlay
    if not o then
        return
    end
    gfx.rrect(o.x, o.y, o.w, o.h, 26, G.PAPER)
    gfx.ring(o.x, o.y, o.w, o.h, 26, 2.6, G.INK)

    local title, subtitle, button_label
    if over then
        title = L("游戏结束", "GAME OVER")
        subtitle = L("得分 ", "Score ") .. tostring(score)
        button_label = L("再来一局", "PLAY AGAIN")
    else
        title = L("2048 达成！", "2048 REACHED!")
        subtitle = L("继续挑战更高分", "Keep going for a higher score")
        button_label = L("继续", "CONTINUE")
    end

    local title_size = o.w < 300 and 30 or 36
    gfx.text(o.x + o.w * 0.5, o.y + 24, title, title_size, true, G.INK, 1, o.w - 28)
    gfx.text(o.x + o.w * 0.5, o.y + 78, subtitle, 22, false, G.MUTED, 1, o.w - 28)
    gfx.rrect(o.btn.x, o.btn.y, o.btn.w, o.btn.h, 20, G.INK)
    gfx.text(
        o.btn.x + o.btn.w * 0.5,
        o.btn.y + (o.btn.h - 27 * 1.15) * 0.5,
        button_label,
        27,
        true,
        G.PAPER,
        1,
        o.btn.w - 20
    )
end

local function draw_all()
    layout()
    gfx.clear(G.PAPER)

    local back = ui.back
    gfx.rrect(back.x, back.y, back.w, back.h, 28, G.SURFACE)
    gfx.icon("back", back.x + 16, back.y + 14, 28, 2.4, G.INK)
    gfx.text(96, 26, "2048", 34, true, G.INK, 0, W - 120)

    draw_metric(ui.score, L("分数", "SCORE"), score, true)
    draw_metric(ui.best, L("最高", "BEST"), best, false)

    gfx.rrect(board_x, board_y, board_size, board_size, 24, G.SURFACE)
    for row = 0, N - 1 do
        for col = 0, N - 1 do
            local x = board_x + tile_gap + col * (cell + tile_gap)
            local y = board_y + tile_gap + row * (cell + tile_gap)
            draw_tile(x, y, grid[row * N + col + 1] or 0)
        end
    end

    draw_dpad()
    draw_button(ui.new, L("新局", "NEW"), true, false)
    draw_button(ui.undo, L("撤销", "UNDO"), false, #undo_stack == 0 or over or (won and not won_ack))

    draw_overlay()
end

local function update_keys()
    if not sys.keys then
        return
    end
    if over then
        sys.keys(L("新局", "New"), L("退出", "Exit"))
    elseif won and not won_ack then
        sys.keys(L("继续", "Continue"), L("退出", "Exit"))
    else
        sys.keys(L("撤销", "Undo"), L("退出", "Exit"))
    end
end

local function overlay_active()
    return over or (won and not won_ack)
end

local function expand_rect(rect, padding)
    return {
        x = rect.x - padding,
        y = rect.y - padding,
        w = rect.w + padding * 2,
        h = rect.h + padding * 2,
    }
end

local function clip_rect(rect)
    local x = math.max(0, math.floor(rect.x))
    local y = math.max(0, math.floor(rect.y))
    local right = math.min(W, math.ceil(rect.x + rect.w))
    local bottom = math.min(H, math.ceil(rect.y + rect.h))
    if right <= x or bottom <= y then
        return nil
    end
    return {x = x, y = y, w = right - x, h = bottom - y}
end

local function flush_fast(rect)
    local r = clip_rect(rect)
    if r then
        gfx.flush("fast", r.x, r.y, r.w, r.h)
    end
end

local function flush_page(rect)
    local r = clip_rect(rect)
    if r then
        gfx.flush("page", r.x, r.y, r.w, r.h)
    end
end

local function after_draw()
    update_keys()
    if sys.tick then
        pcall(sys.tick)
    end
end

local function redraw_page()
    draw_all()
    after_draw()
    gfx.flush("page")
end

local function flush_move_scores(prev_score, prev_best, prev_undo_count)
    if prev_score ~= score then
        flush_fast(expand_rect(ui.score, 2))
    end
    if prev_best ~= best then
        flush_fast(expand_rect(ui.best, 2))
    end
    if prev_undo_count == 0 and #undo_stack > 0 then
        flush_fast(expand_rect(ui.undo, 2))
    end
end

local function redraw_after_move(prev_score, prev_best, prev_undo_count)
    draw_all()
    after_draw()
    if moves_since_full >= 30 then
        moves_since_full = 0
        gfx.flush("full")
        return
    end
    if overlay_active() then
        flush_page(ui.board_region)
    else
        flush_fast(ui.board_region)
    end
    flush_move_scores(prev_score, prev_best, prev_undo_count)
end

local function redraw_after_undo()
    draw_all()
    after_draw()
    flush_fast(ui.board_region)
    flush_fast(expand_rect(ui.score, 2))
    flush_fast(expand_rect(ui.undo, 2))
end

local function acknowledge_win()
    local old_overlay = ui.overlay and expand_rect(ui.overlay, 4) or nil
    won_ack = true
    save_state()
    draw_all()
    after_draw()
    if old_overlay then
        flush_fast(old_overlay)
    else
        flush_fast(ui.board_region)
    end
end

local function do_new_game()
    new_game()
    redraw_page()
end

local function do_undo()
    if undo_move() then
        redraw_after_undo()
    end
end

local function perform_move(dir)
    local prev_score = score
    local prev_best = best
    local prev_undo_count = #undo_stack
    if move(dir) then
        redraw_after_move(prev_score, prev_best, prev_undo_count)
    end
end

local function leave_app()
    save_state()
    if sys.beep_stop then
        pcall(sys.beep_stop)
    end
    if sys.exit then
        sys.exit()
    end
end

local function activate(id)
    if id == "back" then
        leave_app()
    elseif id == "overlay" then
        if over then
            do_new_game()
        else
            acknowledge_win()
        end
    elseif id == "new" then
        do_new_game()
    elseif id == "undo" then
        if not overlay_active() then
            do_undo()
        end
    elseif id == "left" or id == "right" or id == "up" or id == "down" then
        if not overlay_active() then
            perform_move(id)
        end
    end
end

function on_init()
    local seed = sys.millis and sys.millis() or 1
    math.randomseed(seed % 2147483647)
    if not load_state() then
        new_game()
    end
    layout()
    update_keys()
end

function on_draw()
    draw_all()
    update_keys()
end

function on_exit()
    save_state()
    if sys.beep_stop then
        pcall(sys.beep_stop)
    end
end

function on_wake()
    redraw_page()
end

function on_key(key)
    if key == 2 then
        leave_app()
    elseif key == 0 then
        if over then
            do_new_game()
        elseif won and not won_ack then
            acknowledge_win()
        else
            do_undo()
        end
    end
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

local function gesture_fallback(dir)
    if overlay_active() then
        return
    end
    local now_ms = current_ms()
    if now_ms - last_raw_ms < 120 or now_ms - last_fallback_ms < 120 then
        return
    end
    last_fallback_ms = now_ms
    perform_move(dir)
end

function on_touch(ev, x, y)
    layout()
    if ev == "down" then
        press_id = hit_at(x, y)
        if press_id then
            swipe_from = nil
        elseif not overlay_active() then
            swipe_from = {x = x, y = y}
        else
            swipe_from = nil
        end
    elseif ev == "up" then
        local pressed = press_id
        press_id = nil
        local hit = hit_at(x, y)
        if pressed and hit == pressed then
            activate(pressed)
            return
        end
        local start = swipe_from
        swipe_from = nil
        if not start and hit then
            activate(hit)
            return
        end
        if not start or overlay_active() then
            return
        end
        local dx = x - start.x
        local dy = y - start.y
        local adx = math.abs(dx)
        local ady = math.abs(dy)
        local threshold = math.max(28, cell * 0.24)
        if adx < threshold and ady < threshold then
            return
        end
        local now_ms = current_ms()
        if now_ms - last_fallback_ms < 120 then
            return
        end
        last_raw_ms = now_ms
        if adx >= ady then
            perform_move(dx > 0 and "right" or "left")
        else
            perform_move(dy > 0 and "down" or "up")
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
