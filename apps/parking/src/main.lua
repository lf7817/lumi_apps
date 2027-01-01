-- 停车码：生成可扫码拨号的停车联系页，并支持常亮值守与一键设为锁屏壁纸。

local G = gfx.G

local Contact = require("lib.contact")
local Pinyin = require("lib.pinyin")
local SURNAMES = Contact.surnames
local PROVINCES = Contact.provinces
local normalize_phone = Contact.normalize_phone
local normalize_label = Contact.normalize_label
local normalize_plate_remainder = Contact.normalize_plate_remainder
local split_plate = Contact.split_plate
local normalize_plate = Contact.normalize_plate
local mask_phone = Contact.mask_phone

local SAVE_FILE = "config.json"
local PAGE_BASE = "https://lf7817.github.io/lumi_apps/parking/"
local MAX_URL_BYTES = 106
local config = {
    version = 2,
    phone = "",
    label = "",
    plate = "",
}
local screen = "edit"
local qr_url = nil
local pending_lock = false
local lock_capture_ready = false
local lock_timer_running = false
local input_field = nil
local picker_title = "先生"
local pinyin_state = {
    buffer = "",
    title = "先生",
    query = "",
    candidates = {},
    page = 1,
}
local plate_province = "京"
local hits = {}
local save_dirty = false
local save_dirty_at = nil
local save_dirty_count = 0
local keys_were_visible = true
local controls_open = false
local controls_expire_at = 0
local controls_timer_running = false
local auto_sleep = false
local sleep_timer_running = false
local CONTROLS_IDLE_MS = 15000
local FIRST_HINT_MS = 5000
local CAPTURE_DELAY_MS = 1200
local SLEEP_TICK_MS = 3600000
local present
local toggle_auto_sleep

local function round(value)
    return math.floor(value + 0.5)
end

local function toast(message)
    if sys.toast then
        pcall(sys.toast, message)
    end
end

local function has_valid_phone()
    return normalize_phone(config.phone) ~= nil
end

local function rebuild_qr()
    qr_url = Contact.encode_url(config, PAGE_BASE, MAX_URL_BYTES)
    return qr_url ~= nil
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

local function set_keep_awake(enabled)
    if sys.keep_awake then
        pcall(sys.keep_awake, enabled == true)
    end
end

local function set_doze(enabled)
    if sys.doze then
        pcall(sys.doze, enabled == true)
    end
end

local function stop_all_timers()
    if (controls_timer_running or lock_timer_running or sleep_timer_running)
        and sys.set_timer then
        pcall(sys.set_timer, 0)
    end
    controls_timer_running = false
    lock_timer_running = false
    sleep_timer_running = false
end

local function arm_timer(milliseconds, kind)
    stop_all_timers()
    if not sys.set_timer then
        return false
    end
    local called, result = pcall(sys.set_timer, milliseconds)
    if not (called and result ~= false) then
        return false
    end
    if kind == "lock" then
        lock_timer_running = true
    elseif kind == "sleep" then
        sleep_timer_running = true
    else
        controls_timer_running = true
    end
    return true
end

local function sync_power()
    if pending_lock or lock_capture_ready then
        set_doze(false)
        set_keep_awake(true)
        return
    end
    if controls_open then
        set_doze(false)
        set_keep_awake(true)
        if not controls_timer_running then
            arm_timer(1000, "controls")
        end
        return
    end
    if auto_sleep and screen == "card" and sys.doze then
        set_doze(false)
        if arm_timer(SLEEP_TICK_MS, "sleep") then
            set_keep_awake(false)
            set_doze(true)
        else
            set_keep_awake(true)
            set_doze(false)
        end
        return
    end
    set_doze(false)
    stop_all_timers()
    set_keep_awake(true)
end

local function hide_controls()
    controls_open = false
    stop_all_timers()
end

local function show_controls(duration)
    controls_open = true
    local now = sys.millis and sys.millis() or 0
    controls_expire_at = now + (duration or CONTROLS_IDLE_MS)
    sync_power()
end

