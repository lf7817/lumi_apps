local W, H = 684, 1182
local GRID = 11
local CELL = 58
local STRIDE = CELL + 2
local now = 0
local timer_ms = 0
local beep_count = 0
local beep_stop_count = 0
local beep_history = {}
local exit_calls = 0
local calls = 0
local write_count = 0
local flushes = 0
local page_flushes = 0
local full_flushes = 0
local last_flush = nil
local flush_history = {}
local text_history = {}
local event_log = {}
local drag_mode_state = false

local function finite(value)
    assert(
        type(value) == "number"
            and value == value
            and value ~= math.huge
            and value ~= -math.huge,
        "bad number " .. tostring(value)
    )
end

local function rect(x, y, w, h, name)
    finite(x)
    finite(y)
    finite(w)
    finite(h)
    assert(w >= 0 and h >= 0, name .. " negative size")
    assert(
        x >= -0.01
            and y >= -0.01
            and x + w <= W + 0.5
            and y + h <= H + 0.5,
        string.format(
            "%s out of bounds %.1f %.1f %.1f %.1f / %d %d",
            name, x, y, w, h, W, H
        )
    )
    calls = calls + 1
end

local function point(x, y, name)
    finite(x)
    finite(y)
    assert(
        x >= -0.5 and y >= -0.5 and x <= W + 0.5 and y <= H + 0.5,
        string.format(
            "%s point out %.1f %.1f / %d %d",
            name, x, y, W, H
        )
    )
end

gfx = {
    G = {
        PAPER = 255, SURFACE = 204, RULE = 187, LINE = 153,
        MUTED = 87, INK = 13, PRESS = 170,
    },
    size = function()
        return W, H
    end,
    clear = function()
    end,
    fill = function(x, y, w, h)
        rect(x, y, w, h, "fill")
    end,
    rrect = function(x, y, w, h)
        rect(x, y, w, h, "rrect")
    end,
    ring = function(x, y, w, h)
        rect(x, y, w, h, "ring")
    end,
    line = function(x1, y1, x2, y2)
        point(x1, y1, "line1")
        point(x2, y2, "line2")
    end,
    circle = function(cx, cy, radius)
        point(cx - radius, cy - radius, "circle tl")
        point(cx + radius, cy + radius, "circle br")
    end,
    text = function(x, y, content, size)
        finite(x)
        finite(y)
        assert(
            y >= 0 and y + size * 1.15 <= H + 2,
            string.format("text out y=%.1f size=%d H=%d", y, size, H)
        )
        assert(x >= 0 and x <= W + 2, "text x out")
        text_history[#text_history + 1] = {
            text = tostring(content),
            size = size,
            x = x,
            y = y,
        }
        calls = calls + 1
    end,
    text_w = function(content, size)
        return #tostring(content) * size * 0.62
    end,
    icon = function()
    end,
    flush = function(mode, x, y, w, h)
        flushes = flushes + 1
        if mode == "page" and not w then
            page_flushes = page_flushes + 1
            event_log[#event_log + 1] = "page"
        end
        if w then
            rect(x, y, w, h, "flush")
            last_flush = {mode = mode, x = x, y = y, w = w, h = h}
            flush_history[#flush_history + 1] = last_flush
        elseif mode == "full" then
            last_flush = {mode = mode}
            flush_history[#flush_history + 1] = last_flush
        end
        if mode == "full" then
            full_flushes = full_flushes + 1
            assert(not w)
        end
    end,
}

local last_keys = {}
sys = {
    millis = function()
        return now
    end,
    keys = function(left, right)
        last_keys = {left, right}
    end,
    exit = function()
        exit_calls = exit_calls + 1
    end,
    drag_mode = function(enabled)
        if enabled ~= nil then
            drag_mode_state = enabled == true
        end
        return drag_mode_state
    end,
    beep = function(frequency, duration)
        assert(
            type(frequency) == "number"
                and frequency == math.floor(frequency)
                and frequency >= 200
                and frequency <= 8000,
            "bad beep frequency " .. tostring(frequency)
        )
        assert(
            type(duration) == "number"
                and duration == math.floor(duration)
                and duration >= 10
                and duration <= 1500,
            "bad beep duration " .. tostring(duration)
        )
        beep_count = beep_count + 1
        beep_history[#beep_history + 1] = {
            frequency = frequency,
            duration = duration,
        }
        event_log[#event_log + 1] = "beep:" .. frequency
        now = now + duration
    end,
    beep_stop = function()
        beep_stop_count = beep_stop_count + 1
    end,
    set_timer = function(milliseconds)
        timer_ms = milliseconds
    end,
}

local saved = {}
fs = {
    read = function(path)
        return saved[path]
    end,
    write = function(path, value)
        write_count = write_count + 1
        saved[path] = value
    end,
    exists = function(path)
        return saved[path] ~= nil
    end,
    remove = function(path)
        saved[path] = nil
    end,
    list = function()
        return {}
    end,
}
json = {
    encode = function()
        return "{}"
    end,
    decode = function()
        return nil
    end,
}

local tower_data_source = assert(
    io.open("apps/magic-tower-classic/src/lib/tower_data.lua", "r")
):read("*a")
local loaded_modules = {}
local function sandbox_require(name)
    assert(name == "lib.tower_data", "unknown module: " .. tostring(name))
    if loaded_modules[name] == nil then
        local chunk, load_error = load(
            tower_data_source,
            "@apps/magic-tower-classic/src/lib/tower_data.lua",
            "t",
            _G
        )
        assert(chunk, load_error)
        loaded_modules[name] = chunk()
    end
    return loaded_modules[name]
end
local previous_require = rawget(_G, "require")
rawset(_G, "require", sandbox_require)
local loaded, app_or_error = pcall(function()
    return assert(loadfile("apps/magic-tower-classic/src/main.lua"))()
end)
rawset(_G, "require", previous_require)
if not loaded then
    error(app_or_error)
end
local app = app_or_error

local function no_gameplay_timer()
    local owner = app.debug_audio().timer
    return owner ~= "battle" and owner ~= "walk"
end

local function right_key()
    return W > H and 0 or 2
end

local function index_of(row, column)
    return row * 11 + column + 1
end

local function left_key()
    return W > H and 2 or 0
end

local function ui()
    return app.debug_layout()
end

local function find_text(content)
    for index = #text_history, 1, -1 do
        local entry = text_history[index]
        if entry.text == content then
            return entry
        end
    end
    return nil
end

local function all_text()
    local parts = {}
    for _, entry in ipairs(text_history) do
        parts[#parts + 1] = entry.text
    end
    return table.concat(parts, "")
end

local function tap(region)
    local x = region.x + region.w / 2
    local y = region.y + region.h / 2
    on_touch("down", x, y)
    on_touch("up", x, y)
end

local function swipe(direction)
    now = now + 400
    local x, y = 20, 20
    local dx, dy = 0, 0
    if direction == "up" then
        dy = -64
    elseif direction == "down" then
        dy = 64
    elseif direction == "left" then
        dx = -64
    else
        dx = 64
    end
    on_touch("down", x, y)
    on_touch("move", x + dx / 2, y + dy / 2)
    on_touch("up", x + dx, y + dy)
end

local function press_right()
    now = now + 1000
    on_key(right_key())
end

local function close_dialogues()
    local guard = 0
    while true do
        local _, _, current_overlay = app.debug_state()
        if not current_overlay then
            break
        end
        assert(
            current_overlay.kind == "dialogue"
                or current_overlay.kind == "info"
                or current_overlay.kind == "notice",
            "unexpected overlay " .. tostring(current_overlay.kind)
        )
        press_right()
        guard = guard + 1
        assert(guard < 100, "dialogue loop")
    end
end

local function finish_battle()
    local guard = 0
    while true do
        local _, _, current_overlay = app.debug_state()
        if not current_overlay or current_overlay.kind ~= "battle" then
            break
        end
        if current_overlay.phase == "hero"
            or current_overlay.phase == "monster" then
            on_timer()
        else
            press_right()
        end
        guard = guard + 1
        assert(guard < 500, "battle loop")
    end
    assert(no_gameplay_timer(), "battle timer was not stopped")
end

local function start_game()
    on_init()
    on_draw()
    now = now + 1000
    on_key(right_key())
    local current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "dialogue",
        "new game did not open intro"
    )
    close_dialogues()
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.x == 5
            and current_state.y == 10
            and no_gameplay_timer(),
        "new game did not stop on the lower prologue cell"
    )
    swipe("up")
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.x == 5
            and current_state.y == 9,
        "first move did not stop in front of the fairy"
    )
    swipe("up")
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "dialogue"
            and not current_overlay.fullscreen
            and current_overlay.index == 1,
        "moving up did not bump into the fairy"
    )
    close_dialogues()
    current_state, current_screen, current_overlay = app.debug_state()
    assert(current_screen == "game" and not current_overlay)
    assert(
        current_state.flags.intro_done
            and current_state.yk == 1
            and current_state.bk == 1
            and current_state.rk == 1
    )
    return current_state
end

local function check_home_restart_confirmation()
    local old_state = start_game()
    old_state.hp = 777
    old_state.time = 123456
    now = now + 1000
    on_key(left_key())
    local _, current_screen, current_overlay = app.debug_state()
    assert(current_screen == "home" and not current_overlay)
    local current_ui = ui()
    assert(current_ui.home_secondary, "home restart button is missing")
    tap(current_ui.home_secondary)
    local current_state
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "home"
            and current_overlay
            and current_overlay.kind == "confirm",
        "home restart did not open confirmation"
    )
    current_ui = ui()
    assert(
        current_ui.modal
            and current_ui.modal_secondary
            and current_ui.modal_primary,
        "home confirmation overlay was not laid out"
    )
    on_draw()
    tap(current_ui.modal_secondary)
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "home"
            and not current_overlay
            and current_state == old_state,
        "cancel changed the existing game"
    )
    current_ui = ui()
    tap(current_ui.home_secondary)
    current_ui = ui()
    assert(current_ui.modal, "reopened confirmation is not visible")
    tap(current_ui.modal_primary)
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "dialogue"
            and current_state ~= old_state
            and current_state.hp == 1000
            and current_state.time == 0,
        "confirm did not start a fresh game"
    )
    close_dialogues()
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.x == 5
            and current_state.y == 10
            and no_gameplay_timer(),
        "fresh game did not stop on the lower prologue cell"
    )
    swipe("up")
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.x == 5
            and current_state.y == 9,
        "first move did not stop in front of the fairy"
    )
    swipe("up")
    close_dialogues()
    current_state, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.flags.intro_done,
        "fresh game did not finish its intro"
    )
