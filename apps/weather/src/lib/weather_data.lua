local WeatherData = {}

local function I(value)
    return math.floor((tonumber(value) or 0) + 0.5)
end

local function finite(value)
    return type(value) == "number"
        and value == value
        and value ~= math.huge
        and value ~= -math.huge
        and math.abs(value) < 1000000000000
end

local function weather_kind(code)
    code = I(code)
    if code == 0 then
        return "clear"
    elseif code == 1 then
        return "mostly"
    elseif code == 2 then
        return "partly"
    elseif code == 3 then
        return "cloudy"
    elseif code == 45 or code == 48 then
        return "fog"
    elseif code == 51 or code == 53 or code == 55
        or code == 56 or code == 57 then
        return "drizzle"
    elseif code == 61 or code == 63 or code == 65
        or code == 66 or code == 67 or code == 80
        or code == 81 or code == 82 then
        return "rain"
    elseif code == 71 or code == 73 or code == 75
        or code == 77 or code == 85 or code == 86 then
        return "snow"
    elseif code == 95 or code == 96 or code == 97 or code == 99 then
        return "thunder"
    end
    return "cloudy"
end

local function valid_location(location)
    if type(location) ~= "table" then
        return nil
    end
    local lat = tonumber(location.lat)
    local lon = tonumber(location.lon)
    if not finite(lat) or not finite(lon)
        or lat < -90 or lat > 90 or lon < -180 or lon > 180 then
        return nil
    end
    return {lat = lat, lon = lon}
end

local function sanitize_city(value)
    if type(value) ~= "string" then
        return nil
    end
    value = value:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    if value == "" or #value > 96 or value:find("[%c]") then
        return nil
    end
    return value
end

local function parse_reverse_city(data, is_zh)
    if type(data) ~= "table" then
        return nil
    end
    local address = type(data.address) == "table" and data.address or {}
    local candidate = nil
    if is_zh and type(data.display_name) == "string" then
        for token in data.display_name:gmatch("([^,]+)") do
            token = token:gsub("^%s+", ""):gsub("%s+$", "")
            if token ~= "" and (
                token:match("市$")
                or token:match("自治州$")
                or token:match("地区$")
                or token:match("盟$")
            ) then
                candidate = token
                break
            end
        end
    end
    if not candidate then
        for _, key in ipairs({
            "city", "municipality", "town", "village",
            "county", "state", "country",
        }) do
            local value = address[key]
            if type(value) == "string" and value:match("%S") then
                candidate = value
                break
            end
        end
    end
    if not candidate and type(data.name) == "string" then
        candidate = data.name
    end
    return sanitize_city(candidate)
end

local function number_series(source, count)
    if type(source) ~= "table" then
        return nil
    end
    local output = {}
    for index = 1, count do
        local value = source[index]
        if not finite(value) then
            return nil
        end
        output[index] = value
    end
    return output
end

local function validate_weather(source)
    if type(source) ~= "table"
        or type(source.current) ~= "table"
        or type(source.hourly) ~= "table"
        or type(source.daily) ~= "table" then
        return nil
    end
    local offset = tonumber(source.utc_offset)
    local current = source.current
    local time = tonumber(current.time)
    if not finite(offset) or offset < -86400 or offset > 86400
        or not finite(time) then
        return nil
    end
    local cur = {
        time = time,
        temp = tonumber(current.temp),
        feels = tonumber(current.feels),
        humidity = tonumber(current.humidity),
        code = tonumber(current.code),
        is_day = tonumber(current.is_day),
        precip = tonumber(current.precip),
        cloud = tonumber(current.cloud),
        wind = tonumber(current.wind),
        wind_dir = tonumber(current.wind_dir),
    }
    for _, key in ipairs({
        "temp", "feels", "humidity", "code", "is_day",
        "precip", "cloud", "wind", "wind_dir",
    }) do
        if not finite(cur[key]) then
            return nil
        end
    end
    local hourly_source = source.hourly
    local daily_source = source.daily
    local hourly = {
        time = number_series(hourly_source.time, 24),
        temp = number_series(hourly_source.temp, 24),
        feels = number_series(hourly_source.feels, 24),
        prob = number_series(hourly_source.prob, 24),
        code = number_series(hourly_source.code, 24),
        wind = number_series(hourly_source.wind, 24),
        cloud = number_series(hourly_source.cloud, 24),
    }
    for _, key in ipairs({"time", "temp", "feels", "prob", "code", "wind", "cloud"}) do
        if not hourly[key] then
            return nil
        end
    end
    local daily = {
        time = number_series(daily_source.time, 7),
        code = number_series(daily_source.code, 7),
        tmax = number_series(daily_source.tmax, 7),
        tmin = number_series(daily_source.tmin, 7),
        fmax = number_series(daily_source.fmax, 7),
        fmin = number_series(daily_source.fmin, 7),
        sunrise = number_series(daily_source.sunrise, 7),
        sunset = number_series(daily_source.sunset, 7),
        prob = number_series(daily_source.prob, 7),
        wind = number_series(daily_source.wind, 7),
        wind_dir = number_series(daily_source.wind_dir, 7),
        uv = number_series(daily_source.uv, 7),
    }
    for _, key in ipairs({
        "time", "code", "tmax", "tmin", "fmax", "fmin",
        "sunrise", "sunset", "prob", "wind", "wind_dir", "uv",
    }) do
        if not daily[key] then
            return nil
        end
    end
    return {
        utc_offset = math.floor(offset),
        current = cur,
        hourly = hourly,
        daily = daily,
    }
