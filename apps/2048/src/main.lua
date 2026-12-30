local G = gfx.G
local SIZES = {3, 4, 5}
local REFRESH_OPTIONS = {10, 20, 30, 60}
local DEFAULT_REFRESH_STEPS = 30
local SAVE_FILE = "save.json"
local MAX_UNDO = 20
local TIMER_INTERVAL_MS = 10000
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

local settings = {
    board_size = 4,
    confirm_new = true,
    autosave = true,
    sound = true,
    full_refresh_steps = DEFAULT_REFRESH_STEPS,
}

local C = {
    paper = G.PAPER,
    panel = 235,
    panel_alt = 222,
    stage = 158,
    empty = 208,
    rule = 210,
    chevron = 158,
    dot = 176,
    muted = G.MUTED,
    ink = G.INK,
    tile2 = G.PAPER,
    tile4 = 229,
    tile8 = 190,
    tile16 = 164,
    tile32 = 134,
    tile64 = 104,
    tile128 = 74,
    tile256 = 42,
    tile512 = G.INK,
    disabled = 204,
}

local records = {}
local N = 4
local COUNT = 16
local grid = {}
local score = 0
local won = false
local won_ack = false
local over = false
local game_active = false
local undo_stack = {}
local moves_since_full = 0
local game_counted = false
local win_recorded = false
local elapsed_ms = 0
local timer_running = false
local timer_anchor_ms = 0
local save_dirty = false
local save_dirty_at = nil
local save_dirty_count = 0
local exit_saved = false

local screen = "home"
local settings_back = "home"
local sub_back = "home"
local modal = nil
local press_id = nil
local swipe_from = nil
local last_raw_ms = -10000
local last_fallback_ms = -10000

local hits = {}
local ui = {}
local W, H = 0, 0
local board_x, board_y, board_size, cell, tile_gap = 0, 0, 0, 0, 0

local function ensure_record(size)
    local key = tostring(size)
    local rec = records[key]
    if type(rec) ~= "table" then
        rec = {}
        records[key] = rec
    end
    rec.best = math.max(0, math.floor(tonumber(rec.best) or 0))
    rec.tile = math.max(0, math.floor(tonumber(rec.tile) or 0))
    rec.games = math.max(0, math.floor(tonumber(rec.games) or 0))
    rec.wins = math.max(0, math.floor(tonumber(rec.wins) or 0))
    return rec
end

local function reset_records()
    records = {}
    for _, size in ipairs(SIZES) do
        records[tostring(size)] = {best = 0, tile = 0, games = 0, wins = 0}
    end
end

local function reset_settings()
    settings.board_size = 4
    settings.confirm_new = true
    settings.autosave = true
    settings.sound = true
    settings.full_refresh_steps = DEFAULT_REFRESH_STEPS
end

local function safe_nonneg(value)
    local number = tonumber(value) or 0
    if number ~= number or number < 0 then
        return 0
    end
    return math.floor(number)
end

local function valid_size(value)
    local number = tonumber(value)
    if number == 3 or number == 4 or number == 5 then
        return math.floor(number)
    end
    return nil
end

local function valid_refresh_steps(value)
    local number = tonumber(value)
    for _, option in ipairs(REFRESH_OPTIONS) do
        if number == option then
            return option
        end
    end
    return nil
end

reset_records()

local function current_ms()
    if sys.millis then
        local ok, value = pcall(sys.millis)
        if ok and type(value) == "number" then
            return value
        end
    end
    return 0
end

local function live_elapsed()
    if timer_running then
        return elapsed_ms + math.max(0, current_ms() - timer_anchor_ms)
    end
    return elapsed_ms
end

local function stop_timer()
    if timer_running then
        elapsed_ms = live_elapsed()
    end
    timer_running = false
    if sys.set_timer then
        pcall(sys.set_timer, 0)
    end
end

local function overlay_active()
    return game_active and ((won and not won_ack) or over)
end

local function modal_active()
    return modal ~= nil
end

local function can_swipe_gameplay()
    return screen == "game"
        and game_active
        and not modal_active()
        and not overlay_active()
end

local function sync_timer()
    local should_run = screen == "game"
        and game_active
        and not modal_active()
        and not overlay_active()
    if should_run and not timer_running then
        timer_anchor_ms = current_ms()
        timer_running = true
        if sys.set_timer then
            pcall(sys.set_timer, TIMER_INTERVAL_MS)
        end
    elseif not should_run and timer_running then
        elapsed_ms = live_elapsed()
        timer_running = false
        if sys.set_timer then
            pcall(sys.set_timer, 0)
        end
    end
end

local function empty_grid(count)
    local out = {}
    for i = 1, count do
        out[i] = 0
    end
    return out
end

local function clone_grid(source)
    local out = {}
    for i = 1, COUNT do
        out[i] = source[i] or 0
    end
    return out
end

local function has_target(target)
    for i = 1, COUNT do
        if (grid[i] or 0) >= target then
            return true
        end
    end
    return false
end

local function max_tile()
    local highest = 0
    for i = 1, COUNT do
        local value = grid[i] or 0
        if value > highest then
            highest = value
        end
    end
    return highest
end

