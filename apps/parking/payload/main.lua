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
local SURNAMES = {
    "王", "李", "张", "刘", "陈", "杨", "黄", "赵", "吴", "周",
    "徐", "孙", "马", "朱", "胡", "郭", "何", "高", "林", "罗",
    "郑", "梁", "谢", "宋", "唐", "许", "韩", "冯", "邓", "曹",
    "彭", "曾", "肖", "田", "董", "袁", "潘", "于", "蒋", "蔡",
    "余", "杜",
}
local PINYIN_SURNAMES = {
    wang = "王", li = "李", zhang = "张", liu = "刘", chen = "陈",
    yang = "杨", huang = "黄", zhao = "赵", wu = "吴", zhou = "周",
    xu = "徐", sun = "孙", ma = "马", zhu = "朱", hu = "胡",
    guo = "郭", he = "何", gao = "高", lin = "林", luo = "罗",
    zheng = "郑", liang = "梁", xie = "谢", song = "宋", tang = "唐",
    han = "韩", feng = "冯", deng = "邓", cao = "曹", peng = "彭",
    zeng = "曾", xiao = "肖", tian = "田", dong = "董", yuan = "袁",
    pan = "潘", yu = "于", jiang = "蒋", cai = "蔡", du = "杜",
}
local PROVINCES = {
    "京", "津", "冀", "晋", "蒙", "辽", "吉", "黑", "沪", "苏", "浙",
    "皖", "闽", "赣", "鲁", "豫", "鄂", "湘", "粤", "桂", "琼", "渝",
    "川", "贵", "云", "藏", "陕", "甘", "青", "宁", "新",
}
local PROVINCE_INDEX = {}
for index, province in ipairs(PROVINCES) do
    PROVINCE_INDEX[province] = index
end

local config = {
    version = 2,
    phone = "",
    label = "",
    plate = "",
}
local screen = "edit"
local qr_matrix = nil
local pending_lock = false
local lock_capture_ready = false
local lock_timer_running = false
local input_field = nil
local picker_title = "先生"
local plate_province = "京"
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
local CAPTURE_DELAY_MS = 1200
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

local function normalize_plate_remainder(value)
    if type(value) ~= "string" then
        return nil
    end
    local text = trim(value):gsub("[%s%-]", ""):gsub("·", ""):gsub("•", ""):upper()
    if #text < 5 or #text > 7 or not text:match("^[A-Z][A-Z0-9]+$") then
        return nil
    end
    return text
end

local function split_plate(value)
    if type(value) ~= "string" then
        return nil, nil
    end
    local text = trim(value)
    if #text < 4 or PROVINCE_INDEX[text:sub(1, 3)] == nil then
        return nil, nil
    end
    local remainder = normalize_plate_remainder(text:sub(4))
    if not remainder then
        return nil, nil
    end
    return text:sub(1, 3), remainder
end