end

local function check_settings_and_auto_skip()
    local current_state = start_game()
    now = now + 1000
    on_key(left_key())
    local _, current_screen, current_overlay = app.debug_state()
    assert(current_screen == "home" and not current_overlay)

    local current_ui = ui()
    assert(current_ui.home_settings, "home settings button is missing")
    tap(current_ui.home_settings)
    current_screen, current_overlay = select(2, app.debug_state())
    assert(current_screen == "settings" and not current_overlay)

    local current_settings = app.debug_settings()
    assert(
        current_settings.auto_skip_battle == false
            and current_settings.auto_skip_result == true
            and current_settings.battle_speed == "normal"
            and current_settings.bgm == true
            and current_settings.sound == true
            and current_settings.gesture_hint == true
            and current_settings.item_popup == true
            and current_settings.full_refresh_steps == 30,
        "settings defaults changed"
    )
    current_ui = ui()
    assert(
        current_ui.settings_back.w >= 52
            and current_ui.settings_auto.h >= 44
            and current_ui.settings_bgm.h >= 44
            and current_ui.settings_sound.h >= 44
            and current_ui.settings_hint.h >= 44
            and current_ui.settings_item_popup.h >= 44
            and current_ui.settings_result.h >= 44
            and current_ui.settings_refresh[1].h >= 44
            and not current_ui.settings_clear,
        "settings touch target is too small"
    )
    text_history = {}
    on_draw()
    assert(
        not all_text():find("常驻", 1, true),
        "settings copy exposes the internal term 常驻"
    )
    assert(
        not all_text():find("清除当前游戏存档", 1, true)
            and not all_text():find("存 档", 1, true),
        "settings still shows the removed save-clear card"
    )
    assert(
        current_ui.settings_result_card.y
            + current_ui.settings_result_card.h
            <= current_ui.settings_note.y,
        "settings result card overlaps the note card"
    )
    if W < H then
        for _, label in ipairs({
            "战 斗",
            "反 馈",
            "界 面",
            "结 算",
            "清残影间隔",
        }) do
            local entry = find_text(label)
            assert(
                entry and entry.size >= 20,
                "portrait settings heading too small: " .. label
            )
        end
        assert(
            current_ui.settings_interface.y
                - (current_ui.settings_feedback.y
                    + current_ui.settings_feedback.h) >= 34,
            "portrait settings headings overlap the cards"
        )
        assert(
            current_ui.settings_note.y
                + current_ui.settings_note.h <= H - 6,
            "portrait settings page overflows the viewport"
        )
    end

    tap(current_ui.settings_auto)
    current_ui = ui()
    tap(current_ui.settings_speed[2])
    current_ui = ui()
    tap(current_ui.settings_bgm)
    current_ui = ui()
    tap(current_ui.settings_sound)
    current_ui = ui()
    tap(current_ui.settings_hint)
    current_ui = ui()
    tap(current_ui.settings_item_popup)
    current_ui = ui()
    tap(current_ui.settings_result)
    current_ui = ui()
    tap(current_ui.settings_refresh[2])
    assert(
        current_settings.auto_skip_battle == true
            and current_settings.auto_skip_result == false
            and current_settings.battle_speed == "fast"
            and current_settings.bgm == false
            and current_settings.sound == false
            and current_settings.gesture_hint == false
            and current_settings.item_popup == false
            and current_settings.full_refresh_steps == 60,
        "settings toggles did not update"
    )
    assert(fs.exists("settings.json"), "settings were not saved")

    current_ui = ui()
    tap(current_ui.settings_back)
    assert(select(2, app.debug_state()) == "home")
    current_ui = ui()
    tap(current_ui.home_primary)
    current_ui = ui()
    assert(
        current_ui.save_slots and #current_ui.save_slots == 3,
        "home continue did not open the save-slot list"
    )
    tap(current_ui.save_slots[1])
    assert(select(2, app.debug_state()) == "game")

    app.debug_enter(1, 5, 5)
    local pickup_cells = app.debug_cells()
    pickup_cells[index_of(5, 6)] = 6
    local keys_before = current_state.yk
    swipe("right")
    assert(
        not select(3, app.debug_state())
            and current_state.yk == keys_before + 1
            and pickup_cells[index_of(5, 6)] == 0,
        "item popup off did not skip the pickup banner"
    )

    current_state.lv = -1
    current_state.atk = 20
    current_state.def = 10
    current_state.hp = 1000
    current_state.gold = 0
    current_state.exp = 0
    app.debug_enter(1, 5, 5)
    local cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    local beep_before = beep_count
    local full_before = full_flushes
    swipe("right")
    current_overlay = select(3, app.debug_state())
    assert(
        not current_overlay
            and current_state.hp == 980
            and current_state.gold == 1
            and current_state.exp == 1
            and current_state.x == 6
            and current_state.y == 5
            and cells[index_of(5, 6)] == 0
            and no_gameplay_timer(),
        "auto skip without result popup did not settle directly"
    )
    assert(
        full_flushes == full_before,
        "direct auto skip used a full refresh"
    )
    assert(beep_count == beep_before, "muted auto skip still beeped")

    now = now + 1000
    on_key(left_key())
    current_ui = ui()
    tap(current_ui.home_settings)
    current_ui = ui()
    tap(current_ui.settings_result)
    assert(current_settings.auto_skip_result == true)
    current_ui = ui()
    tap(current_ui.settings_back)
    current_ui = ui()
    tap(current_ui.home_primary)
    current_ui = ui()
    tap(current_ui.save_slots[1])

    current_state.hp = 1000
    current_state.gold = 0
    current_state.exp = 0
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    swipe("right")
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "battle_result"
            and no_gameplay_timer(),
        "auto skip result popup toggle did not restore popup"
    )
    assert(current_state.hp == 1000, "auto result committed HP too early")
    assert(cells[index_of(5, 6)] == 40, "auto result removed monster early")
    on_draw()
    current_ui = ui()
    assert(
        current_ui.modal_close
            and current_ui.modal_close.w >= 52
            and current_ui.modal_close.h >= 44,
        "auto battle result has no confirm target"
    )
    press_right()
    assert(current_state.hp == 980 and current_state.gold == 1)
    assert(cells[index_of(5, 6)] == 0)

    now = now + 1000
    on_key(left_key())
    current_ui = ui()
    tap(current_ui.home_settings)
    current_ui = ui()
    tap(current_ui.settings_auto)
    assert(current_settings.auto_skip_battle == false)
    current_ui = ui()
    tap(current_ui.settings_back)
    current_ui = ui()
    tap(current_ui.home_primary)
    current_ui = ui()
    tap(current_ui.save_slots[1])

    current_state.hp = 1000
    current_state.gold = 0
    current_state.exp = 0
    current_state.atk = 20
    current_state.def = 10
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    beep_before = beep_count
    swipe("right")
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "battle"
            and timer_ms == 1000,
        "fast battle speed or normal battle was lost"
    )
    assert(beep_count == beep_before, "muted battle still beeped")
    press_right()
    assert(select(3, app.debug_state()).phase == "victory")
    press_right()
    assert(select(3, app.debug_state()).phase == "reward")
    press_right()
    assert(current_state.hp == 980 and cells[index_of(5, 6)] == 0)

    now = now + 1000
    on_key(left_key())
    local exits_before = exit_calls
    now = now + 1000
    on_key(left_key())
    assert(
        exit_calls == exits_before + 1,
        "home left key did not exit the app"
    )
end

