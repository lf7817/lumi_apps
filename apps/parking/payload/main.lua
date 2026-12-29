-- 停车码：生成可扫码拨号的停车联系页，并支持常亮值守与一键设为锁屏壁纸。

local G = gfx.G

local SAVE_FILE = "config.json"
local PAGE_BASE = "https://lf7817.github.io/lumi_apps/parking/"
local QR_VERSION = 6
local QR_MODULES = 41
local QR_DATA_CODEWORDS = 108
local QR_MAX_URL = 106
local QR_BLOCK_COUNT = 4
local QR_DATA_PER_BLOCK = 27
local QR_EC_PER_BLOCK = 16
local BASE64URL = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

local config = {
    version = 1,
    phone = "",
    label = "",
}
local screen = "edit"
local qr_matrix = nil
local pending_lock = false
local input_field = nil
local hits = {}
local save_dirty = false
local save_dirty_at = nil
local save_dirty_count = 0
local keys_were_visible = true
local controls_open = false
local controls_expire_at = 0
local controls_timer_running = false
local CONTROLS_IDLE_MS = 15000
local FIRST_HINT_MS = 5000
local present

local function round(value)
    return math.floor(value + 0.5)
end

local function trim(value)
    if type(value) ~= "string" then
        return ""
    end
    return (value:match("^%s*(.-)%s*$") or "")
end

local function toast(message)
    if sys.toast then
        pcall(sys.toast, message)
    end
end

local function normalize_phone(value)
    if type(value) ~= "string" then
        return nil
    end
    local text = trim(value)
    if text == "" then
        return nil
    end
    local plus = text:sub(1, 1) == "+"
    text = text:gsub("[%s%-%(%)%.]", "")
    if plus then
        if text:sub(1, 1) ~= "+" then
            return nil
        end
        text = text:sub(2)
    end
    if not text:match("^%d+$") then
        return nil
    end
    local length = #text
    if length < 7 or length > 15 then
        return nil
    end
    if plus then
        return "+" .. text
    end
    return text
end

local function normalize_label(value)
    if type(value) ~= "string" then
        return nil
    end
    local text = trim(value)
    if text == "" then
        return ""
    end
    if text:find("[%z\1-\31\127]") or #text > 24 then
        return nil
    end
    local ok, count = pcall(utf8.len, text)
    if not ok or not count or count > 8 then
        return nil
    end
    return text
end

local function has_valid_phone()
    return normalize_phone(config.phone) ~= nil
end

