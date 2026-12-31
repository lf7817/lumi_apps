local G = gfx.G
local WeatherData = require("lib.weather_data")

local SAVE_FILE = "save.json"
local SAVE_VERSION = 1
local CACHE_MS = 15 * 60 * 1000
local SLEEP_REFRESH_OPTIONS = {
    {seconds = 15 * 60, zh = "15分钟", en = "15 min"},
    {seconds = 30 * 60, zh = "30分钟", en = "30 min"},
    {seconds = 60 * 60, zh = "1小时", en = "1 hour"},
    {seconds = 2 * 60 * 60, zh = "2小时", en = "2 hours"},
    {seconds = 4 * 60 * 60, zh = "4小时", en = "4 hours"},
    {seconds = 6 * 60 * 60, zh = "6小时", en = "6 hours"},
}
local DEFAULT_SLEEP_REFRESH_SEC = 60 * 60
local WIFI_WAIT_MS = 60000
local SMALL_PAD = 28
local SMALL_GAP = 12
local DEFAULT_LAT = 39.9042
local DEFAULT_LON = 116.4074
local IP_LOOKUP_PROVIDERS = {
    {
        name = "ipapi-http",
        url = "http://ip-api.com/json/?fields=status,message,country,regionName,city,lat,lon,query",
    },
    {
        name = "ipsb",
        url = "https://api.ip.sb/geoip",
    },
    {
        name = "freeipapi",
        url = "https://freeipapi.com/api/json",
        follow_redirects = true,
    },
}

local C = {
    page = 238,
    paper = G.PAPER,
    surface = G.SURFACE,
    rule = G.RULE,
    hero = G.RULE,
    line = G.LINE,
    muted = G.MUTED,
    ink = G.INK,
    press = G.PRESS,
    on_dark = 221,
}

local is_zh = false

local function L(zh, en)
    if is_zh then
        return zh
    end
    return en
end

function valid_sleep_refresh(value)
    for _, option in ipairs(SLEEP_REFRESH_OPTIONS) do
        if option.seconds == value then
            return true
        end
    end
    return false
end

local lang = "zh"
if sys.lang then
    local ok, value = pcall(sys.lang)
    if ok and type(value) == "string" then
        lang = value
    end
end
is_zh = type(lang) == "string" and lang:sub(1, 2):lower() == "zh"

local S = {
    screen = "home",
    active_tab = "home",
    location = {lat = DEFAULT_LAT, lon = DEFAULT_LON},
    location_is_default = true,
    location_return = "home",
    location_error = nil,
    weather = nil,
    city = nil,
    city_source = nil,
    reverse_id = nil,
    reverse_state = "idle",
    last_reverse_at = -10000,
    save_dirty = false,
    save_dirty_at = nil,
    save_dirty_count = 0,
    storage_warning = false,
    fetch_state = "idle",
    fetch_error = nil,
    pending_id = nil,
    waiting_wifi = false,
    wifi_deadline = 0,
    editor = {
        active = "lat",
        lat = "",
        lon = "",
        error = nil,
        return_screen = "home",
    },
    search = {
        query = "",
        state = "idle",
        results = {},
        id = nil,
        error = nil,
        waiting_wifi = false,
        return_screen = "editor",
    },
    ip = {
        id = nil,
        state = "idle",
        error = nil,
        waiting_wifi = false,
        origin = nil,
        attempt = 1,
    },
    input_mode = nil,
    watch = {
        active = false,
        last_attempt_epoch = nil,
        refresh_count = 0,
        refresh_sec = DEFAULT_SLEEP_REFRESH_SEC,
    },
    hour_page = 0,
    hour_selected = 1,
    chart_mode = "line",
    day_selected = 1,
    notice = nil,
    cleaned = false,
}

local function sleep_refresh_sec()
    if valid_sleep_refresh(S.watch.refresh_sec) then
        return S.watch.refresh_sec
    end
    return DEFAULT_SLEEP_REFRESH_SEC
end

function valid_chart_mode(value)
    return value == "line" or value == "bars"
end

function chart_mode()
    if valid_chart_mode(S.chart_mode) then
        return S.chart_mode
    end
    return "line"
end

function sleep_option_label(seconds)
    for _, option in ipairs(SLEEP_REFRESH_OPTIONS) do
        if option.seconds == (seconds or sleep_refresh_sec()) then
            return L(option.zh, option.en)
        end
    end
    return L("1小时", "1 hour")
end

function sleep_interval_summary()
    local seconds = sleep_refresh_sec()
    if seconds < 3600 then
        return L(
            string.format("每 %d 分钟更新", seconds / 60),
            string.format("Every %d min", seconds / 60)
        )
    elseif seconds == 3600 then
        return L("每 1 小时更新", "Every hour")
    elseif seconds < 6 * 3600 then
        return L(
            string.format("每 %d 小时更新", seconds / 3600),
            string.format("Every %d hours", seconds / 3600)
        )
    end
    return L("每 6 小时更新", "Every 6 hours")
end

local W, H = 684, 1182
local hits = {}
local ACT = {}
local UI = {}
local cleanup_app

local function I(value)
    return math.floor((tonumber(value) or 0) + 0.5)
end

local function clamp(value, low, high)
    if value < low then
        return low
    end
    if value > high then
        return high
    end
    return value
end

local finite = WeatherData.finite
local function current_ms()
    if sys.millis then
        local ok, value = pcall(sys.millis)
        if ok and finite(value) then
            return value
        end
    end
    return 0
end

local function days_from_civil(year, month, day)
    year = math.floor(year)
    month = math.floor(month)
    day = math.floor(day)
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
    local z = math.floor(days) + 719468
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

local function local_epoch_from_sys()
    if not sys.time then
        return nil
    end
    local ok, value = pcall(sys.time)
    if not ok or type(value) ~= "table" or not value.ok then
        return nil
    end
    local year = tonumber(value.year)
    local month = tonumber(value.month)
    local day = tonumber(value.day)
    local hour = tonumber(value.hour)
    local minute = tonumber(value.min)
    local second = tonumber(value.sec)
    if not (finite(year) and finite(month) and finite(day)
        and finite(hour) and finite(minute) and finite(second)) then
        return nil
    end
    return days_from_civil(year, month, day) * 86400
        + hour * 3600 + minute * 60 + second
end

local function local_parts(epoch)
    local days = math.floor(epoch / 86400)
    local seconds = epoch - days * 86400
    local year, month, day = civil_from_days(days)
    local hour = math.floor(seconds / 3600)
    local minute = math.floor((seconds % 3600) / 60)
    local second = math.floor(seconds % 60)
    local weekday = (days + 4) % 7
    if weekday < 0 then
        weekday = weekday + 7
    end
    return {
        year = year,
        month = month,
        day = day,
        hour = hour,
        minute = minute,
        second = second,
        weekday = weekday,
    }
end