local function request_wallpaper()
    if pending_lock or lock_capture_ready then
        return
    end
    if not qr_url then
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
    set_doze(false)
    set_keep_awake(true)
    present("full")
    if not arm_timer(CAPTURE_DELAY_MS, "lock") then
        pending_lock = false
        lock_capture_ready = true
        present("page")
        sync_power()
    end
end

local update_keys

local function open_edit()
    hide_controls()
    screen = "edit"
    sync_power()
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
    sync_power()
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
        {icon = "edit", label = "设置", fn = open_edit},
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
    elseif screen == "pinyin" then
        left_label = "返回"
        right_label = "输入"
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
    if not qr_url then
        rebuild_qr()
    end
    if not qr_url then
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
        title = "拼音 / 自定义称呼",
        value = config.label,
        placeholder = "例如 zhang / ouyang / Tony",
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
    sync_power()
end

local function apply_label(value)
    config.label = value
    rebuild_qr()
    commit_config(true)
    screen = "edit"
    update_keys()
    present("page")
end

local function finish_label_choice(name)
    apply_label(name ~= "" and (name .. picker_title) or "")
end

local function edit_label()
    hide_controls()
    screen = "label"
    picker_title = config.label:sub(-6) == "女士" and "女士" or "先生"
    sync_power()
    update_keys()
    present("page")
end

local function pinyin_page_size(width, height)
    return width > height and 32 or 30
end

local function pinyin_page_count(width, height)
    local count = #pinyin_state.candidates
    if count == 0 then
        return 1
    end
    return math.ceil(count / pinyin_page_size(width, height))
end

local function open_pinyin_input()
    if not ui or not ui.input then
        toast("系统输入框不可用")
        return
    end
    input_field = "pinyin"
    local ok = pcall(ui.input, {
        title = "输入拼音（一次一个字，复姓可连写）",
        value = "",
        placeholder = "例如 zhang / ou / yang / ouyang",
        max_len = 24,
    })
    if not ok then
        input_field = nil
        toast("无法打开输入框")
    end
end

local function open_pinyin_picker()
    hide_controls()
    screen = "pinyin"
    pinyin_state.buffer = ""
    pinyin_state.title = picker_title
    pinyin_state.query = ""
    pinyin_state.candidates = {}
    pinyin_state.page = 1
    update_keys()
    present("page")
    open_pinyin_input()
end

local function cancel_pinyin_picker()
    screen = "label"
    update_keys()
    present("page")
end

local function show_pinyin_query(text)
    local candidates, key = Pinyin.lookup(text)
    pinyin_state.query = key
    pinyin_state.candidates = candidates
    pinyin_state.page = 1
    if #candidates == 0 then
        toast("未找到拼音：" .. (key ~= "" and key or "空"))
    end
    screen = "pinyin"
    update_keys()
    present("page")
end

local function set_pinyin_title(title)
    local next_value = pinyin_state.buffer .. title
    if pinyin_state.buffer ~= "" and normalize_label(next_value) == nil then
        toast("最多 8 个字符，且不超过 24 字节")
        return
    end
    pinyin_state.title = title
    if title ~= "" then
        picker_title = title
    end
    present("page")
end

local function choose_pinyin_candidate(candidate)
    local next_buffer = pinyin_state.buffer .. candidate
    if normalize_label(next_buffer .. pinyin_state.title) == nil then
        toast("最多 8 个字符，且不超过 24 字节")
        return
    end
    pinyin_state.buffer = next_buffer
    pinyin_state.query = ""
    pinyin_state.candidates = {}
    pinyin_state.page = 1
    present("page")
end

local function delete_pinyin_char()
    local text = pinyin_state.buffer
    if text == "" then
        return
    end
    local index = #text
    while index > 1 do
        local byte = text:byte(index)
        if byte < 0x80 or byte >= 0xC0 then
            break
        end
        index = index - 1
    end
    pinyin_state.buffer = text:sub(1, index - 1)
    present("page")
end

local function save_pinyin_label()
    local value = pinyin_state.buffer .. pinyin_state.title
    if value == "" then
        toast("请先选择汉字")
        return
    end
    if normalize_label(value) == nil then
        toast("最多 8 个字符，且不超过 24 字节")
        return
    end
    apply_label(value)
