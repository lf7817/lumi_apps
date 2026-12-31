local APP_PATH = "apps/weather/src/main.lua"
local MODULE_SOURCES = {
    ["lib.weather_data"] = assert(
        io.open("apps/weather/src/lib/weather_data.lua", "r")
    ):read("a"),
}

local passed = 0

local function check(condition, message)
    if not condition then
        error(message or "assertion failed", 2)
    end
end

local function test(name, fn)
    io.write("weather: " .. name .. " ... ")
    fn()
    passed = passed + 1
    print("ok")
end

local function days_from_civil(year, month, day)
    if month <= 2 then
        year = year - 1
    end
    local era = math.floor(year / 400)
    local yoe = year - era * 400
    local shifted = month + (month > 2 and -3 or 9)
    local doy = math.floor((153 * shifted + 2) / 5) + day - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

local function civil_from_days(days)
    local z = days + 719468
    local era = math.floor(z / 146097)
    local doe = z - era * 146097
    local yoe = math.floor(
        (doe - math.floor(doe / 1460) + math.floor(doe / 36524)
            - math.floor(doe / 146096)) / 365
    )
    local year = yoe + era * 400
    local doy = doe - (
        365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100)
    )
    local mp = math.floor((5 * doy + 2) / 153)
    local day = doy - math.floor((153 * mp + 2) / 5) + 1
    local month = mp + (mp < 10 and 3 or -9)
    if month <= 2 then
        year = year + 1
    end
    return year, month, day
end

local function epoch(year, month, day, hour, minute, second)
    return days_from_civil(year, month, day) * 86400
        + hour * 3600 + minute * 60 + (second or 0)
end

local function clock_table(value)
    local days = math.floor(value / 86400)
    local seconds = value - days * 86400
    local year, month, day = civil_from_days(days)
    return {
        ok = true,
        year = year,
        month = month,
        day = day,
        hour = math.floor(seconds / 3600),
        min = math.floor((seconds % 3600) / 60),
        sec = math.floor(seconds % 60),
        wday = (days + 4) % 7,
    }
end