local function check_battle_and_notice()
    local current_state = start_game()
    current_state.hp = 1000
    current_state.atk = 20
    current_state.def = 10
    current_state.gold = 0
    current_state.exp = 0
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    local cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    local current_ui = ui()
    swipe("right")
    local _, _, current_overlay = app.debug_state()
    assert(
        current_overlay
            and current_overlay.kind == "battle"
            and current_overlay.phase == "hero"
            and current_overlay.monster_hp == 50
            and current_overlay.hero_hp == 1000,
        "battle did not open at full monster HP"
    )
    current_ui = ui()
    assert(
        current_ui.modal
            and current_ui.battle_cards
            and #current_ui.battle_cards == 2
            and current_ui.battle_log,
        "battle layout is incomplete"
    )
    assert(timer_ms == 1200, "battle timer interval mismatch")
    if W > H then
        assert(last_keys[1] == "跳过" and last_keys[2] == "—")
    else
        assert(last_keys[1] == "—" and last_keys[2] == "跳过")
    end
    assert(current_state.hp == 1000, "battle changed HP immediately")
    assert(current_state.gold == 0 and current_state.exp == 0)
    assert(cells[index_of(5, 6)] == 40, "monster was cleared immediately")

    local flushes_before = flushes
    on_timer()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.monster_hp == 31
            and current_overlay.phase == "monster"
            and current_overlay.hero_hp == 1000,
        "hero attack step mismatch"
    )
    assert(
        last_flush
            and last_flush.mode == "fast"
            and last_flush.w
            and flushes - flushes_before == 1,
        "battle tick should use one combined fast refresh"
    )
    on_timer()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.monster_hp == 31
            and current_overlay.phase == "hero"
            and current_overlay.hero_hp == 990
            and current_overlay.round == 2,
        "monster counterattack step mismatch"
    )
    on_timer()
    on_timer()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.monster_hp == 12
            and current_overlay.phase == "hero"
            and current_overlay.hero_hp == 980,
        "second battle round mismatch"
    )
    on_timer()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "victory"
            and current_overlay.monster_hp == 0
            and current_overlay.hero_hp == 980,
        "battle did not enter victory chest"
    )
    assert(no_gameplay_timer(), "victory did not stop battle timer")
    assert(current_state.hp == 1000, "victory committed HP too early")
    assert(cells[index_of(5, 6)] == 40, "victory cleared monster too early")
    on_draw()
    current_ui = ui()
    assert(
        current_ui.modal_primary
            and current_ui.modal_primary.w >= 52
            and current_ui.modal_primary.h >= 44,
        "battle continue target is too small"
    )
    assert(
        current_ui.modal.h <= 430,
        "victory card was not compact"
    )

    press_right()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "reward",
        "victory chest did not advance to rewards"
    )
    on_draw()
    current_ui = ui()
    assert(
        current_ui.modal.h <= 430,
        "reward card was not compact"
    )
    local pages_before = page_flushes
    local full_before = full_flushes
    flush_history = {}
    press_right()
    assert(
        page_flushes == pages_before and full_flushes == full_before,
        "closing battle rewards used a full-page refresh"
    )
    for _, entry in ipairs(flush_history) do
        if entry.mode == "page" then
            assert(
                entry.w and entry.h <= 460,
                "battle reward close refreshed a large region"
            )
        else
            assert(
                entry.mode == "fast",
                "battle reward close used an unexpected refresh mode"
            )
        end
    end
    assert(current_state.hp == 980)
    assert(current_state.gold == 1 and current_state.exp == 1)
    assert(current_state.x == 6 and current_state.y == 5)
    assert(cells[index_of(5, 6)] == 0)
    assert(not select(3, app.debug_state()))

    current_state = start_game()
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 6
    local keys_before = current_state.yk
    current_ui = ui()
    pages_before = page_flushes
    full_before = full_flushes
    swipe("right")
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "notice"
            and current_overlay.text:find("黄钥匙", 1, true),
        "item pickup banner did not open"
    )
    assert(
        page_flushes == pages_before and full_flushes == full_before,
        "item pickup popup used a full-page refresh"
    )
    assert(
        last_flush
            and last_flush.mode == "page"
            and last_flush.w,
        "item pickup popup did not use a bounded page refresh"
    )
    assert(current_state.yk == keys_before + 1)
    assert(cells[index_of(5, 6)] == 0)
    assert(no_gameplay_timer())
    on_draw()
    current_ui = ui()
    assert(
        current_ui.modal_close
            and current_ui.modal_close.w >= 52
            and current_ui.modal_close.h >= 44,
        "notice close target is too small"
    )
    pages_before = page_flushes
    full_before = full_flushes
    flush_history = {}
    press_right()
    assert(
        page_flushes == pages_before and full_flushes == full_before,
        "closing item pickup popup used a full-page refresh"
    )
    local key_strip_flush = false
    assert(
        #flush_history <= 6,
        "closing item pickup popup used too many refreshes"
    )
    for _, entry in ipairs(flush_history) do
        if entry.mode == "page" then
            assert(
                entry.w and entry.h <= 260,
                "item popup close refreshed a large region"
            )
            if entry.h <= 50 then
                key_strip_flush = true
            end
        else
            assert(
                entry.mode == "fast",
                "item popup close used an unexpected refresh mode"
            )
        end
    end
    assert(
        key_strip_flush,
        "closing key popup did not limit the HUD refresh to the key strip"
    )
    assert(not select(3, app.debug_state()))

    current_state = start_game()
    current_state.atk = 20
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    current_ui = ui()
    swipe("right")
    assert(timer_ms == 1200)
    on_exit()
    assert(timer_ms == 0, "exit did not stop the battle timer")
    assert(current_state.hp == 1000, "exit committed battle damage")
    assert(cells[index_of(5, 6)] == 40, "exit removed the monster")

    current_state = start_game()
    current_state.atk = 20
    current_state.lv = 100
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    current_ui = ui()
    swipe("right")
    local original_random = math.random
    math.random = function()
        return 0
    end
    on_timer()
    math.random = original_random
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.monster_hp == 12
            and current_overlay.last_critical == true,
        "critical attack did not double damage"
    )
    on_exit()

    current_state = start_game()
    current_state.atk = 20
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    current_ui = ui()
    swipe("right")
    current_ui = ui()
    assert(
        current_ui.battle_skip
            and current_ui.battle_skip.w >= 52
            and current_ui.battle_skip.h >= 44,
        "battle skip target is missing or too small"
    )
    tap(current_ui.battle_skip)
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "victory"
            and current_overlay.monster_hp == 0
            and current_overlay.hero_hp == 980,
        "skip button did not finish the remaining rounds"
    )
    assert(no_gameplay_timer(), "skip did not stop the battle timer")
    assert(current_state.hp == 1000, "skip committed HP too early")
    assert(cells[index_of(5, 6)] == 40, "skip removed the monster")
    press_right()
    assert(select(3, app.debug_state()).phase == "reward")
    press_right()
    assert(current_state.hp == 980 and current_state.gold == 1)
    assert(cells[index_of(5, 6)] == 0)

    current_state = start_game()
    current_state.atk = 20
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    swipe("right")
    current_ui = ui()
    local skip_x = current_ui.battle_skip.x + current_ui.battle_skip.w / 2
    local skip_y = current_ui.battle_skip.y + current_ui.battle_skip.h / 2
    on_touch("down", skip_x, skip_y)
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "victory" and no_gameplay_timer(),
        "battle skip did not activate on touch down"
    )
    for _ = 1, 5 do
        on_timer()
    end
    on_touch("up", skip_x, skip_y)
    assert(
        select(3, app.debug_state()).phase == "victory"
            and no_gameplay_timer(),
        "battle skip touch race changed the result"
    )
    on_exit()

    current_state = start_game()
    current_state.atk = 20
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    swipe("right")
    assert(timer_ms == 1200)
    local hp_before_pause = select(3, app.debug_state()).monster_hp
    now = now + 400
    on_touch("down", 12, 12)
    on_timer()
    assert(
        select(3, app.debug_state()).monster_hp == hp_before_pause,
        "touching the battle screen did not pause battle ticks"
    )
    on_touch("up", 12, 12)
    on_timer()
    assert(
        select(3, app.debug_state()).monster_hp < hp_before_pause,
        "lifting off the battle screen did not resume battle ticks"
    )
    current_ui = ui()
    local edge_x = current_ui.battle_skip.x - 18
    local edge_y = current_ui.battle_skip.y + current_ui.battle_skip.h / 2
    on_touch("down", edge_x, edge_y)
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "victory" and no_gameplay_timer(),
        "expanded battle skip target did not work"
    )
    on_touch("up", edge_x, edge_y)
    on_exit()

    current_state = start_game()
    current_state.atk = 20
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    swipe("right")
    current_ui = ui()
    on_touch(
        "up",
        current_ui.battle_skip.x + current_ui.battle_skip.w / 2,
        current_ui.battle_skip.y + current_ui.battle_skip.h / 2
    )
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "victory" and no_gameplay_timer(),
        "up-only touch path did not skip battle"
    )
    on_exit()

    current_state = start_game()
    current_state.atk = 20
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    current_ui = ui()
    swipe("right")
    press_right()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "victory",
        "physical right key did not skip battle"
    )
    on_exit()
end

