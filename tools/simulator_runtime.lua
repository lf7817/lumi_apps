local host_io = io
local host_os = os
local host_debug = debug
local host_load = load
local host_math = math
local host_string = string
local host_table = table
local host_utf8 = utf8

local APP_DIR = assert(arg[1], "missing app directory")
local DATA_DIR = assert(arg[2], "missing data directory")
local APP_ASSET_DIR = nil
local PANEL_W = tonumber(arg[3]) or 684
local PANEL_H = tonumber(arg[4]) or 1216
local SYSTEM_BAR_SIZE = 34
local W, H = PANEL_W, PANEL_H
local APP_ID = arg[5] or "app"
local APP_NAME = arg[6] or APP_ID
local LANG = arg[7] or "zh"

local ok_md5, md5_lib = pcall(require, "md5")
local ok_sha2, sha2_lib = pcall(require, "sha2")
local ok_lfs, lfs_lib = pcall(require, "lfs")

local JSON_ARRAY_MT = { __json_kind = "array" }
local JSON_OBJECT_MT = { __json_kind = "object" }
local JSON_NULL = setmetatable({}, { __tostring = function() return "null" end })

local function array(value)
    return setmetatable(value or {}, JSON_ARRAY_MT)
end

local function object(value)
    return setmetatable(value or {}, JSON_OBJECT_MT)
end

local function shallow_copy(source)
    local copy = {}
    if type(source) == "table" then
        for key, value in pairs(source) do
            copy[key] = value
        end
    end
    return copy
end

local function json_escape(value)
    local escapes = {
        ['"'] = '\\"',
        ["\\"] = "\\\\",
        ["\b"] = "\\b",
        ["\f"] = "\\f",
        ["\n"] = "\\n",
        ["\r"] = "\\r",
        ["\t"] = "\\t",
    }
    return '"' .. value:gsub('[%z\1-\31\127\\"]', function(char)
        return escapes[char] or host_string.format("\\u%04x", char:byte())
    end) .. '"'
end

local function json_number(value)
    if value ~= value or value == host_math.huge or value == -host_math.huge then
        return "null"
    end
    if host_math.type and host_math.type(value) == "integer" then
        return host_string.format("%d", value)
    end
    if value == host_math.floor(value) and host_math.abs(value) < 1e15 then
        return host_string.format("%.0f", value)
    end
    return host_string.format("%.15g", value)
end

local function is_sequence(value)
    local count = 0
    local max_index = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then
            return false
        end
        if key > max_index then
            max_index = key
        end
        count = count + 1
    end
    return count == max_index
end