local function encode_value(value)
    local kind = type(value)
    if kind == "nil" then
        return "z"
    elseif kind == "boolean" then
        return value and "T" or "F"
    elseif kind == "number" then
        return "n" .. string.format("%.17g", value) .. ";"
    elseif kind == "string" then
        return "s" .. #value .. ":" .. value
    elseif kind == "table" then
        local keys = {}
        for key in pairs(value) do
            keys[#keys + 1] = key
        end
        table.sort(keys, function(a, b)
            return tostring(a) < tostring(b)
        end)
        local parts = {"t", tostring(#keys), ":"}
        for _, key in ipairs(keys) do
            parts[#parts + 1] = encode_value(key)
            parts[#parts + 1] = encode_value(value[key])
        end
        return table.concat(parts)
    end
    error("unsupported type " .. kind)
end

local function decode_value(raw)
    local position = 1
    local function read_until(marker)
        local start_pos, end_pos = raw:find(marker, position, true)
        if not start_pos then
            error("unexpected end")
        end
        local value = raw:sub(position, start_pos - 1)
        position = end_pos + 1
        return value
    end
    local function read_value()
        local tag = raw:sub(position, position)
        position = position + 1
        if tag == "z" then
            return nil
        elseif tag == "T" then
            return true
        elseif tag == "F" then
            return false
        elseif tag == "n" then
            return tonumber(read_until(";"))
        elseif tag == "s" then
            local length = tonumber(read_until(":"))
            local value = raw:sub(position, position + length - 1)
            position = position + length
            return value
        elseif tag == "t" then
            local count = tonumber(read_until(":"))
            local output = {}
            for _ = 1, count do
                local key = read_value()
                output[key] = read_value()
            end
            return output
        end
        error("bad tag")
    end
    local ok, value = pcall(read_value)
    if not ok or position ~= #raw + 1 then
        return nil, "bad encoded data"
    end
    return value
end

local function make_json()
    return {
        encode = function(value)
            return encode_value(value)
        end,
        decode = function(raw)
            return decode_value(raw)
        end,
    }
end

local BASE_CLOCK = epoch(2026, 12, 28, 14, 0, 30)
local OFFSET = 28800

local function make_fixture(temperature)
    local temperature_base = temperature or -3
    local current_utc = BASE_CLOCK - OFFSET
    local hourly = {
        time = {},
        temperature_2m = {},
        apparent_temperature = {},
        precipitation_probability = {},
        weather_code = {},
        wind_speed_10m = {},
        cloud_cover = {},
    }
    local codes = {0, 0, 1, 2, 2, 3, 3, 45, 51, 61, 63, 65, 80, 81, 82, 3, 2, 1, 0, 0, 1, 2, 3, 71}
    for index = 1, 24 do
        hourly.time[index] = current_utc + (index - 1) * 3600
        hourly.temperature_2m[index] = temperature_base + index * 0.2
        hourly.apparent_temperature[index] = temperature_base - 4 + index * 0.25
        hourly.precipitation_probability[index] = (index * 5) % 100
        hourly.weather_code[index] = codes[index]
        hourly.wind_speed_10m[index] = 1.5 + index * 0.1
        hourly.cloud_cover[index] = math.min(100, 15 * index)
    end
    local daily = {
        time = {},
        weather_code = {},
        temperature_2m_max = {},
        temperature_2m_min = {},
        apparent_temperature_max = {},
        apparent_temperature_min = {},
        sunrise = {},
        sunset = {},
        precipitation_probability_max = {},
        wind_speed_10m_max = {},
        wind_direction_10m_dominant = {},
        uv_index_max = {},
    }
    for index = 1, 7 do
        local day_offset = index - 1
        daily.time[index] = epoch(2026, 12, 28 + day_offset, 0, 0, 0) - OFFSET
        daily.weather_code[index] = codes[index]
        daily.temperature_2m_max[index] = 2 + day_offset
        daily.temperature_2m_min[index] = -5 + day_offset * 0.5
        daily.apparent_temperature_max[index] = -1 + day_offset
        daily.apparent_temperature_min[index] = -10 + day_offset * 0.5
        daily.sunrise[index] = epoch(2026, 12, 28 + day_offset, 6, 52, 0) - OFFSET
        daily.sunset[index] = epoch(2026, 12, 28 + day_offset, 17, 2, 0) - OFFSET
        daily.precipitation_probability_max[index] = 10 + day_offset * 10
        daily.wind_speed_10m_max[index] = 2.7 + day_offset * 0.4
        daily.wind_direction_10m_dominant[index] = 270 + day_offset * 15
        daily.uv_index_max[index] = 3 + day_offset * 0.2
    end
    return {
        utc_offset_seconds = OFFSET,
        current = {
            time = current_utc,
            temperature_2m = temperature_base,
            relative_humidity_2m = 56,
            apparent_temperature = -8,
            is_day = 1,
            precipitation = 0,
            weather_code = 0,
            cloud_cover = 10,
            wind_speed_10m = 2.7,
            wind_direction_10m = 288,
        },
        hourly = hourly,
        daily = daily,
    }
end

local function make_reverse_fixture(city)
    local full_city = city or "南京市"
    return {
        name = "玄武门街道",
        display_name = "玄武门街道, 玄武区, " .. full_city .. ", 江苏省, 中国",
        address = {
            suburb = "玄武门街道",
            city = "玄武区",
            state = "江苏省",
            country = "中国",
        },
    }
end

local function make_geocoding_fixture()
    return {
        results = {
            {
                name = "苏州",
                latitude = 31.2989,
                longitude = 120.5853,
                country = "中国",
                admin1 = "江苏",
                timezone = "Asia/Shanghai",
            },
            {
                name = "苏州新区",
                latitude = 31.3,
                longitude = 120.56,
                country = "中国",
                admin1 = "江苏",
                timezone = "Asia/Shanghai",
            },
        },
    }
end

local function make_ip_fixture()
    return {
        city = "上海市",
        region = "上海",
        country = "中国",
        latitude = "31.2304",
        longitude = "121.4737",
    }
end

local function boot(options)
    options = options or {}
    local state = {
        panel_w = options.panel_w or 684,
        panel_h = options.panel_h or 1216,
        keys_visible = options.keys_visible ~= false,
        now = 0,
        clock_epoch = options.clock_epoch or BASE_CLOCK,
        timer_ms = 0,
        keep_awake = false,
        keep_awake_calls = 0,
        doze = false,
        wifi_connected = options.wifi_connected ~= false,
        wifi_open_count = 0,
        wifi_ensure_count = 0,
        exit_calls = 0,
        toasts = {},
        icons = {},
        request_behavior = "ok",
        request_count = 0,
        requests = {},
        last_request = nil,
        last_request_id = nil,
        last_weather_request_id = nil,
        last_city_request_id = nil,
        last_search_request_id = nil,
        last_ip_request_id = nil,
        last_ipsb_request_id = nil,
        last_freeipapi_request_id = nil,
        ui_input_calls = 0,
        cancelled_id = nil,
        cancelled_ids = {},
        write_fail = nil,
        fs_read_error = false,
        flushes = {},
        rings = {},
        rrects = {},
        circles = {},
        text_count = 0,
        texts = {},
        text_infos = {},
        gfx_calls = 0,
        keys_left = nil,
        keys_right = nil,
    }
    local files = {}
    for path, value in pairs(options.files or {}) do
        files[path] = value
    end
    local json = make_json()

    local function viewport()
        local width, height = state.panel_w, state.panel_h
        if state.keys_visible then
            if width > height then
                width = width - 34
            else
                height = height - 34
            end
        end
        return width, height
    end

    local function integer(value, name)
        check(type(value) == "number" and value == math.floor(value),
            name .. " must be integer, got " .. tostring(value))
    end

    local function rect(x, y, width, height, name)
        integer(x, name .. ".x")
        integer(y, name .. ".y")
        integer(width, name .. ".w")
        integer(height, name .. ".h")
        local vw, vh = viewport()
        check(width >= 0 and height >= 0, name .. " negative size")
        check(
            x >= -1 and y >= -1 and x + width <= vw + 1 and y + height <= vh + 1,
            string.format("%s out of bounds: %d %d %d %d / %d %d",
                name, x, y, width, height, vw, vh)
        )
        state.gfx_calls = state.gfx_calls + 1
    end

    local function point(x, y, name)
        integer(x, name .. ".x")
        integer(y, name .. ".y")
        local vw, vh = viewport()
        check(x >= -1 and y >= -1 and x <= vw + 1 and y <= vh + 1,
            string.format("%s point out of bounds: %d %d / %d %d",
                name, x, y, vw, vh))
    end

    local function text_width(value, size)
        local units = 0
        for _, codepoint in utf8.codes(tostring(value)) do
            if codepoint == 32 then
                units = units + 0.32
            elseif codepoint >= 48 and codepoint <= 57 then
                units = units + 0.66
            elseif codepoint >= 65 and codepoint <= 90 then
                units = units + 0.68
            elseif codepoint >= 97 and codepoint <= 122 then
                units = units + 0.58
            elseif codepoint < 128 then
                units = units + 0.52
            else
                units = units + 1.0
            end
        end
        return units * size
    end

    local gfx = {
        G = {
            PAPER = 255, SURFACE = 204, RULE = 187, LINE = 153,
            MUTED = 87, INK = 13, PRESS = 170,
        },
        size = function()
            return viewport()
        end,
        clear = function(color)
            integer(color, "clear.color")
        end,
        fill = function(x, y, width, height, color)
            rect(x, y, width, height, "fill")
            integer(color, "fill.color")
        end,
        rrect = function(x, y, width, height, radius, color)
            rect(x, y, width, height, "rrect")
            integer(radius, "rrect.radius")
            integer(color, "rrect.color")
            state.rrects[#state.rrects + 1] = {
                x = x, y = y, w = width, h = height, radius = radius, color = color,
            }
        end,
        ring = function(x, y, width, height, radius, stroke, color)
            rect(x, y, width, height, "ring")
            integer(radius, "ring.radius")
            integer(stroke, "ring.stroke")
            integer(color, "ring.color")
            state.rings[#state.rings + 1] = {
                x = x, y = y, w = width, h = height, radius = radius,
            }
        end,
        circle = function(cx, cy, radius, color)
            integer(cx, "circle.cx")
            integer(cy, "circle.cy")
            integer(radius, "circle.radius")
            integer(color, "circle.color")
            point(cx - radius, cy - radius, "circle tl")
            point(cx + radius, cy + radius, "circle br")
            state.circles[#state.circles + 1] = {
                cx = cx, cy = cy, r = radius, color = color,
            }
            state.gfx_calls = state.gfx_calls + 1
        end,
        line = function(x1, y1, x2, y2, stroke, color)
            point(x1, y1, "line1")
            point(x2, y2, "line2")
            integer(stroke, "line.stroke")
            integer(color, "line.color")
            state.gfx_calls = state.gfx_calls + 1
        end,
        text = function(x, y, value, size, bold, color, align, max_width)
            integer(x, "text.x")
            integer(y, "text.y")
            integer(size, "text.size")
            integer(color, "text.color")
            integer(align or 0, "text.align")
            if max_width ~= nil then
                integer(max_width, "text.max_width")
            end
            local vw, vh = viewport()
            check(size >= 10 and size <= 260, "text size range")
            check(y >= 0 and y + math.ceil(size * 1.15) <= vh + 3,
                string.format("text y out: %d size=%d H=%d text=%s", y, size, vh, tostring(value)))
            local width = text_width(value, size)
            if max_width then
                width = math.min(width, max_width)
            end
            local align_value = align or 0
            if align_value == 0 then
                check(x >= 0 and x + width <= vw + 5, "left text x out: " .. tostring(value))
            elseif align_value == 1 then
                check(x - width * 0.5 >= -5 and x + width * 0.5 <= vw + 5,
                    "center text x out: " .. tostring(value))
            else
                check(x - width >= -5 and x <= vw + 5, "right text x out: " .. tostring(value))
            end
            state.text_count = state.text_count + 1
            state.texts[#state.texts + 1] = tostring(value)
            state.text_infos[#state.text_infos + 1] = {
                text = tostring(value),
                x = x,
                y = y,
                size = size,
                color = color or 13,
                max_width = max_width,
                measured = text_width(value, size),
            }
            state.gfx_calls = state.gfx_calls + 1
        end,
        text_w = function(value, size)
            integer(size, "text_w.size")
            return text_width(value, size)
        end,
        icon = function(name, x, y, size, stroke, color)
            state.icons[#state.icons + 1] = {
                name = name,
                x = x,
                y = y,
                size = size,
                stroke = stroke,
                color = color,
            }
            rect(x, y, size, size, "icon")
            integer(stroke, "icon.stroke")
            integer(color, "icon.color")
        end,
        flush = function(mode, x, y, width, height)
            state.flushes[#state.flushes + 1] = {mode = mode, x = x, y = y, w = width, h = height}
            if x ~= nil then
                rect(x, y, width, height, "flush")
            end
            check(mode == "page" or mode == "full" or mode == "fast", "bad flush mode")
        end,
    }

    local sys = {
        millis = function() return state.now end,
        time = function() return clock_table(state.clock_epoch) end,
        battery = function() return 86 end,
        lang = function() return "zh" end,
        keys = function(left, right)
            state.keys_left, state.keys_right = left, right
        end,
        keys_visible = function(value)
            if value == nil then
                return state.keys_visible
            end
            state.keys_visible = value == true
            return state.keys_visible
        end,
        set_timer = function(value)
            integer(value, "timer")
            check(value >= 0, "negative timer")
            state.timer_ms = value
        end,
        keep_awake = function(value)
            state.keep_awake_calls = state.keep_awake_calls + 1
            state.keep_awake = value == true
        end,
        doze = function(value)
            state.doze = value == true
            return true
        end,
        wifi_status = function()
            return state.wifi_connected, state.wifi_connected and "test-wifi" or "", true
        end,
        open_wifi = function()
            state.wifi_open_count = state.wifi_open_count + 1
            return true
        end,
        wifi_ensure = function()
            state.wifi_ensure_count = state.wifi_ensure_count + 1
            return true
        end,
        toast = function(text)
            state.toasts[#state.toasts + 1] = text
        end,
        exit = function()
            state.exit_calls = state.exit_calls + 1
        end,
    }

    local fs = {
        read = function(path)
            if state.fs_read_error then
                error("read failed")
            end
            return files[path]
        end,
        write = function(path, value)
            if state.write_fail == "error" then
                error("write failed")
            elseif state.write_fail == "false" then
                return false
            elseif state.write_fail == "nil_err" then
                return nil, "disk full"
            end
            files[path] = value
            return true
        end,
        exists = function(path) return files[path] ~= nil end,
        remove = function(path) files[path] = nil end,
        list = function() return {} end,
    }

    local net = {
        request = function(request_options)
            state.request_count = state.request_count + 1
            if state.request_behavior == "no_wifi" then
                return nil, "no_wifi"
            elseif state.request_behavior == "busy" then
                return nil, "busy"
            end
            local id = state.request_count
            state.requests[id] = request_options
            state.last_request = request_options
            state.last_request_id = id
            local request_url = tostring(request_options.url)
            if request_url:find("geocoding-api.open-meteo.com", 1, true) then
                state.last_search_request_id = id
            elseif request_url:find("ip-api.com", 1, true) then
                state.last_ip_request_id = id
            elseif request_url:find("api.ip.sb", 1, true) then
                state.last_ip_request_id = id
                state.last_ipsb_request_id = id
            elseif request_url:find("freeipapi.com", 1, true) then
                state.last_ip_request_id = id
                state.last_freeipapi_request_id = id
            elseif request_url:find("api.open-meteo.com", 1, true) then
                state.last_weather_request_id = id
            elseif request_url:find("nominatim.openstreetmap.org", 1, true) then
                state.last_city_request_id = id
            end
            return id
        end,
        cancel = function(id)
            state.cancelled_id = id
            state.cancelled_ids[#state.cancelled_ids + 1] = id
        end,
        status = function()
            return {
                wifi_on = state.wifi_connected,
                connected = state.wifi_connected,
                ssid = state.wifi_connected and "test-wifi" or "",
                level = state.wifi_connected and 3 or 0,
                active = 0,
                max_slots = 4,
            }
        end,
        open_wifi = function()
            state.wifi_open_count = state.wifi_open_count + 1
            return true
        end,
    }

    local env = setmetatable({
        gfx = gfx,
        sys = sys,
        fs = fs,
        json = json,
        net = net,
        ui = {
            input = function(options)
                state.ui_input_calls = state.ui_input_calls + 1
                state.last_ui_input = options
                return true
            end,
        },
    }, {__index = _G})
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
            "@apps/weather/src/" .. name:gsub("%.", "/") .. ".lua",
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
    local chunk, load_error = loadfile(APP_PATH, "t", env)
    check(chunk, "load weather app: " .. tostring(load_error))
    local api = chunk()
    return {
        env = env,
        api = api,
        state = state,
        files = files,
        fs = fs,
        net = net,
        json = json,
        set_panel = function(width, height, keys)
            state.panel_w, state.panel_h = width, height
            state.keys_visible = keys ~= false
        end,
        advance = function(milliseconds)
            state.now = state.now + milliseconds
            state.clock_epoch = state.clock_epoch + milliseconds / 1000
        end,
        set_clock = function(value)
            state.clock_epoch = value
        end,
        save_text = function()
            return files["save.json"]
        end,
    }
end

local function complete_weather(b, fixture)
    check(b.state.last_weather_request_id ~= nil, "missing pending weather request")
    b.env.on_net(
        b.state.last_weather_request_id,
        true,
        200,
        b.json.encode(fixture or make_fixture())
    )
end

local function complete_city(b, data)
    check(b.state.last_city_request_id ~= nil, "missing pending city request")
    b.env.on_net(
        b.state.last_city_request_id,
        true,
        200,
        b.json.encode(data or make_reverse_fixture())
    )
end

local function complete_ip(b, data)
    check(b.state.last_ip_request_id ~= nil, "missing pending IP request")
    b.env.on_net(
        b.state.last_ip_request_id,
        true,
        200,
        b.json.encode(data or make_ip_fixture())
    )
end

local function fail_ip(b)
    local attempts = 0
    while b.api.state().ip.id ~= nil and attempts < 10 do
        b.env.on_net(b.api.state().ip.id, false, 0, "")
        attempts = attempts + 1
    end
    check(attempts > 0, "missing pending IP request")
end

local function set_editor_values(b, lat, lon)
    b.api.state().editor.lat = lat
    b.api.state().editor.lon = lon
end

local function has_text(texts, needle)
    for _, value in ipairs(texts) do
        if tostring(value):find(needle, 1, true) then
            return true
        end
    end
    return false
end

local function boot_ready(options)
    local b = boot(options)
    b.env.on_init()
    if b.api.state().ip.id then
        complete_ip(b, options and options.ip or make_ip_fixture())
    end
    if b.api.state().pending_id then
        complete_weather(b, make_fixture())
    end
    if b.api.state().reverse_id then
        complete_city(b, make_reverse_fixture())
    end
    return b
end

test("input validation and keypad do not write before save", function()
    local b = boot()
    b.env.on_init()
    check(b.api.state().screen == "home", "first launch should use default Beijing")
    check(b.api.state().location.lat == 39.9042, "default latitude is Beijing")
    check(b.api.state().location.lon == 116.4074, "default longitude is Beijing")
    check(b.state.request_count == 1, "first launch starts one IP lookup")
    check(b.state.last_ip_request_id == 1, "fresh launch asks the IP service for the city")
    check(b.api.state().ip.state == "loading", "IP lookup starts loading")
    check(b.api.state().weather == nil, "weather waits for the IP lookup")
    local requests_before = b.state.request_count
    b.api.actions.open_location()
    check(b.api.state().screen == "location", "Edit opens the location hub first")
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "正在定位当前城市"), "location hub starts with IP lookup")
    check(has_text(b.state.texts, "搜索城市"), "location hub offers manual city search")
    check(has_text(b.state.texts, "经纬度") and has_text(b.state.texts, "WGS84 备用"),
        "coordinates stay as a fallback link")
    check(not has_text(b.state.texts, "纬度 LAT"), "coordinate keypad is hidden on the hub")
    b.api.actions.open_editor()
    check(b.api.state().screen == "editor", "fallback link opens the coordinate editor")
    check(b.state.cancelled_id == 1, "opening the fallback cancels the pending IP lookup")
    for index = 1, 30 do
        b.api.actions.editor_key(tostring(index % 10))
    end
    check(b.files["save.json"] == nil, "transient input must not persist")
    check(not b.api.state().save_dirty, "transient input must not dirty save")
    set_editor_values(b, "91", "121")
    b.api.actions.editor_save()
    check(b.api.state().screen == "editor", "invalid latitude must stay in editor")
    check(b.api.state().editor.error ~= nil, "invalid latitude needs message")
    check(b.state.request_count == requests_before, "invalid input must not request weather")
    set_editor_values(b, "31.2304", "121.4737")
    b.api.actions.editor_save()
    check(b.api.state().screen == "home", "valid input should open home")
    check(b.files["save.json"] ~= nil, "location must be saved")
    check(not b.api.state().save_dirty, "successful save clears dirty flag")
    check(b.state.request_count == requests_before + 1, "valid save cancels old and starts one request")
    check(b.state.cancelled_id == 1, "old IP lookup stays cancelled")
    check(#b.api.url() <= 1023, "request URL must stay below firmware limit")
    check(b.api.url():find("forecast_hours=24", 1, true), "URL must request 24 hours")
    check(b.api.url():find("forecast_days=7", 1, true), "URL must request 7 days")
    b.env.on_exit()
end)

test("weather response updates cache and all pages draw in four viewports", function()
    local b = boot_ready()
    check(b.api.state().weather ~= nil, "weather should be normalized")
    check(b.api.state().weather.current.code == 0, "current code should parse")
    check(b.api.state().fetch_state == "idle", "fetch should be idle after success")
    check(#b.save_text() < 20000, "full progress save should remain small")
    for _, panel in ipairs({
        {684, 1216, true},
        {684, 1216, false},
        {1216, 684, true},
        {1216, 684, false},
    }) do
        b.set_panel(panel[1], panel[2], panel[3])
        b.api.actions.go_screen("home")
        b.env.on_draw()
        b.api.actions.go_screen("hourly")
        b.env.on_draw()
        b.api.actions.go_screen("daily")
        b.env.on_draw()
        b.api.actions.open_location()
        b.env.on_draw()
        b.api.actions.open_editor()
        b.env.on_draw()
        b.api.actions.editor_cancel()
        b.api.actions.location_cancel()
    end
    check(b.state.gfx_calls > 500, "viewports should render actual content")
    b.env.on_exit()
end)

test("hourly info strip sits between the detail card and footer", function()
    local b = boot_ready()
    b.set_panel(684, 1216, true)
    b.api.actions.go_screen("hourly")
    b.state.rrects = {}
    b.state.texts = {}
    b.env.on_draw()
    local info_strip = nil
    for _, item in ipairs(b.state.rrects) do
        if item.x == 26 and item.w == 632 and item.h == 66 then
            info_strip = item
        end
    end
    check(info_strip ~= nil, "hourly info strip is drawn")
    check(info_strip.y == 1038, "info strip follows the detail card")
    check(info_strip.y + info_strip.h == 1104,
        "info strip leaves room for the footer")
    check(has_text(b.state.texts, "本页降水概率最高："),
        "info strip states the page peak rain chance")
    check(has_text(b.state.texts, "每页覆盖 6 小时"),
        "info strip explains the pagination")
    b.env.on_exit()
end)

test("hourly pager label fits the page and hour range in both orientations", function()
    local b = boot_ready()
    for _, panel in ipairs({
        {684, 1216, true},
        {1216, 684, true},
    }) do
        b.set_panel(panel[1], panel[2], panel[3])
        b.api.actions.go_screen("hourly")
        b.state.text_infos = {}
        b.env.on_draw()
        local found = false
        for _, item in ipairs(b.state.text_infos) do
            if item.text:find(" / ", 1, true) and item.text:find(" · ", 1, true)
                and item.text:find("时", 1, true) then
                found = true
                check(item.max_width ~= nil, "pager label has a bounded width")
                check(item.max_width >= item.measured,
                    "pager label is not truncated at " .. panel[1] .. "x" .. panel[2])
            end
        end
        check(found, "hourly pager label is drawn")
    end
    b.env.on_exit()
end)

test("hourly temperature and precipitation percent keep a clear vertical gap", function()
    local b = boot_ready()
    for _, case in ipairs({
        {screen = "home", panel = {684, 1216, true}, temp_size = 32, prob_size = 16},
        {screen = "home", panel = {1216, 684, true}, temp_size = 27, prob_size = 14},
        {screen = "hourly", panel = {684, 1216, true}, temp_size = 38, prob_size = 17},
        {screen = "hourly", panel = {1216, 684, true}, temp_size = 31, prob_size = 14},
    }) do
        b.set_panel(case.panel[1], case.panel[2], case.panel[3])
        b.api.actions.go_screen(case.screen)
        b.state.text_infos = {}
        b.env.on_draw()
        local temps = {}
        local probs = {}
        for _, item in ipairs(b.state.text_infos) do
            if item.text:match("^%-?%d+$") and item.size == case.temp_size then
                temps[#temps + 1] = item
            elseif item.text:match("^%d+%%$") and item.size == case.prob_size then
                probs[#probs + 1] = item
            end
        end
        check(#probs > 0, "hourly percentages are drawn")
        for _, prob in ipairs(probs) do
            local best_gap = nil
            for _, temp in ipairs(temps) do
                local center = temp.x + temp.measured * 0.5
                if math.abs(center - prob.x) <= 1.0 and temp.y < prob.y then
                    local gap = prob.y - (temp.y + temp.size)
                    if best_gap == nil or gap < best_gap then
                        best_gap = gap
                    end
                end
            end
            check(best_gap ~= nil, "temperature above percent in same column")
            check(best_gap >= 4,
                "temperature and precipitation percent need a clear gap: "
                    .. tostring(best_gap))
        end
    end
    b.env.on_exit()
end)

test("centered hourly temperatures align by the number, not the degree sign", function()
    local b = boot_ready()
    for _, case in ipairs({
        {screen = "home", panel = {684, 1216, true}, temp_size = 32, prob_size = 16},
        {screen = "home", panel = {1216, 684, true}, temp_size = 27, prob_size = 14},
        {screen = "hourly", panel = {684, 1216, true}, temp_size = 38, prob_size = 17},
        {screen = "hourly", panel = {1216, 684, true}, temp_size = 31, prob_size = 14},
    }) do
        b.set_panel(case.panel[1], case.panel[2], case.panel[3])
        b.api.actions.go_screen(case.screen)
        b.state.text_infos = {}
        b.env.on_draw()
        local probs = {}
        local numbers = {}
        local degrees = {}
        for _, item in ipairs(b.state.text_infos) do
            if item.text:match("^%d+%%$") and item.size == case.prob_size then
                probs[#probs + 1] = item
            elseif item.size == case.temp_size and item.text == "°" then
                degrees[#degrees + 1] = item
            elseif item.size == case.temp_size and item.text:match("^%-?%d+$") then
                numbers[#numbers + 1] = item
            end
        end
        check(#probs > 0, "hourly percentages are drawn")
        check(#degrees > 0, "degree sign is drawn separately from the number")
        for _, prob in ipairs(probs) do
            local matched = false
            for _, number in ipairs(numbers) do
                local center = number.x + number.measured * 0.5
                if number.y < prob.y and math.abs(center - prob.x) <= 1.0 then
                    local degree_ok = false
                    for _, degree in ipairs(degrees) do
                        if degree.y == number.y
                            and math.abs(degree.x - (number.x + number.measured)) <= 1.5 then
                            degree_ok = true
                            break
                        end
                    end
                    check(degree_ok, "degree sign sits immediately right of the number")
                    matched = true
                    break
                end
            end
            check(matched, "temperature number center aligns with its column center")
        end
    end
    b.env.on_exit()
end)

test("landscape home right column bottom aligns with the hero card", function()
    local b = boot_ready()
    b.set_panel(1216, 684, false)
    b.api.actions.go_screen("home")
    b.state.rrects = {}
    b.env.on_draw()
    local hero_bottom = nil
    local preview_bottom = nil
    local hero_color = nil
    for _, item in ipairs(b.state.rrects) do
        if item.x == 24 and item.w == 326 and item.h >= 500 then
            hero_bottom = item.y + item.h
            hero_color = item.color
        elseif item.x == 366 and item.w == 826 and item.y > 300 then
            preview_bottom = item.y + item.h
        end
    end
    check(hero_bottom ~= nil, "hero card is drawn")
    check(hero_color == 187, "landscape hero uses the light-gray fill")
    check(preview_bottom ~= nil, "hourly preview card is drawn")
    check(preview_bottom == hero_bottom,
        "right column bottom aligns with the hero card bottom")
    b.env.on_exit()
end)

test("landscape hero keeps the vertical weather layout aligned", function()
    local b = boot_ready()
    b.set_panel(1216, 684, false)
    b.api.actions.go_screen("home")
    b.state.text_infos = {}
    b.state.circles = {}
    b.state.rrects = {}
    b.env.on_draw()
    local degree, sun, range, feels, date
    for _, item in ipairs(b.state.text_infos) do
        if item.text == "°" and item.size >= 48 and item.size <= 82 then
            degree = item
        elseif item.size == 19 and item.text:find("月", 1, true) then
            date = item
        elseif item.size == 21 and item.text:find("最高", 1, true) then
            range = item
        elseif item.size == 17 and item.text:find("体感", 1, true) then
            feels = item
        end
    end
    for _, item in ipairs(b.state.circles) do
        if item.cx < 350 and item.color == 13 and item.r >= 27 and item.r <= 29 then
            sun = item
        end
    end
    local condition_pill
    for _, item in ipairs(b.state.rrects) do
        if item.color == 13 and item.radius == 24 and item.h == 47 then
            condition_pill = item
        end
    end
    check(degree ~= nil and sun ~= nil,
        "landscape hero temperature and weather icon render")
    check(date ~= nil and date.x == 187, "landscape date is centered in the hero")
    check(range ~= nil and feels ~= nil, "landscape bottom row renders")
    check(condition_pill ~= nil, "landscape condition uses the black pill")
    check(math.abs((range.y + 21 * 0.575) - (feels.y + 17 * 0.575)) <= 1.5,
        "landscape range and feels pills share the same center line")
    check(condition_pill.y > sun.cy,
        "condition pill sits below the weather icon")
    check(condition_pill.y - (sun.cy + 49) >= 16,
        "condition pill leaves safe space below the weather icon")
    check(math.abs(condition_pill.x + condition_pill.w * 0.5 - sun.cx) <= 2,
        "condition pill is centered under the weather icon")
    b.env.on_exit()
end)

test("portrait hero keeps breathing room around the temperature", function()
    local b = boot_ready()
    b.set_panel(684, 1216, false)
    b.api.actions.go_screen("home")
    b.state.text_infos = {}
    b.state.rrects = {}
    b.state.circles = {}
    b.env.on_draw()
    local number, degree, condition, date, hero, feel_text, range_text
    for _, item in ipairs(b.state.text_infos) do
        if item.size == 156 and item.text:match("^%-?%d+$") then
            number = item
        elseif item.size == 80 and item.text == "°" then
            degree = item
        elseif item.size == 32 and item.text == "晴朗" then
            condition = item
        elseif item.size == 22 and item.text:find("月", 1, true) then
            date = item
        elseif item.size == 18 and item.text:find("体感", 1, true) then
            feel_text = item
        elseif item.size == 24 and item.text:find("最高", 1, true) then
            range_text = item
        end
    end
    local condition_pill, feel_pill
    for _, item in ipairs(b.state.rrects) do
        if item.x == 26 and item.w == 632 and item.h == 286 and item.radius == 28 then
            hero = item
        elseif item.color == 13 and item.radius == 25 and item.h == 49 then
            condition_pill = item
        elseif item.color == 204 and item.radius == 17 and item.h == 34 then
            feel_pill = item
        end
    end
    local sun
    for _, item in ipairs(b.state.circles) do
        if item.cx > 500 and item.color == 13 and item.r >= 28 and item.r <= 30 then
            sun = item
        end
    end
    check(number ~= nil and degree ~= nil and condition ~= nil and date ~= nil,
        "hero date, temperature, degree and condition are drawn")
    check(feel_text ~= nil and range_text ~= nil,
        "hero range and feels labels are drawn")
    check(hero ~= nil, "portrait hero uses the compact card size")
    check(hero.color == 187, "portrait hero uses the light-gray fill")
    check(condition_pill ~= nil, "hero condition uses the black pill")
    check(feel_pill ~= nil and sun ~= nil, "hero feels pill and weather icon are drawn")
    check(number.x == 66, "portrait hero uses the wider left inset")
    check(sun.cx == 568 and feel_pill.x + feel_pill.w == 618,
        "portrait hero uses the wider right inset")
    check(condition_pill.y - (sun.cy + 50) >= 12,
        "weather icon leaves clear space above the condition pill")
    check(feel_pill.y - (condition_pill.y + condition_pill.h) >= 10,
        "condition pill leaves clear space above the feels pill")
    check(number.color == 13 and degree.color == 13 and condition.color == 255,
        "hero temperature and degree use ink while the pill text uses paper")
    check(date.color == 87, "hero date uses the muted color")
    check(degree.x >= number.x + number.measured, "degree sign stays right of the number")
    check(date.y + date.size + 6 <= number.y,
        "date leaves clear space above the temperature")
    check(number.y + number.size + 8 <= range_text.y,
        "temperature leaves clear space above the range line")
    check(math.abs((feel_text.y + 18 * 0.575) - (range_text.y + 24 * 0.575)) <= 1.5,
        "portrait range and feels labels share the same center line")
    b.env.on_exit()
end)

test("forecast preview marks the current hour with a light-gray cell", function()
    local b = boot_ready()
    for _, case in ipairs({
        {panel = {684, 1216, false}, radius = 18, min_x = 26, min_y = 890},
        {panel = {1216, 684, false}, radius = 15, min_x = 366, min_y = 330},
    }) do
        b.set_panel(case.panel[1], case.panel[2], case.panel[3])
        b.api.actions.go_screen("home")
        b.state.rrects = {}
        b.env.on_draw()
        local light_cell, dark_cell = false, false
        for _, item in ipairs(b.state.rrects) do
            if item.x >= case.min_x and item.y >= case.min_y
                and item.radius == case.radius then
                if item.color == 204 then
                    light_cell = true
                elseif item.color == 13 then
                    dark_cell = true
                end
            end
        end
        check(light_cell, "current hour preview cell uses the light surface fill")
        check(not dark_cell, "current hour preview cell must not use the black fill")
    end
    b.env.on_exit()
end)

test("reverse geocoding fills and caches the city without blocking weather", function()
    local b = boot()
    b.env.on_init()
    fail_ip(b)
    check(b.state.last_weather_request_id ~= nil,
        "IP failure falls back to default Beijing weather")
    complete_weather(b, make_fixture())
    check(b.state.last_city_request_id ~= nil, "weather success starts one city lookup")
    local city_request = b.state.requests[b.state.last_city_request_id]
    check(city_request.url:find("nominatim.openstreetmap.org/reverse", 1, true),
        "city lookup uses Nominatim reverse endpoint")
    check(city_request.url:find("accept%-language=zh%-CN"), "city lookup requests Chinese")
    complete_city(b, make_reverse_fixture("南京市"))
    check(b.api.state().city == "南京市", "Chinese city is extracted from display_name")
    local saved = b.json.decode(b.save_text())
    check(saved.city == "南京市", "city is cached in save.json")
    check(b.api.state().weather ~= nil, "city lookup keeps weather")
    b.env.on_exit()

    local failed = boot()
    failed.env.on_init()
    fail_ip(failed)
    complete_weather(failed, make_fixture())
    local request_id = failed.state.last_city_request_id
    failed.env.on_net(request_id, true, 500, "")
    check(failed.api.state().city == nil, "city failure falls back to coordinates")
    check(failed.api.state().weather ~= nil, "city failure does not clear weather")
    failed.env.on_exit()
end)

test("city-name search gets coordinates while keeping coordinate input", function()
    local b = boot()
    b.env.on_init()
    local first_request = b.state.last_ip_request_id
    check(first_request ~= nil, "first launch has a pending IP lookup")
    b.api.actions.open_location()
    check(b.api.state().screen == "location", "location hub opens first")
    b.api.actions.open_city_search()
    check(b.state.ui_input_calls == 1, "city search opens the system text input")
    check(b.state.last_ui_input.max_len == 48, "city input has a bounded length")
    b.env.on_input(true, "苏州")
    check(b.api.state().screen == "search", "submitted city opens search screen")
    check(b.api.state().search.state == "loading", "search starts in loading state")
    local search_id = b.state.last_search_request_id
    check(search_id ~= nil, "search starts a geocoding request")
    local request = b.state.requests[search_id]
    check(request.url:find("geocoding%-api%.open%-meteo%.com/v1/search"), "uses Open-Meteo geocoding")
    check(request.url:find("count=5", 1, true), "requests five city candidates")
    check(request.url:find("language=zh", 1, true), "requests Chinese city names")
    b.env.on_net(search_id, true, 200, b.json.encode(make_geocoding_fixture()))
    check(b.api.state().search.state == "results", "results populate search screen")
    check(#b.api.state().search.results == 2, "search keeps bounded result rows")
    for _, panel in ipairs({
        {684, 1216, true}, {684, 1216, false},
        {1216, 684, true}, {1216, 684, false},
    }) do
        b.set_panel(panel[1], panel[2], panel[3])
        b.env.on_draw()
    end
    b.set_panel(684, 1216, true)
    b.api.actions.search_result(1)
    check(b.api.state().location.lat == 31.2989, "selected city supplies latitude")
    check(b.api.state().location.lon == 120.5853, "selected city supplies longitude")
    check(b.api.state().city == "苏州", "selected city name is stored")
    check(b.api.state().city_source == "geocoding", "search result records geocoding source")
    check(b.api.state().weather == nil, "changing city clears old weather")
    check(b.state.cancelled_ids[#b.state.cancelled_ids] == first_request,
        "pending IP lookup is cancelled")
    local saved = b.json.decode(b.save_text())
    check(saved.city == "苏州" and saved.city_source == "geocoding", "city search result is persisted")
    check(b.api.state().reverse_id == nil, "search result skips unnecessary reverse lookup")
    complete_weather(b, make_fixture())
    check(b.api.state().weather ~= nil, "selected city immediately loads weather")
    check(b.api.state().reverse_id == nil, "weather success does not reverse-geocode a known city")
    b.env.on_exit()

    local empty = boot()
    empty.env.on_init()
    empty.api.actions.open_location()
    empty.api.actions.open_city_search()
    empty.env.on_input(true, "不存在城市")
    local empty_id = empty.state.last_search_request_id
    empty.env.on_net(empty_id, true, 200, empty.json.encode({}))
    check(empty.api.state().search.state == "empty", "empty result has a clear state")
    check(empty.api.state().screen == "search", "empty result stays on search screen")
    empty.env.on_key(0)
    check(empty.api.state().screen == "location", "left key returns to the location hub")
    empty.api.actions.open_editor()
    empty.api.actions.open_city_search()
    empty.api.actions.search_cancel()
    check(empty.api.state().screen == "editor",
        "search returns to coordinate editor when opened from the fallback")
    empty.env.on_exit()
end)

test("manual refresh is single-flight and stale or failed callbacks preserve weather", function()
    local b = boot_ready()
    local before = b.save_text()
    local writes_before = b.state.request_count
    b.api.actions.manual_refresh()
    local first_id = b.state.last_request_id
    b.api.actions.manual_refresh()
    check(b.state.request_count == writes_before + 1, "second refresh must not duplicate pending request")
    b.env.on_net(first_id, false, 0, "")
    check(b.api.state().weather ~= nil, "failed refresh keeps previous weather")
    check(b.save_text() == before, "failed refresh must not rewrite cache")
    b.api.actions.manual_refresh()
    local second_id = b.state.last_request_id
    local newer_id = second_id
    b.env.on_net(first_id, true, 200, b.json.encode(make_fixture(99)))
    check(b.api.state().weather.current.temp ~= 99, "stale callback must be ignored")
    b.env.on_net(newer_id, true, 200, "{broken")
    check(b.api.state().weather ~= nil, "invalid JSON keeps previous weather")
    b.api.actions.manual_refresh()
    local third_id = b.state.last_request_id
    b.env.on_net(third_id, true, 200, b.json.encode(make_fixture(4)))
    check(b.api.state().weather.current.temp == 4, "new valid response replaces weather")
    b.env.on_exit()
end)

test("write failure modes keep dirty state and retry once on exit", function()
    for _, mode in ipairs({"false", "nil_err", "error"}) do
        local b = boot()
        b.env.on_init()
        b.api.actions.open_editor()
        set_editor_values(b, "31.2304", "121.4737")
        b.state.write_fail = mode
        b.api.actions.editor_save()
        check(b.api.state().save_dirty, "write failure must keep dirty flag: " .. mode)
        check(b.api.state().storage_warning, "write failure should show storage warning: " .. mode)
        check(b.state.request_count == 2, "request may continue after failed local save")
        b.state.write_fail = nil
        b.env.on_exit()
        check(not b.api.state().save_dirty, "exit should retry and clear dirty: " .. mode)
        check(b.files["save.json"] ~= nil, "exit retry should write save: " .. mode)
    end
    local b = boot_ready()
    local before_request_count = b.state.request_count
    b.state.write_fail = "false"
    b.api.actions.manual_refresh()
    b.env.on_net(b.state.last_request_id, true, 200, b.json.encode(make_fixture(7)))
    check(b.api.state().save_dirty, "failed weather checkpoint stays dirty")
    b.state.write_fail = nil
    local writes = 0
    local original_write = b.fs.write
    b.fs.write = function(path, value)
        writes = writes + 1
        return original_write(path, value)
    end
    b.env.on_exit()
    b.env.leave_app()
    check(writes == 1, "exit and leave_app must perform at most one fallback write")
    check(b.state.request_count >= before_request_count, "history sanity")
end)

test("save round-trip, corrupt file and unknown version fallback", function()
    local first = boot_ready()
    local raw = first.save_text()
    local second = boot({files = {["save.json"] = raw}})
    second.env.on_init()
    check(second.api.state().screen == "home", "valid save should restore home")
    check(second.api.state().location.lat == 31.2304, "location lat round-trip")
    check(second.api.state().location.lon == 121.4737, "location lon round-trip")
    check(second.api.state().city == "上海市", "IP city round-trip")
    check(second.api.state().city_source == "ip", "IP source round-trip")
    check(second.api.state().ip.id == nil, "saved location skips automatic IP lookup")
    check(second.state.request_count == 0, "fresh saved weather skips startup requests")
    check(second.api.state().weather ~= nil, "weather round-trip")
    second.env.on_draw()
    second.env.on_exit()

    local legacy = first.json.encode({
        version = 1,
        location = {lat = 32.0603, lon = 118.7969},
        location_is_default = true,
        city = "南京市",
        weather = first.api.state().weather,
    })
    local migrated = boot({files = {["save.json"] = legacy}})
    migrated.env.on_init()
    check(migrated.api.state().location.lat == 39.9042,
        "legacy default save normalizes to Beijing latitude")
    check(migrated.api.state().location.lon == 116.4074,
        "legacy default save normalizes to Beijing longitude")
    check(migrated.api.state().location_is_default,
        "legacy default save keeps the default marker")
    check(migrated.api.state().weather == nil,
        "legacy default weather cache is discarded")
    migrated.env.on_exit()

    local corrupt = boot({files = {["save.json"] = "not valid"}})
    corrupt.env.on_init()
    check(corrupt.api.state().screen == "home", "corrupt save falls back to default Beijing")
    check(corrupt.api.state().location.lat == 39.9042, "corrupt save uses default latitude")
    check(corrupt.api.state().weather == nil, "corrupt save discards invalid top-level data")
    check(corrupt.state.last_ip_request_id ~= nil, "corrupt save restarts IP lookup")

    local unknown = make_json().encode({
        version = 999,
        location = {lat = 1, lon = 2},
    })
    local unknown_boot = boot({files = {["save.json"] = unknown}})
    unknown_boot.env.on_init()
    check(unknown_boot.api.state().screen == "home", "unknown version falls back to defaults")
    check(unknown_boot.api.state().location.lat == 39.9042, "unknown version uses default latitude")

    local invalid_weather = make_json().encode({
        version = 1,
        location = {lat = 31.2, lon = 121.4},
        weather = {utc_offset = 28800, current = {}, hourly = {}, daily = {}},
    })
    local partial = boot({files = {["save.json"] = invalid_weather}})
    partial.env.on_init()
    check(partial.api.state().location ~= nil, "valid location survives invalid weather")
    check(partial.api.state().weather == nil, "invalid weather is discarded")

    local full = first.json.decode(raw)
    local orphan_weather = first.json.encode({
        version = 1,
        weather = full.weather,
    })
    local orphan = boot({files = {["save.json"] = orphan_weather}})
    orphan.env.on_init()
    check(orphan.api.state().location.lat == 39.9042, "orphan weather falls back to Beijing")
    check(orphan.api.state().weather == nil, "weather without a saved location is discarded")
end)

test("changing location drops the previous location weather cache", function()
    local b = boot_ready()
    b.api.actions.manual_refresh()
    local old_request = b.state.last_request_id
    b.api.actions.open_editor()
    set_editor_values(b, "30", "121")
    b.api.actions.editor_save()
    check(b.api.state().weather == nil, "old location weather must not follow new coordinates")
    check(b.api.state().city == nil, "old location city must not follow new coordinates")
    local saved = b.json.decode(b.save_text())
    check(saved.location.lat == 30, "new location saved")
    check(saved.weather == nil, "stale weather omitted from checkpoint")
    check(saved.city == nil, "stale city omitted from checkpoint")
    check(b.api.state().pending_id ~= nil, "new location starts a fresh request")
    check(b.state.cancelled_id == old_request, "old in-flight request must be cancelled")
    check(b.api.state().pending_id ~= old_request, "new location must get a new request id")
    b.env.on_net(old_request, true, 200, b.json.encode(make_fixture(99)))
    check(b.api.state().weather == nil, "old location callback must be ignored")
    b.env.on_exit()
end)

test("global sleep action keeps the current page and refreshes periodically", function()
    local b = boot_ready()
    for _, screen in ipairs({"home", "hourly", "daily"}) do
        b.api.actions.go_screen(screen)
        b.state.texts = {}
        b.env.on_draw()
        check(not has_text(b.state.texts, "自动休眠"),
            "forecast pages no longer carry the topbar sleep button")
    end
    b.api.actions.go_screen("daily")
    local requests_before = b.state.request_count
    b.api.actions.open_location()
    check(b.api.state().location_return == "daily",
        "settings remembers the page that opened it")
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "设置"), "settings page opens")
    check(has_text(b.state.texts, "城市设置"), "settings page includes city controls")
    check(has_text(b.state.texts, "自动休眠"), "settings page includes auto-sleep")
    check(has_text(b.state.texts, "空闲约 15 秒后进入浅睡"),
        "settings explains the firmware idle threshold")
    check(has_text(b.state.texts, "插着电源时不会进入休眠"),
        "settings explains that charging prevents sleep")
    check(has_text(b.state.texts, "定时刷新") and has_text(b.state.texts, "每 1 小时更新"),
        "settings shows the refresh interval selector")
    check(has_text(b.state.texts, "触摸或物理键暂停，按电源键唤醒并退出休眠"),
        "settings explains that power wake ends auto-sleep")
    check(has_text(b.state.texts, "数据时间") and has_text(b.state.texts, "下次刷新"),
        "settings shows data and next-refresh times")

    b.api.state().hour_page = 2
    b.api.state().hour_selected = 14
    b.api.state().day_selected = 5
    b.api.actions.enable_sleep()
    check(b.api.state().watch.active, "settings action enables global auto-sleep")
    check(b.api.state().screen == "daily", "sleep keeps the selected page visible")
    check(not b.state.keys_visible, "sleep hides the system key bar")
    check(b.state.doze, "sleep enables doze")
    check(b.state.timer_ms == 3600000, "sleep timer targets the next hourly refresh")
    b.api.actions.go_screen("hourly")
    check(b.api.state().screen == "hourly",
        "tabs remain switchable before the host actually enters doze")
    check(b.state.timer_ms == 3600000 and b.state.doze,
        "switching tabs preserves the pending sleep timer")
    b.api.actions.go_screen("daily")
    b.api.actions.open_location()
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "已开启休眠"),
        "settings button reflects the enabled sleep state")
    b.api.actions.location_cancel()
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "数据 ") and has_text(b.state.texts, "下次 "),
        "enabled sleep exposes data and next-refresh times on the page")
    check(b.state.request_count == requests_before, "fresh cache skips an immediate request")

    b.set_clock(BASE_CLOCK + 3605)
    b.env.on_timer()
    check(b.state.request_count == requests_before + 1,
        "sleep timer starts one weather request")
    local request_id = b.state.last_request_id
    b.env.on_net(request_id, true, 200, b.json.encode(make_fixture(4)))
    check(b.api.state().weather.current.temp == 4, "sleep refresh updates weather")
    check(b.api.state().hour_page == 0 and b.api.state().hour_selected == 1,
        "successful sleep refresh returns hourly selection to the current hour")
    check(b.api.state().day_selected == 1,
        "successful sleep refresh returns the 7-day view to today")
    check(not b.state.keys_visible, "periodic refresh keeps the clean sleep view")
    check(b.state.doze, "sleep resumes doze after refresh completion")

    b.api.state().weather.current.time = BASE_CLOCK + 3605 - OFFSET
    b.env.on_wake()
    check(not b.api.state().watch.active, "power wake leaves auto-sleep")
    check(b.api.state().screen == "daily", "power wake restores the same page")
    check(not b.state.keys_visible, "system key bar stays hidden after power wake")
    check(b.state.timer_ms == 0, "power wake stops the sleep timer")
    check(not b.state.doze, "power wake disables doze")
    b.env.on_exit()
end)

test("auto-sleep can be cancelled before doze starts", function()
    local b = boot_ready()
    b.api.actions.go_screen("daily")
    b.env.on_draw()
    b.env.on_touch("up", 625, 50)
    check(b.api.state().screen == "location",
        "top-right gear opens the settings page")
    b.env.on_draw()
    b.env.on_touch("up", 300, 1100)
    check(b.api.state().watch.active, "sleep starts from settings")
    b.api.actions.open_location()
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "已开启休眠"),
        "enabled sleep button is visible in settings")
    check(has_text(b.state.texts, "再次点击下方按钮可关闭"),
        "settings explains how to cancel before sleep begins")
    b.api.actions.cancel_sleep()
    check(not b.api.state().watch.active, "settings action cancels enabled sleep")
    check(not b.state.keys_visible, "system key bar stays hidden after cancelling sleep")
    check(b.state.timer_ms == 0, "cancelling sleep stops its timer")
    check(not b.state.doze, "cancelling sleep disables doze")
    b.api.actions.location_cancel()
    check(b.api.state().screen == "daily", "cancelling keeps normal navigation working")
    b.env.on_exit()
end)

test("sleep asks firmware to ensure Wi-Fi before requesting", function()
    local b = boot_ready()
    b.api.actions.enable_sleep()
    check(b.state.doze, "confirmed sleep enables doze")
    local requests_before = b.state.request_count
    local ensure_before = b.state.wifi_ensure_count
    b.set_clock(BASE_CLOCK + 3605)
    b.env.on_timer()
    check(b.state.request_count == requests_before + 1,
        "sleep refresh starts one request")
    check(b.state.wifi_ensure_count > ensure_before,
        "sleep asks firmware to ensure Wi-Fi before requesting")
    check(b.state.doze, "sleep re-enters doze while the request is pending")
    b.api.state().hour_page = 2
    b.api.state().hour_selected = 12
    b.api.state().day_selected = 4
    b.env.on_net(b.state.last_request_id, false, 0, nil, {})
    check(b.api.state().fetch_state == "error", "failed refresh records an error")
    check(b.state.doze, "failed refresh re-enters doze without an extra wake window")
    check(b.api.state().hour_page == 2 and b.api.state().hour_selected == 12,
        "failed refresh preserves the hourly selection")
    check(b.api.state().day_selected == 4,
        "failed refresh preserves the selected day")
    b.env.on_exit()
end)

test("sleep update waits for Wi-Fi after the hourly wake", function()
    local b = boot_ready()
    b.api.actions.enable_sleep()
    local before = b.state.request_count
    b.set_clock(BASE_CLOCK + 3605)
    b.state.request_behavior = "no_wifi"
    b.env.on_timer()
    check(b.state.request_count == before + 1,
        "periodic tick attempts one automatic refresh")
    check(b.api.state().fetch_state == "waiting_wifi",
        "periodic no-wifi waits instead of skipping the interval")
    check(b.api.state().waiting_wifi, "sleep keeps a Wi-Fi wait state")
    check(b.state.timer_ms == 1000, "sleep Wi-Fi wait polls once per second")
    b.state.wifi_connected = true
    b.state.request_behavior = "ok"
    b.env.on_wifi(true, "test-wifi")
    check(not b.api.state().waiting_wifi, "on_wifi clears sleep wait")
    check(b.state.request_count == before + 2,
        "on_wifi retries the periodic refresh immediately")
    local request_id = b.state.last_weather_request_id
    check(request_id ~= nil, "periodic retry issues a weather request")
    b.env.on_net(request_id, true, 200, b.json.encode(make_fixture(8)))
    check(b.api.state().weather.current.temp == 8,
        "retried periodic refresh updates weather")
    b.env.on_exit()

    local expired = boot_ready()
    expired.api.actions.enable_sleep()
    expired.set_clock(BASE_CLOCK + 3605)
    expired.state.request_behavior = "no_wifi"
    expired.state.wifi_connected = false
    expired.env.on_timer()
    check(expired.api.state().waiting_wifi, "sleep starts bounded Wi-Fi wait")
    expired.advance(61000)
    expired.env.on_timer()
    check(not expired.api.state().waiting_wifi, "sleep Wi-Fi wait has a deadline")
    check(expired.api.state().fetch_state == "error",
        "expired Wi-Fi wait records an error")
    check(expired.state.timer_ms > 500,
        "sleep returns to hourly scheduling after Wi-Fi wait")
    expired.set_clock(BASE_CLOCK + 3605 + 180)
    expired.state.wifi_connected = true
    expired.state.request_behavior = "ok"
    local wake_before = expired.state.request_count
    expired.env.on_wake()
    check(expired.state.request_count == wake_before + 1,
        "wake immediately retries stale weather after a failed interval")
    check(expired.api.state().fetch_state == "loading",
        "wake retry starts a fresh request")
    expired.env.on_exit()
end)

test("sleep refreshes after one hour without duplicate requests", function()
    local b = boot_ready()
    local entry_clock = epoch(2026, 12, 28, 14, 9, 30)
    b.set_clock(entry_clock)
    b.api.state().weather.current.time = entry_clock - OFFSET - 10 * 60
    local before = b.state.request_count
    b.api.actions.enable_sleep()
    check(b.state.request_count == before, "fresh data does not request immediately")
    check(b.state.timer_ms == 50 * 60 * 1000, "sleep timer targets the remaining hour")
    b.set_clock(entry_clock + 50 * 60 + 5)
    b.env.on_timer()
    check(b.state.request_count == before + 1, "hourly interval refreshes once")
    b.env.on_timer()
    check(b.state.request_count == before + 1, "same interval does not duplicate the request")
    b.env.on_exit()
end)

test("power wake exits sleep and catches up stale weather", function()
    local b = boot_ready()
    b.api.actions.enable_sleep()
    local before = b.state.request_count
    b.set_clock(BASE_CLOCK + 3605)
    b.env.on_wake()
    check(not b.api.state().watch.active, "power wake leaves sleep mode")
    check(b.state.request_count == before + 1, "wake catches up stale weather")
    check(not b.state.keys_visible, "system key bar remains hidden after wake")
    b.env.on_exit()
end)

test("no-Wi-Fi retry and open settings state", function()
    local b = boot()
    b.state.request_behavior = "no_wifi"
    b.env.on_init()
    check(b.state.request_count == 2,
        "auto IP failure falls back to one default weather attempt")
    check(b.api.state().ip.state == "error", "auto IP waiting state is recorded")
    check(b.api.state().ip.waiting_wifi, "auto IP waits for Wi-Fi instead of giving up")
    check(b.state.timer_ms == 1000, "auto IP waiting keeps a Wi-Fi poll timer")
    b.api.actions.open_location()
    b.api.actions.open_editor()
    set_editor_values(b, "31.2304", "121.4737")
    b.api.actions.editor_save()
    check(b.api.state().waiting_wifi, "normal page waits for wifi")
    check(b.state.timer_ms == 1000, "wifi wait poll timer")
    b.state.wifi_connected = true
    b.state.request_behavior = "ok"
    b.env.on_timer()
    check(not b.api.state().waiting_wifi, "wifi poll clears waiting")
    check(b.state.request_count == 4, "wifi poll retries request once")
    b.env.on_net(b.state.last_request_id, true, 200, b.json.encode(make_fixture()))
    check(b.api.state().weather ~= nil, "retried request succeeds")
    b.api.actions.open_wifi_settings()
    check(b.state.wifi_open_count == 1, "open Wi-Fi settings reaches firmware")
    b.env.on_exit()
end)

test("first-launch auto IP retries after Wi-Fi becomes ready", function()
    local b = boot()
    b.state.request_behavior = "no_wifi"
    b.env.on_init()
    check(b.api.state().location_is_default, "default location is shown while offline")
    check(b.api.state().ip.waiting_wifi, "auto IP keeps waiting for Wi-Fi")
    check(b.api.state().waiting_wifi, "default weather waits for Wi-Fi too")
    local before = b.state.request_count
    b.state.wifi_connected = true
    b.state.request_behavior = "ok"
    b.env.on_timer()
    check(b.state.request_count == before + 2,
        "Wi-Fi ready retries auto IP and default weather once each")
    local ip_id = b.state.last_ip_request_id
    check(ip_id ~= nil, "auto IP restarts after Wi-Fi is ready")
    local request = b.state.requests[ip_id]
    check(request.url:find("ip-api.com", 1, true) ~= nil,
        "auto IP retries from the first provider")
    check(request.url:find("lang=zh-CN", 1, true) ~= nil,
        "Chinese UI requests Chinese IP city names")
    complete_ip(b, {
        city = "南京市",
        region = "江苏",
        country = "中国",
        latitude = 32.0607,
        longitude = 118.763,
    })
    check(not b.api.state().location_is_default,
        "auto IP replaces the default location")
    check(b.api.state().city == "南京市", "auto IP applies the Chinese city name")
    check(b.api.state().pending_id ~= nil,
        "auto-located city starts a new weather request")
    complete_weather(b, make_fixture())
    check(b.api.state().weather ~= nil, "auto-located weather loads")
    b.env.on_exit()

    local via_event = boot()
    via_event.state.request_behavior = "no_wifi"
    via_event.env.on_init()
    local event_before = via_event.state.request_count
    via_event.state.wifi_connected = true
    via_event.state.request_behavior = "ok"
    via_event.env.on_wifi(true, "test-wifi")
    check(via_event.state.request_count == event_before + 2,
        "on_wifi also retries auto IP and weather immediately")
    check(not via_event.api.state().ip.waiting_wifi,
        "on_wifi clears the auto IP waiting flag")
    via_event.env.on_exit()
end)

test("IP lookup is tried first and falls back to default Beijing", function()
    local b = boot()
    b.env.on_init()
    check(b.state.last_ip_request_id == 1, "first launch starts IP lookup")
    check(b.state.last_weather_request_id == nil, "weather waits for IP resolution")
    check(b.api.state().location_is_default, "fresh state marks default location")
    b.api.actions.open_location()
    check(b.api.state().screen == "location", "location hub opens during lookup")
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "正在定位当前城市"), "location hub shows IP loading state")
    check(b.api.ip_url():find("ip-api.com", 1, true) ~= nil,
        "IP lookup starts with ip-api")
    check(#b.api.ip_urls() == 3, "IP lookup keeps three providers")
    local first_id = b.state.last_ip_request_id
    check(b.state.requests[first_id].url:find("ip-api.com", 1, true) ~= nil,
        "first launch requests ip-api first")
    complete_ip(b)
    check(b.api.state().location.lat == 31.2304, "IP latitude applied")
    check(b.api.state().location.lon == 121.4737, "IP longitude applied")
    check(b.api.state().city == "上海市", "IP city applied")
    check(b.api.state().city_source == "ip", "IP source recorded")
    check(not b.api.state().location_is_default, "IP location no longer default")
    check(b.api.state().screen == "home", "IP success returns home")
    check(b.api.state().pending_id ~= nil, "IP success starts weather refresh")
    check(b.state.last_weather_request_id ~= nil, "weather request issued after IP lookup")
    complete_weather(b, make_fixture())
    check(b.api.state().weather ~= nil, "weather loads for IP city")
    local saved = b.json.decode(b.save_text())
    check(saved.city == "上海市" and saved.city_source == "ip", "IP city persisted")
    check(saved.location_is_default ~= true, "chosen IP location is saved")
    b.api.actions.open_location()
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "上海"), "location hub shows IP city")
    check(has_text(b.state.texts, "IP 自动定位"), "location hub shows IP source badge")
    b.env.on_exit()

    local fallback = boot()
    fallback.env.on_init()
    check(fallback.state.last_ip_request_id ~= nil, "fresh boot waits on IP")
    fail_ip(fallback)
    check(fallback.api.state().ip.state == "error", "failed IP providers set error state")
    check(fallback.state.last_weather_request_id ~= nil, "fallback requests default weather")
    check(fallback.api.state().location.lat == 39.9042, "fallback keeps Beijing latitude")
    complete_weather(fallback, make_fixture())
    check(fallback.api.state().weather ~= nil, "default Beijing weather still loads")
    local fallback_save = fallback.json.decode(fallback.save_text())
    check(fallback_save.location_is_default == true, "fallback save keeps default marker")
    local resumed = boot({files = {["save.json"] = fallback.save_text()}})
    resumed.env.on_init()
    check(resumed.state.last_ip_request_id ~= nil,
        "default fallback retries IP lookup on the next launch")
    fallback.env.on_exit()
    resumed.env.on_exit()
end)

test("IP provider payload variants are parsed", function()
    local b = boot_ready()
    local free = b.api.parse_ip({
        cityName = "南京市",
        regionName = "江苏省",
        latitude = 32.0607,
        longitude = 118.763,
    })
    check(free ~= nil and free.city == "南京市" and free.lat == 32.0607,
        "FreeIPAPI-style fields are parsed")
    local ipapi = b.api.parse_ip({
        status = "success",
        city = "Nanjing",
        regionName = "Jiangsu",
        lat = 32.0607,
        lon = 118.763,
    })
    check(ipapi ~= nil and ipapi.city == "Nanjing" and ipapi.lat == 32.0607
        and ipapi.lon == 118.763, "ip-api style fields are parsed")
    local ipsb = b.api.parse_ip({
        city = "Nanjing",
        region = "Jiangsu",
        latitude = 32.0589,
        longitude = 118.7738,
    })
    check(ipsb ~= nil and ipsb.city == "Nanjing" and ipsb.lat == 32.0589,
        "ip.sb fields are parsed")
    check(b.api.parse_ip({status = "fail", message = "reserved range"}) == nil,
        "failed ip-api payload is rejected")
    b.env.on_exit()
end)

test("IP lookup falls back from ip-api to ip.sb and FreeIPAPI", function()
    local b = boot()
    b.env.on_init()
    local first_id = b.state.last_ip_request_id
    check(b.state.requests[first_id].url:find("ip-api.com", 1, true) ~= nil,
        "first provider is ip-api")
    b.env.on_net(first_id, true, 429, "")
    check(b.api.state().ip.state == "loading", "ip.sb starts after ip-api fails")
    local retry_id = b.state.last_ip_request_id
    check(retry_id ~= nil and retry_id ~= first_id, "fallback issues a second request")
    local retry_request = b.state.requests[retry_id]
    check(retry_request.url:find("api.ip.sb/geoip", 1, true),
        "second request uses ip.sb")
    b.env.on_net(retry_id, false, 0, "")
    local third_id = b.state.last_ip_request_id
    check(third_id ~= nil and third_id ~= retry_id, "fallback issues a third request")
    local third_request = b.state.requests[third_id]
    check(third_request.url:find("freeipapi.com", 1, true),
        "third request uses FreeIPAPI")
    check(third_request.follow_redirects == true,
        "FreeIPAPI follows its redirect")
    complete_ip(b, {
        city = "Nanjing",
        region = "Jiangsu",
        country = "China",
        latitude = 32.0607,
        longitude = 118.763,
    })
    check(b.api.state().city == "Nanjing", "third provider city is applied")
    check(b.api.state().city_source == "ip", "fallback still records IP source")
    check(b.api.state().pending_id ~= nil, "fallback city starts weather refresh")
    b.env.on_exit()
end)

test("location hub hides coordinates and landscape topbar has a settings entry", function()
    local b = boot_ready()
    b.set_panel(684, 1216, true)
    b.api.actions.go_screen("home")
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "上海 · 31.23°N · 121.47°E"),
        "portrait location row matches the design draft")
    check(not has_text(b.state.texts, "修改"),
        "portrait location row uses an icon instead of Edit text")
    b.api.actions.open_location()
    check(b.api.state().screen == "location", "location hub opens")
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "自动定位当前城市"), "IP locate is the primary action")
    check(has_text(b.state.texts, "搜索城市"), "city search is the secondary action")
    check(has_text(b.state.texts, "经纬度") and has_text(b.state.texts, "WGS84 备用"),
        "coordinates are a fallback link")
    check(not has_text(b.state.texts, "纬度 LAT"), "coordinate keypad is hidden initially")
    b.api.actions.open_editor()
    check(b.api.state().screen == "editor", "fallback link opens coordinate editor")
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "输入经纬度"), "fallback editor is clearly labelled")
    check(has_text(b.state.texts, "纬度 LAT"), "fallback editor exposes coordinate fields")
    b.api.actions.editor_cancel()
    check(b.api.state().screen == "location", "editor cancel returns to location hub")
    b.api.actions.location_cancel()
    check(b.api.state().screen == "home", "location hub cancel returns home")

    b.set_panel(1216, 684, true)
    b.state.texts = {}
    b.env.on_draw()
    check(not has_text(b.state.texts, "修改"),
        "landscape topbar has no Edit text")
    check(has_text(b.state.texts, "上海 · 31.23°N · 121.47°E"),
        "landscape topbar shows city and coordinates like the design draft")
    check(has_text(b.state.texts, "更新"),
        "landscape topbar includes the update time like the design draft")
    b.env.on_touch("up", 500, 52)
    check(b.api.state().screen == "location",
        "tapping the landscape edit icon opens the hub")
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "设置") and has_text(b.state.texts, "城市设置"),
        "landscape settings page renders")
    b.api.actions.location_cancel()
    b.api.actions.go_screen("hourly")
    b.state.texts = {}
    b.env.on_draw()
    check(not has_text(b.state.texts, "修改"),
        "hourly landscape topbar has no Edit text")
    check(has_text(b.state.texts, "上海 · 31.23°N · 121.47°E"),
        "hourly landscape topbar shares the design-draft location line")
    b.env.on_touch("up", 500, 52)
    check(b.api.state().screen == "location",
        "hourly topbar edit icon opens the hub")
    b.api.actions.location_cancel()
    check(b.api.state().screen == "hourly",
        "location cancel returns to the hourly topbar")
    check(b.state.keys_left == "刷新" and b.state.keys_right == "退出",
        "landscape rotation swaps soft-key labels")
    b.set_panel(684, 1216, true)
    b.env.on_draw()
    check(b.state.keys_left == "退出" and b.state.keys_right == "刷新",
        "portrait rotation restores soft-key labels")
    b.env.on_exit()
end)