end

local function change_pinyin_page(delta)
    local width, height = gfx.size()
    local pages = pinyin_page_count(width, height)
    local page = pinyin_state.page + delta
    if page < 1 then
        page = 1
    elseif page > pages then
        page = pages
    end
    if page ~= pinyin_state.page then
        pinyin_state.page = page
        present("page")
    end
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
    sync_power()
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
    sync_power()
    update_keys()
    present("page")
end

local function draw_qr_frame(x, y)
    cfill(x, y, 500, 500, G.INK)
    cfill(x + 4, y + 4, 492, 492, G.PAPER)
    gfx.qr(x + 25, y + 25, 450, qr_url or "", G.INK, G.PAPER)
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
    if not qr_url then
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

local function draw_sleep_state_pill(right, y, height, size)
    local state_text = auto_sleep and "已开启" or "未开启"
    local pill_width = math.ceil(gfx.text_w(state_text, size, true)) + 24
    local x = right - pill_width
    if auto_sleep then
        crrect(x, y, pill_width, height, height * 0.5, G.INK)
    else
        crrect(x, y, pill_width, height, height * 0.5, G.PAPER)
        cring(x, y, pill_width, height, height * 0.5, 2, G.LINE)
    end
    ctext(
        x + pill_width * 0.5,
        y + (height - size * 1.15) * 0.5,
        state_text,
        size,
        true,
        auto_sleep and G.PAPER or G.MUTED,
        1,
        pill_width - 8
    )
    return pill_width
end

local function draw_sleep_button(x, y, width, height, label_size)
    if auto_sleep then
        crrect(x, y, width, height, 16, G.PAPER)
        cring(x, y, width, height, 16, 2, G.INK)
    else
        crrect(x, y, width, height, 16, G.INK)
    end
    ctext(
        x + width * 0.5,
        y + (height - label_size * 1.15) * 0.5,
        auto_sleep and "已开启休眠" or "自动休眠",
        label_size,
        true,
        auto_sleep and G.INK or G.PAPER,
        1,
        width - 16
    )
    add_hit(x, y, width, height, toggle_auto_sleep)
end

local function draw_sleep_card_portrait(x, y, width, height)
    crrect(x, y, width, height, 24, G.SURFACE)
    cring(x, y, width, height, 24, 2, G.LINE)
    local pad = 20
    local ix = x + pad
    local inner_width = width - pad * 2
    local top = y + 14

    gfx.icon("moon", ix, top, 24, 2, G.INK)
    ctext(ix + 32, top + (24 - 22 * 1.15) * 0.5, "自动休眠", 22, true, G.INK, 0, 180)
    local state_size = 15
    local pill_height = 26
    draw_sleep_state_pill(
        x + width - pad,
        top,
        pill_height,
        state_size
    )

    ctext(ix, y + 48, "空闲约 15 秒后进入浅睡", 21, true, G.INK, 0, inner_width)
    ctext(
        ix,
        y + 76,
        "触摸或物理键暂停，按电源键唤醒并退出休眠",
        15,
        false,
        G.MUTED,
        0,
        inner_width
    )
    local second_note = auto_sleep
        and "再次点击下方按钮可关闭"
        or "浅睡时屏幕仍保留停车牌"
    gfx.circle(ix + 4, y + 110, 4, G.INK)
    ctext(ix + 16, y + 102, "插着电源时不会进入休眠", 15, false, G.MUTED, 0, inner_width - 16)
    gfx.circle(ix + 4, y + 130, 4, G.INK)
    ctext(ix + 16, y + 122, second_note, 15, false, G.MUTED, 0, inner_width - 16)

    local button_height = 48
    draw_sleep_button(
        ix,
        y + height - 16 - button_height,
        inner_width,
        button_height,
        21
    )
end

