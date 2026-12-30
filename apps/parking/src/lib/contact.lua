local Contact = {}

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

local function trim(value)
    if type(value) ~= "string" then
        return ""
    end
    return (value:match("^%s*(.-)%s*$") or "")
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

local function encode_url(config, page_base, max_bytes)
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
    local url = page_base .. "?d=" .. base64url_encode(table.concat(parts))
    if #url > max_bytes then
        return nil
    end
    return url
end


Contact.surnames = SURNAMES
Contact.pinyin_surnames = PINYIN_SURNAMES
Contact.provinces = PROVINCES
Contact.trim = trim
Contact.normalize_phone = normalize_phone
Contact.normalize_label = normalize_label
Contact.normalize_plate_remainder = normalize_plate_remainder
Contact.split_plate = split_plate
Contact.normalize_plate = normalize_plate
Contact.mask_phone = mask_phone
Contact.encode_url = encode_url

return Contact