test("manual IP locate retries after Wi-Fi returns", function()
    local b = boot_ready()
    b.api.actions.open_location()
    b.state.request_behavior = "no_wifi"
    b.api.actions.ip_locate()
    check(b.api.state().ip.state == "error", "manual IP no-wifi shows error")
    check(b.api.state().ip.waiting_wifi, "manual IP waits for wifi")
    check(b.state.timer_ms == 1000, "IP wifi wait polls")
    local before = b.state.request_count
    b.state.wifi_connected = true
    b.state.request_behavior = "ok"
    b.env.on_timer()
    check(not b.api.state().ip.waiting_wifi, "wifi poll clears IP wait")
    check(b.state.request_count == before + 1, "wifi poll retries IP lookup")
    local request_id = b.state.last_ip_request_id
    check(b.state.requests[request_id].url:find("ip-api.com", 1, true) ~= nil,
        "manual IP retries from the first provider")
    complete_ip(b, {
        city = "杭州市",
        region = "浙江",
        country = "中国",
        latitude = 30.2741,
        longitude = 120.1551,
    })
    check(b.api.state().city == "杭州市", "manual IP city applied")
    check(b.api.state().screen == "home", "manual IP success returns home")
    complete_weather(b, make_fixture())
    check(b.api.state().weather ~= nil, "manual IP weather loaded")
    b.env.on_exit()
end)