local function check_single_step_and_autopath()
    local current_state = start_game()
    assert(
        drag_mode_state == false,
        "single-step movement must keep drag mode disabled"
    )
    text_history = {}
    on_draw()
    assert(
        not find_text("最近消息"),
        "duplicate recent-message card is still drawn"
    )
    assert(
        find_text("当前提示")
            and not all_text():find("常驻提示", 1, true),
        "inspector heading should use user-facing copy"
    )

    app.debug_enter(1, 5, 5)
    local cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    local flushes_before = flushes
    local full_before = full_flushes
    local pages_before = page_flushes
    local calls_before = calls
    on_touch("down", 20, 20)
    for step = 1, 8 do
        on_touch("move", 20 + step * 12, 20)
    end
    assert(
        current_state.x == 5,
        "raw move events must not trigger continuous movement"
    )
    on_touch("up", 116, 20)
    assert(
        current_state.x == 6,
        "a slow swipe should move exactly one tile"
    )
    assert(
        calls - calls_before < 500,
        "normal move redrew the whole screen"
    )
    assert(
        flushes - flushes_before == 1,
        "normal move should flush only one changed region"
    )
    assert(
        last_flush
            and last_flush.mode == "fast"
            and last_flush.w <= 130
            and last_flush.h <= 70,
        "normal move refreshed too large an area"
    )
    assert(
        full_flushes == full_before,
        "normal move triggered a full refresh"
    )
    assert(
        page_flushes == pages_before,
        "normal move triggered a page refresh"
    )

    swipe("right")
    swipe("right")
    swipe("right")
    assert(
        current_state.x == 9,
        "consecutive swipes did not move one tile each"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    on_touch("down", 20, 20)
    on_touch("up", 84, 20)
    now = now + 150
    on_touch("down", 20, 20)
    on_touch("up", 84, 20)
    now = now + 150
    on_touch("down", 20, 20)
    on_touch("up", 84, 20)
    assert(
        current_state.x == 8,
        "consecutive swipes should each move one tile"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 1
    now = now + 1000
    flush_history = {}
    swipe("right")
    assert(#flush_history > 0, "first wall swipe gave no feedback")
    pages_before = page_flushes
    swipe("right")
    swipe("right")
    assert(current_state.x == 5, "wall swipe moved unexpectedly")
    assert(
        page_flushes == pages_before,
        "repeated wall swipes refreshed the message panel again"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    on_swipe(-1)
    now = now + 150
    on_swipe(-1)
    now = now + 150
    on_swipe(-1)
    assert(
        current_state.x == 8,
        "smooth system swipes were blocked after the previous move"
    )

    app.debug_enter(1, 5, 5)
    now = now + 1000
    on_touch("down", 20, 20)
    on_touch("up", 84, 20)
    now = now + 40
    on_swipe(-1)
    assert(
        current_state.x == 6,
        "duplicate system callback moved a second tile"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    cells[index_of(5, 6)] = 1
    local current_ui = ui()
    local wall_x = current_ui.board.x + 6 * STRIDE + CELL / 2
    local wall_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    flush_history = {}
    on_touch("down", wall_x, wall_y)
    on_touch("up", wall_x, wall_y)
    assert(
        current_state.x == 5,
        "wall tap moved the hero"
    )
    local inspect_page = false
    for _, entry in ipairs(flush_history) do
        if entry.mode == "page" then
            inspect_page = true
            assert(
                entry.w and entry.h <= 260,
                "tile inspect refreshed the full inspector panel"
            )
        end
    end
    assert(
        inspect_page,
        "wall tap did not use the inspector content region"
    )

    app.debug_enter(5, 5, 5)
    current_state.flags.emblem = true
    current_state.atk = 37
    current_state.def = 34
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 63
    cells[index_of(5, 7)] = 1
    now = now + 1000
    current_ui = ui()
    local monster_x = current_ui.board.x + 6 * STRIDE + CELL / 2
    local wall_x = current_ui.board.x + 7 * STRIDE + CELL / 2
    local row_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    flush_history = {}
    on_touch("down", monster_x, row_y)
    on_touch("up", monster_x, row_y)
    local tall_inspector_flush
    for _, entry in ipairs(flush_history) do
        if entry.mode == "page" and entry.w and entry.h then
            tall_inspector_flush = entry
        end
    end
    assert(
        tall_inspector_flush,
        "monster selection did not flush the inspector content"
    )
    flush_history = {}
    on_touch("down", wall_x, row_y)
    on_touch("up", wall_x, row_y)
    local short_inspector_flush
    for _, entry in ipairs(flush_history) do
        if entry.mode == "page" and entry.w and entry.h then
            short_inspector_flush = entry
        end
    end
    assert(
        short_inspector_flush,
        "short inspector content did not flush"
    )
    assert(
        short_inspector_flush.x == tall_inspector_flush.x
            and short_inspector_flush.y
                <= tall_inspector_flush.y
            and short_inspector_flush.y + short_inspector_flush.h
                >= tall_inspector_flush.y + tall_inspector_flush.h,
        "shorter inspector content left stale monster area behind"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    local target_x = current_ui.board.x + 8 * STRIDE + CELL / 2
    local target_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    flush_history = {}
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(
        current_state.x == 5 and timer_ms == 1,
        "the first floor tap must schedule a step walk"
    )
    assert(
        #flush_history == 0,
        "starting a floor walk flushed the inspector"
    )
    now = now + 200
    flush_history = {}
    pages_before = page_flushes
    full_before = full_flushes
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(
        current_state.x == 8 and current_state.y == 5,
        "double tap did not phase-walk to the reachable cell"
    )
    assert(
        no_gameplay_timer(),
        "double tap did not cancel the pending step walk"
    )
    assert(
        page_flushes == pages_before and full_flushes == full_before,
        "double-tap pathfinding used a page or full refresh"
    )
    local small_flushes = 0
    for _, entry in ipairs(flush_history) do
        assert(
            entry.mode == "fast",
            "auto path refreshed a non-fast region"
        )
        if entry.w and entry.w <= 66 and entry.h <= 66 then
            small_flushes = small_flushes + 1
        end
    end
    assert(
        small_flushes >= 2,
        "auto path did not refresh the old and new cells separately"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(
        current_state.x == 5 and timer_ms == 1,
        "single tap did not schedule immediate walking"
    )
    now = now + 400
    flush_history = {}
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(
        current_state.x == 8 and no_gameplay_timer(),
        "double tap after 400ms did not teleport cleanly"
    )
    local teleport_small_flushes = 0
    for _, entry in ipairs(flush_history) do
        if entry.mode == "fast"
            and entry.w and entry.w <= 66 and entry.h <= 66 then
            teleport_small_flushes = teleport_small_flushes + 1
        end
    end
    assert(
        teleport_small_flushes == 2,
        "double tap moved before teleporting"
    )
    assert(
        not all_text():find("自动寻路中，请稍后再试。", 1, true),
        "double tap after walk start was treated as ignored input"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    now = now + 600
    on_timer()
    assert(
        current_state.x == 7 and timer_ms == 900,
        "late-double-tap regression setup did not start the walk"
    )
    now = now + 1000
    text_history = {}
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(
        current_state.x == 8 and no_gameplay_timer(),
        "same-target tap during walk did not teleport"
    )
    assert(
        not all_text():find("自动寻路中，请稍后再试。", 1, true),
        "late same-target tap was treated as ignored input"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 2, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    current_ui = ui()
    target_x = current_ui.board.x + 8 * STRIDE + CELL / 2
    target_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    local retarget_x = current_ui.board.x + 2 * STRIDE + CELL / 2
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    now = now + 600
    on_timer()
    assert(
        current_state.x == 7 and timer_ms == 900,
        "retarget test setup did not start walking"
    )
    text_history = {}
    on_touch("down", retarget_x, target_y)
    on_touch("up", retarget_x, target_y)
    assert(
        current_state.x == 7 and timer_ms == 1,
        "tapping another empty tile did not retarget the walk"
    )
    assert(
        not all_text():find("自动寻路中，请稍后再试。", 1, true),
        "retarget tap was treated as ignored input"
    )
    now = now + 600
    on_timer()
    assert(
        current_state.x == 5 and timer_ms == 900,
        "retargeted walk did not follow the new path"
    )
    on_touch("down", retarget_x, target_y)
    on_touch("up", retarget_x, target_y)
    assert(
        current_state.x == 2 and no_gameplay_timer(),
        "second tap on retargeted destination did not teleport"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 2, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    current_ui = ui()
    target_x = current_ui.board.x + 8 * STRIDE + CELL / 2
    target_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    retarget_x = current_ui.board.x + 2 * STRIDE + CELL / 2
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    now = now + 600
    on_timer()
    text_history = {}
    on_touch("down", retarget_x, target_y)
    on_touch("move", retarget_x + 32, target_y)
    on_touch("up", retarget_x + 64, target_y)
    assert(
        current_state.x == 7 and timer_ms == 900,
        "swiping during walk should not retarget it"
    )
    assert(
        all_text():find("自动寻路中，请稍后再试。", 1, true),
        "swipe during walk did not show the retry hint"
    )
    on_key(right_key())

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    for row = 0, GRID - 1 do
        cells[index_of(row, 6)] = 1
    end
    now = now + 1000
    current_ui = ui()
    target_x = current_ui.board.x + 8 * STRIDE + CELL / 2
    target_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    now = now + 200
    pages_before = page_flushes
    full_before = full_flushes
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(
        current_state.x == 5 and current_state.y == 5,
        "double tap crossed a wall"
    )
    assert(
        page_flushes == pages_before and full_flushes == full_before,
        "failed auto path used a page or full refresh"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 9 do
        cells[index_of(5, column)] = 0
    end
    cells[index_of(5, 8)] = 6
    now = now + 1000
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    now = now + 200
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(
        current_state.x == 5,
        "double tap moved onto a non-empty tile"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for index = 1, #cells do
        cells[index] = 0
    end
    cells[index_of(0, 0)] = 13
    now = now + 1000
    current_ui = ui()
    local stair_x = current_ui.board.x + CELL / 2
    local stair_y = current_ui.board.y + CELL / 2
    on_touch("down", stair_x, stair_y)
    on_touch("up", stair_x, stair_y)
    now = now + 200
    on_touch("down", stair_x, stair_y)
    on_touch("up", stair_x, stair_y)
    assert(
        current_state.floor == 2,
        "double tap did not use the upstairs"
    )

    app.debug_enter(2, 5, 5)
    cells = app.debug_cells()
    for index = 1, #cells do
        cells[index] = 0
    end
    cells[index_of(0, 0)] = 14
    now = now + 1000
    current_ui = ui()
    stair_x = current_ui.board.x + CELL / 2
    stair_y = current_ui.board.y + CELL / 2
    on_touch("down", stair_x, stair_y)
    on_touch("up", stair_x, stair_y)
    now = now + 200
    on_touch("down", stair_x, stair_y)
    on_touch("up", stair_x, stair_y)
    assert(
        current_state.floor == 1,
        "double tap did not use the downstairs"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 3, 9 do
        cells[index_of(5, column)] = 0
    end
    cells[index_of(5, 2)] = 1
    now = now + 1000
    current_ui = ui()
    target_x = current_ui.board.x + 8 * STRIDE + CELL / 2
    target_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(
        current_state.x == 5 and timer_ms == 1,
        "single floor tap did not start step walking"
    )
    flush_history = {}
    on_timer()
    assert(
        timer_ms == 900 and current_state.x == 7,
        "walk did not advance the first two-cell batch"
    )
    on_timer()
    assert(
        timer_ms == 900 and current_state.x == 8,
        "walk did not finish the remaining cell"
    )
    on_timer()
    assert(
        no_gameplay_timer() and current_state.x == 8,
        "step walk did not stop at the target"
    )
    local walk_fast = 0
    for _, entry in ipairs(flush_history) do
        if entry.mode == "fast" then
            walk_fast = walk_fast + 1
            if entry.h <= 70 then
                assert(
                    entry.w and entry.w <= 190,
                    "batched walk refresh exceeded two-cell bounds"
                )
            else
                assert(
                    entry.h <= 200,
                    "walk hint refresh exceeded the inspector region"
                )
            end
        elseif entry.mode == "page" then
            assert(
                entry.w and entry.h <= 200,
                string.format(
                    "walk message refresh exceeded the inspector content region: %sx%s",
                    tostring(entry.w),
                    tostring(entry.h)
                )
            )
        else
            assert(
                entry.mode == "full",
                "step walk used a page refresh"
            )
        end
    end
    assert(
        walk_fast == 3,
        "batched walk should flush once for the hint and each batch"
    )
    on_timer()
    assert(
        current_state.x == 8,
        "finished walk kept moving"
    )
    local x_after_walk = current_state.x
    on_swipe(-1)
    assert(
        current_state.x == x_after_walk + 1 and current_state.y == 5,
        "finished walk should not leave a post-walk input lock"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 3, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    current_ui = ui()
    target_x = current_ui.board.x + 8 * STRIDE + CELL / 2
    target_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    local other_x = current_ui.board.x + 2 * STRIDE + CELL / 2
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    text_history = {}
    on_timer()
    assert(
        current_state.x == 7 and timer_ms == 900,
        "walk did not start stepping before hint test"
    )
    assert(
        all_text():find("自动寻路中，请稍候…", 1, true),
        "walk did not show the progress hint"
    )
    now = now + 1200
    local flushes_before_busy = flushes
    on_swipe(-1)
    assert(
        current_state.x == 7 and timer_ms == 900,
        "swipe during walk should be ignored"
    )
    assert(
        all_text():find("自动寻路中，请稍后再试。", 1, true),
        "swipe during walk did not show the retry hint"
    )
    assert(
        flushes == flushes_before_busy + 1,
        "busy swipe refreshed more than the hint area"
    )
    on_touch("down", other_x, target_y)
    on_touch("move", other_x + 20, target_y)
    assert(
        current_state.x == 7
            and timer_ms == 900
            and flushes == flushes_before_busy + 1,
        "touch during walk should be ignored without another refresh"
    )
    on_timer()
    assert(
        current_state.x == 8 and timer_ms == 900,
        "walk did not finish the batch after ignored gestures"
    )
    text_history = {}
    on_timer()
    assert(
        current_state.x == 8 and no_gameplay_timer(),
        "walk did not finalize after the drain interval"
    )
    assert(
        not all_text():find("自动寻路", 1, true),
        "walk hint did not clear after finishing"
    )
    local x_after_busy_walk = current_state.x
    on_touch("up", other_x + 20, target_y)
    assert(
        current_state.x == x_after_busy_walk,
        "touch that began during the walk should stay ignored"
    )
    on_swipe(-1)
    assert(
        current_state.x == x_after_busy_walk,
        "system swipe from the ignored walk touch should stay ignored"
    )
    on_swipe(-1)
    assert(
        current_state.x == x_after_busy_walk + 1,
        "input did not resume after the in-walk touch ended"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for index = 1, #cells do
        cells[index] = 0
    end
    cells[index_of(2, 5)] = 13
    now = now + 1000
    current_ui = ui()
    stair_x = current_ui.board.x + 5 * STRIDE + CELL / 2
    stair_y = current_ui.board.y + 2 * STRIDE + CELL / 2
    on_touch("down", stair_x, stair_y)
    on_touch("up", stair_x, stair_y)
    assert(
        current_state.floor == 1
            and current_state.x == 5
            and current_state.y == 5
            and timer_ms == 1,
        "single stair tap did not start step walking"
    )
    on_timer()
    assert(
        current_state.floor == 1
            and current_state.y == 3
            and timer_ms == 900,
        "stair walk first batch mismatch"
    )
    on_timer()
    assert(
        current_state.floor == 2 and timer_ms == 900,
        "stair walk did not enter the next floor"
    )
    on_timer()
    assert(
        current_state.floor == 2 and no_gameplay_timer(),
        "stair walk did not finalize after the drain interval"
    )

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 3, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    current_ui = ui()
    target_x = current_ui.board.x + 8 * STRIDE + CELL / 2
    target_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    assert(timer_ms == 1, "walk setup failed")
    now = now + 150
    on_swipe(-1)
    assert(
        current_state.x == 5 and timer_ms == 1,
        "swipe during walk was not ignored"
    )
    on_timer()
    assert(
        current_state.x == 7 and timer_ms == 900,
        "ignored swipe disturbed the walk"
    )
    on_key(right_key())
    assert(current_state.x == 7 and no_gameplay_timer())

    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 3, 9 do
        cells[index_of(5, column)] = 0
    end
    now = now + 1000
    current_ui = ui()
    target_x = current_ui.board.x + 8 * STRIDE + CELL / 2
    target_y = current_ui.board.y + 5 * STRIDE + CELL / 2
    on_touch("down", target_x, target_y)
    on_touch("up", target_x, target_y)
    local right_index = right_key() == 0 and 1 or 2
    local left_index = left_key() == 0 and 1 or 2
    assert(
        timer_ms == 1
            and last_keys[right_index] == "取消"
            and last_keys[left_index] == "返回",
        "walking did not relabel the right soft key as cancel"
    )
    on_timer()
    assert(
        current_state.x == 7
            and timer_ms == 900
            and last_keys[right_index] == "取消",
        "walking batch lost the cancel label"
    )
    on_key(right_key())
    assert(
        current_state.x == 7
            and no_gameplay_timer()
            and select(2, app.debug_state()) == "game"
            and not select(3, app.debug_state())
            and last_keys[right_index] == "菜单",
        "right soft key did not cancel the walk without opening menu"
    )
    on_timer()
    assert(
        current_state.x == 7,
        "right-key cancelled walk kept moving"
    )

    current_state = start_game()
    local current_settings = app.debug_settings()
    current_settings.full_refresh_steps = 30
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    for column = 4, 6 do
        cells[index_of(5, column)] = 0
    end
    local function alternate_swipes(count)
        for _ = 1, count do
            swipe(current_state.x == 5 and "left" or "right")
        end
    end
    local function swipe_until_full()
        local before = full_flushes
        while full_flushes == before do
            alternate_swipes(1)
        end
    end
    now = now + 1000
    swipe_until_full()
    full_before = full_flushes
    alternate_swipes(29)
    assert(
        full_flushes == full_before,
        "full refresh fired before the configured 30 steps"
    )
    alternate_swipes(1)
    assert(
        full_flushes == full_before + 1,
        "full refresh did not honor the 30-step setting"
    )
    current_settings.full_refresh_steps = 60
    full_before = full_flushes
    alternate_swipes(59)
    assert(
        full_flushes == full_before,
        "full refresh fired before the configured 60 steps"
    )
    alternate_swipes(1)
    assert(
        full_flushes == full_before + 1,
        "full refresh did not honor the 60-step setting"
    )
    current_settings.full_refresh_steps = 30
    on_exit()
    assert(drag_mode_state == false, "exit left drag mode enabled")
end

local function check_manual_save_and_load()
    local current_state = start_game()
    app.debug_enter(5, 5, 5)
    local cells = app.debug_cells()
    cells[index_of(5, 6)] = 0

    local original_encode = json.encode
    local original_decode = json.decode
    local snapshots = {}
    local next_snapshot = 0
    local function deep_copy(value)
        if type(value) ~= "table" then
            return value
        end
        local result = {}
        for key, item in pairs(value) do
            result[key] = deep_copy(item)
        end
        return result
    end
    json.encode = function(value)
        next_snapshot = next_snapshot + 1
        local key = "snapshot:" .. next_snapshot
        snapshots[key] = deep_copy(value)
        return key
    end
    json.decode = function(raw)
        local value = snapshots[raw]
        if value then
            return deep_copy(value)
        end
        return nil
    end

    now = now + 1000
    text_history = {}
    press_right()
    local _, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "menu"
            and all_text():find("保存游戏", 1, true)
            and all_text():find("加载游戏", 1, true)
            and all_text():find(
                "当前进度自动保存 · 存档 1/2 手动保存",
                1,
                true
            ),
        "game menu labels or layout are wrong"
    )
    local current_ui = ui()
    current_state.hp = 4321
    current_state.atk = 77
    current_state.def = 66
    current_state.gold = 321
    current_state.exp = 123
    current_state.time = 456000
    current_state.yk = 7
    text_history = {}
    tap(current_ui.menu_buttons[1])
    _, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "saves"
            and current_overlay.mode == "save",
        "保存游戏 did not open the save-slot list"
    )
    current_ui = ui()
    assert(
        current_ui.save_slots
            and #current_ui.save_slots == 3
            and current_ui.save_slots[1].h >= 44
            and current_ui.saves_close.h >= 44
            and current_ui.save_slots[1].y
                + current_ui.save_slots[1].h
                < current_ui.save_divider_y
            and current_ui.save_divider_y
                < current_ui.save_heading_y
            and current_ui.save_heading_y
                < current_ui.save_slots[2].y
            and current_ui.save_slots[2].y
                + current_ui.save_slots[2].h
                < current_ui.save_slots[3].y
            and current_ui.save_slots[3].y
                + current_ui.save_slots[3].h
                < current_ui.saves_close.y,
        "save list is missing sections, spacing, or touch targets"
    )
    local save_text = all_text()
    assert(
        find_text("当前进度")
            and find_text("自动保存")
            and find_text("存档")
            and find_text("手动保存")
            and find_text("存档 1")
            and find_text("存档 2")
            and save_text:find("尚无存档", 1, true)
            and not save_text:find("槽位", 1, true)
            and not save_text:find("快照", 1, true)
            and save_text:find("第 5 层", 1, true)
            and save_text:find("用时 07:36", 1, true)
            and save_text:find("生命 4321", 1, true)
            and save_text:find("攻击 77", 1, true)
            and save_text:find("防御 66", 1, true),
        "save list missing sections, labels, or metadata"
    )

    tap(current_ui.save_slots[1])
    local _, _, note_overlay = app.debug_state()
    assert(
        not fs.exists("slot2.json")
            and note_overlay
            and note_overlay.kind == "saves"
            and note_overlay.note:find("自动保存", 1, true)
            and note_overlay.note:find("存档 1", 1, true)
            and note_overlay.note:find("存档 2", 1, true),
        "current progress accepted a manual save"
    )
    current_ui = ui()
    tap(current_ui.save_slots[2])
    assert(fs.exists("slot2.json"), "slot 2 save was not written")
    assert(
        fs.exists("slot2.json.meta"),
        "slot 2 summary cache was not written"
    )
    _, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and all_text():find("已保存到存档 1。", 1, true),
        "saving to save 1 did not return to the game or show status"
    )

    current_state.hp = 2222
    current_state.atk = 55
    current_state.def = 44
    current_state.gold = 111
    current_state.exp = 222
    current_state.time = 600000
    current_state.yk = 2
    cells[index_of(5, 6)] = 63
    now = now + 1000
    press_right()
    current_ui = ui()
    tap(current_ui.menu_buttons[1])
    current_ui = ui()
    tap(current_ui.save_slots[3])
    assert(fs.exists("slot3.json"), "slot 3 save was not written")
    assert(
        fs.exists("slot3.json.meta"),
        "slot 3 summary cache was not written"
    )

    current_state.hp = 1
    current_state.gold = 0
    current_state.time = 1000
    app.debug_enter(9, 0, 0)
    now = now + 1000
    press_right()
    current_ui = ui()
    text_history = {}
    tap(current_ui.menu_buttons[2])
    local load_text = all_text()
    assert(
        find_text("加载游戏")
            and find_text("当前进度")
            and find_text("存档 1")
            and find_text("存档 2")
            and not load_text:find("槽位", 1, true)
            and not load_text:find("快照", 1, true),
        "load list wording still uses old slot terminology"
    )
    _, current_screen, current_overlay = app.debug_state()
    assert(
        current_overlay
            and current_overlay.kind == "saves"
            and current_overlay.mode == "load",
        "加载游戏 did not open the save list"
    )
    current_ui = ui()
    tap(current_ui.save_slots[1])
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.floor == 9
            and current_state.hp == 1,
        "loading slot 1 did not resume the autosave directly"
    )

    now = now + 1000
    press_right()
    current_ui = ui()
    tap(current_ui.menu_buttons[2])
    current_ui = ui()
    tap(current_ui.save_slots[2])
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.hp == 4321
            and current_state.atk == 77
            and current_state.def == 66
            and current_state.gold == 321
            and current_state.exp == 123
            and current_state.time == 456000
            and current_state.yk == 7
            and current_state.floor == 5
            and current_state.x == 5
            and current_state.y == 5
            and app.debug_cells()[index_of(5, 6)] == 0
            and all_text():find(
                "已将存档 1 载入为当前进度。",
                1,
                true
            ),
        "loading slot 2 did not copy its snapshot into slot 1"
    )
    assert(
        json.decode(fs.read("save.json")).hp == 4321
            and json.decode(fs.read("slot2.json")).hp == 4321
            and json.decode(fs.read("slot3.json")).hp == 2222,
        "slot copy/load mutated the wrong save file"
    )

    now = now + 1000
    press_right()
    current_ui = ui()
    tap(current_ui.menu_buttons[2])
    current_ui = ui()
    tap(current_ui.save_slots[3])
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.hp == 2222
            and current_state.floor == 5
            and app.debug_cells()[index_of(5, 6)] == 63
            and all_text():find(
                "已将存档 2 载入为当前进度。",
                1,
                true
            ),
        "loading slot 3 did not copy its snapshot into slot 1"
    )

    fs.remove("slot3.json")
    now = now + 1000
    press_right()
    current_ui = ui()
    tap(current_ui.menu_buttons[2])
    current_ui = ui()
    tap(current_ui.save_slots[3])
    local _, _, empty_overlay = app.debug_state()
    assert(
        empty_overlay
            and empty_overlay.kind == "saves"
            and empty_overlay.note:find("存档 2", 1, true)
            and empty_overlay.note:find("还没有保存进度", 1, true),
        "empty save did not show a note"
    )
    current_ui = ui()
    tap(current_ui.saves_close)
    assert(
        select(3, app.debug_state()) == nil,
        "save-list close button did not return to the game"
    )

    now = now + 1000
    on_key(left_key())
    text_history = {}
    on_draw()
    current_screen = select(2, app.debug_state())
    assert(
        current_screen == "home",
        "left key did not return to the title page"
    )
    current_ui = ui()
    assert(
        not current_ui.home_load
            and all_text():find("继续游戏", 1, true)
            and not all_text():find("读取存档", 1, true),
        "home still has a separate load button"
    )
    tap(current_ui.home_primary)
    _, current_screen, current_overlay = app.debug_state()
    assert(
        current_screen == "home"
            and current_overlay
            and current_overlay.kind == "saves"
            and current_overlay.mode == "load",
        "home 继续游戏 did not open the save list"
    )
    current_ui = ui()
    tap(current_ui.save_slots[1])
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.hp == 2222
            and current_state.floor == 5,
        "home save list did not load slot 1"
    )

    json.encode = original_encode
    json.decode = original_decode
    fs.remove("slot2.json")
    fs.remove("slot3.json")
    fs.remove("slot2.json.meta")
    fs.remove("slot3.json.meta")
    fs.remove("save.json")
end

local function check_dialogue_skip()
    on_init()
    on_draw()
    now = now + 1000
    on_key(right_key())
    local current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "dialogue"
            and current_overlay.index == 1
            and #current_overlay.pages == 4
            and current_overlay.pages[1].speaker == "n",
        "opening narration did not open before intro"
    )
    local opening_text = ""
    for _, page in ipairs(current_overlay.pages) do
        opening_text = opening_text .. page.text .. "\n"
    end
    for _, phrase in ipairs({
        "这是一个很古老的故事",
        "在遥远的西方大地上",
        "抢走了国王唯一的女儿",
        "他便将王位让给他",
        "可一点儿线索都没有找到",
        "第三十一天",
        "却没有一个人可以回来",
        "而我们的故事，便是从这里开始……",
    }) do
        assert(
            opening_text:find(phrase, 1, true),
            "opening narration is missing: " .. phrase
        )
    end
    on_draw()
    if W > H then
        assert(
            last_keys[1] == "继续" and last_keys[2] == "跳过",
            "landscape dialogue keys should be continue / skip"
        )
    else
        assert(
            last_keys[1] == "跳过" and last_keys[2] == "继续",
            "portrait dialogue keys should be skip / continue"
        )
    end
    local current_ui = ui()
    assert(
        current_ui.modal
            and current_ui.modal.x == 0
            and current_ui.modal.y == 0
            and current_ui.modal.w == W
            and current_ui.modal.h == H
            and not current_ui.modal_secondary
            and not current_ui.modal_primary,
        "opening narration is not full screen"
    )
    tap(current_ui.modal)
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "dialogue"
            and current_overlay.fullscreen == true
            and current_overlay.index == 2,
        "tapping the full-screen opening did not advance one page"
    )
    press_right()
    assert(
        select(3, app.debug_state()).index == 3,
        "opening page 3 did not open"
    )
    press_right()
    assert(
        select(3, app.debug_state()).index == 4,
        "opening page 4 did not open"
    )
    press_right()
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and not current_state.flags.intro_done
            and current_state.yk == 0
            and current_state.time == 0
            and no_gameplay_timer()
            and current_state.x == 5
            and current_state.y == 10,
        "opening completion did not stop on the lower prologue cell"
    )
    assert(
        last_keys[1] ~= "—" and last_keys[2] ~= "—",
        "game soft keys were not restored after the opening"
    )
    local cells = app.debug_cells()
    assert(
        cells[index_of(8, 5)] == 24
            and cells[index_of(10, 5)] == 0,
        "fairy was not placed one cell above the front tile"
    )
    swipe("up")
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.x == 5
            and current_state.y == 9,
        "first move did not stop in front of the fairy"
    )
    swipe("up")
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "dialogue"
            and not current_overlay.fullscreen
            and current_overlay.index == 1
            and not current_state.flags.intro_done
            and current_state.yk == 0
            and current_state.x == 5
            and current_state.y == 9,
        "second upward swipe did not trigger the fairy dialogue"
    )
    now = now + 1000
    on_key(left_key())
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.flags.intro_done
            and current_state.yk == 1
            and current_state.bk == 1
            and current_state.rk == 1
            and current_state.time == 0,
        "intro skip did not run the story callback"
    )
    cells = app.debug_cells()
    assert(
        cells[index_of(8, 5)] == 0
            and cells[index_of(8, 4)] == 24,
        "fairy did not move away after the intro dialogue"
    )

    current_state.flags.cross = true
    app.debug_enter(0, 5, 8)
    swipe("left")
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "dialogue"
            and current_overlay.index == 1,
        "fairy dialogue did not open"
    )
    now = now + 1000
    on_key(left_key())
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.flags.cross_done
            and not current_state.flags.cross,
        "physical dialogue skip did not run the story callback"
    )

    on_init()
    on_draw()
    now = now + 1000
    on_key(right_key())
    now = now + 1000
    on_key(left_key())
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and no_gameplay_timer()
            and not current_state.flags.intro_done
            and current_state.x == 5
            and current_state.y == 10,
        "skipping the opening did not stop on the lower prologue cell"
    )
    swipe("up")
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and not current_overlay
            and current_state.x == 5
            and current_state.y == 9,
        "skipping the opening did not stop in front of the fairy"
    )
    swipe("up")
    current_state, current_screen, current_overlay =
        app.debug_state()
    assert(
        current_screen == "game"
            and current_overlay
            and current_overlay.kind == "dialogue"
            and not current_overlay.fullscreen
            and current_overlay.index == 1
            and not current_state.flags.intro_done
            and no_gameplay_timer(),
        "skipping the opening did not wait for the fairy bump"
    )
    on_draw()