local function draw_sleep_card_landscape(x, y, width, height)
    crrect(x, y, width, height, 22, G.SURFACE)
    cring(x, y, width, height, 22, 2, G.LINE)
    local pad = 18
    local button_width = 196
    local button_height = 54
    local left_width = width - pad * 2 - button_width - 18
    local ix = x + pad

    gfx.icon("moon", ix, y + 14, 22, 2, G.INK)
    ctext(ix + 30, y + 14 + (22 - 22 * 1.15) * 0.5, "自动休眠", 22, true, G.INK, 0, left_width - 120)
    local state_size = 14
    local pill_height = 24
    draw_sleep_state_pill(
        ix + left_width,
        y + 13,
        pill_height,
        state_size
    )

    ctext(ix, y + 44, "空闲约 15 秒后进入浅睡", 20, true, G.INK, 0, left_width)
    ctext(
        ix,
        y + 70,
        "触摸或物理键暂停，按电源键唤醒并退出休眠",
        15,
        false,
        G.MUTED,
        0,
        left_width
    )
    local second_note = auto_sleep
        and "再次点击下方按钮可关闭"
        or "浅睡时屏幕仍保留停车牌"
    gfx.circle(ix + 4, y + 111, 4, G.INK)
    ctext(ix + 16, y + 103, "插着电源时不会进入休眠", 15, false, G.MUTED, 0, left_width - 16)
    gfx.circle(ix + 4, y + 131, 4, G.INK)
    ctext(ix + 16, y + 123, second_note, 15, false, G.MUTED, 0, left_width - 16)

    draw_sleep_button(
        x + width - pad - button_width,
        y + (height - button_height) * 0.5,
        button_width,
        button_height,
        21
    )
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

        if has_valid_phone() and qr_url then
            draw_sleep_card_landscape(content_x, 392, content_width, 156)
        end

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
        if has_valid_phone() and qr_url then
            draw_sleep_card_portrait(40, 784, width - 80, 220)
        end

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
        draw_picker_button(300, row_y, 200, row_height, "拼音选字", false, open_pinyin_picker)
        draw_picker_button(width - 380, row_y, 170, row_height, "不显示", config.label == "", function()
            finish_label_choice("")
        end)
        draw_picker_button(width - 200, row_y, 160, row_height, "自定义", false, open_custom_label)
    else
        draw_picker_button(342, row_y, 138, row_height, "不显示", config.label == "", function()
            finish_label_choice("")
        end)
        draw_picker_button(490, row_y, 154, row_height, "自定义", false, open_custom_label)
        draw_picker_button(
            40,
            290,
            width - 80,
            58,
            "拼音选字（生僻姓 / 复姓）",
            false,
            open_pinyin_picker
        )
    end

    local columns = landscape and 7 or 6
    local gap = landscape and 8 or 10
    local grid_x = 40
    local grid_y = landscape and 240 or 368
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