local function normalize_plate(value)
    if type(value) ~= "string" then
        return nil
    end
    if trim(value) == "" then
        return ""
    end
    local province, remainder = split_plate(value)
    if not province then
        return nil
    end
    return province .. remainder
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
    local plus = phone:sub(1, 1) == "+"
    local digits = plus and phone:sub(2) or phone
    local flags = plus and 1 or 0
    if config.label ~= "" then
        flags = flags | 2
    end
    if config.plate ~= "" then
        flags = flags | 4
    end

    local parts = {string.char(flags)}
    for byte_index = 1, 8 do
        local first = digits:byte(byte_index * 2 - 1)
        local second = digits:byte(byte_index * 2)
        local high = first and (first - 48) or 15
        local low = second and (second - 48) or 15
        parts[#parts + 1] = string.char((high << 4) | low)
    end
    if config.label ~= "" then
        local label = normalize_label(config.label)
        if not label or label == "" then
            return nil
        end
        parts[#parts + 1] = string.char(#label)
        parts[#parts + 1] = label
    end
    if config.plate ~= "" then
        local province, remainder = split_plate(config.plate)
        if not province then
            return nil
        end
        parts[#parts + 1] = string.char(PROVINCE_INDEX[province] - 1)
        parts[#parts + 1] = string.char(#remainder)
        parts[#parts + 1] = remainder
    end
    local url = PAGE_BASE .. "?d=" .. base64url_encode(table.concat(parts))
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
    if not decode_ok or type(decoded) ~= "table"
        or (decoded.version ~= 1 and decoded.version ~= 2) then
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
    if decoded.version == 2 then
        local plate = normalize_plate(decoded.plate)
        if plate ~= nil then
            config.plate = plate
        end
    end
end

local function persist_config()
    local encode_ok, raw = pcall(json.encode, {
        version = 2,
        phone = config.phone,
        label = config.label,
        plate = config.plate,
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
    return "未填写"
end

local function display_plate()
    local province, remainder = split_plate(config.plate)
    if not province then
        return "未填写"
    end
    return province .. remainder:sub(1, 1) .. "·" .. remainder:sub(2)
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

local function stop_lock_timer()
    if lock_timer_running and sys.set_timer then
        pcall(sys.set_timer, 0)
    end
    lock_timer_running = false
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
    if pending_lock or lock_capture_ready then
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
    lock_capture_ready = false
    present("full")
    lock_timer_running = false
    if sys.set_timer then
        local called, result = pcall(sys.set_timer, CAPTURE_DELAY_MS)
        lock_timer_running = called and result ~= false
    end
    if not lock_timer_running then
        pending_lock = false
        lock_capture_ready = true
        present("page")
    end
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
    elseif screen == "label" then
        left_label = "返回"
        right_label = "自定义"
    elseif screen == "plate" then
        left_label = "返回"
        right_label = "输入号码"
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

local function open_custom_label()
    if not ui or not ui.input then
        toast("系统输入框不可用")
        return
    end
    input_field = "label"
    local ok = pcall(ui.input, {
        title = "拼音姓氏 / 自定义称呼",
        value = config.label,
        placeholder = "例如 zhang / Tony / A12345",
        max_len = 24,
    })
    if not ok then
        input_field = nil
        toast("无法打开输入框")
    end
end

local function cancel_label_picker()
    screen = "edit"
    update_keys()
    present("page")
end

local function finish_label_choice(name)
    config.label = name ~= "" and (name .. picker_title) or ""
    rebuild_qr()
    commit_config(true)
    screen = "edit"
    update_keys()
    present("page")
end

local function edit_label()
    hide_controls()
    screen = "label"
    picker_title = config.label:sub(-6) == "女士" and "女士" or "先生"
    update_keys()
    present("page")
end

local function open_plate_input()
    if not ui or not ui.input then
        toast("系统输入框不可用")
        return
    end
    local _, existing_remainder = split_plate(config.plate)
    input_field = "plate"
    local ok = pcall(ui.input, {
        title = "车牌号码（" .. plate_province .. "）",
        value = existing_remainder or "",
        placeholder = "例如 A12345 / AD12345",
        max_len = 8,
    })
    if not ok then
        input_field = nil
        toast("无法打开输入框")
    end
end

local function choose_plate_province(province)
    plate_province = province
    present("page")
    open_plate_input()
end

local function cancel_plate_picker()
    screen = "edit"
    update_keys()
    present("page")
end

local function clear_plate_choice()
    config.plate = ""
    rebuild_qr()
    commit_config(true)
    screen = "edit"
    update_keys()
    present("page")
end

local function edit_plate()
    hide_controls()
    screen = "plate"
    local province = split_plate(config.plate)
    plate_province = province or "京"
    update_keys()
    present("page")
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
    ctext(40, ticket_y + 16, "车牌 / PLATE", 12, true, G.MUTED, 0, 190)
    local plate_text = display_plate()
    local plate_size = fit_size(plate_text, 190, 28, 18)
    ctext(40, ticket_y + 40, plate_text, plate_size, true, G.INK, 0, 190)
    ctext(246, ticket_y + 16, "称呼 / NAME", 12, true, G.MUTED, 0, 170)
    local label_text = display_label()
    local label_size = fit_size(label_text, 170, 28, 18)
    ctext(246, ticket_y + 40, label_text, label_size, true, G.INK, 0, 170)
    ctext(width - 40, ticket_y + 16, "联系电话 / PHONE", 12, true, G.MUTED, 2, 210)
    local masked_phone = mask_phone(config.phone)
    local phone_size = fit_size(masked_phone, 210, 24, 16)
    ctext(width - 40, ticket_y + 40, masked_phone, phone_size, true, G.INK, 2, 210)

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
    ctext(info_x, 78, "PLATE / 车牌", 12, true, G.MUTED, 0, info_width)
    local plate_text = display_plate()
    local plate_size = fit_size(plate_text, info_width, 36, 22)
    ctext(info_x, 100, plate_text, plate_size, true, G.INK, 0, info_width)
    cfill(info_x, 152, 64, 4, G.INK)
    ctext(info_x, 172, "称呼", 13, true, G.MUTED, 0, info_width)
    local owner_size = fit_size(display_label(), info_width, 28, 20)
    ctext(info_x, 192, display_label(), owner_size, true, G.INK, 0, info_width)
    ctext(info_x, 238, "联系电话", 13, true, G.MUTED, 0, info_width)
    local masked_phone = mask_phone(config.phone)
    local phone_size = fit_size(masked_phone, info_width, 24, 16)
    ctext(info_x, 258, masked_phone, phone_size, true, G.INK, 0, info_width)
    ctext(info_x, 306, "看到来电后", 28, true, G.INK, 0, info_width)
    ctext(info_x, 340, "我会尽快赶来。", 28, true, G.INK, 0, info_width)
    ctext(info_x, 394, "请扫码打开联系页，", 17, false, G.MUTED, 0, info_width)
    ctext(info_x, 418, "点击按钮即可拨号。", 17, false, G.MUTED, 0, info_width)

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
    cfill(x, y + 3, width, 144, G.SURFACE)
    cfill(x, y + 147, width, 3, G.INK)
    ctext(x + 26, y + 16, "扫码后会发生什么", 22, true, G.INK, 0, width - 52)
    ctext(x + 26, y + 50, "01  打开停车联系页", 17, false, G.INK, 0, width - 52)
    ctext(x + 26, y + 78, "02  点击页面上的拨号按钮", 17, false, G.INK, 0, width - 52)
    ctext(x + 26, y + 106, "03  显示你的车牌、称呼与完整号码", 17, false, G.INK, 0, width - 52)
end

local function draw_edit(width, height)
    gfx.clear(G.PAPER)
    local phone_value = config.phone ~= "" and config.phone or "点击填写联系电话"
    local phone_color = config.phone ~= "" and G.INK or G.MUTED
    local plate_value = config.plate ~= "" and config.plate or "点击选择省份并输入号码"
    local plate_color = config.plate ~= "" and G.INK or G.MUTED
    local label_value = config.label ~= "" and config.label or "点击选择中文称呼"
    local label_color = config.label ~= "" and G.INK or G.MUTED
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
        ctext(34, 264, "03  显示车牌、称呼与号码", 17, false, G.SURFACE, 0, aside_width - 68)
        cfill(34, height - 108, aside_width - 68, 2, G.LINE)
        ctext(34, height - 88, "号码只保存在本机", 16, false, G.RULE, 0, aside_width - 68)
        ctext(34, height - 62, "二维码保存的是网页地址", 16, false, G.RULE, 0, aside_width - 68)

        local content_x = aside_width + 48
        local content_width = width - content_x - 48
        ctext(content_x, 26, "01", 15, true, G.INK, 0, 30)
        ctext(content_x + 36, 26, "联系电话", 13, true, G.MUTED, 0, 300)
        ctext(content_x, 47, phone_value, config.phone ~= "" and 42 or 30, true, phone_color, 0, content_width)
        cfill(content_x, 103, content_width, 3, G.INK)
        ctext(content_x, 112, "支持 7–15 位号码，可带国际区号。", 15, false, G.MUTED, 0, content_width)
        add_hit(content_x, 40, content_width, 72, edit_phone)

        ctext(content_x, 153, "02", 15, true, G.INK, 0, 30)
        ctext(content_x + 36, 153, "车牌号（选填）", 13, true, G.MUTED, 0, 360)
        ctext(content_x, 174, plate_value, config.plate ~= "" and 38 or 27, true, plate_color, 0, content_width)
        cfill(content_x, 231, content_width, 3, G.INK)
        ctext(content_x, 240, "点选省份简称，再输入后面的字母与数字。", 15, false, G.MUTED, 0, content_width)
        add_hit(content_x, 166, content_width, 74, edit_plate)

        ctext(content_x, 279, "03", 15, true, G.INK, 0, 30)
        ctext(content_x + 36, 279, "称呼（选填）", 13, true, G.MUTED, 0, 360)
        ctext(content_x, 300, label_value, config.label ~= "" and 38 or 27, true, label_color, 0, content_width)
        cfill(content_x, 357, content_width, 3, G.INK)
        ctext(content_x, 366, "点选中文称呼；也可输入拼音、英文或数字。", 15, false, G.MUTED, 0, content_width)
        add_hit(content_x, 292, content_width, 74, edit_label)

        draw_primary_action(
            content_x,
            height - 32 - 76,
            content_width,
            76,
            primary_label,
            primary_action
        )
    else
        cfill(0, 0, width, 184, G.INK)
        cring(40, 58, 56, 56, 0, 2, G.PAPER)
        gfx.icon("back", 54, 72, 28, 2, G.PAPER)
        add_hit(40, 58, 56, 56, cancel_edit)
        ctext(116, 38, "SETUP / PARKING CARD", 12, true, G.SURFACE, 0, width - 160)
        ctext(116, 58, "设置停车牌", 44, true, G.PAPER, 0, width - 160)

        ctext(40, 204, "01", 15, true, G.INK, 0, 30)
        ctext(76, 204, "联系电话", 13, true, G.MUTED, 0, 300)
        ctext(40, 226, phone_value, config.phone ~= "" and 46 or 32, true, phone_color, 0, width - 80)
        cfill(40, 288, width - 80, 3, G.INK)
        ctext(40, 298, "支持 7–15 位号码，可带国际区号。", 16, false, G.MUTED, 0, width - 80)
        add_hit(40, 218, width - 80, 80, edit_phone)

        ctext(40, 344, "02", 15, true, G.INK, 0, 30)
        ctext(76, 344, "车牌号（选填）", 13, true, G.MUTED, 0, 360)
        ctext(40, 366, plate_value, config.plate ~= "" and 44 or 30, true, plate_color, 0, width - 80)
        cfill(40, 428, width - 80, 3, G.INK)
        ctext(40, 438, "点选省份简称，再输入后面的字母与数字。", 16, false, G.MUTED, 0, width - 80)
        add_hit(40, 358, width - 80, 80, edit_plate)

        ctext(40, 484, "03", 15, true, G.INK, 0, 30)
        ctext(76, 484, "称呼（选填）", 13, true, G.MUTED, 0, 360)
        ctext(40, 506, label_value, config.label ~= "" and 46 or 30, true, label_color, 0, width - 80)
        cfill(40, 568, width - 80, 3, G.INK)
        ctext(40, 578, "点选中文称呼；也可输入拼音、英文或数字。", 16, false, G.MUTED, 0, width - 80)
        add_hit(40, 498, width - 80, 80, edit_label)

        draw_setup_info_portrait(40, 616, width - 80)

        local cancel_y = height - 54 - 24
        local primary_y = cancel_y - 22 - 94
        draw_primary_action(40, primary_y, width - 80, 94, primary_label, primary_action)
        ctext(width * 0.5, cancel_y, "取消", 19, true, G.MUTED, 1, 160)
        add_hit(width * 0.5 - 80, cancel_y - 10, 160, 50, cancel_edit)
    end
end

local function draw_picker_button(x, y, width, height, label, selected, callback)
    crrect(x, y, width, height, 16, selected and G.INK or G.SURFACE)
    if not selected then
        cring(x, y, width, height, 16, 2, G.LINE)
    end
    ctext(
        x + width * 0.5,
        y + (height - 21 * 1.15) * 0.5,
        label,
        21,
        true,
        selected and G.PAPER or G.INK,
        1,
        width - 12
    )
    add_hit(x, y, width, height, callback)
end

local function draw_label_picker(width, height)
    gfx.clear(G.PAPER)
    local landscape = width > height
    local band_height = landscape and 150 or 190
    local back_y = landscape and 34 or 44

    cfill(0, 0, width, band_height, G.INK)
    cring(40, back_y, 54, 54, 0, 2, G.PAPER)
    gfx.icon("back", 53, back_y + 13, 28, 2, G.PAPER)
    add_hit(40, back_y, 54, 54, cancel_label_picker)
    ctext(114, back_y - 6, "CHINESE LABEL / PRESETS", 11, true, G.RULE, 0, width - 150)
    ctext(114, back_y + (landscape and 12 or 16), "选择称呼", landscape and 34 or 40, true, G.PAPER, 0, width - 150)
    ctext(
        114,
        back_y + (landscape and 54 or 68),
        "系统输入框不支持中文，可直接点选姓氏与称谓。",
        landscape and 16 or 18,
        false,
        G.SURFACE,
        0,
        width - 150
    )

    local row_y = landscape and 166 or 214
    local row_height = landscape and 58 or 64
    draw_picker_button(
        40,
        row_y,
        116,
        row_height,
        "先生",
        picker_title == "先生",
        function()
            picker_title = "先生"
            present("page")
        end
    )
    draw_picker_button(
        166,
        row_y,
        116,
        row_height,
        "女士",
        picker_title == "女士",
        function()
            picker_title = "女士"
            present("page")
        end
    )
    if landscape then
        draw_picker_button(width - 380, row_y, 170, row_height, "不显示", config.label == "", function()
            finish_label_choice("")
        end)
        draw_picker_button(width - 200, row_y, 160, row_height, "自定义", false, open_custom_label)
    else
        draw_picker_button(342, row_y, 138, row_height, "不显示", config.label == "", function()
            finish_label_choice("")
        end)
        draw_picker_button(490, row_y, 154, row_height, "自定义", false, open_custom_label)
    end

    local columns = landscape and 7 or 6
    local gap = landscape and 8 or 10
    local grid_x = 40
    local grid_y = landscape and 240 or 304
    local cell_width = math.floor((width - 80 - gap * (columns - 1)) / columns)
    local cell_height = landscape and 60 or 94

    for index, surname in ipairs(SURNAMES) do
        local column = (index - 1) % columns
        local row = math.floor((index - 1) / columns)
        local x = grid_x + column * (cell_width + gap)
        local y = grid_y + row * (cell_height + gap)
        local selected = config.label == (surname .. picker_title)
        local size = landscape and 28 or 34
        crrect(x, y, cell_width, cell_height, 15, selected and G.INK or G.SURFACE)
        if not selected then
            cring(x, y, cell_width, cell_height, 15, 2, G.LINE)
        end
        ctext(
            x + cell_width * 0.5,
            y + (cell_height - size * 1.15) * 0.5,
            surname,
            size,
            true,
            selected and G.PAPER or G.INK,
            1,
            cell_width - 8
        )
        add_hit(x, y, cell_width, cell_height, function()
            finish_label_choice(surname)
        end)
    end

    local current_label = config.label ~= "" and config.label or "未设置"
    ctext(
        width * 0.5,
        height - (landscape and 34 or 62),
        "当前：" .. current_label .. " · 点选后会立即保存",
        16,
        false,
        G.MUTED,
        1,
        width - 80
    )
end

local function draw_plate_picker(width, height)
    gfx.clear(G.PAPER)
    local landscape = width > height
    local band_height = landscape and 150 or 190
    local back_y = landscape and 34 or 44

    cfill(0, 0, width, band_height, G.INK)
    cring(40, back_y, 54, 54, 0, 2, G.PAPER)
    gfx.icon("back", 53, back_y + 13, 28, 2, G.PAPER)
    add_hit(40, back_y, 54, 54, cancel_plate_picker)
    ctext(114, back_y - 6, "PLATE / PROVINCE PICKER", 11, true, G.RULE, 0, width - 150)
    ctext(114, back_y + (landscape and 12 or 16), "选择车牌", landscape and 34 or 40, true, G.PAPER, 0, width - 150)
    ctext(
        114,
        back_y + (landscape and 54 or 68),
        "先点省份简称，再输入后面的字母与数字。",
        landscape and 16 or 18,
        false,
        G.SURFACE,
        0,
        width - 150
    )

    local row_y = landscape and 166 or 214
    local row_height = landscape and 58 or 64
    local current_plate = config.plate ~= "" and config.plate or "未设置"
    ctext(
        40,
        row_y + (row_height - 19 * 1.15) * 0.5,
        "当前：" .. current_plate,
        19,
        true,
        G.INK,
        0,
        landscape and 500 or 260
    )
    draw_picker_button(width - 370, row_y, 160, row_height, "输入号码", false, open_plate_input)
    draw_picker_button(width - 200, row_y, 150, row_height, "清除车牌", false, clear_plate_choice)

    local columns = landscape and 8 or 5
    local gap = 10
    local grid_x = 40
    local grid_y = landscape and 244 or 302
    local cell_width = math.floor((width - 80 - gap * (columns - 1)) / columns)
    local cell_height = landscape and 64 or 74

    for index, province in ipairs(PROVINCES) do
        local column = (index - 1) % columns
        local row = math.floor((index - 1) / columns)
        local x = grid_x + column * (cell_width + gap)
        local y = grid_y + row * (cell_height + gap)
        local selected = plate_province == province
        local size = landscape and 30 or 34
        crrect(x, y, cell_width, cell_height, 15, selected and G.INK or G.SURFACE)
        if not selected then
            cring(x, y, cell_width, cell_height, 15, 2, G.LINE)
        end
        ctext(
            x + cell_width * 0.5,
            y + (cell_height - size * 1.15) * 0.5,
            province,
            size,
            true,
            selected and G.PAPER or G.INK,
            1,
            cell_width - 8
        )
        add_hit(x, y, cell_width, cell_height, function()
            choose_plate_province(province)
        end)
    end

    ctext(
        width * 0.5,
        height - (landscape and 34 or 62),
        "点省份后输入 A12345 或 AD12345；取消输入不会修改原车牌。",
        16,
        false,
        G.MUTED,
        1,
        width - 80
    )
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
    stop_lock_timer()
    pending_lock = false
    lock_capture_ready = false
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

    if lock_capture_ready then
        pending_lock = false
        lock_capture_ready = false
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
    elseif screen == "label" then
        draw_label_picker(width, height)
    elseif screen == "plate" then
        draw_plate_picker(width, height)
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
    if screen == "card" and not pending_lock and not lock_capture_ready then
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
    if pending_lock or lock_capture_ready then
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
    if pending_lock or lock_capture_ready then
        return
    end
    if screen == "label" then
        if is_physical_left(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            cancel_label_picker()
        elseif is_physical_right(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            open_custom_label()
        end
        return
    end
    if screen == "plate" then
        if is_physical_left(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            cancel_plate_picker()
        elseif is_physical_right(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            open_plate_input()
        end
        return
    end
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
    if pending_lock and not lock_capture_ready then
        stop_lock_timer()
        lock_capture_ready = true
        present("page")
        return
    end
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
    elseif field == "plate" then
        local remainder = normalize_plate_remainder(text)
        if not remainder then
            toast("车牌号码需为 5–7 位，且以字母开头")
            present("page")
            return
        end
        config.plate = plate_province .. remainder
    else
        local normalized = normalize_label(text)
        if normalized == nil then
            toast("最多 8 个字符，且不超过 24 字节")
            present("page")
            return
        end
        local pinyin_surname = normalized ~= ""
            and PINYIN_SURNAMES[normalized:lower()]
            or nil
        if pinyin_surname and screen == "label" then
            normalized = pinyin_surname .. picker_title
        end
        config.label = normalized
    end
    rebuild_qr()
    commit_config(true)
    if screen == "label" or screen == "plate" then
        screen = "edit"
    end
    update_keys()
    present("page")
end