test("full-progress save remains small and debuggable", function()
    local b = boot_ready()
    local raw = b.save_text()
    check(#raw > 1000, "weather snapshot should actually be persisted")
    check(#raw < 20000, "weather snapshot should stay well below memory/file limits")
    local decoded = b.json.decode(raw)
    check(decoded.version == 1, "save schema version is integer 1")
    check(type(decoded.weather.hourly.temp) == "table", "hourly series persisted")
    check(#decoded.weather.hourly.temp == 24, "hourly series stays 24 items")
    check(#decoded.weather.daily.time == 7, "daily series stays 7 items")
    b.env.on_exit()
end)

test("settings refresh presets update schedule and persist", function()
    local b = boot_ready()
    b.api.actions.open_location()
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "定时刷新"), "settings shows the refresh section")
    for _, label in ipairs({"15分钟", "30分钟", "1小时", "2小时", "4小时", "6小时"}) do
        check(has_text(b.state.texts, label), "settings lists " .. label)
    end
    check(has_text(b.state.texts, "每 1 小时更新"), "default summary is hourly")
    check(b.api.state().watch.refresh_sec == 3600, "refresh defaults to one hour")

    local option_hits = {}
    for _, item in ipairs(b.api.hits()) do
        if item.h == 48 and item.y > 780 and item.y < 900 then
            option_hits[#option_hits + 1] = item
        end
    end
    table.sort(option_hits, function(a, c) return a.x < c.x end)
    check(#option_hits == 6, "six refresh presets are tappable")
    b.env.on_touch(
        "up",
        option_hits[1].x + option_hits[1].w * 0.5,
        option_hits[1].y + option_hits[1].h * 0.5
    )
    check(b.api.state().watch.refresh_sec == 15 * 60,
        "tapping the first preset selects 15 minutes")
    b.state.texts = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "每 15 分钟更新"),
        "selector summary reflects the chosen preset")
    local saved_raw = b.save_text()
    local saved = b.json.decode(saved_raw)
    check(saved.sleep_refresh == 15 * 60, "refresh interval is persisted")
    local restored = boot({files = {["save.json"] = saved_raw}})
    check(restored.api.state().watch.refresh_sec == 15 * 60,
        "refresh interval restores on launch")
    b.env.on_exit()

    local legacy = b.json.decode(saved_raw)
    legacy.sleep_refresh = 1234
    local fallback = boot({files = {["save.json"] = b.json.encode(legacy)}})
    check(fallback.api.state().watch.refresh_sec == 3600,
        "unknown refresh intervals fall back to one hour")
end)

test("custom refresh interval reschedules auto-sleep and drives next refresh", function()
    local b = boot_ready()
    local entry_clock = epoch(2026, 12, 28, 14, 9, 30)
    b.set_clock(entry_clock)
    b.api.state().weather.current.time = entry_clock - OFFSET - 10 * 60
    b.api.actions.set_sleep_refresh(15 * 60)
    local before = b.state.request_count
    b.api.actions.enable_sleep()
    check(b.state.request_count == before, "fresh data skips an immediate refresh")
    check(b.state.timer_ms == 5 * 60 * 1000,
        "timer targets the 15-minute interval remaining after data age")
    b.api.actions.set_sleep_refresh(30 * 60)
    check(b.state.timer_ms == 20 * 60 * 1000,
        "changing the preset while enabled reschedules the timer")
    check(b.state.doze, "doze stays enabled after changing the preset")
    b.set_clock(entry_clock + 20 * 60)
    b.env.on_timer()
    check(b.state.request_count == before + 1,
        "custom interval starts one refresh at the due time")
    b.env.on_timer()
    check(b.state.request_count == before + 1,
        "same custom interval does not duplicate the request")
    b.env.on_exit()
end)

test("landscape merged top bar switches tabs and pages hours", function()
    local b = boot_ready()
    b.set_panel(1216, 684, true)
    b.api.actions.go_screen("home")
    b.env.on_draw()
    b.env.on_touch("up", 924, 52)
    check(b.api.state().screen == "hourly", "landscape topbar tab opens hourly")
    b.env.on_draw()
    local arrows = {}
    for _, item in ipairs(b.api.hits()) do
        if item.h == 32 and item.y >= 100 and item.y <= 150 then
            arrows[#arrows + 1] = item
        end
    end
    table.sort(arrows, function(a, c) return a.x < c.x end)
    check(#arrows == 4,
        "landscape hourly chart exposes two pager buttons and two style buttons")
    b.env.on_touch("up", arrows[2].x + arrows[2].w * 0.5, arrows[2].y + arrows[2].h * 0.5)
    check(b.api.state().hour_page == 1 and b.api.state().hour_selected == 7,
        "compact pager advances to the next six-hour page")
    b.env.on_draw()
    b.env.on_touch("up", 817, 52)
    check(b.api.state().screen == "home", "landscape topbar returns to home tab")
    b.env.on_exit()
end)

test("system key bar is hidden while physical keys keep working", function()
    local b = boot_ready()
    check(not b.state.keys_visible, "key bar is hidden from startup")
    check(b.state.keys_left == "退出" and b.state.keys_right == "刷新",
        "side-key labels stay registered for the host")
    b.api.actions.open_location()
    check(b.api.state().screen == "location", "settings opens")
    b.env.on_key(0)
    check(b.api.state().screen == "home", "left physical key still goes back")
    local requests_before = b.state.request_count
    b.env.on_key(2)
    check(b.state.request_count == requests_before + 1,
        "right physical key still triggers refresh")
    check(not b.state.keys_visible, "physical keys do not re-show the key bar")
    b.env.on_exit()
end)

test("hourly chart style switch toggles bars and line and persists", function()
    local b = boot_ready()
    check(b.api.state().chart_mode == "line", "chart starts in line mode")
    b.set_panel(684, 1216, false)
    b.api.actions.go_screen("hourly")
    b.state.texts = {}
    b.state.rrects = {}
    b.env.on_draw()
    check(has_text(b.state.texts, "柱状") and has_text(b.state.texts, "折线"),
        "chart header exposes both chart styles")
    local function count_bars(width, radius)
        local total = 0
        for _, item in ipairs(b.state.rrects) do
            if item.w == width and item.radius == radius then
                total = total + 1
            end
        end
        return total
    end
    check(count_bars(14, 7) == 0, "line mode draws no temperature bars")
    local switches = {}
    for _, item in ipairs(b.api.hits()) do
        if item.h == 34 and item.y >= 320 and item.y <= 370 then
            switches[#switches + 1] = item
        end
    end
    table.sort(switches, function(a, c) return a.x < c.x end)
    check(#switches == 2, "portrait chart exposes two style buttons")
    b.env.on_touch(
        "up",
        switches[1].x + switches[1].w * 0.5,
        switches[1].y + switches[1].h * 0.5
    )
    check(b.api.state().chart_mode == "bars", "tapping 柱状 switches to bars")
    local saved_raw = b.save_text()
    local saved = b.json.decode(saved_raw)
    check(saved.chart_mode == "bars", "chart style is persisted")
    b.state.rrects = {}
    b.env.on_draw()
    check(count_bars(14, 7) == 6, "bars mode draws six temperature bars")
    b.env.on_touch(
        "up",
        switches[2].x + switches[2].w * 0.5,
        switches[2].y + switches[2].h * 0.5
    )
    check(b.api.state().chart_mode == "line", "tapping 折线 switches back to line")
    b.state.rrects = {}
    b.env.on_draw()
    check(count_bars(14, 7) == 0, "line mode removes the bars again")
    b.env.on_touch(
        "up",
        switches[1].x + switches[1].w * 0.5,
        switches[1].y + switches[1].h * 0.5
    )
    local restored = boot({files = {["save.json"] = b.save_text()}})
    check(restored.api.state().chart_mode == "bars",
        "chart style restores from save.json")
    local invalid = b.json.decode(b.save_text())
    invalid.chart_mode = "unknown"
    local fallback = boot({files = {["save.json"] = b.json.encode(invalid)}})
    check(fallback.api.state().chart_mode == "line",
        "unknown chart styles fall back to the line")

    b.set_panel(1216, 684, false)
    b.api.actions.go_screen("hourly")
    b.env.on_draw()
    local compact_switches = {}
    for _, item in ipairs(b.api.hits()) do
        if item.h == 32 and item.y >= 100 and item.y <= 150 and item.x > 700 then
            compact_switches[#compact_switches + 1] = item
        end
    end
    table.sort(compact_switches, function(a, c) return a.x < c.x end)
    check(#compact_switches == 2, "landscape chart exposes two style buttons")
    b.state.rrects = {}
    b.env.on_draw()
    check(count_bars(11, 6) == 6, "landscape bars mode draws six compact bars")
    b.env.on_touch(
        "up",
        compact_switches[2].x + compact_switches[2].w * 0.5,
        compact_switches[2].y + compact_switches[2].h * 0.5
    )
    check(b.api.state().chart_mode == "line", "landscape switch returns to line mode")
    b.env.on_exit()
end)

print(string.format("weather runtime checks passed: %d", passed))
