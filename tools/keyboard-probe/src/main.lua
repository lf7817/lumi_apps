local G = gfx.G

local state = {
    phase = "idle",
    ok = nil,
    text = "",
    bytes = 0,
    cjk = 0,
    non_ascii = false,
    lang = "unknown",
    caps_ui = nil,
    firmware = "unknown",
    api = "unknown",
    error = nil,
}

local present

local function round(value)
    return math.floor(value + 0.5)
end

local function value_text(value)
    if value == true then
        return "true"
    end
    if value == false then
        return "false"
    end
    return "nil"
end

local function read_sys()
    local lang = "unknown"
    if type(sys.lang) == "function" then
        local ok, value = pcall(sys.lang)
        if ok and value ~= nil then
            lang = tostring(value)
        end
    end
    local caps_ui = nil
    if type(sys.caps) == "function" then
        local ok, caps = pcall(sys.caps)
        if ok and type(caps) == "table" then
            caps_ui = caps.ui_input
        end
    end
    state.lang = lang
    state.caps_ui = caps_ui
    state.firmware = type(sys.os_version) == "function"
        and tostring(sys.os_version()) or "unknown"
    state.api = type(sys.api_version) == "function"
        and tostring(sys.api_version()) or "unknown"
end

local function count_cjk(text)
    local count = 0
    if type(utf8) == "table" and type(utf8.codes) == "function" then
        local ok = pcall(function()
            for _, cp in utf8.codes(text) do
                if (cp >= 0x4E00 and cp <= 0x9FFF)
                    or (cp >= 0x3400 and cp <= 0x4DBF)
                    or (cp >= 0xF900 and cp <= 0xFAFF) then
                    count = count + 1
                end
            end
        end)
        if ok then
            return count
        end
        count = 0
    end
    for _ in text:gmatch("[\228-\233][\128-\191][\128-\191]") do
        count = count + 1
    end
    return count
end

local function has_non_ascii(text)
    for index = 1, #text do
        if text:byte(index) >= 128 then
            return true
        end
    end
    return false
end

local function layout()
    local width, height = gfx.size()
    if width > height then
        return {
            width = width,
            height = height,
            landscape = true,
            result = {x = 420, y = 28, w = width - 456, h = height - 56},
            button = {x = 36, y = height - 104, w = 360, h = 68},
            info_x = 36,
            info_y = 104,
            info_width = 360,
            hint_y = height - 138,
        }
    end
    return {
        width = width,
        height = height,
        landscape = false,
        result = {x = 36, y = 350, w = width - 72, h = height - 520},
        button = {x = 36, y = height - 124, w = width - 72, h = 72},
        info_x = 40,
        info_y = 136,
        info_width = width - 80,
        hint_y = height - 40,
    }
end

local function update_keys()
    local width, height = gfx.size()
    if width > height then
        sys.keys("测试", "退出")
    else
        sys.keys("退出", "测试")
    end
end

local function draw_info_row(current, label, value, y)
    local label_size = current.landscape and 16 or 16
    local value_size = current.landscape and 20 or 24
    gfx.text(
        current.info_x,
        y,
        label,
        label_size,
        false,
        G.MUTED,
        0,
        current.info_width - 130
    )
    gfx.text(
        current.info_x + current.info_width,
        y - (current.landscape and 2 or 4),
        value,
        value_size,
        true,
        G.INK,
        2,
        current.info_width - 130
    )
end