local function mask_phone(phone)
    local plus = phone:sub(1, 1) == "+"
    local digits = plus and phone:sub(2) or phone
    local count = #digits
    local head, tail
    if count >= 8 then
        head = digits:sub(1, 3)
        tail = digits:sub(-4)
    elseif count >= 5 then
        head = digits:sub(1, 1)
        tail = digits:sub(-2)
    else
        return phone
    end
    local hidden = math.max(2, count - #head - #tail)
    return (plus and "+" or "") .. head .. string.rep("•", hidden) .. tail
end

local function base64url_encode(value)
    local out = {}
    local index = 1
    while index <= #value do
        local first = value:byte(index) or 0
        local second = value:byte(index + 1)
        local third = value:byte(index + 2)
        local word = (first << 16) | ((second or 0) << 8) | (third or 0)
        out[#out + 1] = BASE64URL:sub(((word >> 18) & 63) + 1, ((word >> 18) & 63) + 1)
        out[#out + 1] = BASE64URL:sub(((word >> 12) & 63) + 1, ((word >> 12) & 63) + 1)
        if second then
            out[#out + 1] = BASE64URL:sub(((word >> 6) & 63) + 1, ((word >> 6) & 63) + 1)
        end
        if third then
            out[#out + 1] = BASE64URL:sub((word & 63) + 1, (word & 63) + 1)
        end
        index = index + 3
    end
    return table.concat(out)
end

local function build_page_url()
    local phone = normalize_phone(config.phone)
    if not phone then
        return nil
    end
    local encoded_phone = phone:sub(1, 1) == "+"
        and ("%2B" .. phone:sub(2))
        or phone
    local url = PAGE_BASE .. "?v=1&p=" .. encoded_phone
    if config.label ~= "" then
        url = url .. "&n=" .. base64url_encode(config.label)
    end
    if #url > QR_MAX_URL then
        return nil
    end
    return url
end

local GF_EXP = {}
local GF_LOG = {}
do
    local value = 1
    for index = 0, 509 do
        GF_EXP[index] = value
        if index < 255 then
            GF_LOG[value] = index
        end
        value = value * 2
        if value >= 256 then
            value = value ~ 0x11D
        end
    end
end

local function gf_mul(first, second)
    if first == 0 or second == 0 then
        return 0
    end
    return GF_EXP[GF_LOG[first] + GF_LOG[second]]
end

local function rs_generator(degree)
    local polynomial = {1}
    for index = 0, degree - 1 do
        local next_polynomial = {}
        for position = 1, #polynomial + 1 do
            next_polynomial[position] = 0
        end
        local factor = GF_EXP[index]
        for position = 1, #polynomial do
            local coefficient = polynomial[position]
            next_polynomial[position] = next_polynomial[position] ~ coefficient
            next_polynomial[position + 1] = next_polynomial[position + 1]
                ~ gf_mul(coefficient, factor)
        end
        polynomial = next_polynomial
    end
    return polynomial
end

local function rs_remainder(data, degree)
    local generator = rs_generator(degree)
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
                    ~ gf_mul(generator[position], coefficient)
            end
        end
    end
    local result = {}
    for index = 1, degree do
        result[index] = work[#data + index]
    end
    return result
end

local function qr_format_bits(mask)
    local data = mask
    local remainder = data << 10
    for bit_index = 14, 10, -1 do
        if ((remainder >> bit_index) & 1) == 1 then
            remainder = remainder ~ (0x537 << (bit_index - 10))
        end
    end
    return ((data << 10) | remainder) ~ 0x5412
end

local function qr_is_masked(mask, x, y)
    if mask == 0 then
        return (x + y) % 2 == 0
    elseif mask == 1 then
        return y % 2 == 0
    elseif mask == 2 then
        return x % 3 == 0
    elseif mask == 3 then
        return (x + y) % 3 == 0
    elseif mask == 4 then
        return (math.floor(y / 2) + math.floor(x / 3)) % 2 == 0
    elseif mask == 5 then
        return (x * y) % 2 + (x * y) % 3 == 0
    elseif mask == 6 then
        return ((x * y) % 2 + (x * y) % 3) % 2 == 0
    end
    return ((x + y) % 2 + (x * y) % 3) % 2 == 0
end

local function qr_build_matrix(codewords, mask)
    local modules = {}
    local fixed = {}
    for y = 1, QR_MODULES do
        modules[y] = {}
        fixed[y] = {}
        for x = 1, QR_MODULES do
            modules[y][x] = false
            fixed[y][x] = false
        end
    end

    local function set_fixed(x, y, dark)
        local column = x + 1
        local row = y + 1
        if column >= 1 and column <= QR_MODULES
            and row >= 1 and row <= QR_MODULES then
            modules[row][column] = dark == true
            fixed[row][column] = true
        end
    end

    for index = 0, QR_MODULES - 1 do
        set_fixed(6, index, index % 2 == 0)
        set_fixed(index, 6, index % 2 == 0)
    end

    local function draw_finder(center_x, center_y)
        for offset_y = -4, 4 do
            for offset_x = -4, 4 do
                local distance = math.max(math.abs(offset_x), math.abs(offset_y))
                set_fixed(
                    center_x + offset_x,
                    center_y + offset_y,
                    distance ~= 2 and distance ~= 4
                )
            end
        end
    end

    draw_finder(3, 3)
    draw_finder(QR_MODULES - 4, 3)
    draw_finder(3, QR_MODULES - 4)

    for offset_y = -2, 2 do
        for offset_x = -2, 2 do
            local distance = math.max(math.abs(offset_x), math.abs(offset_y))
            set_fixed(34 + offset_x, 34 + offset_y, distance ~= 1)
        end
    end

    local format_bits = qr_format_bits(mask)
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
        set_fixed(QR_MODULES - 1 - index, 8, format_bit(index))
    end
    for index = 8, 14 do
        set_fixed(8, QR_MODULES - 15 + index, format_bit(index))
    end
    set_fixed(8, 4 * QR_VERSION + 9, true)

    local total_bits = #codewords * 8
    local bit_index = 0
    local right = QR_MODULES - 1
    while right >= 1 do
        if right == 6 then
            right = 5
        end
        local upward = ((right + 1) & 2) == 0
        for vertical = 0, QR_MODULES - 1 do
            local y = upward and (QR_MODULES - 1 - vertical) or vertical
            for offset = 0, 1 do
                local x = right - offset
                if not fixed[y + 1][x + 1] then
                    local dark = false
                    if bit_index < total_bits then
                        local byte = codewords[math.floor(bit_index / 8) + 1]
                        dark = ((byte >> (7 - (bit_index % 8))) & 1) == 1
                    end
                    if qr_is_masked(mask, x, y) then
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

local function qr_penalty(modules)
    local score = 0
    local size = QR_MODULES

    local function is_finder_row(row, start_column)
        local a1 = modules[row][start_column]
        local a2 = modules[row][start_column + 1]
        local a3 = modules[row][start_column + 2]
        local a4 = modules[row][start_column + 3]
        local a5 = modules[row][start_column + 4]
        local a6 = modules[row][start_column + 5]
        local a7 = modules[row][start_column + 6]
        local a8 = modules[row][start_column + 7]
        local a9 = modules[row][start_column + 8]
        local a10 = modules[row][start_column + 9]
        local a11 = modules[row][start_column + 10]
        local first = not a1 and not a2 and not a3 and not a4
            and a5 and not a6 and a7 and a8 and a9 and not a10 and a11
        local second = a1 and not a2 and a3 and a4 and a5
            and not a6 and a7 and not a8 and not a9 and not a10 and not a11
        return first or second
    end

    local function is_finder_column(column, start_row)
        local a1 = modules[start_row][column]
        local a2 = modules[start_row + 1][column]
        local a3 = modules[start_row + 2][column]
        local a4 = modules[start_row + 3][column]
        local a5 = modules[start_row + 4][column]
        local a6 = modules[start_row + 5][column]
        local a7 = modules[start_row + 6][column]
        local a8 = modules[start_row + 7][column]
        local a9 = modules[start_row + 8][column]
        local a10 = modules[start_row + 9][column]
        local a11 = modules[start_row + 10][column]
        local first = not a1 and not a2 and not a3 and not a4
            and a5 and not a6 and a7 and a8 and a9 and not a10 and a11
        local second = a1 and not a2 and a3 and a4 and a5
            and not a6 and a7 and not a8 and not a9 and not a10 and not a11
        return first or second
    end

    for y = 1, size do
        local previous = modules[y][1]
        local run = 1
        for x = 2, size do
            local value = modules[y][x]
            if value == previous then
                run = run + 1
            else
                if run >= 5 then
                    score = score + 3 + run - 5
                end
                previous = value
                run = 1
            end
        end
        if run >= 5 then
            score = score + 3 + run - 5
        end
        for x = 1, size - 10 do
            if is_finder_row(y, x) then
                score = score + 40
            end
        end
    end

    for x = 1, size do
        local previous = modules[1][x]
        local run = 1
        for y = 2, size do
            local value = modules[y][x]
            if value == previous then
                run = run + 1
            else
                if run >= 5 then
                    score = score + 3 + run - 5
                end
                previous = value
                run = 1
            end
        end
        if run >= 5 then
            score = score + 3 + run - 5
        end
        for y = 1, size - 10 do
            if is_finder_column(x, y) then
                score = score + 40
            end
        end
    end

    for y = 1, size - 1 do
        for x = 1, size - 1 do
            local value = modules[y][x]
            if modules[y][x + 1] == value
                and modules[y + 1][x] == value
                and modules[y + 1][x + 1] == value then
                score = score + 3
            end
        end
    end

    local dark_count = 0
    for y = 1, size do
        for x = 1, size do
            if modules[y][x] then
                dark_count = dark_count + 1
            end
        end
    end
    local total = size * size
    local deviation = math.abs(dark_count * 20 - total * 10) // total
    score = score + deviation * 10
    return score
end

local function qr_encode(payload)
    if type(payload) ~= "string" or #payload > QR_MAX_URL then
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

    local capacity = QR_DATA_CODEWORDS * 8
    if #bits > capacity then
        return nil
    end
    for _ = 1, math.min(4, capacity - #bits) do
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
    while #data < QR_DATA_CODEWORDS do
        data[#data + 1] = pad
        pad = pad == 0xEC and 0x11 or 0xEC
    end

    local blocks = {}
    for block_index = 1, QR_BLOCK_COUNT do
        local block_data = {}
        local start_index = (block_index - 1) * QR_DATA_PER_BLOCK
        for index = 1, QR_DATA_PER_BLOCK do
            block_data[index] = data[start_index + index]
        end
        blocks[block_index] = {
            data = block_data,
            ec = rs_remainder(block_data, QR_EC_PER_BLOCK),
        }
    end

    local codewords = {}
    for index = 1, QR_DATA_PER_BLOCK do
        for block_index = 1, QR_BLOCK_COUNT do
            codewords[#codewords + 1] = blocks[block_index].data[index]
        end
    end
    for index = 1, QR_EC_PER_BLOCK do
        for block_index = 1, QR_BLOCK_COUNT do
            codewords[#codewords + 1] = blocks[block_index].ec[index]
        end
    end

    local best_matrix = nil
    local best_score = nil
    for mask = 0, 7 do
        local matrix = qr_build_matrix(codewords, mask)
        local score = qr_penalty(matrix)
        if not best_score or score < best_score then
            best_matrix = matrix
            best_score = score
        end
    end
    return best_matrix
end

local function rebuild_qr()
    local url = build_page_url()
    if not url then
        qr_matrix = nil
        return false
    end
    qr_matrix = qr_encode(url)
    return qr_matrix ~= nil
end

local function load_config()
    local read_ok, raw = pcall(fs.read, SAVE_FILE)
    if not read_ok or type(raw) ~= "string" or raw == "" then
        return
    end
    local decode_ok, decoded = pcall(json.decode, raw)
    if not decode_ok or type(decoded) ~= "table" or decoded.version ~= 1 then
        return
    end
    local phone = normalize_phone(decoded.phone)
    if phone then
        config.phone = phone
    end
    local label = normalize_label(decoded.label)
    if label ~= nil then
        config.label = label
    end
end

local function persist_config()
    local encode_ok, raw = pcall(json.encode, {
        version = 1,
        phone = config.phone,
        label = config.label,
    })
    if not encode_ok or type(raw) ~= "string" then
        return false
    end
    local write_ok, result, err = pcall(fs.write, SAVE_FILE, raw)
    if not write_ok or result == false or (result == nil and err ~= nil) then
        return false
    end
    save_dirty = false
    save_dirty_at = nil
    save_dirty_count = 0
    return true
end

local function mark_dirty()
    if not save_dirty then
        save_dirty = true
        save_dirty_at = sys.millis and sys.millis() or 0
    end
    save_dirty_count = save_dirty_count + 1
end

local function commit_config(show_error)
    mark_dirty()
    if persist_config() then
        return true
    end
    if show_error then
        toast("保存失败，稍后会重试")
    end
    return false
end

local function cfill(x, y, width, height, color)
    gfx.fill(round(x), round(y), round(width), round(height), color)
end

local function crrect(x, y, width, height, radius, color)
    gfx.rrect(round(x), round(y), round(width), round(height), round(radius), color)
end

local function cring(x, y, width, height, radius, stroke, color)
    gfx.ring(
        round(x),
        round(y),
        round(width),
        round(height),
        round(radius),
        round(stroke),
        color
    )
end

local function ctext(x, y, value, size, bold, color, align, max_width)
    gfx.text(
        round(x),
        round(y),
        value,
        round(size),
        bold == true,
        color,
        round(align or 0),
        max_width and round(max_width) or nil
    )
end

local function add_hit(x, y, width, height, callback)
    if callback then
        hits[#hits + 1] = {
            x = round(x),
            y = round(y),
            w = round(width),
            h = round(height),
            fn = callback,
        }
    end
end

local function draw_qr_modules(x, y, module_size, quiet_modules, matrix)
    local origin_x = x + quiet_modules * module_size
    local origin_y = y + quiet_modules * module_size
    for row = 1, QR_MODULES do
        local column = 1
        while column <= QR_MODULES do
            if matrix[row][column] then
                local run = 1
                while column + run <= QR_MODULES and matrix[row][column + run] do
                    run = run + 1
                end
                cfill(
                    origin_x + (column - 1) * module_size,
                    origin_y + (row - 1) * module_size,
                    run * module_size,
                    module_size,
                    G.INK
                )
                column = column + run
            else
                column = column + 1
            end
        end
    end
end

local function display_label()
    if config.label ~= "" then
        return config.label
    end
    return "临时停靠车辆"
end

local function fit_size(value, max_width, start_size, minimum_size)
    local size = start_size
    while size > minimum_size and gfx.text_w(value, size, true) > max_width do
        size = size - 2
    end
    return size
end

local function stop_controls_timer()
    if controls_timer_running and sys.set_timer then
        pcall(sys.set_timer, 0)
    end
    controls_timer_running = false
end

local function hide_controls()
    controls_open = false
    stop_controls_timer()
end

local function show_controls(duration)
    controls_open = true
    local now = sys.millis and sys.millis() or 0
    controls_expire_at = now + (duration or CONTROLS_IDLE_MS)
    controls_timer_running = false
    if sys.set_timer then
        local called, result = pcall(sys.set_timer, 1000)
        controls_timer_running = called and result ~= false
    end
end

local function request_wallpaper()
    if pending_lock then
        return
    end
    if not qr_matrix then
        toast("请先完成停车码设置")
        return
    end
    if not lock or not lock.capture then
        toast("此固件不支持设置壁纸")
        return
    end
    hide_controls()
    pending_lock = true
    present("page")
end

local update_keys

local function open_edit()
    hide_controls()
    screen = "edit"
    update_keys()
    present("page")
end

local function exit_app()
    sys.exit()
end

local function clear_ghosting()
    hide_controls()
    if sys.tick then
        pcall(sys.tick)
    end
    present("full")
    toast("已清除残影")
end

local function draw_edit_icon(x, y, color)
    gfx.line(x + 5, y + 22, x + 21, y + 6, 2, color)
    gfx.line(x + 9, y + 23, x + 24, y + 8, 2, color)
    gfx.line(x + 5, y + 22, x + 9, y + 23, 2, color)
    gfx.line(x + 21, y + 6, x + 24, y + 8, 2, color)
    gfx.line(x + 4, y + 26, x + 16, y + 26, 2, color)
end

local function draw_control_icon(name, x, y, color)
    if name == "edit" then
        draw_edit_icon(x, y, color)
    else
        gfx.icon(name, x, y, 28, 2, color)
    end
end

local function draw_control_tray(width, height)
    local landscape = width > height
    local x
    local y
    local tray_width
    local tray_height
    local radius
    if landscape then
        x = ((width < 1200) and 310 or 330) + 40
        tray_height = 98
        tray_width = width - x - 40
        y = height - 38 - tray_height
        radius = 26
    else
        x = 36
        tray_height = 108
        tray_width = width - 72
        y = height - 40 - tray_height
        radius = 28
    end

    crrect(x + 8, y + 8, tray_width, tray_height, radius, G.INK)
    crrect(x, y, tray_width, tray_height, radius, G.PAPER)
    cring(x, y, tray_width, tray_height, radius, 3, G.INK)

    local padding = 7
    local item_y = y + padding
    local item_height = tray_height - padding * 2
    local item_width = math.floor((tray_width - padding * 2) / 4)
    local actions = {
        {icon = "back", label = "退出", fn = exit_app},
        {icon = "edit", label = "修改信息", fn = open_edit},
        {icon = "lock", label = "设为壁纸", fn = request_wallpaper, primary = true},
        {icon = "refresh", label = "清除残影", fn = clear_ghosting},
    }

    for index, action in ipairs(actions) do
        local item_x = x + padding + (index - 1) * item_width
        local current_width = index == #actions
            and (x + tray_width - padding - item_x)
            or item_width
        local color = action.primary and G.PAPER or G.INK
        if action.primary then
            crrect(item_x + 2, item_y, current_width - 4, item_height, 20, G.INK)
        end
        local label_size = 19
        local label_width = gfx.text_w(action.label, label_size, true)
        local content_x = item_x + (current_width - (28 + 10 + label_width)) * 0.5
        draw_control_icon(
            action.icon,
            round(content_x),
            round(item_y + (item_height - 28) * 0.5),
            color
        )
        ctext(
            content_x + 38,
            item_y + (item_height - label_size * 1.15) * 0.5,
            action.label,
            label_size,
            true,
            color,
            0,
            label_width + 18
        )
        add_hit(item_x, item_y - 5, current_width, item_height + 10, action.fn)
    end
end

update_keys = function()
    local width, height = gfx.size()
    local landscape = width > height
    local left_label
    local right_label
    if screen == "card" then
        left_label = controls_open and "收起" or "退出"
        right_label = controls_open and "壁纸" or "控制"
    else
        left_label = has_valid_phone() and "返回" or "退出"
        right_label = has_valid_phone() and "生成" or "填号码"
    end
    if landscape then
        sys.keys(right_label, left_label)
    else
        sys.keys(left_label, right_label)
    end
end

local function is_physical_left(key)
    local width, height = gfx.size()
    if width > height then
        return key == 2
    end
    return key == 0
end

local function is_physical_right(key)
    local width, height = gfx.size()
    if width > height then
        return key == 0
    end
    return key == 2
end

local function finish_edit()
    if not has_valid_phone() then
        toast("请先填写联系电话")
        return
    end
    if save_dirty and not persist_config() then
        toast("保存失败，退出前会再次尝试")
    end
    if not qr_matrix then
        rebuild_qr()
    end
    if not qr_matrix then
        toast("无法生成二维码，请缩短称呼")
        return
    end
    screen = "card"
    show_controls(FIRST_HINT_MS)
    update_keys()
    present("full")
end

local function cancel_edit()
    if has_valid_phone() then
        screen = "card"
        show_controls(FIRST_HINT_MS)
        update_keys()
        present("page")
    else
        exit_app()
    end
end

local function edit_phone()
    if not ui or not ui.input then
        toast("系统输入框不可用")
        return
    end
    input_field = "phone"
    local ok = pcall(ui.input, {
        title = "联系电话",
        value = config.phone,
        placeholder = "例如 13800000001",
        max_len = 24,
    })
    if not ok then
        input_field = nil
        toast("无法打开输入框")
    end
end

local function edit_label()
    if not ui or not ui.input then
        toast("系统输入框不可用")
        return
    end
    input_field = "label"
    local ok = pcall(ui.input, {
        title = "车牌或称呼（选填）",
        value = config.label,
        placeholder = "例如：张先生 / 沪A12345",
        max_len = 24,
    })
    if not ok then
        input_field = nil
        toast("无法打开输入框")
    end
end

local function draw_qr_frame(x, y)
    cfill(x, y, 500, 500, G.INK)
    cfill(x + 4, y + 4, 492, 492, G.PAPER)
    draw_qr_modules(x + 5, y + 5, 10, 4, qr_matrix)
end

local function draw_portrait_poster(width, height)
    local compact = height < 1200
    local band_height = compact and 166 or 176
    local logo_size = compact and 84 or 90
    local logo_y = math.floor((band_height - logo_size) * 0.5)

    cfill(0, 0, width, band_height, G.INK)
    cring(40, logo_y, logo_size, logo_size, 0, 3, G.PAPER)
    ctext(
        40 + logo_size * 0.5,
        logo_y + (logo_size - 54 * 1.15) * 0.5,
        "P",
        54,
        true,
        G.PAPER,
        1,
        logo_size - 8
    )
    ctext(152, logo_y + 2, "TEMPORARY PARKING · 01", 12, true, G.RULE, 0, width - 270)
    ctext(152, logo_y + 20, "临时停靠", 54, true, G.PAPER, 0, width - 270)
    ctext(width - 40, 38, "SCAN", 12, true, G.RULE, 2, 90)
    ctext(width - 40, 53, "& CALL", 12, true, G.RULE, 2, 90)

    local hero_top = band_height + (compact and 24 or 28)
    ctext(40, hero_top, "PLEASE SCAN TO CONTACT", 13, true, G.MUTED, 0, width - 80)
    ctext(40, hero_top + 26, "扫码联系", 64, true, G.INK, 0, width - 80)
    ctext(40, hero_top + 100, "我马上来挪车。", 64, true, G.INK, 0, width - 80)
    ctext(
        40,
        hero_top + 180,
        "抱歉给你添麻烦了，请扫码后直接拨打电话。",
        22,
        false,
        G.MUTED,
        0,
        width - 80
    )

    draw_qr_frame(92, height - 772)

    local ticket_y = height - 244
    cfill(0, ticket_y, width, 142, G.SURFACE)
    cfill(0, ticket_y, width, 3, G.INK)
    cfill(0, ticket_y + 139, width, 3, G.INK)
    ctext(40, ticket_y + 18, "车主 / OWNER", 13, true, G.MUTED, 0, 280)
    ctext(40, ticket_y + 44, display_label(), 34, true, G.INK, 0, 300)
    ctext(width - 40, ticket_y + 18, "联系电话 / PHONE", 13, true, G.MUTED, 2, 280)
    local masked_phone = mask_phone(config.phone)
    local phone_size = fit_size(masked_phone, 300, 29, 20)
    ctext(width - 40, ticket_y + 44, masked_phone, phone_size, true, G.INK, 2, 300)

    ctext(
        40,
        height - 70,
        "看到来电后，我会尽快赶来，谢谢理解。",
        22,
        true,
        G.INK,
        0,
        width - 190
    )
    ctext(width - 40, height - 43, "LUMI / PARKING 01", 11, true, G.MUTED, 2, 150)
end

local function draw_landscape_poster(width, height)
    local aside_width = (width < 1200) and 310 or 330

    cfill(0, 0, aside_width, height, G.INK)
    cring(34, 34, 76, 76, 0, 3, G.PAPER)
    ctext(72, 44, "P", 46, true, G.PAPER, 1, 68)
    ctext(128, 39, "TEMPORARY PARKING", 11, true, G.RULE, 0, aside_width - 146)
    ctext(128, 58, "临时停靠", 27, true, G.PAPER, 0, aside_width - 146)

    ctext(34, 164, "扫码", 76, true, G.PAPER, 0, aside_width - 68)
    ctext(34, 242, "联系", 76, true, G.PAPER, 0, aside_width - 68)
    ctext(34, 320, "挪车", 76, true, G.PAPER, 0, aside_width - 68)

    ctext(34, height - 106, "抱歉添麻烦了", 17, false, G.RULE, 0, aside_width - 68)
    ctext(34, height - 82, "我会尽快赶来。", 17, false, G.RULE, 0, aside_width - 68)
    ctext(aside_width - 34, height - 50, "LUMI / 01", 10, true, G.MUTED, 2, 110)

    local qr_x = aside_width + 44
    draw_qr_frame(qr_x, 84)

    local info_x = aside_width + 590
    local info_width = width - info_x - 38
    ctext(info_x, 78, "OWNER / 车主登记", 12, true, G.MUTED, 0, info_width)
    local owner_size = fit_size(display_label(), info_width, 44, 30)
    ctext(info_x, 100, display_label(), owner_size, true, G.INK, 0, info_width)
    cfill(info_x, 166, 64, 4, G.INK)
    ctext(info_x, 188, "联系电话", 13, true, G.MUTED, 0, info_width)
    local masked_phone = mask_phone(config.phone)
    local phone_size = fit_size(masked_phone, info_width, 26, 18)
    ctext(info_x, 208, masked_phone, phone_size, true, G.INK, 0, info_width)
    ctext(info_x, 284, "看到来电后", 31, true, G.INK, 0, info_width)
    ctext(info_x, 322, "我会尽快赶来。", 31, true, G.INK, 0, info_width)
    ctext(info_x, 386, "请扫码打开联系页，", 18, false, G.MUTED, 0, info_width)
    ctext(info_x, 412, "点击按钮即可拨号。", 18, false, G.MUTED, 0, info_width)

    local rule_y = height - 62
    cfill(qr_x, rule_y, width - qr_x - 38, 3, G.INK)
    ctext(qr_x, height - 45, "SCAN · CALL · MOVE", 11, true, G.MUTED, 0, 300)
    ctext(width - 38, height - 45, "PARKING CONTACT 01", 11, true, G.MUTED, 2, 280)
end

local function draw_card(width, height, wallpaper)
    gfx.clear(G.PAPER)
    if not qr_matrix then
        ctext(width * 0.5, height * 0.5 - 40, "停车码尚未生成", 34, true, G.INK, 1)
        return
    end

    if width > height then
        draw_landscape_poster(width, height)
    else
        draw_portrait_poster(width, height)
    end
    if controls_open and not wallpaper then
        draw_control_tray(width, height)
    end
end

local function draw_primary_action(x, y, width, height, label, callback)
    cfill(x, y, width, height, G.INK)
    ctext(x + 30, y + (height - 28 * 1.15) * 0.5, label, 28, true, G.PAPER, 0, width - 140)
    local arrow_x = x + width - 70
    local arrow_y = y + math.floor(height * 0.5)
    gfx.line(arrow_x - 36, arrow_y, arrow_x, arrow_y, 3, G.PAPER)
    gfx.line(arrow_x - 13, arrow_y - 12, arrow_x, arrow_y, 3, G.PAPER)
    gfx.line(arrow_x - 13, arrow_y + 12, arrow_x, arrow_y, 3, G.PAPER)
    add_hit(x, y, width, height, callback)
end

local function draw_setup_info_portrait(x, y, width)
    cfill(x, y, width, 3, G.INK)
    cfill(x, y + 3, width, 188, G.SURFACE)
    cfill(x, y + 191, width, 3, G.INK)
    ctext(x + 26, y + 22, "扫码后会发生什么", 23, true, G.INK, 0, width - 52)
    ctext(x + 26, y + 66, "01  打开停车联系页", 18, false, G.INK, 0, width - 52)
    ctext(x + 26, y + 100, "02  点击页面上的拨号按钮", 18, false, G.INK, 0, width - 52)
    ctext(x + 26, y + 134, "03  显示你的称呼与完整号码", 18, false, G.INK, 0, width - 52)
end

local function draw_edit(width, height)
    gfx.clear(G.PAPER)
    local phone_value = config.phone ~= "" and config.phone or "点击填写联系电话"
    local phone_color = config.phone ~= "" and G.INK or G.MUTED
    local phone_size = config.phone ~= "" and 52 or 36
    local label_value = config.label ~= "" and config.label or "点击填写车牌或称呼"
    local label_color = config.label ~= "" and G.INK or G.MUTED
    local label_size = config.label ~= "" and 50 or 32
    local primary_label = has_valid_phone() and "生成停车牌" or "填写联系电话"
    local primary_action = has_valid_phone() and finish_edit or edit_phone

    if width > height then
        local aside_width = (width < 1200) and 300 or 320
        cfill(0, 0, aside_width, height, G.INK)
        cring(34, 28, 52, 52, 0, 2, G.PAPER)
        gfx.icon("back", 46, 40, 28, 2, G.PAPER)
        add_hit(34, 28, 52, 52, cancel_edit)
        ctext(104, 28, "SETUP / PARKING CARD", 11, true, G.RULE, 0, aside_width - 120)
        ctext(104, 50, "设置停车牌", 34, true, G.PAPER, 0, aside_width - 120)
        ctext(34, 150, "扫码后会发生什么", 22, true, G.PAPER, 0, aside_width - 68)
        ctext(34, 196, "01  打开停车联系页", 17, false, G.SURFACE, 0, aside_width - 68)
        ctext(34, 230, "02  点击拨号按钮", 17, false, G.SURFACE, 0, aside_width - 68)
        ctext(34, 264, "03  显示称呼与完整号码", 17, false, G.SURFACE, 0, aside_width - 68)
        cfill(34, height - 108, aside_width - 68, 2, G.LINE)
        ctext(34, height - 88, "号码只保存在本机", 16, false, G.RULE, 0, aside_width - 68)
        ctext(34, height - 62, "二维码保存的是网页地址", 16, false, G.RULE, 0, aside_width - 68)

        local content_x = aside_width + 48
        local content_width = width - content_x - 48
        ctext(content_x, 48, "01", 16, true, G.INK, 0, 30)
        ctext(content_x + 38, 48, "联系电话", 14, true, G.MUTED, 0, 300)
        ctext(content_x, 74, phone_value, 50, true, phone_color, 0, content_width)
        cfill(content_x, 148, content_width, 3, G.INK)
        ctext(content_x, 162, "支持 7–15 位号码，可带国际区号。", 17, false, G.MUTED, 0, content_width)
        add_hit(content_x, 66, content_width, 86, edit_phone)

        ctext(content_x, 224, "02", 16, true, G.INK, 0, 30)
        ctext(content_x + 38, 224, "车牌 / 称呼（选填）", 14, true, G.MUTED, 0, 360)
        ctext(content_x, 250, label_value, 48, true, label_color, 0, content_width)
        cfill(content_x, 324, content_width, 3, G.INK)
        ctext(content_x, 338, "最多 8 个字符，会显示在扫码后的页面里。", 17, false, G.MUTED, 0, content_width)
        add_hit(content_x, 242, content_width, 86, edit_label)

        draw_primary_action(
            content_x,
            height - 38 - 84,
            content_width,
            84,
            primary_label,
            primary_action
        )
    else
        cfill(0, 0, width, 196, G.INK)
        cring(40, 64, 56, 56, 0, 2, G.PAPER)
        gfx.icon("back", 54, 78, 28, 2, G.PAPER)
        add_hit(40, 64, 56, 56, cancel_edit)
        ctext(116, 44, "SETUP / PARKING CARD", 12, true, G.SURFACE, 0, width - 160)
        ctext(116, 64, "设置停车牌", 46, true, G.PAPER, 0, width - 160)

        ctext(40, 226, "01", 16, true, G.INK, 0, 30)
        ctext(78, 226, "联系电话", 14, true, G.MUTED, 0, 300)
        ctext(40, 252, phone_value, phone_size, true, phone_color, 0, width - 80)
        cfill(40, 322, width - 80, 3, G.INK)
        ctext(40, 334, "支持 7–15 位号码，可带国际区号。", 17, false, G.MUTED, 0, width - 80)
        add_hit(40, 244, width - 80, 88, edit_phone)

        ctext(40, 399, "02", 16, true, G.INK, 0, 30)
        ctext(78, 399, "车牌 / 称呼（选填）", 14, true, G.MUTED, 0, 360)
        ctext(40, 425, label_value, label_size, true, label_color, 0, width - 80)
        cfill(40, 495, width - 80, 3, G.INK)
        ctext(40, 507, "最多 8 个字符，会显示在扫码后的页面里。", 17, false, G.MUTED, 0, width - 80)
        add_hit(40, 417, width - 80, 88, edit_label)

        draw_setup_info_portrait(40, 568, width - 80)

        local cancel_y = height - 54 - 24
        local primary_y = cancel_y - 22 - 94
        draw_primary_action(40, primary_y, width - 80, 94, primary_label, primary_action)
        ctext(width * 0.5, cancel_y, "取消", 19, true, G.MUTED, 1, 160)
        add_hit(width * 0.5 - 80, cancel_y - 10, 160, 50, cancel_edit)
    end
end

function on_init()
    if sys.keys_visible then
        local ok, current = pcall(sys.keys_visible)
        if ok and type(current) == "boolean" then
            keys_were_visible = current
        else
            keys_were_visible = true
        end
        pcall(sys.keys_visible, false)
    end
    load_config()
    rebuild_qr()
    if sys.keep_awake then
        pcall(sys.keep_awake, true)
    end
    if sys.doze then
        pcall(sys.doze, false)
    end
    if has_valid_phone() and qr_matrix then
        screen = "card"
        show_controls(FIRST_HINT_MS)
    else
        screen = "edit"
        controls_open = false
    end
    update_keys()
end

function on_exit()
    hide_controls()
    if save_dirty then
        persist_config()
    end
    if sys.keys then
        pcall(sys.keys, nil, nil)
    end
    if sys.keys_visible then
        pcall(sys.keys_visible, keys_were_visible)
    end
    if sys.doze then
        pcall(sys.doze, false)
    end
    if sys.keep_awake then
        pcall(sys.keep_awake, false)
    end
end

local function render_current()
    local width, height = gfx.size()
    hits = {}
    update_keys()

    if pending_lock then
        pending_lock = false
        local keys_on = sys.keys_visible and sys.keys_visible()
        local landscape = width > height
        local frame_width = (landscape and keys_on) and (width + 34) or width
        local frame_height = ((not landscape) and keys_on) and (height + 34) or height
        draw_card(frame_width, frame_height, true)
        if lock and lock.capture then
            local called, captured, err = pcall(lock.capture, {
                activate = true,
                clear_overlay = true,
            })
            if called and captured and captured ~= false then
                toast("已设为锁屏壁纸")
            elseif called and err == "no_sd" then
                toast("请插入存储卡")
            else
                toast("设置失败")
            end
        else
            toast("此固件不支持设置壁纸")
        end
        hits = {}
    end

    if screen == "card" then
        draw_card(width, height, false)
    else
        draw_edit(width, height)
    end
end

present = function(mode)
    render_current()
    gfx.flush(mode or "page")
end

function on_wake()
    if sys.keep_awake then
        pcall(sys.keep_awake, true)
    end
    if sys.doze then
        pcall(sys.doze, false)
    end
    if screen == "card" then
        show_controls(FIRST_HINT_MS)
    end
    present("page")
end

function on_draw()
    render_current()
end

function on_touch(event, x, y)
    if event ~= "up" then
        return
    end
    if screen == "card" then
        if controls_open then
            for index = #hits, 1, -1 do
                local hit = hits[index]
                if x >= hit.x and x <= hit.x + hit.w
                    and y >= hit.y and y <= hit.y + hit.h then
                    if sys.tick then
                        pcall(sys.tick)
                    end
                    hit.fn()
                    return
                end
            end
            hide_controls()
            present("page")
        else
            show_controls(CONTROLS_IDLE_MS)
            present("page")
        end
        return
    end
    for index = #hits, 1, -1 do
        local hit = hits[index]
        if x >= hit.x and x <= hit.x + hit.w
            and y >= hit.y and y <= hit.y + hit.h then
            if sys.tick then
                pcall(sys.tick)
            end
            hit.fn()
            return
        end
    end
end

function on_key(key)
    if screen == "card" then
        if is_physical_left(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            if controls_open then
                hide_controls()
                present("page")
            else
                exit_app()
            end
        elseif is_physical_right(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            if controls_open then
                request_wallpaper()
            else
                show_controls(CONTROLS_IDLE_MS)
                present("page")
            end
        end
    else
        if is_physical_left(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            cancel_edit()
        elseif is_physical_right(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            if has_valid_phone() then
                finish_edit()
            else
                edit_phone()
            end
        end
    end
end

function on_timer()
    if screen ~= "card" or not controls_open then
        return
    end
    local now = sys.millis and sys.millis() or 0
    if now >= controls_expire_at then
        hide_controls()
        present("page")
    end
end

function on_input(ok, text)
    if not input_field then
        return
    end
    local field = input_field
    input_field = nil
    if not ok then
        return
    end
    if field == "phone" then
        local normalized = normalize_phone(text)
        if not normalized then
            toast("号码格式不正确（7–15 位数字）")
            present("page")
            return
        end
        config.phone = normalized
    else
        local normalized = normalize_label(text)
        if normalized == nil then
            toast("最多 8 个字符，且不超过 24 字节")
            present("page")
            return
        end
        config.label = normalized
    end
    rebuild_qr()
    commit_config(true)
    update_keys()
    present("page")
end
