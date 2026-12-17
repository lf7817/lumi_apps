local G = gfx.G
local SIZES = {3, 4, 5}
local SAVE_FILE = "save.json"
local MAX_UNDO = 20
local TIMER_INTERVAL_MS = 10000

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
    show_hint = true,
    autosave = true,
    sound = true,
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
    settings.show_hint = true
    settings.autosave = true
    settings.sound = true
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

local function save_state()
    local data = {
        settings = {
            board_size = settings.board_size,
            confirm_new = settings.confirm_new,
            show_hint = settings.show_hint,
            autosave = settings.autosave,
            sound = settings.sound,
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
    local ok, raw = pcall(json.encode, data)
    if ok and raw then
        pcall(fs.write, SAVE_FILE, raw)
    end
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
        settings.show_hint = obj.settings.show_hint ~= false
        settings.autosave = obj.settings.autosave ~= false
        settings.sound = obj.settings.sound ~= false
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
    save_state()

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
    save_state()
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
        local margin = 36
        local content_w = W - margin * 2
        ui.hero = {x = math.floor((W - 228) / 2), y = 184, tile = 108, gap = 12, total = 228}
        ui.summary = {x = margin, y = 436, w = content_w, h = 64}
        ui.primary = {x = margin, y = 524, w = content_w, h = 74}
        add_hit("primary", ui.primary.x, ui.primary.y, ui.primary.w, ui.primary.h)

        local cards_y = 614
        if game_active then
            ui.context_y = 604
            ui.new = {x = margin, y = 628, w = content_w, h = 50}
            add_hit("new", ui.new.x, ui.new.y, ui.new.w, ui.new.h)
            cards_y = 694
        end

        local gap = 12
        local card_w = math.floor((content_w - gap * 2) / 3)
        local card_h = 76
        ui.records = {x = margin, y = cards_y, w = card_w, h = card_h}
        ui.help = {x = margin + card_w + gap, y = cards_y, w = card_w, h = card_h}
        ui.settings = {x = margin + (card_w + gap) * 2, y = cards_y, w = card_w, h = card_h}
        add_hit("records", ui.records.x, ui.records.y, ui.records.w, ui.records.h)
        add_hit("help", ui.help.x, ui.help.y, ui.help.w, ui.help.h)
        add_hit("settings", ui.settings.x, ui.settings.y, ui.settings.w, ui.settings.h)
        return
    end

    local right_x = math.floor(W * 0.52)
    local right_w = W - 40 - 24 - right_x
    ui.hero = {x = 74, y = 210, tile = 112, gap = 14, total = 238}
    ui.summary = {x = right_x, y = 28, w = right_w, h = 64}
    ui.primary = {x = right_x, y = 108, w = right_w, h = 72}
    add_hit("primary", ui.primary.x, ui.primary.y, ui.primary.w, ui.primary.h)

    local list_y = 196
    local list_h = 54
    local list_gap = 10
    if game_active then
        ui.context_y = 188
        ui.new = {x = right_x, y = 212, w = right_w, h = 50}
        add_hit("new", ui.new.x, ui.new.y, ui.new.w, ui.new.h)
        list_y = 276
        list_h = 52
        list_gap = 8
    end

    ui.records = {x = right_x, y = list_y, w = right_w, h = list_h}
    ui.help = {x = right_x, y = list_y + list_h + list_gap, w = right_w, h = list_h}
    ui.settings = {x = right_x, y = list_y + (list_h + list_gap) * 2, w = right_w, h = list_h}
    add_hit("records", ui.records.x, ui.records.y, ui.records.w, ui.records.h)
    add_hit("help", ui.help.x, ui.help.y, ui.help.w, ui.help.h)
    add_hit("settings", ui.settings.x, ui.settings.y, ui.settings.w, ui.settings.h)
end

local function layout_game_overlay()
    local overlay_w = math.min(board_size - 52, 396)
    if overlay_w < 260 then
        overlay_w = board_size - 24
    end
    local overlay_h = 268
    if overlay_h > board_size - 24 then
        overlay_h = board_size - 24
    end
    local ox = board_x + math.floor((board_size - overlay_w) / 2)
    local oy = board_y + math.floor((board_size - overlay_h) / 2)
    local button_x = ox + 22
    local button_w = overlay_w - 44
    local primary = {
        x = button_x,
        y = oy + overlay_h - 150,
        w = button_w,
        h = 56,
    }
    local secondary = {
        x = button_x,
        y = oy + overlay_h - 82,
        w = button_w,
        h = 50,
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
        local gap = math.max(6, math.floor(limit * 0.018))
        local next_cell = math.floor((limit - gap * (N + 1)) / N)
        board_size = next_cell * N + gap * (N + 1)
        cell = next_cell
        tile_gap = gap
    end

    if not landscape then
        local margin = 18
        ui.home = {x = margin, y = 14, w = 56, h = 56}
        ui.settings = {x = W - margin - 56, y = 14, w = 56, h = 56}
        ui.title_x = 88
        ui.title_y = 8
        ui.subtitle_y = 46

        local gap = 8
        local stat_w = math.floor((W - margin * 2 - gap * 2) / 3)
        local stats_y = 84
        local stats_h = 78
        ui.score = {x = margin, y = stats_y, w = stat_w, h = stats_h}
        ui.best = {x = margin + stat_w + gap, y = stats_y, w = stat_w, h = stats_h}
        ui.time = {x = margin + (stat_w + gap) * 2, y = stats_y, w = stat_w, h = stats_h}
        ui.stats_region = {
            x = margin - 4,
            y = stats_y - 6,
            w = W - (margin - 4) * 2,
            h = stats_h + 12,
        }

        compute_board(math.min(W - margin * 2, 504))
        board_x = math.floor((W - board_size) / 2)
        board_y = 176
        ui.board_region = {
            x = math.max(0, board_x - 4),
            y = board_y - 4,
            w = board_size + 8,
            h = board_size + 8,
        }

        local action_y = board_y + board_size + 20
        local action_h = 72
        local action_gap = 12
        local action_w = math.floor((W - margin * 2 - action_gap) / 2)
        ui.undo = {x = margin, y = action_y, w = action_w, h = action_h}
        ui.new = {x = margin + action_w + action_gap, y = action_y, w = action_w, h = action_h}
        ui.hint = {x = margin, y = action_y + action_h + 18, w = W - margin * 2, h = 52}
    else
        local right_safe = 40
        local width_cap = math.max(260, W - 420)
        compute_board(math.min(H - 24, 500, width_cap))
        board_x = W - right_safe - 12 - board_size
        board_y = math.floor((H - board_size) / 2)
        ui.board_region = {
            x = math.max(0, board_x - 4),
            y = math.max(0, board_y - 4),
            w = board_size + 8,
            h = board_size + 8,
        }

        local panel_x = 20
        local panel_w = board_x - panel_x - 24
        ui.home = {x = panel_x, y = 14, w = 56, h = 56}
        ui.settings = {x = panel_x + panel_w - 56, y = 14, w = 56, h = 56}
        ui.title_x = 88
        ui.title_y = 8
        ui.subtitle_y = 46

        local gap = 10
        local stat_w = math.floor((panel_w - gap) / 2)
        ui.score = {x = panel_x, y = 82, w = stat_w, h = 74}
        ui.best = {x = panel_x + stat_w + gap, y = 82, w = stat_w, h = 74}
        ui.time = {x = panel_x, y = 166, w = panel_w, h = 68}
        ui.stats_region = {x = panel_x - 6, y = 76, w = panel_w + 12, h = 164}
        ui.hint = {x = panel_x, y = 250, w = panel_w, h = 100}

        local action_y = H - 20 - 64
        local action_w = math.floor((panel_w - gap) / 2)
        ui.undo = {x = panel_x, y = action_y, w = action_w, h = 64}
        ui.new = {x = panel_x + action_w + gap, y = action_y, w = action_w, h = 64}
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
    if not landscape then
        local margin = 18
        local content_w = W - margin * 2
        ui.back = {x = margin, y = 14, w = 56, h = 56}
        ui.title_x = 88
        ui.title_y = 10
        ui.subtitle_y = 48

        ui.board_card = {x = margin, y = 88, w = content_w, h = 178}
        local inner_x = margin + 16
        local inner_w = content_w - 32
        local gap = 8
        local button_w = math.floor((inner_w - gap * 2) / 3)
        local button_y = 144
        local button_h = 58
        ui.size_buttons = {}
        for index, size in ipairs(SIZES) do
            ui.size_buttons[index] = {
                size = size,
                x = inner_x + (button_w + gap) * (index - 1),
                y = button_y,
                w = button_w,
                h = button_h,
            }
        end

        ui.game_card = {x = margin, y = 284, w = content_w, h = 232}
        local row_y = 290
        local row_h = 72
        ui.toggle_confirm = {x = margin, y = row_y, w = content_w, h = row_h}
        ui.toggle_hint = {x = margin, y = row_y + row_h, w = content_w, h = row_h}
        ui.toggle_autosave = {x = margin, y = row_y + row_h * 2, w = content_w, h = row_h}

        ui.sound_card = {x = margin, y = 534, w = content_w, h = 108}
        ui.toggle_sound = {x = margin, y = 534, w = content_w, h = 108}
        ui.info_card = {x = margin, y = 660, w = content_w, h = 94}
    else
        local content_x = 24
        local content_w = W - 40 - content_x * 2
        local gap = 16
        local col_w = math.floor((content_w - gap) / 2)
        local left_x = content_x
        local right_x = content_x + col_w + gap

        ui.back = {x = content_x, y = 14, w = 56, h = 56}
        ui.title_x = content_x + 70
        ui.title_y = 10
        ui.subtitle_y = 48

        ui.board_card = {x = left_x, y = 88, w = col_w, h = 176}
        local inner_x = left_x + 16
        local inner_w = col_w - 32
        local button_gap = 8
        local button_w = math.floor((inner_w - button_gap * 2) / 3)
        local button_y = 144
        local button_h = 56
        ui.size_buttons = {}
        for index, size in ipairs(SIZES) do
            ui.size_buttons[index] = {
                size = size,
                x = inner_x + (button_w + button_gap) * (index - 1),
                y = button_y,
                w = button_w,
                h = button_h,
            }
        end

        ui.game_card = {x = right_x, y = 88, w = col_w, h = 232}
        local row_y = 94
        local row_h = 72
        ui.toggle_confirm = {x = right_x, y = row_y, w = col_w, h = row_h}
        ui.toggle_hint = {x = right_x, y = row_y + row_h, w = col_w, h = row_h}
        ui.toggle_autosave = {x = right_x, y = row_y + row_h * 2, w = col_w, h = row_h}

        ui.sound_card = {x = left_x, y = 282, w = col_w, h = 106}
        ui.toggle_sound = {x = left_x, y = 282, w = col_w, h = 106}
        ui.info_card = {x = left_x, y = 406, w = col_w, h = 108}
        ui.tips_card = {x = right_x, y = 338, w = col_w, h = 176}
    end

    add_hit("back", ui.back.x, ui.back.y, ui.back.w, ui.back.h)
    for _, button in ipairs(ui.size_buttons) do
        add_hit("size_" .. tostring(button.size), button.x, button.y, button.w, button.h)
    end
    add_hit("toggle_confirm", ui.toggle_confirm.x, ui.toggle_confirm.y, ui.toggle_confirm.w, ui.toggle_confirm.h)
    add_hit("toggle_hint", ui.toggle_hint.x, ui.toggle_hint.y, ui.toggle_hint.w, ui.toggle_hint.h)
    add_hit("toggle_autosave", ui.toggle_autosave.x, ui.toggle_autosave.y, ui.toggle_autosave.w, ui.toggle_autosave.h)
    add_hit("toggle_sound", ui.toggle_sound.x, ui.toggle_sound.y, ui.toggle_sound.w, ui.toggle_sound.h)
end

local function layout_records(landscape)
    ui.record_cards = {}
    if not landscape then
        ui.back = {x = 18, y = 14, w = 56, h = 56}
        ui.title_x = 88
        ui.title_y = 10
        ui.subtitle_y = 48
        ui.summary = {x = 18, y = 88, w = W - 36, h = 92}
        local y = 198
        for index, size in ipairs(SIZES) do
            ui.record_cards[index] = {x = 18, y = y, w = W - 36, h = 166, size = size}
            y = y + 166 + 16
        end
    else
        ui.back = {x = 24, y = 14, w = 56, h = 56}
        ui.title_x = 94
        ui.title_y = 10
        ui.subtitle_y = 48
        local content_x = 24
        local content_w = W - 40 - content_x * 2
        local gap = 16
        local card_w = math.floor((content_w - gap * 2) / 3)
        for index, size in ipairs(SIZES) do
            ui.record_cards[index] = {
                x = content_x + (card_w + gap) * (index - 1),
                y = 88,
                w = card_w,
                h = 338,
                size = size,
            }
        end
        ui.summary = {x = content_x, y = 444, w = content_w, h = 70}
    end
    add_hit("back", ui.back.x, ui.back.y, ui.back.w, ui.back.h)
end

local function layout_help(landscape)
    ui.step_cards = {}
    if not landscape then
        ui.back = {x = 18, y = 14, w = 56, h = 56}
        ui.title_x = 88
        ui.title_y = 10
        ui.subtitle_y = 48
        local y = 88
        for index = 1, 4 do
            ui.step_cards[index] = {x = 18, y = y, w = W - 36, h = 130}
            y = y + 130 + 12
        end
        ui.tip = {x = 18, y = 658, w = W - 36, h = 116}
    else
        ui.back = {x = 24, y = 14, w = 56, h = 56}
        ui.title_x = 94
        ui.title_y = 10
        ui.subtitle_y = 48
        local content_x = 24
        local content_w = W - 40 - content_x * 2
        local gap = 16
        local card_w = math.floor((content_w - gap) / 2)
        ui.step_cards[1] = {x = content_x, y = 88, w = card_w, h = 158}
        ui.step_cards[2] = {x = content_x + card_w + gap, y = 88, w = card_w, h = 158}
        ui.step_cards[3] = {x = content_x, y = 260, w = card_w, h = 158}
        ui.step_cards[4] = {x = content_x + card_w + gap, y = 260, w = card_w, h = 158}
        ui.tip = {x = content_x, y = 434, w = content_w, h = 80}
    end
    add_hit("back", ui.back.x, ui.back.y, ui.back.w, ui.back.h)
end

local function layout_modal(landscape)
    local modal_w = math.min(W - 56, landscape and 480 or 420)
    local modal_h = 252
    local mx = math.floor((W - modal_w) / 2)
    local my = math.floor((H - modal_h) / 2)
    local gap = 12
    local button_w = math.floor((modal_w - 44 - gap) / 2)
    local button_y = my + modal_h - 82
    ui.modal = {
        x = mx,
        y = my,
        w = modal_w,
        h = modal_h,
        cancel = {x = mx + 22, y = button_y, w = button_w, h = 56},
        confirm = {x = mx + 22 + button_w + gap, y = button_y, w = button_w, h = 56},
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

local function draw_card(box, radius, fill, border)
    fill = fill or G.SURFACE
    radius = radius or 20
    gfx.rrect(box.x, box.y, box.w, box.h, radius, fill)
    if border then
        gfx.ring(box.x, box.y, box.w, box.h, radius, 1.2, border)
    end
end

local function draw_glyph(kind, cx, cy, size, color)
    local half = size * 0.5
    local stroke = math.max(1.8, size * 0.085)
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
        local font_size = math.max(12, math.floor(size * 0.68))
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
    gfx.rrect(box.x, box.y, box.w, box.h, 18, G.SURFACE)
    gfx.ring(box.x, box.y, box.w, box.h, 18, 1.2, G.LINE)
    draw_glyph(glyph_kind or kind, box.x + box.w * 0.5, box.y + box.h * 0.5, 24, G.INK)
end

local function draw_button(box, label, style, disabled, glyph_kind, font_size)
    style = style or "secondary"
    local fill = G.SURFACE
    local foreground = G.INK
    local border = G.LINE
    if style == "primary" then
        fill = G.INK
        foreground = G.PAPER
        border = nil
    elseif style == "ghost" then
        fill = G.PAPER
        foreground = G.INK
        border = G.LINE
    end
    if disabled then
        fill = G.SURFACE
        foreground = G.LINE
        border = G.RULE
    end

    local radius = math.min(20, math.floor(box.h * 0.32))
    gfx.rrect(box.x, box.y, box.w, box.h, radius, fill)
    if border then
        gfx.ring(box.x, box.y, box.w, box.h, radius, 1.3, border)
    end

    local size = font_size or (box.h >= 70 and 24 or box.h >= 56 and 22 or 20)
    if glyph_kind then
        local icon_size = math.min(24, box.h - 24)
        local label_w = text_width(label, size, true)
        local gap = 8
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
            label_w + 4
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
            box.w - 24
        )
    end
end

local function draw_stat_card(box, label, value)
    draw_card(box, 18, G.SURFACE, G.LINE)
    value = tostring(value)
    local value_size = #value >= 7 and 23 or 28
    gfx.text(box.x + 12, box.y + 8, label, 16, true, G.MUTED, 0, box.w - 24)
    gfx.text(
        box.x + box.w * 0.5,
        box.y + box.h - value_size * 1.16 - 6,
        value,
        value_size,
        true,
        G.INK,
        1,
        box.w - 20
    )
end

local function draw_metric_strip(box, items, value_size)
    draw_card(box, 20, G.SURFACE, G.LINE)
    value_size = value_size or 25
    local count = #items
    local column_w = box.w / count
    for index, item in ipairs(items) do
        local center_x = box.x + column_w * (index - 0.5)
        if index > 1 then
            local divider_x = box.x + column_w * (index - 1)
            gfx.line(divider_x, box.y + 12, divider_x, box.y + box.h - 12, 1, G.LINE)
        end
        gfx.text(center_x, box.y + 8, item.label, 15, true, G.MUTED, 1, column_w - 16)
        gfx.text(
            center_x,
            box.y + box.h - value_size * 1.16 - 6,
            tostring(item.value),
            value_size,
            true,
            G.INK,
            1,
            column_w - 12
        )
    end
end

local function draw_toggle(box, enabled)
    local fill = enabled and G.INK or G.SURFACE
    gfx.rrect(box.x, box.y, box.w, box.h, box.h * 0.5, fill)
    gfx.ring(box.x, box.y, box.w, box.h, box.h * 0.5, 1.4, G.LINE)
    local knob_radius = box.h * 0.5 - 6
    local knob_x = enabled and (box.x + box.w - box.h * 0.5) or (box.x + box.h * 0.5)
    gfx.circle(knob_x, box.y + box.h * 0.5, knob_radius, enabled and G.PAPER or G.INK)
end

local function toggle_box_for(row)
    return {
        x = row.x + row.w - 20 - 70,
        y = row.y + math.floor((row.h - 38) / 2),
        w = 70,
        h = 38,
    }
end

local function draw_setting_row(row, title, helper, enabled)
    local tall = row.h > 80
    local title_y = row.y + (tall and 22 or 11)
    local helper_y = title_y + 32
    gfx.text(row.x + 18, title_y, title, 22, true, G.INK, 0, row.w - 112)
    gfx.text(row.x + 18, helper_y, helper, 16, false, G.MUTED, 0, row.w - 112)
    draw_toggle(toggle_box_for(row), enabled)
end

local function tile_style(value)
    if value == 2 then
        return G.PAPER, G.INK, G.LINE, nil, nil
    elseif value == 4 then
        return G.RULE, G.INK, nil, nil, nil
    elseif value == 8 then
        return G.SURFACE, G.INK, G.MUTED, nil, nil
    elseif value == 16 then
        return G.LINE, G.INK, nil, nil, nil
    elseif value == 32 then
        return G.MUTED, G.PAPER, nil, nil, nil
    elseif value == 64 then
        return G.MUTED, G.PAPER, nil, G.PAPER, 1.5
    elseif value == 128 then
        return G.INK, G.PAPER, nil, nil, nil
    elseif value == 256 then
        return G.INK, G.PAPER, nil, G.PAPER, 1.6
    elseif value == 512 then
        return G.PAPER, G.INK, G.INK, G.INK, 1.2
    elseif value == 1024 then
        return G.RULE, G.INK, G.INK, G.INK, 1.2
    end
    return G.INK, G.PAPER, G.PAPER, G.PAPER, 2.2
end

local function draw_tile(x, y, value)
    local radius = math.max(8, math.floor(cell * 0.14))
    if value == 0 then
        gfx.rrect(x, y, cell, cell, math.max(7, radius - 3), G.SURFACE)
        return
    end

    local fill, foreground, border, inner, inner_stroke = tile_style(value)
    gfx.rrect(x, y, cell, cell, radius, fill)
    if border then
        local border_stroke = (value >= 512) and 2.4 or 1.4
        gfx.ring(x, y, cell, cell, radius, border_stroke, border)
    end
    if inner then
        local inset = (value >= 2048) and 6 or (value >= 512 and 4 or math.max(4, math.floor(cell * 0.055)))
        local inner_radius = math.max(4, radius - inset)
        gfx.ring(
            x + inset,
            y + inset,
            cell - inset * 2,
            cell - inset * 2,
            inner_radius,
            inner_stroke or 1.5,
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
    local font_size = math.max(15, math.min(64, math.floor(cell * scale)))
    gfx.text(
        x + cell * 0.5,
        y + (cell - font_size * 1.16) * 0.5,
        text,
        font_size,
        true,
        foreground,
        1,
        cell - 8
    )
end

local function draw_board()
    gfx.rrect(board_x, board_y, board_size, board_size, 24, G.LINE)
    for row = 0, N - 1 do
        for col = 0, N - 1 do
            local x = board_x + tile_gap + col * (cell + tile_gap)
            local y = board_y + tile_gap + row * (cell + tile_gap)
            draw_tile(x, y, grid[row * N + col + 1] or 0)
        end
    end
end

local function draw_mosaic_tile(x, y, size, value, fill, foreground, border, inner)
    local radius = 20
    gfx.rrect(x, y, size, size, radius, fill)
    if border then
        gfx.ring(x, y, size, size, radius, 1.6, border)
    end
    if inner then
        gfx.ring(x + 5, y + 5, size - 10, size - 10, radius - 5, 1.6, inner)
    end
    gfx.text(x + size * 0.5, y + (size - 48 * 1.16) * 0.5, value, 48, true, foreground, 1, size - 8)
end

local function draw_hero(hero)
    gfx.rrect(hero.x - 10, hero.y - 10, hero.total + 20, hero.total + 20, 28, G.SURFACE)
    local step = hero.tile + hero.gap
    draw_mosaic_tile(hero.x, hero.y, hero.tile, "2", G.PAPER, G.INK, G.LINE, nil)
    draw_mosaic_tile(hero.x + step, hero.y, hero.tile, "0", G.RULE, G.INK, nil, nil)
    draw_mosaic_tile(hero.x, hero.y + step, hero.tile, "4", G.MUTED, G.PAPER, nil, nil)
    draw_mosaic_tile(hero.x + step, hero.y + step, hero.tile, "8", G.INK, G.PAPER, nil, G.PAPER)
end

local function draw_action_tile(box, label, glyph_kind)
    draw_card(box, 20, G.SURFACE, G.LINE)
    local font_size = 21
    local icon_size = 24
    local gap = 8
    local label_w = text_width(label, font_size, true)
    local group_w = icon_size + gap + label_w
    local start_x = box.x + math.floor((box.w - group_w) / 2)
    draw_glyph(glyph_kind, start_x + icon_size * 0.5, box.y + box.h * 0.5, icon_size, G.INK)
    gfx.text(
        start_x + icon_size + gap,
        box.y + (box.h - font_size * 1.16) * 0.5,
        label,
        font_size,
        true,
        G.INK,
        0,
        label_w + 4
    )
end

local function draw_list_button(box, label, glyph_kind)
    draw_card(box, 18, G.SURFACE, G.LINE)
    local icon_size = 22
    draw_glyph(glyph_kind, box.x + 28, box.y + box.h * 0.5, icon_size, G.INK)
    gfx.text(
        box.x + 58,
        box.y + (box.h - 22 * 1.16) * 0.5,
        label,
        22,
        true,
        G.INK,
        0,
        box.w - 96
    )
    draw_glyph("chevron", box.x + box.w - 26, box.y + box.h * 0.5, 18, G.MUTED)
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

local function draw_footer()
    local landscape = W > H
    local y = landscape and (H - 48) or (H - 94)
    local autosave = settings.autosave and L("开启", "on") or L("关闭", "off")
    local text = L(
        "当前棋盘 " .. N .. " × " .. N .. " · 滑动操作 · 自动保存" .. autosave,
        "Board " .. N .. " × " .. N .. " · Swipe · Autosave " .. autosave
    )
    gfx.text(
        W * 0.5,
        y,
        text,
        17,
        false,
        G.MUTED,
        1,
        W - 60
    )
end

local function draw_home()
    local landscape = W > H
    if not landscape then
        gfx.text(W * 0.5, 38, "2048", 78, true, G.INK, 1, W - 80)
        gfx.text(
            W * 0.5,
            136,
            L("滑动合并，创造更大的数字", "Swipe and merge to go bigger"),
            22,
            false,
            G.MUTED,
            1,
            W - 80
        )
    else
        gfx.text(64, 52, "2048", 84, true, G.INK, 0, 420)
        gfx.text(
            64,
            156,
            L("滑动合并，创造更大的数字", "Swipe and merge to go bigger"),
            22,
            false,
            G.MUTED,
            0,
            420
        )
    end

    draw_hero(ui.hero)
    local best_value, tile_value = current_board_summary()
    draw_metric_strip(ui.summary, {
        {label = L("最高分", "BEST"), value = best_value},
        {label = L("最大方块", "LARGEST"), value = tile_value > 0 and tile_value or "—"},
    }, 25)

    local primary_label = game_active
        and L("继续游戏", "CONTINUE GAME")
        or L("开始游戏", "START GAME")
    draw_button(ui.primary, primary_label, "primary", false, "play", 26)

    if game_active then
        local context = L(
            "进行中 · 得分 " .. score .. " · 用时 " .. format_duration(live_elapsed()),
            "In progress · Score " .. score .. " · Time " .. format_duration(live_elapsed())
        )
        if not landscape then
            gfx.text(W * 0.5, ui.context_y, context, 17, false, G.MUTED, 1, W - 80)
            draw_button(ui.new, L("开始新局", "NEW GAME"), "ghost", false, "plus", 20)
        else
            gfx.text(ui.summary.x, ui.context_y, context, 17, false, G.MUTED, 0, ui.summary.w)
            draw_button(ui.new, L("开始新局", "NEW GAME"), "ghost", false, "plus", 20)
        end
    end

    if landscape then
        draw_list_button(ui.records, L("最高记录", "BEST RECORDS"), "records")
        draw_list_button(ui.help, L("玩法说明", "HOW TO PLAY"), "help")
        draw_list_button(ui.settings, L("设置", "SETTINGS"), "settings")
    else
        draw_action_tile(ui.records, L("记录", "Records"), "records")
        draw_action_tile(ui.help, L("玩法", "Help"), "help")
        draw_action_tile(ui.settings, L("设置", "Settings"), "settings")
    end
    draw_footer()
end

local function draw_game_hint()
    if not settings.show_hint then
        return
    end
    local box = ui.hint
    draw_card(box, 18, G.SURFACE, G.LINE)
    if W <= H then
        local badge = {x = box.x + 12, y = box.y + 11, w = 94, h = 30}
        gfx.rrect(badge.x, badge.y, badge.w, badge.h, 15, G.INK)
        gfx.text(
            badge.x + badge.w * 0.5,
            badge.y + (badge.h - 15 * 1.16) * 0.5,
            L("目标 2048", "TARGET 2048"),
            15,
            true,
            G.PAPER,
            1,
            badge.w - 8
        )
        gfx.text(
            box.x + 120,
            box.y + 15,
            L("在棋盘上滑动，合并相同数字", "Swipe to move and merge matching tiles"),
            18,
            false,
            G.MUTED,
            0,
            box.w - 132
        )
    else
        local badge = {x = box.x + 16, y = box.y + 12, w = 94, h = 28}
        gfx.rrect(badge.x, badge.y, badge.w, badge.h, 14, G.INK)
        gfx.text(
            badge.x + badge.w * 0.5,
            badge.y + (badge.h - 14 * 1.16) * 0.5,
            L("目标 2048", "TARGET 2048"),
            14,
            true,
            G.PAPER,
            1,
            badge.w - 8
        )
        gfx.text(box.x + 16, box.y + 48, L("在棋盘上滑动", "Swipe the board"), 19, true, G.INK, 0, box.w - 32)
        gfx.text(
            box.x + 16,
            box.y + 74,
            L("相同数字相遇时会合并", "Equal tiles merge when they meet"),
            17,
            false,
            G.MUTED,
            0,
            box.w - 32
        )
    end
end

local function draw_game_overlay()
    local item = ui.overlay
    if not item then
        return
    end
    local is_win = won and not won_ack
    gfx.rrect(item.x, item.y, item.w, item.h, 24, G.PAPER)
    gfx.ring(item.x, item.y, item.w, item.h, 24, 2.4, G.INK)
    gfx.rrect(item.x + item.w * 0.5 - 21, item.y + 18, 42, 5, 2.5, G.INK)

    local title = is_win and L("2048 达成", "2048 REACHED") or L("本局结束", "GAME OVER")
    gfx.text(
        item.x + item.w * 0.5,
        item.y + 34,
        title,
        34,
        true,
        G.INK,
        1,
        item.w - 36
    )
    local elapsed_text = format_duration(live_elapsed())
    local subtitle = L(
        "得分 " .. score .. "  ·  用时 " .. elapsed_text,
        "Score " .. score .. "  ·  Time " .. elapsed_text
    )
    gfx.text(
        item.x + item.w * 0.5,
        item.y + 86,
        subtitle,
        19,
        false,
        G.MUTED,
        1,
        item.w - 36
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
    draw_button(item.primary, primary_label, "primary", false, nil, 23)
    draw_button(item.secondary, secondary_label, "secondary", false, nil, 21)
end

local function draw_game()
    draw_icon_button(ui.home, "home")
    draw_icon_button(ui.settings, "settings")
    gfx.text(ui.title_x, ui.title_y, "2048", 32, true, G.INK, 0, ui.settings.x - ui.title_x - 8)
    gfx.text(
        ui.title_x,
        ui.subtitle_y,
        N .. " × " .. N .. " · " .. size_tag(N),
        18,
        false,
        G.MUTED,
        0,
        ui.settings.x - ui.title_x - 8
    )

    draw_stat_card(ui.score, L("分数", "SCORE"), score)
    draw_stat_card(ui.best, L("最高", "BEST"), ensure_record(N).best)
    draw_stat_card(ui.time, L("用时", "TIME"), format_duration(live_elapsed()))

    draw_board()
    draw_game_hint()

    local actions_disabled = overlay_active()
    local undo_disabled = actions_disabled or #undo_stack == 0
    draw_button(ui.undo, L("撤销", "UNDO"), "secondary", undo_disabled, "undo", 22)
    draw_button(ui.new, L("新局", "NEW"), "secondary", actions_disabled, "new", 22)

    if overlay_active() then
        draw_game_overlay()
    end
end

local function draw_settings()
    draw_icon_button(ui.back, "back", "back")
    gfx.text(ui.title_x, ui.title_y, L("设置", "SETTINGS"), 32, true, G.INK, 0, W - ui.title_x - 30)
    gfx.text(
        ui.title_x,
        ui.subtitle_y,
        L("按你的习惯调整棋盘与操作", "Tune the board and game flow"),
        18,
        false,
        G.MUTED,
        0,
        W - ui.title_x - 30
    )

    draw_card(ui.board_card, 20, G.SURFACE, G.LINE)
    gfx.text(
        ui.board_card.x + 18,
        ui.board_card.y + 14,
        L("棋盘尺寸", "BOARD SIZE"),
        22,
        true,
        G.INK,
        0,
        ui.board_card.w - 216
    )
    gfx.text(
        ui.board_card.x + ui.board_card.w - 18,
        ui.board_card.y + 18,
        L("当前 ", "Current ") .. N .. " × " .. N,
        16,
        false,
        G.MUTED,
        2,
        170
    )
    for _, button in ipairs(ui.size_buttons) do
        local selected = button.size == settings.board_size
        local fill = selected and G.INK or G.PAPER
        local foreground = selected and G.PAPER or G.INK
        gfx.rrect(button.x, button.y, button.w, button.h, 16, fill)
        if not selected then
            gfx.ring(button.x, button.y, button.w, button.h, 16, 1.2, G.LINE)
        end
        gfx.text(
            button.x + button.w * 0.5,
            button.y + (button.h - 22 * 1.16) * 0.5,
            button.size .. " × " .. button.size,
            22,
            true,
            foreground,
            1,
            button.w - 12
        )
    end
    gfx.text(
        ui.board_card.x + 18,
        ui.board_card.y + 132,
        size_description(settings.board_size),
        17,
        false,
        G.MUTED,
        0,
        ui.board_card.w - 36
    )

    draw_card(ui.game_card, 20, G.SURFACE, G.LINE)
    local game_rows = {
        {
            box = ui.toggle_confirm,
            title = L("新局确认", "New game confirmation"),
            helper = L("有进度时先确认再重开", "Ask before replacing a game in progress"),
            enabled = settings.confirm_new,
        },
        {
            box = ui.toggle_hint,
            title = L("滑动提示", "Swipe hint"),
            helper = L("在棋盘旁显示操作提示", "Show guidance beside the board"),
            enabled = settings.show_hint,
        },
        {
            box = ui.toggle_autosave,
            title = L("自动保存", "Auto-save"),
            helper = L("退出后仍可继续上一局", "Continue your last game after exit"),
            enabled = settings.autosave,
        },
    }
    for index, row in ipairs(game_rows) do
        draw_setting_row(row.box, row.title, row.helper, row.enabled)
        if index < #game_rows then
            gfx.line(
                ui.game_card.x + 18,
                row.box.y + row.box.h,
                ui.game_card.x + ui.game_card.w - 18,
                row.box.y + row.box.h,
                1,
                G.LINE
            )
        end
    end

    draw_card(ui.sound_card, 20, G.SURFACE, G.LINE)
    draw_setting_row(
        ui.toggle_sound,
        L("应用提示音", "App sounds"),
        L("仅控制本应用提示音", "Controls this app's beeps only"),
        settings.sound
    )

    draw_card(ui.info_card, 20, G.SURFACE, G.LINE)
    gfx.text(
        ui.info_card.x + 18,
        ui.info_card.y + (W > H and 16 or 14),
        L("目标 · 合成 2048 方块", "Goal · Reach the 2048 tile"),
        20,
        true,
        G.INK,
        0,
        ui.info_card.w - 36
    )
    gfx.text(
        ui.info_card.x + 18,
        ui.info_card.y + (W > H and 50 or 46),
        L("切换尺寸会开始新局，各尺寸记录分别保存。", "Size changes start a new game; records stay per size."),
        16,
        false,
        G.MUTED,
        0,
        ui.info_card.w - 36
    )

    if ui.tips_card then
        draw_card(ui.tips_card, 20, G.SURFACE, G.LINE)
        gfx.text(
            ui.tips_card.x + 18,
            ui.tips_card.y + 16,
            L("棋盘尺寸", "Board sizes"),
            20,
            true,
            G.INK,
            0,
            ui.tips_card.w - 36
        )
        local tips = {
            "3 × 3 · " .. L("更快、更烧脑", "Faster and tougher"),
            "4 × 4 · " .. L("均衡经典", "Balanced classic"),
            "5 × 5 · " .. L("空间充足，适合长局", "Roomier for longer runs"),
        }
        for index, line in ipairs(tips) do
            gfx.text(
                ui.tips_card.x + 18,
                ui.tips_card.y + 50 + (index - 1) * 32,
                line,
                18,
                false,
                G.MUTED,
                0,
                ui.tips_card.w - 36
            )
        end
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
    draw_card(box, 20, G.SURFACE, G.LINE)
    gfx.text(box.x + 20, box.y + 14, size .. " × " .. size, 38, true, G.INK, 0, box.w - 140)
    local tag_w = 86
    local tag = {x = box.x + box.w - 20 - tag_w, y = box.y + 20, w = tag_w, h = 30}
    gfx.rrect(tag.x, tag.y, tag.w, tag.h, 15, G.RULE)
    gfx.text(
        tag.x + tag.w * 0.5,
        tag.y + (tag.h - 16 * 1.16) * 0.5,
        size_tag(size),
        16,
        true,
        G.INK,
        1,
        tag.w - 8
    )
    gfx.text(box.x + 20, box.y + 64, size_description(size), 18, false, G.MUTED, 0, box.w - 40)
    gfx.line(box.x + 20, box.y + 98, box.x + box.w - 20, box.y + 98, 1, G.LINE)
    local column_w = (box.w - 40) / 4
    local values = {
        {label = L("最高分", "BEST"), value = rec.best},
        {label = L("最大方块", "TILE"), value = rec.tile > 0 and rec.tile or "—"},
        {label = L("总局数", "GAMES"), value = rec.games},
        {label = L("达成 2048", "WINS"), value = rec.wins},
    }
    for index, item in ipairs(values) do
        local center_x = box.x + 20 + column_w * (index - 0.5)
        gfx.text(center_x, box.y + 108, item.label, 14, true, G.MUTED, 1, column_w - 8)
        gfx.text(center_x, box.y + 130, tostring(item.value), 23, true, G.INK, 1, column_w - 8)
    end
end

local function draw_record_card_landscape(box, size)
    local rec = ensure_record(size)
    draw_card(box, 20, G.SURFACE, G.LINE)
    gfx.text(box.x + 20, box.y + 18, size .. " × " .. size, 44, true, G.INK, 0, box.w - 140)
    local tag_w = 88
    local tag = {x = box.x + box.w - 20 - tag_w, y = box.y + 28, w = tag_w, h = 30}
    gfx.rrect(tag.x, tag.y, tag.w, tag.h, 15, G.RULE)
    gfx.text(
        tag.x + tag.w * 0.5,
        tag.y + (tag.h - 16 * 1.16) * 0.5,
        size_tag(size),
        16,
        true,
        G.INK,
        1,
        tag.w - 8
    )
    gfx.text(box.x + 20, box.y + 82, size_description(size), 18, false, G.MUTED, 0, box.w - 40)
    gfx.line(box.x + 20, box.y + 116, box.x + box.w - 20, box.y + 116, 1, G.LINE)
    local rows = {
        {label = L("最高分", "Best score"), value = rec.best},
        {label = L("最大方块", "Largest tile"), value = rec.tile > 0 and rec.tile or "—"},
        {label = L("总局数", "Games"), value = rec.games},
        {label = L("达成 2048", "2048 reached"), value = rec.wins},
    }
    for index, item in ipairs(rows) do
        local row_y = box.y + 130 + (index - 1) * 49
        gfx.text(box.x + 20, row_y, item.label, 18, false, G.MUTED, 0, box.w - 120)
        gfx.text(box.x + box.w - 20, row_y - 2, tostring(item.value), 24, true, G.INK, 2, 100)
    end
end

local function draw_records()
    local landscape = W > H
    draw_icon_button(ui.back, "back", "back")
    gfx.text(ui.title_x, ui.title_y, L("最高记录", "BEST RECORDS"), 32, true, G.INK, 0, W - ui.title_x - 30)
    gfx.text(
        ui.title_x,
        ui.subtitle_y,
        L("每个棋盘尺寸独立统计", "Saved separately for each board size"),
        18,
        false,
        G.MUTED,
        0,
        W - ui.title_x - 30
    )

    local best, tile, games, wins = aggregate_records()
    if not landscape then
        draw_metric_strip(ui.summary, {
            {label = L("累计最高分", "ALL-TIME BEST"), value = best},
            {label = L("最大方块", "LARGEST TILE"), value = tile > 0 and tile or "—"},
        }, 30)
        for _, card in ipairs(ui.record_cards) do
            draw_record_card_portrait(card, card.size)
        end
        gfx.text(
            W * 0.5,
            758,
            L("切换尺寸后记录会分别保留", "Records are kept separately per size"),
            17,
            false,
            G.MUTED,
            1,
            W - 60
        )
    else
        for _, card in ipairs(ui.record_cards) do
            draw_record_card_landscape(card, card.size)
        end
        draw_metric_strip(ui.summary, {
            {label = L("累计最高分", "ALL-TIME BEST"), value = best},
            {label = L("最大方块", "LARGEST TILE"), value = tile > 0 and tile or "—"},
            {label = L("总局数", "TOTAL GAMES"), value = games},
            {label = L("达成 2048", "2048 REACHED"), value = wins},
        }, 23)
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
    draw_card(box, 20, G.SURFACE, G.LINE)
    local badge_x = box.x + 38
    local badge_y = box.y + 38
    gfx.circle(badge_x, badge_y, 18, G.INK)
    gfx.text(
        badge_x,
        badge_y - 20 * 1.16 * 0.5,
        tostring(index),
        20,
        true,
        G.PAPER,
        1,
        32
    )
    gfx.text(box.x + 68, box.y + 18, step.title, 25, true, G.INK, 0, box.w - 88)
    for line_index, line in ipairs(step.lines) do
        gfx.text(
            box.x + 68,
            box.y + 56 + (line_index - 1) * 28,
            line,
            18,
            false,
            G.INK,
            0,
            box.w - 88
        )
    end
end

local function draw_help()
    local landscape = W > H
    draw_icon_button(ui.back, "back", "back")
    gfx.text(ui.title_x, ui.title_y, L("玩法说明", "HOW TO PLAY"), 32, true, G.INK, 0, W - ui.title_x - 30)
    gfx.text(
        ui.title_x,
        ui.subtitle_y,
        L("滑动、合并、创造 2048", "Swipe, merge and reach 2048"),
        18,
        false,
        G.MUTED,
        0,
        W - ui.title_x - 30
    )

    local steps = help_steps()
    for index, card in ipairs(ui.step_cards) do
        draw_help_card(card, index, steps[index])
    end

    draw_card(ui.tip, 20, G.SURFACE, G.LINE)
    gfx.rrect(ui.tip.x + 16, ui.tip.y + 16, 6, ui.tip.h - 32, 3, G.INK)
    gfx.text(ui.tip.x + 34, ui.tip.y + 14, L("小贴士", "TIP"), 21, true, G.INK, 0, ui.tip.w - 52)
    if not landscape then
        gfx.text(
            ui.tip.x + 34,
            ui.tip.y + 48,
            L("把大数字留在角落，保持行列有序。", "Keep large tiles in a corner and rows ordered."),
            18,
            false,
            G.MUTED,
            0,
            ui.tip.w - 52
        )
        gfx.text(
            ui.tip.x + 34,
            ui.tip.y + 78,
            L("每局最多可撤销 20 步。", "You can undo up to 20 moves per game."),
            18,
            false,
            G.MUTED,
            0,
            ui.tip.w - 52
        )
    else
        gfx.text(
            ui.tip.x + 34,
            ui.tip.y + 44,
            L(
                "把大数字留在角落，保持行列有序；每局最多可撤销 20 步。",
                "Keep large tiles in a corner and rows ordered; undo up to 20 moves per game."
            ),
            18,
            false,
            G.MUTED,
            0,
            ui.tip.w - 52
        )
    end
end

local function draw_modal()
    local item = ui.modal
    if not item then
        return
    end
    gfx.rrect(item.x, item.y, item.w, item.h, 24, G.PAPER)
    gfx.ring(item.x, item.y, item.w, item.h, 24, 2.4, G.INK)
    gfx.rrect(item.x + item.w * 0.5 - 20, item.y + 18, 40, 5, 2.5, G.INK)

    local title
    local lines
    if modal and modal.kind == "resize" then
        local target = modal.size or settings.board_size
        title = L("切换为 " .. target .. " × " .. target .. "？", "Switch to " .. target .. " × " .. target .. "?")
        lines = {
            L("当前棋局会结束并开始新局。", "The current game will end and a new one will start."),
            L("各尺寸记录会分别保留。", "Records are kept separately for every size."),
        }
    else
        title = L("开始新局？", "Start a new game?")
        lines = {
            L("当前进度将被替换。", "The current progress will be replaced."),
            L("最高分和记录会保留。", "Best scores and records will be kept."),
        }
    end

    gfx.text(item.x + item.w * 0.5, item.y + 34, title, 30, true, G.INK, 1, item.w - 36)
    for index, line in ipairs(lines) do
        gfx.text(
            item.x + item.w * 0.5,
            item.y + 88 + (index - 1) * 30,
            line,
            19,
            false,
            G.MUTED,
            1,
            item.w - 36
        )
    end
    draw_button(item.cancel, L("取消", "CANCEL"), "secondary", false, nil, 22)
    draw_button(item.confirm, L("确定", "CONFIRM"), "primary", false, nil, 22)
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

local function update_keys()
    if not sys.keys then
        return
    end
    if modal_active() then
        pcall(sys.keys, L("取消", "Cancel"), L("确定", "OK"))
    elseif screen == "home" then
        if game_active then
            pcall(sys.keys, L("继续", "Continue"), L("退出", "Exit"))
        else
            pcall(sys.keys, L("开始", "Start"), L("退出", "Exit"))
        end
    elseif screen == "game" then
        if over then
            pcall(sys.keys, L("新局", "New"), L("菜单", "Menu"))
        elseif won and not won_ack then
            pcall(sys.keys, L("继续", "Continue"), L("菜单", "Menu"))
        else
            pcall(sys.keys, L("撤销", "Undo"), L("菜单", "Menu"))
        end
    else
        pcall(sys.keys, L("返回", "Back"), L("菜单", "Menu"))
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
    save_state()
    if sys.beep_stop then
        pcall(sys.beep_stop)
    end
    if sys.exit then
        sys.exit()
    end
end

local function go_home()
    if screen == "game" then
        stop_timer()
    end
    screen = "home"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state()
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
    save_state()
    redraw_page()
end

local function open_settings(from_screen)
    if screen == "game" then
        stop_timer()
    end
    settings_back = from_screen or "home"
    screen = "settings"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state()
    redraw_page()
end

local function open_subpage(name, from_screen)
    if screen == "game" then
        stop_timer()
    end
    sub_back = from_screen or "home"
    screen = name
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state()
    redraw_page()
end

local function continue_game()
    screen = "game"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state()
    redraw_page()
end

local function start_new_game(size_override)
    reset_game(size_override)
    screen = "game"
    modal = nil
    press_id = nil
    swipe_from = nil
    sync_timer()
    save_state()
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
    else
        start_new_game(size)
    end
end

local function toggle_setting(key)
    settings[key] = not settings[key]
    if key == "sound" and not settings.sound and sys.beep_stop then
        pcall(sys.beep_stop)
    end
    save_state()
    redraw_page()
end

local function acknowledge_win()
    if not (won and not won_ack) or not game_active then
        return
    end
    local had_overlay = overlay_active()
    won_ack = true
    sync_timer()
    save_state()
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
    if moves_since_full >= 30 then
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
                start_new_game(action.size)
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
    elseif id == "toggle_hint" then
        toggle_setting("show_hint")
    elseif id == "toggle_autosave" then
        toggle_setting("autosave")
    elseif id == "toggle_sound" then
        toggle_setting("sound")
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
    save_state()
    if sys.beep_stop then
        pcall(sys.beep_stop)
    end
end

function on_wake()
    draw_all()
    after_draw()
    gfx.flush("page")
end

function on_timer()
    if screen ~= "game" or not timer_running then
        return
    end
    draw_all()
    after_draw()
    flush_fast(expand_rect(ui.time, 2))
end

function on_key(key)
    if modal_active() then
        if key == 0 then
            close_modal()
        elseif key == 2 then
            activate("confirm_ok")
        end
    elseif screen == "home" then
        if key == 0 then
            activate("primary")
        elseif key == 2 then
            leave_app()
        end
    elseif screen == "game" then
        if key == 0 then
            if overlay_active() then
                activate("overlay_primary")
            else
                perform_undo()
            end
        elseif key == 2 then
            go_home()
        end
    else
        if key == 0 then
            go_back()
        elseif key == 2 then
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