local function draw_result_card(current)
    local rect = current.result
    gfx.rrect(rect.x, rect.y, rect.w, rect.h, 24, G.SURFACE)
    gfx.ring(rect.x, rect.y, rect.w, rect.h, 24, 2, G.LINE)
    local x = rect.x + 26
    local width = rect.w - 52
    local y = rect.y + 24

    gfx.text(x, y, "测试结果", 26, true, G.INK, 0, width)
    y = y + 54

    if state.phase == "error" then
        gfx.text(x, y, "无法打开系统键盘", 24, true, G.INK, 0, width)
        y = y + 44
        gfx.text(x, y, state.error or "未知错误", 18, false, G.MUTED, 0, width)
        return
    end

    if state.phase == "done" then
        local status = state.ok and "已确认" or "已取消"
        gfx.text(x, y, "输入状态：" .. status, 22, true, G.INK, 0, width)
        y = y + 46
        gfx.text(x, y, "返回文本", 17, false, G.MUTED, 0, width)
        y = y + 26
        local display = state.text ~= "" and state.text or "（空）"
        gfx.text(x, y, display, 30, true, G.INK, 0, width)
        y = y + 58
        gfx.text(x, y, string.format("UTF-8 字节：%d", state.bytes), 20, false, G.INK, 0, width)
        y = y + 36
        gfx.text(x, y, string.format("中文字符：%d", state.cjk), 20, false, G.INK, 0, width)
        y = y + 50

        local verdict = "仅收到 ASCII 文本：未检测到中文输入"
        local color = G.MUTED
        if state.cjk > 0 then
            verdict = "检测到中文：支持中文输入"
            color = G.INK
        elseif not state.ok then
            verdict = "已取消输入，未得到测试文本"
        elseif state.bytes == 0 then
            verdict = "返回空文本"
        elseif state.non_ascii then
            verdict = "检测到非 ASCII 字符，但未检测到中文"
            color = G.INK
        end
        gfx.text(x, y, verdict, 23, true, color, 0, width)
        y = y + 54
        gfx.text(x, y, "测试时系统语言：" .. state.lang, 17, false, G.MUTED, 0, width)
        y = y + 30
        gfx.text(
            x,
            y,
            "系统语言为中文时仍只得到 ASCII，说明当前键盘未提供中文输入。",
            17,
            false,
            G.MUTED,
            0,
            width
        )
        return
    end

    if state.phase == "pending" then
        gfx.text(x, y, "等待系统键盘返回…", 24, true, G.INK, 0, width)
        return
    end

    local lines = {
        "1. 点下方按钮或按右键打开系统键盘",
        "2. 尝试切到中文输入，或输入拼音 nihao",
        "3. 确认后查看返回文本与判定",
    }
    for _, line in ipairs(lines) do
        gfx.text(x, y, line, 20, false, G.INK, 0, width)
        y = y + 44
    end
    y = y + 12
    gfx.text(
        x,
        y,
        "只有返回文本包含中文字符，才判定为支持中文键盘。",
        18,
        false,
        G.MUTED,
        0,
        width
    )
end

local function open_input()
    if type(ui) ~= "table" or type(ui.input) ~= "function" then
        state.phase = "error"
        state.error = "ui.input 不可用"
        present("page")
        return
    end
    read_sys()
    state.phase = "pending"
    state.ok = nil
    state.error = nil
    present("page")
    local called, result = pcall(ui.input, {
        title = "中文输入测试：请输入 你好",
        value = "",
        placeholder = "尝试切换中文输入，或输入拼音 nihao",
        max_len = 64,
    })
    if not called then
        state.phase = "error"
        state.error = tostring(result)
        present("page")
    elseif result == false then
        state.phase = "error"
        state.error = "ui.input 返回 false"
        present("page")
    end
end

function on_init()
    read_sys()
    update_keys()
end

local function draw_current()
    update_keys()
    local current = layout()
    gfx.clear(G.PAPER)

    if current.landscape then
        gfx.text(36, 26, "中文键盘测试", 30, true, G.INK, 0, 360)
        gfx.text(36, 64, "Keyboard / IME Probe", 15, false, G.MUTED, 0, 360)
    else
        gfx.text(round(current.width * 0.5), 34, "中文键盘测试", 34, true, G.INK, 1, current.width - 80)
        gfx.text(round(current.width * 0.5), 84, "Keyboard / IME Probe", 16, false, G.MUTED, 1, current.width - 80)
    end

    local ui_type = type(ui) == "table" and type(ui.input) or "missing"
    local row_gap = current.landscape and 44 or 48
    draw_info_row(current, "固件", state.firmware, current.info_y)
    draw_info_row(current, "API", state.api, current.info_y + row_gap)
    draw_info_row(current, "系统语言", state.lang, current.info_y + row_gap * 2)
    draw_info_row(
        current,
        "ui.input",
        value_text(state.caps_ui) .. " / " .. tostring(ui_type),
        current.info_y + row_gap * 3
    )

    draw_result_card(current)

    local button = current.button
    gfx.fill(button.x, button.y, button.w, button.h, G.INK)
    gfx.text(
        round(button.x + button.w * 0.5),
        button.y + round((button.h - 24 * 1.15) * 0.5),
        "打开系统键盘",
        24,
        true,
        G.PAPER,
        1,
        button.w - 20
    )
    gfx.text(
        round(current.width * 0.5),
        current.hint_y,
        "右键重新打开 · 左键退出",
        16,
        false,
        G.MUTED,
        1,
        current.width - 80
    )
end

present = function(mode)
    draw_current()
    gfx.flush(mode or "page")
end

function on_draw()
    draw_current()
end

function on_touch(event, x, y)
    if event ~= "up" then
        return
    end
    local button = layout().button
    if x >= button.x and x <= button.x + button.w
        and y >= button.y and y <= button.y + button.h then
        open_input()
    end
end

function on_key(key)
    local width, height = gfx.size()
    local left, right = 0, 2
    if width > height then
        left, right = 2, 0
    end
    if key == left then
        sys.exit()
    elseif key == right then
        open_input()
    end
end

function on_input(ok, text)
    local raw = tostring(text or "")
    state.phase = "done"
    state.ok = ok == true
    state.text = raw:gsub("[\r\n]+", " ")
    state.bytes = #raw
    state.cjk = count_cjk(raw)
    state.non_ascii = has_non_ascii(raw)
    state.error = nil
    present("page")
end