end

local function extract_weather(root)
    if type(root) ~= "table" or type(root.current) ~= "table"
        or type(root.hourly) ~= "table" or type(root.daily) ~= "table" then
        return nil
    end
    local raw_hourly = root.hourly
    local raw_daily = root.daily
    local cur = root.current
    return validate_weather({
        utc_offset = root.utc_offset_seconds,
        current = {
            time = cur.time,
            temp = cur.temperature_2m,
            feels = cur.apparent_temperature,
            humidity = cur.relative_humidity_2m,
            code = cur.weather_code,
            is_day = cur.is_day,
            precip = cur.precipitation,
            cloud = cur.cloud_cover,
            wind = cur.wind_speed_10m,
            wind_dir = cur.wind_direction_10m,
        },
        hourly = {
            time = raw_hourly.time,
            temp = raw_hourly.temperature_2m,
            feels = raw_hourly.apparent_temperature,
            prob = raw_hourly.precipitation_probability,
            code = raw_hourly.weather_code,
            wind = raw_hourly.wind_speed_10m,
            cloud = raw_hourly.cloud_cover,
        },
        daily = {
            time = raw_daily.time,
            code = raw_daily.weather_code,
            tmax = raw_daily.temperature_2m_max,
            tmin = raw_daily.temperature_2m_min,
            fmax = raw_daily.apparent_temperature_max,
            fmin = raw_daily.apparent_temperature_min,
            sunrise = raw_daily.sunrise,
            sunset = raw_daily.sunset,
            prob = raw_daily.precipitation_probability_max,
            wind = raw_daily.wind_speed_10m_max,
            wind_dir = raw_daily.wind_direction_10m_dominant,
            uv = raw_daily.uv_index_max,
        },
    })
end

local function parse_geocoding_results(data)
    if type(data) ~= "table" or type(data.results) ~= "table" then
        return {}
    end
    local output = {}
    for _, item in ipairs(data.results) do
        if type(item) == "table"
            and finite(item.latitude) and finite(item.longitude)
            and item.latitude >= -90 and item.latitude <= 90
            and item.longitude >= -180 and item.longitude <= 180 then
            local name = sanitize_city(item.name)
            if name then
                local parts = {}
                local admin = sanitize_city(item.admin1)
                local country = sanitize_city(item.country)
                if admin and admin ~= name then
                    parts[#parts + 1] = admin
                end
                if country and country ~= name and country ~= admin then
                    parts[#parts + 1] = country
                end
                output[#output + 1] = {
                    name = name,
                    lat = item.latitude,
                    lon = item.longitude,
                    subtitle = table.concat(parts, " · "),
                }
                if #output >= 5 then
                    break
                end
            end
        end
    end
    return output
end

local function parse_ip_location(data)
    if type(data) ~= "table" or data.success == false then
        return nil
    end
    local lat = tonumber(data.latitude or data.lat)
    local lon = tonumber(data.longitude or data.lon)
    if not finite(lat) or not finite(lon)
        or lat < -90 or lat > 90 or lon < -180 or lon > 180 then
        return nil
    end
    local city = sanitize_city(data.city)
        or sanitize_city(data.cityName)
        or sanitize_city(data.city_name)
        or sanitize_city(data.region)
        or sanitize_city(data.regionName)
        or sanitize_city(data.region_name)
    if not city then
        return nil
    end
    return {lat = lat, lon = lon, city = city}
end


WeatherData.finite = finite
WeatherData.weather_kind = weather_kind
WeatherData.valid_location = valid_location
WeatherData.sanitize_city = sanitize_city
WeatherData.parse_reverse_city = parse_reverse_city
WeatherData.validate_weather = validate_weather
WeatherData.extract_weather = extract_weather
WeatherData.parse_geocoding_results = parse_geocoding_results
WeatherData.parse_ip_location = parse_ip_location

return WeatherData
