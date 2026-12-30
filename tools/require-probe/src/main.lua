local G = gfx.G
local state = {}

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

local function run_probe()
    local caps = nil
    if type(sys.caps) == "function" then
        local called, value = pcall(sys.caps)
        if called and type(value) == "table" then
            caps = value
        end
    end

    local require_type = type(require)
    local caps_require = caps and caps.require or nil
    local module_ok = false
    local cache_ok = false
    local missing_rejected = false

    if require_type == "function" then
        local first_ok, first_module = pcall(require, "lib.probe")
        module_ok = first_ok
            and type(first_module) == "table"
            and first_module.marker == "LF7817_REQUIRE_OK"
            and first_module.add(2, 3) == 5

        local second_ok, second_module = pcall(require, "lib.probe")
        cache_ok = module_ok
            and second_ok
            and first_module == second_module

        local missing_loaded = pcall(require, "lib.probe.missing")
        missing_rejected = not missing_loaded
    end

    state = {
        firmware = type(sys.os_version) == "function"
            and tostring(sys.os_version()) or "unknown",
        api = type(sys.api_version) == "function"
            and tostring(sys.api_version()) or "missing",
        caps_require = value_text(caps_require),
        require_type = require_type,
        module_ok = module_ok,
        cache_ok = cache_ok,
        missing_rejected = missing_rejected,
        overall = caps_require == true
            and require_type == "function"
            and module_ok
            and cache_ok
            and missing_rejected,
    }
end

local function update_keys()
    local width, height = gfx.size()
    if width > height then
        sys.keys("重新检测", "退出")
    else
        sys.keys("退出", "重新检测")
    end
end

local function draw_row(width, label, value, y, color)
    gfx.text(32, y, label, 22, false, G.MUTED)
    gfx.text(width - 32, y, value, 24, true, color or G.INK, 2)
end

function on_init()
    run_probe()
    update_keys()
end

function on_draw()
    update_keys()
    local width, height = gfx.size()
    gfx.clear(G.PAPER)
    gfx.text(round(width / 2), 42, "REQUIRE PROBE", 36, true, G.INK, 1)
    gfx.text(
        round(width / 2),
        98,
        state.overall and "Firmware require check: PASS"
            or "Firmware require check: CHECK",
        24,
        true,
        state.overall and G.INK or G.MUTED,
        1
    )

    local y = 180
    draw_row(width, "Firmware", state.firmware, y)
    draw_row(width, "API version", state.api, y + 72)
    draw_row(width, "sys.caps().require", state.caps_require, y + 144)
    draw_row(width, "type(require)", state.require_type, y + 216)
    draw_row(width, "require lib.probe", state.module_ok and "OK" or "FAIL", y + 288)
    draw_row(width, "require cache", state.cache_ok and "REUSED" or "FAIL", y + 360)
    draw_row(
        width,
        "missing module",
        state.missing_rejected and "REJECTED" or "FAIL",
        y + 432
    )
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
        run_probe()
        update_keys()
        gfx.flush("page")
    end
end