local function draw_pinyin_picker(width, height)
    gfx.clear(G.PAPER)
    local landscape = width > height
    local band_height = landscape and 150 or 190
    local back_y = landscape and 34 or 44

    cfill(0, 0, width, band_height, G.INK)
    cring(40, back_y, 54, 54, 0, 2, G.PAPER)
    gfx.icon("back", 53, back_y + 13, 28, 2, G.PAPER)
    add_hit(40, back_y, 54, 54, cancel_pinyin_picker)
    ctext(114, back_y - 6, "PINYIN / CHARACTER PICKER", 11, true, G.RULE, 0, width - 150)
    ctext(
        114,
        back_y + (landscape and 12 or 16),
        "拼音选字",
        landscape and 34 or 40,
        true,
        G.PAPER,
        0,
        width - 150
    )
    ctext(
        114,
        back_y + (landscape and 54 or 68),
        "输入拼音选任意汉字，可逐字组合复姓或自定义称呼。",
        landscape and 16 or 18,
        false,
        G.SURFACE,
        0,
        width - 150
    )

    local preview = pinyin_state.buffer ~= ""
        and (pinyin_state.buffer .. pinyin_state.title)
        or "未选字"
    local page_size = pinyin_page_size(width, height)
    local pages = pinyin_page_count(width, height)
    if pinyin_state.page > pages then
        pinyin_state.page = pages
    end
    local page = pinyin_state.page
    local total = #pinyin_state.candidates
    local start_index = (page - 1) * page_size + 1
    local last_index = math.min(total, start_index + page_size - 1)

    if landscape then
        local lx = 40
        local lw = 380
        crrect(lx, 166, lw, 86, 20, G.SURFACE)
        cring(lx, 166, lw, 86, 20, 2, G.LINE)
        ctext(lx + 18, 178, "当前称呼", 14, false, G.MUTED, 0, lw - 36)
        ctext(lx + 18, 202, preview, 30, true, G.INK, 0, lw - 36)

        local title_width = math.floor((lw - 16) / 3)
        draw_picker_button(
            lx,
            262,
            title_width,
            52,
            "先生",
            pinyin_state.title == "先生",
            function()
                set_pinyin_title("先生")
            end
        )
        draw_picker_button(
            lx + title_width + 8,
            262,
            title_width,
            52,
            "女士",
            pinyin_state.title == "女士",
            function()
                set_pinyin_title("女士")
            end
        )
        draw_picker_button(
            lx + (title_width + 8) * 2,
            262,
            title_width,
            52,
            "无称谓",
            pinyin_state.title == "",
            function()
                set_pinyin_title("")
            end
        )

        draw_picker_button(lx, 326, lw, 56, "输入拼音", true, open_pinyin_input)
        draw_picker_button(lx, 394, 185, 54, "删除末字", false, delete_pinyin_char)
        draw_picker_button(lx + 195, 394, 185, 54, "保存", false, save_pinyin_label)

        ctext(lx, 470, "一次输入一个字的拼音；ü 用 v，如 lv / nv。", 15, false, G.MUTED, 0, lw)
        ctext(lx, 496, "复姓可直接输入 ouyang、sima 等。", 15, false, G.MUTED, 0, lw)

        local rx = 450
        local rw = width - rx - 40
        if total > 0 then
            ctext(
                rx,
                166,
                string.format(
                    "拼音：%s · 第 %d / %d 页 · 共 %d 个候选",
                    pinyin_state.query,
                    page,
                    pages,
                    total
                ),
                16,
                false,
                G.MUTED,
                0,
                rw
            )
            local columns = 8
            local gap = 8
            local cell_width = math.floor((rw - gap * (columns - 1)) / columns)
            local cell_height = 66
            for index = start_index, last_index do
                local offset = index - start_index
                local column = offset % columns
                local row = math.floor(offset / columns)
                local x = rx + column * (cell_width + gap)
                local y = 204 + row * (cell_height + gap)
                local candidate = pinyin_state.candidates[index]
                local size = #candidate > 3 and 22 or 30
                crrect(x, y, cell_width, cell_height, 14, G.SURFACE)
                cring(x, y, cell_width, cell_height, 14, 2, G.LINE)
                ctext(
                    x + cell_width * 0.5,
                    y + (cell_height - size * 1.15) * 0.5,
                    candidate,
                    size,
                    true,
                    G.INK,
                    1,
                    cell_width - 8
                )
                add_hit(x, y, cell_width, cell_height, function()
                    choose_pinyin_candidate(candidate)
                end)
            end
            if pages > 1 then
                draw_picker_button(
                    rx,
                    510,
                    150,
                    52,
                    "上一页",
                    false,
                    page > 1 and function()
                        change_pinyin_page(-1)
                    end or nil
                )
                draw_picker_button(
                    rx + rw - 150,
                    510,
                    150,
                    52,
                    "下一页",
                    false,
                    page < pages and function()
                        change_pinyin_page(1)
                    end or nil
                )
                ctext(
                    rx + rw * 0.5,
                    524,
                    string.format("%d / %d", page, pages),
                    18,
                    true,
                    G.INK,
                    1,
                    160
                )
            end
        else
            local heading = pinyin_state.query ~= ""
                and ("没有匹配「" .. pinyin_state.query .. "」的候选字")
                or "还没有候选字"
            ctext(rx, 204, heading, 24, true, G.INK, 0, rw)
            local lines = pinyin_state.query ~= ""
                and {
                    "请检查拼音拼写，或一次只输入一个字的拼音。",
                    "复姓可输入 ouyang / shangguan / sima。",
                }
                or {
                    "1. 点“输入拼音”打开系统键盘",
                    "2. 输入一个字的拼音，例如 zhang / li / ou / yang",
                    "3. 复姓可直接输入 ouyang、shangguan、sima",
                    "4. 点候选字加入称呼，可继续选字或直接保存",
                    "提示：ü 用 v 表示，例如 lv（吕）、nv（女）。",
                }
            local y = 250
            for _, line in ipairs(lines) do
                ctext(rx, y, line, 18, false, G.MUTED, 0, rw)
                y = y + 36
            end
        end
        return
    end

    local lx = 40
    local lw = width - 80
    crrect(lx, 210, lw, 92, 22, G.SURFACE)
    cring(lx, 210, lw, 92, 22, 2, G.LINE)
    ctext(lx + 20, 224, "当前称呼", 14, false, G.MUTED, 0, lw - 40)
    ctext(lx + 20, 250, preview, 34, true, G.INK, 0, lw - 40)

    local title_width = math.floor((lw - 20) / 3)
    draw_picker_button(
        lx,
        316,
        title_width,
        54,
        "先生",
        pinyin_state.title == "先生",
        function()
            set_pinyin_title("先生")
        end
    )
    draw_picker_button(
        lx + title_width + 10,
        316,
        title_width,
        54,
        "女士",
        pinyin_state.title == "女士",
        function()
            set_pinyin_title("女士")
        end
    )
    draw_picker_button(
        lx + (title_width + 10) * 2,
        316,
        lw - (title_width + 10) * 2,
        54,
        "无称谓",
        pinyin_state.title == "",
        function()
            set_pinyin_title("")
        end
    )

    local delete_width = math.floor((lw - 260 - 24) / 2)
    draw_picker_button(lx, 386, 260, 60, "输入拼音", true, open_pinyin_input)
    draw_picker_button(lx + 272, 386, delete_width, 60, "删除末字", false, delete_pinyin_char)
    draw_picker_button(
        lx + 284 + delete_width,
        386,
        lw - 284 - delete_width,
        60,
        "保存",
        false,
        save_pinyin_label
    )

    if total > 0 then
        ctext(
            lx,
            474,
            string.format(
                "拼音：%s · 第 %d / %d 页 · 共 %d 个候选",
                pinyin_state.query,
                page,
                pages,
                total
            ),
            16,
            false,
            G.MUTED,
            0,
            lw
        )
        local columns = 6
        local gap = 10
        local cell_width = math.floor((lw - gap * (columns - 1)) / columns)
        local cell_height = 76
        for index = start_index, last_index do
            local offset = index - start_index
            local column = offset % columns
            local row = math.floor(offset / columns)
            local x = lx + column * (cell_width + gap)
            local y = 510 + row * (cell_height + gap)
            local candidate = pinyin_state.candidates[index]
            local size = #candidate > 3 and 24 or 32
            crrect(x, y, cell_width, cell_height, 15, G.SURFACE)
            cring(x, y, cell_width, cell_height, 15, 2, G.LINE)
            ctext(
                x + cell_width * 0.5,
                y + (cell_height - size * 1.15) * 0.5,
                candidate,
                size,
                true,
                G.INK,
                1,
                cell_width - 8
            )
            add_hit(x, y, cell_width, cell_height, function()
                choose_pinyin_candidate(candidate)
            end)
        end
        if pages > 1 then
            draw_picker_button(
                lx,
                948,
                150,
                56,
                "上一页",
                false,
                page > 1 and function()
                    change_pinyin_page(-1)
                end or nil
            )
            draw_picker_button(
                lx + lw - 150,
                948,
                150,
                56,
                "下一页",
                false,
                page < pages and function()
                    change_pinyin_page(1)
                end or nil
            )
            ctext(
                width * 0.5,
                964,
                string.format("%d / %d", page, pages),
                18,
                true,
                G.INK,
                1,
                200
            )
        end
    else
        local heading = pinyin_state.query ~= ""
            and ("没有匹配「" .. pinyin_state.query .. "」的候选字")
            or "还没有候选字"
        ctext(lx, 474, heading, 26, true, G.INK, 0, lw)
        local lines = pinyin_state.query ~= ""
            and {
                "请检查拼音拼写，或一次只输入一个字的拼音。",
                "复姓可输入 ouyang / shangguan / sima。",
            }
            or {
                "1. 点“输入拼音”打开系统键盘",
                "2. 输入一个字的拼音，例如 zhang / li / ou / yang",
                "3. 复姓可直接输入 ouyang、shangguan、sima",
                "4. 点候选字加入称呼，可继续选字或直接保存",
                "提示：ü 用 v 表示，例如 lv（吕）、nv（女）。",
            }
        local y = 530
        for _, line in ipairs(lines) do
            ctext(lx, y, line, 20, false, G.MUTED, 0, lw)
            y = y + 44
        end
    end

    ctext(
        width * 0.5,
        height - 48,
        "一次输入一个字的拼音；候选按姓氏优先排序，可逐字组成复姓或自定义称呼。",
        15,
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
    auto_sleep = false
    controls_open = false
    pending_lock = false
    lock_capture_ready = false
    if has_valid_phone() and qr_url then
        screen = "card"
        show_controls(FIRST_HINT_MS)
    else
        screen = "edit"
        sync_power()
    end
    update_keys()
end

function on_exit()
    auto_sleep = false
    hide_controls()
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
    set_doze(false)
    set_keep_awake(false)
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
    elseif screen == "pinyin" then
        draw_pinyin_picker(width, height)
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

local function enable_auto_sleep()
    if auto_sleep then
        return
    end
    if not has_valid_phone() or not qr_url then
        toast("请先完成停车码设置")
        return
    end
    if not sys.doze or not sys.set_timer then
        toast("此固件不支持自动休眠")
        return
    end
    auto_sleep = true
    hide_controls()
    screen = "card"
    update_keys()
    sync_power()
    if not sleep_timer_running then
        auto_sleep = false
        stop_all_timers()
        set_doze(false)
        set_keep_awake(true)
        toast("此固件不支持自动休眠")
        return
    end
    present("full")
    toast("已开启自动休眠")
end

local function cancel_auto_sleep()
    if not auto_sleep then
        return
    end
    auto_sleep = false
    stop_all_timers()
    set_doze(false)
    set_keep_awake(true)
    update_keys()
    present("page")
    toast("已关闭自动休眠")
end

toggle_auto_sleep = function()
    if auto_sleep then
        cancel_auto_sleep()
    else
        enable_auto_sleep()
    end
end

function on_wake()
    auto_sleep = false
    if sys.keys_visible then
        pcall(sys.keys_visible, false)
    end
    set_doze(false)
    set_keep_awake(true)
    if not pending_lock and not lock_capture_ready then
        stop_all_timers()
        if screen == "card" then
            show_controls(FIRST_HINT_MS)
        else
            controls_open = false
            sync_power()
        end
    end
    update_keys()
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
            sync_power()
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
    if screen == "pinyin" then
        if is_physical_left(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            cancel_pinyin_picker()
        elseif is_physical_right(key) then
            if sys.tick then
                pcall(sys.tick)
            end
            open_pinyin_input()
        end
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
                sync_power()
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
        stop_all_timers()
        lock_capture_ready = true
        present("page")
        sync_power()
        return
    end
    if controls_open then
        local now = sys.millis and sys.millis() or 0
        if now >= controls_expire_at then
            hide_controls()
            present("page")
            sync_power()
        end
        return
    end
    if sleep_timer_running and auto_sleep then
        set_doze(false)
        sync_power()
        return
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
    elseif field == "pinyin" then
        show_pinyin_query(text)
        return
    else
        local normalized = normalize_label(text)
        if normalized == nil then
            toast("最多 8 个字符，且不超过 24 字节")
            present("page")
            return
        end
        if screen == "label" and #normalized >= 2
            and normalized:match("^[%a' ]+$")
            and Pinyin.has_syllable(normalized) then
            pinyin_state.buffer = ""
            pinyin_state.title = picker_title
            show_pinyin_query(normalized)
            return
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