local function can_move()
    for i = 1, COUNT do
        if (grid[i] or 0) == 0 then
            return true
        end
    end
    for row = 0, N - 1 do
        for col = 0, N - 1 do
            local index = row * N + col + 1
            local value = grid[index]
            if col < N - 1 and value == grid[index + 1] then
                return true
            end
            if row < N - 1 and value == grid[index + N] then
                return true
            end
        end
    end
    return false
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
    local index = empty[math.random(1, #empty)]
    grid[index] = math.random() < 0.90 and 2 or 4
    return true
end

local function mark_dirty()
    save_dirty = true
    save_dirty_count = save_dirty_count + 1
    if save_dirty_at == nil then
        save_dirty_at = current_ms()
    end
end

local function save_state(force)
    if not force and not save_dirty then
        return true
    end
    local data = {
        settings = {
            board_size = settings.board_size,
            confirm_new = settings.confirm_new,
            autosave = settings.autosave,
            sound = settings.sound,
            full_refresh_steps = settings.full_refresh_steps,
        },
        records = records,
    }
    if settings.autosave and game_active then
        data.game = {
            size = N,
            grid = clone_grid(grid),
            score = score,
            elapsed_ms = live_elapsed(),
            won = won,
            won_ack = won_ack,
            game_counted = game_counted,
            win_recorded = win_recorded,
        }
    end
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

local function load_state()
    reset_settings()
    reset_records()
    stop_timer()
    N = 4
    COUNT = 16
    grid = empty_grid(COUNT)
    score = 0
    won = false
    won_ack = false
    over = false
    game_active = false
    undo_stack = {}
    moves_since_full = 0
    game_counted = false
    win_recorded = false
    elapsed_ms = 0

    local ok, raw = pcall(fs.read, SAVE_FILE)
    if not ok or type(raw) ~= "string" or raw == "" then
        return false
    end
    local decoded, obj = pcall(json.decode, raw)
    if not decoded or type(obj) ~= "table" then
        return false
    end

    local legacy = type(obj.settings) ~= "table"
        and type(obj.grid) == "table"
        and type(obj.records) ~= "table"
    if type(obj.settings) == "table" then
        settings.board_size = valid_size(obj.settings.board_size) or 4
        settings.confirm_new = obj.settings.confirm_new ~= false
        settings.autosave = obj.settings.autosave ~= false
        settings.sound = obj.settings.sound ~= false
        settings.full_refresh_steps =
            valid_refresh_steps(obj.settings.full_refresh_steps)
            or DEFAULT_REFRESH_STEPS
    elseif legacy then
        settings.board_size = 4
    end

    if type(obj.records) == "table" then
        for _, size in ipairs(SIZES) do
            local source = obj.records[tostring(size)] or obj.records[size]
            if type(source) == "table" then
                local rec = ensure_record(size)
                rec.best = safe_nonneg(source.best)
                rec.tile = safe_nonneg(source.tile)
                rec.games = safe_nonneg(source.games)
                rec.wins = safe_nonneg(source.wins)
            end
        end
    elseif legacy then
        ensure_record(4).best = safe_nonneg(obj.best)
    end

    N = settings.board_size
    COUNT = N * N

    local source = nil
    if settings.autosave then
        if type(obj.game) == "table" then
            source = obj.game
            local game_size = valid_size(source.size) or N
            if game_size ~= N then
                N = game_size
                COUNT = N * N
                settings.board_size = N
            end
        elseif legacy then
            source = obj
            N = 4
            COUNT = 16
            settings.board_size = 4
        end
    end

    if source and type(source.grid) == "table" and #source.grid == COUNT then
        local next_grid = {}
        local non_empty = 0
        for i = 1, COUNT do
            local value = safe_nonneg(source.grid[i])
            next_grid[i] = value
            if value ~= 0 then
                non_empty = non_empty + 1
            end
        end
        if non_empty > 0 then
            grid = next_grid
            game_active = true
            score = safe_nonneg(source.score)
            elapsed_ms = safe_nonneg(source.elapsed_ms)
            won = source.won == true and has_target(2048)
            won_ack = won and source.won_ack == true
            over = not can_move()
            game_counted = source.game_counted == true or score > 0 or legacy
            win_recorded = source.win_recorded == true or won
            local rec = ensure_record(N)
            if score > rec.best then
                rec.best = score
            end
            local tile = max_tile()
            if tile > rec.tile then
                rec.tile = tile
            end
            if game_counted and rec.games == 0 then
                rec.games = 1
            end
            if won and rec.wins == 0 then
                rec.wins = 1
            end
        end
    end
    return game_active
end

local function reset_game(size_override)
    stop_timer()
    local next_size = valid_size(size_override)
    if next_size then
        settings.board_size = next_size
    end
    N = settings.board_size
    COUNT = N * N
    grid = empty_grid(COUNT)
    score = 0
    won = false
    won_ack = false
    over = false
    game_active = true
    undo_stack = {}
    moves_since_full = 0
    game_counted = false
    win_recorded = false
    elapsed_ms = 0
    add_random_tile()
    add_random_tile()
    over = not can_move()
end

local function merge_line(values)
    local packed = {}
    for i = 1, #values do
        if values[i] ~= 0 then
            packed[#packed + 1] = values[i]
        end
    end
    local out = {}
    local gain = 0
    local index = 1
    while index <= #packed do
        if index < #packed and packed[index] == packed[index + 1] then
            local merged = packed[index] * 2
            out[#out + 1] = merged
            gain = gain + merged
            index = index + 2
        else
            out[#out + 1] = packed[index]
            index = index + 1
        end
    end
    while #out < #values do
        out[#out + 1] = 0
    end
    return out, gain
end

local function line_indices(dir, line)
    local indices = {}
    if dir == "left" then
        for col = 0, N - 1 do
            indices[#indices + 1] = line * N + col + 1
        end
    elseif dir == "right" then
        for col = N - 1, 0, -1 do
            indices[#indices + 1] = line * N + col + 1
        end
    elseif dir == "up" then
        for row = 0, N - 1 do
            indices[#indices + 1] = row * N + line + 1
        end
    else
        for row = N - 1, 0, -1 do
            indices[#indices + 1] = row * N + line + 1
        end
    end
    return indices
end

local function move(dir)
    if not game_active or overlay_active() or modal_active() then
        return false
    end
    local before = clone_grid(grid)
    local old_score = score
    local old_won = won
    local old_won_ack = won_ack
    local old_over = over
    local old_elapsed = live_elapsed()
    local old_game_counted = game_counted
    local old_win_recorded = win_recorded
    local gain = 0

    for line = 0, N - 1 do
        local indices = line_indices(dir, line)
        local values = {}
        for i = 1, N do
            values[i] = grid[indices[i]] or 0
        end
        local merged, line_gain = merge_line(values)
        for i = 1, N do
            grid[indices[i]] = merged[i]
        end
        gain = gain + line_gain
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
        elapsed_ms = old_elapsed,
        won = old_won,
        won_ack = old_won_ack,
        over = old_over,
        game_counted = old_game_counted,
        win_recorded = old_win_recorded,
    }
    while #undo_stack > MAX_UNDO do
        table.remove(undo_stack, 1)
    end

    score = score + gain
    local rec = ensure_record(N)
    if score > rec.best then
        rec.best = score
    end
    add_random_tile()
    local tile = max_tile()
    if tile > rec.tile then
        rec.tile = tile
    end
    if not game_counted then
        game_counted = true
        rec.games = rec.games + 1
    end

    local just_won = false
    if has_target(2048) and not won then
        won = true
        won_ack = false
        just_won = true
        if not win_recorded then
            win_recorded = true
            rec.wins = rec.wins + 1
        end
    end

    over = not can_move()
    sync_timer()
    moves_since_full = moves_since_full + 1
    mark_dirty()
    if just_won or over then
        save_state(true)
    else
        maybe_save()
    end

    if settings.sound and sys.beep then
        if just_won then
            pcall(sys.beep, 1800, 80)
        elseif over then
            pcall(sys.beep, 2200, 100)
        end
    end
    return true, just_won
end

local function undo_move()
    if not game_active or #undo_stack == 0 then
        return false
    end
    local item = table.remove(undo_stack)
    local rec = ensure_record(N)
    if game_counted and item.game_counted ~= true and rec.games > 0 then
        rec.games = rec.games - 1
    end
    if win_recorded and item.win_recorded ~= true and rec.wins > 0 then
        rec.wins = rec.wins - 1
    end
    timer_running = false
    if sys.set_timer then
        pcall(sys.set_timer, 0)
    end
    grid = clone_grid(item.grid)
    score = item.score or 0
    elapsed_ms = item.elapsed_ms or 0
    won = item.won == true
    won_ack = item.won_ack == true
    over = item.over == true
    game_counted = item.game_counted == true
    win_recorded = item.win_recorded == true
    sync_timer()
    mark_dirty()
    maybe_save()
    moves_since_full = moves_since_full + 1
    return true
end

local function has_progress()
    return game_active and (score > 0 or game_counted or #undo_stack > 0)
end

local function add_hit(id, x, y, width, height)
    hits[#hits + 1] = {id = id, x = x, y = y, w = width, h = height}
end

local function hit_at(x, y)
    for i = #hits, 1, -1 do
        local item = hits[i]
        if x >= item.x and x <= item.x + item.w
            and y >= item.y and y <= item.y + item.h then
            return item.id
        end
    end
    return nil
end

local function layout_home(landscape)
    if not landscape then
        local margin = 28
        local content_w = W - margin * 2
        local header_h = 120
        local hero_total = math.min(430, content_w)
        local tile_gap = 12
        local tile = math.floor((hero_total - tile_gap) / 2)
        hero_total = tile * 2 + tile_gap
        local stats_h = 92
        local primary_h = 74
        local secondary_h = 58
        local menu_h = 218
        local footer_h = 20
        local total_h = header_h + hero_total + stats_h + primary_h
            + menu_h + footer_h
        local block_count = 6
        if game_active then
            total_h = total_h + secondary_h
            block_count = 7
        end
        local available = H - 30 - 26
        local gap = math.floor(
            (available - total_h) / (block_count - 1)
        )
        if gap < 12 then
            gap = 12
        end
        local y = 30 + math.max(
            0,
            math.floor(
                (available - total_h - gap * (block_count - 1)) / 2
            )
        )
        ui.home_header = {x = margin, y = y, w = content_w, h = header_h}
        y = y + header_h + gap
        ui.hero = {
            x = math.floor((W - hero_total) / 2),
            y = y,
            tile = tile,
            gap = tile_gap,
            total = hero_total,
        }
        y = y + hero_total + gap
        ui.summary = {x = margin, y = y, w = content_w, h = stats_h}
        y = y + stats_h + gap
        ui.primary = {x = margin, y = y, w = content_w, h = primary_h}
        add_hit("primary", ui.primary.x, ui.primary.y, ui.primary.w, ui.primary.h)
        y = y + primary_h + gap
        if game_active then
            ui.new = {x = margin, y = y, w = content_w, h = secondary_h}
            add_hit("new", ui.new.x, ui.new.y, ui.new.w, ui.new.h)
            y = y + secondary_h + gap
        end
        ui.menu = {x = margin, y = y, w = content_w, h = menu_h}
        local row_h = 70
        local row_pad = 4
        ui.records = {
            x = margin,
            y = y + row_pad,
            w = content_w,
            h = row_h,
        }
        ui.help = {
            x = margin,
            y = y + row_pad + row_h,
            w = content_w,
            h = row_h,
        }
        ui.settings = {
            x = margin,
            y = y + row_pad + row_h * 2,
            w = content_w,
            h = row_h,
        }
        add_hit("records", ui.records.x, ui.records.y, ui.records.w, ui.records.h)
        add_hit("help", ui.help.x, ui.help.y, ui.help.w, ui.help.h)
        add_hit("settings", ui.settings.x, ui.settings.y, ui.settings.w, ui.settings.h)
        y = y + menu_h + gap
        ui.footer = {x = margin, y = y, w = content_w, h = footer_h}
        return
    end

    local content_x = 30
    local content_w = W - 51 - content_x * 2
    local right_x = math.floor(W * 0.52)
    local right_w = W - 51 - 30 - right_x
    local hero_total = math.min(332, math.max(260, right_x - 126))
    local tile_gap = 14
    local tile = math.floor((hero_total - tile_gap) / 2)
    hero_total = tile * 2 + tile_gap
    local hero_x = content_x + 42 + math.floor(
        math.max(0, right_x - content_x - 96 - hero_total) / 2
    )
    ui.home_header = {x = content_x + 36, y = 40, w = right_x - content_x - 52, h = 148}
    ui.hero = {
        x = hero_x,
        y = 244,
        tile = tile,
        gap = tile_gap,
        total = hero_total,
    }
    local summary_h = 90
    local primary_h = 84
    local new_h = 60
    local menu_h = 218
    local right_gap = 18
    local right_top = 36
    local right_bottom = 244 + hero_total
    local right_h = summary_h + right_gap + primary_h + right_gap
    if game_active then
        right_h = right_h + new_h + right_gap
    end
    right_h = right_h + menu_h
    local right_y = math.max(right_top, right_bottom - right_h)
    ui.summary = {x = right_x, y = right_y, w = right_w, h = summary_h}
    right_y = right_y + summary_h + right_gap
    ui.primary = {x = right_x, y = right_y, w = right_w, h = primary_h}
    add_hit("primary", ui.primary.x, ui.primary.y, ui.primary.w, ui.primary.h)
    right_y = right_y + primary_h + right_gap
    if game_active then
        ui.new = {x = right_x, y = right_y, w = right_w, h = new_h}
        add_hit("new", ui.new.x, ui.new.y, ui.new.w, ui.new.h)
        right_y = right_y + new_h + right_gap
    end
    local list_y = right_y
    local row_h = 70
    local row_pad = 4
    ui.menu = {x = right_x, y = list_y, w = right_w, h = menu_h}
    ui.records = {x = right_x, y = list_y + row_pad, w = right_w, h = row_h}
    ui.help = {x = right_x, y = list_y + row_pad + row_h, w = right_w, h = row_h}
    ui.settings = {x = right_x, y = list_y + row_pad + row_h * 2, w = right_w, h = row_h}
    add_hit("records", ui.records.x, ui.records.y, ui.records.w, ui.records.h)
    add_hit("help", ui.help.x, ui.help.y, ui.help.w, ui.help.h)
    add_hit("settings", ui.settings.x, ui.settings.y, ui.settings.w, ui.settings.h)
    ui.footer = {x = right_x, y = H - 48, w = right_w, h = 20}

end

local function layout_game_overlay()
    local overlay_w = math.min(board_size - 66, 502)
    if overlay_w < 329 then
        overlay_w = board_size - 30
    end
    local overlay_h = 339
    if overlay_h > board_size - 30 then
        overlay_h = board_size - 30
    end
    local ox = board_x + math.floor((board_size - overlay_w) / 2)
    local oy = board_y + math.floor((board_size - overlay_h) / 2)
    local button_x = ox + 28
    local button_w = overlay_w - 56
    local primary = {
        x = button_x,
        y = oy + overlay_h - 190,
        w = button_w,
        h = 71,
    }
    local secondary = {
        x = button_x,
        y = oy + overlay_h - 104,
        w = button_w,
        h = 63,
    }
    ui.overlay = {
        x = ox,
        y = oy,
        w = overlay_w,
        h = overlay_h,
        primary = primary,
        secondary = secondary,
    }
    add_hit("overlay_block", board_x, board_y, board_size, board_size)
    add_hit("overlay_primary", primary.x, primary.y, primary.w, primary.h)
    add_hit("overlay_secondary", secondary.x, secondary.y, secondary.w, secondary.h)
end

local function layout_game(landscape)
    local function compute_board(limit)
        local gap = math.max(10, math.floor(limit * 0.018))
        local next_cell = math.floor((limit - gap * (N + 1)) / N)
        board_size = next_cell * N + gap * (N + 1)
        cell = next_cell
        tile_gap = gap
    end

    if not landscape then
        local margin = 22
        local content_w = W - margin * 2
        ui.topbar = {x = margin, y = 18, w = content_w, h = 62}
        ui.settings = {x = W - margin - 62, y = 18, w = 62, h = 62}
        ui.home = {x = ui.settings.x - 10 - 62, y = 18, w = 62, h = 62}
        local gap = 10
        local unit = math.floor((content_w - gap * 2) / 3.10)
        local stat_w1 = math.max(120, unit * 1.12)
        local stat_w3 = math.max(110, content_w - gap * 2 - stat_w1 * 2)
        local stats_y = 96
        local stats_h = 86
        ui.score = {x = margin, y = stats_y, w = stat_w1, h = stats_h}
        ui.best = {x = margin + stat_w1 + gap, y = stats_y, w = stat_w1, h = stats_h}
        ui.time = {x = margin + (stat_w1 + gap) * 2, y = stats_y, w = stat_w3, h = stats_h}
        ui.stats_region = {
            x = margin - 6,
            y = stats_y - 8,
            w = content_w + 12,
            h = stats_h + 16,
        }

        compute_board(math.min(W - 26, 658))
        board_x = math.floor((W - board_size) / 2)
        local action_h = 68
        local action_gap = 14
        local action_y = H - 26 - action_h
        local stats_bottom = stats_y + stats_h
        local free = action_y - stats_bottom - board_size
        board_y = stats_bottom + math.floor(math.max(0, free) / 2)
        ui.board_region = {
            x = math.max(0, board_x - 6),
            y = board_y - 6,
            w = board_size + 12,
            h = board_size + 12,
        }

        local action_w = math.floor((content_w - action_gap) / 2)
        ui.undo = {x = margin, y = action_y, w = action_w, h = action_h}
        ui.new = {x = margin + action_w + action_gap, y = action_y, w = action_w, h = action_h}
    else
        local right_safe = 51
        local width_cap = math.max(329, W - 532)
        compute_board(math.min(H - 26, 658, width_cap))
        board_x = W - right_safe - 16 - board_size
        board_y = math.floor((H - board_size) / 2)
        ui.board_region = {
            x = math.max(0, board_x - 6),
            y = math.max(0, board_y - 6),
            w = board_size + 12,
            h = board_size + 12,
        }

        local panel_x = 28
        local panel_w = board_x - panel_x - 26
        ui.topbar = {x = panel_x, y = 20, w = panel_w, h = 58}
        ui.settings = {x = panel_x + panel_w - 56, y = 20, w = 56, h = 56}
        ui.home = {x = ui.settings.x - 8 - 56, y = 20, w = 56, h = 56}

        local stats_y = 98
        local stats_h = 94
        local stats_gap = 12
        ui.score = {x = panel_x, y = stats_y, w = panel_w, h = stats_h}
        ui.best = {
            x = panel_x,
            y = stats_y + stats_h + stats_gap,
            w = panel_w,
            h = stats_h,
        }
        ui.time = {
            x = panel_x,
            y = stats_y + (stats_h + stats_gap) * 2,
            w = panel_w,
            h = stats_h,
        }
        ui.stats_region = {
            x = panel_x - 6,
            y = stats_y - 6,
            w = panel_w + 12,
            h = stats_h * 3 + stats_gap * 2 + 12,
        }

        local action_h = 70
        local action_gap = 12
        local action_y = H - 26 - action_h
        local action_w = math.floor((panel_w - action_gap) / 2)
        ui.undo = {x = panel_x, y = action_y, w = action_w, h = action_h}
        ui.new = {x = panel_x + action_w + action_gap, y = action_y, w = action_w, h = action_h}
    end

    add_hit("home", ui.home.x, ui.home.y, ui.home.w, ui.home.h)
    add_hit("settings", ui.settings.x, ui.settings.y, ui.settings.w, ui.settings.h)
    add_hit("undo", ui.undo.x, ui.undo.y, ui.undo.w, ui.undo.h)
    add_hit("new", ui.new.x, ui.new.y, ui.new.w, ui.new.h)
    if overlay_active() then
        layout_game_overlay()
    end
end

local function layout_settings(landscape)
    local function layout_refresh_buttons(track_y, track_h)
        local track_x = ui.refresh_card.x + 24
        local track_w = ui.refresh_card.w - 48
        local button_pad = 5
        local button_gap = 6
        local button_w = math.floor(
            (track_w - button_pad * 2 - button_gap * ( #REFRESH_OPTIONS - 1 ))
            / #REFRESH_OPTIONS
        )
        local button_h = track_h - button_pad * 2
        ui.refresh_buttons = {}
        for index, value in ipairs(REFRESH_OPTIONS) do
            local button = {
                value = value,
                x = track_x + button_pad + (button_w + button_gap) * (index - 1),
                y = track_y + button_pad,
                w = button_w,
                h = button_h,
            }
            ui.refresh_buttons[index] = button
            add_hit("refresh_" .. tostring(value), button.x, button.y, button.w, button.h)
        end
    end

    if not landscape then
        local margin = 22
        local content_w = W - margin * 2
        ui.back = {x = margin, y = 20, w = 62, h = 62}
        ui.title_x = 96
        ui.title_y = 14
        ui.subtitle_y = 62

        local board_h = 200
        local game_h = 288
        local refresh_h = 278
        local top = 126
        local note_y = H - 56
        local bottom = note_y - 20
        local free = bottom - top - board_h - game_h - refresh_h
        local gap = math.max(18, math.min(72, math.floor(free / 3)))
        local y = top

        ui.board_card = {x = margin, y = y, w = content_w, h = board_h}
        local track_x = margin + 24
        local track_w = content_w - 48
        local track_y = y + 78
        local track_h = 72
        local button_pad = 5
        local button_gap = 6
        local button_w = math.floor(
            (track_w - button_pad * 2 - button_gap * 2) / 3
        )
        local button_h = track_h - button_pad * 2
        ui.size_buttons = {}
        for index, size in ipairs(SIZES) do
            ui.size_buttons[index] = {
                size = size,
                x = track_x + button_pad + (button_w + button_gap) * (index - 1),
                y = track_y + button_pad,
                w = button_w,
                h = button_h,
            }
        end

        y = y + board_h + gap
        ui.game_card = {x = margin, y = y, w = content_w, h = game_h}
        local row_h = 88
        local row_pad = 12
        local row_x = margin + 20
        local row_w = content_w - 40
        ui.toggle_confirm = {x = row_x, y = y + row_pad, w = row_w, h = row_h}
        ui.toggle_autosave = {x = row_x, y = y + row_pad + row_h, w = row_w, h = row_h}
        ui.toggle_sound = {x = row_x, y = y + row_pad + row_h * 2, w = row_w, h = row_h}

        y = y + game_h + gap
        ui.refresh_card = {x = margin, y = y, w = content_w, h = refresh_h}
        layout_refresh_buttons(y + 96, 72)
        ui.refresh_now = {
            x = margin + content_w - 24 - 224,
            y = y + 196,
            w = 224,
            h = 60,
        }
        ui.settings_note = {
            x = margin,
            y = note_y,
            w = content_w,
            h = 22,
        }
    else
        local content_x = 30
        local content_w = W - 51 - content_x * 2
        local gap = 20
        local col_w = math.floor((content_w - gap) / 2)
        local left_x = content_x
        local right_x = content_x + col_w + gap

        ui.back = {x = content_x, y = 20, w = 56, h = 56}
        ui.title_x = content_x + 78
        ui.title_y = 14
        ui.subtitle_y = 60

        ui.board_card = {x = left_x, y = 104, w = col_w, h = 196}
        local track_x = left_x + 22
        local track_w = col_w - 44
        local track_y = 104 + 74
        local track_h = 64
        local button_pad = 5
        local button_gap = 10
        local button_gap_small = 6
        local button_w = math.floor(
            (track_w - button_pad * 2 - button_gap_small * 2) / 3
        )
        local button_h = track_h - button_pad * 2
        ui.size_buttons = {}
        for index, size in ipairs(SIZES) do
            ui.size_buttons[index] = {
                size = size,
                x = track_x + button_pad + (button_w + button_gap_small) * (index - 1),
                y = track_y + button_pad,
                w = button_w,
                h = button_h,
            }
        end

        ui.refresh_card = {x = left_x, y = 322, w = col_w, h = 286}
        layout_refresh_buttons(322 + 94, 64)
        ui.refresh_now = {
            x = left_x + col_w - 22 - 210,
            y = 322 + 200,
            w = 210,
            h = 56,
        }
        ui.game_card = {x = right_x, y = 104, w = col_w, h = 288}
        local row_h = 84
        local row_pad = 14
        local row_x = right_x + 20
        local row_w = col_w - 40
        ui.toggle_confirm = {x = row_x, y = 104 + row_pad, w = row_w, h = row_h}
        ui.toggle_autosave = {
            x = row_x,
            y = 104 + row_pad + row_h,
            w = row_w,
            h = row_h,
        }
        ui.toggle_sound = {
            x = row_x,
            y = 104 + row_pad + row_h * 2,
            w = row_w,
            h = row_h,
        }
        ui.tip_card = {x = right_x, y = 414, w = col_w, h = 154}
        ui.settings_note = {
            x = content_x,
            y = H - 46,
            w = content_w,
            h = 20,
        }
    end

    add_hit("back", ui.back.x, ui.back.y, ui.back.w, ui.back.h)
    for _, button in ipairs(ui.size_buttons) do
        add_hit("size_" .. tostring(button.size), button.x, button.y, button.w, button.h)
    end
    add_hit("toggle_confirm", ui.toggle_confirm.x, ui.toggle_confirm.y, ui.toggle_confirm.w, ui.toggle_confirm.h)
    add_hit("toggle_autosave", ui.toggle_autosave.x, ui.toggle_autosave.y, ui.toggle_autosave.w, ui.toggle_autosave.h)
    add_hit("toggle_sound", ui.toggle_sound.x, ui.toggle_sound.y, ui.toggle_sound.w, ui.toggle_sound.h)
    add_hit("refresh_now", ui.refresh_now.x, ui.refresh_now.y, ui.refresh_now.w, ui.refresh_now.h)
end

local function layout_records(landscape)
    ui.record_cards = {}
    if not landscape then
        ui.back = {x = 22, y = 20, w = 62, h = 62}
        ui.title_x = 96
        ui.title_y = 14
        ui.subtitle_y = 62
        ui.summary = {x = 22, y = 110, w = W - 44, h = 96}
        local y = 224
        for index, size in ipairs(SIZES) do
            local card_h = 232
            ui.record_cards[index] = {x = 22, y = y, w = W - 44, h = card_h, size = size}
            y = y + card_h + 18
        end
        ui.records_note = {x = 22, y = H - 62, w = W - 44, h = 22}
    else
        ui.back = {x = 30, y = 20, w = 56, h = 56}
        ui.title_x = 100
        ui.title_y = 14
        ui.subtitle_y = 60
        local content_x = 30
        local content_w = W - 51 - content_x * 2
        local gap = 20
        local card_w = math.floor((content_w - gap * 2) / 3)
        for index, size in ipairs(SIZES) do
            ui.record_cards[index] = {
                x = content_x + (card_w + gap) * (index - 1),
                y = 104,
                w = card_w,
                h = 420,
                size = size,
            }
        end
        ui.summary = {x = content_x, y = 540, w = content_w, h = 84}
    end
    add_hit("back", ui.back.x, ui.back.y, ui.back.w, ui.back.h)
end

local function layout_help(landscape)
    ui.step_cards = {}
    if not landscape then
        ui.back = {x = 22, y = 20, w = 62, h = 62}
        ui.title_x = 96
        ui.title_y = 14
        ui.subtitle_y = 62
        local y = 110
        for index = 1, 4 do
            local card_h = 164
            ui.step_cards[index] = {x = 22, y = y, w = W - 44, h = card_h}
            y = y + card_h + 14
        end
        ui.tip = {x = 22, y = y + 6, w = W - 44, h = 146}
    else
        ui.back = {x = 30, y = 20, w = 56, h = 56}
        ui.title_x = 100
        ui.title_y = 14
        ui.subtitle_y = 60
        local content_x = 30
        local content_w = W - 51 - content_x * 2
        local gap = 20
        local card_w = math.floor((content_w - gap) / 2)
        ui.step_cards[1] = {x = content_x, y = 104, w = card_w, h = 196}
        ui.step_cards[2] = {x = content_x + card_w + gap, y = 104, w = card_w, h = 196}
        ui.step_cards[3] = {x = content_x, y = 314, w = card_w, h = 196}
        ui.step_cards[4] = {x = content_x + card_w + gap, y = 314, w = card_w, h = 196}
        ui.tip = {x = content_x, y = 524, w = content_w, h = 100}
    end
    add_hit("back", ui.back.x, ui.back.y, ui.back.w, ui.back.h)
end

local function layout_modal(landscape)
    local modal_w = math.min(W - 71, landscape and 608 or 532)
    local modal_h = 319
    local mx = math.floor((W - modal_w) / 2)
    local my = math.floor((H - modal_h) / 2)
    local gap = 15
    local button_w = math.floor((modal_w - 56 - gap) / 2)
    local button_y = my + modal_h - 104
    ui.modal = {
        x = mx,
        y = my,
        w = modal_w,
        h = modal_h,
        cancel = {x = mx + 28, y = button_y, w = button_w, h = 71},
        confirm = {x = mx + 28 + button_w + gap, y = button_y, w = button_w, h = 71},
    }
    hits = {}
    add_hit("modal_block", 0, 0, W, H)
    add_hit("confirm_cancel", ui.modal.cancel.x, ui.modal.cancel.y, ui.modal.cancel.w, ui.modal.cancel.h)
    add_hit("confirm_ok", ui.modal.confirm.x, ui.modal.confirm.y, ui.modal.confirm.w, ui.modal.confirm.h)
end

local function layout()
    W, H = gfx.size()
    local landscape = W > H
    hits = {}
    ui = {}
    if screen == "home" then
        layout_home(landscape)
    elseif screen == "game" then
        layout_game(landscape)
    elseif screen == "settings" then
        layout_settings(landscape)
    elseif screen == "records" then
        layout_records(landscape)
    elseif screen == "help" then
        layout_help(landscape)
    end
    if modal_active() then
        layout_modal(landscape)
    end
end

local function text_width(text, size, bold)
    if gfx.text_w then
        local ok, width = pcall(gfx.text_w, text, size, bold == true)
        if ok and type(width) == "number" then
            return width
        end
    end
    return math.floor(#tostring(text) * size * 0.56)
end

local function format_duration(milliseconds)
    local total_seconds = math.floor(math.max(0, milliseconds) / 1000)
    local hours = math.floor(total_seconds / 3600)
    local minutes = math.floor((total_seconds % 3600) / 60)
    local seconds = total_seconds % 60
    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, seconds)
    end
    return string.format("%02d:%02d", minutes, seconds)
end

local function draw_card(box, radius, fill)
    gfx.rrect(box.x, box.y, box.w, box.h, radius or 22, fill or C.panel)
end

local function draw_glyph(kind, cx, cy, size, color)
    local half = size * 0.5
    local stroke = math.max(2, size * 0.085)
    if kind == "back" then
        gfx.line(cx + half * 0.24, cy - half * 0.54, cx - half * 0.34, cy, stroke, color)
        gfx.line(cx - half * 0.34, cy, cx + half * 0.24, cy + half * 0.54, stroke, color)
    elseif kind == "chevron" then
        gfx.line(cx - half * 0.18, cy - half * 0.46, cx + half * 0.24, cy, stroke, color)
        gfx.line(cx + half * 0.24, cy, cx - half * 0.18, cy + half * 0.46, stroke, color)
    elseif kind == "home" then
        gfx.line(cx - half * 0.78, cy - half * 0.06, cx, cy - half * 0.74, stroke, color)
        gfx.line(cx, cy - half * 0.74, cx + half * 0.78, cy - half * 0.06, stroke, color)
        gfx.line(cx - half * 0.58, cy - half * 0.02, cx - half * 0.58, cy + half * 0.68, stroke, color)
        gfx.line(cx + half * 0.58, cy - half * 0.02, cx + half * 0.58, cy + half * 0.68, stroke, color)
        gfx.line(cx - half * 0.58, cy + half * 0.68, cx + half * 0.58, cy + half * 0.68, stroke, color)
        gfx.line(cx - half * 0.16, cy + half * 0.68, cx - half * 0.16, cy + half * 0.18, stroke, color)
        gfx.line(cx + half * 0.16, cy + half * 0.68, cx + half * 0.16, cy + half * 0.18, stroke, color)
        gfx.line(cx - half * 0.16, cy + half * 0.18, cx + half * 0.16, cy + half * 0.18, stroke, color)
    elseif kind == "settings" then
        for row = -1, 1 do
            local line_y = cy + row * half * 0.58
            gfx.line(cx - half * 0.76, line_y, cx + half * 0.76, line_y, stroke, color)
            local knob_x = cx
            if row == -1 then
                knob_x = cx - half * 0.34
            elseif row == 1 then
                knob_x = cx + half * 0.34
            else
                knob_x = cx - half * 0.02
            end
            gfx.circle(knob_x, line_y, half * 0.18, color)
        end
    elseif kind == "undo" then
        gfx.line(cx - half * 0.62, cy - half * 0.34, cx - half * 0.04, cy - half * 0.34, stroke, color)
        gfx.line(cx - half * 0.62, cy - half * 0.34, cx - half * 0.3, cy - half * 0.66, stroke, color)
        gfx.line(cx - half * 0.62, cy - half * 0.34, cx - half * 0.3, cy - half * 0.02, stroke, color)
        gfx.line(cx - half * 0.04, cy - half * 0.34, cx + half * 0.36, cy - half * 0.18, stroke, color)
        gfx.line(cx + half * 0.36, cy - half * 0.18, cx + half * 0.54, cy + half * 0.16, stroke, color)
        gfx.line(cx + half * 0.54, cy + half * 0.16, cx + half * 0.32, cy + half * 0.48, stroke, color)
        gfx.line(cx + half * 0.32, cy + half * 0.48, cx - half * 0.22, cy + half * 0.52, stroke, color)
    elseif kind == "new" then
        local radius = half * 0.72
        gfx.ring(cx - radius, cy - radius, radius * 2, radius * 2, radius, stroke, color)
        gfx.line(cx - radius * 0.42, cy, cx + radius * 0.42, cy, stroke, color)
        gfx.line(cx, cy - radius * 0.42, cx, cy + radius * 0.42, stroke, color)
    elseif kind == "plus" then
        gfx.line(cx - half * 0.55, cy, cx + half * 0.55, cy, stroke, color)
        gfx.line(cx, cy - half * 0.55, cx, cy + half * 0.55, stroke, color)
    elseif kind == "records" then
        gfx.line(cx - half * 0.42, cy - half * 0.56, cx + half * 0.42, cy - half * 0.56, stroke, color)
        gfx.line(cx - half * 0.42, cy - half * 0.56, cx - half * 0.28, cy + half * 0.02, stroke, color)
        gfx.line(cx + half * 0.42, cy - half * 0.56, cx + half * 0.28, cy + half * 0.02, stroke, color)
        gfx.line(cx - half * 0.28, cy + half * 0.02, cx + half * 0.28, cy + half * 0.02, stroke, color)
        gfx.line(cx, cy + half * 0.02, cx, cy + half * 0.46, stroke, color)
        gfx.line(cx - half * 0.34, cy + half * 0.52, cx + half * 0.34, cy + half * 0.52, stroke, color)
    elseif kind == "help" then
        local radius = half * 0.78
        gfx.ring(cx - radius, cy - radius, radius * 2, radius * 2, radius, stroke, color)
        local font_size = math.max(15, math.floor(size * 0.68))
        gfx.text(cx, cy - font_size * 0.6, "?", font_size, true, color, 1, size)
    elseif kind == "play" then
        gfx.line(cx - half * 0.34, cy - half * 0.54, cx + half * 0.46, cy, stroke, color)
        gfx.line(cx + half * 0.46, cy, cx - half * 0.34, cy + half * 0.54, stroke, color)
        gfx.line(cx - half * 0.34, cy + half * 0.54, cx - half * 0.34, cy - half * 0.54, stroke, color)
    elseif kind == "clock" then
        local radius = half * 0.78
        gfx.ring(cx - radius, cy - radius, radius * 2, radius * 2, radius, stroke, color)
        gfx.line(cx, cy, cx, cy - radius * 0.52, stroke, color)
        gfx.line(cx, cy, cx + radius * 0.44, cy + radius * 0.2, stroke, color)
    end
end

local function draw_icon_button(box, kind, glyph_kind)
    local radius = math.min(20, math.floor(box.w * 0.32))
    gfx.rrect(box.x, box.y, box.w, box.h, radius, C.panel)
    draw_glyph(
        glyph_kind or kind,
        box.x + box.w * 0.5,
        box.y + box.h * 0.5,
        math.min(30, math.floor(box.w * 0.48)),
        C.ink
    )
end

local function draw_button(box, label, style, disabled, glyph_kind, font_size)
    style = style or "secondary"
    local fill = C.panel
    local foreground = C.ink
    if style == "primary" then
        fill = C.ink
        foreground = C.paper
    elseif style == "ghost" then
        fill = C.panel_alt
        foreground = C.ink
    end
    if disabled then
        fill = C.panel_alt
        foreground = 160
    end

    local radius = math.min(24, math.floor(box.h * 0.28))
    gfx.rrect(box.x, box.y, box.w, box.h, radius, fill)

    local base_size = font_size or (box.h >= 89 and 30 or box.h >= 71 and 28 or 25)
    local size = base_size
    if glyph_kind then
        local icon_size = math.min(28, box.h - 28)
        local label_w = text_width(label, size, true)
        local gap = 10
        local group_w = icon_size + gap + label_w
        local start_x = box.x + math.floor((box.w - group_w) / 2)
        draw_glyph(
            glyph_kind,
            start_x + icon_size * 0.5,
            box.y + box.h * 0.5,
            icon_size,
            foreground
        )
        gfx.text(
            start_x + icon_size + gap,
            box.y + (box.h - size * 1.16) * 0.5,
            label,
            size,
            true,
            foreground,
            0,
            label_w + 5
        )
    else
        gfx.text(
            box.x + box.w * 0.5,
            box.y + (box.h - size * 1.16) * 0.5,
            label,
            size,
            true,
            foreground,
            1,
            box.w - 30
        )
    end
end

local function draw_metric_strip(box, items, value_size)
    draw_card(box, 22, C.panel)
    value_size = value_size or 32
    local count = #items
    local column_w = box.w / count
    for index, item in ipairs(items) do
        local center_x = box.x + column_w * (index - 0.5)
        if index > 1 then
            local divider_x = box.x + column_w * (index - 1)
            gfx.line(
                divider_x,
                box.y + 16,
                divider_x,
                box.y + box.h - 16,
                1,
                C.rule
            )
        end
        gfx.text(center_x, box.y + 13, item.label, 18, true, C.muted, 1, column_w - 20)
        gfx.text(
            center_x,
            box.y + box.h - value_size * 1.16 - 8,
            tostring(item.value),
            value_size,
            true,
            C.ink,
            1,
            column_w - 15
        )
    end
end

local function draw_toggle(box, enabled)
    local fill = enabled and C.ink or C.disabled
    gfx.rrect(box.x, box.y, box.w, box.h, box.h * 0.5, fill)
    local knob_radius = math.floor(box.h * 0.5) - 6
    local knob_x
    if enabled then
        knob_x = box.x + box.w - math.floor(box.h * 0.5)
    else
        knob_x = box.x + math.floor(box.h * 0.5)
    end
    gfx.circle(
        knob_x,
        box.y + math.floor(box.h * 0.5),
        knob_radius,
        C.paper
    )
end

local function toggle_box_for(row)
    return {
        x = row.x + row.w - 88,
        y = row.y + math.floor((row.h - 48) / 2),
        w = 88,
        h = 48,
    }
end

local function draw_setting_row(row, title, helper, enabled)
    local title_y = row.y + math.floor((row.h - 52) / 2)
    local helper_y = title_y + 33
    gfx.text(row.x, title_y, title, 27, true, C.ink, 0, row.w - 118)
    gfx.text(row.x, helper_y, helper, 19, false, C.muted, 0, row.w - 118)
    draw_toggle(toggle_box_for(row), enabled)
end

local function tile_style(value)
    if value == 2 then
        return C.tile2, C.ink, nil, nil, nil
    elseif value == 4 then
        return C.tile4, C.ink, nil, nil, nil
    elseif value == 8 then
        return C.tile8, C.ink, nil, nil, nil
    elseif value == 16 then
        return C.tile16, C.ink, nil, nil, nil
    elseif value == 32 then
        return C.tile32, C.ink, nil, nil, nil
    elseif value == 64 then
        return C.tile64, C.paper, nil, nil, nil
    elseif value == 128 then
        return C.tile128, C.paper, nil, nil, nil
    elseif value == 256 then
        return C.tile256, C.paper, nil, nil, nil
    elseif value == 512 then
        return C.tile512, C.paper, nil, nil, nil
    elseif value == 1024 then
        return 0, C.paper, nil, C.paper, 2
    elseif value == 2048 then
        return 0, C.paper, nil, C.paper, 3
    end
    return 0, C.paper, nil, C.paper, 3
end

local function draw_tile(x, y, value)
    local radius = math.max(10, math.floor(cell * 0.12))
    if value == 0 then
        gfx.rrect(x, y, cell, cell, radius, C.empty)
        local dot = math.max(2, math.floor(cell * 0.032))
        gfx.circle(
            x + math.floor(cell * 0.5),
            y + math.floor(cell * 0.5),
            dot,
            C.dot
        )
        return
    end

    local fill, foreground, border, inner, inner_stroke = tile_style(value)
    gfx.rrect(x, y, cell, cell, radius, fill)
    if inner then
        local inset = (value >= 2048) and 9 or 6
        local inner_radius = math.max(5, radius - inset)
        gfx.ring(
            x + inset,
            y + inset,
            cell - inset * 2,
            cell - inset * 2,
            inner_radius,
            inner_stroke or 2,
            inner
        )
    end

    local text = tostring(value)
    local digits = #text
    local scale = 0.40
    if digits == 3 then
        scale = 0.32
    elseif digits == 4 then
        scale = 0.26
    elseif digits == 5 then
        scale = 0.22
    elseif digits >= 6 then
        scale = 0.18
    end
    local font_size = math.max(19, math.min(81, math.floor(cell * scale)))
    gfx.text(
        x + math.floor(cell * 0.5),
        y + math.floor((cell - font_size * 1.16) * 0.5),
        text,
        font_size,
        true,
        foreground,
        1,
        cell - 10
    )
end

local function draw_board()
    gfx.rrect(board_x, board_y, board_size, board_size, 28, C.stage)
    for row = 0, N - 1 do
        for col = 0, N - 1 do
            local x = board_x + tile_gap + col * (cell + tile_gap)
            local y = board_y + tile_gap + row * (cell + tile_gap)
            draw_tile(x, y, grid[row * N + col + 1] or 0)
        end
    end
end

local function draw_mosaic_tile(x, y, size, value, fill, foreground)
    local radius = math.max(16, math.floor(size * 0.17))
    gfx.rrect(x, y, size, size, radius, fill)
    local digits = #tostring(value)
    local scale = digits >= 3 and 0.28 or 0.34
    local font_size = math.max(24, math.min(88, math.floor(size * scale)))
    gfx.text(
        x + math.floor(size * 0.5),
        y + math.floor((size - font_size * 1.16) * 0.5),
        value,
        font_size,
        true,
        foreground,
        1,
        size - 10
    )
end

local function draw_hero(hero)
    local step = hero.tile + hero.gap
    draw_mosaic_tile(hero.x, hero.y, hero.tile, "2", C.panel, C.ink)
    draw_mosaic_tile(hero.x + step, hero.y, hero.tile, "4", C.panel_alt, C.ink)
    draw_mosaic_tile(hero.x, hero.y + step, hero.tile, "8", 194, C.ink)
    draw_mosaic_tile(hero.x + step, hero.y + step, hero.tile, "16", C.ink, C.paper)
end

local function size_tag(size)
    if size == 3 then
        return L("紧凑", "Compact")
    elseif size == 5 then
        return L("宽松", "Relaxed")
    end
    return L("经典", "Classic")
end

local function size_description(size)
    if size == 3 then
        return L("更快、更烧脑", "Faster and tougher")
    elseif size == 5 then
        return L("空间更多，适合长局", "Roomier for longer runs")
    end
    return L("均衡的标准体验", "Balanced classic play")
end

local function current_board_summary()
    local rec = ensure_record(N)
    local best_value = rec.best
    local tile_value = rec.tile
    if game_active then
        if score > best_value then
            best_value = score
        end
        local active_tile = max_tile()
        if active_tile > tile_value then
            tile_value = active_tile
        end
    end
    return best_value, tile_value
end

local function draw_home_footer()
    local box = ui.footer
    if not box then
        return
    end
    local autosave = settings.autosave and L("开启", "on") or L("关闭", "off")
    local left = L(
        N .. " × " .. N .. " · 自动保存" .. autosave,
        N .. " × " .. N .. " · Autosave " .. autosave
    )
    gfx.text(
        box.x,
        box.y,
        left,
        18,
        false,
        C.muted,
        0,
        math.floor(box.w * 0.68)
    )
    gfx.text(
        box.x + box.w,
        box.y,
        L("滑动操作", "SWIPE"),
        18,
        false,
        C.muted,
        2,
        math.floor(box.w * 0.28)
    )
end

local function draw_pill(text, right_x, y, height, fill, foreground, font_size)
    local width = math.ceil(text_width(text, font_size, true)) + 28
    local box = {
        x = right_x - width,
        y = y,
        w = width,
        h = height,
    }
    gfx.rrect(box.x, box.y, box.w, box.h, math.floor(height / 2), fill or C.panel)
    gfx.text(
        box.x + math.floor(box.w / 2),
        box.y + math.floor((box.h - font_size * 1.16) / 2),
        text,
        font_size,
        true,
        foreground or C.muted,
        1,
        box.w - 12
    )
    return box
end

local function draw_menu_row(row, label, glyph_kind)
    local icon_size = 25
    draw_glyph(
        glyph_kind,
        row.x + 38,
        row.y + math.floor(row.h / 2),
        icon_size,
        C.muted
    )
    gfx.text(
        row.x + 72,
        row.y + math.floor((row.h - 28 * 1.16) / 2),
        label,
        28,
        true,
        C.ink,
        0,
        row.w - 128
    )
    draw_glyph("chevron", row.x + row.w - 34, row.y + math.floor(row.h / 2), 20, C.chevron)
end

local function draw_home()
    local landscape = W > H
    local header = ui.home_header
    local title_size = landscape and 96 or 78
    gfx.text(
        header.x,
        header.y,
        "2048",
        title_size,
        true,
        C.ink,
        0,
        header.w - 100
    )
    gfx.text(
        header.x,
        header.y + (landscape and 120 or 93),
        L("滑动合并，创造更大的数字", "Swipe and merge to go bigger"),
        landscape and 25 or 22,
        false,
        C.muted,
        0,
        header.w
    )
    local size_label = N .. " × " .. N
    if landscape then
        local logo_w = math.ceil(text_width("2048", title_size, true))
        local pill_w = math.ceil(text_width(size_label, 18, true)) + 28
        draw_pill(
            size_label,
            header.x + logo_w + 20 + pill_w,
            header.y + 24,
            36,
            C.panel,
            C.muted,
            18
        )
    else
        draw_pill(
            size_label,
            header.x + header.w,
            header.y + 2,
            36,
            C.panel,
            C.muted,
            18
        )
    end

    draw_hero(ui.hero)
    local best_value, tile_value = current_board_summary()
    draw_metric_strip(ui.summary, {
        {label = L("最高分", "BEST"), value = best_value},
        {label = L("最大方块", "LARGEST"), value = tile_value > 0 and tile_value or "—"},
    }, 37)

    local primary_label = game_active
        and L("继续游戏", "CONTINUE GAME")
        or L("开始游戏", "START GAME")
    draw_button(ui.primary, primary_label, "primary", false, "play", 34)

    if game_active and ui.new then
        draw_button(ui.new, L("开始新局", "NEW GAME"), "ghost", false, "plus", 26)
    end

    draw_card(ui.menu, 24, C.panel)
    local rows = {
        {box = ui.records, label = L("最高记录", "BEST RECORDS"), glyph = "records"},
        {box = ui.help, label = L("玩法说明", "HOW TO PLAY"), glyph = "help"},
        {box = ui.settings, label = L("设置", "SETTINGS"), glyph = "settings"},
    }
    for index, row in ipairs(rows) do
        draw_menu_row(row.box, row.label, row.glyph)
        if index < #rows then
            local line_y = row.box.y + row.box.h
            gfx.line(
                ui.menu.x + 24,
                line_y,
                ui.menu.x + ui.menu.w - 24,
                line_y,
                1,
                C.rule
            )
        end
    end
    draw_home_footer()
end

local function draw_game_overlay()
    local item = ui.overlay
    if not item then
        return
    end
    local is_win = won and not won_ack
    gfx.rrect(item.x + 8, item.y + 8, item.w, item.h, 28, 198)
    gfx.rrect(item.x, item.y, item.w, item.h, 28, C.paper)

    local title = is_win and L("2048 达成", "2048 REACHED") or L("本局结束", "GAME OVER")
    gfx.text(
        item.x + math.floor(item.w * 0.5),
        item.y + 40,
        title,
        42,
        true,
        C.ink,
        1,
        item.w - 46
    )
    local elapsed_text = format_duration(live_elapsed())
    local subtitle = L(
        "得分 " .. score .. "  ·  用时 " .. elapsed_text,
        "Score " .. score .. "  ·  Time " .. elapsed_text
    )
    gfx.text(
        item.x + math.floor(item.w * 0.5),
        item.y + 108,
        subtitle,
        24,
        false,
        C.muted,
        1,
        item.w - 46
    )

    local primary_label = is_win and L("继续挑战", "KEEP GOING") or L("再来一局", "PLAY AGAIN")
    local secondary_label
    if is_win then
        secondary_label = L("返回首页", "HOME")
    elseif #undo_stack > 0 then
        secondary_label = L("撤销一步", "UNDO")
    else
        secondary_label = L("返回首页", "HOME")
    end
    draw_button(item.primary, primary_label, "primary", false, nil, 28)
    draw_button(item.secondary, secondary_label, "secondary", false, nil, 26)
end

local function draw_game_stat(box, label, value)
    value = tostring(value)
    local value_size = string.find(value, ":", 1, true) and 29 or 36
    local max_width = box.w - 34
    while value_size > 20 and text_width(value, value_size, true) > max_width do
        value_size = value_size - 1
    end
    gfx.text(box.x + 18, box.y + 12, label, 18, true, C.muted, 0, box.w - 32)
    gfx.text(
        box.x + 18,
        box.y + box.h - value_size * 1.16 - 8,
        value,
        value_size,
        true,
        C.ink,
        0,
        max_width
    )
end

local function draw_segment_button(button, label, active, font_size)
    if active then
        gfx.rrect(button.x, button.y, button.w, button.h, 12, C.ink)
    end
    local size = font_size or 26
    gfx.text(
        button.x + math.floor(button.w * 0.5),
        button.y + math.floor((button.h - size * 1.16) / 2),
        label,
        size,
        true,
        active and C.paper or C.muted,
        1,
        button.w - 8
    )
end

local function draw_game()
    local landscape = W > H
    draw_icon_button(ui.home, "home")
    draw_icon_button(ui.settings, "settings")
    local topbar = ui.topbar
    local logo_size = landscape and 44 or 46
    gfx.text(
        topbar.x,
        topbar.y + 4,
        "2048",
        logo_size,
        true,
        C.ink,
        0,
        topbar.w - 130
    )
    local logo_w = text_width("2048", logo_size, true)
    local tag = N .. " × " .. N .. " · " .. size_tag(N)
    local tag_w = math.ceil(text_width(tag, 17, true)) + 28
    local tag_x = topbar.x + math.ceil(logo_w) + 14
    if tag_x + tag_w <= ui.home.x - 12 then
        gfx.rrect(tag_x, topbar.y + 14, tag_w, 34, 17, C.panel)
        gfx.text(
            tag_x + math.floor(tag_w * 0.5),
            topbar.y + 14 + math.floor((34 - 17 * 1.16) / 2),
            tag,
            17,
            true,
            C.muted,
            1,
            tag_w - 10
        )
    end

    if landscape then
        local stat_rows = {
            {
                box = ui.score,
                label = L("分数", "SCORE"),
                value = score,
            },
            {
                box = ui.best,
                label = L("最高", "BEST"),
                value = ensure_record(N).best,
            },
            {
                box = ui.time,
                label = L("用时", "TIME"),
                value = format_duration(live_elapsed()),
            },
        }
        for _, row in ipairs(stat_rows) do
            draw_card(row.box, 20, C.panel)
            gfx.text(
                row.box.x + 22,
                row.box.y + math.floor((row.box.h - 20 * 1.16) / 2),
                row.label,
                20,
                true,
                C.muted,
                0,
                row.box.w - 160
            )
            local text = tostring(row.value)
            local size = string.find(text, ":", 1, true) and 32 or 38
            while size > 22 and text_width(text, size, true) > row.box.w - 160 do
                size = size - 1
            end
            gfx.text(
                row.box.x + row.box.w - 22,
                row.box.y + math.floor((row.box.h - size * 1.16) / 2),
                text,
                size,
                true,
                C.ink,
                2,
                row.box.w - 80
            )
        end
    else
        local stats_x = ui.score.x
        local stats_right = ui.time.x + ui.time.w
        draw_card(
            {
                x = stats_x,
                y = ui.score.y,
                w = stats_right - stats_x,
                h = ui.score.h,
            },
            20,
            C.panel
        )
        local divider_y = ui.score.y + 16
        local divider_bottom = ui.score.y + ui.score.h - 16
        gfx.line(
            ui.score.x + ui.score.w + 5,
            divider_y,
            ui.score.x + ui.score.w + 5,
            divider_bottom,
            1,
            C.rule
        )
        gfx.line(
            ui.best.x + ui.best.w + 5,
            divider_y,
            ui.best.x + ui.best.w + 5,
            divider_bottom,
            1,
            C.rule
        )
        draw_game_stat(ui.score, L("分数 / SCORE", "SCORE"), score)
        draw_game_stat(ui.best, L("最高 / BEST", "BEST"), ensure_record(N).best)
        draw_game_stat(ui.time, L("用时 / TIME", "TIME"), format_duration(live_elapsed()))
    end

    draw_board()

    local actions_disabled = overlay_active()
    local undo_disabled = actions_disabled or #undo_stack == 0
    draw_button(ui.undo, L("撤销", "UNDO"), "secondary", undo_disabled, "undo", 24)
    draw_button(ui.new, L("新局", "NEW"), "ghost", actions_disabled, "new", 24)

    if overlay_active() then
        draw_game_overlay()
    end
end

local function draw_settings()
    local landscape = W > H
    draw_icon_button(ui.back, "back", "back")
    gfx.text(
        ui.title_x,
        ui.title_y,
        L("设置", "SETTINGS"),
        landscape and 40 or 43,
        true,
        C.ink,
        0,
        W - ui.title_x - 38
    )
    gfx.text(
        ui.title_x,
        ui.subtitle_y,
        "SETTINGS",
        18,
        true,
        C.muted,
        0,
        W - ui.title_x - 38
    )

    draw_card(ui.board_card, 22, C.panel)
    gfx.text(
        ui.board_card.x + 24,
        ui.board_card.y + 20,
        L("棋盘尺寸", "BOARD SIZE"),
        30,
        true,
        C.ink,
        0,
        ui.board_card.w - 220
    )
    gfx.text(
        ui.board_card.x + ui.board_card.w - 24,
        ui.board_card.y + 27,
        L("当前 ", "Current ") .. settings.board_size
            .. " × " .. settings.board_size,
        20,
        false,
        C.muted,
        2,
        200
    )
    if #ui.size_buttons > 0 then
        local first = ui.size_buttons[1]
        local last = ui.size_buttons[#ui.size_buttons]
        gfx.rrect(
            first.x - 5,
            first.y - 5,
            last.x + last.w + 5 - (first.x - 5),
            first.h + 10,
            16,
            C.panel_alt
        )
        for _, button in ipairs(ui.size_buttons) do
            draw_segment_button(
                button,
                button.size .. " × " .. button.size,
                button.size == settings.board_size,
                26
            )
        end
    end
    gfx.text(
        ui.board_card.x + 24,
        ui.board_card.y + 160,
        size_description(settings.board_size),
        20,
        false,
        C.muted,
        0,
        ui.board_card.w - 48
    )

    draw_card(ui.game_card, 22, C.panel)
    local game_rows = {
        {
            box = ui.toggle_confirm,
            title = L("新局确认", "New game confirmation"),
            helper = L("有进度时先确认再重开", "Ask before replacing a game in progress"),
            enabled = settings.confirm_new,
        },
        {
            box = ui.toggle_autosave,
            title = L("自动保存", "Auto-save"),
            helper = L("退出后仍可继续上一局", "Continue your last game after exit"),
            enabled = settings.autosave,
        },
        {
            box = ui.toggle_sound,
            title = L("应用提示音", "App sounds"),
            helper = L("仅控制胜负提示音", "Win/lose beeps only"),
            enabled = settings.sound,
        },
    }
    for index, row in ipairs(game_rows) do
        draw_setting_row(row.box, row.title, row.helper, row.enabled)
        if index < #game_rows then
            gfx.line(
                ui.game_card.x + 22,
                row.box.y + row.box.h,
                ui.game_card.x + ui.game_card.w - 22,
                row.box.y + row.box.h,
                1,
                C.rule
            )
        end
    end

    draw_card(ui.refresh_card, 22, C.panel_alt)
    gfx.text(
        ui.refresh_card.x + 24,
        ui.refresh_card.y + 20,
        L("清残影 · 全刷", "FULL REFRESH"),
        30,
        true,
        C.ink,
        0,
        ui.refresh_card.w - 260
    )
    local badge = L(
        "每 " .. settings.full_refresh_steps .. " 步全刷",
        "Every " .. settings.full_refresh_steps .. " moves"
    )
    local badge_w = math.ceil(text_width(badge, 20, true)) + 32
    local badge_x = ui.refresh_card.x + ui.refresh_card.w - 24 - badge_w
    gfx.rrect(badge_x, ui.refresh_card.y + 18, badge_w, 40, 20, C.ink)
    gfx.text(
        badge_x + math.floor(badge_w * 0.5),
        ui.refresh_card.y + 18 + math.floor((40 - 20 * 1.16) / 2),
        badge,
        20,
        true,
        C.paper,
        1,
        badge_w - 12
    )
    gfx.text(
        ui.refresh_card.x + 24,
        ui.refresh_card.y + 70,
        L(
            "每 " .. settings.full_refresh_steps
                .. " 次有效移动 / 撤销自动全屏刷新一次",
            "Auto full refresh every " .. settings.full_refresh_steps
                .. " moves / undos"
        ),
        20,
        false,
        C.muted,
        0,
        ui.refresh_card.w - 48
    )
    if #ui.refresh_buttons > 0 then
        local first = ui.refresh_buttons[1]
        local last = ui.refresh_buttons[#ui.refresh_buttons]
        gfx.rrect(
            first.x - 5,
            first.y - 5,
            last.x + last.w + 5 - (first.x - 5),
            first.h + 10,
            16,
            214
        )
        for _, button in ipairs(ui.refresh_buttons) do
            draw_segment_button(
                button,
                L(button.value .. " 步", tostring(button.value)),
                button.value == settings.full_refresh_steps,
                24
            )
        end
    end
    local status = L(
        "当前累计 " .. moves_since_full .. " / "
            .. settings.full_refresh_steps .. " 步",
        "Current " .. moves_since_full .. " / "
            .. settings.full_refresh_steps
    )
    local status_y = ui.refresh_now.y + math.floor(
        (ui.refresh_now.h - 20 * 1.16) / 2
    )
    gfx.text(
        ui.refresh_card.x + 24,
        status_y,
        status,
        20,
        false,
        C.muted,
        0,
        math.max(80, ui.refresh_now.x - ui.refresh_card.x - 36)
    )
    draw_button(
        ui.refresh_now,
        L("立即全刷一次", "FULL REFRESH"),
        "primary",
        false,
        nil,
        22
    )

    if ui.tip_card then
        draw_card(ui.tip_card, 22, C.panel)
        gfx.text(
            ui.tip_card.x + 22,
            ui.tip_card.y + 18,
            L("说明", "NOTES"),
            24,
            true,
            C.ink,
            0,
            ui.tip_card.w - 44
        )
        local tips = {
            L(
                "切换尺寸会结束当前棋局；各尺寸记录分别保存。",
                "Changing size ends the current game; records stay per size."
            ),
            L(
                "清残影间隔只影响显示刷新，不影响进度。",
                "Full refresh only affects display, not progress."
            ),
            L(
                "手动全刷与自动全刷都会重置累计步数。",
                "Manual and automatic full refreshes reset the counter."
            ),
        }
        for index, line in ipairs(tips) do
            gfx.text(
                ui.tip_card.x + 22,
                ui.tip_card.y + 54 + (index - 1) * 30,
                line,
                18,
                false,
                C.muted,
                0,
                ui.tip_card.w - 44
            )
        end
    end

    if ui.settings_note then
        gfx.text(
            ui.settings_note.x + math.floor(ui.settings_note.w * 0.5),
            ui.settings_note.y,
            L(
                "设置独立保存 · 新局与通关不会重置",
                "Settings are kept across new games and wins"
            ),
            18,
            false,
            C.muted,
            1,
            ui.settings_note.w
        )
    end
end

local function aggregate_records()
    local best = 0
    local tile = 0
    local games = 0
    local wins = 0
    for _, size in ipairs(SIZES) do
        local rec = ensure_record(size)
        if rec.best > best then
            best = rec.best
        end
        if rec.tile > tile then
            tile = rec.tile
        end
        games = games + rec.games
        wins = wins + rec.wins
    end
    return best, tile, games, wins
end

local function draw_record_card_portrait(box, size)
    local rec = ensure_record(size)
    draw_card(box, 24, C.panel)
    gfx.text(
        box.x + 26,
        box.y + 16,
        size .. " × " .. size,
        48,
        true,
        C.ink,
        0,
        box.w - 177
    )
    local tag_w = 109
    local tag = {
        x = box.x + box.w - 26 - tag_w,
        y = box.y + 24,
        w = tag_w,
        h = 38,
    }
    gfx.rrect(tag.x, tag.y, tag.w, tag.h, 19, C.panel_alt)
    gfx.text(
        tag.x + math.floor(tag.w * 0.5),
        tag.y + math.floor((tag.h - 20 * 1.16) / 2),
        size_tag(size),
        20,
        true,
        C.ink,
        1,
        tag.w - 10
    )
    gfx.text(
        box.x + 26,
        box.y + 80,
        size_description(size),
        22,
        false,
        C.muted,
        0,
        box.w - 52
    )
    local column_w = math.floor((box.w - 52) / 4)
    local values = {
        {label = L("最高分", "BEST"), value = rec.best},
        {label = L("最大方块", "TILE"), value = rec.tile > 0 and rec.tile or "—"},
        {label = L("总局数", "GAMES"), value = rec.games},
        {label = L("达成 2048", "WINS"), value = rec.wins},
    }
    for index, item in ipairs(values) do
        local center_x = box.x + 26 + column_w * index - math.floor(column_w / 2)
        gfx.text(
            center_x,
            box.y + 137,
            item.label,
            18,
            true,
            C.muted,
            1,
            column_w - 10
        )
        gfx.text(
            center_x,
            box.y + 165,
            tostring(item.value),
            31,
            true,
            C.ink,
            1,
            column_w - 10
        )
    end
end

local function draw_record_card_landscape(box, size)
    local rec = ensure_record(size)
    draw_card(box, 24, C.panel)
    gfx.text(
        box.x + 26,
        box.y + 22,
        size .. " × " .. size,
        56,
        true,
        C.ink,
        0,
        box.w - 177
    )
    local tag_w = 111
    local tag = {
        x = box.x + box.w - 26 - tag_w,
        y = box.y + 34,
        w = tag_w,
        h = 38,
    }
    gfx.rrect(tag.x, tag.y, tag.w, tag.h, 19, C.panel_alt)
    gfx.text(
        tag.x + math.floor(tag.w * 0.5),
        tag.y + math.floor((tag.h - 20 * 1.16) / 2),
        size_tag(size),
        20,
        true,
        C.ink,
        1,
        tag.w - 10
    )
    gfx.text(
        box.x + 26,
        box.y + 102,
        size_description(size),
        22,
        false,
        C.muted,
        0,
        box.w - 52
    )
    local rows = {
        {label = L("最高分", "Best score"), value = rec.best},
        {label = L("最大方块", "Largest tile"), value = rec.tile > 0 and rec.tile or "—"},
        {label = L("总局数", "Games"), value = rec.games},
        {label = L("达成 2048", "2048 reached"), value = rec.wins},
    }
    for index, item in ipairs(rows) do
        local row_y = box.y + 160 + (index - 1) * 62
        gfx.text(
            box.x + 26,
            row_y,
            item.label,
            22,
            false,
            C.muted,
            0,
            box.w - 152
        )
        gfx.text(
            box.x + box.w - 26,
            row_y - 3,
            tostring(item.value),
            32,
            true,
            C.ink,
            2,
            127
        )
    end
end

local function draw_records()
    local landscape = W > H
    draw_icon_button(ui.back, "back", "back")
    gfx.text(
        ui.title_x,
        ui.title_y,
        L("最高记录", "BEST RECORDS"),
        landscape and 40 or 43,
        true,
        C.ink,
        0,
        W - ui.title_x - 38
    )
    gfx.text(
        ui.title_x,
        ui.subtitle_y,
        L("每个棋盘尺寸独立统计", "Saved separately for each board size"),
        18,
        false,
        C.muted,
        0,
        W - ui.title_x - 38
    )

    local best, tile, games, wins = aggregate_records()
    if not landscape then
        draw_metric_strip(ui.summary, {
            {label = L("累计最高分", "ALL-TIME BEST"), value = best},
            {label = L("最大方块", "LARGEST TILE"), value = tile > 0 and tile or "—"},
        }, 34)
        for _, card in ipairs(ui.record_cards) do
            draw_record_card_portrait(card, card.size)
        end
        if ui.records_note then
            gfx.text(
                ui.records_note.x + math.floor(ui.records_note.w * 0.5),
                ui.records_note.y,
                L("切换尺寸后记录会分别保留", "Records are kept separately per size"),
                18,
                false,
                C.muted,
                1,
                ui.records_note.w
            )
        end
    else
        for _, card in ipairs(ui.record_cards) do
            draw_record_card_landscape(card, card.size)
        end
        draw_metric_strip(ui.summary, {
            {label = L("累计最高分", "ALL-TIME BEST"), value = best},
            {label = L("最大方块", "LARGEST TILE"), value = tile > 0 and tile or "—"},
            {label = L("总局数", "TOTAL GAMES"), value = games},
            {label = L("达成 2048", "2048 REACHED"), value = wins},
        }, 28)
    end
end

local function help_steps()
    return {
        {
            title = L("滑动棋盘", "Swipe the board"),
            lines = {
                L("在棋盘上向上下左右滑动，", "Swipe up, down, left or right."),
                L("所有方块会一起移动。", "Every tile slides in that direction."),
            },
        },
        {
            title = L("合并相同数字", "Merge matching tiles"),
            lines = {
                L("两个相同数字相撞会合并，", "Two equal tiles merge into their sum."),
                L("每个方块每回合只合并一次。", "Each tile merges only once per move."),
            },
        },
        {
            title = L("等待新方块", "A new tile appears"),
            lines = {
                L("每次有效移动后，", "After every valid move,"),
                L("空白格会随机出现 2 或 4。", "a new 2 or 4 appears in an empty cell."),
            },
        },
        {
            title = L("挑战 2048", "Reach 2048"),
            lines = {
                L("合出 2048 即达成目标，也可继续冲分。", "Create 2048 to win, then keep going."),
                L("棋盘无处可动时本局结束。", "The game ends when no moves remain."),
            },
        },
    }
end

local function draw_help_card(box, index, step)
    draw_card(box, 22, C.panel)
    local badge_x = box.x + 46
    local badge_y = box.y + 46
    gfx.circle(badge_x, badge_y, 22, C.ink)
    gfx.text(
        badge_x,
        badge_y - math.floor(24 * 1.16 * 0.5),
        tostring(index),
        24,
        true,
        C.paper,
        1,
        41
    )
    gfx.text(
        box.x + 84,
        box.y + 22,
        step.title,
        30,
        true,
        C.ink,
        0,
        box.w - 110
    )
    for line_index, line in ipairs(step.lines) do
        gfx.text(
            box.x + 84,
            box.y + 70 + (line_index - 1) * 34,
            line,
            22,
            false,
            C.ink,
            0,
            box.w - 110
        )
    end
end

local function draw_help()
    local landscape = W > H
    draw_icon_button(ui.back, "back", "back")
    gfx.text(
        ui.title_x,
        ui.title_y,
        L("玩法说明", "HOW TO PLAY"),
        landscape and 40 or 43,
        true,
        C.ink,
        0,
        W - ui.title_x - 38
    )
    gfx.text(
        ui.title_x,
        ui.subtitle_y,
        L("滑动、合并、创造 2048", "Swipe, merge and reach 2048"),
        18,
        false,
        C.muted,
        0,
        W - ui.title_x - 38
    )

    local steps = help_steps()
    for index, card in ipairs(ui.step_cards) do
        draw_help_card(card, index, steps[index])
    end

    draw_card(ui.tip, 22, C.panel)
    gfx.rrect(
        ui.tip.x + 20,
        ui.tip.y + 22,
        6,
        ui.tip.h - 44,
        3,
        C.ink
    )
    gfx.text(
        ui.tip.x + 43,
        ui.tip.y + 16,
        L("小贴士", "TIP"),
        26,
        true,
        C.ink,
        0,
        ui.tip.w - 66
    )
    if not landscape then
        gfx.text(
            ui.tip.x + 43,
            ui.tip.y + 56,
            L("把大数字留在角落，保持行列有序。", "Keep large tiles in a corner and rows ordered."),
            22,
            false,
            C.muted,
            0,
            ui.tip.w - 66
        )
        gfx.text(
            ui.tip.x + 43,
            ui.tip.y + 92,
            L("每局最多可撤销 20 步。", "You can undo up to 20 moves per game."),
            22,
            false,
            C.muted,
            0,
            ui.tip.w - 66
        )
    else
        gfx.text(
            ui.tip.x + 43,
            ui.tip.y + 52,
            L(
                "把大数字留在角落，保持行列有序；每局最多可撤销 20 步。",
                "Keep large tiles in a corner and rows ordered; undo up to 20 moves per game."
            ),
            21,
            false,
            C.muted,
            0,
            ui.tip.w - 66
        )
    end
end

local function draw_modal()
    local item = ui.modal
    if not item then
        return
    end
    gfx.rrect(item.x + 8, item.y + 8, item.w, item.h, 28, 198)
    gfx.rrect(item.x, item.y, item.w, item.h, 28, C.paper)

    local title
    local lines
    if modal and modal.kind == "resize" then
        local target = modal.size or settings.board_size
        title = L("切换为 " .. target .. " × " .. target .. "？", "Switch to " .. target .. " × " .. target .. "?")
        if settings_back == "game" then
            lines = {
                L("当前棋局会结束并开始新局。", "The current game will end and a new one will start."),
                L("各尺寸记录会分别保留。", "Records are kept separately for every size."),
            }
        else
            lines = {
                L("当前棋局会结束，不会自动开始新局。", "Current game ends; no auto-start."),
                L("返回首页后可开始新一局，记录分别保留。", "Records stay per size."),
            }
        end
    else
        title = L("开始新局？", "Start a new game?")
        lines = {
            L("当前进度将被替换。", "The current progress will be replaced."),
            L("最高分和记录会保留。", "Best scores and records will be kept."),
        }
    end

    gfx.text(
        item.x + math.floor(item.w * 0.5),
        item.y + 40,
        title,
        37,
        true,
        C.ink,
        1,
        item.w - 46
    )
    for index, line in ipairs(lines) do
        gfx.text(
            item.x + math.floor(item.w * 0.5),
            item.y + 108 + (index - 1) * 36,
            line,
            23,
            false,
            C.muted,
            1,
            item.w - 46
        )
    end
    draw_button(item.cancel, L("取消", "CANCEL"), "secondary", false, nil, 27)
    draw_button(item.confirm, L("确定", "CONFIRM"), "primary", false, nil, 28)
end

local function draw_all()
    layout()
    gfx.clear(G.PAPER)
    if screen == "home" then
        draw_home()
    elseif screen == "game" then
        draw_game()
    elseif screen == "settings" then
        draw_settings()
    elseif screen == "records" then
        draw_records()
    elseif screen == "help" then
        draw_help()
    end
    if modal_active() then
        draw_modal()
    end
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
    if not sys.keys then
        return
    end
    if modal_active() then
        set_soft_keys(L("取消", "Cancel"), L("确定", "OK"))
    elseif screen == "home" then
        local primary_label = game_active
            and L("继续", "Continue")
            or L("开始", "Start")
        set_soft_keys(L("退出", "Exit"), primary_label)
    elseif screen == "game" then
        local primary_label
        if over then
            primary_label = L("新局", "New")
        elseif won and not won_ack then
            primary_label = L("继续", "Continue")
        else
            primary_label = L("撤销", "Undo")
        end
        set_soft_keys(L("返回", "Back"), primary_label)
    else
        set_soft_keys(L("返回", "Back"), L("菜单", "Menu"))
    end
end

local function after_draw()
    update_keys()
end

local function redraw_page()
    draw_all()
    after_draw()
    gfx.flush("page")
end

local function redraw_full()
    draw_all()
    after_draw()
    gfx.flush("full")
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
    local clipped = clip_rect(rect)
    if clipped then
        gfx.flush("fast", clipped.x, clipped.y, clipped.w, clipped.h)
    end
end

local function flush_page(rect)
    local clipped = clip_rect(rect)
    if clipped then
        gfx.flush("page", clipped.x, clipped.y, clipped.w, clipped.h)
    end
end

local function grid_change_rect(before, after_grid)
    local min_row
    local max_row
    local min_col
    local max_col
    for row = 0, N - 1 do
        for col = 0, N - 1 do
            local index = row * N + col + 1
            if (before[index] or 0) ~= (after_grid[index] or 0) then
                if not min_row or row < min_row then
                    min_row = row
                end
                if not max_row or row > max_row then
                    max_row = row
                end
                if not min_col or col < min_col then
                    min_col = col
                end
                if not max_col or col > max_col then
                    max_col = col
                end
            end
        end
    end
    if not min_row then
        return nil
    end
    local rows = max_row - min_row + 1
    local cols = max_col - min_col + 1
    return {
        x = board_x + tile_gap + min_col * (cell + tile_gap) - tile_gap,
        y = board_y + tile_gap + min_row * (cell + tile_gap) - tile_gap,
        w = cols * cell + (cols - 1) * tile_gap + tile_gap * 2,
        h = rows * cell + (rows - 1) * tile_gap + tile_gap * 2,
    }
end

local function open_modal(kind, data)
    modal = {kind = kind, size = data and data.size or nil}
    press_id = nil
    swipe_from = nil
    sync_timer()
    redraw_page()
end

local function close_modal()
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    redraw_page()
end

local function leave_app()
    stop_timer()
    save_state(
        save_dirty
            or (settings.autosave and game_active and screen == "game")
    )
    if sys.beep_stop then
        pcall(sys.beep_stop)
    end
    if sys.exit then
        exit_saved = true
        sys.exit()
    end
end

local function go_home()
    local leaving_game = screen == "game"
    if leaving_game then
        stop_timer()
    end
    screen = "home"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state(leaving_game or save_dirty)
    redraw_page()
end

local function go_back()
    local target
    if screen == "settings" then
        target = settings_back
    else
        target = sub_back
    end
    screen = target or "home"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state(false)
    redraw_page()
end

local function open_settings(from_screen)
    local leaving_game = screen == "game"
    if leaving_game then
        stop_timer()
    end
    settings_back = from_screen or "home"
    screen = "settings"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state(leaving_game or save_dirty)
    redraw_page()
end

local function open_subpage(name, from_screen)
    local leaving_game = screen == "game"
    if leaving_game then
        stop_timer()
    end
    sub_back = from_screen or "home"
    screen = name
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state(leaving_game or save_dirty)
    redraw_page()
end

local function continue_game()
    screen = "game"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state(false)
    moves_since_full = 0
    redraw_full()
end

local function start_new_game(size_override)
    reset_game(size_override)
    screen = "game"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    mark_dirty()
    save_state(true)
    redraw_full()
end

local function select_board_size(size_override)
    reset_game(size_override)
    game_active = false
    mark_dirty()
    save_state(true)
    redraw_page()
end

local function request_new_game()
    if has_progress() and settings.confirm_new then
        open_modal("new_game")
    else
        start_new_game(nil)
    end
end

local function request_size_change(size)
    if size == settings.board_size then
        return
    end
    if has_progress() and settings.confirm_new then
        open_modal("resize", {size = size})
    elseif settings_back == "game" then
        start_new_game(size)
    else
        select_board_size(size)
    end
end

local function toggle_setting(key)
    settings[key] = not settings[key]
    if key == "sound" and not settings.sound and sys.beep_stop then
        pcall(sys.beep_stop)
    end
    mark_dirty()
    save_state(true)
    redraw_page()
end

local function acknowledge_win()
    if not (won and not won_ack) or not game_active then
        return
    end
    local had_overlay = overlay_active()
    won_ack = true
    sync_timer()
    mark_dirty()
    save_state(true)
    draw_all()
    after_draw()
    if had_overlay then
        flush_page(ui.board_region)
    end
    flush_fast(ui.stats_region)
    flush_fast(expand_rect(ui.undo, 2))
    flush_fast(expand_rect(ui.new, 2))
end

local function perform_move(dir)
    if not can_swipe_gameplay() then
        return
    end
    local before = clone_grid(grid)
    local previous_undo_empty = #undo_stack == 0
    local moved = move(dir)
    if not moved then
        return
    end
    local after_grid = clone_grid(grid)
    draw_all()
    after_draw()
    if moves_since_full >= settings.full_refresh_steps then
        moves_since_full = 0
        gfx.flush("full")
        return
    end

    local now_overlay = overlay_active()
    if now_overlay then
        flush_page(ui.board_region)
    else
        local changed = grid_change_rect(before, after_grid)
        if changed then
            flush_fast(changed)
        end
    end
    flush_fast(ui.stats_region)
    if now_overlay then
        flush_fast(expand_rect(ui.undo, 2))
        flush_fast(expand_rect(ui.new, 2))
    elseif previous_undo_empty and #undo_stack > 0 then
        flush_fast(expand_rect(ui.undo, 2))
    end
end

local function perform_undo()
    if not game_active or #undo_stack == 0 or modal_active() then
        return
    end
    if won and not won_ack then
        return
    end
    local before = clone_grid(grid)
    local had_overlay = overlay_active()
    if not undo_move() then
        return
    end
    local after_grid = clone_grid(grid)
    draw_all()
    after_draw()
    if moves_since_full >= settings.full_refresh_steps then
        moves_since_full = 0
        gfx.flush("full")
        return
    end
    if had_overlay then
        flush_page(ui.board_region)
    else
        local changed = grid_change_rect(before, after_grid)
        if changed then
            flush_fast(changed)
        end
    end
    flush_fast(ui.stats_region)
    flush_fast(expand_rect(ui.undo, 2))
    if had_overlay then
        flush_fast(expand_rect(ui.new, 2))
    end
end

local function activate(id)
    if modal_active() then
        if id == "confirm_cancel" then
            close_modal()
        elseif id == "confirm_ok" then
            local action = modal
            modal = nil
            press_id = nil
            swipe_from = nil
            if action.kind == "resize" then
                if settings_back == "game" then
                    start_new_game(action.size)
                else
                    select_board_size(action.size)
                end
            else
                start_new_game(nil)
            end
        end
        return
    end

    if id == "back" then
        go_back()
    elseif id == "home" then
        go_home()
    elseif id == "settings" then
        open_settings(screen == "game" and "game" or "home")
    elseif id == "records" then
        open_subpage("records", "home")
    elseif id == "help" then
        open_subpage("help", "home")
    elseif id == "primary" and screen == "home" then
        if game_active then
            continue_game()
        else
            start_new_game(nil)
        end
    elseif id == "new" then
        if not overlay_active() or screen == "home" then
            request_new_game()
        end
    elseif id == "undo" then
        if screen == "game" and not overlay_active() then
            perform_undo()
        end
    elseif id == "overlay_primary" then
        if over then
            start_new_game(nil)
        else
            acknowledge_win()
        end
    elseif id == "overlay_secondary" then
        if over and #undo_stack > 0 then
            perform_undo()
        else
            go_home()
        end
    elseif id == "size_3" then
        request_size_change(3)
    elseif id == "size_4" then
        request_size_change(4)
    elseif id == "size_5" then
        request_size_change(5)
    elseif id == "toggle_confirm" then
        toggle_setting("confirm_new")
    elseif id == "toggle_autosave" then
        toggle_setting("autosave")
    elseif id == "toggle_sound" then
        toggle_setting("sound")
    elseif id == "refresh_now" then
        moves_since_full = 0
        redraw_full()
    elseif type(id) == "string" and id:sub(1, 8) == "refresh_" then
        local value = valid_refresh_steps(tonumber(id:sub(9)))
        if value then
            settings.full_refresh_steps = value
            mark_dirty()
            save_state(true)
            redraw_page()
        end
    end
end

local function gesture_fallback(dir)
    if not can_swipe_gameplay() then
        return
    end
    local now_ms = current_ms()
    if now_ms > 0 then
        if now_ms - last_raw_ms < 120 or now_ms - last_fallback_ms < 120 then
            return
        end
        last_fallback_ms = now_ms
    end
    perform_move(dir)
end

function on_init()
    local seed = current_ms()
    if seed == 0 then
        seed = 1
    end
    math.randomseed(seed % 2147483647)
    load_state()
    save_dirty = false
    save_dirty_at = nil
    save_dirty_count = 0
    exit_saved = false
    screen = "home"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    layout()
    update_keys()
end

function on_draw()
    draw_all()
    update_keys()
end

function on_exit()
    stop_timer()
    if not exit_saved then
        save_state(
            save_dirty
                or (settings.autosave and game_active and screen == "game")
        )
    elseif save_dirty then
        save_state(true)
    end
    if sys.beep_stop then
        pcall(sys.beep_stop)
    end
end

function on_wake()
    draw_all()
    after_draw()
    moves_since_full = 0
    gfx.flush("full")
end

function on_timer()
    if screen ~= "game" or not timer_running then
        return
    end
    draw_all()
    after_draw()
    flush_fast(expand_rect(ui.time, 2))
    maybe_save()
end

function on_key(key)
    layout()
    local left_key = left_soft_key()
    local right_key = right_soft_key()
    if modal_active() then
        if key == left_key then
            close_modal()
        elseif key == right_key then
            activate("confirm_ok")
        end
    elseif screen == "home" then
        if key == left_key then
            leave_app()
        elseif key == right_key then
            activate("primary")
        end
    elseif screen == "game" then
        if key == left_key then
            go_home()
        elseif key == right_key then
            if overlay_active() then
                activate("overlay_primary")
            else
                perform_undo()
            end
        end
    else
        if key == left_key then
            go_back()
        elseif key == right_key then
            go_home()
        end
    end
end

function on_touch(ev, x, y)
    layout()
    if ev == "down" then
        press_id = hit_at(x, y)
        swipe_from = nil
        if not press_id and can_swipe_gameplay() then
            swipe_from = {x = x, y = y}
        end
    elseif ev == "up" then
        local pressed = press_id
        press_id = nil
        local released_on = hit_at(x, y)
        if pressed then
            swipe_from = nil
            if released_on == pressed then
                activate(pressed)
            end
            return
        end
        local start = swipe_from
        swipe_from = nil
        if not start or not can_swipe_gameplay() then
            return
        end
        local dx = x - start.x
        local dy = y - start.y
        local adx = math.abs(dx)
        local ady = math.abs(dy)
        local threshold = math.max(28, cell * 0.22)
        if adx < threshold and ady < threshold then
            return
        end
        local now_ms = current_ms()
        if now_ms > 0
            and (now_ms - last_fallback_ms < 120 or now_ms - last_raw_ms < 120) then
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
