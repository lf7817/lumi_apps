local W, H = 684, 1182
local now = 0
local timer_ms = 0
local beep_count = 0
local exit_calls = 0
local calls = 0
local flushes = 0
local last_flush = nil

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
    text = function(x, y, _, size)
        finite(x)
        finite(y)
        assert(
            y >= 0 and y + size * 1.15 <= H + 2,
            string.format("text out y=%.1f size=%d H=%d", y, size, H)
        )
        assert(x >= 0 and x <= W + 2, "text x out")
        calls = calls + 1
    end,
    text_w = function(content, size)
        return #tostring(content) * size * 0.62
    end,
    icon = function()
    end,
    flush = function(mode, x, y, w, h)
        flushes = flushes + 1
        if w then
            rect(x, y, w, h, "flush")
            last_flush = {mode = mode, x = x, y = y, w = w, h = h}
        elseif mode == "full" then
            last_flush = {mode = mode}
        end
        if mode == "full" then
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
    drag_mode = function()
    end,
    beep = function()
        beep_count = beep_count + 1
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

local app = assert(loadfile("apps/magic-tower-classic/main.lua"))()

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

local function tap(region)
    local x = region.x + region.w / 2
    local y = region.y + region.h / 2
    on_touch("down", x, y)
    on_touch("up", x, y)
end

local function swipe(direction)
    now = now + 250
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
    assert(timer_ms == 0, "battle timer was not stopped")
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
            and current_settings.battle_speed == "normal"
            and current_settings.sound == true
            and current_settings.gesture_hint == true
            and current_settings.item_popup == true,
        "settings defaults changed"
    )
    current_ui = ui()
    assert(
        current_ui.settings_back.w >= 52
            and current_ui.settings_auto.h >= 44
            and current_ui.settings_sound.h >= 44
            and current_ui.settings_hint.h >= 44
            and current_ui.settings_item_popup.h >= 44
            and current_ui.settings_clear.h >= 44,
        "settings touch target is too small"
    )
    on_draw()

    tap(current_ui.settings_auto)
    current_ui = ui()
    tap(current_ui.settings_speed[2])
    current_ui = ui()
    tap(current_ui.settings_sound)
    current_ui = ui()
    tap(current_ui.settings_hint)
    current_ui = ui()
    tap(current_ui.settings_item_popup)
    assert(
        current_settings.auto_skip_battle == true
            and current_settings.battle_speed == "fast"
            and current_settings.sound == false
            and current_settings.gesture_hint == false
            and current_settings.item_popup == false,
        "settings toggles did not update"
    )
    assert(fs.exists("settings.json"), "settings were not saved")

    current_ui = ui()
    tap(current_ui.settings_back)
    assert(select(2, app.debug_state()) == "home")
    current_ui = ui()
    tap(current_ui.home_primary)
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
    swipe("right")
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "battle_result"
            and timer_ms == 0,
        "auto skip did not show merged battle result"
    )
    assert(beep_count == beep_before, "muted auto skip still beeped")
    assert(current_state.hp == 1000, "auto skip committed HP too early")
    assert(cells[index_of(5, 6)] == 40, "auto skip removed monster early")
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
            and timer_ms == 500,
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
    current_ui = ui()
    tap(current_ui.home_settings)
    current_ui = ui()
    tap(current_ui.settings_clear)
    current_overlay = select(3, app.debug_state())
    assert(current_overlay and current_overlay.kind == "confirm")
    current_ui = ui()
    tap(current_ui.modal_secondary)
    assert(select(1, app.debug_state()) == current_state)
    current_ui = ui()
    tap(current_ui.settings_clear)
    current_ui = ui()
    tap(current_ui.modal_primary)
    assert(
        select(1, app.debug_state()) == nil
            and select(2, app.debug_state()) == "settings",
        "clear save did not return to settings"
    )
    assert(
        not fs.exists("save.json")
            and fs.exists("settings.json")
            and current_settings.sound == false
            and current_settings.gesture_hint == false
            and current_settings.item_popup == false,
        "clear save removed settings"
    )

    current_ui = ui()
    tap(current_ui.settings_back)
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
    assert(timer_ms == 800, "battle timer interval mismatch")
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
    assert(timer_ms == 0, "victory did not stop battle timer")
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

    press_right()
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay.phase == "reward",
        "victory chest did not advance to rewards"
    )
    on_draw()
    press_right()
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
    swipe("right")
    current_overlay = select(3, app.debug_state())
    assert(
        current_overlay
            and current_overlay.kind == "notice"
            and current_overlay.text:find("黄钥匙", 1, true),
        "item pickup banner did not open"
    )
    assert(current_state.yk == keys_before + 1)
    assert(cells[index_of(5, 6)] == 0)
    assert(timer_ms == 0)
    on_draw()
    current_ui = ui()
    assert(
        current_ui.modal_close
            and current_ui.modal_close.w >= 52
            and current_ui.modal_close.h >= 44,
        "notice close target is too small"
    )
    press_right()
    assert(not select(3, app.debug_state()))

    current_state = start_game()
    current_state.atk = 20
    current_state.lv = -1
    app.debug_enter(1, 5, 5)
    cells = app.debug_cells()
    cells[index_of(5, 6)] = 40
    current_ui = ui()
    swipe("right")
    assert(timer_ms == 800)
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
    assert(timer_ms == 0, "skip did not stop the battle timer")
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
        current_overlay.phase == "victory" and timer_ms == 0,
        "battle skip did not activate on touch down"
    )
    for _ = 1, 5 do
        on_timer()
    end
    on_touch("up", skip_x, skip_y)
    assert(
        select(3, app.debug_state()).phase == "victory" and timer_ms == 0,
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
    assert(timer_ms == 800)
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
        current_overlay.phase == "victory" and timer_ms == 0,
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
        current_overlay.phase == "victory" and timer_ms == 0,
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

local viewports = {
    {684, 1182},
    {1182, 684},
    {684, 1216},
    {1216, 684},
}

for _, viewport in ipairs(viewports) do
    W, H = viewport[1], viewport[2]
    now = now + 1000
    calls = 0
    flushes = 0
    local current_state
    check_home_restart_confirmation()
    check_settings_and_auto_skip()
    check_battle_and_notice()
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