end

local function check_autosave_frequency()
    local current_state = start_game()
    app.debug_enter(1, 4, 5)
    local before_move = write_count
    now = now + 1000
    swipe("up")
    swipe("up")
    swipe("down")
    assert(
        current_state.x == 4 and current_state.y == 4,
        "autosave test movement failed"
    )
    assert(
        write_count == before_move,
        "ordinary movement wrote save.json"
    )

    now = now + 30001
    swipe("left")
    assert(
        write_count == before_move + 1,
        "30-second autosave did not write dirty progress"
    )

    current_state.gold = 100
    app.debug_enter(3, 5, 1)
    swipe("up")
    local shop_before = write_count
    local current_ui = ui()
    tap(current_ui.shop_options[1])
    tap(current_ui.shop_options[1])
    assert(
        write_count == shop_before,
        "shop purchase writes save on every click"
    )
    press_right()
    assert(
        write_count == shop_before + 1,
        "closing shop did not persist purchases"
    )
end

local function run_audio_timer()
    assert(timer_ms > 0, "audio timer was not scheduled")
    now = now + timer_ms
    on_timer()
end

local function assert_beep_tail(expected, message)
    assert(beep_count >= #expected, message)
    for index, frequency in ipairs(expected) do
        local entry = beep_history[
            beep_count - #expected + index
        ]
        assert(
            entry and entry.frequency == frequency,
            message
        )
    end
end

local function assert_beeps_after_page(start_index, expected, message)
    local page_seen = false
    local position = 1
    for index = start_index, #event_log do
        local entry = event_log[index]
        if entry == "page" and not page_seen then
            page_seen = true
        elseif page_seen and entry:sub(1, 5) == "beep:" then
            local frequency = tonumber(entry:sub(6))
            assert(
                frequency == expected[position],
                message
            )
            position = position + 1
            if position > #expected then
                return
            end
        end
    end
    assert(false, message)
end

local function check_audio()
    on_init()
    on_draw()
    local current_settings = app.debug_settings()
    assert(
        current_settings.bgm == true and current_settings.sound == true,
        "audio defaults changed"
    )
    assert(
        app.debug_audio().timer == "music" and timer_ms == 352,
        "home background music did not start"
    )
    local last_beep = beep_history[#beep_history]
    assert(
        last_beep and last_beep.frequency == 440
            and last_beep.duration == 88,
        "home background music first note mismatch"
    )
    run_audio_timer()
    last_beep = beep_history[#beep_history]
    assert(
        last_beep.frequency == 659
            and last_beep.duration == 44
            and timer_ms == 176,
        "home background music did not advance"
    )

    local stops_before = beep_stop_count
    local current_ui = ui()
    tap(current_ui.home_settings)
    assert(
        app.debug_audio().timer == "idle"
            and timer_ms == 0
            and beep_stop_count > stops_before,
        "entering settings did not stop home background music"
    )
    current_ui = ui()
    assert(
        current_ui.settings_bgm
            and current_ui.settings_bgm.w >= 52
            and current_ui.settings_bgm.h >= 44
            and current_ui.settings_sound
            and current_ui.settings_sound.w >= 52
            and current_ui.settings_sound.h >= 44,
        "audio settings targets are too small"
    )
    text_history = {}
    on_draw()
    assert(
        find_text("背景音乐") and find_text("应用音效"),
        "audio settings labels are missing"
    )

    local before = beep_count
    tap(current_ui.settings_bgm)
    assert(
        current_settings.bgm == false and beep_count == before + 1,
        "home background music toggle did not update"
    )
    current_ui = ui()
    tap(current_ui.settings_sound)
    assert(
        current_settings.sound == false
            and app.debug_audio().timer == "idle"
            and beep_count == before + 1
            and beep_stop_count > stops_before,
        "sound toggle did not turn off effects"
    )
    before = beep_count
    current_ui = ui()
    tap(current_ui.settings_sound)
    assert(
        current_settings.sound == true
            and beep_count == before + 1,
        "sound toggle did not restore effects"
    )
    current_ui = ui()
    tap(current_ui.settings_back)
    assert(
        app.debug_audio().timer == "idle"
            and timer_ms == 0
            and beep_count == before + 1,
        "disabled home background music restarted"
    )
    current_ui = ui()
    tap(current_ui.home_settings)
    current_ui = ui()
    tap(current_ui.settings_bgm)
    current_ui = ui()
    tap(current_ui.settings_back)
    assert(
        current_settings.bgm == true
            and app.debug_audio().timer == "music"
            and beep_history[#beep_history].frequency == 587
            and beep_history[#beep_history].duration == 44,
        "enabled home background music did not restart on home"
    )

    local transition_start = #event_log + 1
    current_ui = ui()
    before = beep_count
    tap(current_ui.home_primary)
    assert(
        beep_count == before
            and app.debug_audio().timer == "transition"
            and timer_ms == 450,
        "start-game sound was not delayed after the page flush"
    )
    run_audio_timer()
    assert_beeps_after_page(
        transition_start,
        {392, 523, 659, 784},
        "start-game sound played before the game page appeared"
    )
    assert_beep_tail(
        {392, 523, 659, 784},
        "start-game transition sound mismatch"
    )
    close_dialogues()
    local current_state = app.debug_state()
    current_settings = app.debug_settings()
    assert(
        select(2, app.debug_state()) == "game"
            and app.debug_audio().timer == "idle"
            and timer_ms == 0,
        "background music did not stop when entering game"
    )
    local cells = app.debug_enter(0, 5, 9)
    before = beep_count
    local dialogue_flush_before = #flush_history
    swipe("up")
    local dialogue_overlay = select(3, app.debug_state())
    assert(
        dialogue_overlay
            and dialogue_overlay.kind == "dialogue"
            and beep_count == before
            and app.debug_audio().timer == "transition"
            and timer_ms == 260
            and #flush_history > dialogue_flush_before,
        "dialogue trigger sound was not delayed until after the modal refresh"
    )
    run_audio_timer()
    assert(
        beep_count == before + 3
            and app.debug_audio().timer == "idle",
        "dialogue trigger sound did not finish"
    )
    assert_beep_tail(
        {659, 784, 988},
        "dialogue trigger sound mismatch"
    )
    close_dialogues()
    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 0
    before = beep_count
    swipe("right")
    assert(
        current_state.x == 6
            and beep_count == before
            and app.debug_audio().timer == "idle"
            and timer_ms == 0,
        "ordinary movement beeped or scheduled audio"
    )

    cells = app.debug_enter(1, 10, 5)
    before = beep_count
    swipe("right")
    assert(
        current_state.x == 10 and beep_count == before + 2,
        "boundary block did not play feedback"
    )
    assert_beep_tail({220, 200}, "boundary block sound mismatch")

    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 1
    before = beep_count
    swipe("right")
    assert(
        current_state.x == 5
            and cells[index_of(5, 6)] == 1
            and beep_count == before + 2,
        "wall block did not play feedback"
    )
    assert_beep_tail({220, 200}, "wall block sound mismatch")

    current_state.yk = 0
    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 2
    before = beep_count
    swipe("right")
    assert(
        current_state.x == 5
            and current_state.yk == 0
            and cells[index_of(5, 6)] == 2
            and beep_count == before + 2,
        "locked door did not play feedback"
    )
    assert_beep_tail({220, 200}, "locked door block sound mismatch")

    current_state.yk = 1
    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 2
    before = beep_count
    swipe("right")
    assert(
        current_state.yk == 0
            and cells[index_of(5, 6)] == 0
            and app.debug_audio().timer == "sfx"
            and app.debug_audio().sequence
            and beep_count == before + 1
            and beep_history[#beep_history].frequency == 392,
        "door sound did not start"
    )
    run_audio_timer()
    assert(beep_history[#beep_history].frequency == 523)
    run_audio_timer()
    assert(
        beep_history[#beep_history].frequency == 784
            and app.debug_audio().timer == "idle"
            and not app.debug_audio().sequence,
        "door sound did not finish"
    )

    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 6
    local keys_before = current_state.yk
    before = beep_count
    swipe("right")
    local current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "notice"
            and current_state.yk == keys_before + 1
            and app.debug_audio().timer == "sfx"
            and beep_count == before + 1
            and beep_history[#beep_history].frequency == 659,
        "pickup sound did not start"
    )
    run_audio_timer()
    assert(beep_history[#beep_history].frequency == 880)
    run_audio_timer()
    assert(
        beep_history[#beep_history].frequency == 1175
            and not app.debug_audio().sequence,
        "pickup sound did not finish"
    )
    press_right()
    assert(not select(3, app.debug_state()))

    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 13
    before = beep_count
    swipe("right")
    assert(
        current_state.floor == 2
            and app.debug_audio().timer == "sfx"
            and beep_count == before + 1
            and beep_history[#beep_history].frequency == 392,
        "upstairs sound did not start"
    )
    run_audio_timer()
    assert(beep_history[#beep_history].frequency == 523)
    run_audio_timer()
    assert(beep_history[#beep_history].frequency == 659)
    run_audio_timer()
    assert(
        beep_history[#beep_history].frequency == 880
            and app.debug_audio().timer == "idle",
        "upstairs sound did not finish"
    )

    cells = app.debug_enter(2, 5, 5)
    cells[index_of(5, 6)] = 14
    before = beep_count
    swipe("right")
    assert(
        current_state.floor == 1
            and beep_history[#beep_history].frequency == 784,
        "downstairs sound did not start"
    )
    run_audio_timer()
    assert(beep_history[#beep_history].frequency == 587)
    run_audio_timer()
    assert(beep_history[#beep_history].frequency == 440)
    run_audio_timer()
    assert(
        beep_history[#beep_history].frequency == 330
            and app.debug_audio().timer == "idle",
        "downstairs sound did not finish"
    )

    current_state.hp = 1000
    current_state.atk = 20
    current_state.def = 10
    current_state.lv = 299
    current_state.gold = 0
    current_state.exp = 0
    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 40
    before = beep_count
    swipe("right")
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "battle"
            and app.debug_audio().timer == "battle"
            and timer_ms == 1200
            and beep_count == before + 4
            and beep_history[#beep_history].frequency == 660,
        "battle did not take over the timer and play its cue"
    )
    before = beep_count
    run_audio_timer()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "monster"
            and app.debug_audio().timer == "battle"
            and timer_ms == 1200
            and beep_count == before + 4
            and beep_history[#beep_history].frequency == 2093,
        "critical hit fanfare mismatch"
    )
    before = beep_count
    run_audio_timer()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "hero"
            and app.debug_audio().timer == "battle"
            and timer_ms == 1200
            and beep_count == before + 3
            and beep_history[#beep_history].frequency == 220,
        "monster counter sound mismatch"
    )
    before = beep_count
    press_right()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "victory"
            and app.debug_audio().timer == "idle"
            and timer_ms == 0
            and beep_count == before + 8
            and beep_history[#beep_history].frequency == 1319,
        "victory fanfare did not replace battle timer"
    )
    assert(
        not app.debug_audio().sequence,
        "victory fanfare left a pending sequence"
    )
    before = beep_count
    press_right()
    assert(select(3, app.debug_state()).phase == "reward")
    assert(
        beep_count == before + 3
            and beep_history[#beep_history].frequency == 1568,
        "reward fanfare mismatch"
    )
    press_right()
    assert(not select(3, app.debug_state()))

    current_settings.auto_skip_battle = true
    current_settings.auto_skip_result = false
    current_state.hp = 1000
    current_state.atk = 20
    current_state.def = 10
    current_state.lv = -1
    current_state.gold = 0
    current_state.exp = 0
    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 40
    before = beep_count
    swipe("right")
    assert(
        not select(3, app.debug_state())
            and current_state.x == 6
            and current_state.hp == 980
            and cells[index_of(5, 6)] == 0
            and beep_count == before + 8
            and app.debug_audio().timer == "idle",
        "auto-skip without settlement did not play battle audio"
    )
    assert_beep_tail(
        {1319, 1047, 784, 523, 659, 784, 1047, 1319},
        "auto-skip hidden-settlement victory sound mismatch"
    )

    current_settings.auto_skip_result = true
    current_state.hp = 1000
    current_state.gold = 0
    current_state.exp = 0
    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 40
    before = beep_count
    swipe("right")
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "battle_result"
            and beep_count == before + 8,
        "auto-skip settlement did not play battle audio"
    )
    assert_beep_tail(
        {1319, 1047, 784, 523, 659, 784, 1047, 1319},
        "auto-skip victory sound mismatch"
    )
    press_right()
    assert(not select(3, app.debug_state()))
    current_settings.auto_skip_battle = false

    now = now + 1000
    on_key(left_key())
    current_ui = ui()
    tap(current_ui.home_primary)
    current_ui = ui()
    before = beep_count
    local continue_transition_start = #event_log + 1
    tap(current_ui.save_slots[1])
    assert(
        select(2, app.debug_state()) == "game"
            and beep_count == before
            and app.debug_audio().timer == "transition"
            and timer_ms == 450,
        "continue-game sound was not delayed after the page flush"
    )
    run_audio_timer()
    assert(
        beep_count == before + 3,
        "continue-game transition sound mismatch"
    )
    assert_beeps_after_page(
        continue_transition_start,
        {523, 659, 784},
        "continue-game sound played before the game page appeared"
    )
    assert_beep_tail(
        {523, 659, 784},
        "continue-game transition sound mismatch"
    )

    now = now + 1000
    on_key(left_key())
    current_ui = ui()
    tap(current_ui.home_settings)
    current_ui = ui()
    tap(current_ui.settings_sound)
    assert(current_settings.sound == false)
    current_ui = ui()
    tap(current_ui.settings_back)
    assert(
        app.debug_audio().timer == "music",
        "sound effects switch incorrectly disabled background music"
    )
    before = beep_count
    run_audio_timer()
    assert(
        beep_count == before + 1 and app.debug_audio().timer == "music",
        "background music stopped when only sound effects were disabled"
    )
    current_ui = ui()
    tap(current_ui.home_primary)
    current_ui = ui()
    tap(current_ui.save_slots[1])
    current_state.hp = 1000
    current_state.atk = 20
    current_state.def = 10
    current_state.yk = 1
    cells = app.debug_enter(1, 5, 5)
    cells[index_of(5, 6)] = 2
    before = beep_count
    swipe("right")
    assert(
        current_state.yk == 0
            and cells[index_of(5, 6)] == 0
            and beep_count == before,
        "sound-off door still beeped"
    )
    stops_before = beep_stop_count
    on_exit()
    assert(
        timer_ms == 0
            and app.debug_audio().timer == "idle"
            and beep_stop_count > stops_before,
        "exit did not stop all audio"
    )
end

local viewports = {
    {684, 1182},
    {1182, 684},
    {684, 1216},
    {1216, 684},
}

check_autosave_frequency()

for _, viewport in ipairs(viewports) do
    W, H = viewport[1], viewport[2]
    now = now + 1000
    calls = 0
    flushes = 0
    local current_state
    check_home_restart_confirmation()
    check_audio()
    check_dialogue_skip()
    check_settings_and_auto_skip()
    check_manual_save_and_load()
    check_battle_and_notice()
    check_single_step_and_autopath()
    current_state = start_game()
    local current_ui = ui()
    assert(current_ui.W == W and current_ui.H == H)
    assert(current_ui.board.w == 658 and current_ui.board.h == 658)
    local touch_targets = {
        current_ui.utility_buttons[1],
        current_ui.utility_buttons[2],
    }
    for _, region in ipairs(touch_targets) do
        assert(
            region.w >= 52 and region.h >= 44,
            string.format("small target %dx%d", region.w, region.h)
        )
    end
    on_draw()
    press_right()
    current_ui = ui()
    assert(
        current_ui.menu_buttons
            and #current_ui.menu_buttons == 4,
        "game menu was not opened by the right soft key"
    )
    for _, region in ipairs(current_ui.menu_buttons) do
        assert(
            region.w >= 52 and region.h >= 44,
            string.format("small menu target %dx%d", region.w, region.h)
        )
    end
    tap(current_ui.menu_buttons[3])
    current_ui = ui()
    assert(current_ui.help_back.w >= 52)
    if W > H then
        assert(
            last_keys[1] == "—" and last_keys[2] == "返回",
            "help page showed duplicate return labels"
        )
    else
        assert(
            last_keys[1] == "返回" and last_keys[2] == "—",
            "help page showed duplicate return labels"
        )
    end
    press_right()
    assert(
        select(2, app.debug_state()) == "help",
        "inactive help key still closed the page"
    )
    on_draw()
    tap(current_ui.help_back)
    assert(select(2, app.debug_state()) == "game")
    swipe("up")
    assert(current_state.x == 5 and current_state.y == 8)
    swipe("left")
    local _, _, current_overlay = app.debug_state()
    assert(current_overlay and current_overlay.kind == "dialogue")
    close_dialogues()

    local cells = app.debug_enter(7, 5, 5)
    assert(cells and current_state.floor == 7)
    swipe("up")
    current_overlay = select(3, app.debug_state())
    assert(current_overlay and current_overlay.kind == "info")
    press_right()
    assert(current_state.flags.cross == true)
    app.debug_enter(0, 5, 8)
    swipe("left")
    close_dialogues()
    assert(current_state.flags.cross_done and current_state.hp > 1000)
    assert(
        current_state.maps["20"]
            and current_state.maps["20"]:sub(
                (7 * 11 + 5) * 3 + 1,
                (7 * 11 + 5) * 3 + 3
            ) == "013"
    )

    current_state = start_game()
    app.debug_enter(16, 0, 0)
    now = now + 1500001
    on_touch("down", 1, 1)
    on_touch("up", 1, 1)
    assert(
        not current_state.flags.timeout,
        "hidden timer still expired at 25 minutes"
    )
    assert(app.debug_cells()[index_of(4, 4)] == 26)
    now = now + 2100000
    on_touch("down", 1, 1)
    on_touch("up", 1, 1)
    assert(current_state.flags.timeout)
    assert(app.debug_cells()[index_of(4, 4)] == 1)

    current_state = start_game()
    app.debug_enter(16, 5, 4)
    swipe("left")
    close_dialogues()
    assert(current_state.flags.ice_pending)
    app.debug_enter(0, 5, 8)
    swipe("left")
    close_dialogues()
    assert(current_state.flags.ice and current_state.flags.hidden)
    app.debug_enter(7, 5, 5)
    swipe("up")
    press_right()
    app.debug_enter(0, 5, 8)
    swipe("left")
    close_dialogues()
    assert(current_state.flags.cross_done and current_state.flags.hidden)

    current_state.hp = 999999
    current_state.atk = 99999
    current_state.def = 99999
    current_state.gold = 100
    app.debug_enter(3, 5, 1)
    swipe("up")
    current_overlay = select(3, app.debug_state())
    assert(current_overlay and current_overlay.kind == "shop")
    current_ui = ui()
    tap(current_ui.shop_options[1])
    assert(current_state.gold == 75 and current_state.hp == 1000799)
    press_right()
    current_overlay = select(3, app.debug_state())
    assert(not current_overlay)

    current_state.flags.emblem = true
    current_ui = ui()
    tap(current_ui.utility_buttons[1])
    current_overlay = select(3, app.debug_state())
    assert(current_overlay and current_overlay.kind == "bestiary")
    now = now + 1000
    on_key(left_key())
    current_overlay = select(3, app.debug_state())
    assert(not current_overlay)

    current_state.flags.compass = true
    current_ui = ui()
    tap(current_ui.utility_buttons[2])
    current_overlay = select(3, app.debug_state())
    assert(current_overlay and current_overlay.kind == "jump")
    current_ui = ui()
    tap(current_ui.jump_cells[1].box)
    assert(current_state.floor == 0)

    app.debug_enter(21, 5, 2)
    local floor_21 = app.debug_cells()
    floor_21[index_of(3, 5)] = 0
    floor_21[index_of(2, 5)] = 0
    swipe("up")
    finish_battle()
    assert(current_state.flags.phase21)
    close_dialogues()
    assert(app.debug_cells()[index_of(1, 5)] == 13)
    swipe("up")
    assert(current_state.floor == 22)

    app.debug_enter(22, 1, 5)
    swipe("left")
    assert(
        current_state.floor == 23,
        "22层左侧楼梯无法进入23层"
    )
    local floor_23 = app.debug_cells()
    assert(floor_23[index_of(5, 4)] == 202)
    app.debug_enter(23, 3, 5)
    swipe("right")
    assert(current_state.flags.fire, "炎之灵杖拾取失败")
    assert(app.debug_cells()[index_of(5, 4)] == 0)

    app.debug_enter(22, 5, 9)
    swipe("down")
    assert(
        current_state.floor == 25,
        "22层右侧楼梯无法进入25层"
    )
    local floor_25 = app.debug_cells()
    assert(floor_25[index_of(5, 6)] == 203)
    app.debug_enter(25, 7, 5)
    swipe("left")
    assert(current_state.flags.heart, "心之灵杖拾取失败")
    assert(app.debug_cells()[index_of(5, 6)] == 0)

    app.debug_enter(22, 5, 2)
    swipe("right")
    close_dialogues()
    assert(current_state.flags.gave_staves)
    app.debug_enter(24, 5, 8)
    cells = app.debug_cells()
    for row = 1, 3 do
        for column = 4, 6 do
            cells[index_of(row, column)] = 0
        end
    end
    swipe("up")
    swipe("up")
    swipe("up")
    assert(current_state.floor == 26)
    local floor_26 = app.debug_cells()
    assert(floor_26[index_of(3, 5)] == 188)
    app.debug_enter(26, 5, 4)
    swipe("up")
    finish_battle()
    current_overlay = select(3, app.debug_state())
    assert(current_overlay and current_overlay.kind == "dialogue")
    local guard = 0
    while select(3, app.debug_state()).kind == "dialogue" do
        press_right()
        guard = guard + 1
        assert(guard < 20)
    end
    current_overlay = select(3, app.debug_state())
    assert(current_overlay and current_overlay.kind == "ending")
    while select(3, app.debug_state()).kind == "ending" do
        press_right()
        if select(3, app.debug_state()).kind ~= "ending" then
            break
        end
    end
    assert(current_state.finished)
    on_draw()
end

print(string.format("OK calls=%d flushes=%d", calls, flushes))