local WEEKDAYS_ZH = {"周日", "周一", "周二", "周三", "周四", "周五", "周六"}
local WEEKDAYS_EN = {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"}
local MONTHS_EN = {
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
}

local function weekday_name(index)
    if is_zh then
        return WEEKDAYS_ZH[(index % 7) + 1]
    end
    return WEEKDAYS_EN[(index % 7) + 1]
end

local function format_hm(epoch, offset)
    local parts = local_parts(epoch + (offset or 0))
    return string.format("%02d:%02d", parts.hour, parts.minute)
end

local function format_hour_label(epoch, offset, first)
    if first then
        return L("现在", "Now")
    end
    local parts = local_parts(epoch + (offset or 0))
    if is_zh then
        return string.format("%02d时", parts.hour)
    end
    return string.format("%02d:00", parts.hour)
end

local function format_day_short(epoch, offset, index)
    local parts = local_parts(epoch + (offset or 0))
    if index == 1 then
        return L("今天", "Today")
    elseif index == 2 then
        return L("明天", "Tomorrow")
    end
    return weekday_name(parts.weekday)
end

local function format_date_line(epoch, offset)
    local parts = local_parts(epoch + (offset or 0))
    if is_zh then
        return string.format(
            "%d月%d日 · %s",
            parts.month,
            parts.day,
            weekday_name(parts.weekday)
        )
    end
    return string.format(
        "%s %d · %s",
        MONTHS_EN[parts.month] or "?",
        parts.day,
        weekday_name(parts.weekday)
    )
end

local function format_coord(value, latitude)
    local hemis = latitude and { "N", "S" } or { "E", "W" }
    local absolute = math.abs(value)
    local suffix = value < 0 and hemis[2] or hemis[1]
    return string.format("%.2f°%s", absolute, suffix)
end

local function coord_pair_text(location)
    if not location then
        return ""
    end
    return format_coord(location.lat, true) .. " · "
        .. format_coord(location.lon, false)
end

local function city_display_name()
    if not S.city then
        return nil
    end
    if is_zh then
        local short = S.city:match("^(.*)市$")
        if short and #short > 0 then
            return short
        end
    end
    return S.city
end

local function location_label()
    local coords = coord_pair_text(S.location)
    local city = city_display_name()
    if city then
        return city .. " · " .. coords
    end
    if S.location_is_default then
        return L("北京（默认）", "Beijing (default)") .. " · " .. coords
    end
    return coords
end

local function location_name()
    local city = city_display_name()
    if city then
        return city
    end
    if S.location_is_default then
        return L("北京（默认）", "Beijing (default)")
    end
    return coord_pair_text(S.location)
end

local function location_source_label()
    if S.city_source == "ip" then
        return L("IP 自动定位", "IP located")
    elseif S.city_source == "geocoding" then
        return L("城市搜索", "City search")
    elseif S.location_is_default then
        return L("默认地点", "Default")
    elseif S.city_source == "osm" then
        return L("城市反查", "Reverse lookup")
    end
    return L("坐标输入", "Coordinates")
end

local function city_credit()
    if S.city_source == "ip" then
        return L("IP 定位估算 · 公共 IP 接口", "IP-based estimate · public IP service")
    elseif S.city_source == "geocoding" then
        return L("地点数据 Open-Meteo · GeoNames", "Place data Open-Meteo · GeoNames")
    elseif S.city_source == "osm" then
        return L("地点 © OpenStreetMap 贡献者", "Place © OpenStreetMap contributors")
    end
    return nil
end

local function footer_credit()
    if S.city_source == "ip" then
        return L("Open-Meteo.com · IP 定位", "Open-Meteo.com · IP lookup")
    elseif S.city_source == "geocoding" then
        return "Open-Meteo.com · GeoNames"
    elseif S.city_source == "osm" then
        return "Open-Meteo.com · © OpenStreetMap"
    end
    return L(
        "天气数据 · Open-Meteo.com · CC BY 4.0",
        "Weather data · Open-Meteo.com · CC BY 4.0"
    )
end

local function fmt_int(value)
    return string.format("%d", math.floor((tonumber(value) or 0) + 0.5))
end

local function fmt_temp(value)
    return fmt_int(value) .. "°"
end

local function fmt_short_num(value, decimals)
    if not finite(value) then
        return "--"
    end
    local factor = 10 ^ (decimals or 1)
    local rounded = math.floor(value * factor + 0.5) / factor
    local text = string.format("%." .. tostring(decimals or 1) .. "f", rounded)
    text = text:gsub("0+$", ""):gsub("%.$", "")
    return text
end

local function fmt_percent(value)
    return tostring(clamp(I(value or 0), 0, 100)) .. "%"
end

local function wind_direction_text(degrees)
    if not finite(degrees) then
        return "--"
    end
    local names_zh = {"北风", "东北风", "东风", "东南风", "南风", "西南风", "西风", "西北风"}
    local names_en = {"N", "NE", "E", "SE", "S", "SW", "W", "NW"}
    local index = math.floor(((degrees % 360) + 22.5) / 45) % 8 + 1
    if is_zh then
        return names_zh[index]
    end
    return names_en[index]
end

local weather_kind = WeatherData.weather_kind
local function weather_name(code)
    code = I(code)
    if code == 0 then
        return L("晴朗", "Clear")
    elseif code == 1 then
        return L("大部晴朗", "Mainly clear")
    elseif code == 2 then
        return L("晴间多云", "Partly cloudy")
    elseif code == 3 then
        return L("阴", "Overcast")
    elseif code == 45 then
        return L("雾", "Fog")
    elseif code == 48 then
        return L("冻雾", "Rime fog")
    elseif code == 51 then
        return L("小毛毛雨", "Light drizzle")
    elseif code == 53 then
        return L("毛毛雨", "Drizzle")
    elseif code == 55 then
        return L("浓毛毛雨", "Dense drizzle")
    elseif code == 56 or code == 57 then
        return L("冻毛毛雨", "Freezing drizzle")
    elseif code == 61 then
        return L("小雨", "Light rain")
    elseif code == 63 then
        return L("中雨", "Rain")
    elseif code == 65 then
        return L("大雨", "Heavy rain")
    elseif code == 66 or code == 67 then
        return L("冻雨", "Freezing rain")
    elseif code == 71 then
        return L("小雪", "Light snow")
    elseif code == 73 then
        return L("中雪", "Snow")
    elseif code == 75 then
        return L("大雪", "Heavy snow")
    elseif code == 77 then
        return L("米雪", "Snow grains")
    elseif code == 80 then
        return L("小阵雨", "Light showers")
    elseif code == 81 then
        return L("阵雨", "Showers")
    elseif code == 82 then
        return L("强阵雨", "Violent showers")
    elseif code == 85 then
        return L("小阵雪", "Light snow showers")
    elseif code == 86 then
        return L("阵雪", "Snow showers")
    elseif code == 95 then
        return L("雷暴", "Thunderstorm")
    elseif code == 96 then
        return L("雷暴伴小冰雹", "Thunderstorm, hail")
    elseif code == 97 then
        return L("强雷暴", "Heavy thunderstorm")
    elseif code == 99 then
        return L("雷暴伴大冰雹", "Thunderstorm, heavy hail")
    end
    return L("多云", "Cloudy")
end

local valid_location = WeatherData.valid_location
local sanitize_city = WeatherData.sanitize_city
local function parse_reverse_city(data)
    return WeatherData.parse_reverse_city(data, is_zh)
end
local validate_weather = WeatherData.validate_weather
local extract_weather = WeatherData.extract_weather

local function mark_dirty()
    if not S.save_dirty then
        S.save_dirty = true
        S.save_dirty_at = current_ms()
    end
    S.save_dirty_count = S.save_dirty_count + 1
end

local function encode_save()
    local payload = {version = SAVE_VERSION}
    if S.location then
        payload.location = {lat = S.location.lat, lon = S.location.lon}
        if S.location_is_default then
            payload.location_is_default = true
        end
    end
    if S.city then
        payload.city = S.city
        payload.city_source = S.city_source
    end
    if S.weather then
        payload.weather = S.weather
    end
    payload.sleep_refresh = sleep_refresh_sec()
    payload.chart_mode = chart_mode()
    local ok, raw = pcall(json.encode, payload)
    if not ok or type(raw) ~= "string" then
        return nil
    end
    return raw
end

local function persist()
    if not S.save_dirty then
        return true
    end
    local raw = encode_save()
    if not raw then
        S.storage_warning = true
        return false
    end
    local ok, result, err = pcall(fs.write, SAVE_FILE, raw)
    if not ok or result == false or (result == nil and err ~= nil) then
        S.storage_warning = true
        return false
    end
    S.save_dirty = false
    S.save_dirty_at = nil
    S.save_dirty_count = 0
    S.storage_warning = false
    return true
end

local function load_save()
    if not fs.read then
        return
    end
    local ok, raw = pcall(fs.read, SAVE_FILE)
    if not ok or type(raw) ~= "string" or raw == "" or #raw > 65536 then
        return
    end
    local decoded_ok, data = pcall(json.decode, raw)
    if not decoded_ok or type(data) ~= "table"
        or data.version ~= SAVE_VERSION then
        return
    end
    local location = valid_location(data.location)
    if not location then
        return
    end
    S.location_is_default = data.location_is_default == true
    local legacy_default = S.location_is_default
        and (math.abs(location.lat - DEFAULT_LAT) > 0.000001
            or math.abs(location.lon - DEFAULT_LON) > 0.000001)
    if S.location_is_default then
        S.location = {lat = DEFAULT_LAT, lon = DEFAULT_LON}
    else
        S.location = location
    end
    if legacy_default then
        return
    end
    S.city = sanitize_city(data.city)
    if S.city then
        if data.city_source == "geocoding" or data.city_source == "ip" then
            S.city_source = data.city_source
        else
            S.city_source = "osm"
        end
    end
    local weather = validate_weather(data.weather)
    if weather then
        S.weather = weather
    end
    if valid_sleep_refresh(data.sleep_refresh) then
        S.watch.refresh_sec = data.sleep_refresh
    end
    if valid_chart_mode(data.chart_mode) then
        S.chart_mode = data.chart_mode
    end
end

load_save()
if S.location then
    S.editor.lat = fmt_short_num(S.location.lat, 5)
    S.editor.lon = fmt_short_num(S.location.lon, 5)
end

local function weather_age()
    if not S.weather then
        return math.huge
    end
    local now = local_epoch_from_sys()
    if not now then
        return 0
    end
    local age = now - (S.weather.current.time + S.weather.utc_offset)
    if age < 0 then
        return 0
    end
    return age
end

local function needs_refresh()
    return S.weather == nil or weather_age() >= math.floor(CACHE_MS / 1000)
end

local function local_epoch(epoch_utc)
    return epoch_utc + S.weather.utc_offset
end

local function current_local_epoch()
    return local_epoch(S.weather.current.time)
end

local function weather_max_prob(count)
    if not S.weather then
        return 0
    end
    local best = 0
    local limit = math.min(count or 24, 24)
    for index = 1, limit do
        best = math.max(best, S.weather.hourly.prob[index] or 0)
    end
    return best
end

local function fg(value)
    if type(value) == "number" then
        return I(value)
    end
    return value
end

local function cfill(x, y, w, h, color)
    if w > 0 and h > 0 then
        gfx.fill(I(x), I(y), I(w), I(h), color)
    end
end

local function crrect(x, y, w, h, radius, color)
    if w > 0 and h > 0 then
        gfx.rrect(I(x), I(y), I(w), I(h), I(radius), color)
    end
end

local function cring(x, y, w, h, radius, stroke, color)
    if w > 0 and h > 0 then
        gfx.ring(I(x), I(y), I(w), I(h), I(radius), I(stroke), color)
    end
end

local function ccircle(cx, cy, radius, color)
    if radius > 0 then
        gfx.circle(I(cx), I(cy), I(radius), color)
    end
end

local function cline(x1, y1, x2, y2, stroke, color)
    gfx.line(I(x1), I(y1), I(x2), I(y2), I(stroke), color)
end

local function text_w(value, size, bold)
    if not gfx.text_w then
        return #tostring(value) * size * 0.6
    end
    local ok, width = pcall(gfx.text_w, tostring(value), I(size), bold == true)
    if ok and finite(width) then
        return width
    end
    return #tostring(value) * size * 0.6
end

local function ctext(x, y, value, size, bold, color, align, max_width)
    value = tostring(value or "")
    size = I(size)
    x = I(x)
    y = I(y)
    if max_width and max_width > 0 then
        gfx.text(
            x, y, value, size, bold == true, color or C.ink,
            I(align or 0), math.max(1, I(max_width))
        )
    else
        gfx.text(x, y, value, size, bold == true, color or C.ink, I(align or 0))
    end
end

local function ctext_center(cx, top, value, size, bold, color, max_width)
    ctext(cx, top, value, size, bold, color, 1, max_width)
end

local function ctemp_center(cx, top, value, size, bold, color, max_width)
    local number = fmt_temp(value):gsub("°$", "")
    local number_w = text_w(number, size, bold)
    local x = I(cx - number_w * 0.5)
    ctext(x, top, number, size, bold, color, 0, max_width)
    ctext(x + number_w, top, "°", size, bold, color, 0, max_width)
end

local function add_hit(x, y, w, h, fn)
    hits[#hits + 1] = {x = I(x), y = I(y), w = I(w), h = I(h), fn = fn}
end

local function hit_at(x, y)
    for index = #hits, 1, -1 do
        local item = hits[index]
        if x >= item.x and x <= item.x + item.w
            and y >= item.y and y <= item.y + item.h then
            return item.fn
        end
    end
    return nil
end

local function card(x, y, w, h, radius, fill, shadow)
    if shadow then
        crrect(x + 6, y + 6, w, h, radius, C.rule)
    end
    crrect(x, y, w, h, radius, fill or C.paper)
end

local function thin_card(x, y, w, h, radius, fill)
    crrect(x, y, w, h, radius, fill or C.paper)
    cring(x, y, w, h, radius, 2, C.ink)
end

local function draw_sun_icon(cx, cy, radius, color, background)
    ccircle(cx, cy, radius * 0.58, color)
    ccircle(cx, cy, radius * 0.42, background)
    local stroke = math.max(2, I(radius * 0.10))
    for index = 0, 7 do
        local angle = index * math.pi / 4
        local inner = radius * 0.78
        local outer = radius
        cline(
            cx + math.cos(angle) * inner,
            cy + math.sin(angle) * inner,
            cx + math.cos(angle) * outer,
            cy + math.sin(angle) * outer,
            stroke,
            color
        )
    end
end

local function draw_moon_icon(cx, cy, radius, color, background)
    ccircle(cx - radius * 0.08, cy, radius * 0.78, color)
    ccircle(cx + radius * 0.24, cy - radius * 0.18, radius * 0.72, background)
end

local function draw_cloud_shape(cx, cy, radius, color)
    ccircle(cx - radius * 0.42, cy + radius * 0.16, radius * 0.38, color)
    ccircle(cx - radius * 0.03, cy - radius * 0.10, radius * 0.52, color)
    ccircle(cx + radius * 0.42, cy + radius * 0.10, radius * 0.37, color)
    crrect(
        cx - radius * 0.72,
        cy + radius * 0.06,
        radius * 1.44,
        radius * 0.46,
        radius * 0.23,
        color
    )
end

local function draw_weather_icon(kind, cx, cy, radius, color, background, is_day)
    background = background or C.paper
    color = color or C.ink
    if kind == "clear" then
        if is_day == 0 then
            draw_moon_icon(cx, cy, radius, color, background)
        else
            draw_sun_icon(cx, cy, radius, color, background)
        end
        return
    elseif kind == "mostly" then
        draw_sun_icon(cx, cy + radius * 0.08, radius * 0.78, color, background)
        return
    elseif kind == "partly" then
        if is_day == 0 then
            draw_moon_icon(cx - radius * 0.32, cy - radius * 0.10, radius * 0.62, color, background)
        else
            draw_sun_icon(cx - radius * 0.32, cy - radius * 0.30, radius * 0.55, color, background)
        end
        draw_cloud_shape(cx + radius * 0.12, cy + radius * 0.22, radius * 0.72, color)
        return
    end
    draw_cloud_shape(cx, cy - radius * 0.12, radius * 0.84, color)
    local stroke = math.max(2, I(radius * 0.10))
    if kind == "fog" then
        cline(cx - radius * 0.72, cy + radius * 0.48, cx + radius * 0.72, cy + radius * 0.48, stroke, color)
        cline(cx - radius * 0.48, cy + radius * 0.70, cx + radius * 0.48, cy + radius * 0.70, stroke, color)
    elseif kind == "drizzle" then
        ccircle(cx - radius * 0.32, cy + radius * 0.54, radius * 0.055, color)
        ccircle(cx, cy + radius * 0.66, radius * 0.055, color)
        ccircle(cx + radius * 0.32, cy + radius * 0.54, radius * 0.055, color)
    elseif kind == "rain" then
        for _, shift in ipairs({-0.38, 0, 0.38}) do
            cline(
                cx + radius * shift,
                cy + radius * 0.42,
                cx + radius * (shift - 0.10),
                cy + radius * 0.76,
                stroke,
                color
            )
        end
    elseif kind == "snow" then
        ccircle(cx - radius * 0.35, cy + radius * 0.54, radius * 0.07, color)
        ccircle(cx, cy + radius * 0.70, radius * 0.07, color)
        ccircle(cx + radius * 0.35, cy + radius * 0.54, radius * 0.07, color)
    elseif kind == "thunder" then
        cline(cx + radius * 0.08, cy + radius * 0.34, cx - radius * 0.10, cy + radius * 0.58, stroke, color)
        cline(cx - radius * 0.10, cy + radius * 0.58, cx + radius * 0.12, cy + radius * 0.58, stroke, color)
        cline(cx + radius * 0.12, cy + radius * 0.58, cx - radius * 0.02, cy + radius * 0.88, stroke, color)
    end
end

local function draw_back_icon(cx, cy, radius, color)
    local stroke = math.max(2, I(radius * 0.12))
    cline(cx + radius * 0.52, cy - radius * 0.42, cx - radius * 0.30, cy, stroke, color)
    cline(cx - radius * 0.30, cy, cx + radius * 0.52, cy + radius * 0.42, stroke, color)
    cline(cx - radius * 0.18, cy, cx + radius * 0.58, cy, stroke, color)
end

local function draw_full_icon(cx, cy, radius, color)
    local stroke = math.max(2, I(radius * 0.11))
    local edge = radius * 0.72
    local arm = radius * 0.34
    cline(cx - edge, cy - edge + arm, cx - edge, cy - edge, stroke, color)
    cline(cx - edge, cy - edge, cx - edge + arm, cy - edge, stroke, color)
    cline(cx + edge - arm, cy - edge, cx + edge, cy - edge, stroke, color)
    cline(cx + edge, cy - edge, cx + edge, cy - edge + arm, stroke, color)
    cline(cx + edge, cy + edge - arm, cx + edge, cy + edge, stroke, color)
    cline(cx + edge, cy + edge, cx + edge - arm, cy + edge, stroke, color)
    cline(cx - edge + arm, cy + edge, cx - edge, cy + edge, stroke, color)
    cline(cx - edge, cy + edge, cx - edge, cy + edge - arm, stroke, color)
    cline(cx - radius * 0.34, cy - radius * 0.34, cx + radius * 0.34, cy + radius * 0.34, stroke, color)
    cline(cx + radius * 0.34, cy - radius * 0.34, cx - radius * 0.34, cy + radius * 0.34, stroke, color)
end

function UI.pin(cx, cy, scale)
    scale = scale or 1
    ccircle(cx, cy - 3 * scale, 8 * scale, C.ink)
    ccircle(cx, cy - 3 * scale, 3 * scale, C.paper)
    local stroke = math.max(2, I(2 * scale))
    cline(cx - 5 * scale, cy + 3 * scale, cx, cy + 14 * scale, stroke, C.ink)
    cline(cx + 5 * scale, cy + 3 * scale, cx, cy + 14 * scale, stroke, C.ink)
end

local function refresh_size()
    local width, height = gfx.size()
    W = I(width)
    H = I(height)
end

local function updated_hm()
    if not S.weather then
        return "--:--"
    end
    return format_hm(S.weather.current.time, S.weather.utc_offset)
end

local function next_refresh_label()
    if not S.watch.active or not finite(S.watch.last_attempt_epoch) then
        return "--:--"
    end
    local parts = local_parts(S.watch.last_attempt_epoch + sleep_refresh_sec())
    return string.format("%02d:%02d", parts.hour, parts.minute)
end

local function sleep_footer_text()
    return L(
        string.format("数据 %s · 下次 %s", updated_hm(), next_refresh_label()),
        string.format("Data %s · Next %s", updated_hm(), next_refresh_label())
    )
end

local function status_text()
    if not S.weather and S.ip.state == "loading" then
        return L("正在根据网络定位城市…", "Locating city…")
    elseif S.fetch_state == "loading" then
        return L("正在更新…", "Updating…")
    elseif S.fetch_state == "waiting_wifi" then
        return L("正在等待 Wi-Fi…", "Waiting for Wi-Fi…")
    elseif S.fetch_state == "error" or S.fetch_state == "offline" then
        if S.weather then
            return L("离线 · ", "Offline · ") .. updated_hm()
        end
        return S.fetch_error or L("网络不可用", "Network unavailable")
    end
    if S.weather then
        return updated_hm() .. L(" 更新", " updated")
    end
    return L("等待天气数据", "Waiting for weather")
end

function UI.update_stamp()
    if not S.weather then
        if S.ip.state == "loading" then
            return L("定位中…", "Locating…")
        end
        return status_text()
    end
    local parts = local_parts(current_local_epoch())
    local date
    if is_zh then
        date = string.format("%d月%d日", parts.month, parts.day)
    else
        date = string.format("%s %d", MONTHS_EN[parts.month] or "?", parts.day)
    end
    if S.fetch_state == "loading" then
        return date .. " " .. L("正在更新…", "updating…")
    elseif S.fetch_state == "waiting_wifi" then
        return date .. " " .. L("等待 Wi-Fi", "waiting Wi-Fi")
    elseif S.fetch_state == "error" or S.fetch_state == "offline" then
        return date .. " " .. L("离线", "offline")
    end
    return date .. " " .. updated_hm() .. L(" 更新", " updated")
end

local function storage_note()
    if S.storage_warning then
        return L("本机保存失败，稍后重试", "Local save failed; will retry")
    end
    return nil
end

local function update_keys()
    if not sys.keys then
        return
    end
    local left = L("退出", "Exit")
    local right = L("刷新", "Refresh")
    if S.screen == "location" then
        left = L("返回", "Back")
        right = L("定位", "Locate")
    elseif S.screen == "editor" then
        left = L("取消", "Cancel")
        right = L("保存", "Save")
    elseif S.screen == "search" then
        left = L("返回", "Back")
        right = L("重搜", "Search")
    end
    if W > H then
        pcall(sys.keys, right, left)
    else
        pcall(sys.keys, left, right)
    end
end

local function draw_settings_button(x, y, size)
    local cx = x + size * 0.5
    local cy = y + size * 0.5
    local radius = size * 0.29
    local stroke = math.max(3, I(size * 0.085))
    local points = {}
    for index = 0, 5 do
        local angle = -math.pi * 0.5 + index * math.pi / 3
        points[#points + 1] = {
            x = cx + math.cos(angle) * radius,
            y = cy + math.sin(angle) * radius,
        }
    end
    for index = 1, #points do
        local a = points[index]
        local b = points[index % #points + 1]
        cline(
            a.x,
            a.y,
            b.x,
            b.y,
            stroke,
            C.ink
        )
        ccircle(a.x, a.y, stroke * 0.5, C.ink)
    end
    local ring = radius * 0.42
    cring(cx - ring, cy - ring, ring * 2, ring * 2, ring, stroke, C.ink)
    add_hit(x, y, size, size, function()
        ACT.open_location()
    end)
end

local function draw_tabs(x, y, width, height, active)
    local labels = {
        {id = "home", text = L("现在", "Now")},
        {id = "hourly", text = L("逐时", "Hourly")},
        {id = "daily", text = L("7日", "7-day")},
    }
    local compact = height <= 48
    local gap = compact and 8 or 10
    local radius = compact and 15 or 20
    local font_size = compact and 20 or 24
    local text_top = y + (height - font_size * 1.15) * 0.5
    local tab_width = (width - gap * (#labels - 1)) / #labels
    for index, item in ipairs(labels) do
        local tx = x + (index - 1) * (tab_width + gap)
        if item.id == active then
            crrect(tx, y, tab_width, height, radius, C.ink)
            ctext_center(tx + tab_width * 0.5, text_top,
                item.text, font_size, true, C.paper, tab_width - 6)
        else
            crrect(tx, y, tab_width, height, radius, C.surface)
            ctext_center(tx + tab_width * 0.5, text_top,
                item.text, font_size, true, C.ink, tab_width - 6)
        end
        add_hit(tx, y, tab_width, height, function()
            ACT.go_screen(item.id)
        end)
    end
end

local function draw_topbar_portrait(title, subtitle, show_settings)
    local x, y = 26, 26
    local width = W - 52
    local title_size = 38
    ctext(x, y, title, title_size, true, C.ink, 0, width - 70)
    local button_size = 46
    local button_x = x + width - button_size
    if subtitle and subtitle ~= "" then
        local title_width = text_w(title, title_size, true)
        local sx = math.min(x + title_width + 12, x + width - 170)
        local max_sub = (show_settings ~= false and button_x or (x + width))
            - 12 - sx
        if max_sub > 24 then
            ctext(sx, y + 20, subtitle, 14, true, C.muted, 0, max_sub)
        end
    end
    if show_settings ~= false then
        draw_settings_button(button_x, y, button_size)
    end
end

local function draw_topbar_landscape(title, subtitle, show_settings, active)
    local x, y = 24, 24
    local width = W - 48
    local height = 56
    local title_y = y + 10
    ctext(x, title_y, title, 32, true, C.ink, 0, 300)
    local title_width = text_w(title, 32, true)
    local sub_x = x + title_width + 12
    local sub_width = 0
    if subtitle and subtitle ~= "" then
        sub_width = math.min(text_w(subtitle, 13, true), 180)
        ctext(sub_x, title_y + 15, subtitle, 13, true, C.muted, 0, 180)
    end
    local brand_right = sub_x + sub_width

    local tabs_width = 336
    local gear_size = show_settings == false and 0 or 40
    local gear_x = x + width - gear_size
    local tabs_x = gear_x - (gear_size > 0 and 18 or 0) - tabs_width
    draw_tabs(tabs_x, y + 6, tabs_width, 44, active or "home")
    if show_settings ~= false then
        draw_settings_button(gear_x, y + 8, gear_size)
    end

    local loc_x = brand_right + 24
    local loc_right = tabs_x - 18
    if loc_right > loc_x + 80 then
        UI.pin(loc_x + 9, y + height * 0.5 - 1, 0.78)
        ctext(
            loc_x + 25,
            y + (height - 19 * 1.15) * 0.5,
            location_label(),
            19,
            true,
            C.ink,
            0,
            loc_right - loc_x - 25
        )
        add_hit(loc_x - 6, y, loc_right - loc_x + 6, height, function()
            ACT.open_location()
        end)
    end
end

local function draw_location_row(x, y, width, height)
    local pin_x = x + 12
    local pin_y = y + height * 0.5 - 1
    UI.pin(pin_x, pin_y, 1)
    ctext(x + 30, y + (height - 20 * 1.15) * 0.5,
        location_label(), 20, true, C.ink, 0, width - 40)
    add_hit(x, y, width, height, function()
        ACT.open_location()
    end)
end

local function draw_footer(y, left_text, right_text)
    local landscape = W > H
    local pad = landscape and 24 or 26
    local size = landscape and 15 or 16
    local default_left = left_text or footer_credit()
    if S.watch.active and right_text == nil then
        right_text = sleep_footer_text()
    end
    ctext(
        pad,
        y,
        default_left,
        size,
        true,
        C.muted,
        0,
        (W - pad * 2) * 0.58
    )
    ctext(
        W - pad,
        y,
        right_text or status_text(),
        size,
        true,
        C.ink,
        2,
        (W - pad * 2) * 0.40
    )
end

local PORTRAIT_PAD = 26

local function draw_portrait_chrome(title, subtitle, active)
    draw_topbar_portrait(title, subtitle, true)
    local y = 26 + 62 + 8
    draw_location_row(PORTRAIT_PAD, y, W - PORTRAIT_PAD * 2, 38)
    y = y + 38 + 14
    draw_tabs(PORTRAIT_PAD, y, W - PORTRAIT_PAD * 2, 56, active)
    return y + 56
end

local function current_parts()
    return local_parts(current_local_epoch())
end

local function hourly_is_day(index)
    if not S.weather then
        return 1
    end
    local parts = local_parts(local_epoch(S.weather.hourly.time[index]))
    if parts.hour >= 6 and parts.hour < 19 then
        return 1
    end
    return 0
end

local function hero_today_range()
    if not S.weather then
        return "--", "--"
    end
    return fmt_temp(S.weather.daily.tmax[1]), fmt_temp(S.weather.daily.tmin[1])
end

local function current_wind_text()
    if not S.weather then
        return "--"
    end
    return wind_direction_text(S.weather.current.wind_dir)
        .. " · " .. fmt_short_num(S.weather.current.wind, 1) .. " m/s"
end

function draw_value_unit_center(cx, y, value, unit, value_size, unit_size, color, unit_color, max_width)
    local value_w = text_w(value, value_size, true)
    local unit_w = (unit and unit ~= "") and text_w(unit, unit_size, true) or 0
    local gap = unit_w > 0 and 4 or 0
    local left = cx - (value_w + gap + unit_w) * 0.5
    ctext(left, y, value, value_size, true, color, 0, max_width or (value_w + 12))
    if unit_w > 0 then
        ctext(
            left + value_w + gap,
            y + I(value_size * 0.48),
            unit,
            unit_size,
            true,
            unit_color or color,
            0,
            unit_w + 12
        )
    end
end

local function draw_metric_card(x, y, width, height, label, value, unit, sub)
    local compact = height <= 120
    local label_size = compact and 15 or 16
    local value_size = compact and 38 or 46
    local unit_size = compact and 18 or 21
    local sub_size = compact and 14 or 16
    crrect(x, y, width, height, compact and 22 or 24, C.surface)
    ctext_center(
        x + width * 0.5,
        y + (compact and 14 or 16),
        label,
        label_size,
        true,
        C.muted,
        width - 20
    )
    draw_value_unit_center(
        x + width * 0.5,
        y + (compact and 41 or 47),
        value,
        unit,
        value_size,
        unit_size,
        C.ink,
        C.muted,
        width - 20
    )
    ctext_center(
        x + width * 0.5,
        y + height - (compact and 28 or 34),
        sub,
        sub_size,
        true,
        C.muted,
        width - 20
    )
end

function draw_mini_hour(cell_x, cell_y, cell_w, cell_h, index, compact)
    local selected = index == 1
    if selected then
        crrect(cell_x, cell_y, cell_w, cell_h, compact and 15 or 18, C.surface)
    end
    local fg = C.ink
    local bg = selected and C.surface or C.paper
    local time_color = selected and C.ink or C.muted
    local time_size = compact and 15 or 17
    local icon_box = compact and 30 or 38
    local temp_size = compact and 27 or 32
    local rain_size = compact and 14 or 16
    local gap1 = compact and 7 or 12
    local gap2 = compact and 5 or 8
    local gap3 = compact and 4 or 7
    local block_h = time_size + gap1 + icon_box + gap2 + temp_size + gap3 + rain_size
    local top = cell_y + math.max(2, (cell_h - block_h) * 0.5)
    local cx = cell_x + cell_w * 0.5
    ctext_center(
        cx,
        top,
        format_hour_label(S.weather.hourly.time[index], S.weather.utc_offset, index == 1),
        time_size,
        true,
        time_color,
        cell_w - 2
    )
    local icon_top = top + time_size + gap1
    draw_weather_icon(
        weather_kind(S.weather.hourly.code[index]),
        cx,
        icon_top + icon_box * 0.5,
        icon_box * 0.46,
        fg,
        bg,
        hourly_is_day(index)
    )
    local temp_top = icon_top + icon_box + gap2
    ctemp_center(cx, temp_top, S.weather.hourly.temp[index], temp_size, true, fg, cell_w - 2)
    ctext_center(
        cx,
        temp_top + temp_size + gap3,
        fmt_percent(S.weather.hourly.prob[index]),
        rain_size,
        true,
        C.muted,
        cell_w - 2
    )
end

local function draw_hourly_preview(x, y, width, height)
    crrect(x, y, width, height, 26, C.paper)
    ctext(x + 18, y + 18, L("未来 6 小时", "Next 6 hours"), 26, true, C.ink, 0, width * 0.55)
    ctext(
        x + width - 18,
        y + 22,
        L("降水概率 · 点按看 24 小时", "Rain chance · Tap for 24h"),
        16,
        true,
        C.muted,
        2,
        width * 0.40
    )
    local cells_y = y + 58
    local cells_h = math.max(100, height - 58 - 16)
    local gap = 7
    local cell_w = (width - 36 - gap * 5) / 6
    for index = 1, 6 do
        draw_mini_hour(
            x + 18 + (index - 1) * (cell_w + gap),
            cells_y,
            cell_w,
            cells_h,
            index,
            false
        )
    end
    add_hit(x, y, width, height, function()
        ACT.go_screen("hourly")
    end)
end

function draw_hourly_preview_landscape(x, y, width, height)
    crrect(x, y, width, height, 24, C.paper)
    ctext(x + 16, y + 14, L("未来 6 小时", "Next 6 hours"), 22, true, C.ink, 0, width * 0.55)
    ctext(
        x + width - 16,
        y + 18,
        L("降水概率 · 点按看 24 小时", "Rain chance · Tap for 24h"),
        14,
        true,
        C.muted,
        2,
        width * 0.40
    )
    local cells_y = y + 46
    local cells_h = math.max(72, height - 46 - 12)
    local gap = 6
    local cell_w = (width - 32 - gap * 5) / 6
    for index = 1, 6 do
        draw_mini_hour(
            x + 16 + (index - 1) * (cell_w + gap),
            cells_y,
            cell_w,
            cells_h,
            index,
            true
        )
    end
    add_hit(x, y, width, height, function()
        ACT.go_screen("hourly")
    end)
end

local function draw_hero_portrait(x, y, width, height)
    crrect(x, y, width, height, 28, C.hero)
    local current = S.weather.current
    ctext(x + 40, y + 24, format_date_line(current.time, S.weather.utc_offset),
        22, true, C.muted, 0, width * 0.62)
    local number = fmt_temp(current.temp):gsub("°$", "")
    ctext(x + 40, y + 72, number, 156, true, C.ink, 0, width * 0.56)
    local number_w = text_w(number, 156, true)
    ctext(x + 40 + number_w + 2, y + 68, "°", 80, true, C.ink, 0, 100)
    local condition = weather_name(current.code)
    local condition_size = 32
    local condition_w = 32 + text_w(condition, condition_size, true)
        + math.max(2, I(condition_size * 0.15))
    local condition_x = math.min(
        x + width - 40 - condition_w,
        x + width - 90 - condition_w * 0.5
    )
    draw_detail_pill(
        condition_x,
        y + 205,
        condition,
        condition_size,
        C.ink,
        C.paper,
        nil,
        0,
        16,
        6
    )
    local hi, low = hero_today_range()
    ctext(
        x + 40,
        y + 247,
        L("最高 ", "High ") .. hi .. L(" · 最低 ", " · Low ") .. low,
        24,
        true,
        C.muted,
        0,
        width * 0.56
    )
    draw_weather_icon(
        weather_kind(current.code),
        x + width - 40 - 50,
        y + 66 + 50,
        50,
        C.ink,
        C.hero,
        current.is_day >= 1 and 1 or 0
    )
    local feels_text = L("体感 ", "Feels ") .. fmt_temp(current.feels)
    local pill_h = 34
    local pill_w = math.min(width * 0.42, math.ceil(text_w(feels_text, 18, true)) + 32)
    local pill_x = x + width - 40 - pill_w
    local pill_y = y + 243
    crrect(pill_x, pill_y, pill_w, pill_h, 17, C.surface)
    ctext_center(
        pill_x + pill_w * 0.5,
        pill_y + (pill_h - 18 * 1.15) * 0.5,
        feels_text,
        18,
        true,
        C.ink,
        pill_w - 10
    )
end

local function draw_home_metrics(x, y, width)
    local gap = 14
    local card_w = (width - gap) / 2
    local card_h = 156
    local current = S.weather.current
    draw_metric_card(
        x, y, card_w, card_h,
        L("降水", "RAIN"),
        fmt_int(weather_max_prob(24)),
        "%",
        L("未来 24 小时最高", "Highest in 24 hours")
    )
    draw_metric_card(
        x + card_w + gap, y, card_w, card_h,
        L("湿度", "HUMIDITY"),
        fmt_int(current.humidity),
        "%",
        L("相对湿度", "Relative humidity")
    )
    draw_metric_card(
        x, y + card_h + gap, card_w, card_h,
        L("风", "WIND"),
        fmt_short_num(current.wind, 1),
        "m/s",
        wind_direction_text(current.wind_dir) .. L(" · 10 米高处", " · at 10 m")
    )
    draw_metric_card(
        x + card_w + gap, y + card_h + gap, card_w, card_h,
        L("紫外线", "UV INDEX"),
        fmt_short_num(S.weather.daily.uv[1], 1),
        "UV",
        L("今日最高", "Today's maximum")
    )
    return card_h * 2 + gap
end

local function draw_empty_content(x, y, width, height)
    local landscape = W > H
    crrect(x, y, width, height, landscape and 26 or 28, C.paper)
    local pad = landscape and 24 or 28
    local title = L("还没有天气数据", "No weather data yet")
    local message = status_text()
    if S.fetch_state == "idle" and S.ip.state ~= "loading" then
        message = L("正在准备天气请求…", "Preparing weather request…")
    end
    ctext(x + pad, y + pad, title, landscape and 32 or 38, true, C.ink, 0, width - pad * 2)
    ctext(x + pad, y + pad + (landscape and 50 or 56), message,
        landscape and 22 or 23, true, C.muted, 0, width - pad * 2)
    ctext(
        x + pad,
        y + pad + (landscape and 92 or 104),
        location_label() .. " · Open-Meteo.com",
        landscape and 17 or 18,
        true,
        C.muted,
        0,
        width - pad * 2
    )
    if S.storage_warning then
        ctext(
            x + pad,
            y + pad + (landscape and 128 or 140),
            storage_note(),
            17,
            true,
            C.muted,
            0,
            width - pad * 2
        )
    end
    local button_h = 68
    local gap = 12
    if landscape then
        local button_w = math.min(250, (width - pad * 2 - gap) / 2)
        local by = y + height - button_h - 24
        crrect(x + pad, by, button_w, button_h, 20, C.ink)
        ctext_center(x + pad + button_w * 0.5, by + (button_h - 24 * 1.15) * 0.5,
            L("重试刷新", "Retry"), 24, true, C.paper, button_w - 12)
        add_hit(x + pad, by, button_w, button_h, function()
            ACT.manual_refresh()
        end)
        crrect(x + pad + button_w + gap, by, button_w, button_h, 20, C.surface)
        ctext_center(x + pad + button_w + gap + button_w * 0.5,
            by + (button_h - 21 * 1.15) * 0.5,
            L("打开 Wi-Fi 设置", "Open Wi-Fi settings"), 21, true, C.ink, button_w - 12)
        add_hit(x + pad + button_w + gap, by, button_w, button_h, function()
            ACT.open_wifi_settings()
        end)
    else
        local button_w = width - pad * 2
        local by = y + height - button_h * 2 - gap - 22
        crrect(x + pad, by, button_w, button_h, 22, C.ink)
        ctext_center(x + width * 0.5, by + (button_h - 25 * 1.15) * 0.5,
            L("重试刷新", "Retry"), 25, true, C.paper, button_w - 24)
        add_hit(x + pad, by, button_w, button_h, function()
            ACT.manual_refresh()
        end)
        crrect(x + pad, by + button_h + gap, button_w, button_h, 22, C.surface)
        ctext_center(x + width * 0.5,
            by + button_h + gap + (button_h - 23 * 1.15) * 0.5,
            L("打开 Wi-Fi 设置", "Open Wi-Fi settings"), 23, true, C.ink, button_w - 24)
        add_hit(x + pad, by + button_h + gap, button_w, button_h, function()
            ACT.open_wifi_settings()
        end)
    end
end

local function draw_home_portrait()
    local pad = PORTRAIT_PAD
    local width = W - pad * 2
    draw_topbar_portrait(L("天气简报", "Weather Brief"), "WEATHER BRIEF", true)
    local y = 26 + 62 + 8
    draw_location_row(pad, y, width, 38)
    y = y + 38 + 14
    draw_tabs(pad, y, width, 56, "home")
    y = y + 56
    local footer_y = H - 40
    if not S.weather then
        local empty_y = y + 16
        draw_empty_content(pad, empty_y, width, math.max(220, footer_y - 12 - empty_y))
        draw_footer(footer_y)
        return
    end
    y = y + 16
    draw_hero_portrait(pad, y, width, 286)
    y = y + 286 + 14
    local metrics_h = draw_home_metrics(pad, y, width)
    y = y + metrics_h + 14
    draw_hourly_preview(pad, y, width, math.max(210, footer_y - 12 - y))
    draw_footer(footer_y)
end

local function draw_home_landscape()
    local pad = 24
    draw_topbar_landscape(L("天气简报", "Weather Brief"), "WEATHER BRIEF", true, "home")
    local content_top = 24 + 56 + 16
    local footer_y = H - 37
    local content_bottom = footer_y - 10
    local main_y = content_top
    local main_h = content_bottom - content_top
    local left_w = 326
    local right_x = pad + left_w + 16
    local right_w = W - pad - right_x
    if not S.weather then
        local hero_x = pad
        local hero_y = main_y
        local hero_h = main_h
        crrect(hero_x, hero_y, left_w, hero_h, 28, C.paper)
        ctext(hero_x + 24, hero_y + 24, location_label(), 22, true, C.ink, 0, left_w - 48)
        ctext(hero_x + 24, hero_y + 88, L("输入坐标后", "After entering"), 30, true, C.muted, 0, left_w - 48)
        ctext(hero_x + 24, hero_y + 128, L("这里会显示天气", "weather appears here"), 24, true, C.muted, 0, left_w - 48)
        draw_empty_content(right_x, main_y, right_w, main_h)
        draw_footer(footer_y)
        return
    end
    local hero_x, hero_y, hero_h = pad, main_y, main_h
    crrect(hero_x, hero_y, left_w, hero_h, 26, C.hero)
    local current = S.weather.current
    ctext_center(hero_x + left_w * 0.5, hero_y + 18,
        format_date_line(current.time, S.weather.utc_offset),
        19, true, C.muted, left_w - 44)
    local feels_text = L("体感 ", "Feels ") .. fmt_temp(current.feels)
    local feel_h = 33
    local feel_w = math.ceil(text_w(feels_text, 17, true)) + 28
    local feel_x = hero_x + left_w - 20 - feel_w
    local feel_y = hero_y + hero_h - 18 - feel_h
    local feel_center_y = feel_y + feel_h * 0.5
    local date_h = math.ceil(19 * 1.15)
    local row_gap = 12
    local main_top = hero_y + 18 + date_h + row_gap
    local main_center_y = (main_top + feel_y - row_gap) * 0.5

    local number = fmt_temp(current.temp):gsub("°$", "")
    local available_w = left_w - 44
    local temp_size = 158
    local degree_size = 82
    local number_w = text_w(number, temp_size, true)
    local wanted_w = number_w + 2 + degree_size * 0.35
    if wanted_w > available_w then
        temp_size = math.max(90, math.floor(temp_size * available_w / wanted_w))
        degree_size = math.max(48, math.floor(82 * temp_size / 158))
        number_w = text_w(number, temp_size, true)
    end
    local temp_h = math.ceil(temp_size * 1.15)

    local condition = weather_name(current.code)
    local condition_size = 28
    local condition_w = 26 + text_w(condition, condition_size, true)
        + math.max(2, I(condition_size * 0.15))
    local condition_h = math.ceil(condition_size * 1.15) + 14
    local icon_size = 98
    local icon_gap = 18
    local main_gap = 12
    local stack_h = temp_h + main_gap + icon_size + icon_gap + condition_h
    local stack_top = math.floor(main_center_y - stack_h * 0.5)
    local temp_w = number_w + 2 + degree_size * 0.35
    local temp_x = hero_x + (left_w - temp_w) * 0.5
    ctext(temp_x, stack_top, number, temp_size, true, C.ink, 0, available_w)
    ctext(temp_x + number_w + 2, stack_top - 4, "°",
        degree_size, true, C.ink, 0, 90)

    local icon_top = stack_top + temp_h + main_gap
    local icon_cx = hero_x + left_w * 0.5
    draw_weather_icon(
        weather_kind(current.code),
        icon_cx,
        icon_top + icon_size * 0.5,
        icon_size * 0.5,
        C.ink,
        C.hero,
        current.is_day >= 1 and 1 or 0
    )
    local condition_x = math.min(
        hero_x + (left_w - condition_w) * 0.5,
        hero_x + left_w - 22 - condition_w
    )
    draw_detail_pill(
        condition_x,
        icon_top + icon_size + icon_gap + condition_h * 0.5,
        condition,
        condition_size,
        C.ink,
        C.paper,
        nil,
        0,
        13,
        7
    )

    local hi, low = hero_today_range()
    ctext(
        hero_x + 22,
        feel_center_y - 21 * 0.575,
        L("最高 ", "High ") .. hi .. L(" · 最低 ", "Low ") .. low,
        21,
        true,
        C.muted,
        0,
        math.max(20, feel_x - 10 - (hero_x + 22))
    )
    crrect(feel_x, feel_y, feel_w, feel_h, 16, C.surface)
    ctext_center(feel_x + feel_w * 0.5, feel_y + (feel_h - 17 * 1.15) * 0.5,
        feels_text, 17, true, C.ink, feel_w - 8)

    local metrics_y = content_top
    local metrics_total = 226
    local card_h = (metrics_total - 12) / 2
    local gap = 12
    local card_w = (right_w - gap) / 2
    draw_metric_card(
        right_x, metrics_y, card_w, card_h,
        L("降水", "RAIN"), fmt_int(weather_max_prob(24)), "%",
        L("未来 24 小时最高", "24-hour maximum")
    )
    draw_metric_card(
        right_x + card_w + gap, metrics_y, card_w, card_h,
        L("湿度", "HUMIDITY"), fmt_int(current.humidity), "%",
        L("相对湿度", "Relative humidity")
    )
    draw_metric_card(
        right_x, metrics_y + card_h + gap, card_w, card_h,
        L("风", "WIND"), fmt_short_num(current.wind, 1), "m/s",
        wind_direction_text(current.wind_dir) .. L(" · 10 米高处", " · at 10 m")
    )
    draw_metric_card(
        right_x + card_w + gap, metrics_y + card_h + gap, card_w, card_h,
        L("紫外线", "UV INDEX"), fmt_short_num(S.weather.daily.uv[1], 1), "UV",
        L("今日最高", "Today's maximum")
    )
    local hourly_y = metrics_y + metrics_total + 12
    draw_hourly_preview_landscape(
        right_x,
        hourly_y,
        right_w,
        math.max(150, content_bottom - hourly_y)
    )
    draw_footer(footer_y)
end

local function draw_home()
    if W > H then
        draw_home_landscape()
    else
        draw_home_portrait()
    end
end

local function parse_coord_text(value, latitude)
    local source = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if source == "" then
        return nil, L("请输入数值", "Enter a value")
    end
    local sign = ""
    local first = source:sub(1, 1)
    if first == "-" or first == "+" then
        sign = first == "-" and "-" or ""
        source = source:sub(2)
    end
    if source == "" then
        return nil, L("请输入数值", "Enter a value")
    end
    local digits_ok = source:match("^%d+$")
        or source:match("^%d+%.%d+$")
        or source:match("^%d+%.$")
        or source:match("^%.%d+$")
    if not digits_ok then
        return nil, L("只能输入数字、小数点和负号", "Use digits, dot and minus")
    end
    local numeric = tonumber(sign .. source)
    if not finite(numeric) then
        return nil, L("数值无效", "Invalid number")
    end
    local limit = latitude and 90 or 180
    if numeric < -limit or numeric > limit then
        return nil, L(
            latitude and "纬度范围是 -90 到 90" or "经度范围是 -180 到 180",
            latitude and "Latitude must be -90 to 90" or "Longitude must be -180 to 180"
        )
    end
    return numeric, nil
end

local function editor_values()
    local lat, lat_error = parse_coord_text(S.editor.lat, true)
    local lon, lon_error = parse_coord_text(S.editor.lon, false)
    if lat_error then
        return nil, nil, lat_error
    elseif lon_error then
        return nil, nil, lon_error
    end
    return lat, lon, nil
end

local function editor_preview()
    local lat, lon = editor_values()
    if lat == nil or lon == nil then
        return L("输入有效的纬度与经度", "Enter a valid latitude and longitude")
    end
    return format_coord(lat, true) .. " · " .. format_coord(lon, false)
end

local function draw_coord_field(x, y, width, height, field, label, value, hint, active)
    if active then
        crrect(x, y, width, height, 16, C.ink)
    else
        crrect(x, y, width, height, 16, C.paper)
        cring(x, y, width, height, 16, 2, C.ink)
    end
    local fg = active and C.paper or C.ink
    local muted = active and C.rule or C.muted
    ctext(x + 14, y + 10, label, 16, true, muted, 0, width - 28)
    ctext(x + 14, y + 34, value ~= "" and value or "--", 44, true, fg, 0, width - 28)
    ctext(x + 14, y + height - 27, hint, 16, true, muted, 0, width - 28)
    add_hit(x, y, width, height, function()
        ACT.editor_field(field)
    end)
end

local function draw_editor_result(x, y, width, height)
    thin_card(x, y, width, height, 20, C.surface)
    ctext(x + 16, y + 10, L("格式检查", "CHECK"), 14, true, C.muted, 0, width - 32)
    if S.editor.error then
        ctext(x + 16, y + 34, S.editor.error, 22, true, C.ink, 0, width - 140)
        ctext(x + width - 16, y + 38, L("需要修改", "Fix input"), 20, true, C.ink, 2, 112)
    else
        ctext(x + 16, y + 34, editor_preview(), 22, true, C.ink, 0, width - 140)
        ctext(x + width - 16, y + 38, L("可以获取", "Ready"), 20, true, C.ink, 2, 112)
    end
    if S.storage_warning then
        ctext(x + 16, y + height - 28, storage_note(), 14, true, C.muted, 0, width - 32)
    end
end

local function draw_keypad_key(x, y, width, height, label, word, dark, fn)
    if dark then
        crrect(x + 4, y + 4, width, height, 18, C.rule)
        crrect(x, y, width, height, 18, C.ink)
        ctext_center(x + width * 0.5, y + (height - 24 * 1.15) * 0.5,
            label, 24, true, C.paper, width - 12)
    else
        crrect(x + 4, y + 4, width, height, 18, C.surface)
        crrect(x, y, width, height, 18, C.paper)
        cring(x, y, width, height, 18, 2, C.ink)
        local size = word and 24 or 50
        ctext_center(x + width * 0.5, y + (height - size * 1.15) * 0.5,
            label, size, true, C.ink, width - 12)
    end
    add_hit(x, y, width, height, fn)
end

local function draw_keypad_panel(x, y, width, height)
    thin_card(x, y, width, height, 20, C.paper)
    local padding = 18
    local gap = 12
    local key_w = (width - padding * 2 - gap * 3) / 4
    local key_h = (height - padding * 2 - gap * 3) / 4
    local rows = {
        {"1", "2", "3", L("退格", "Del")},
        {"4", "5", "6", "-"},
        {"7", "8", "9", "."},
    }
    for row_index, row in ipairs(rows) do
        for column = 1, 4 do
            local label = row[column]
            local key_x = x + padding + (column - 1) * (key_w + gap)
            local key_y = y + padding + (row_index - 1) * (key_h + gap)
            local word = label == L("退格", "Del") or label == "-" or label == "."
            draw_keypad_key(
                key_x, key_y, key_w, key_h, label, word,
                label == L("退格", "Del"),
                function()
                    ACT.editor_key(label)
                end
            )
        end
    end
    local row_y = y + padding + 3 * (key_h + gap)
    draw_keypad_key(
        x + padding,
        row_y,
        key_w,
        key_h,
        L("清空", "Clear"),
        true,
        false,
        function()
            ACT.editor_key("clear")
        end
    )
    draw_keypad_key(
        x + padding + key_w + gap,
        row_y,
        key_w,
        key_h,
        "0",
        false,
        false,
        function()
            ACT.editor_key("0")
        end
    )
    local next_x = x + padding + 2 * (key_w + gap)
    local next_w = key_w * 2 + gap
    draw_keypad_key(
        next_x,
        row_y,
        next_w,
        key_h,
        S.editor.active == "lat" and L("下一项 →", "Next →") or L("回到纬度", "Latitude"),
        true,
        true,
        function()
            ACT.editor_key("next")
        end
    )
end

local function draw_action_button(x, y, width, height, label, dark, fn)
    if dark then
        crrect(x + 5, y + 5, width, height, 20, C.rule)
        crrect(x, y, width, height, 20, C.ink)
        ctext_center(
            x + width * 0.5,
            y + (height - 22 * 1.15) * 0.5,
            label,
            22,
            true,
            C.paper,
            width - 16
        )
    else
        thin_card(x, y, width, height, 20, C.paper)
        ctext_center(
            x + width * 0.5,
            y + (height - 22 * 1.15) * 0.5,
            label,
            22,
            true,
            C.ink,
            width - 16
        )
    end
    add_hit(x, y, width, height, fn)
end

local function draw_editor_portrait()
    local pad = 28
    local width = W - pad * 2
    local y = 24
    ctext(pad, y, L("输入经纬度", "Enter coordinates"), 36, true, C.ink, 0, width * 0.55)
    ctext(W - pad, y + 14, L("WGS84 · 南纬 / 西经用负号", "WGS84 · use minus for S/W"),
        17, true, C.muted, 2, width * 0.42)
    cline(pad, y + 56, W - pad, y + 56, 1, C.rule)
    y = y + 70
    draw_action_button(
        pad,
        y,
        width,
        56,
        L("搜索城市", "Search city"),
        false,
        function()
            ACT.open_city_search()
        end
    )
    y = y + 56 + 12

    thin_card(pad, y, width, 190, 20, C.paper)
    local field_w = (width - 36) / 2
    draw_coord_field(
        pad + 14, y + 14, field_w, 122, "lat",
        L("纬度 LAT", "LATITUDE"), S.editor.lat, "-90 … 90",
        S.editor.active == "lat"
    )
    draw_coord_field(
        pad + 22 + field_w, y + 14, field_w, 122, "lon",
        L("经度 LON", "LONGITUDE"), S.editor.lon, "-180 … 180",
        S.editor.active == "lon"
    )
    ctext(pad + 16, y + 152, L("保存后显示为", "Formatted as"), 17, true, C.muted, 0, field_w)
    ctext(W - pad - 16, y + 148, editor_preview(), 20, true, C.ink, 2, width - field_w - 40)
    y = y + 190 + 12

    draw_keypad_panel(pad, y, width, 500)
    y = y + 500 + 12
    draw_editor_result(pad, y, width, 108)
    y = y + 108 + 12

    crrect(pad + 6, y + 6, width, 80, 24, C.rule)
    crrect(pad, y, width, 80, 24, C.ink)
    ctext_center(pad + width * 0.5, y + 24,
        L("保存并更新天气", "Save and update weather"), 28, true, C.paper, width - 30)
    add_hit(pad, y, width, 80, function()
        ACT.editor_save()
    end)
    ctext(pad, H - 38, L("坐标只保存在本机", "Coordinates stay on this device"),
        14, true, C.muted, 0, width * 0.55)
    ctext(W - pad, H - 38, "Open-Meteo.com", 14, true, C.muted, 2, width * 0.40)
end

local function draw_editor_landscape()
    local pad = 24
    local y = 18
    ctext(pad, y, L("输入经纬度", "Enter coordinates"), 36, true, C.ink, 0, 310)
    draw_action_button(
        W - pad - 230,
        y + 2,
        230,
        48,
        L("搜索城市", "Search city"),
        false,
        function()
            ACT.open_city_search()
        end
    )
    local content_y = y + 64
    local left_w = 420
    local right_x = pad + left_w + 24
    local right_w = W - right_x - pad

    thin_card(pad, content_y, left_w, 190, 20, C.paper)
    local field_w = (left_w - 36) / 2
    draw_coord_field(
        pad + 12, content_y + 12, field_w, 122, "lat",
        L("纬度 LAT", "LATITUDE"), S.editor.lat, "-90 … 90",
        S.editor.active == "lat"
    )
    draw_coord_field(
        pad + 24 + field_w, content_y + 12, field_w, 122, "lon",
        L("经度 LON", "LONGITUDE"), S.editor.lon, "-180 … 180",
        S.editor.active == "lon"
    )
    ctext(pad + 14, content_y + 152, L("保存后显示为", "Formatted as"), 15, true, C.muted, 0, 120)
    ctext(pad + left_w - 14, content_y + 148, editor_preview(), 19, true, C.ink, 2, left_w - 180)

    local result_y = content_y + 204
    draw_editor_result(pad, result_y, left_w, 96)
    local button_y = result_y + 112
    crrect(pad + 6, button_y + 6, left_w, 76, 24, C.rule)
    crrect(pad, button_y, left_w, 76, 24, C.ink)
    ctext_center(pad + left_w * 0.5, button_y + 22,
        L("保存并更新天气", "Save and update weather"), 27, true, C.paper, left_w - 28)
    add_hit(pad, button_y, left_w, 76, function()
        ACT.editor_save()
    end)
    ctext(
        pad,
        math.min(button_y + 104, H - 38),
        L("坐标只保存在本机 · Open-Meteo.com", "Coordinates stay on this device · Open-Meteo.com"),
        14,
        true,
        C.muted,
        0,
        left_w
    )
    draw_keypad_panel(right_x, content_y, right_w, H - content_y - 44)
end

local function draw_editor()
    if W > H then
        draw_editor_landscape()
    else
        draw_editor_portrait()
    end
end

local function ip_action_text()
    if S.ip.state == "loading" then
        return L("正在定位当前城市…", "Locating current city…"),
            L("正在查询网络位置", "Checking your network location")
    elseif S.ip.state == "error" then
        return L("重新自动定位", "Try IP location again"),
            S.ip.error
                or L("IP 定位失败，可搜索城市或输入经纬度",
                    "IP lookup failed; search or enter coordinates")
    end
    if S.location_error then
        return L("自动定位当前城市", "Locate from network"), S.location_error
    end
    return L("自动定位当前城市", "Locate from network"),
        L("根据网络 IP 估算 · 可能受 VPN 或代理影响",
            "Estimated from IP · VPN may affect accuracy")
end

function draw_back_pill(right, y, height)
    local label = "‹ " .. L("返回", "Back")
    local size = height >= 46 and 21 or 19
    local width = math.min(170, math.ceil(text_w(label, size, true)) + 34)
    local x = right - width
    crrect(x, y, width, height, height * 0.5, C.surface)
    ctext_center(
        x + width * 0.5,
        y + (height - size * 1.15) * 0.5,
        label,
        size,
        true,
        C.ink,
        width - 10
    )
    add_hit(x, y, width, height, function()
        ACT.location_cancel()
    end)
end

function draw_settings_city_card(x, y, width, height, compact)
    crrect(x, y, width, height, compact and 24 or 28, C.surface)
    local pad = compact and 20 or 24
    local label_size = compact and 16 or 17
    ctext(
        x + pad,
        y + (compact and 18 or 21),
        L("当前地点", "CURRENT LOCATION"),
        label_size,
        true,
        C.muted,
        0,
        width * 0.52
    )
    local source = location_source_label()
    local pill_size = compact and 15 or 16
    local pill_pad = compact and 12 or 14
    local pill_h = compact and 30 or 32
    local pill_w = math.min(
        width * 0.42,
        math.ceil(text_w(source, pill_size, true)) + pill_pad * 2
    )
    local pill_x = x + width - (compact and 16 or 20) - pill_w
    local pill_y = y + (compact and 14 or 18)
    crrect(pill_x, pill_y, pill_w, pill_h, pill_h * 0.5, C.paper)
    ctext_center(
        pill_x + pill_w * 0.5,
        pill_y + (pill_h - pill_size * 1.15) * 0.5,
        source,
        pill_size,
        true,
        C.ink,
        pill_w - 8
    )
    local name_size = compact and 48 or 56
    local name_y = y + (compact and 46 or 50)
    local city_name = location_name()
    if not city_display_name() and not S.location_is_default then
        city_name = L("自定义位置", "Custom location")
    end
    ctext(x + pad, name_y, city_name, name_size, true, C.ink, 0, width - pad * 2)
    local coords_size = compact and 21 or 23
    local coords_y = name_y + name_size + (compact and 8 or 10)
    ctext(
        x + pad,
        coords_y,
        coord_pair_text(S.location),
        coords_size,
        true,
        C.muted,
        0,
        width - pad * 2
    )
end

function draw_settings_locate_card(x, y, width, height, compact)
    crrect(x, y, width, height, compact and 22 or 26, C.ink)
    local title, subtitle = ip_action_text()
    local title_size = compact and 28 or 31
    local sub_size = compact and 16 or 17
    local title_h = math.ceil(title_size * 1.15)
    local gap = compact and 7 or 9
    local block_h = title_h + gap + math.ceil(sub_size * 1.15)
    local top = y + (height - block_h) * 0.5
    local pad = compact and 20 or 24
    local text_w_max = width - pad - (compact and 62 or 76)
    ctext(x + pad, top, title, title_size, true, C.paper, 0, text_w_max)
    ctext(x + pad, top + title_h + gap, subtitle, sub_size, true, C.surface, 0, text_w_max)
    ctext(
        x + width - pad,
        y + (height - 38 * 1.15) * 0.5,
        "›",
        compact and 36 or 40,
        true,
        C.paper,
        2,
        36
    )
    add_hit(x, y, width, height, function()
        if S.ip.state ~= "loading" then
            ACT.ip_locate()
        end
    end)
end

function draw_settings_quick_card(x, y, width, height, title, subtitle, fn, compact)
    crrect(x, y, width, height, compact and 20 or 24, C.surface)
    local pad = compact and 16 or 20
    local title_size = compact and 24 or 26
    local sub_size = compact and 15 or 16
    local title_h = math.ceil(title_size * 1.15)
    local gap = compact and 7 or 9
    local block_h = title_h + gap + math.ceil(sub_size * 1.15)
    local top = y + (height - block_h) * 0.5
    ctext(x + pad, top, title, title_size, true, C.ink, 0, width - pad * 2 - 24)
    ctext(x + pad, top + title_h + gap, subtitle, sub_size, true, C.muted, 0, width - pad * 2 - 24)
    ctext(
        x + width - (compact and 14 or 18),
        y + (height - 30 * 1.15) * 0.5,
        "›",
        compact and 28 or 32,
        true,
        C.ink,
        2,
        30
    )
    add_hit(x, y, width, height, fn)
end

local function draw_sleep_settings_card(x, y, width, height, compact)
    crrect(x, y, width, height, compact and 28 or 30, C.paper)
    local hpad = compact and 22 or 24
    local top = y + 22
    local bottom = y + height - (compact and 20 or 22)
    local inner_w = width - hpad * 2
    local ix = x + hpad
    local head_size = compact and 28 or 34
    local head_h = math.ceil(head_size * 1.15)
    local statement_h = compact and 132 or 126
    local refresh_head_size = compact and 20 or 21
    local refresh_head_h = math.ceil(refresh_head_size * 1.15)
    local refresh_gap = compact and 6 or 7
    local track_h = compact and 54 or 58
    local refresh_h = refresh_head_h + refresh_gap + track_h
    local note_size = 20
    local note_line_h = 24
    local note_gap = compact and 8 or 9
    local notes = {}
    if S.watch.active then
        notes[#notes + 1] = L("再次点击下方按钮可关闭", "Tap the button again to cancel")
    end
    notes[#notes + 1] = L("插着电源时不会进入休眠", "Does not sleep while charging")
    local notes_h = #notes * note_line_h + (#notes - 1) * note_gap
    local times_h = compact and 102 or 100
    local action_h = compact and 68 or 72
    local total = head_h + statement_h + refresh_h + notes_h + times_h + action_h
    local gap = (bottom - top - total) / 5
    if gap < 2 then
        gap = 2
    end
    local cy = top

    ctext(
        ix,
        cy + (head_h - head_size * 1.15) * 0.5,
        L("自动休眠", "AUTO-SLEEP"),
        head_size,
        true,
        C.ink,
        0,
        inner_w - 110
    )
    local state_text = S.watch.active and L("已开启", "On") or L("未开启", "Off")
    local state_size = compact and 15 or 16
    local pill_h = math.ceil(state_size * 1.15) + 14
    local pill_w = math.ceil(text_w(state_text, state_size, true)) + 26
    local pill_x = ix + inner_w - pill_w
    local pill_y = cy + (head_h - pill_h) * 0.5
    crrect(pill_x, pill_y, pill_w, pill_h, pill_h * 0.5, C.surface)
    ctext_center(
        pill_x + pill_w * 0.5,
        pill_y + (pill_h - state_size * 1.15) * 0.5,
        state_text,
        state_size,
        true,
        C.ink,
        pill_w - 8
    )
    cy = cy + head_h + gap

    crrect(ix, cy, inner_w, statement_h, compact and 22 or 24, C.surface)
    local st_pad = compact and 20 or 22
    local strong_size = 27
    local strong_h = math.ceil(strong_size * 1.2)
    local sub_size = compact and 17 or 17
    local sub_gap = compact and 6 or 8
    local moon_r = compact and 35 or 40
    local st_text_w = inner_w - st_pad * 2 - moon_r * 2 - 14
    local st_block_h = strong_h + sub_gap + math.ceil(sub_size * 1.15)
    local st_top = cy + (statement_h - st_block_h) * 0.5
    ctext(
        ix + st_pad,
        st_top,
        L("空闲约 15 秒后进入浅睡", "Sleeps after about 15s idle"),
        strong_size,
        true,
        C.ink,
        0,
        st_text_w
    )
    ctext(
        ix + st_pad,
        st_top + strong_h + sub_gap,
        L(
            "触摸或物理键暂停，按电源键唤醒并退出休眠",
            "Touch/keys pause; Power wakes & exits"
        ),
        sub_size,
        true,
        C.muted,
        0,
        st_text_w
    )
    draw_moon_icon(
        ix + inner_w - st_pad - moon_r,
        cy + statement_h * 0.5,
        moon_r,
        C.ink,
        C.surface
    )
    cy = cy + statement_h + gap

    ctext(
        ix,
        cy,
        L("定时刷新", "REFRESH"),
        refresh_head_size,
        true,
        C.ink,
        0,
        inner_w * 0.5
    )
    local summary_size = compact and 16 or 17
    ctext(
        ix + inner_w,
        cy + (refresh_head_h - summary_size * 1.15) * 0.5,
        sleep_interval_summary(),
        summary_size,
        true,
        C.muted,
        2,
        inner_w * 0.5
    )
    local track_y = cy + refresh_head_h + refresh_gap
    crrect(ix, track_y, inner_w, track_h, compact and 17 or 18, C.surface)
    local track_pad = compact and 4 or 5
    local cell_gap = 4
    local cell_h = track_h - track_pad * 2
    local cell_w = (inner_w - track_pad * 2 - cell_gap * (#SLEEP_REFRESH_OPTIONS - 1))
        / #SLEEP_REFRESH_OPTIONS
    local cell_size = compact and 18 or 19
    for index, option in ipairs(SLEEP_REFRESH_OPTIONS) do
        local cell_x = ix + track_pad + (index - 1) * (cell_w + cell_gap)
        local selected = option.seconds == sleep_refresh_sec()
        if selected then
            crrect(cell_x, track_y + track_pad, cell_w, cell_h, compact and 13 or 14, C.ink)
        end
        ctext_center(
            cell_x + cell_w * 0.5,
            track_y + track_pad + (cell_h - cell_size * 1.15) * 0.5,
            sleep_option_label(option.seconds),
            cell_size,
            true,
            selected and C.paper or C.muted,
            cell_w - 4
        )
        local seconds = option.seconds
        add_hit(cell_x, track_y + track_pad, cell_w, cell_h, function()
            ACT.set_sleep_refresh(seconds)
        end)
    end
    cy = cy + refresh_h + gap

    for index, note in ipairs(notes) do
        local note_y = cy + (index - 1) * (note_line_h + note_gap)
        ccircle(ix + 4, note_y + 10, 4, C.ink)
        ctext(ix + 22, note_y + 0.5, note, note_size, true, C.ink, 0, inner_w - 22)
    end
    cy = cy + notes_h + gap

    local time_gap = compact and 10 or 12
    local time_w = (inner_w - time_gap) / 2
    local time_label_size = compact and 15 or 16
    local time_value_size = compact and 36 or 38
    local time_block_h = math.ceil(time_label_size * 1.15)
        + (compact and 8 or 10)
        + math.ceil(time_value_size * 1.15)
    local time_top = cy + (times_h - time_block_h) * 0.5
    local time_pad = compact and 18 or 20
    local time_values = {updated_hm(), next_refresh_label()}
    local time_labels = {L("数据时间", "DATA TIME"), L("下次刷新", "NEXT REFRESH")}
    for index = 1, 2 do
        local tx = ix + (index - 1) * (time_w + time_gap)
        crrect(tx, cy, time_w, times_h, compact and 20 or 22, C.surface)
        ctext(tx + time_pad, time_top, time_labels[index], time_label_size, true, C.muted, 0, time_w - time_pad * 2)
        ctext(
            tx + time_pad,
            time_top + math.ceil(time_label_size * 1.15) + (compact and 8 or 10),
            time_values[index],
            time_value_size,
            true,
            C.ink,
            0,
            time_w - time_pad * 2
        )
    end
    cy = cy + times_h + gap

    if S.watch.active then
        crrect(ix, cy, inner_w, action_h, compact and 20 or 22, C.surface)
    else
        crrect(ix, cy, inner_w, action_h, compact and 20 or 22, C.ink)
    end
    ctext_center(
        ix + inner_w * 0.5,
        cy + (action_h - (compact and 25 or 26) * 1.15) * 0.5,
        S.watch.active and L("已开启休眠", "Sleep on") or L("自动休眠", "Auto-sleep"),
        compact and 25 or 26,
        true,
        S.watch.active and C.ink or C.paper,
        inner_w - 16
    )
    add_hit(ix, cy, inner_w, action_h, function()
        if S.watch.active then
            ACT.cancel_sleep()
        else
            ACT.enable_sleep()
        end
    end)
end

function draw_settings_footer(y, landscape)
    local pad = landscape and 24 or 26
    local size = landscape and 15 or 16
    local width = W - pad * 2
    ctext(
        pad,
        y,
        L("设置仅保存在本机", "Settings stay on this device"),
        size,
        true,
        C.muted,
        0,
        width * 0.55
    )
    ctext(
        W - pad,
        y,
        L("Open-Meteo.com · IP 定位", "Open-Meteo.com · IP lookup"),
        size,
        true,
        C.muted,
        2,
        width * 0.40
    )
end

local function draw_location_portrait()
    local pad = PORTRAIT_PAD
    local width = W - pad * 2
    draw_topbar_portrait(L("设置", "Settings"), "SETTINGS", false)
    draw_back_pill(W - pad, 34, 46)
    local compact = H < 1200
    local city_h = compact and 170 or 178
    local locate_h = compact and 118 or 124
    local quick_h = compact and 108 or 114
    local content_bottom = H - 52
    local y = 102
    ctext(pad, y, L("城市设置", "CITY"), 26, true, C.ink, 0, width)
    y = y + 26 + 12
    draw_settings_city_card(pad, y, width, city_h, false)
    y = y + city_h + 12
    draw_settings_locate_card(pad, y, width, locate_h, false)
    y = y + locate_h + 12
    local gap = 12
    local card_w = (width - gap) / 2
    draw_settings_quick_card(
        pad, y, card_w, quick_h,
        L("搜索城市", "Search city"),
        L("输入城市名", "Type a city"),
        function() ACT.open_city_search() end,
        false
    )
    draw_settings_quick_card(
        pad + card_w + gap, y, card_w, quick_h,
        L("经纬度", "Coordinates"),
        L("WGS84 备用", "WGS84 fallback"),
        function() ACT.open_editor() end,
        false
    )
    y = y + quick_h + 16
    draw_sleep_settings_card(pad, y, width, math.max(300, content_bottom - y), false)
    draw_settings_footer(H - 40, false)
end

local function draw_location_landscape()
    local pad = 24
    local title = L("设置", "Settings")
    ctext(pad, 34, title, 32, true, C.ink, 0, 300)
    local title_w = text_w(title, 32, true)
    ctext(pad + title_w + 12, 49, "SETTINGS", 13, true, C.muted, 0, 180)
    draw_back_pill(W - pad, 31, 42)
    local content_top = 24 + 56 + 12
    local footer_y = H - 38
    local content_bottom = footer_y - 12
    local gap = 16
    local panel_w = (W - pad * 2 - gap) / 2
    local panel_h = content_bottom - content_top
    local ix = pad + 22
    local iw = panel_w - 44
    local inner_top = content_top + 22
    local inner_bottom = content_bottom - 20
    local label_h = 32
    local city_h = 176
    local locate_h = 112
    local quick_h = 104
    local group_total = label_h + city_h + locate_h + quick_h
    local group_gap = (inner_bottom - inner_top - group_total) / 3
    crrect(pad, content_top, panel_w, panel_h, 28, C.paper)
    local cy = inner_top
    ctext(
        ix,
        cy + (label_h - 28 * 1.15) * 0.5,
        L("城市设置", "CITY"),
        28,
        true,
        C.ink,
        0,
        iw
    )
    cy = cy + label_h + group_gap
    draw_settings_city_card(ix, cy, iw, city_h, true)
    cy = cy + city_h + group_gap
    draw_settings_locate_card(ix, cy, iw, locate_h, true)
    cy = cy + locate_h + group_gap
    local quick_gap = 10
    local quick_w = (iw - quick_gap) / 2
    draw_settings_quick_card(
        ix, cy, quick_w, quick_h,
        L("搜索城市", "Search city"),
        L("输入城市名", "Type a city"),
        function() ACT.open_city_search() end,
        true
    )
    draw_settings_quick_card(
        ix + quick_w + quick_gap, cy, quick_w, quick_h,
        L("经纬度", "Coordinates"),
        L("WGS84 备用", "WGS84 fallback"),
        function() ACT.open_editor() end,
        true
    )
    draw_sleep_settings_card(pad + panel_w + gap, content_top, panel_w, panel_h, true)
    draw_settings_footer(footer_y, true)
end

local function draw_location()
    if W > H then
        draw_location_landscape()
    else
        draw_location_portrait()
    end
end

local function draw_search_message(x, y, width, height, title, message, primary_label, secondary_label)
    card(x, y, width, height, 26, C.paper, true)
    cring(x, y, width, height, 26, 3, C.ink)
    ctext(x + 26, y + 26, title, 32, true, C.ink, 0, width - 52)
    ctext(x + 26, y + 76, message, 21, true, C.muted, 0, width - 52)
    local button_h = 68
    local button_w = math.min(W > H and 280 or (width - 48), width - 48)
    local bx = x + (width - button_w) * 0.5
    local by = y + height - button_h - 24
    draw_action_button(
        bx,
        by,
        button_w,
        button_h,
        primary_label,
        true,
        function()
            ACT.search_retry()
        end
    )
end

local function draw_search()
    local landscape = W > H
    local pad = landscape and 24 or 28
    local top = landscape and 18 or 24
    local width = W - pad * 2
    ctext(pad, top + 2, L("搜索城市", "Search city"), landscape and 32 or 34,
        true, C.ink, 0, width - 220)
    local button_w = landscape and 190 or 190
    draw_action_button(
        W - pad - button_w,
        top,
        button_w,
        landscape and 48 or 52,
        L("返回", "Back"),
        false,
        function()
            ACT.search_cancel()
        end
    )
    local content_y = top + (landscape and 62 or 68)
    ctext(
        pad,
        content_y,
        L("搜索：", "Search: ") .. (S.search.query ~= "" and S.search.query or ""),
        25,
        true,
        C.ink,
        0,
        width * 0.66
    )
    ctext(
        W - pad,
        content_y + 5,
        "Open-Meteo Geocoding",
        15,
        true,
        C.muted,
        2,
        width * 0.30
    )
    local list_y = content_y + 44
    local footer_y = H - (landscape and 30 or 38)
    local list_bottom = footer_y - (landscape and 18 or 22)
    local state = S.search.state
    if state == "results" then
        local results = S.search.results
        local count = #results
        local gap = landscape and 8 or 10
        local available = list_bottom - list_y
        local row_h = clamp(
            math.floor((available - gap * (count - 1)) / math.max(1, count)),
            92,
            118
        )
        for index, item in ipairs(results) do
            local y = list_y + (index - 1) * (row_h + gap)
            thin_card(pad, y, width, row_h, 20, C.paper)
            ctext(pad + 18, y + 10, item.name, 29, true, C.ink, 0, width * 0.54)
            if item.subtitle ~= "" then
                ctext(pad + 18, y + 46, item.subtitle, 17, true, C.muted, 0, width * 0.58)
            end
            ctext(
                pad + 18,
                y + row_h - 27,
                format_coord(item.lat, true) .. " · " .. format_coord(item.lon, false),
                16,
                true,
                C.muted,
                0,
                width * 0.62
            )
            ctext(W - pad - 20, y + (row_h - 32 * 1.15) * 0.5,
                "›", 32, true, C.ink, 2, 40)
            add_hit(pad, y, width, row_h, function()
                ACT.search_result(index)
            end)
        end
    elseif state == "loading" then
        draw_search_message(
            pad,
            list_y,
            width,
            math.min(280, list_bottom - list_y),
            L("正在搜索城市…", "Searching cities…"),
            L("正在向 Open-Meteo 地理编码服务查询“", "Querying Open-Meteo Geocoding for ") 
                .. S.search.query .. L("”", ""),
            L("重试", "Retry"),
            L("返回", "Back")
        )
    elseif state == "empty" then
        draw_search_message(
            pad,
            list_y,
            width,
            math.min(300, list_bottom - list_y),
            L("没有找到城市", "No city found"),
            L("尝试输入更完整的城市名，或返回改用其他方式。", "Try a fuller city name or go back for other options."),
            L("重新输入", "Search again"),
            L("返回", "Back")
        )
    else
        local message = S.search.error
            or L("城市搜索暂时不可用。", "City search is unavailable.")
        draw_search_message(
            pad,
            list_y,
            width,
            math.min(300, list_bottom - list_y),
            L("无法搜索城市", "City search failed"),
            message,
            S.search.query ~= "" and L("重试", "Retry") or L("重新输入", "Search again"),
            L("返回", "Back")
        )
    end
    ctext(
        pad,
        footer_y,
        L(
            "结果来自 Open-Meteo Geocoding · 选择后保存坐标并获取天气",
            "Results from Open-Meteo Geocoding · select to save coordinates and load weather"
        ),
        14,
        true,
        C.muted,
        0,
        width
    )
end

local function hour_per_page()
    return 6
end

local function hour_page_count()
    local per = hour_per_page()
    return math.floor((24 + per - 1) / per)
end

local function hour_page_first(page)
    return page * hour_per_page() + 1
end

function hour_page_label()
    local per = hour_per_page()
    local page = clamp(S.hour_page, 0, hour_page_count() - 1)
    local first = page * per + 1
    local last = math.min(24, first + per - 1)
    local start_hour = local_parts(local_epoch(S.weather.hourly.time[first])).hour
    local end_hour = local_parts(local_epoch(S.weather.hourly.time[last])).hour
    return string.format(
        "%d / %d · %s",
        page + 1,
        hour_page_count(),
        L(
            string.format("%02d–%02d 时", start_hour, end_hour),
            string.format("%02d–%02d", start_hour, end_hour)
        )
    )
end

local function draw_pager(x, y, width, label, callback)
    local button = 46
    local gap = 10
    crrect(x, y, button, button, 16, C.surface)
    ctext_center(x + button * 0.5, y + (button - 28 * 1.15) * 0.5, "‹", 28, true, C.ink, button - 6)
    add_hit(x, y, button, button, function()
        callback(-1)
    end)
    local rx = x + width - button
    crrect(rx, y, button, button, 16, C.surface)
    ctext_center(rx + button * 0.5, y + (button - 28 * 1.15) * 0.5, "›", 28, true, C.ink, button - 6)
    add_hit(rx, y, button, button, function()
        callback(1)
    end)
    local label_x = x + button + gap
    local label_w = rx - gap - label_x
    ctext_center(label_x + label_w * 0.5, y + (button - 19 * 1.15) * 0.5,
        label, 19, true, C.ink, label_w - 4)
end

local function draw_hour_heading(x, y, width, height)
    local label = hour_page_label()
    local pager_w = clamp(math.ceil(text_w(label, 19, true)) + 122, 250, 360)
    ctext(
        x,
        y,
        L("现在起 24 小时", "Next 24 hours"),
        40,
        true,
        C.ink,
        0,
        width - pager_w - 16
    )
    draw_pager(x + width - pager_w, y, pager_w, label, function(delta)
        ACT.hour_page(delta)
    end)
end

function chart_switch_layout(compact)
    local font = compact and 13 or 14
    local pad = compact and 10 or 11
    local gap = 2
    local track_pad = 3
    local height = compact and 32 or 34
    local cell_h = height - track_pad * 2
    local bars_label = L("柱状", "Bars")
    local line_label = L("折线", "Line")
    local w1 = math.ceil(text_w(bars_label, font, true)) + pad * 2
    local w2 = math.ceil(text_w(line_label, font, true)) + pad * 2
    return {
        font = font,
        gap = gap,
        track_pad = track_pad,
        height = height,
        cell_h = cell_h,
        radius = compact and 12 or 13,
        cell_radius = compact and 9 or 10,
        bars_label = bars_label,
        line_label = line_label,
        w1 = w1,
        w2 = w2,
        width = track_pad * 2 + w1 + w2 + gap,
    }
end

function draw_chart_switch(x, y, compact)
    local m = chart_switch_layout(compact)
    crrect(x, y, m.width, m.height, m.radius, C.paper)
    local active_mode = chart_mode()
    local cx = x + m.track_pad
    local items = {
        {id = "bars", label = m.bars_label, width = m.w1},
        {id = "line", label = m.line_label, width = m.w2},
    }
    for _, item in ipairs(items) do
        local active = item.id == active_mode
        if active then
            crrect(cx, y + m.track_pad, item.width, m.cell_h, m.cell_radius, C.ink)
        end
        ctext_center(
            cx + item.width * 0.5,
            y + m.track_pad + (m.cell_h - m.font * 1.15) * 0.5,
            item.label,
            m.font,
            true,
            active and C.paper or C.muted,
            item.width - 4
        )
        local mode_id = item.id
        add_hit(cx, y, item.width, m.height, function()
            ACT.set_chart_mode(mode_id)
        end)
        cx = cx + item.width + m.gap
    end
    return m.width, m.height
end

local function draw_hour_chart_card(x, y, width, height, compact)
    crrect(x, y, width, height, compact and 26 or 30, C.surface)
    local pad_x = compact and 17 or 20
    local pad_top = compact and 16 or 22
    local pad_bottom = compact and 14 or 20
    local header_h = compact and 32 or 34
    local h3_size = compact and 22 or 26
    local hint_size = compact and 14 or 17
    local switch_m = chart_switch_layout(compact)
    local toggle_x = x + width - pad_x - switch_m.width
    draw_chart_switch(toggle_x, y + pad_top, compact)
    local hint_text = L("点按时段查看", "Tap an hour")
    local hint_w = math.min(width * 0.30, math.ceil(text_w(hint_text, hint_size, true)) + 8)
    local hint_x = toggle_x - (compact and 12 or 14)
    local hint_y = y + pad_top + (header_h - hint_size * 1.15) * 0.5
    ctext(hint_x, hint_y, hint_text, hint_size, true, C.muted, 2, hint_w)
    local title_max = hint_x - hint_w - 16 - (x + pad_x)
    if compact then
        local arrow = 32
        local label_size = 14
        local label_text = hour_page_label()
        local label_w = math.ceil(text_w(label_text, label_size, true)) + 8
        local right_x = hint_x - hint_w - 12 - arrow
        local label_x = right_x - 6 - label_w
        local left_x = label_x - 6 - arrow
        local arrow_y = y + pad_top + (header_h - arrow) * 0.5
        local glyph_top = arrow_y + (arrow - 20 * 1.15) * 0.5
        crrect(left_x, arrow_y, arrow, arrow, 10, C.paper)
        ctext_center(left_x + arrow * 0.5, glyph_top, "‹", 20, true, C.ink, arrow - 4)
        add_hit(left_x, arrow_y, arrow, arrow, function()
            ACT.hour_page(-1)
        end)
        local label_top = y + pad_top + (header_h - label_size * 1.15) * 0.5
        ctext_center(
            left_x + arrow + 6 + label_w * 0.5,
            label_top,
            label_text,
            label_size,
            true,
            C.ink,
            label_w - 4
        )
        crrect(right_x, arrow_y, arrow, arrow, 10, C.paper)
        ctext_center(right_x + arrow * 0.5, glyph_top, "›", 20, true, C.ink, arrow - 4)
        add_hit(right_x, arrow_y, arrow, arrow, function()
            ACT.hour_page(1)
        end)
        title_max = left_x - 16 - (x + pad_x)
    end
    ctext(
        x + pad_x,
        y + pad_top + (header_h - h3_size * 1.15) * 0.5,
        L("气温与降水概率", "Temperature and rain"),
        h3_size,
        true,
        C.ink,
        0,
        math.max(60, title_max)
    )
    local cols_top = y + pad_top + header_h + (compact and 10 or 14)
    local cols_bottom = y + height - pad_bottom
    local cols_h = cols_bottom - cols_top
    local col_gap = compact and 5 or 7
    local inner_w = width - pad_x * 2
    local col_w = (inner_w - col_gap * 5) / 6
    local per = hour_per_page()
    local page = clamp(S.hour_page, 0, hour_page_count() - 1)
    local first = page * per + 1
    local count = math.min(per, 25 - first)
    local temp_min, temp_max = math.huge, -math.huge
    for index = first, first + count - 1 do
        local value = S.weather.hourly.temp[index]
        if value < temp_min then temp_min = value end
        if value > temp_max then temp_max = value end
    end
    if temp_max - temp_min < 2 then
        temp_min = temp_min - 1
        temp_max = temp_max + 1
    end
    local time_size = compact and 15 or 18
    local bar_track_h = compact and 88 or 112
    local bar_w = compact and 11 or 14
    local icon_box = compact and 32 or 42
    local temp_size = compact and 31 or 38
    local rain_size = compact and 14 or 17
    local top_pad = compact and 11 or 15
    local bottom_pad = compact and 10 or 13
    local content_h = time_size + bar_track_h + icon_box + temp_size + rain_size
    local free = cols_h - top_pad - bottom_pad - content_h
    local item_gap = math.max(2, free / 4)
    local time_y = cols_top + top_pad
    local bar_y = time_y + time_size + item_gap
    local icon_y = bar_y + bar_track_h + item_gap
    local temp_y = icon_y + icon_box + item_gap
    local rain_y = temp_y + temp_size + item_gap
    local points = {}
    for offset = 0, count - 1 do
        local index = first + offset
        local col_x = x + pad_x + offset * (col_w + col_gap)
        local selected = index == S.hour_selected
        if selected then
            crrect(col_x, cols_top, col_w, cols_h, compact and 18 or 22, C.ink)
        end
        local ratio = 0.5
        if temp_max > temp_min then
            ratio = clamp((S.weather.hourly.temp[index] - temp_min) / (temp_max - temp_min), 0, 1)
        end
        local bar_h = math.max(12, I(bar_track_h * (0.38 + 0.54 * ratio)))
        points[offset + 1] = {
            x = col_x + col_w * 0.5,
            y = bar_y + bar_track_h - bar_h,
            bar_h = bar_h,
            selected = selected,
        }
    end

    if chart_mode() == "bars" then
        for offset = 1, count do
            local point = points[offset]
            crrect(
                point.x - bar_w * 0.5,
                point.y,
                bar_w,
                point.bar_h,
                bar_w * 0.5,
                point.selected and C.on_dark or C.line
            )
        end
    else
        local line_w = 6
        local dot_r = compact and 6 or 5.5
        local selected_dot_r = compact and 8 or 7.5
        for offset = 1, count - 1 do
            local a, b = points[offset], points[offset + 1]
            cline(a.x, a.y, b.x, b.y, line_w, C.ink)
        end
        for offset = 1, count do
            local point = points[offset]
            ccircle(point.x, point.y, point.selected and selected_dot_r or dot_r, C.ink)
        end
        local selected_offset = S.hour_selected - first + 1
        if selected_offset >= 1 and selected_offset <= count then
            local sel_left = x + pad_x + (selected_offset - 1) * (col_w + col_gap)
            local sel_right = sel_left + col_w
            for offset = 1, count - 1 do
                local a, b = points[offset], points[offset + 1]
                local lo = math.min(a.x, b.x)
                local hi = math.max(a.x, b.x)
                local c1 = math.max(lo, sel_left)
                local c2 = math.min(hi, sel_right)
                if c2 > c1 and b.x ~= a.x then
                    local function y_at(px)
                        return a.y + (b.y - a.y) * (px - a.x) / (b.x - a.x)
                    end
                    cline(c1, y_at(c1), c2, y_at(c2), line_w, C.paper)
                end
            end
            local selected_point = points[selected_offset]
            ccircle(selected_point.x, selected_point.y, selected_dot_r, C.paper)
        end
    end

    for offset = 0, count - 1 do
        local index = first + offset
        local point = points[offset + 1]
        local col_x = point.x - col_w * 0.5
        local cx = point.x
        local selected = point.selected
        local fg = selected and C.paper or C.ink
        local muted = selected and C.rule or C.muted
        local bg = selected and C.ink or C.surface
        ctext_center(
            cx,
            time_y,
            format_hour_label(S.weather.hourly.time[index], S.weather.utc_offset, index == 1),
            time_size,
            true,
            muted,
            col_w - 2
        )
        draw_weather_icon(
            weather_kind(S.weather.hourly.code[index]),
            cx,
            icon_y + icon_box * 0.5,
            icon_box * 0.46,
            fg,
            bg,
            hourly_is_day(index)
        )
        ctemp_center(cx, temp_y, S.weather.hourly.temp[index], temp_size, true, fg, col_w - 2)
        ctext_center(
            cx,
            rain_y,
            fmt_percent(S.weather.hourly.prob[index]),
            rain_size,
            true,
            muted,
            col_w - 2
        )
        add_hit(col_x, cols_top, col_w, cols_h, function()
            ACT.hour_select(index)
        end)
    end
end

local function hour_detail_metrics(index)
    return {
        {
            label = L("降水", "RAIN"),
            value = tostring(clamp(I(S.weather.hourly.prob[index] or 0), 0, 100)),
            unit = "%",
            sub = L("未来 1 小时", "next hour"),
        },
        {
            label = L("风", "WIND"),
            value = fmt_short_num(S.weather.hourly.wind[index], 1),
            unit = "m/s",
            sub = L("当前风速", "current wind"),
        },
        {
            label = L("云量", "CLOUD"),
            value = tostring(clamp(I(S.weather.hourly.cloud[index] or 0), 0, 100)),
            unit = "%",
            sub = L("总云量", "total cover"),
        },
    }
end

function draw_hour_metric_tile(x, y, width, height, item, compact)
    crrect(x, y, width, height, compact and 16 or 18, C.surface)
    local label_size = compact and 15 or 16
    local value_size = compact and 32 or 36
    local unit_size = compact and 16 or 17
    local sub_size = compact and 14 or 15
    local label_h = math.ceil(label_size * 1.15)
    local value_h = math.ceil(value_size * 1.15)
    local sub_h = math.ceil(sub_size * 1.15)
    local gap1 = compact and 8 or 10
    local gap2 = compact and 7 or 9
    local block_h = label_h + gap1 + value_h + gap2 + sub_h
    local top = y + (height - block_h) * 0.5
    local cx = x + width * 0.5
    ctext_center(cx, top, item.label, label_size, true, C.muted, width - 8)
    draw_value_unit_center(
        cx,
        top + label_h + gap1,
        item.value,
        item.unit,
        value_size,
        unit_size,
        C.ink,
        C.muted,
        width - 8
    )
    ctext_center(
        cx,
        top + label_h + gap1 + value_h + gap2,
        item.sub,
        sub_size,
        true,
        C.muted,
        width - 8
    )
end

function draw_detail_pill(x, center_y, text, size, bg, fg, icon_kind, icon_size, pad_x, pad_y)
    local text_w_val = text_w(text, size, true)
    local text_h = math.ceil(size * 1.15)
    local height = text_h + pad_y * 2
    local inner_gap = icon_kind and 5 or 0
    local layout_text_w = text_w_val + math.max(2, I(size * 0.15))
    local width = pad_x * 2 + layout_text_w + (icon_kind and (icon_size + inner_gap) or 0)
    local top = center_y - height * 0.5
    crrect(x, top, width, height, height * 0.5, bg)
    local tx = x + pad_x
    if icon_kind then
        draw_weather_icon(icon_kind, tx + icon_size * 0.5, center_y, icon_size * 0.46, fg, bg, 1)
        tx = tx + icon_size + inner_gap
    end
    ctext(tx, top + (height - text_h) * 0.5, text, size, true, fg, 0, text_w_val + 24)
    return width, height
end

local function draw_hour_detail_card(x, y, width, height, compact)
    local index = clamp(S.hour_selected, 1, 24)
    local metrics = hour_detail_metrics(index)
    crrect(x, y, width, height, compact and 24 or 26, C.paper)
    local time_text = format_hour_label(
        S.weather.hourly.time[index], S.weather.utc_offset, index == 1
    )
    local condition = weather_name(S.weather.hourly.code[index])
    local feels_text = L("体感 ", "Feels ") .. fmt_temp(S.weather.hourly.feels[index])
    local kind = weather_kind(S.weather.hourly.code[index])
    local pad_x = compact and 18 or 24
    local top_pad = compact and 18 or 22
    local header_h
    if compact then
        if is_zh then
            header_h = math.ceil(36 * 1.15)
            local time_w = text_w(time_text, 36, true)
            local time_advance = time_w + (is_zh and 0 or I(36 * 0.28))
            local cy = y + top_pad + header_h * 0.5
            ctext(x + pad_x, y + top_pad, time_text, 36, true, C.ink, 0, time_w + 24)
            local cond_x = x + pad_x + time_advance + 10
            local cond_w = draw_detail_pill(
                cond_x, cy, condition, 18, C.ink, C.paper, kind, 18, 12, 6
            )
            draw_detail_pill(cond_x + cond_w + 8, cy, feels_text, 14, C.surface, C.ink, nil, 0, 10, 6)
        else
            local row1_h = math.ceil(30 * 1.15)
            local feels_h = math.ceil(13 * 1.15) + 12
            header_h = row1_h + 6 + feels_h
            local cy = y + top_pad + row1_h * 0.5
            local time_w = text_w(time_text, 30, true)
            local time_advance = time_w + I(30 * 0.28)
            ctext(x + pad_x, y + top_pad, time_text, 30, true, C.ink, 0, time_w + 24)
            draw_detail_pill(
                x + pad_x + time_advance + 10, cy, condition, 16, C.ink, C.paper, kind, 18, 12, 6
            )
            draw_detail_pill(
                x + pad_x, y + top_pad + row1_h + 6 + feels_h * 0.5,
                feels_text, 13, C.surface, C.ink, nil, 0, 10, 6
            )
        end
    else
        header_h = math.ceil(42 * 1.15)
        local cy = y + top_pad + header_h * 0.5
        local time_w = text_w(time_text, 42, true)
        local time_advance = time_w + (is_zh and 0 or I(42 * 0.28))
        ctext(x + pad_x, y + top_pad, time_text, 42, true, C.ink, 0, time_w + 24)
        local cond_x = x + pad_x + time_advance + 14
        local cond_w = draw_detail_pill(
            cond_x, cy, condition, 22, C.ink, C.paper, kind, 23, 16, 8
        )
        draw_detail_pill(cond_x + cond_w + 10, cy, feels_text, 17, C.surface, C.ink, nil, 0, 14, 8)
    end
    local metrics_top = y + top_pad + header_h + (compact and 14 or 14)
    local metrics_h = y + height - (compact and 18 or 22) - metrics_top
    if compact then
        local gap = 8
        local tile_h = (metrics_h - gap * 2) / 3
        for metric_index, item in ipairs(metrics) do
            draw_hour_metric_tile(
                x + pad_x,
                metrics_top + (metric_index - 1) * (tile_h + gap),
                width - pad_x * 2,
                tile_h,
                item,
                true
            )
        end
    else
        local gap = 10
        local tile_w = (width - pad_x * 2 - gap * 2) / 3
        for metric_index, item in ipairs(metrics) do
            draw_hour_metric_tile(
                x + pad_x + (metric_index - 1) * (tile_w + gap),
                metrics_top,
                tile_w,
                metrics_h,
                item,
                false
            )
        end
    end
end

function hour_best_prob(first, count)
    local best_index, best_value = first, -1
    for index = first, first + count - 1 do
        local value = S.weather.hourly.prob[index] or 0
        if value > best_value then
            best_index, best_value = index, value
        end
    end
    return best_index, best_value
end

function hour_label_spaced(index)
    if not is_zh then
        return format_hour_label(S.weather.hourly.time[index], S.weather.utc_offset, false)
    end
    local parts = local_parts(local_epoch(S.weather.hourly.time[index]))
    return string.format("%02d 时", parts.hour)
end

function draw_hour_info_strip(x, y, width, height, compact)
    crrect(x, y, width, height, compact and 18 or 20, C.surface)
    local pad_x = compact and 14 or 18
    local mark_r = compact and 15 or 17
    local cy = y + height * 0.5
    ccircle(x + pad_x + mark_r, cy, mark_r, C.ink)
    local i_size = compact and 19 or 22
    ctext_center(
        x + pad_x + mark_r,
        cy - i_size * 0.58,
        "i",
        i_size,
        true,
        C.paper,
        mark_r * 2 - 2
    )
    local first = clamp(hour_page_first(S.hour_page), 1, 24)
    local count = math.min(hour_per_page(), 25 - first)
    local best_index, best_value = hour_best_prob(first, count)
    local strong = L("本页降水概率最高：", "Peak rain: ")
        .. hour_label_spaced(best_index) .. " · " .. fmt_percent(best_value)
    local span = L(
        "每页覆盖 6 小时，点时段列查看详情。",
        "6 hours per page · tap an hour"
    )
    local tx = x + pad_x + mark_r * 2 + (compact and 12 or 14)
    local strong_size = compact and 16 or 19
    local span_size = compact and 14 or 16
    local strong_h = math.ceil(strong_size * 1.2)
    local span_h = math.ceil(span_size * 1.2)
    local gap = compact and 3 or 4
    local top = y + (height - strong_h - gap - span_h) * 0.5
    local max_text = x + width - pad_x - tx
    ctext(tx, top, strong, strong_size, true, C.ink, 0, max_text)
    ctext(tx, top + strong_h + gap, span, span_size, true, C.muted, 0, max_text)
end

local function draw_hourly_portrait()
    local pad = PORTRAIT_PAD
    local width = W - pad * 2
    draw_topbar_portrait(L("逐时预报", "Hourly forecast"), "24 HOURS", true)
    local y = 26 + 62 + 8
    draw_location_row(pad, y, width, 38)
    y = y + 38 + 14
    draw_tabs(pad, y, width, 56, "hourly")
    y = y + 56
    local footer_y = H - 40
    if not S.weather then
        local top = y + 16
        draw_empty_content(pad, top, width, math.max(240, footer_y - 12 - top))
        draw_footer(footer_y)
        return
    end
    local heading_y = y + 16 + 16
    draw_hour_heading(pad, heading_y, width, 46)
    local chart_y = heading_y + 46 + 30
    draw_hour_chart_card(pad, chart_y, width, 430, false)
    local detail_y = chart_y + 430 + 14
    draw_hour_detail_card(pad, detail_y, width, 270, false)
    draw_hour_info_strip(pad, detail_y + 270 + 12, width, 66, false)
    draw_footer(footer_y)
end

local function draw_hourly_landscape()
    local pad = 24
    draw_topbar_landscape(L("逐时预报", "Hourly forecast"), "24 HOURS", true, "hourly")
    local content_top = 24 + 56 + 16
    local footer_y = H - 37
    local content_bottom = footer_y - 10
    local content_h = content_bottom - content_top
    if not S.weather then
        draw_empty_content(pad, content_top, W - pad * 2, content_h)
        draw_footer(footer_y)
        return
    end
    local detail_w = 330
    local chart_w = W - pad * 2 - detail_w - 16
    draw_hour_chart_card(pad, content_top, chart_w, content_h, true)
    local side_x = pad + chart_w + 16
    local info_h = 58
    local detail_h = content_h - info_h - 10
    draw_hour_detail_card(side_x, content_top, detail_w, detail_h, true)
    draw_hour_info_strip(side_x, content_top + detail_h + 10, detail_w, info_h, true)
    draw_footer(footer_y)
end

local function draw_hourly()
    if W > H then
        draw_hourly_landscape()
    else
        draw_hourly_portrait()
    end
end

local function week_temperature_range()
    local low, high = math.huge, -math.huge
    if not S.weather then
        return 0, 1
    end
    for index = 1, 7 do
        low = math.min(low, S.weather.daily.tmin[index])
        high = math.max(high, S.weather.daily.tmax[index])
    end
    if high - low < 1 then
        high = low + 1
    end
    return low, high
end

local function draw_day_row(x, y, width, height, index, low, high, compact)
    local selected = index == S.day_selected
    local fill = selected and C.ink or C.surface
    local fg = selected and C.paper or C.ink
    local muted = selected and C.rule or C.muted
    crrect(x, y, width, height, compact and 15 or 20, fill)
    local pad = compact and 13 or 16
    local gap = compact and 6 or 8
    local name_col = compact and (is_zh and 68 or 108) or (is_zh and 82 or 112)
    local cols = compact and {name_col, 34, 0, 70, 58, 42}
        or {name_col, 44, 0, 84, 68, 48}
    local fixed = cols[1] + cols[2] + cols[4] + cols[5] + cols[6]
    cols[3] = width - pad * 2 - fixed - gap * 5
    local xs = {}
    local cursor = x + pad
    for col_index = 1, 6 do
        xs[col_index] = cursor
        cursor = cursor + cols[col_index] + gap
    end
    local day_name = format_day_short(
        S.weather.daily.time[index], S.weather.utc_offset, index
    )
    local parts = local_parts(local_epoch(S.weather.daily.time[index]))
    local base_name_size = compact and 19 or 22
    local name_size = base_name_size
    local measured_name = text_w(day_name, base_name_size, true)
    if measured_name > cols[1] then
        name_size = math.max(
            compact and 13 or 15,
            math.floor(base_name_size * cols[1] / measured_name)
        )
    end
    local date_size = compact and 13 or 15
    local name_gap = compact and 4 or 7
    local name_top = y + (height - (name_size + name_gap + date_size)) * 0.5
    ctext(xs[1], name_top, day_name, name_size, true, fg, 0, cols[1])
    ctext(
        xs[1],
        name_top + name_size + name_gap,
        string.format("%02d/%02d", parts.month, parts.day),
        date_size,
        true,
        muted,
        0,
        cols[1]
    )
    draw_weather_icon(
        weather_kind(S.weather.daily.code[index]),
        xs[2] + cols[2] * 0.5,
        y + height * 0.5,
        compact and 15 or 19,
        fg,
        fill,
        1
    )
    local cond_size = compact and 18 or 22
    ctext(
        xs[3],
        y + (height - cond_size) * 0.5,
        weather_name(S.weather.daily.code[index]),
        cond_size,
        true,
        fg,
        0,
        cols[3]
    )
    local rain_size = compact and 16 or 19
    local track_w = compact and 48 or 58
    local track_h = compact and 6 or 7
    local rain_gap = compact and 5 or 7
    local rain_top = y + (height - (rain_size + rain_gap + track_h)) * 0.5
    ctext(
        xs[4],
        rain_top,
        fmt_percent(S.weather.daily.prob[index]),
        rain_size,
        true,
        fg,
        0,
        cols[4]
    )
    local track_y = rain_top + rain_size + rain_gap
    crrect(
        xs[4],
        track_y,
        track_w,
        track_h,
        track_h * 0.5,
        selected and C.muted or C.line
    )
    local prob = clamp(S.weather.daily.prob[index] or 0, 0, 100)
    local fill_w = clamp(I(track_w * prob / 100), 4, track_w)
    crrect(
        xs[4],
        track_y,
        fill_w,
        track_h,
        track_h * 0.5,
        selected and C.rule or C.muted
    )
    local high_size = compact and 27 or 35
    ctext(
        xs[5] + cols[5],
        y + (height - high_size) * 0.5,
        fmt_temp(S.weather.daily.tmax[index]),
        high_size,
        true,
        fg,
        2,
        cols[5]
    )
    local low_size = compact and 22 or 29
    ctext(
        xs[6] + cols[6],
        y + (height - low_size) * 0.5,
        fmt_temp(S.weather.daily.tmin[index]),
        low_size,
        true,
        muted,
        2,
        cols[6]
    )
    add_hit(x, y, width, height, function()
        ACT.day_select(index)
    end)
end

local function day_detail_title(index)
    local parts = local_parts(local_epoch(S.weather.daily.time[index]))
    local short = format_day_short(
        S.weather.daily.time[index], S.weather.utc_offset, index
    )
    if is_zh then
        return short .. " · " .. string.format("%d月%d日", parts.month, parts.day)
    end
    return short .. " · " .. string.format("%s %d", MONTHS_EN[parts.month] or "?", parts.day)
end

local function draw_day_detail_card(x, y, width, height, compact)
    local index = clamp(S.day_selected, 1, 7)
    crrect(x, y, width, height, compact and 24 or 26, C.paper)
    local pad_x = compact and 18 or 24
    local top_pad = compact and 16 or 20
    local right = x + width - pad_x
    local title = day_detail_title(index)
    local data_text = L("数据时间 ", "Updated ") .. updated_hm()
    local kind = weather_kind(S.weather.daily.code[index])
    local cond = weather_name(S.weather.daily.code[index])
    local high = fmt_temp(S.weather.daily.tmax[index])
    local low = "/ " .. fmt_temp(S.weather.daily.tmin[index])
    local high_size = compact and 44 or 40
    local low_size = compact and 25 or 22
    local high_w = text_w(high, high_size, true)
    local low_w = text_w(low, low_size, true)
    local temps_w = high_w + 8 + low_w
    local header_h

    if compact then
        local title_size, data_size, cond_size = 24, 14, 17
        local title_h = math.ceil(title_size * 1.15)
        local data_gap = 5
        local data_h = math.ceil(data_size * 1.15)
        local row1_h = title_h + data_gap + data_h
        header_h = row1_h + 6 + math.ceil(high_size * 1.15)
        local icon_size, pill_pad_x, pill_pad_y = 22, 10, 6
        local text_h = math.ceil(cond_size * 1.15)
        local pill_h = math.max(icon_size, text_h) + pill_pad_y * 2
        local pill_w = math.min(
            width * 0.48,
            pill_pad_x * 2 + icon_size + 6 + text_w(cond, cond_size, true)
        )
        local pill_x = right - pill_w
        local pill_y = y + top_pad + (row1_h - pill_h) * 0.5
        crrect(pill_x, pill_y, pill_w, pill_h, pill_h * 0.5, C.ink)
        draw_weather_icon(
            kind,
            pill_x + pill_pad_x + icon_size * 0.5,
            pill_y + pill_h * 0.5,
            icon_size * 0.46,
            C.paper,
            C.ink,
            1
        )
        ctext(
            pill_x + pill_pad_x + icon_size + 6,
            pill_y + (pill_h - text_h) * 0.5,
            cond,
            cond_size,
            true,
            C.paper,
            0,
            pill_w - pill_pad_x * 2 - icon_size - 6
        )
        local title_max = pill_x - 12 - (x + pad_x)
        ctext(x + pad_x, y + top_pad, title, title_size, true, C.ink, 0, title_max)
        ctext(
            x + pad_x,
            y + top_pad + title_h + data_gap,
            data_text,
            data_size,
            true,
            C.muted,
            0,
            title_max
        )
        local temps_y = y + top_pad + row1_h + 6
        ctext(x + pad_x, temps_y, high, high_size, true, C.ink, 0, high_w + 4)
        ctext(
            x + pad_x + high_w + 8,
            temps_y + I((high_size - low_size) * 0.8),
            low,
            low_size,
            true,
            C.muted,
            0,
            low_w + 4
        )
    else
        local title_size, data_size, cond_size = 26, 13, 20
        local title_h = math.ceil(title_size * 1.15)
        local data_gap = 7
        local data_h = math.ceil(data_size * 1.15)
        local header_block = title_h + data_gap + data_h
        header_h = header_block
        local temps_x = right - temps_w
        local temps_y = y + top_pad + (header_block - high_size) * 0.5
        ctext(temps_x, temps_y, high, high_size, true, C.ink, 0, high_w + 4)
        ctext(
            temps_x + high_w + 8,
            temps_y + I((high_size - low_size) * 0.8),
            low,
            low_size,
            true,
            C.muted,
            0,
            low_w + 4
        )
        local icon_size, pill_pad_x, pill_pad_y = 26, 14, 8
        local text_h = math.ceil(cond_size * 1.15)
        local pill_h = math.max(icon_size, text_h) + pill_pad_y * 2
        local pill_w = math.min(
            width * 0.4,
            pill_pad_x * 2 + icon_size + 6 + text_w(cond, cond_size, true)
        )
        local pill_x = temps_x - 14 - pill_w
        local pill_y = y + top_pad + (header_block - pill_h) * 0.5
        crrect(pill_x, pill_y, pill_w, pill_h, pill_h * 0.5, C.ink)
        draw_weather_icon(
            kind,
            pill_x + pill_pad_x + icon_size * 0.5,
            pill_y + pill_h * 0.5,
            icon_size * 0.46,
            C.paper,
            C.ink,
            1
        )
        ctext(
            pill_x + pill_pad_x + icon_size + 6,
            pill_y + (pill_h - text_h) * 0.5,
            cond,
            cond_size,
            true,
            C.paper,
            0,
            pill_w - pill_pad_x * 2 - icon_size - 6
        )
        local title_max = pill_x - 14 - (x + pad_x)
        ctext(x + pad_x, y + top_pad, title, title_size, true, C.ink, 0, title_max)
        ctext(
            x + pad_x,
            y + top_pad + title_h + data_gap,
            data_text,
            data_size,
            true,
            C.muted,
            0,
            title_max
        )
    end

    local metrics = {
        {
            label = L("体感", "Feels"),
            value = fmt_temp(S.weather.daily.fmax[index])
                .. " / " .. fmt_temp(S.weather.daily.fmin[index]),
        },
        {
            label = L("降水", "Rain"),
            value = fmt_percent(S.weather.daily.prob[index]),
        },
        {
            label = L("日出 / 日落", "Sunrise / sunset"),
            value = format_hm(S.weather.daily.sunrise[index], S.weather.utc_offset)
                .. " / " .. format_hm(S.weather.daily.sunset[index], S.weather.utc_offset),
        },
        {
            label = L("风速", "Wind"),
            value = fmt_short_num(S.weather.daily.wind[index], 1) .. " m/s",
        },
        {
            label = L("紫外线", "UV"),
            value = fmt_short_num(S.weather.daily.uv[index], 1),
        },
        {
            label = L("风向", "Direction"),
            value = wind_direction_text(S.weather.daily.wind_dir[index]),
        },
    }
    local grid_y = y + top_pad + header_h + 14
    local grid_h = math.max(100, y + height - top_pad - grid_y)
    local grid_w = width - pad_x * 2
    local label_size = 14
    local value_size = 24
    local label_h = math.ceil(label_size * 1.15)
    local value_h = math.ceil(value_size * 1.15)
    if compact then
        local gap = 7
        local cell_w = (grid_w - gap) / 2
        local cell_h = (grid_h - gap * 2) / 3
        for metric_index, item in ipairs(metrics) do
            local column = (metric_index - 1) % 2
            local row = math.floor((metric_index - 1) / 2)
            local cell_x = x + pad_x + column * (cell_w + gap)
            local cell_y = grid_y + row * (cell_h + gap)
            crrect(cell_x, cell_y, cell_w, cell_h, 15, C.surface)
            local cx = cell_x + cell_w * 0.5
            local max_w = cell_w - 10
            local fitted_size = value_size
            local full_w = text_w(item.value, fitted_size, true)
            if full_w > max_w then
                fitted_size = math.max(16, math.floor(fitted_size * max_w / full_w))
            end
            local fitted_h = math.ceil(fitted_size * 1.15)
            local block_h = label_h + 5 + fitted_h
            local top = cell_y + (cell_h - block_h) * 0.5
            ctext_center(cx, top, item.label, label_size, true, C.muted, cell_w - 8)
            ctext_center(cx, top + label_h + 5, item.value, fitted_size, true, C.ink, max_w + 6)
        end
    else
        crrect(x + pad_x, grid_y, grid_w, grid_h, 20, C.surface)
        local pad_inner_x = 12
        local pad_inner_y = 6
        local gap_x = 12
        local gap_y = 4
        local cell_w = (grid_w - pad_inner_x * 2 - gap_x * 2) / 3
        local cell_h = (grid_h - pad_inner_y * 2 - gap_y) / 2
        for metric_index, item in ipairs(metrics) do
            local column = (metric_index - 1) % 3
            local row = math.floor((metric_index - 1) / 3)
            local cell_x = x + pad_x + pad_inner_x + column * (cell_w + gap_x)
            local cell_y = grid_y + pad_inner_y + row * (cell_h + gap_y)
            local cx = cell_x + cell_w * 0.5
            local max_w = cell_w - 10
            local fitted_size = value_size
            local full_w = text_w(item.value, fitted_size, true)
            if full_w > max_w then
                fitted_size = math.max(16, math.floor(fitted_size * max_w / full_w))
            end
            local fitted_h = math.ceil(fitted_size * 1.15)
            local block_h = label_h + 6 + fitted_h
            local top = cell_y + (cell_h - block_h) * 0.5
            ctext_center(cx, top, item.label, label_size, true, C.muted, cell_w - 8)
            ctext_center(cx, top + label_h + 6, item.value, fitted_size, true, C.ink, max_w + 6)
        end
    end
end

local function draw_daily_portrait()
    local pad = PORTRAIT_PAD
    local width = W - pad * 2
    draw_topbar_portrait(L("7 日预报", "7-day forecast"), "WEEK AHEAD", true)
    local y = 26 + 62 + 8
    draw_location_row(pad, y, width, 38)
    y = y + 38 + 14
    draw_tabs(pad, y, width, 56, "daily")
    y = y + 56
    local footer_y = H - 40
    if not S.weather then
        local top = y + 16
        draw_empty_content(pad, top, width, math.max(240, footer_y - 12 - top))
        draw_footer(footer_y)
        return
    end
    local list_y = y + 16
    local low, high = week_temperature_range()
    local row_h = 82
    local gap = 6
    for index = 1, 7 do
        draw_day_row(
            pad,
            list_y + (index - 1) * (row_h + gap),
            width,
            row_h,
            index,
            low,
            high,
            false
        )
    end
    local detail_y = list_y + 7 * row_h + 6 * gap + 14
    local detail_h = math.max(250, footer_y - 12 - detail_y)
    draw_day_detail_card(pad, detail_y, width, detail_h, false)
    draw_footer(footer_y)
end

local function draw_daily_landscape()
    local pad = 24
    draw_topbar_landscape(L("7 日预报", "7-day forecast"), "WEEK AHEAD", true, "daily")
    local content_top = 24 + 56 + 16
    local footer_y = H - 37
    local content_bottom = footer_y - 10
    local content_h = content_bottom - content_top
    if not S.weather then
        draw_empty_content(pad, content_top, W - pad * 2, content_h)
        draw_footer(footer_y)
        return
    end
    local detail_w = 376
    local list_w = W - pad * 2 - detail_w - 16
    local gap = 5
    local row_h = math.floor((content_h - gap * 6) / 7)
    local low, high = week_temperature_range()
    for index = 1, 7 do
        draw_day_row(
            pad,
            content_top + (index - 1) * (row_h + gap),
            list_w,
            row_h,
            index,
            low,
            high,
            true
        )
    end
    draw_day_detail_card(
        pad + list_w + 16,
        content_top,
        detail_w,
        content_h,
        true
    )
    draw_footer(footer_y)
end

local function draw_daily()
    if W > H then
        draw_daily_landscape()
    else
        draw_daily_portrait()
    end
end

local function draw_current()
    local was_landscape = W > H
    refresh_size()
    if (W > H) ~= was_landscape then
        update_keys()
    end
    hits = {}
    gfx.clear(C.page)
    if S.screen == "location" then
        draw_location()
    elseif S.screen == "editor" then
        draw_editor()
    elseif S.screen == "search" then
        draw_search()
    elseif S.screen == "hourly" then
        draw_hourly()
    elseif S.screen == "daily" then
        draw_daily()
    else
        draw_home()
    end
end

local function present(mode)
    draw_current()
    if mode == "full" then
        gfx.flush("full")
    else
        gfx.flush("page")
    end
end

local function set_timer(milliseconds)
    if sys.set_timer then
        pcall(sys.set_timer, I(milliseconds))
    end
end

local function set_keys_visible(visible)
    if sys.keys_visible then
        pcall(sys.keys_visible, visible == true)
    end
end

local function set_doze(enabled)
    if sys.doze then
        pcall(sys.doze, enabled == true)
    end
end

local function schedule_nonwatch()
    if S.waiting_wifi or S.ip.waiting_wifi then
        set_timer(1000)
    else
        set_timer(0)
    end
end

local function schedule_sleep()
    if not S.watch.active then
        return
    end
    set_doze(false)
    if S.waiting_wifi or S.ip.waiting_wifi then
        set_timer(1000)
        set_doze(true)
        return
    end
    local now_epoch = local_epoch_from_sys()
    local last_epoch = S.watch.last_attempt_epoch
    local interval = sleep_refresh_sec()
    local remaining = interval
    if now_epoch and finite(last_epoch) then
        remaining = last_epoch + interval - now_epoch
    end
    local wait_ms = clamp(remaining * 1000, 1000, interval * 1000)
    set_timer(wait_ms)
    set_doze(true)
end

local function schedule_current()
    if S.watch.active then
        schedule_sleep()
    else
        schedule_nonwatch()
    end
end

local function api_url()
    local current_fields = table.concat({
        "temperature_2m",
        "relative_humidity_2m",
        "apparent_temperature",
        "is_day",
        "precipitation",
        "weather_code",
        "cloud_cover",
        "wind_speed_10m",
        "wind_direction_10m",
    }, ",")
    local hourly_fields = table.concat({
        "temperature_2m",
        "apparent_temperature",
        "precipitation_probability",
        "weather_code",
        "wind_speed_10m",
        "cloud_cover",
    }, ",")
    local daily_fields = table.concat({
        "weather_code",
        "temperature_2m_max",
        "temperature_2m_min",
        "apparent_temperature_max",
        "apparent_temperature_min",
        "sunrise",
        "sunset",
        "precipitation_probability_max",
        "wind_speed_10m_max",
        "wind_direction_10m_dominant",
        "uv_index_max",
    }, ",")
    return "https://api.open-meteo.com/v1/forecast?latitude="
        .. string.format("%.5f", S.location.lat)
        .. "&longitude=" .. string.format("%.5f", S.location.lon)
        .. "&current=" .. current_fields
        .. "&hourly=" .. hourly_fields
        .. "&daily=" .. daily_fields
        .. "&timezone=auto&forecast_days=7&forecast_hours=24"
        .. "&wind_speed_unit=ms&timeformat=unixtime"
end

local function reverse_lookup_url()
    local language = is_zh and "zh-CN" or "en"
    return "https://nominatim.openstreetmap.org/reverse?format=jsonv2"
        .. "&zoom=10&addressdetails=1"
        .. "&lat=" .. string.format("%.5f", S.location.lat)
        .. "&lon=" .. string.format("%.5f", S.location.lon)
        .. "&accept-language=" .. language
end

local function start_reverse_lookup()
    if not S.location or S.city or S.reverse_id then
        return
    end
    if not net or not net.request then
        return
    end
    if current_ms() - S.last_reverse_at < 1000 then
        S.reverse_state = "deferred"
        return
    end
    local url = reverse_lookup_url()
    local call_ok, request_id, request_error = pcall(net.request, {
        url = url,
        method = "GET",
        headers = {
            ["Accept"] = "application/json",
        },
        timeout_ms = 15000,
        max_bytes = 65536,
        ua = "LumiWeather/1.0 (Lumi for Pico)",
    })
    if not call_ok then
        request_id = nil
        request_error = "task_fail"
    end
    if request_id ~= nil then
        S.reverse_id = request_id
        S.reverse_state = "loading"
        S.last_reverse_at = current_ms()
    elseif request_error == "no_wifi" then
        S.reverse_state = "idle"
    else
        S.reverse_state = "error"
    end
end

local function trim_text(value)
    return tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function url_encode_query(value)
    if crypto and crypto.url_encode then
        local ok, encoded = pcall(crypto.url_encode, value)
        if ok and type(encoded) == "string" then
            return encoded
        end
    end
    return tostring(value):gsub("([^%w%-%._~])", function(char)
        return string.format("%%%02X", string.byte(char))
    end)
end

local function geocoding_url(query)
    return "https://geocoding-api.open-meteo.com/v1/search?name="
        .. url_encode_query(query)
        .. "&count=5&language=" .. (is_zh and "zh" or "en") .. "&format=json"
end

local parse_geocoding_results = WeatherData.parse_geocoding_results
local parse_ip_location = WeatherData.parse_ip_location

local IP = {}

function IP.provider_url(provider)
    local url = provider.url
    if provider.name == "ipapi-http" then
        return url .. "&lang=" .. (is_zh and "zh-CN" or "en")
    end
    return url
end

local function cancel_search_request()
    if S.search.id and net and net.cancel then
        pcall(net.cancel, S.search.id)
    end
    S.search.id = nil
    S.search.waiting_wifi = false
end

local function cancel_ip_request()
    if S.ip.id and net and net.cancel then
        pcall(net.cancel, S.ip.id)
    end
    S.ip.id = nil
    S.ip.waiting_wifi = false
end

local function abort_ip_lookup()
    cancel_ip_request()
    S.ip.state = "idle"
    S.ip.error = nil
    S.ip.origin = nil
    S.ip.attempt = 1
end

local function start_fetch(force)
    if not S.location then
        return "no_location"
    end
    if S.pending_id then
        return "busy"
    end
    if not force and not needs_refresh() then
        return "fresh"
    end
    if not net or not net.request then
        S.fetch_state = "error"
        S.fetch_error = L("此设备不支持联网请求", "Networking is unavailable")
        return "error"
    end
    if net.wifi_ensure then
        pcall(net.wifi_ensure)
    elseif sys.wifi_ensure then
        pcall(sys.wifi_ensure)
    end
    local url = api_url()
    if #url > 1023 then
        S.fetch_state = "error"
        S.fetch_error = L("天气请求地址过长", "Weather request URL is too long")
        return "error"
    end
    local call_ok, request_id, request_error = pcall(net.request, {
        url = url,
        method = "GET",
        headers = {
            ["Accept"] = "application/json",
        },
        timeout_ms = 15000,
        max_bytes = 262144,
        ua = "Lumi-Weather/1.0",
    })
    if not call_ok then
        request_id = nil
        request_error = "task_fail"
    end
    if request_id ~= nil then
        S.pending_id = request_id
        S.fetch_state = "loading"
        S.fetch_error = nil
        S.waiting_wifi = false
        return "started"
    end
    if request_error == "no_wifi" then
        S.waiting_wifi = true
        S.wifi_deadline = current_ms() + WIFI_WAIT_MS
        S.fetch_state = "waiting_wifi"
        S.fetch_error = nil
        return "waiting"
    end
    S.fetch_state = "error"
    if request_error == "busy" then
        S.fetch_error = L("已有请求正在进行", "A request is already in progress")
    else
        S.fetch_error = L("天气请求失败，请稍后重试", "Weather request failed; try again")
    end
    return "error"
end

local function begin_refresh(force, redraw_always)
    local outcome = start_fetch(force)
    schedule_current()
    if redraw_always or outcome == "waiting" or outcome == "error"
        or outcome == "offline" then
        present("page")
    end
    return outcome
end

local function fallback_after_auto_ip()
    if S.location_is_default and not S.pending_id and needs_refresh() then
        start_fetch(true)
    end
    schedule_current()
end

function IP.finish_failure(origin, message)
    S.ip.state = "error"
    S.ip.error = message
    S.ip.origin = nil
    S.ip.waiting_wifi = false
    if origin == "auto" then
        fallback_after_auto_ip()
    end
    if S.screen == "location" or S.screen == "home" then
        present("page")
    end
end

local function start_ip_locate(origin, attempt)
    origin = origin == "auto" and "auto" or "manual"
    attempt = math.floor(tonumber(attempt) or 1)
    if attempt < 1 then
        attempt = 1
    elseif attempt > #IP_LOOKUP_PROVIDERS then
        attempt = #IP_LOOKUP_PROVIDERS
    end
    if S.ip.id then
        return "busy"
    end
    if not net or not net.request then
        S.ip.origin = origin
        S.ip.state = "error"
        S.ip.waiting_wifi = false
        S.ip.error = L("此设备不支持联网定位", "Networking is unavailable")
        if origin == "auto" then
            fallback_after_auto_ip()
        end
        return "error"
    end
    S.ip.origin = origin
    S.ip.attempt = attempt
    S.ip.state = "loading"
    S.ip.error = nil
    S.ip.waiting_wifi = false
    local provider = IP_LOOKUP_PROVIDERS[attempt]
    local request_options = {
        url = IP.provider_url(provider),
        method = "GET",
        headers = {
            ["Accept"] = "application/json",
        },
        timeout_ms = 8000,
        max_bytes = 32768,
        ua = "Lumi-Weather/1.0",
    }
    if provider.follow_redirects then
        request_options.follow_redirects = true
        request_options.max_redirects = 3
    end
    local call_ok, request_id, request_error = pcall(net.request, request_options)
    if not call_ok then
        request_id = nil
        request_error = "task_fail"
    end
    if request_id ~= nil then
        S.ip.id = request_id
        return "started"
    end
    S.ip.state = "error"
    if request_error == "no_wifi" then
        S.ip.waiting_wifi = true
        if origin == "auto" then
            S.ip.error = L(
                "Wi-Fi 尚未连接，连接后会自动定位",
                "Wi-Fi is not connected; location will retry automatically"
            )
            fallback_after_auto_ip()
            return "waiting"
        end
        S.ip.error = L("Wi-Fi 尚未连接，连接后会自动重试", "Wi-Fi is not connected; it will retry when ready")
        return "waiting"
    end
    IP.finish_failure(
        origin,
        L("自动定位暂时不可用，请重试或搜索城市", "Auto location is unavailable; retry or search a city")
    )
    return "error"
end

function IP.next_provider(origin, attempt, message)
    if attempt < #IP_LOOKUP_PROVIDERS then
        return start_ip_locate(origin, attempt + 1)
    end
    IP.finish_failure(origin, message)
    return "error"
end

local function begin_sleep()
    if S.watch.active then
        return
    end
    if S.screen == "location" then
        S.screen = S.location_return or "home"
        S.active_tab = S.screen
    end
    S.watch.active = true
    S.watch.refresh_count = 0
    set_doze(false)
    set_keys_visible(false)
    local now_epoch = local_epoch_from_sys()
    local data_epoch = S.weather and (S.weather.current.time + S.weather.utc_offset) or nil
    if not data_epoch or needs_refresh()
        or (now_epoch and now_epoch - data_epoch >= sleep_refresh_sec()) then
        S.watch.last_attempt_epoch = now_epoch or data_epoch or 0
        start_fetch(true)
    else
        S.watch.last_attempt_epoch = data_epoch
    end
    update_keys()
    schedule_sleep()
    present("full")
end

local function cancel_sleep()
    if not S.watch.active then
        return
    end
    S.watch.active = false
    set_timer(0)
    set_doze(false)
    set_keys_visible(false)
    update_keys()
    schedule_nonwatch()
    present("full")
end

local function check_sleep_due()
    local now_epoch = local_epoch_from_sys()
    local last_epoch = S.watch.last_attempt_epoch or 0
    if not now_epoch or now_epoch - last_epoch < sleep_refresh_sec() then
        return
    end
    S.watch.last_attempt_epoch = now_epoch
    if S.pending_id then
        return
    end
    local outcome = start_fetch(true)
    if outcome == "offline" or outcome == "error" then
        present("page")
    end
end

local function check_wifi_wait()
    local ip_waiting = S.ip.waiting_wifi and not S.watch.active
    if not S.waiting_wifi and not ip_waiting then
        return
    end
    local connected = false
    if sys.wifi_status then
        local ok, state = pcall(sys.wifi_status)
        connected = ok and state == true
    end
    if not connected and net and net.status then
        local ok, state = pcall(net.status)
        connected = ok and type(state) == "table" and state.connected == true
    end
    if connected then
        if ip_waiting then
            S.ip.waiting_wifi = false
            start_ip_locate(S.ip.origin or "manual")
            if S.screen == "location" or S.screen == "home" then
                present("page")
            end
        end
        if S.waiting_wifi then
            S.waiting_wifi = false
            local outcome = start_fetch(true)
            if S.watch.active then
                schedule_sleep()
                if outcome == "error" then
                    present("page")
                end
            else
                schedule_nonwatch()
                if outcome == "started" or outcome == "error" then
                    present("page")
                end
            end
        elseif S.watch.active then
            schedule_sleep()
        else
            schedule_nonwatch()
        end
        return
    end
    if S.waiting_wifi and current_ms() >= S.wifi_deadline then
        S.waiting_wifi = false
        S.fetch_state = "error"
        if S.watch.active then
            S.fetch_error = L("Wi-Fi 尚未连接，下个刷新周期再试",
                "Wi-Fi is not connected; retry next interval")
            schedule_sleep()
            present("page")
        else
            S.fetch_error = L("Wi-Fi 尚未连接，请检查网络", "Wi-Fi is not connected")
            schedule_nonwatch()
            present("page")
        end
        return
    end
    if S.watch.active then
        schedule_sleep()
    else
        schedule_nonwatch()
    end
end

ACT.go_screen = function(id)
    S.screen = id
    S.active_tab = id
    if id == "hourly" then
        S.hour_page = clamp(S.hour_page, 0, hour_page_count() - 1)
        local per = hour_per_page()
        S.hour_selected = clamp(
            S.hour_selected,
            S.hour_page * per + 1,
            math.min(24, S.hour_page * per + per)
        )
    elseif id == "daily" then
        S.day_selected = clamp(S.day_selected, 1, 7)
    end
    update_keys()
    schedule_current()
    present("page")
end

ACT.open_location = function()
    local previous = S.screen ~= "location" and S.screen or "home"
    S.location_return = previous
    S.location_error = nil
    S.screen = "location"
    update_keys()
    schedule_current()
    present("page")
end

ACT.location_cancel = function()
    local target = S.location_return or "home"
    if target == "location" then
        target = "home"
    end
    S.screen = target
    S.active_tab = target
    S.location_error = nil
    update_keys()
    schedule_current()
    present("page")
end

ACT.ip_locate = function()
    S.location_error = nil
    local outcome = start_ip_locate("manual")
    schedule_current()
    present("page")
    return outcome
end

ACT.open_editor = function()
    local previous = S.screen ~= "editor" and S.screen or "location"
    S.editor.return_screen = previous
    S.location_error = nil
    if S.ip.id then
        abort_ip_lookup()
    end
    if S.location then
        S.editor.lat = fmt_short_num(S.location.lat, 5)
        S.editor.lon = fmt_short_num(S.location.lon, 5)
    else
        S.editor.lat = ""
        S.editor.lon = ""
    end
    S.editor.active = "lat"
    S.editor.error = nil
    S.screen = "editor"
    update_keys()
    present("page")
end

ACT.manual_refresh = function()
    if not S.location then
        ACT.open_editor()
        return
    end
    begin_refresh(true, true)
end

ACT.enable_sleep = function()
    begin_sleep()
end

ACT.cancel_sleep = function()
    cancel_sleep()
end

ACT.set_sleep_refresh = function(seconds)
    if not valid_sleep_refresh(seconds) or sleep_refresh_sec() == seconds then
        return
    end
    S.watch.refresh_sec = seconds
    mark_dirty()
    persist()
    if S.watch.active then
        schedule_sleep()
    end
    present("page")
end

ACT.set_chart_mode = function(mode)
    if not valid_chart_mode(mode) or chart_mode() == mode then
        return
    end
    S.chart_mode = mode
    mark_dirty()
    persist()
    present("page")
end

ACT.open_wifi_settings = function()
    S.waiting_wifi = false
    schedule_nonwatch()
    if S.save_dirty then
        persist()
    end
    local opened = false
    if sys.open_wifi then
        local ok = pcall(sys.open_wifi)
        opened = ok
    end
    if not opened and net and net.open_wifi then
        local ok = pcall(net.open_wifi)
        opened = ok
    end
    if not opened then
        S.fetch_state = "error"
        S.fetch_error = L("无法打开 Wi-Fi 设置", "Could not open Wi-Fi settings")
        present("page")
    end
end

ACT.editor_field = function(field)
    S.editor.active = field == "lon" and "lon" or "lat"
    S.editor.error = nil
    present("page")
end

ACT.editor_key = function(label)
    local field = S.editor.active == "lon" and "lon" or "lat"
    local value = S.editor[field] or ""
    local back_label = L("退格", "Del")
    if label == back_label then
        value = value:sub(1, -2)
    elseif label == "clear" then
        value = ""
    elseif label == "next" then
        S.editor.active = field == "lat" and "lon" or "lat"
        S.editor.error = nil
        present("page")
        return
    elseif label == "-" then
        if value:sub(1, 1) == "-" then
            value = value:sub(2)
        else
            value = "-" .. value
        end
    elseif label == "." then
        if not value:find(".", 1, true) then
            if value == "" or value == "-" then
                value = value .. "0."
            else
                value = value .. "."
            end
        end
    elseif label:match("^%d$") then
        if #value < 10 then
            value = value .. label
        end
    end
    if #value > 10 then
        value = value:sub(1, 10)
    end
    S.editor[field] = value
    S.editor.error = nil
    present("page")
end

local function apply_location(lat, lon, city, source)
    abort_ip_lookup()
    S.location_error = nil
    local location_changed = not S.location
        or math.abs(S.location.lat - lat) > 0.000001
        or math.abs(S.location.lon - lon) > 0.000001
    cancel_search_request()
    if location_changed then
        if S.pending_id and net and net.cancel then
            pcall(net.cancel, S.pending_id)
        end
        if S.reverse_id and net and net.cancel then
            pcall(net.cancel, S.reverse_id)
        end
        S.pending_id = nil
        S.reverse_id = nil
        S.reverse_state = "idle"
        S.city = nil
        S.city_source = nil
        S.waiting_wifi = false
        S.weather = nil
        S.fetch_state = "idle"
        S.fetch_error = nil
        S.watch.refresh_count = 0
    end
    S.location = {lat = lat, lon = lon}
    S.location_is_default = false
    if city ~= nil then
        if S.reverse_id and net and net.cancel then
            pcall(net.cancel, S.reverse_id)
        end
        S.reverse_id = nil
        S.reverse_state = "idle"
        S.city = sanitize_city(city)
        if S.city then
            S.city_source = source == "ip" and "ip" or "geocoding"
        else
            S.city_source = nil
        end
    end
    S.editor.lat = fmt_short_num(lat, 5)
    S.editor.lon = fmt_short_num(lon, 5)
    S.editor.error = nil
    S.screen = "home"
    S.active_tab = "home"
    S.day_selected = 1
    S.hour_page = 0
    S.hour_selected = 1
    S.notice = nil
    S.search.state = "idle"
    S.search.results = {}
    S.search.error = nil
    S.search.waiting_wifi = false
    S.search.id = nil
    mark_dirty()
    persist()
    begin_refresh(true, false)
    update_keys()
    schedule_current()
    present("page")
end

local function start_city_search(query)
    query = trim_text(query)
    if query == "" then
        return
    end
    abort_ip_lookup()
    cancel_search_request()
    S.search.query = query
    S.search.results = {}
    S.search.error = nil
    S.search.state = "loading"
    S.search.waiting_wifi = false
    S.screen = "search"
    update_keys()
    if not net or not net.request then
        S.search.state = "error"
        S.search.error = L("此设备不支持联网搜索", "Networking is unavailable")
        present("page")
        return
    end
    local call_ok, request_id, request_error = pcall(net.request, {
        url = geocoding_url(query),
        method = "GET",
        headers = {
            ["Accept"] = "application/json",
        },
        timeout_ms = 15000,
        max_bytes = 65536,
        ua = "Lumi-Weather/1.0",
    })
    if call_ok and request_id ~= nil then
        S.search.id = request_id
    elseif not call_ok then
        S.search.state = "error"
        S.search.error = L("城市搜索失败，请稍后重试", "City search failed; try again")
    elseif request_error == "no_wifi" then
        S.search.state = "error"
        S.search.waiting_wifi = true
        S.search.error = L(
            "Wi-Fi 尚未连接，连接后会自动重试",
            "Wi-Fi is not connected; it will retry when ready"
        )
    else
        S.search.state = "error"
        S.search.error = L("城市搜索失败，请稍后重试", "City search failed; try again")
    end
    present("page")
end

ACT.editor_save = function()
    local lat, lon, message = editor_values()
    if lat == nil or lon == nil then
        S.editor.error = message
        present("page")
        return
    end
    apply_location(lat, lon, nil, nil)
end

ACT.open_city_search = function()
    if S.screen ~= "search" then
        S.search.return_screen = S.screen == "editor" and "editor" or "location"
    end
    S.location_error = nil
    if S.ip.id then
        abort_ip_lookup()
    end
    if not ui or not ui.input then
        local message = L("系统输入框不可用，请改用经纬度", "System input is unavailable")
        if S.screen == "search" then
            S.search.state = "error"
            S.search.error = message
        elseif S.screen == "location" then
            S.location_error = message
        else
            S.editor.error = message
        end
        present("page")
        return
    end
    S.input_mode = "city"
    local ok = pcall(ui.input, {
        title = L("搜索城市", "Search city"),
        value = S.search.query or "",
        placeholder = L("北京 / 上海", "Beijing / Shanghai"),
        max_len = 48,
    })
    if not ok then
        S.input_mode = nil
        if S.screen == "search" then
            S.search.state = "error"
            S.search.error = L("无法打开输入框", "Could not open input")
        elseif S.screen == "location" then
            S.location_error = L("无法打开输入框", "Could not open input")
        else
            S.editor.error = L("无法打开输入框", "Could not open input")
        end
        present("page")
    end
end

ACT.search_retry = function()
    if S.search.state == "empty" then
        ACT.open_city_search()
    elseif S.search.query ~= "" then
        start_city_search(S.search.query)
    else
        ACT.open_city_search()
    end
end

ACT.search_again = function()
    if S.search.state == "loading" then
        cancel_search_request()
        S.search.state = "error"
        S.search.error = L("搜索已取消，可重新输入", "Search cancelled; enter a city again")
    end
    ACT.open_city_search()
end

ACT.search_cancel = function()
    cancel_search_request()
    S.search.state = "idle"
    S.search.results = {}
    S.search.error = nil
    S.screen = S.search.return_screen or "editor"
    if S.screen ~= "editor" and S.screen ~= "location" then
        S.screen = "location"
    end
    S.editor.active = S.editor.active or "lat"
    update_keys()
    present("page")
end

ACT.search_result = function(index)
    local item = S.search.results[index]
    if not item then
        return
    end
    apply_location(item.lat, item.lon, item.name, "geocoding")
end

ACT.editor_cancel = function()
    if S.location then
        S.screen = S.editor.return_screen or "home"
        S.active_tab = S.screen
        S.editor.error = nil
        update_keys()
        present("page")
    else
        cleanup_app()
        if sys.exit then
            pcall(sys.exit)
        end
    end
end

ACT.hour_page = function(delta)
    local count = hour_page_count()
    S.hour_page = (S.hour_page + delta) % count
    if S.hour_page < 0 then
        S.hour_page = S.hour_page + count
    end
    S.hour_selected = hour_page_first(S.hour_page)
    present("page")
end

ACT.hour_select = function(index)
    S.hour_selected = clamp(index, 1, 24)
    present("page")
end

ACT.day_select = function(index)
    S.day_selected = clamp(index, 1, 7)
    present("page")
end

cleanup_app = function()
    if S.cleaned then
        return
    end
    S.cleaned = true
    set_timer(0)
    set_doze(false)
    if S.watch.active then
        S.watch.active = false
    end
    if S.pending_id and net and net.cancel then
        pcall(net.cancel, S.pending_id)
        S.pending_id = nil
    end
    if S.reverse_id and net and net.cancel then
        pcall(net.cancel, S.reverse_id)
        S.reverse_id = nil
    end
    cancel_ip_request()
    cancel_search_request()
    if S.save_dirty then
        persist()
    end
end

function on_init()
    set_keys_visible(false)
    refresh_size()
    S.cleaned = false
    S.screen = "home"
    S.active_tab = "home"
    S.location_error = nil
    update_keys()
    if S.location_is_default then
        start_ip_locate("auto")
    elseif S.location and needs_refresh() then
        start_fetch(true)
    end
    if S.location and S.weather and not S.city then
        start_reverse_lookup()
    end
    schedule_nonwatch()
end

function on_draw()
    draw_current()
end

function on_touch(ev, x, y)
    if ev ~= "up" then
        return
    end
    local fn = hit_at(x, y)
    if fn then
        fn()
    end
end

function on_key(key)
    refresh_size()
    local left_key = W > H and 2 or 0
    local right_key = W > H and 0 or 2
    if S.screen == "location" then
        if key == left_key then
            ACT.location_cancel()
        elseif key == right_key then
            ACT.ip_locate()
        end
        return
    end
    if S.screen == "editor" then
        if key == left_key then
            ACT.editor_cancel()
        elseif key == right_key then
            ACT.editor_save()
        end
        return
    end
    if S.screen == "search" then
        if key == left_key then
            ACT.search_cancel()
        elseif key == right_key then
            ACT.search_again()
        end
        return
    end
    if key == left_key then
        cleanup_app()
        if sys.exit then
            pcall(sys.exit)
        end
    elseif key == right_key then
        ACT.manual_refresh()
    end
end

function on_timer()
    if S.watch.active then
        set_doze(false)
        if S.waiting_wifi or S.ip.waiting_wifi then
            check_wifi_wait()
        else
            check_sleep_due()
        end
        schedule_sleep()
    else
        check_wifi_wait()
    end
end

function on_wake()
    refresh_size()
    if S.watch.active then
        S.watch.active = false
        set_doze(false)
        set_timer(0)
        set_keys_visible(false)
    end
    if S.location and not S.pending_id and not S.waiting_wifi and needs_refresh() then
        start_fetch(true)
    end
    if S.weather and not S.city then
        start_reverse_lookup()
    end
    update_keys()
    schedule_current()
    present("full")
end

function on_wifi(connected)
    if S.watch.active then
        set_doze(false)
    end
    if connected and S.watch.active and S.waiting_wifi then
        S.waiting_wifi = false
        start_fetch(true)
        schedule_sleep()
    end
    if connected and S.ip.waiting_wifi then
        S.ip.waiting_wifi = false
        start_ip_locate(S.ip.origin or "manual")
        if S.watch.active then
            schedule_sleep()
        elseif S.screen == "location" or S.screen == "home" then
            present("page")
        end
    end
    if connected and S.screen == "search"
        and S.search.waiting_wifi and S.search.query ~= "" then
        start_city_search(S.search.query)
    end
    if connected and S.waiting_wifi and not S.watch.active then
        S.waiting_wifi = false
        start_fetch(true)
        schedule_nonwatch()
        present("page")
    end
    if S.watch.active then
        schedule_sleep()
    end
end

function on_input(ok, text)
    if S.input_mode ~= "city" then
        return
    end
    S.input_mode = nil
    if not ok then
        return
    end
    local query = trim_text(text)
    if query == "" then
        return
    end
    start_city_search(query)
end

function on_net(req_id, ok, status, payload)
    local sleeping = S.watch.active
    if sleeping then
        set_doze(false)
    end
    if S.ip.id ~= nil and req_id == S.ip.id then
        S.ip.id = nil
        S.ip.waiting_wifi = false
        local origin = S.ip.origin or "manual"
        local attempt = S.ip.attempt or 1
        local message = nil
        local result = nil
        if not ok or status == 0 then
            message = L("IP 定位失败，请检查网络后重试", "IP lookup failed; check the network")
        elseif status == 429 then
            message = L("IP 定位请求过于频繁，请稍后再试", "IP lookup rate limited; try later")
        elseif status < 200 or status >= 300 or type(payload) ~= "string" then
            message = L("IP 定位服务暂时不可用", "IP lookup is unavailable")
        else
            local decoded_ok, decoded = pcall(json.decode, payload)
            if decoded_ok then
                result = parse_ip_location(decoded)
            end
            if not result then
                message = L(
                    "IP 定位未返回有效城市，请搜索城市或输入经纬度",
                    "IP lookup returned no usable city"
                )
            end
        end
        if result then
            apply_location(result.lat, result.lon, result.city, "ip")
            if sleeping then
                schedule_sleep()
            end
            return
        end
        local outcome = IP.next_provider(origin, attempt, message)
        if outcome ~= "error" and (S.screen == "location" or S.screen == "home") then
            present("page")
        end
        if sleeping then
            schedule_sleep()
        end
        return
    end
    if S.search.id ~= nil and req_id == S.search.id then
        S.search.id = nil
        S.search.waiting_wifi = false
        if not ok or status == 0 then
            S.search.state = "error"
            S.search.error = L("网络连接失败，请稍后重试", "Network failed; try again")
        elseif status == 429 then
            S.search.state = "error"
            S.search.error = L("搜索过于频繁，请稍后再试", "Too many searches; try later")
        elseif status < 200 or status >= 300 or type(payload) ~= "string" then
            S.search.state = "error"
            S.search.error = L("城市搜索服务暂时不可用", "City search is unavailable")
        else
            local decoded_ok, decoded = pcall(json.decode, payload)
            local results = decoded_ok and parse_geocoding_results(decoded) or {}
            S.search.results = results
            S.search.error = nil
            S.search.state = #results > 0 and "results" or "empty"
        end
        if S.screen == "search" then
            present("page")
        end
        if sleeping then
            schedule_sleep()
        end
        return
    end
    if S.reverse_id ~= nil and req_id == S.reverse_id then
        S.reverse_id = nil
        local city = nil
        if ok and status == 200 and type(payload) == "string" then
            local decoded_ok, decoded = pcall(json.decode, payload)
            if decoded_ok then
                city = parse_reverse_city(decoded)
            end
        end
        if city then
            S.city = city
            S.city_source = "osm"
            S.reverse_state = "idle"
            mark_dirty()
            persist()
            if S.watch.active then
                schedule_sleep()
            end
            present("page")
        else
            S.reverse_state = "error"
        end
        if sleeping then
            schedule_sleep()
        end
        return
    end
    if req_id ~= S.pending_id then
        if sleeping then
            schedule_sleep()
        end
        return
    end
    S.pending_id = nil
    local success = false
    if not ok or status == 0 then
        S.fetch_state = "error"
        S.fetch_error = L("网络连接失败，已保留旧天气", "Network failed; previous weather kept")
    elseif status == 429 then
        S.fetch_state = "error"
        S.fetch_error = L("请求过于频繁，请稍后再试", "Too many requests; try later")
    elseif status < 200 or status >= 300 then
        S.fetch_state = "error"
        S.fetch_error = L("天气服务暂时不可用", "Weather service is unavailable")
    elseif type(payload) ~= "string" then
        S.fetch_state = "error"
        S.fetch_error = L("天气响应格式错误", "Invalid weather response")
    else
        local decoded_ok, decoded = pcall(json.decode, payload)
        local weather = decoded_ok and extract_weather(decoded) or nil
        if weather then
            S.weather = weather
            S.fetch_state = "idle"
            S.fetch_error = nil
            S.notice = nil
            S.waiting_wifi = false
            mark_dirty()
            persist()
            success = true
            start_reverse_lookup()
            S.hour_page = 0
            S.hour_selected = 1
            S.day_selected = 1
        else
            S.fetch_state = "error"
            S.fetch_error = L("天气响应不完整，已保留旧天气", "Incomplete weather response; previous data kept")
        end
    end
    if S.watch.active then
        if success then
            S.watch.refresh_count = S.watch.refresh_count + 1
            if S.watch.refresh_count >= 6 then
                S.watch.refresh_count = 0
                schedule_sleep()
                present("full")
                return
            end
        end
        schedule_sleep()
        present("page")
    else
        schedule_nonwatch()
        present("page")
    end
end

function on_exit()
    cleanup_app()
end

function leave_app()
    cleanup_app()
end

return {
    state = function()
        return S
    end,
    url = api_url,
    draw = draw_current,
    hits = function()
        return hits
    end,
    actions = ACT,
    persist = persist,
    cleanup = cleanup_app,
    parse_weather = extract_weather,
    search_url = geocoding_url,
    parse_search = parse_geocoding_results,
    parse_ip = parse_ip_location,
    ip_url = function()
        return IP.provider_url(IP_LOOKUP_PROVIDERS[1])
    end,
    ip_urls = function()
        local urls = {}
        for _, provider in ipairs(IP_LOOKUP_PROVIDERS) do
            urls[#urls + 1] = IP.provider_url(provider)
        end
        return urls
    end,
}
