local APP_SOURCE = assert(io.open("apps/parking/src/main.lua", "r")):read("a")
local MODULE_SOURCES = {}
for name, path in pairs({
    ["lib.contact"] = "apps/parking/src/lib/contact.lua",
    ["lib.pinyin"] = "apps/parking/src/lib/pinyin.lua",
}) do
    MODULE_SOURCES[name] = assert(io.open(path, "r")):read("a")
end

local passed = 0

local function check(condition, message)
    if not condition then
        error(message or "assertion failed", 2)
    end
end

local function test(name, fn)
    io.write("parking: " .. name .. " ... ")
    fn()
    passed = passed + 1
    print("ok")
end

local function copy_ops(ops, from_index)
    local result = {}
    for index = from_index or 1, #ops do
        result[#result + 1] = ops[index]
    end
    return result
end

local function last_clear_index(ops)
    for index = #ops, 1, -1 do
        if ops[index].op == "clear" then
            return index
        end
    end
    return 1
end

local function json_escape(value)
    return value:gsub("\\", "\\\\"):gsub('"', '\\"')
end

local function make_json()
    return {
        encode = function(value)
            return string.format(
                '{"version":%d,"phone":"%s","label":"%s","plate":"%s"}',
                value.version,
                json_escape(value.phone or ""),
                json_escape(value.label or ""),
                json_escape(value.plate or "")
            )
        end,
        decode = function(raw)
            if type(raw) ~= "string" or raw:sub(1, 1) ~= "{" then
                return nil, "bad json"
            end
            local version = tonumber(raw:match('"version"%s*:%s*(%d+)'))
            if not version then
                return nil, "missing version"
            end
            return {
                version = version,
                phone = raw:match('"phone"%s*:%s*"([^"]*)"') or "",
                label = raw:match('"label"%s*:%s*"([^"]*)"') or "",
                plate = raw:match('"plate"%s*:%s*"([^"]*)"') or "",
            }
        end,
    }
end

local function check_integer(value, label)
    if value ~= nil then
        check(type(value) == "number" and value == math.floor(value),
            label .. " must be an integer")
    end
end

local function make_app(options)
    options = options or {}
    local panel_width = options.panel_width or 684
    local panel_height = options.panel_height or 1216
    local keys_visible = options.keys_visible ~= false
    local store = options.store or {}
    local write_mode = options.write_mode or function()
        return "ok"
    end
    local lock_result = options.lock_result or function()
        return true
    end
    local landscape = panel_width > panel_height
    local function viewport_for(visible)
        if not visible then
            return panel_width, panel_height
        end
        if landscape then
            return panel_width - 34, panel_height
        end
        return panel_width, panel_height - 34
    end
    local width, height = viewport_for(keys_visible)

    local state = {
        keep_awake = false,
        doze = false,
        doze_calls = {},
        keys = {nil, nil},
        keys_visible = keys_visible,
        ui_inputs = {},
        toasts = {},
        ops = {},
        flushes = {},
        captures = {},
        exits = 0,
        attempts = 0,
        successes = 0,
        millis = 0,
        timer_ms = 0,
    }

    local function record_geometry(kind, values)
        for key, value in pairs(values) do
            if type(value) == "number" and key ~= "color" and key ~= "measured_width" then
                check_integer(value, kind .. "." .. key)
            end
        end
        state.ops[#state.ops + 1] = values
    end

    local gfx = {
        G = {
            PAPER = 255,
            SURFACE = 204,
            RULE = 187,
            LINE = 153,
            MUTED = 87,
            INK = 13,
            PRESS = 170,
        },
        size = function()
            return width, height
        end,
        clear = function(color)
            record_geometry("clear", {op = "clear", color = color or 255})
        end,
        fill = function(x, y, w, h, color)
            record_geometry("fill", {op = "fill", x = x, y = y, w = w, h = h, color = color})
        end,
        rrect = function(x, y, w, h, radius, color)
            record_geometry("rrect", {
                op = "rrect", x = x, y = y, w = w, h = h, r = radius, color = color,
            })
        end,
        ring = function(x, y, w, h, radius, stroke, color)
            record_geometry("ring", {
                op = "ring", x = x, y = y, w = w, h = h, r = radius,
                stroke = stroke, color = color,
            })
        end,
        circle = function(cx, cy, radius, color)
            record_geometry("circle", {
                op = "circle", cx = cx, cy = cy, r = radius, color = color,
            })
        end,
        line = function(x1, y1, x2, y2, stroke, color)
            record_geometry("line", {
                op = "line", x1 = x1, y1 = y1, x2 = x2, y2 = y2,
                stroke = stroke, color = color,
            })
        end,
        icon = function(name, x, y, size, stroke, color)
            record_geometry("icon", {
                op = "icon", name = name, x = x, y = y, size = size,
                stroke = stroke, color = color,
            })
        end,
        text = function(x, y, value, size, bold, color, align, max_width)
            record_geometry("text", {
                op = "text", x = x, y = y, text = value, size = size,
                bold = bold, color = color, align = align, max_width = max_width,
                measured_width = #value * size * 0.62,
            })
        end,
        text_w = function(value, size)
            return #value * size * 0.62
        end,
        qr = function(x, y, size, text, dark, light)
            record_geometry("qr", {
                op = "qr", x = x, y = y, size = size, text = text,
                dark = dark, light = light,
            })
            return true
        end,
        flush = function(mode, x, y, w, h)
            state.flushes[#state.flushes + 1] = {
                mode = mode or "page", x = x, y = y, w = w, h = h,
            }
        end,
    }

    local sys = {
        keep_awake = function(enabled)
            if enabled == nil then
                return state.keep_awake
            end
            state.keep_awake = enabled ~= false
            return state.keep_awake
        end,
        doze = function(enabled)
            state.doze_calls[#state.doze_calls + 1] = enabled
            state.doze = enabled == true
            return true
        end,
        keys = function(left, right)
            state.keys = {left, right}
        end,
        keys_visible = function(visible)
            if visible == nil then
                return state.keys_visible
            end
            state.keys_visible = visible ~= false
            width, height = viewport_for(state.keys_visible)
            return state.keys_visible
        end,
        set_timer = function(ms)
            state.timer_ms = tonumber(ms) or 0
            return state.timer_ms
        end,
        toast = function(message)
            state.toasts[#state.toasts + 1] = message
        end,
        tick = function()
            return true
        end,
        exit = function()
            state.exits = state.exits + 1
        end,
        millis = function()
            state.millis = state.millis + 10
            return state.millis
        end,
    }

    local fs = {
        read = function(path)
            local raw = store[path]
            if raw == nil then
                return nil, "not found"
            end
            return raw
        end,
        write = function(path, raw)
            state.attempts = state.attempts + 1
            local mode = write_mode()
            if mode == "false" then
                return false, "disk full"
            elseif mode == "nil" then
                return nil, "io error"
            elseif mode == "error" then
                error("simulated write failure")
            end
            store[path] = raw
            state.successes = state.successes + 1
            return true
        end,
    }

    local ui = {
        input = function(options)
            state.ui_inputs[#state.ui_inputs + 1] = options
        end,
    }

    local lock = {
        capture = function(options)
            local start_index = last_clear_index(state.ops)
            state.captures[#state.captures + 1] = {
                options = options,
                ops = copy_ops(state.ops, start_index),
            }
            return lock_result()
        end,
    }

    local env = {
        _G = nil,
        assert = assert,
        error = error,
        ipairs = ipairs,
        math = math,
        next = next,
        pairs = pairs,
        pcall = pcall,
        select = select,
        string = string,
        table = table,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
        utf8 = utf8,
        xpcall = xpcall,
        gfx = gfx,
        sys = sys,
        fs = fs,
        json = make_json(),
        ui = ui,
        lock = lock,
    }
    env._G = env
    local loaded_modules = {}
    local loading_modules = {}
    env.require = function(name)
        if loaded_modules[name] ~= nil then
            return loaded_modules[name]
        end
        check(not loading_modules[name], "circular require: " .. tostring(name))
        local source = MODULE_SOURCES[name]
        check(source, "unknown module: " .. tostring(name))
        loading_modules[name] = true
        local module_chunk, module_error = load(
            source,
            "@apps/parking/src/" .. name:gsub("%.", "/") .. ".lua",
            "t",
            env
        )
        check(module_chunk, module_error)
        local value = module_chunk()
        loading_modules[name] = nil
        if value == nil then
            value = true
        end
        loaded_modules[name] = value
        return value
    end
    local chunk, load_error = load(APP_SOURCE, "@apps/parking/src/main.lua", "t", env)
    check(chunk, load_error)
    chunk()

    local function call(name, ...)
        check(type(env[name]) == "function", "missing callback " .. name)
        return env[name](...)
    end

    local function find_text(ops, needle)
        for _, op in ipairs(ops) do
            if op.op == "text" and op.text == needle then
                return op
            end
        end
        return nil
    end

    local function has_text(ops, needle)
        return find_text(ops, needle) ~= nil
    end

    return {
        state = state,
        store = store,
        get_size = function()
            return width, height
        end,
        set_size = function(next_width, next_height)
            width, height = next_width, next_height
            state.keys_visible = false
        end,
        call = call,
        find_text = find_text,
        has_text = has_text,
        record_geometry = record_geometry,
    }
end

local function check_bounds(app)
    local width, height = app.get_size()
    local ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    for _, op in ipairs(ops) do
        if op.op == "fill" or op.op == "rrect" or op.op == "ring" then
            check(op.x >= 0 and op.y >= 0, "negative geometry in " .. op.op)
            check(op.x + op.w <= width, "horizontal overflow in " .. op.op)
            check(op.y + op.h <= height, "vertical overflow in " .. op.op)
        elseif op.op == "text" then
            check(op.x >= 0 and op.x <= width, "text x outside viewport")
            check(op.y >= 0 and op.y + op.size * 1.15 <= height,
                "text y outside viewport: " .. op.text)
        elseif op.op == "flush" then
            if op.x and op.y and op.w and op.h then
                check(op.x >= 0 and op.y >= 0, "negative flush rect")
                check(op.x + op.w <= width and op.y + op.h <= height,
                    "flush outside viewport")
            end
        end
    end
end

test("default setup hides system keys and validates phone", function()
    local app = make_app()
    app.call("on_init")
    check(app.state.keep_awake == true, "keep_awake should be enabled")
    check(app.state.doze_calls[#app.state.doze_calls] == false, "doze(false) expected")
    check(app.state.keys_visible == false, "system key bar should be hidden in edit")
    check(app.state.keys[1] == "退出" and app.state.keys[2] == "填号码",
        "unexpected portrait setup keys")
    app.call("on_key", 2)
    check(#app.state.ui_inputs == 1 and app.state.ui_inputs[1].title == "联系电话",
        "phone input should open")
    app.call("on_input", true, "123")
    check(app.store["config.json"] == nil, "invalid phone must not persist")
    app.call("on_input", true, "abc")
    app.call("on_input", true, "")
    check(#app.state.ui_inputs == 1, "invalid input must not reopen automatically")
    app.call("on_exit")
    check(app.state.keys_visible == true, "exit should restore visible system keys")
end)

test("standby poster is clean and controls auto-hide", function()
    local app = make_app({
        store = {["config.json"] = '{"version":2,"phone":"13800000001","label":"张先生","plate":"沪A12345"}'},
    })
    app.call("on_init")
    check(app.state.keys_visible == false, "card should use the full panel")
    check(app.state.timer_ms == 1000, "first hint should arm the auto-hide timer")
    app.call("on_draw")
    check(app.has_text(app.state.ops, "设置")
        and app.has_text(app.state.ops, "设为壁纸"),
        "first launch should briefly show the control tray")

    app.state.millis = 7000
    app.call("on_timer")
    check(app.state.timer_ms == 0, "auto-hide should stop the timer")
    local clean_ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    check(not app.has_text(clean_ops, "设置")
        and not app.has_text(clean_ops, "设为壁纸"),
        "standby poster must not contain controls")
    check(app.has_text(clean_ops, "扫码联系"), "standby poster should stay visible")

    app.call("on_touch", "up", 10, 10)
    check(app.state.timer_ms == 1000, "tap should show controls for fifteen seconds")
    local open_ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    check(app.has_text(open_ops, "设置") and app.has_text(open_ops, "设为壁纸"),
        "tap should reveal the tray")

    app.call("on_touch", "up", 260, 1110)
    check(app.state.timer_ms == 0, "opening edit should stop the tray timer")
    local edit_ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    check(app.has_text(edit_ops, "设置停车牌"), "modify action should open setup")
    app.call("on_touch", "up", 60, 90)
    check(app.state.timer_ms == 1000, "returning to the card shows a short hint")

    app.call("on_touch", "up", 565, 1110)
    check(app.state.timer_ms == 0, "clear ghosting should hide the tray")
    check(app.state.flushes[#app.state.flushes].mode == "full",
        "clear ghosting should use full refresh")
    check(app.state.toasts[#app.state.toasts] == "已清除残影",
        "clear ghosting should confirm the action")

    app.call("on_key", 0)
    check(app.state.exits == 1, "hidden-control left key should exit")
    app.call("on_exit")
    check(app.state.keys_visible == true, "exit should restore the prior key bar")
end)

test("field edits save once and exit does not double-write", function()
    local app = make_app()
    app.call("on_init")
    app.call("on_key", 2)
    app.call("on_input", true, "138 0000 0001")
    check(app.state.successes == 1, "phone should save immediately")
    check(app.state.keys[1] == "返回" and app.state.keys[2] == "生成",
        "edit keys should update")
    app.call("on_touch", "up", 200, 390)
    check(app.has_text(app.state.ops, "选择车牌"),
        "plate field should open the province picker")
    app.call("on_touch", "up", 462, 423)
    app.call("on_input", true, "A12345")
    check(app.state.successes == 2, "plate should save immediately")
    check(app.store["config.json"]:find('"plate":"沪A12345"', 1, true),
        "province and remainder should be persisted")

    app.call("on_touch", "up", 200, 535)
    check(app.has_text(app.state.ops, "选择称呼"),
        "label field should open the Chinese picker")
    app.call("on_touch", "up", 290, 415)
    check(app.state.successes == 3, "label should save immediately")
    app.call("on_key", 2)
    check(app.state.successes == 3, "closing edit must not duplicate save")
    check(app.state.keys[1] == "收起" and app.state.keys[2] == "壁纸",
        "card should open with the short control hint")
    check(app.state.keys_visible == false, "card should stay full panel")
    app.call("on_key", 0)
    check(app.state.exits == 0, "left key should close controls before exiting")
    app.call("on_key", 0)
    check(app.state.exits == 1, "root left key should exit")
    app.call("on_exit")
    check(app.state.keep_awake == false, "exit must restore keep_awake")
    check(app.state.successes == 3, "clean exit must not write")
    check(app.store["config.json"]:find('"phone":"13800000001"', 1, true),
        "normalized phone should be stored")
    check(app.store["config.json"]:find('"label":"张先生"', 1, true),
        "label should be stored")
    check(app.store["config.json"]:find('"plate":"沪A12345"', 1, true),
        "plate should be stored")
end)

test("Chinese labels use presets, pinyin candidates and custom text", function()
    local app = make_app()
    app.call("on_init")
    app.call("on_key", 2)
    app.call("on_input", true, "13800000001")
    app.call("on_touch", "up", 200, 535)
    check(#app.state.ui_inputs == 1, "picker must not open the system keyboard")
    check(app.has_text(app.state.ops, "选择称呼"), "picker should render")
    check(app.has_text(app.state.ops, "拼音选字（生僻姓 / 复姓）"),
        "picker should expose the pinyin entry")

    app.call("on_touch", "up", 224, 246)
    app.call("on_touch", "up", 290, 415)
    check(app.store["config.json"]:find('"label":"张女士"', 1, true),
        "title toggle and surname should compose Chinese text")
    check(#app.state.ui_inputs == 1, "preset selection must stay in-app")

    app.call("on_touch", "up", 200, 535)
    app.call("on_touch", "up", 567, 246)
    check(#app.state.ui_inputs == 2, "custom action should open the ASCII input")
    app.call("on_input", true, "wang")
    check(app.has_text(app.state.ops, "拼音选字")
        and app.has_text(app.state.ops, "王"),
        "pinyin input should show candidate characters")
    app.call("on_touch", "up", 86, 548)
    check(app.has_text(app.state.ops, "王女士"),
        "candidate selection should preview the titled label")
    app.call("on_touch", "up", 564, 416)
    check(app.store["config.json"]:find('"label":"王女士"', 1, true),
        "selected pinyin candidate should save with the title")

    app.call("on_touch", "up", 200, 535)
    app.call("on_touch", "up", 98, 246)
    app.call("on_touch", "up", 567, 246)
    app.call("on_input", true, "Tony")
    check(app.store["config.json"]:find('"label":"Tony"', 1, true),
        "ASCII custom label should still be supported")
end)

test("pinyin picker covers compound and rare surnames with paging", function()
    local app = make_app()
    app.call("on_init")
    app.call("on_key", 2)
    app.call("on_input", true, "13800000001")

    app.call("on_touch", "up", 200, 535)
    app.call("on_touch", "up", 342, 319)
    check(#app.state.ui_inputs == 2,
        "pinyin action should open the ASCII system keyboard")
    app.call("on_input", true, "ouyang")
    check(app.has_text(app.state.ops, "欧阳"),
        "compound surname should be offered by full pinyin")
    app.call("on_touch", "up", 86, 548)
    check(app.has_text(app.state.ops, "欧阳先生"),
        "compound surname should preview with the current title")
    app.call("on_touch", "up", 564, 416)
    check(app.store["config.json"]:find('"label":"欧阳先生"', 1, true),
        "compound surname should save")

    app.call("on_touch", "up", 200, 535)
    app.call("on_touch", "up", 342, 319)
    app.call("on_input", true, "cuan")
    check(app.has_text(app.state.ops, "爨"),
        "rare surname should be reachable through pinyin")
    app.call("on_touch", "up", 596, 548)
    app.call("on_touch", "up", 545, 343)
    check(app.has_text(app.state.ops, "爨"),
        "no-title mode should keep the selected surname")
    app.call("on_touch", "up", 564, 416)
    check(app.store["config.json"]:find('"label":"爨"', 1, true),
        "rare surname without a title should save")

    app.call("on_touch", "up", 200, 535)
    app.call("on_touch", "up", 342, 319)
    app.call("on_input", true, "ji")
    check(app.has_text(app.state.ops, "拼音：ji · 第 1 / 4 页 · 共 103 个候选"),
        "large candidate groups should be paged")
    app.call("on_touch", "up", 569, 976)
    check(app.has_text(app.state.ops, "拼音：ji · 第 2 / 4 页 · 共 103 个候选"),
        "next page should advance candidates")
    app.call("on_touch", "up", 115, 976)
    check(app.has_text(app.state.ops, "拼音：ji · 第 1 / 4 页 · 共 103 个候选"),
        "previous page should return candidates")

    app.call("on_touch", "up", 67, 71)
    app.call("on_touch", "up", 342, 319)
    app.call("on_input", true, "xuan")
    check(app.has_text(app.state.ops, "禤"),
        "supplemental rare surname should be offered")
end)

test("plate picker selects province, validates number and clears", function()
    local app = make_app()
    app.call("on_init")
    app.call("on_key", 2)
    app.call("on_input", true, "13800000001")
    app.call("on_touch", "up", 200, 390)
    check(app.has_text(app.state.ops, "选择车牌"), "plate picker should render")
    app.call("on_touch", "up", 462, 591)
    app.call("on_input", true, "12")
    check(app.store["config.json"]:find('"plate":""', 1, true),
        "invalid plate number must not save")
    app.call("on_touch", "up", 462, 591)
    app.call("on_input", true, "B67890")
    check(app.store["config.json"]:find('"plate":"粤B67890"', 1, true),
        "province and ASCII number should compose the plate")
    app.call("on_touch", "up", 200, 390)
    app.call("on_touch", "up", 559, 246)
    check(app.store["config.json"]:find('"plate":""', 1, true),
        "clear action should remove the plate")
end)

test("write failures stay dirty and retry once on exit", function()
    for _, mode in ipairs({"false", "nil", "error"}) do
        local current_mode = mode
        local app = make_app({
            write_mode = function()
                return current_mode
            end,
        })
        app.call("on_init")
        app.call("on_key", 2)
        app.call("on_input", true, "13800000001")
        check(app.state.attempts == 1, "first write should be attempted")
        check(app.state.successes == 0, "failed write must not clear dirty state")
        current_mode = "ok"
        app.call("on_exit")
        check(app.state.attempts == 2, "exit should retry dirty state once")
        check(app.state.successes == 1, "retry should persist")
        check(app.store["config.json"] ~= nil, "retry should write config")
        app.call("on_exit")
        check(app.state.attempts == 2, "second exit callback must not rewrite")
    end
end)

test("load is defensive and version-checked", function()
    local corrupt = make_app({store = {["config.json"] = "{not-json"}})
    corrupt.call("on_init")
    check(corrupt.state.keys[1] == "退出" and corrupt.state.keys[2] == "填号码",
        "corrupt save should fall back to defaults")

    local unknown = make_app({store = {
        ["config.json"] = '{"version":99,"phone":"13800000001","label":"张先生"}',
    }})
    unknown.call("on_init")
    check(unknown.state.keys[1] == "退出" and unknown.state.keys[2] == "填号码",
        "unknown schema should fall back to defaults")

    local valid = make_app({store = {
        ["config.json"] = '{"version":1,"phone":"13800000001","label":"张先生"}',
    }})
    valid.call("on_init")
    check(valid.state.keys_visible == false
        and valid.state.keys[1] == "收起" and valid.state.keys[2] == "壁纸",
        "valid save should open the parking card with its short hint")
    valid.call("on_draw")
    check(valid.has_text(valid.state.ops, "张先生"), "label should render")
    valid.call("on_exit")
    check(valid.state.attempts == 0, "clean reload must not rewrite")
end)

test("wallpaper capture uses full panel and pixelpad flow", function()
    local app = make_app({
        store = {["config.json"] = '{"version":2,"phone":"13800000001","label":"张先生","plate":"沪A12345"}'},
    })
    app.call("on_init")
    app.call("on_key", 2)
    check(#app.state.captures == 0, "capture must wait for the clean poster refresh")
    check(app.state.timer_ms == 1200, "wallpaper should arm the delayed capture timer")
    check(app.state.flushes[#app.state.flushes].mode == "full",
        "wallpaper preparation should fully refresh the clean poster")
    check(#app.state.toasts == 0,
        "wallpaper preparation must not add an overlay before capture")
    local clean_ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    check(not app.has_text(clean_ops, "设置")
        and not app.has_text(clean_ops, "设为壁纸"),
        "the screen must be clean before the capture timer fires")

    app.state.millis = 5000
    app.call("on_timer")
    check(#app.state.captures == 1, "wallpaper timer should capture once")
    check(app.state.timer_ms == 0, "capture should stop its timer")
    local capture = app.state.captures[1]
    check(capture.options.activate == true and capture.options.clear_overlay == true,
        "lock.capture options should match Pixel Pad")
    check(not app.has_text(capture.ops, "设置")
        and not app.has_text(capture.ops, "设为壁纸"),
        "lock poster must not contain controls")
    check(app.has_text(capture.ops, "扫码联系")
        and app.has_text(capture.ops, "看到来电后，我会尽快赶来，谢谢理解。"),
        "portrait lock poster should contain the full design")
    check(app.has_text(capture.ops, "沪A·12345") and app.has_text(capture.ops, "张先生"),
        "portrait lock poster should include plate and label")
    local normal_ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    check(not app.has_text(normal_ops, "设置")
        and not app.has_text(normal_ops, "设为壁纸"),
        "normal standby should be redrawn without controls after capture")
    check(app.state.toasts[#app.state.toasts] == "已设为锁屏壁纸",
        "capture should confirm success after the delay")
    app.call("on_draw")
    check(#app.state.captures == 1, "capture must not repeat on redraw")
    check(app.state.keys_visible == false, "capture must keep the full-panel layout")
    app.call("on_exit")
    check(app.state.keys_visible == true, "exit should restore system keys")
end)

test("auto-sleep uses doze, pauses on interaction and exits on power wake", function()
    local app = make_app({
        store = {["config.json"] = '{"version":2,"phone":"13800000001","label":"张先生","plate":"沪A12345"}'},
    })
    app.call("on_init")
    app.state.millis = 7000
    app.call("on_timer")
    check(app.state.timer_ms == 0, "standby without auto-sleep keeps no timer")
    check(app.state.keep_awake == true and app.state.doze == false,
        "standby keeps always-awake until auto-sleep is enabled")

    app.call("on_touch", "up", 10, 10)
    app.call("on_touch", "up", 260, 1110)
    check(app.has_text(app.state.ops, "设置停车牌"), "modify opens settings")
    check(app.has_text(app.state.ops, "自动休眠")
        and app.has_text(app.state.ops, "空闲约 15 秒后进入浅睡"),
        "settings includes the auto-sleep card")
    check(app.has_text(app.state.ops, "触摸或物理键暂停，按电源键唤醒并退出休眠"),
        "settings explains touch, key and power interactions")
    check(app.has_text(app.state.ops, "插着电源时不会进入休眠"),
        "settings explains charging behavior")
    check(app.has_text(app.state.ops, "未开启"), "auto-sleep starts disabled")
    check(app.has_text(app.state.ops, "浅睡时屏幕仍保留停车牌"),
        "settings notes that the poster stays visible")

    app.call("on_touch", "up", 342, 964)
    check(app.state.timer_ms == 3600000, "auto-sleep arms the hourly sleep timer")
    check(app.state.doze == true, "auto-sleep enables doze")
    check(app.state.keep_awake == false, "auto-sleep releases keep_awake")
    check(app.state.keys_visible == false, "auto-sleep keeps the full-screen canvas")
    check(app.state.toasts[#app.state.toasts] == "已开启自动休眠",
        "enabling auto-sleep confirms once")
    local card_ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    check(app.has_text(card_ops, "扫码联系")
        and not app.has_text(card_ops, "设置")
        and not app.has_text(card_ops, "设为壁纸"),
        "enabling auto-sleep returns to the clean poster")

    app.call("on_touch", "up", 10, 10)
    check(app.state.doze == false and app.state.keep_awake == true,
        "touch pauses doze while controls are visible")
    check(app.state.timer_ms == 1000, "controls timer replaces the sleep timer")
    local tray_ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    check(app.has_text(tray_ops, "设为壁纸"),
        "auto-sleep keeps the set-wallpaper action")
    app.call("on_touch", "up", 10, 10)
    check(app.state.doze == true and app.state.keep_awake == false,
        "hiding controls resumes doze")
    check(app.state.timer_ms == 3600000, "resuming doze restores the sleep timer")

    app.state.millis = 7000
    app.call("on_timer")
    check(app.state.doze == true and app.state.timer_ms == 3600000,
        "sleep timer re-arms doze without a screen refresh")

    app.call("on_wake")
    check(app.state.doze == false and app.state.keep_awake == true,
        "power wake disables doze and restores keep_awake")
    check(app.state.timer_ms == 1000, "power wake shows the short control hint")
    local wake_ops = copy_ops(app.state.ops, last_clear_index(app.state.ops))
    check(app.has_text(wake_ops, "设置") and app.has_text(wake_ops, "设为壁纸"),
        "power wake restores controls on the same card")
    check(app.state.flushes[#app.state.flushes].mode == "page",
        "power wake repaints the card")
    app.state.millis = 14000
    app.call("on_timer")
    check(app.state.timer_ms == 0 and app.state.keep_awake == true
        and app.state.doze == false,
        "power wake exits auto-sleep instead of sleeping again")
    app.call("on_exit")
    check(app.state.keys_visible == true, "exit after auto-sleep restores system keys")
end)

test("auto-sleep can be cancelled from settings before doze starts", function()
    local settings = make_app({
        store = {["config.json"] = '{"version":2,"phone":"13800000001","label":"张先生","plate":"沪A12345"}'},
    })
    settings.call("on_init")
    settings.state.millis = 7000
    settings.call("on_timer")
    settings.call("on_touch", "up", 10, 10)
    settings.call("on_touch", "up", 260, 1110)
    settings.call("on_touch", "up", 342, 964)
    check(settings.state.doze, "auto-sleep is enabled")
    settings.call("on_touch", "up", 10, 10)
    settings.call("on_touch", "up", 260, 1110)
    check(settings.has_text(settings.state.ops, "已开启"),
        "settings reflects the enabled sleep state")
    check(settings.has_text(settings.state.ops, "再次点击下方按钮可关闭"),
        "settings explains how to cancel before sleep")
    check(settings.has_text(settings.state.ops, "已开启休眠"),
        "settings action switches to enabled label")
    check(settings.state.doze == false and settings.state.keep_awake == true,
        "opening settings pauses doze")
    settings.call("on_touch", "up", 342, 964)
    check(settings.state.doze == false and settings.state.keep_awake == true,
        "cancelling auto-sleep restores normal operation")
    check(settings.state.timer_ms == 0, "cancelling auto-sleep stops its timer")
    check(settings.has_text(settings.state.ops, "未开启")
        and settings.has_text(settings.state.ops, "自动休眠"),
        "settings reflects the cancelled state")
    check(settings.state.toasts[#settings.state.toasts] == "已关闭自动休眠",
        "cancelling auto-sleep confirms once")
    settings.call("on_exit")
end)

test("wallpaper capture pauses auto-sleep and resumes it afterwards", function()
    local app = make_app({
        store = {["config.json"] = '{"version":2,"phone":"13800000001","label":"张先生","plate":"沪A12345"}'},
    })
    app.call("on_init")
    app.state.millis = 7000
    app.call("on_timer")
    app.call("on_touch", "up", 10, 10)
    app.call("on_touch", "up", 260, 1110)
    app.call("on_touch", "up", 342, 964)
    check(app.state.doze and app.state.timer_ms == 3600000,
        "auto-sleep is active before wallpaper capture")
    app.call("on_key", 2)
    app.call("on_key", 2)
    check(app.state.doze == false and app.state.keep_awake == true,
        "wallpaper preparation pauses auto-sleep")
    check(app.state.timer_ms == 1200, "capture timer replaces the sleep timer")
    check(#app.state.captures == 0, "capture waits for the clean poster")
    app.state.millis = 20000
    app.call("on_timer")
    check(#app.state.captures == 1, "wallpaper capture completes")
    check(app.state.toasts[#app.state.toasts] == "已设为锁屏壁纸",
        "wallpaper capture still reports success")
    check(app.state.doze == true and app.state.keep_awake == false,
        "auto-sleep resumes after wallpaper capture")
    check(app.state.timer_ms == 3600000, "sleep timer resumes after capture")
    app.call("on_exit")
end)

test("landscape keys keep physical left/right semantics", function()
    local left_app = make_app({
        panel_width = 1216,
        panel_height = 684,
        store = {["config.json"] = '{"version":2,"phone":"13800000001","label":"","plate":""}'},
    })
    left_app.call("on_init")
    check(left_app.state.keys[1] == "壁纸" and left_app.state.keys[2] == "收起",
        "landscape labels must swap for physical sides")
    left_app.call("on_key", 2)
    check(left_app.state.exits == 0, "physical left should first close controls")
    left_app.call("on_key", 2)
    check(left_app.state.exits == 1 and #left_app.state.captures == 0,
        "physical left key in landscape should exit")

    local right_app = make_app({
        panel_width = 1216,
        panel_height = 684,
        store = {["config.json"] = '{"version":2,"phone":"13800000001","label":"","plate":""}'},
    })
    right_app.call("on_init")
    right_app.call("on_key", 0)
    check(#right_app.state.captures == 0,
        "landscape capture must also wait for the clean refresh")
    right_app.state.millis = 5000
    right_app.call("on_timer")
    check(#right_app.state.captures == 1, "physical right key should set wallpaper")
    local poster = right_app.state.captures[1].ops
    check(right_app.has_text(poster, "扫码")
        and right_app.has_text(poster, "联系")
        and right_app.has_text(poster, "挪车"),
        "landscape lock poster should use the full poster composition")
    check(not right_app.has_text(poster, "设置")
        and not right_app.has_text(poster, "设为壁纸"),
        "landscape lock poster must not contain controls")
end)

test("four viewports reject non-integers and stay in bounds", function()
    local viewports = {
        {panel_width = 684, panel_height = 1216, keys_visible = true},
        {panel_width = 1216, panel_height = 684, keys_visible = true},
        {panel_width = 684, panel_height = 1216, keys_visible = false},
        {panel_width = 1216, panel_height = 684, keys_visible = false},
    }
    for _, viewport in ipairs(viewports) do
        local card = make_app({
            panel_width = viewport.panel_width,
            panel_height = viewport.panel_height,
            keys_visible = viewport.keys_visible,
            store = {
                ["config.json"] = '{"version":2,"phone":"13800000001","label":"张先生","plate":"沪A12345"}',
            },
        })
        card.call("on_init")
        card.set_size(viewport.panel_width, viewport.panel_height)
        card.state.ops = {}
        card.call("on_draw")
        check_bounds(card)
        card.state.millis = 100000
        card.call("on_timer")
        check_bounds(card)

        local edit = make_app({
            panel_width = viewport.panel_width,
            panel_height = viewport.panel_height,
            keys_visible = viewport.keys_visible,
        })
        edit.call("on_init")
        edit.set_size(viewport.panel_width, viewport.panel_height)
        edit.state.ops = {}
        edit.call("on_draw")
        check_bounds(edit)

        local picker = make_app({
            panel_width = viewport.panel_width,
            panel_height = viewport.panel_height,
            keys_visible = viewport.keys_visible,
        })
        picker.call("on_init")
        picker.set_size(viewport.panel_width, viewport.panel_height)
        picker.call("on_key", viewport.panel_width > viewport.panel_height and 0 or 2)
        picker.call("on_input", true, "13800000001")
        picker.call(
            "on_touch",
            "up",
            viewport.panel_width > viewport.panel_height and 500 or 200,
            viewport.panel_width > viewport.panel_height and 325 or 535
        )
        check_bounds(picker)

        local plate_picker = make_app({
            panel_width = viewport.panel_width,
            panel_height = viewport.panel_height,
            keys_visible = viewport.keys_visible,
        })
        plate_picker.call("on_init")
        plate_picker.set_size(viewport.panel_width, viewport.panel_height)
        plate_picker.call("on_key", viewport.panel_width > viewport.panel_height and 0 or 2)
        plate_picker.call("on_input", true, "13800000001")
        plate_picker.call(
            "on_touch",
            "up",
            viewport.panel_width > viewport.panel_height and 500 or 200,
            viewport.panel_width > viewport.panel_height and 200 or 390
        )
        check_bounds(plate_picker)

        local configured_edit = make_app({
            panel_width = viewport.panel_width,
            panel_height = viewport.panel_height,
            keys_visible = viewport.keys_visible,
            store = {
                ["config.json"] = '{"version":2,"phone":"13800000001","label":"张先生","plate":"沪A12345"}',
            },
        })
        configured_edit.call("on_init")
        configured_edit.set_size(viewport.panel_width, viewport.panel_height)
        configured_edit.call("on_draw")
        configured_edit.call(
            "on_touch",
            "up",
            viewport.panel_width > viewport.panel_height and 674 or 260,
            viewport.panel_width > viewport.panel_height and 590 or 1110
        )
        configured_edit.state.ops = {}
        configured_edit.call("on_draw")
        check(configured_edit.has_text(configured_edit.state.ops, "自动休眠"),
            "configured edit should include the auto-sleep card")
        check_bounds(configured_edit)

        local pinyin_app = make_app({
            panel_width = viewport.panel_width,
            panel_height = viewport.panel_height,
            keys_visible = viewport.keys_visible,
            store = {
                ["config.json"] = '{"version":2,"phone":"13800000001","label":"张先生","plate":"沪A12345"}',
            },
        })
        pinyin_app.call("on_init")
        pinyin_app.set_size(viewport.panel_width, viewport.panel_height)
        pinyin_app.call("on_draw")
        pinyin_app.call(
            "on_touch",
            "up",
            viewport.panel_width > viewport.panel_height and 674 or 260,
            viewport.panel_width > viewport.panel_height and 590 or 1110
        )
        pinyin_app.call(
            "on_touch",
            "up",
            viewport.panel_width > viewport.panel_height and 520 or 200,
            viewport.panel_width > viewport.panel_height and 325 or 535
        )
        pinyin_app.call(
            "on_touch",
            "up",
            viewport.panel_width > viewport.panel_height and 400 or 342,
            viewport.panel_width > viewport.panel_height and 195 or 319
        )
        pinyin_app.call("on_input", true, "ji")
        pinyin_app.state.ops = {}
        pinyin_app.call("on_draw")
        check(pinyin_app.has_text(pinyin_app.state.ops,
            "拼音：ji · 第 1 / 4 页 · 共 103 个候选"),
            "pinyin picker should render the first candidate page")
        check_bounds(pinyin_app)
    end
end)

test("wake restores keep-awake and repaints", function()
    local app = make_app({
        store = {["config.json"] = '{"version":2,"phone":"13800000001","label":"","plate":""}'},
    })
    app.call("on_init")
    app.call("on_exit")
    app.call("on_wake")
    check(app.state.keep_awake == true, "wake should re-enable keep_awake")
    check(app.state.flushes[#app.state.flushes].mode == "page", "wake should page-refresh")
    check(app.state.exits == 0, "wake must not exit")
end)

print(string.format("parking runtime checks passed (%d tests)", passed))