local function encode_json(value, seen, app_mode)
    local value_type = type(value)
    if value == JSON_NULL then
        return "null"
    elseif value_type == "nil" then
        return "null"
    elseif value_type == "boolean" then
        return value and "true" or "false"
    elseif value_type == "number" then
        return json_number(value)
    elseif value_type == "string" then
        return json_escape(value)
    elseif value_type ~= "table" then
        error("cannot encode " .. value_type .. " as JSON")
    end

    seen = seen or {}
    if seen[value] then
        error("cannot encode circular table as JSON")
    end
    seen[value] = true

    local meta = getmetatable(value)
    local kind = meta and meta.__json_kind
    local encode_as_array
    if kind == "array" then
        encode_as_array = true
    elseif kind == "object" then
        encode_as_array = false
    elseif app_mode then
        if next(value) == nil then
            encode_as_array = false
        else
            encode_as_array = is_sequence(value)
        end
    else
        encode_as_array = is_sequence(value)
    end

    local output = {}
    if encode_as_array then
        output[#output + 1] = "["
        for index = 1, #value do
            if index > 1 then
                output[#output + 1] = ","
            end
            output[#output + 1] = encode_json(value[index], seen, app_mode)
        end
        output[#output + 1] = "]"
    else
        local keys = {}
        for key in pairs(value) do
            keys[#keys + 1] = key
        end
        host_table.sort(keys, function(a, b)
            return tostring(a) < tostring(b)
        end)
        output[#output + 1] = "{"
        local written = 0
        for _, key in ipairs(keys) do
            local key_type = type(key)
            if key_type == "string" or key_type == "number" then
                if written > 0 then
                    output[#output + 1] = ","
                end
                output[#output + 1] = json_escape(tostring(key))
                output[#output + 1] = ":"
                output[#output + 1] = encode_json(value[key], seen, app_mode)
                written = written + 1
            end
        end
        output[#output + 1] = "}"
    end

    seen[value] = nil
    return host_table.concat(output)
end

local function codepoint_to_utf8(codepoint)
    if codepoint < 0x80 then
        return host_string.char(codepoint)
    elseif codepoint < 0x800 then
        return host_string.char(
            0xC0 + host_math.floor(codepoint / 0x40),
            0x80 + (codepoint % 0x40)
        )
    elseif codepoint < 0x10000 then
        return host_string.char(
            0xE0 + host_math.floor(codepoint / 0x1000),
            0x80 + (host_math.floor(codepoint / 0x40) % 0x40),
            0x80 + (codepoint % 0x40)
        )
    end
    return host_string.char(
        0xF0 + host_math.floor(codepoint / 0x40000),
        0x80 + (host_math.floor(codepoint / 0x1000) % 0x40),
        0x80 + (host_math.floor(codepoint / 0x40) % 0x40),
        0x80 + (codepoint % 0x40)
    )
end

local function decode_json(text)
    local source = tostring(text)
    local position = 1
    local length = #source

    local function fail(message)
        error(host_string.format("JSON decode error at byte %d: %s", position, message), 0)
    end

    local function skip_space()
        while position <= length do
            local char = source:sub(position, position)
            if char == " " or char == "\n" or char == "\r" or char == "\t" then
                position = position + 1
            else
                break
            end
        end
    end

    local parse_value

    local function parse_hex4()
        local hex = source:sub(position, position + 3)
        if #hex ~= 4 or not hex:match("^[0-9a-fA-F]+$") then
            fail("invalid unicode escape")
        end
        position = position + 4
        return tonumber(hex, 16)
    end

    local function parse_string()
        position = position + 1
        local chars = {}
        while position <= length do
            local char = source:sub(position, position)
            if char == '"' then
                position = position + 1
                return host_table.concat(chars)
            elseif char == "\\" then
                position = position + 1
                local escaped = source:sub(position, position)
                if escaped == '"' or escaped == "\\" or escaped == "/" then
                    chars[#chars + 1] = escaped
                    position = position + 1
                elseif escaped == "b" then
                    chars[#chars + 1] = "\b"
                    position = position + 1
                elseif escaped == "f" then
                    chars[#chars + 1] = "\f"
                    position = position + 1
                elseif escaped == "n" then
                    chars[#chars + 1] = "\n"
                    position = position + 1
                elseif escaped == "r" then
                    chars[#chars + 1] = "\r"
                    position = position + 1
                elseif escaped == "t" then
                    chars[#chars + 1] = "\t"
                    position = position + 1
                elseif escaped == "u" then
                    position = position + 1
                    local codepoint = parse_hex4()
                    if codepoint >= 0xD800 and codepoint <= 0xDBFF then
                        local saved = position
                        if source:sub(position, position + 1) == "\\u" then
                            position = position + 2
                            local low = parse_hex4()
                            if low >= 0xDC00 and low <= 0xDFFF then
                                codepoint = 0x10000 + (codepoint - 0xD800) * 0x400 + (low - 0xDC00)
                            else
                                position = saved
                            end
                        end
                    end
                    chars[#chars + 1] = codepoint_to_utf8(codepoint)
                else
                    fail("invalid escape")
                end
            else
                chars[#chars + 1] = char
                position = position + 1
            end
        end
        fail("unterminated string")
    end

    local function parse_number()
        local start = position
        if source:sub(position, position) == "-" then
            position = position + 1
        end
        while position <= length and source:sub(position, position):match("%d") do
            position = position + 1
        end
        if source:sub(position, position) == "." then
            position = position + 1
            while position <= length and source:sub(position, position):match("%d") do
                position = position + 1
            end
        end
        local exponent = source:sub(position, position)
        if exponent == "e" or exponent == "E" then
            position = position + 1
            local sign = source:sub(position, position)
            if sign == "+" or sign == "-" then
                position = position + 1
            end
            while position <= length and source:sub(position, position):match("%d") do
                position = position + 1
            end
        end
        local number = tonumber(source:sub(start, position - 1))
        if number == nil then
            fail("invalid number")
        end
        return number
    end

    local function parse_array()
        position = position + 1
        local result = array()
        skip_space()
        if source:sub(position, position) == "]" then
            position = position + 1
            return result
        end
        while true do
            skip_space()
            result[#result + 1] = parse_value()
            skip_space()
            local char = source:sub(position, position)
            if char == "]" then
                position = position + 1
                return result
            elseif char == "," then
                position = position + 1
            else
                fail("expected ',' or ']'")
            end
        end
    end

    local function parse_object()
        position = position + 1
        local result = object()
        skip_space()
        if source:sub(position, position) == "}" then
            position = position + 1
            return result
        end
        while true do
            skip_space()
            if source:sub(position, position) ~= '"' then
                fail("expected string key")
            end
            local key = parse_string()
            skip_space()
            if source:sub(position, position) ~= ":" then
                fail("expected ':'")
            end
            position = position + 1
            skip_space()
            result[key] = parse_value()
            skip_space()
            local char = source:sub(position, position)
            if char == "}" then
                position = position + 1
                return result
            elseif char == "," then
                position = position + 1
            else
                fail("expected ',' or '}'")
            end
        end
    end

    parse_value = function()
        skip_space()
        local char = source:sub(position, position)
        if char == '"' then
            return parse_string()
        elseif char == "{" then
            return parse_object()
        elseif char == "[" then
            return parse_array()
        elseif char == "t" and source:sub(position, position + 3) == "true" then
            position = position + 4
            return true
        elseif char == "f" and source:sub(position, position + 4) == "false" then
            position = position + 5
            return false
        elseif char == "n" and source:sub(position, position + 3) == "null" then
            position = position + 4
            return nil
        elseif char == "-" or (char ~= "" and char:match("%d")) then
            return parse_number()
        end
        fail("unexpected token")
    end

    local result = parse_value()
    skip_space()
    if position <= length then
        fail("trailing data")
    end
    return result
end

local stdout = host_io.stdout

local function emit(value)
    stdout:write(encode_json(value, nil, false), "\n")
    stdout:flush()
end

local function emit_done()
    emit(object({ type = "done" }))
end

local function emit_log(level, text)
    emit(object({
        type = "log",
        level = level,
        text = tostring(text),
    }))
end

local function emit_error(source_name, message)
    emit(object({
        type = "error",
        source = source_name,
        text = tostring(message),
    }))
end

local function clip_rect(x, y, width, height)
    local left = host_math.max(0, host_math.floor(tonumber(x) or 0))
    local top = host_math.max(0, host_math.floor(tonumber(y) or 0))
    local right = host_math.min(W, host_math.ceil((tonumber(x) or 0) + (tonumber(width) or W)))
    local bottom = host_math.min(H, host_math.ceil((tonumber(y) or 0) + (tonumber(height) or H)))
    if right <= left or bottom <= top then
        return 0, 0, 0, 0
    end
    return left, top, right - left, bottom - top
end

local app_state = {
    keys_left = nil,
    keys_right = nil,
    keys_visible = true,
    drag_mode = false,
    timer_ms = 0,
    keep_awake = false,
    dark = false,
    doze = false,
    ble_capture = false,
    flip = false,
    orientation = PANEL_W > PANEL_H and "landscape" or "portrait",
}

local current_millis = 0
local flush_counter = 0
local pending_orientation = nil
local exit_requested = false
local exiting = false
local exited = false
local callbacks_ready = false
local drawn_once = false
local viewport_redraw_pending = false
local env = {}

local function viewport_size(panel_w, panel_h, keys_visible)
    if keys_visible then
        if panel_w > panel_h then
            return panel_w - SYSTEM_BAR_SIZE, panel_h
        end
        return panel_w, panel_h - SYSTEM_BAR_SIZE
    end
    return panel_w, panel_h
end

W, H = viewport_size(PANEL_W, PANEL_H, app_state.keys_visible)

local function system_bar_side()
    if not app_state.keys_visible then
        return "none"
    end
    if PANEL_W > PANEL_H then
        return app_state.flip and "left" or "right"
    end
    return "bottom"
end

local function make_state_item()
    local keys = array({
        app_state.keys_left == nil and JSON_NULL or tostring(app_state.keys_left),
        app_state.keys_right == nil and JSON_NULL or tostring(app_state.keys_right),
    })
    return object({
        type = "state",
        keys = keys,
        keys_visible = app_state.keys_visible,
        drag_mode = app_state.drag_mode,
        timer_ms = app_state.timer_ms,
        keep_awake = app_state.keep_awake,
        dark = app_state.dark,
        orientation = app_state.orientation,
        width = W,
        height = H,
        panel_width = PANEL_W,
        panel_height = PANEL_H,
        bar = system_bar_side(),
        bar_size = SYSTEM_BAR_SIZE,
    })
end

local function emit_state()
    emit(make_state_item())
end

local function make_screen_item()
    return object({
        type = "screen",
        width = W,
        height = H,
        panel_width = PANEL_W,
        panel_height = PANEL_H,
        orientation = app_state.orientation,
        bar = system_bar_side(),
        bar_size = SYSTEM_BAR_SIZE,
    })
end

local function emit_screen()
    emit(make_screen_item())
end

local G = {
    PAPER = 255,
    SURFACE = 204,
    RULE = 187,
    LINE = 153,
    MUTED = 87,
    INK = 13,
    PRESS = 170,
}

local function normalize_color(value, fallback)
    local number = tonumber(value)
    if number == nil or number ~= number then
        return fallback
    end
    return host_math.max(0, host_math.min(255, host_math.floor(number + 0.5)))
end

local function normalize_font_size(value)
    local size = tonumber(value) or 28
    if size ~= size then
        return 28
    end
    return host_math.max(10, host_math.min(260, size))
end

local function emit_draw(op, fields)
    fields.op = op
    emit(object(fields))
end

local function gfx_flush(mode, x, y, width, height)
    mode = mode or "page"
    if x == nil or y == nil or width == nil or height == nil then
        x, y, width, height = 0, 0, W, H
    else
        x, y, width, height = clip_rect(x, y, width, height)
    end
    flush_counter = flush_counter + 1
    emit_draw("flush", {
        mode = tostring(mode),
        x = x,
        y = y,
        w = width,
        h = height,
    })
end

local function text_width(text, size, bold)
    local value = tostring(text or "")
    local font_size = normalize_font_size(size)
    local total = 0
    local index = 1
    while index <= #value do
        local byte = value:byte(index)
        local codepoint
        if byte < 0x80 then
            codepoint = byte
            index = index + 1
        elseif byte < 0xE0 then
            codepoint = byte
            index = index + 2
        elseif byte < 0xF0 then
            codepoint = byte
            index = index + 3
        else
            codepoint = byte
            index = index + 4
        end
        if codepoint == 32 then
            total = total + 0.32
        elseif codepoint >= 48 and codepoint <= 57 then
            total = total + 0.66
        elseif codepoint >= 65 and codepoint <= 90 then
            total = total + 0.68
        elseif codepoint >= 97 and codepoint <= 122 then
            total = total + 0.58
        elseif codepoint < 128 then
            total = total + 0.52
        else
            total = total + 1.0
        end
    end
    return total * font_size
end

local function utf8_character(text, position)
    local byte = text:byte(position)
    if not byte then
        return nil, position
    end
    local width = 1
    if byte >= 0xF0 then
        width = 4
    elseif byte >= 0xE0 then
        width = 3
    elseif byte >= 0xC0 then
        width = 2
    end
    width = host_math.min(width, #text - position + 1)
    return text:sub(position, position + width - 1), position + width
end

local function wrap_text_lines(max_width, text, size, bold, max_lines, byte_off)
    local width_limit = tonumber(max_width) or W
    if width_limit <= 0 then
        width_limit = W
    end
    local limit = host_math.max(1, host_math.floor(tonumber(max_lines) or 100000))
    local position = host_math.max(1, host_math.floor(tonumber(byte_off) or 1))
    if position > #text then
        return {}, #text + 1
    end
    local lines = {}
    local current = ""
    local current_width = 0
    while position <= #text do
        local character, next_position = utf8_character(text, position)
        if not character then
            break
        end
        if character == "\n" then
            lines[#lines + 1] = current
            current = ""
            current_width = 0
            position = next_position
            if #lines >= limit then
                return lines, position
            end
        else
            local character_width = text_width(character, size, bold)
            if current ~= "" and current_width + character_width > width_limit then
                lines[#lines + 1] = current
                current = ""
                current_width = 0
                if #lines >= limit then
                    return lines, position
                end
            else
                current = current .. character
                current_width = current_width + character_width
                position = next_position
            end
        end
    end
    if current ~= "" and #lines < limit then
        lines[#lines + 1] = current
    end
    return lines, position
end

local function emit_text(x, y, text, size, bold, color, align, max_width)
    local value = tostring(text or "")
    local font_size = normalize_font_size(size)
    local is_bold = bold == true
    local item = {
        x = tonumber(x) or 0,
        y = tonumber(y) or 0,
        text = value,
        size = font_size,
        bold = is_bold,
        color = normalize_color(color, G.INK),
        align = tonumber(align) or 0,
        measured_width = text_width(value, font_size, is_bold),
    }
    if max_width ~= nil then
        item.max_width = tonumber(max_width)
    end
    emit_draw("text", item)
end

local gfx = {
    G = G,
    size = function()
        return W, H
    end,
    clear = function(color)
        emit_draw("clear", { color = normalize_color(color, G.PAPER) })
    end,
    fill = function(x, y, width, height, color)
        emit_draw("fill", {
            x = tonumber(x) or 0,
            y = tonumber(y) or 0,
            w = tonumber(width) or 0,
            h = tonumber(height) or 0,
            color = normalize_color(color, G.INK),
        })
    end,
    rrect = function(x, y, width, height, radius, color)
        emit_draw("rrect", {
            x = tonumber(x) or 0,
            y = tonumber(y) or 0,
            w = tonumber(width) or 0,
            h = tonumber(height) or 0,
            r = tonumber(radius) or 0,
            color = normalize_color(color, G.SURFACE),
        })
    end,
    ring = function(x, y, width, height, radius, stroke, color)
        emit_draw("ring", {
            x = tonumber(x) or 0,
            y = tonumber(y) or 0,
            w = tonumber(width) or 0,
            h = tonumber(height) or 0,
            r = tonumber(radius) or 0,
            stroke = tonumber(stroke) or 1,
            color = normalize_color(color, G.INK),
        })
    end,
    circle = function(cx, cy, radius, color)
        emit_draw("circle", {
            cx = tonumber(cx) or 0,
            cy = tonumber(cy) or 0,
            r = tonumber(radius) or 0,
            color = normalize_color(color, G.INK),
        })
    end,
    line = function(x1, y1, x2, y2, stroke, color)
        emit_draw("line", {
            x1 = tonumber(x1) or 0,
            y1 = tonumber(y1) or 0,
            x2 = tonumber(x2) or 0,
            y2 = tonumber(y2) or 0,
            stroke = tonumber(stroke) or 1,
            color = normalize_color(color, G.INK),
        })
    end,
    icon = function(name, x, y, size, stroke, color)
        emit_draw("icon", {
            name = tostring(name or ""),
            x = tonumber(x) or 0,
            y = tonumber(y) or 0,
            size = tonumber(size) or 24,
            stroke = tonumber(stroke) or 2,
            color = normalize_color(color, G.INK),
        })
    end,
    text = emit_text,
    text_w = text_width,
    measure_lines = function(max_width, text, size, bold, max_lines, byte_off)
        local value = tostring(text or "")
        local font_size = normalize_font_size(size)
        local lines, next_offset = wrap_text_lines(
            max_width,
            value,
            font_size,
            bold == true,
            max_lines,
            byte_off
        )
        return #lines, next_offset
    end,
    text_lines = function(
        x,
        y,
        max_width,
        text,
        size,
        bold,
        color,
        max_lines,
        align,
        byte_off,
        line_h
    )
        local value = tostring(text or "")
        local font_size = normalize_font_size(size)
        local lines, next_offset = wrap_text_lines(
            max_width,
            value,
            font_size,
            bold == true,
            max_lines,
            byte_off
        )
        local line_height = tonumber(line_h) or (font_size * 1.35)
        if line_height <= 0 then
            line_height = font_size * 1.35
        end
        for index, line in ipairs(lines) do
            emit_text(
                x,
                (tonumber(y) or 0) + (index - 1) * line_height,
                line,
                font_size,
                bold == true,
                color,
                align,
                max_width
            )
        end
        return #lines, next_offset
    end,
    flush = gfx_flush,
    du = function(x, y, width, height, invert)
        emit_draw("du", {
            x = tonumber(x) or 0,
            y = tonumber(y) or 0,
            w = tonumber(width) or 0,
            h = tonumber(height) or 0,
            invert = invert == true,
        })
    end,
    du_end = function(x, y, width, height)
        local left, top, clipped_w, clipped_h = clip_rect(x, y, width, height)
        emit_draw("du_end", {
            x = left,
            y = top,
            w = clipped_w,
            h = clipped_h,
        })
    end,
}

local host_net_status = rawget(_G, "__lumi_host_net_status")

local function read_host_net_status()
    if type(host_net_status) ~= "function" then
        return nil
    end
    local ok, raw = pcall(host_net_status)
    if not ok or type(raw) ~= "string" or raw == "" then
        return nil
    end
    local decoded_ok, value = pcall(decode_json, raw)
    if decoded_ok and type(value) == "table" then
        return value
    end
    return nil
end

local sys = {
    API_VERSION = 1,
}

local function normalize_orientation(value)
    if type(value) == "string" then
        local normalized = value:lower()
        if normalized == "portrait" or normalized == "p" or normalized == "vertical" then
            return "portrait"
        elseif normalized == "landscape" or normalized == "l" or normalized == "horizontal" then
            return "landscape"
        end
    elseif type(value) == "boolean" then
        return value and "landscape" or "portrait"
    elseif type(value) == "number" then
        return value ~= 0 and "landscape" or "portrait"
    end
    return nil
end

local function dimensions_for_orientation(orientation)
    if orientation == "landscape" then
        return 1216, 684
    end
    return 684, 1216
end

sys.time = function()
    local now = host_os.date("*t")
    return {
        ok = true,
        year = now.year,
        month = now.month,
        day = now.day,
        hour = now.hour,
        min = now.min,
        sec = now.sec,
        wday = (now.wday - 1) % 7,
        unix = host_os.time(now),
    }
end

sys.millis = function()
    return current_millis
end

sys.battery = function()
    return 86
end

sys.dark = function(value)
    if value == nil then
        return app_state.dark
    end
    app_state.dark = value == true
    emit_state()
    return app_state.dark
end

sys.lang = function()
    return LANG
end

sys.tr = function(text)
    return text
end

sys.keys = function(left, right)
    if type(left) == "boolean" and right == nil then
        return sys.keys_visible(left)
    end
    app_state.keys_left = left
    app_state.keys_right = right
    emit_state()
end

sys.keys_visible = function(visible)
    if visible == nil then
        return app_state.keys_visible
    end
    app_state.keys_visible = visible ~= false
    local next_w, next_h = viewport_size(PANEL_W, PANEL_H, app_state.keys_visible)
    local changed = next_w ~= W or next_h ~= H
    W, H = next_w, next_h
    if changed then
        emit_screen()
        if callbacks_ready and drawn_once and not exited then
            viewport_redraw_pending = true
        end
    end
    emit_state()
    return app_state.keys_visible
end

sys.drag_mode = function(enabled)
    if enabled == nil then
        return app_state.drag_mode
    end
    app_state.drag_mode = enabled == true
    emit_state()
    return app_state.drag_mode
end

sys.ble_capture = function(enabled)
    if enabled == nil then
        return app_state.ble_capture
    end
    app_state.ble_capture = enabled == true
    return app_state.ble_capture
end

sys.keep_awake = function(enabled)
    if enabled == nil then
        return app_state.keep_awake
    end
    app_state.keep_awake = enabled ~= false
    emit_state()
    return app_state.keep_awake
end

sys.doze = function(enabled)
    if enabled == nil then
        return app_state.doze
    end
    app_state.doze = enabled == true
    return app_state.doze
end

sys.tick = function()
    emit(object({
        type = "audio",
        action = "tick",
    }))
    return true
end

sys.toast = function(text)
    emit(object({
        type = "toast",
        text = tostring(text or ""),
    }))
end

local sys_log_parts = {}

sys.log = function(...)
    local parts = {}
    for index = 1, select("#", ...) do
        parts[#parts + 1] = tostring(select(index, ...))
    end
    local text = host_table.concat(parts, " ")
    sys_log_parts[#sys_log_parts + 1] = text
    while #host_table.concat(sys_log_parts, "\n") > 4096 and #sys_log_parts > 1 do
        host_table.remove(sys_log_parts, 1)
    end
    emit_log("sys", text)
end

sys.logs = function()
    return host_table.concat(sys_log_parts, "\n")
end

sys.exit = function()
    if not exiting and not exited then
        exit_requested = true
    end
end

local timer_slots = {}

local function refresh_timer_state()
    local nearest = nil
    for _, timer in pairs(timer_slots) do
        if nearest == nil or timer.ms < nearest then
            nearest = timer.ms
        end
    end
    app_state.timer_ms = nearest or 0
end

local function emit_timer(action, id, milliseconds, repeats)
    refresh_timer_state()
    emit_state()
    emit(object({
        type = "timer",
        action = action,
        id = id,
        ms = milliseconds or 0,
        repeat_flag = repeats == true,
    }))
end

sys.set_timer = function(milliseconds)
    local value = host_math.floor(tonumber(milliseconds) or 0)
    if value <= 0 then
        timer_slots[0] = nil
        emit_timer("cancel", 0, 0, false)
        return
    end
    value = host_math.max(1, value)
    timer_slots[0] = { ms = value, repeat_flag = true }
    emit_timer("set", 0, value, true)
end

sys.timer_start = function(milliseconds, repeat_flag)
    local value = host_math.floor(tonumber(milliseconds) or 0)
    if value < 100 then
        value = 100
    end
    local id = nil
    for candidate = 1, 7 do
        if timer_slots[candidate] == nil then
            id = candidate
            break
        end
    end
    if id == nil then
        return nil, "timer_limit"
    end
    local repeats = repeat_flag ~= false
    timer_slots[id] = { ms = value, repeat_flag = repeats }
    emit_timer("set", id, value, repeats)
    return id
end

sys.timer_cancel = function(id)
    id = host_math.floor(tonumber(id) or -1)
    if timer_slots[id] == nil then
        return false
    end
    timer_slots[id] = nil
    emit_timer("cancel", id, 0, false)
    return true
end

sys.timer_clear = function()
    for id in pairs(timer_slots) do
        timer_slots[id] = nil
    end
    refresh_timer_state()
    emit_state()
    emit(object({
        type = "timer",
        action = "clear",
    }))
end

sys.beep_stop = function()
    emit(object({ type = "audio", action = "stop" }))
end

sys.beep = function(frequency, duration)
    local freq = tonumber(frequency) or 2000
    local ms = tonumber(duration) or 100
    if freq < 200 then
        freq = 200
    elseif freq > 8000 then
        freq = 8000
    end
    if ms < 10 then
        ms = 10
    elseif ms > 1500 then
        ms = 1500
    end
    emit(object({
        type = "audio",
        action = "beep",
        freq = freq,
        duration = ms,
    }))
end

sys.chime = function()
    emit(object({ type = "audio", action = "chime" }))
end

sys.orientation = function()
    return {
        land = app_state.orientation == "landscape",
        flip = app_state.flip == true,
        w = PANEL_W,
        h = PANEL_H,
    }
end

sys.set_orientation = function(land, flip)
    if land == nil then
        return sys.orientation()
    end
    local orientation = normalize_orientation(land)
    if not orientation then
        return false
    end
    pending_orientation = orientation
    app_state.flip = flip == true
    return true
end

sys.api_version = function()
    return 1
end

sys.os_version = function()
    return "1.0.8-sim"
end

sys.caps = function()
    return {
        api_version = 1,
        net_request = true,
        net_headers = true,
        net_concurrent = 4,
        fs_stream = true,
        fs_asset_ro = true,
        kv = true,
        crypto = true,
        library = true,
        reader_progress = true,
        koreader_hash = false,
        ui_input = true,
        multi_timer = true,
        orientation = true,
        vswipe = true,
        ble = true,
        require = true,
        zip = true,
        follow_redirects = true,
        qr = true,
    }
end

sys.app_info = function()
    local capabilities = array()
    if arg[9] then
        local ok, decoded = pcall(decode_json, arg[9])
        if ok and type(decoded) == "table" then
            capabilities = decoded
        end
    end
    return {
        id = APP_ID,
        name = APP_NAME,
        version = arg[8] or "1.0.0",
        from_sd = true,
        signed = false,
        capabilities = capabilities,
    }
end

sys.mem = function()
    return {
        used = 140000,
        peak = 180000,
        limit = 393216,
        free = 253216,
    }
end

sys.wifi_status = function()
    local status = read_host_net_status()
    if not status then
        return false, "", false
    end
    local connected = status.connected == true
    return connected, connected and tostring(status.ssid or "") or "", status.wifi_on == true
end

sys.wifi_ensure = function()
    local ensure_fn = rawget(_G, "__lumi_host_wifi_ensure")
    if type(ensure_fn) == "function" then
        pcall(ensure_fn)
    else
        emit_log("info", "sys.wifi_ensure requested (simulator network is offline)")
    end
end

sys.open_wifi = function()
    local open_fn = rawget(_G, "__lumi_host_open_wifi")
    if type(open_fn) == "function" then
        pcall(open_fn)
    else
        emit_log("info", "sys.open_wifi requested (Wi-Fi settings are not simulated)")
    end
end

sys.read_stats = function()
    return {
        book_count = 0,
        has_book = false,
        title = "",
        author = "",
        chapter = "",
        chapter_idx = 0,
        chapters = 0,
        pct = 0,
        today_min = 0,
        goal_min = 0,
        goal_pct = 0,
        session_min = 0,
        streak = 0,
        month_min = 0,
        month_days = 0,
    }
end

local function normalize_data_path(path)
    if type(path) ~= "string" or path == "" then
        return nil
    end
    if path:sub(1, 1) == "/" or path:find("\\", 1, true) or path:find("%z", 1, true) then
        return nil
    end
    local segments = {}
    for segment in path:gmatch("[^/]+") do
        if segment == "." or segment == ".." or segment:sub(1, 10) == ".lumi_sim" then
            return nil
        end
        segments[#segments + 1] = segment
    end
    if #segments == 0 then
        return nil
    end
    return DATA_DIR .. "/" .. host_table.concat(segments, "/")
end

local function read_host_file(path)
    local file, err = host_io.open(path, "rb")
    if not file then
        return nil, err
    end
    local content = file:read("*a")
    file:close()
    return content
end

local function write_host_file(path, content)
    local file, err = host_io.open(path, "wb")
    if not file then
        return nil, err
    end
    local ok, write_err = file:write(content)
    file:close()
    if not ok then
        return nil, write_err
    end
    return true
end

local function normalize_asset_path(path)
    if type(path) ~= "string" or path == "" then
        return nil
    end
    path = path:gsub("^payload/", ""):gsub("^src/", "")
    if path == "" or path:sub(1, 1) == "/" or path:find("\\", 1, true)
        or path:find("%z", 1, true) then
        return nil
    end
    for segment in path:gmatch("[^/]+") do
        if segment == "." or segment == ".." then
            return nil
        end
    end
    return APP_ASSET_DIR .. "/" .. path
end

local fs = {}

fs.read = function(path)
    local full_path = normalize_data_path(path)
    if not full_path then
        return nil, "invalid_path"
    end
    local content, err = read_host_file(full_path)
    if content == nil then
        return nil, err or "not_found"
    end
    if #content > 262144 then
        return nil, "too_large"
    end
    return content
end

fs.write = function(path, data)
    local full_path = normalize_data_path(path)
    if not full_path then
        return nil, "invalid_path"
    end
    if type(data) ~= "string" then
        data = tostring(data or "")
    end
    if #data > 262144 then
        return nil, "too_large"
    end
    return write_host_file(full_path, data)
end

fs.exists = function(path)
    local full_path = normalize_data_path(path)
    if not full_path then
        return false
    end
    local file = host_io.open(full_path, "rb")
    if file then
        file:close()
        return true
    end
    return #fs.list(path) > 0
end

fs.remove = function(path)
    local full_path = normalize_data_path(path)
    if not full_path then
        return nil, "invalid_path"
    end
    local ok, err = host_os.remove(full_path)
    if not ok then
        return nil, err
    end
    return true
end

fs.list = function(path)
    local result = array()
    if not ok_lfs then
        return result
    end
    local full_path = DATA_DIR
    if path ~= nil and path ~= "" then
        full_path = normalize_data_path(path)
        if not full_path then
            return result
        end
    end
    local iterator, state = lfs_lib.dir(full_path)
    if not iterator then
        return result
    end
    for entry in iterator, state do
        if entry ~= "." and entry ~= ".." and entry:sub(1, 10) ~= ".lumi_sim" then
            result[#result + 1] = entry
        end
    end
    return result
end

fs.stat = function(path)
    local full_path = normalize_data_path(path)
    if not full_path then
        return nil
    end
    local content = read_host_file(full_path)
    if content ~= nil then
        return {
            size = #content,
            is_dir = false,
            mtime = current_millis,
        }
    end
    if #fs.list(path) > 0 then
        return {
            size = 0,
            is_dir = true,
            mtime = current_millis,
        }
    end
    return nil
end

fs.mkdir = function()
    return true
end

fs.rename = function(old_path, new_path)
    local source = normalize_data_path(old_path)
    local target = normalize_data_path(new_path)
    if not source or not target then
        return nil, "invalid_path"
    end
    local content = read_host_file(source)
    if content == nil then
        return nil, "not_found"
    end
    local ok, err = write_host_file(target, content)
    if not ok then
        return nil, err
    end
    pcall(host_os.remove, source)
    return true
end

fs.read_chunk = function(path, offset, length)
    local content, err = fs.read(path)
    if content == nil then
        return nil, err
    end
    offset = host_math.max(0, host_math.floor(tonumber(offset) or 0))
    length = host_math.max(
        0,
        host_math.min(65536, host_math.floor(tonumber(length) or 65536))
    )
    if offset >= #content then
        return ""
    end
    return content:sub(offset + 1, offset + length)
end

fs.write_chunk = function(path, offset, data, truncate)
    if type(data) ~= "string" then
        data = tostring(data or "")
    end
    if #data > 65536 then
        return nil, "too_large"
    end
    local existing = nil
    if truncate ~= true then
        existing = fs.read(path)
        if type(existing) ~= "string" then
            existing = ""
        end
    else
        existing = ""
    end
    offset = host_math.floor(tonumber(offset) or 0)
    if offset < 0 then
        offset = #existing
    end
    local prefix = existing:sub(1, offset)
    if #prefix < offset then
        prefix = prefix .. host_string.rep("\0", offset - #prefix)
    end
    local suffix = existing:sub(offset + #data + 1)
    local ok, err = fs.write(path, prefix .. data .. suffix)
    if not ok then
        return nil, err
    end
    return #data
end

fs.readdir = function(path, cursor, limit)
    local names = fs.list(path)
    cursor = host_math.max(0, host_math.floor(tonumber(cursor) or 0))
    limit = host_math.max(
        1,
        host_math.min(128, host_math.floor(tonumber(limit) or 64))
    )
    local result = array()
    local index = cursor + 1
    local stop = host_math.min(#names, cursor + limit)
    while index <= stop do
        local name = names[index]
        local child_path = path and (path .. "/" .. name) or name
        local stat = fs.stat(child_path)
        result[#result + 1] = {
            name = name,
            size = stat and stat.size or 0,
            is_dir = stat and stat.is_dir or false,
        }
        index = index + 1
    end
    return result, stop < #names and stop or nil
end

fs.read_asset = function(path)
    local full_path = normalize_asset_path(path)
    if not full_path then
        return nil, "invalid_path"
    end
    local content, err = read_host_file(full_path)
    if content == nil then
        return nil, err or "not_found"
    end
    if #content > 131072 then
        return nil, "too_large"
    end
    return content
end

local kv_store = {}
local KV_FILE = DATA_DIR .. "/.lumi_sim_kv.json"

local function load_kv()
    local raw = read_host_file(KV_FILE)
    if not raw or raw == "" then
        return
    end
    local ok, decoded = pcall(decode_json, raw)
    if ok and type(decoded) == "table" then
        kv_store = decoded
    end
end

local function save_kv()
    pcall(write_host_file, KV_FILE, encode_json(kv_store, nil, true))
end

load_kv()

local kv = {
    get = function(key, default)
        local value = kv_store[tostring(key)]
        if value == nil then
            return default
        end
        return value
    end,
    set = function(key, value)
        kv_store[tostring(key)] = value
        save_kv()
        return true
    end,
    delete = function(key)
        kv_store[tostring(key)] = nil
        save_kv()
        return true
    end,
    keys = function()
        local keys = array()
        for key in pairs(kv_store) do
            keys[#keys + 1] = key
        end
        host_table.sort(keys)
        return keys
    end,
    clear = function()
        kv_store = {}
        save_kv()
        return true
    end,
}
kv.del = kv.delete

local json = {
    encode = function(value)
        return encode_json(value, nil, true)
    end,
    decode = function(value)
        return decode_json(value)
    end,
}

local BASE64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function base64_encode(data)
    local output = {}
    local index = 1
    local length = #data
    while index <= length do
        local a = data:byte(index) or 0
        local b = data:byte(index + 1)
        local c = data:byte(index + 2)
        local value = a * 65536 + (b or 0) * 256 + (c or 0)
        local first = host_math.floor(value / 262144) % 64
        local second = host_math.floor(value / 4096) % 64
        local third = host_math.floor(value / 64) % 64
        local fourth = value % 64
        output[#output + 1] = BASE64_CHARS:sub(first + 1, first + 1)
        output[#output + 1] = BASE64_CHARS:sub(second + 1, second + 1)
        output[#output + 1] = b and BASE64_CHARS:sub(third + 1, third + 1) or "="
        output[#output + 1] = c and BASE64_CHARS:sub(fourth + 1, fourth + 1) or "="
        index = index + 3
    end
    return host_table.concat(output)
end

local function base64_decode(data)
    local cleaned = tostring(data or ""):gsub("%s+", "")
    local output = {}
    local buffer = 0
    local bits = 0
    for index = 1, #cleaned do
        local char = cleaned:sub(index, index)
        if char ~= "=" then
            local value = BASE64_CHARS:find(char, 1, true)
            if not value then
                error("invalid base64 data")
            end
            buffer = buffer * 64 + (value - 1)
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                local byte = host_math.floor(buffer / (2 ^ bits)) % 256
                output[#output + 1] = host_string.char(byte)
                buffer = buffer % (2 ^ bits)
            end
        end
    end
    return host_table.concat(output)
end

local function image_format_and_size(data)
    if #data >= 24
        and data:sub(1, 8) == "\137PNG\r\n\26\n" then
        local width = data:byte(17) * 16777216
            + data:byte(18) * 65536
            + data:byte(19) * 256
            + data:byte(20)
        local height = data:byte(21) * 16777216
            + data:byte(22) * 65536
            + data:byte(23) * 256
            + data:byte(24)
        if width > 0 and height > 0 then
            return "image/png", width, height
        end
        return nil
    end
    if #data >= 4
        and data:byte(1) == 0xFF
        and data:byte(2) == 0xD8
        and data:byte(3) == 0xFF then
        local position = 3
        while position <= #data - 3 do
            if data:byte(position) ~= 0xFF then
                position = position + 1
            else
                while data:byte(position + 1) == 0xFF do
                    position = position + 1
                end
                local marker = data:byte(position + 1)
                if not marker then
                    break
                end
                if marker == 0xD8 or marker == 0x01
                    or (marker >= 0xD0 and marker <= 0xD7) then
                    position = position + 2
                else
                    local length = (data:byte(position + 2) or 0) * 256
                        + (data:byte(position + 3) or 0)
                    if length < 2 then
                        break
                    end
                    if marker == 0xC0 or marker == 0xC1 or marker == 0xC2
                        or marker == 0xC3 or marker == 0xC5 or marker == 0xC6
                        or marker == 0xC7 or marker == 0xC9 or marker == 0xCA
                        or marker == 0xCB or marker == 0xCD or marker == 0xCE
                        or marker == 0xCF then
                        local height = data:byte(position + 5) * 256
                            + data:byte(position + 6)
                        local width = data:byte(position + 7) * 256
                            + data:byte(position + 8)
                        if width > 0 and height > 0 then
                            return "image/jpeg", width, height
                        end
                        return nil
                    end
                    position = position + 2 + length
                end
            end
        end
    end
    return nil
end

gfx.image = function(rel_path, x, y, width, height, fit)
    if type(rel_path) ~= "string" or rel_path == "" then
        return false, "bad_path"
    end
    local full_path = normalize_data_path(rel_path)
    if not full_path then
        return false, "bad_path"
    end
    local data, read_error = read_host_file(full_path)
    if data == nil then
        return false, read_error or "not_found"
    end
    local mime, image_width, image_height = image_format_and_size(data)
    if not mime then
        return false, "unsupported_format"
    end
    local px = host_math.floor(tonumber(x) or 0)
    local py = host_math.floor(tonumber(y) or 0)
    local pw = host_math.floor(tonumber(width) or 0)
    local ph = host_math.floor(tonumber(height) or 0)
    if pw <= 0 or ph <= 0 then
        return false, "bad_size"
    end
    local mode = tostring(fit or "fit")
    if mode ~= "fill" and mode ~= "cover" then
        mode = "fit"
    end
    emit_draw("image", {
        x = px,
        y = py,
        w = pw,
        h = ph,
        fit = mode,
        iw = image_width,
        ih = image_height,
        data = "data:" .. mime .. ";base64," .. base64_encode(data),
    })
    return true, image_width, image_height
end

local SIM_QR_VERSION = 6
local SIM_QR_MODULES = 41
local SIM_QR_DATA_CODEWORDS = 108
local SIM_QR_MAX_BYTES = 106
local SIM_QR_BLOCK_COUNT = 4
local SIM_QR_DATA_PER_BLOCK = 27
local SIM_QR_EC_PER_BLOCK = 16
local SIM_QR_GF_EXP = {}
local SIM_QR_GF_LOG = {}

do
    local value = 1
    for index = 0, 509 do
        SIM_QR_GF_EXP[index] = value
        if index < 255 then
            SIM_QR_GF_LOG[value] = index
        end
        value = value * 2
        if value >= 256 then
            value = value ~ 0x11D
        end
    end
end

local function sim_qr_gf_mul(first, second)
    if first == 0 or second == 0 then
        return 0
    end
    return SIM_QR_GF_EXP[SIM_QR_GF_LOG[first] + SIM_QR_GF_LOG[second]]
end

local function sim_qr_rs_generator(degree)
    local polynomial = {1}
    for index = 0, degree - 1 do
        local next_polynomial = {}
        for position = 1, #polynomial + 1 do
            next_polynomial[position] = 0
        end
        local factor = SIM_QR_GF_EXP[index]
        for position = 1, #polynomial do
            local coefficient = polynomial[position]
            next_polynomial[position] = next_polynomial[position] ~ coefficient
            next_polynomial[position + 1] = next_polynomial[position + 1]
                ~ sim_qr_gf_mul(coefficient, factor)
        end
        polynomial = next_polynomial
    end
    return polynomial
end

local function sim_qr_rs_remainder(data, degree)
    local generator = sim_qr_rs_generator(degree)
    local work = {}
    for index = 1, #data do
        work[index] = data[index]
    end
    for index = 1, degree do
        work[#data + index] = 0
    end
    for index = 1, #data do
        local coefficient = work[index]
        if coefficient ~= 0 then
            for position = 1, #generator do
                work[index + position - 1] = work[index + position - 1]
                    ~ sim_qr_gf_mul(generator[position], coefficient)
            end
        end
    end
    local result = {}
    for index = 1, degree do
        result[index] = work[#data + index]
    end
    return result
end

local function sim_qr_format_bits(mask)
    local data = mask
    local remainder = data << 10
    for bit_index = 14, 10, -1 do
        if ((remainder >> bit_index) & 1) == 1 then
            remainder = remainder ~ (0x537 << (bit_index - 10))
        end
    end
    return ((data << 10) | remainder) ~ 0x5412
end

local function sim_qr_is_masked(mask, x, y)
    if mask == 0 then
        return (x + y) % 2 == 0
    elseif mask == 1 then
        return y % 2 == 0
    elseif mask == 2 then
        return x % 3 == 0
    elseif mask == 3 then
        return (x + y) % 3 == 0
    elseif mask == 4 then
        return (host_math.floor(y / 2) + host_math.floor(x / 3)) % 2 == 0
    elseif mask == 5 then
        return (x * y) % 2 + (x * y) % 3 == 0
    elseif mask == 6 then
        return ((x * y) % 2 + (x * y) % 3) % 2 == 0
    end
    return ((x + y) % 2 + (x * y) % 3) % 2 == 0
end

local function sim_qr_build_matrix(codewords, mask)
    local modules = {}
    local fixed = {}
    for y = 1, SIM_QR_MODULES do
        modules[y] = {}
        fixed[y] = {}
        for x = 1, SIM_QR_MODULES do
            modules[y][x] = false
            fixed[y][x] = false
        end
    end

    local function set_fixed(x, y, dark)
        local column = x + 1
        local row = y + 1
        if column >= 1 and column <= SIM_QR_MODULES
            and row >= 1 and row <= SIM_QR_MODULES then
            modules[row][column] = dark == true
            fixed[row][column] = true
        end
    end

    for index = 0, SIM_QR_MODULES - 1 do
        set_fixed(6, index, index % 2 == 0)
        set_fixed(index, 6, index % 2 == 0)
    end

    local function draw_finder(center_x, center_y)
        for offset_y = -4, 4 do
            for offset_x = -4, 4 do
                local distance = host_math.max(
                    host_math.abs(offset_x),
                    host_math.abs(offset_y)
                )
                set_fixed(
                    center_x + offset_x,
                    center_y + offset_y,
                    distance ~= 2 and distance ~= 4
                )
            end
        end
    end

    draw_finder(3, 3)
    draw_finder(SIM_QR_MODULES - 4, 3)
    draw_finder(3, SIM_QR_MODULES - 4)

    for offset_y = -2, 2 do
        for offset_x = -2, 2 do
            local distance = host_math.max(
                host_math.abs(offset_x),
                host_math.abs(offset_y)
            )
            set_fixed(34 + offset_x, 34 + offset_y, distance ~= 1)
        end
    end

    local format_bits = sim_qr_format_bits(mask)
    local function format_bit(index)
        return ((format_bits >> index) & 1) == 1
    end

    for index = 0, 5 do
        set_fixed(8, index, format_bit(index))
    end
    set_fixed(8, 7, format_bit(6))
    set_fixed(8, 8, format_bit(7))
    set_fixed(7, 8, format_bit(8))
    for index = 9, 14 do
        set_fixed(14 - index, 8, format_bit(index))
    end
    for index = 0, 7 do
        set_fixed(SIM_QR_MODULES - 1 - index, 8, format_bit(index))
    end
    for index = 8, 14 do
        set_fixed(8, SIM_QR_MODULES - 15 + index, format_bit(index))
    end
    set_fixed(8, 4 * SIM_QR_VERSION + 9, true)

    local total_bits = #codewords * 8
    local bit_index = 0
    local right = SIM_QR_MODULES - 1
    while right >= 1 do
        if right == 6 then
            right = 5
        end
        local upward = ((right + 1) & 2) == 0
        for vertical = 0, SIM_QR_MODULES - 1 do
            local y = upward and (SIM_QR_MODULES - 1 - vertical) or vertical
            for offset = 0, 1 do
                local x = right - offset
                if not fixed[y + 1][x + 1] then
                    local dark = false
                    if bit_index < total_bits then
                        local byte = codewords[host_math.floor(bit_index / 8) + 1]
                        dark = ((byte >> (7 - (bit_index % 8))) & 1) == 1
                    end
                    if sim_qr_is_masked(mask, x, y) then
                        dark = not dark
                    end
                    modules[y + 1][x + 1] = dark
                    bit_index = bit_index + 1
                end
            end
        end
        right = right - 2
    end

    return modules
end

local function sim_qr_encode(payload)
    if type(payload) ~= "string" or #payload > SIM_QR_MAX_BYTES then
        return nil
    end

    local bits = {}
    local function append_bits(value, length)
        for shift = length - 1, 0, -1 do
            bits[#bits + 1] = (value >> shift) & 1
        end
    end

    append_bits(4, 4)
    append_bits(#payload, 8)
    for index = 1, #payload do
        append_bits(payload:byte(index), 8)
    end

    local capacity = SIM_QR_DATA_CODEWORDS * 8
    if #bits > capacity then
        return nil
    end
    for _ = 1, host_math.min(4, capacity - #bits) do
        bits[#bits + 1] = 0
    end
    while #bits % 8 ~= 0 do
        bits[#bits + 1] = 0
    end

    local data = {}
    for index = 1, #bits, 8 do
        local value = 0
        for offset = 0, 7 do
            value = (value << 1) | bits[index + offset]
        end
        data[#data + 1] = value
    end
    local pad = 0xEC
    while #data < SIM_QR_DATA_CODEWORDS do
        data[#data + 1] = pad
        pad = pad == 0xEC and 0x11 or 0xEC
    end

    local blocks = {}
    for block_index = 1, SIM_QR_BLOCK_COUNT do
        local block_data = {}
        local start_index = (block_index - 1) * SIM_QR_DATA_PER_BLOCK
        for index = 1, SIM_QR_DATA_PER_BLOCK do
            block_data[index] = data[start_index + index]
        end
        blocks[block_index] = {
            data = block_data,
            ec = sim_qr_rs_remainder(block_data, SIM_QR_EC_PER_BLOCK),
        }
    end

    local codewords = {}
    for index = 1, SIM_QR_DATA_PER_BLOCK do
        for block_index = 1, SIM_QR_BLOCK_COUNT do
            codewords[#codewords + 1] = blocks[block_index].data[index]
        end
    end
    for index = 1, SIM_QR_EC_PER_BLOCK do
        for block_index = 1, SIM_QR_BLOCK_COUNT do
            codewords[#codewords + 1] = blocks[block_index].ec[index]
        end
    end
    return sim_qr_build_matrix(codewords, 0)
end

gfx.qr = function(x, y, size, text, dark_gray, light_gray)
    local px = host_math.floor(tonumber(x) or 0)
    local py = host_math.floor(tonumber(y) or 0)
    local side = host_math.floor(tonumber(size) or 0)
    if side < 42 or type(text) ~= "string" then
        return false
    end
    local matrix = sim_qr_encode(text)
    if not matrix then
        return false
    end
    local dark = normalize_color(dark_gray, G.INK)
    local light = normalize_color(light_gray, G.PAPER)
    emit_draw("fill", {
        x = px,
        y = py,
        w = side,
        h = side,
        color = light,
    })
    local quiet = 2
    local total = SIM_QR_MODULES + quiet * 2
    local function offset(index)
        return host_math.floor(index * side / total + 0.5)
    end
    for row = 1, SIM_QR_MODULES do
        local column = 1
        while column <= SIM_QR_MODULES do
            if matrix[row][column] then
                local start_column = column
                while column <= SIM_QR_MODULES and matrix[row][column] do
                    column = column + 1
                end
                local end_column = column - 1
                local left = px + offset(quiet + start_column - 1)
                local right = px + offset(quiet + end_column)
                local top = py + offset(quiet + row - 1)
                local bottom = py + offset(quiet + row)
                emit_draw("fill", {
                    x = left,
                    y = top,
                    w = right - left,
                    h = bottom - top,
                    color = dark,
                })
            else
                column = column + 1
            end
        end
    end
    return true
end

local function url_encode(value)
    return (tostring(value or ""):gsub("[^A-Za-z0-9%-_%.~]", function(char)
        return host_string.format("%%%02X", char:byte())
    end))
end

local function url_decode(value)
    local replaced = tostring(value or ""):gsub("+", " ")
    return (replaced:gsub("%%(%x%x)", function(hex)
        return host_string.char(tonumber(hex, 16))
    end))
end

local function bytes_to_hex(value)
    return (value:gsub(".", function(char)
        return host_string.format("%02x", char:byte())
    end))
end

local MD5_SHIFTS = {
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
}

local MD5_K = {
    0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
    0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
    0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
    0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
    0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
    0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
    0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
    0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
}

local SHA256_K = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function u32(value)
    return value & 0xffffffff
end

local function read_u32_le(value, position)
    local a, b, c, d = value:byte(position, position + 3)
    return a + b * 256 + c * 65536 + d * 16777216
end

local function read_u32_be(value, position)
    local a, b, c, d = value:byte(position, position + 3)
    return a * 16777216 + b * 65536 + c * 256 + d
end

local function append_u32_le(parts, value)
    parts[#parts + 1] = host_string.char(
        value & 0xff,
        (value >> 8) & 0xff,
        (value >> 16) & 0xff,
        (value >> 24) & 0xff
    )
end

local function append_u32_be(parts, value)
    parts[#parts + 1] = host_string.char(
        (value >> 24) & 0xff,
        (value >> 16) & 0xff,
        (value >> 8) & 0xff,
        value & 0xff
    )
end

local function pad_hash_message(message, big_endian)
    local bit_length = #message * 8
    local zero_count = (56 - (#message + 1) % 64) % 64
    local parts = { message, "\128", host_string.rep("\0", zero_count) }
    local low = u32(bit_length)
    local high = u32(bit_length >> 32)
    if big_endian then
        append_u32_be(parts, high)
        append_u32_be(parts, low)
    else
        append_u32_le(parts, low)
        append_u32_le(parts, high)
    end
    return host_table.concat(parts)
end

local function rol32(value, bits)
    return u32((value << bits) | (value >> (32 - bits)))
end

local function rotr32(value, bits)
    return u32((value >> bits) | (value << (32 - bits)))
end

local function hex_u32_le(value)
    return host_string.format(
        "%02x%02x%02x%02x",
        value & 0xff,
        (value >> 8) & 0xff,
        (value >> 16) & 0xff,
        (value >> 24) & 0xff
    )
end

local function hex_u32_be(value)
    return host_string.format(
        "%02x%02x%02x%02x",
        (value >> 24) & 0xff,
        (value >> 16) & 0xff,
        (value >> 8) & 0xff,
        value & 0xff
    )
end

local function pure_md5_hex(message)
    local padded = pad_hash_message(message, false)
    local a0, b0, c0, d0 = 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476
    local words = {}
    for offset = 1, #padded, 64 do
        for index = 0, 15 do
            words[index] = read_u32_le(padded, offset + index * 4)
        end
        local a, b, c, d = a0, b0, c0, d0
        for index = 0, 63 do
            local mix
            local word_index
            if index < 16 then
                mix = (b & c) | (u32(~b) & d)
                word_index = index
            elseif index < 32 then
                mix = (d & b) | (u32(~d) & c)
                word_index = (5 * index + 1) % 16
            elseif index < 48 then
                mix = b ~ c ~ d
                word_index = (3 * index + 5) % 16
            else
                mix = c ~ (b | u32(~d))
                word_index = (7 * index) % 16
            end
            local total = u32(mix + a + MD5_K[index + 1] + words[word_index])
            local previous_d = d
            d = c
            c = b
            b = u32(b + rol32(total, MD5_SHIFTS[index + 1]))
            a = previous_d
        end
        a0 = u32(a0 + a)
        b0 = u32(b0 + b)
        c0 = u32(c0 + c)
        d0 = u32(d0 + d)
    end
    return hex_u32_le(a0) .. hex_u32_le(b0) .. hex_u32_le(c0) .. hex_u32_le(d0)
end

local function pure_sha256_hex(message)
    local padded = pad_hash_message(message, true)
    local hash = {
        0x6a09e667,
        0xbb67ae85,
        0x3c6ef372,
        0xa54ff53a,
        0x510e527f,
        0x9b05688c,
        0x1f83d9ab,
        0x5be0cd19,
    }
    local words = {}
    for offset = 1, #padded, 64 do
        for index = 0, 15 do
            words[index] = read_u32_be(padded, offset + index * 4)
        end
        for index = 16, 63 do
            local previous_15 = words[index - 15]
            local previous_2 = words[index - 2]
            local s0 = rotr32(previous_15, 7) ~ rotr32(previous_15, 18) ~ (previous_15 >> 3)
            local s1 = rotr32(previous_2, 17) ~ rotr32(previous_2, 19) ~ (previous_2 >> 10)
            words[index] = u32(words[index - 16] + s0 + words[index - 7] + s1)
        end

        local a, b, c, d, e, f, g, h =
            hash[1], hash[2], hash[3], hash[4], hash[5], hash[6], hash[7], hash[8]
        for index = 0, 63 do
            local s1 = rotr32(e, 6) ~ rotr32(e, 11) ~ rotr32(e, 25)
            local ch = (e & f) ~ (u32(~e) & g)
            local temp1 = u32(h + s1 + ch + SHA256_K[index + 1] + words[index])
            local s0 = rotr32(a, 2) ~ rotr32(a, 13) ~ rotr32(a, 22)
            local maj = (a & b) ~ (a & c) ~ (b & c)
            local temp2 = u32(s0 + maj)
            h = g
            g = f
            f = e
            e = u32(d + temp1)
            d = c
            c = b
            b = a
            a = u32(temp1 + temp2)
        end
        hash[1] = u32(hash[1] + a)
        hash[2] = u32(hash[2] + b)
        hash[3] = u32(hash[3] + c)
        hash[4] = u32(hash[4] + d)
        hash[5] = u32(hash[5] + e)
        hash[6] = u32(hash[6] + f)
        hash[7] = u32(hash[7] + g)
        hash[8] = u32(hash[8] + h)
    end
    local output = {}
    for index = 1, 8 do
        output[index] = hex_u32_be(hash[index])
    end
    return host_table.concat(output)
end

local crypto = {
    md5 = function(value)
        if ok_md5 and md5_lib and md5_lib.sumhexa then
            return md5_lib.sumhexa(tostring(value or ""))
        end
        return pure_md5_hex(tostring(value or ""))
    end,
    sha256 = function(value)
        if ok_sha2 and sha2_lib and sha2_lib.digest256 then
            return bytes_to_hex(sha2_lib.digest256(tostring(value or "")))
        end
        return pure_sha256_hex(tostring(value or ""))
    end,
    base64_encode = base64_encode,
    base64_decode = base64_decode,
    url_encode = url_encode,
    url_decode = url_decode,
}

local ui = {}

ui.input = function(options)
    local input_options = {}
    if type(options) == "string" then
        input_options.title = options
    elseif type(options) == "table" then
        for _, key in ipairs({ "title", "value", "placeholder", "max_len", "password" }) do
            input_options[key] = options[key]
        end
    end
    emit(object({
        type = "ui_input",
        options = object(input_options),
    }))
    return true
end

local host_net_connected = rawget(_G, "__lumi_host_net_connected")
local host_net_request = rawget(_G, "__lumi_host_net_request")
local host_net_cancel = rawget(_G, "__lumi_host_net_cancel")
local host_wifi_ensure = rawget(_G, "__lumi_host_wifi_ensure")
local host_open_wifi = rawget(_G, "__lumi_host_open_wifi")
local net_requests = {}
local net_active_count = 0

local function net_is_connected()
    if type(host_net_connected) ~= "function" then
        return false
    end
    local ok, connected = pcall(host_net_connected)
    return ok and connected == true
end

local function net_request(options)
    if type(options) ~= "table" then
        return nil, "bad_url"
    end
    local url = options.url
    if type(url) ~= "string" or url == "" then
        return nil, "bad_url"
    end
    if #url > 1023 then
        return nil, "url_too_long"
    end
    if not (url:match("^http://") or url:match("^https://")) then
        return nil, "bad_url"
    end
    if type(host_net_request) ~= "function" or not net_is_connected() then
        return nil, "no_wifi"
    end
    if net_active_count >= 4 then
        return nil, "busy"
    end
    local method = tostring(options.method or "GET"):upper()
    local allowed_methods = {
        GET = true,
        POST = true,
        PUT = true,
        PATCH = true,
        DELETE = true,
        HEAD = true,
    }
    if not allowed_methods[method] then
        return nil, "bad_method"
    end
    local body = options.body
    if body ~= nil then
        if type(body) ~= "string" then
            body = tostring(body)
        end
        if #body > 65536 then
            return nil, "body_too_large"
        end
    end
    local save_to = options.save_to
    if save_to ~= nil then
        if type(save_to) ~= "string" or #save_to > 96
            or type(normalize_data_path(save_to)) ~= "string" then
            return nil, "bad_path"
        end
    end
    local host_options = {
        url = url,
        method = method,
        headers = type(options.headers) == "table" and options.headers or nil,
        body = body,
        timeout_ms = tonumber(options.timeout_ms) or 15000,
        max_bytes = host_math.min(
            262144,
            host_math.max(1, host_math.floor(tonumber(options.max_bytes) or 131072))
        ),
        ua = options.ua,
    }
    if options.follow_redirects ~= nil then
        host_options.follow_redirects = options.follow_redirects == true
    end
    local encode_ok, encoded = pcall(encode_json, host_options, nil, true)
    if not encode_ok or type(encoded) ~= "string" then
        return nil, "task_fail"
    end
    local ok, request_id = pcall(host_net_request, encoded)
    if not ok or type(request_id) ~= "number" or request_id <= 0 then
        return nil, "task_fail"
    end
    request_id = host_math.floor(request_id)
    net_requests[request_id] = {save_to = save_to}
    net_active_count = net_active_count + 1
    return request_id
end

local function complete_net_request(request_id, ok, status, payload)
    local metadata = net_requests[request_id]
    if not metadata then
        return nil
    end
    net_requests[request_id] = nil
    net_active_count = host_math.max(0, net_active_count - 1)
    local success = ok == true
    local status_code = tonumber(status) or 0
    local body = payload
    if type(body) ~= "string" then
        body = body == nil and "" or tostring(body)
    end
    if success and status_code >= 200 and status_code < 300 and metadata.save_to then
        local full_path = normalize_data_path(metadata.save_to)
        if not full_path then
            return request_id, false, status_code, "bad_path"
        end
        local wrote, write_error = write_host_file(full_path, body)
        if not wrote then
            return request_id, false, status_code, write_error or "write_failed"
        end
        body = metadata.save_to
    end
    return request_id, success, status_code, body
end

local net = {
    request = net_request,
    get = function(url, options)
        local request_options = {}
        if type(options) == "table" then
            for key, value in pairs(options) do
                request_options[key] = value
            end
        end
        request_options.url = url
        request_options.method = "GET"
        return net_request(request_options)
    end,
    download = function(url, path, options)
        local request_options = {}
        if type(options) == "table" then
            for key, value in pairs(options) do
                request_options[key] = value
            end
        end
        request_options.url = url
        request_options.method = "GET"
        request_options.save_to = path
        return net_request(request_options)
    end,
    cancel = function(request_id)
        if request_id == nil then
            for pending_id in pairs(net_requests) do
                if type(host_net_cancel) == "function" then
                    pcall(host_net_cancel, pending_id)
                end
            end
            net_requests = {}
            net_active_count = 0
            return true
        end
        request_id = tonumber(request_id)
        if not request_id or not net_requests[request_id] then
            return false
        end
        if type(host_net_cancel) == "function" then
            pcall(host_net_cancel, request_id)
        end
        net_requests[request_id] = nil
        net_active_count = host_math.max(0, net_active_count - 1)
        return true
    end,
    busy = function()
        return net_active_count > 0
    end,
    active = function()
        return net_active_count
    end,
    status = function(request_id)
        if request_id ~= nil then
            return net_requests[request_id] and "pending" or nil
        end
        local status = read_host_net_status()
        if not status then
            return {
                wifi_on = false,
                connected = false,
                ssid = "",
                level = 0,
                active = net_active_count,
                max_slots = 4,
            }
        end
        return {
            wifi_on = status.wifi_on == true,
            connected = status.connected == true,
            ssid = tostring(status.ssid or ""),
            level = tonumber(status.level) or 0,
            active = net_active_count,
            max_slots = tonumber(status.max_slots) or 4,
        }
    end,
    wifi_ensure = function()
        if type(host_wifi_ensure) == "function" then
            pcall(host_wifi_ensure)
        else
            emit_log("info", "net.wifi_ensure requested (simulator network is offline)")
        end
    end,
    open_wifi = function()
        if type(host_open_wifi) == "function" then
            pcall(host_open_wifi)
        else
            emit_log("info", "net.open_wifi requested (Wi-Fi settings are not simulated)")
        end
    end,
    _complete = complete_net_request,
}

local alarm_items = {}
local alarm_ring = 0
local alarm_tone = 2200
local ALARM_FILE = DATA_DIR .. "/.lumi_sim_alarm.json"

local function load_alarm_store()
    local raw = read_host_file(ALARM_FILE)
    if not raw or raw == "" then
        return
    end
    local ok, decoded = pcall(decode_json, raw)
    if not ok or type(decoded) ~= "table" then
        return
    end
    if type(decoded.items) == "table" then
        alarm_items = decoded.items
    end
    alarm_ring = tonumber(decoded.ring) or 0
    alarm_tone = tonumber(decoded.tone) or 2200
end

local function save_alarm_store()
    local payload = object({
        items = array(alarm_items),
        ring = alarm_ring,
        tone = alarm_tone,
    })
    pcall(write_host_file, ALARM_FILE, encode_json(payload, nil, true))
end

local function copy_alarm(item)
    return {
        id = item.id,
        enabled = item.enabled == true,
        hour = item.hour or 0,
        min = item.min or 0,
        repeat_mask = item.repeat_mask or 0,
        label = item.label or "",
    }
end

load_alarm_store()

local alarm = {}

alarm.list = function()
    local result = array()
    for _, item in ipairs(alarm_items) do
        result[#result + 1] = copy_alarm(item)
    end
    return result
end

alarm.add = function(hour, minute, repeat_mask, label)
    local next_id = 1
    for _, item in ipairs(alarm_items) do
        if (tonumber(item.id) or 0) >= next_id then
            next_id = (tonumber(item.id) or 0) + 1
        end
    end
    local item = {
        id = next_id,
        enabled = true,
        hour = tonumber(hour) or 0,
        min = tonumber(minute) or 0,
        repeat_mask = tonumber(repeat_mask) or 0,
        label = tostring(label or ""),
    }
    alarm_items[#alarm_items + 1] = item
    save_alarm_store()
    return next_id
end

alarm.update = function(id, enabled, hour, minute, repeat_mask, label)
    for _, item in ipairs(alarm_items) do
        if item.id == id then
            item.enabled = enabled == true
            item.hour = tonumber(hour) or item.hour
            item.min = tonumber(minute) or item.min
            item.repeat_mask = tonumber(repeat_mask) or 0
            item.label = tostring(label or "")
            save_alarm_store()
            return true
        end
    end
    return false
end

alarm.remove = function(id)
    for index, item in ipairs(alarm_items) do
        if item.id == id then
            host_table.remove(alarm_items, index)
            save_alarm_store()
            return true
        end
    end
    return false
end

alarm.next = function()
    local now_table = host_os.date("*t")
    local now_seconds = now_table.hour * 3600 + now_table.min * 60 + now_table.sec
    local best = nil
    for _, item in ipairs(alarm_items) do
        if item.enabled then
            for day_offset = 0, 7 do
                local target_table = host_os.date("*t", host_os.time(now_table) + day_offset * 86400)
                local target_wday = (target_table.wday - 1) % 7
                local bit = 2 ^ target_wday
                local allowed = (item.repeat_mask or 0) == 0 or host_math.floor((item.repeat_mask or 0) / bit) % 2 == 1
                if allowed then
                    local target_seconds = day_offset * 86400 + item.hour * 3600 + item.min * 60
                    local delta = target_seconds - now_seconds
                    if delta <= 0 and day_offset == 0 then
                        delta = delta + 86400
                    end
                    if delta > 0 and (best == nil or delta < best) then
                        best = delta
                    end
                end
            end
        end
    end
    if best == nil then
        return nil
    end
    local next_time = host_os.date("*t", host_os.time(now_table) + best)
    for _, item in ipairs(alarm_items) do
        if item.enabled and item.hour == next_time.hour and item.min == next_time.min then
            return best, item.hour, item.min, item.label or ""
        end
    end
    return best, next_time.hour, next_time.min, ""
end

alarm.ring = function()
    return alarm_ring
end

alarm.set_ring = function(value)
    alarm_ring = tonumber(value) or 0
    save_alarm_store()
end

alarm.tone_hz = function()
    return alarm_tone
end

alarm.set_tone_hz = function(value)
    alarm_tone = tonumber(value) or alarm_tone
    save_alarm_store()
end

local library = {
    count = function()
        return 0
    end,
    current = function()
        return nil
    end,
    get = function()
        return nil
    end,
    list = function()
        return array()
    end,
    find_by_file = function()
        return nil
    end,
    hash = function()
        return nil
    end,
    import_book = function()
        return nil, "no_sd"
    end,
}

local reader = {
    get_progress = function()
        return nil
    end,
    set_progress = function()
        return false
    end,
    open = function()
        return false
    end,
    bookmarks = function()
        return array()
    end,
}

local lock_state = {
    active = false,
    style = 0,
    exists = false,
    has_image = false,
    has_canvas = false,
    has_overlay = false,
    owner = "",
    source = "none",
    rev = 0,
}

local function activate_lock_state()
    lock_state.active = true
    lock_state.style = 4
    lock_state.exists = true
    lock_state.owner = APP_ID
    lock_state.rev = lock_state.rev + 1
end

local lock = {
    status = function()
        return shallow_copy(lock_state)
    end,
    set_image = function(path, options)
        if type(path) ~= "string" or path == "" then
            return nil, "bad_path"
        end
        lock_state.has_image = true
        lock_state.source = "image"
        if type(options) ~= "table" or options.activate ~= false then
            activate_lock_state()
        end
        if type(options) == "table" and options.clear_overlay == true then
            lock_state.has_overlay = false
        end
        return true
    end,
    capture = function(options)
        local activate = type(options) ~= "table" or options.activate ~= false
        lock_state.has_canvas = true
        lock_state.source = "canvas"
        if activate then
            activate_lock_state()
        end
        if type(options) == "table" and options.clear_overlay == true then
            lock_state.has_overlay = false
        end
        emit_log(
            "info",
            "lock.capture simulated; lock-screen state is in memory only"
        )
        return true
    end,
    set_overlay = function(spec, options)
        local encoded = spec
        if type(spec) == "table" then
            local ok, value = pcall(encode_json, spec, nil, true)
            if not ok then
                return nil, "invalid_overlay"
            end
            encoded = value
        end
        if type(encoded) ~= "string" or #encoded > 16384 then
            return nil, "invalid_overlay"
        end
        lock_state.has_overlay = true
        if type(options) ~= "table" or options.activate ~= false then
            activate_lock_state()
        end
        return true
    end,
    clear = function(what)
        what = what or "all"
        if what == "overlay" then
            lock_state.has_overlay = false
        elseif what == "image" then
            lock_state.has_image = false
        else
            lock_state.has_image = false
            lock_state.has_canvas = false
            lock_state.has_overlay = false
        end
        if not lock_state.has_image
            and not lock_state.has_canvas
            and not lock_state.has_overlay then
            lock_state.active = false
            lock_state.style = 0
            lock_state.exists = false
            lock_state.owner = ""
            lock_state.source = "none"
        end
        lock_state.rev = lock_state.rev + 1
        return true
    end,
}

local quotes = {
    count = function()
        return 0
    end,
    list = function()
        return {}
    end,
    delete = function()
        return false
    end,
    open = function()
        return false
    end,
}

local function append_u16_le(parts, value)
    parts[#parts + 1] = host_string.char(value & 0xff, (value >> 8) & 0xff)
end

local crc32_table = nil

local function crc32(data)
    if not crc32_table then
        crc32_table = {}
        for index = 0, 255 do
            local value = index
            for _ = 1, 8 do
                if (value & 1) ~= 0 then
                    value = (value >> 1) ~ 0xedb88320
                else
                    value = value >> 1
                end
            end
            crc32_table[index] = u32(value)
        end
    end
    local result = 0xffffffff
    for index = 1, #data do
        local byte = data:byte(index)
        result = crc32_table[(result ~ byte) & 0xff] ~ (result >> 8)
    end
    return u32(result ~ 0xffffffff)
end

local zip = {}

zip.pack = function(out_rel, items)
    if type(out_rel) ~= "string" or type(items) ~= "table" then
        return nil, "invalid_arguments"
    end
    if #items > 256 then
        return nil, "too_many_entries"
    end
    local prepared = {}
    local total_size = 0
    local seen = {}
    for _, item in ipairs(items) do
        if type(item) ~= "table" or type(item.name) ~= "string"
            or item.name == "" or #item.name >= 127
            or item.name:sub(1, 1) == "/" or item.name:find("\\", 1, true)
            or item.name:find("..", 1, true) or seen[item.name] then
            return nil, "bad_entry"
        end
        local data = item.data
        if data == nil and type(item.file) == "string" then
            data = fs.read(item.file)
        end
        if type(data) ~= "string" then
            return nil, "bad_entry"
        end
        total_size = total_size + #data
        if total_size > 16 * 1024 * 1024 then
            return nil, "too_large"
        end
        seen[item.name] = true
        prepared[#prepared + 1] = {
            name = item.name,
            data = data,
            crc = crc32(data),
        }
    end

    local output = {}
    local central = {}
    local offset = 0
    for _, item in ipairs(prepared) do
        local name_len = #item.name
        append_u32_le(output, 0x04034b50)
        append_u16_le(output, 20)
        append_u16_le(output, 0)
        append_u16_le(output, 0)
        append_u16_le(output, 0)
        append_u16_le(output, 0x0021)
        append_u32_le(output, item.crc)
        append_u32_le(output, #item.data)
        append_u32_le(output, #item.data)
        append_u16_le(output, name_len)
        append_u16_le(output, 0)
        output[#output + 1] = item.name
        output[#output + 1] = item.data

        append_u32_le(central, 0x02014b50)
        append_u16_le(central, 20)
        append_u16_le(central, 20)
        append_u16_le(central, 0)
        append_u16_le(central, 0)
        append_u16_le(central, 0)
        append_u16_le(central, 0x0021)
        append_u32_le(central, item.crc)
        append_u32_le(central, #item.data)
        append_u32_le(central, #item.data)
        append_u16_le(central, name_len)
        append_u16_le(central, 0)
        append_u16_le(central, 0)
        append_u16_le(central, 0)
        append_u16_le(central, 0)
        append_u32_le(central, 0)
        append_u32_le(central, offset)
        central[#central + 1] = item.name
        offset = offset + 30 + name_len + #item.data
    end
    local central_offset = offset
    local central_data = host_table.concat(central)
    output[#output + 1] = central_data
    append_u32_le(output, 0x06054b50)
    append_u16_le(output, 0)
    append_u16_le(output, 0)
    append_u16_le(output, #prepared)
    append_u16_le(output, #prepared)
    append_u32_le(output, #central_data)
    append_u32_le(output, central_offset)
    append_u16_le(output, 0)
    local archive = host_table.concat(output)
    local ok, err = fs.write(out_rel, archive)
    if not ok then
        return nil, err or "write_failed"
    end
    return true, #archive
end

local function install_environment()
    local loaded_modules = {}
    local loading_modules = {}

    local function sandbox_require(modname)
        if type(modname) ~= "string"
            or #modname > 96
            or not modname:match("^[A-Za-z0-9_.-]+$") then
            error("invalid module name: " .. tostring(modname), 2)
        end
        if loaded_modules[modname] ~= nil then
            return loaded_modules[modname]
        end
        if loading_modules[modname] then
            error("circular require: " .. modname, 2)
        end
        local relative = modname:gsub("%.", "/") .. ".lua"
        local full_path = normalize_asset_path(relative)
        local source = full_path and read_host_file(full_path) or nil
        if not source then
            error("module not found: " .. modname, 2)
        end
        if #source > 131072 then
            error("module exceeds 128 KiB: " .. modname, 2)
        end
        loading_modules[modname] = true
        local chunk, compile_error = host_load(
            source,
            "@" .. (full_path or relative),
            "t",
            env
        )
        if not chunk then
            loading_modules[modname] = nil
            error(compile_error, 2)
        end
        local ok, value = xpcall(chunk, function(message)
            return host_debug.traceback(tostring(message), 2)
        end)
        loading_modules[modname] = nil
        if not ok then
            error(value, 2)
        end
        if value == nil then
            value = true
        end
        loaded_modules[modname] = value
        return value
    end

    env = {
        _VERSION = _VERSION,
        assert = assert,
        error = error,
        getmetatable = getmetatable,
        ipairs = ipairs,
        next = next,
        pairs = pairs,
        pcall = pcall,
        rawequal = rawequal,
        rawget = rawget,
        rawlen = rawlen,
        rawset = rawset,
        select = select,
        setmetatable = setmetatable,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
        xpcall = xpcall,
        collectgarbage = collectgarbage,
        math = shallow_copy(host_math),
        string = shallow_copy(host_string),
        table = shallow_copy(host_table),
        utf8 = host_utf8 and shallow_copy(host_utf8) or nil,
        gfx = gfx,
        sys = sys,
        fs = fs,
        json = json,
        kv = kv,
        crypto = crypto,
        ui = ui,
        net = net,
        alarm = alarm,
        library = library,
        reader = reader,
        lock = lock,
        quotes = quotes,
        zip = zip,
        require = sandbox_require,
    }
    env._G = env
    env.load = function(chunk, chunkname, mode, chunk_env)
        if type(mode) == "string" and mode:find("b", 1, true) then
            return nil, "binary Lua chunks are disabled"
        end
        return host_load(chunk, chunkname or "=(load)", "t", chunk_env or env)
    end
    env.print = function(...)
        local parts = {}
        for index = 1, select("#", ...) do
            parts[#parts + 1] = tostring(select(index, ...))
        end
        emit_log("print", host_table.concat(parts, "\t"))
    end
    env.warn = function(...)
        local parts = {}
        for index = 1, select("#", ...) do
            parts[#parts + 1] = tostring(select(index, ...))
        end
        emit_log("warn", host_table.concat(parts, "\t"))
    end
end

local function call_callback(name, ...)
    if exited then
        return false
    end
    local callback = env[name]
    if type(callback) ~= "function" then
        return false
    end
    local arguments = host_table.pack(...)
    local ok, err = xpcall(function()
        return callback(host_table.unpack(arguments, 1, arguments.n))
    end, function(message)
        return host_debug.traceback(tostring(message), 2)
    end)
    if not ok then
        emit_error(name, err)
    end
    return true
end

local function finish_exit()
    if exiting or exited then
        return
    end
    exiting = true
    exit_requested = false
    call_callback("on_exit")
    exiting = false
    exited = true
    app_state.timer_ms = 0
    emit_state()
    emit(object({ type = "exit" }))
end

local function draw_and_present()
    local before = flush_counter
    call_callback("on_draw")
    if exited or exiting then
        return
    end
    if exit_requested then
        finish_exit()
        return
    end
    if flush_counter == before then
        gfx_flush("page")
    end
    drawn_once = true
end

local function apply_orientation_if_pending()
    if not pending_orientation or exited or exiting or exit_requested then
        return false
    end
    local orientation = pending_orientation
    pending_orientation = nil
    PANEL_W, PANEL_H = dimensions_for_orientation(orientation)
    W, H = viewport_size(PANEL_W, PANEL_H, app_state.keys_visible)
    app_state.orientation = PANEL_W > PANEL_H and "landscape" or "portrait"
    emit_screen()
    emit_state()
    draw_and_present()
    return true
end

local function after_callback()
    if exit_requested then
        finish_exit()
        return
    end
    apply_orientation_if_pending()
    if exit_requested then
        finish_exit()
        return
    end
    if viewport_redraw_pending and drawn_once and not exited and not exiting then
        viewport_redraw_pending = false
        draw_and_present()
    end
end

local function load_app()
    install_environment()
    local entry = APP_DIR .. "/src/main.lua"
    local source = read_host_file(entry)
    if not source then
        entry = APP_DIR .. "/payload/main.lua"
        source = read_host_file(entry)
        if not source then
            emit_error("load", "cannot read " .. entry)
            return false
        end
    end
    APP_ASSET_DIR = entry:match("^(.*)/main%.lua$") or (APP_DIR .. "/payload")
    local chunk, compile_error = load(source, "@" .. entry, "t", env)
    if not chunk then
        emit_error("load", compile_error)
        return false
    end
    local ok, runtime_error = xpcall(chunk, function(message)
        return host_debug.traceback(tostring(message), 2)
    end)
    if not ok then
        emit_error("load", runtime_error)
        return false
    end
    callbacks_ready = true
    return true
end

local function draw_valid_flush_rect(x, y, width, height)
    return (tonumber(width) or 0) >= W and (tonumber(height) or 0) >= H
        and (tonumber(x) or 0) <= 0 and (tonumber(y) or 0) <= 0
end

local function resize_screen(width, height)
    local next_w = host_math.floor(tonumber(width) or PANEL_W)
    local next_h = host_math.floor(tonumber(height) or PANEL_H)
    if next_w < 200 or next_h < 200 then
        return
    end
    PANEL_W, PANEL_H = next_w, next_h
    W, H = viewport_size(PANEL_W, PANEL_H, app_state.keys_visible)
    app_state.orientation = PANEL_W > PANEL_H and "landscape" or "portrait"
    app_state.flip = false
    pending_orientation = nil
    emit_screen()
    emit_state()
    if callbacks_ready and not exited then
        draw_and_present()
        after_callback()
    end
end

local function dispatch_command(command)
    local name = command.cmd
    current_millis = tonumber(command.now_ms) or current_millis

    if name == "ping" then
        return
    elseif name == "resize" then
        resize_screen(command.width, command.height)
        return
    end

    if exited then
        return
    end

    if name == "touch" then
        call_callback("on_touch", tostring(command.ev or "down"), tonumber(command.x) or 0, tonumber(command.y) or 0)
    elseif name == "swipe" then
        call_callback("on_swipe", tonumber(command.dir) or 0)
    elseif name == "vswipe" then
        call_callback("on_vswipe", tonumber(command.dir) or 0)
    elseif name == "key" then
        call_callback("on_key", tonumber(command.key) or 0)
    elseif name == "timer" then
        local timer_id = host_math.floor(tonumber(command.timer_id) or 0)
        local slot = timer_slots[timer_id]
        if slot and slot.repeat_flag ~= true then
            timer_slots[timer_id] = nil
            refresh_timer_state()
        end
        call_callback("on_timer", current_millis, timer_id)
    elseif name == "wake" then
        if not call_callback("on_wake") then
            draw_and_present()
        end
    elseif name == "input" then
        call_callback("on_input", command.ok == true, tostring(command.text or ""))
    elseif name == "net_result" then
        local request_id, net_ok, net_status, net_payload = net._complete(
            tonumber(command.id),
            command.ok == true,
            tonumber(command.status) or 0,
            command.payload
        )
        if request_id then
            call_callback("on_net", request_id, net_ok, net_status, net_payload)
        end
    elseif name == "wifi" then
        call_callback("on_wifi", command.connected == true, tostring(command.ssid or ""))
    elseif name == "exit" then
        exit_requested = true
        finish_exit()
        return
    end
    after_callback()
end

emit_screen()

if load_app() then
    call_callback("on_init")
    after_callback()
    if not exited and not exit_requested then
        emit_state()
        local oriented = apply_orientation_if_pending()
        if not oriented then
            draw_and_present()
            after_callback()
        end
    elseif exit_requested then
        finish_exit()
    end
end

emit_state()
emit_done()

for line in host_io.lines() do
    if line ~= "" then
        local ok, command = pcall(decode_json, line)
        if ok and type(command) == "table" then
            local dispatch_ok, dispatch_error = xpcall(function()
                dispatch_command(command)
            end, function(message)
                return host_debug.traceback(tostring(message), 2)
            end)
            if not dispatch_ok then
                emit_error("simulator", dispatch_error)
            end
        else
            emit_error("simulator", "invalid command: " .. tostring(command))
        end
        emit_state()
        emit_done()
    end
end
