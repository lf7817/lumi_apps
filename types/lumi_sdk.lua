---@meta
--- Lumi Read Pico (read_0) DAP v1 / Lua 5.4 SDK 类型定义与智能补全声明
--- 配合 VS Code / Cursor 的 Lua (sumneko.lua) 扩展使用，开箱即得完整参数提示与中文文档。

-- ============================================================================
-- 全局生命周期与事件回调（在 src/main.lua 中按需定义）
-- ============================================================================

--- 应用加载完成后调用一次。
---@type fun()?
on_init = nil

--- 每帧重绘时调用；仅在此回调中调用 `gfx.*` 绘图函数有效。
---@type fun()?
on_draw = nil

--- 触摸事件回调。
--- 默认触发 `"down"` 与 `"up"`；调用 `sys.drag_mode(true)` 后额外触发 `"move"`。
---@type fun(ev: "down"|"move"|"up", x: integer, y: integer)?
on_touch = nil

--- 水平滑动事件回调：`dir = -1` 左滑，`1` 右滑。
---@type fun(dir: -1|1)?
on_swipe = nil

--- 垂直滑动事件回调：`dir = -1` 上滑，`1` 下滑。
---@type fun(dir: -1|1)?
on_vswipe = nil

--- 屏下物理按键或边缘标签点按回调：`0` 左/上键，`2` 右/下键（中键 `1` 由系统保留返回首页）。
---@type fun(key: 0|2)?
on_key = nil

--- 蓝牙翻页器事件回调（需先调用 `sys.ble_capture(true)`）。
---@type fun(action: "prev"|"next")?
on_ble = nil

--- 定时器到期回调。`timer_id` 为 `0`（`sys.set_timer`）或 `1..7`（`sys.timer_start`）。
---@type fun(now_ms: integer, timer_id: integer)?
on_timer = nil

--- 异步 HTTP/HTTPS 完成回调。
--- - `ok == true` 表示请求完成且状态码为 `2xx`；
--- - `payload` 在下载成功时为沙盒路径，在内存请求时透传响应正文（含非 2xx），底层连接错误时为错误码；
--- - `headers` 为小写键表，多条 `set-cookie` 以 `\n` 拼接。
---@type fun(req_id: integer, ok: boolean, status: integer, payload: string, headers: table<string, string>)?
on_net = nil

--- Wi-Fi 连接状态或 SSID 变化通知。
---@type fun(connected: boolean, ssid: string)?
on_wifi = nil

--- `ui.input()` 系统托管软键盘确认或取消回调。
---@type fun(ok: boolean, text: string)?
on_input = nil

--- 开启 `sys.doze(true)` 进入打盹浅睡后，被电源键唤醒时回调。
---@type fun()?
on_wake = nil

--- 应用退出前调用，适合持久化最终状态。
---@type fun()?
on_exit = nil

-- ============================================================================
-- 通用类型别名
-- ============================================================================

---@alias LumiFlushMode "page"|"fast"|"diff"|"full"|"gray"
---@alias LumiAlign 0|1|2
---@alias LumiImageFit "fit"|"fill"|"cover"
---@alias LumiHttpMethod "GET"|"POST"|"PUT"|"PATCH"|"DELETE"|"HEAD"
---@alias LumiIconName
---| "home" | "info" | "back" | "ret" | "refresh" | "plus" | "minus" | "check"
---| "x" | "trash" | "clock" | "timer" | "bell" | "wifi" | "image" | "apps"
---| "chev" | "reset" | "play" | "star" | "mark" | "quote" | "pen" | "moon"
---| "sun" | "rotate" | "bolt" | "swap" | "power" | "lock" | "first" | "last"
---| "sliders"

-- ============================================================================
-- 1. gfx — 墨水屏绘图与刷新
-- ============================================================================

---@class LumiGfxColors
---@field PAPER integer   255（纯白 / 纸底色）
---@field SURFACE integer 204（浅灰 / 卡片与次级按钮底色）
---@field RULE integer    187（分隔线、弱边框）
---@field PRESS integer   170（按钮按下态 / 禁用态）
---@field LINE integer    153（进度条轨道、输入框描边）
---@field MUTED integer   87（中深灰 / 辅助说明字）
---@field INK integer     13（纯黑 / 正文、标题与主按钮底色）

---@class LumiGfx
---@field G LumiGfxColors 语义主题灰度常量表
gfx = {}

--- 返回当前应用可用逻辑画布宽高。
--- 默认显示 34px 三键标签时：竖屏 `684, 1182`，横屏 `1182, 684`；
--- 隐藏标签后：竖屏 `684, 1216`，横屏 `1216, 684`。
---@return integer w
---@return integer h
function gfx.size() end

--- 用指定灰度清屏。
---@param gray? integer 0..255，默认 `gfx.G.PAPER`
function gfx.clear(gray) end

--- 填充直角矩形。
---@param x integer
---@param y integer
---@param w integer
---@param h integer
---@param gray? integer 默认 `gfx.G.INK`
function gfx.fill(x, y, w, h, gray) end

--- 填充圆角矩形。
---@param x number
---@param y number
---@param w number
---@param h number
---@param radius number 圆角半径
---@param gray? integer 默认 `gfx.G.SURFACE`
function gfx.rrect(x, y, w, h, radius, gray) end

--- 绘制圆角矩形描边。
---@param x number
---@param y number
---@param w number
---@param h number
---@param radius number
---@param border_w? number 线宽，默认 `2.0`
---@param gray? integer 默认 `gfx.G.INK`
function gfx.ring(x, y, w, h, radius, border_w, gray) end

--- 绘制实心圆。
---@param cx number 圆心 X
---@param cy number 圆心 Y
---@param r number 半径
---@param gray? integer 默认 `gfx.G.INK`
function gfx.circle(cx, cy, r, gray) end

--- 绘制线段。
---@param x0 number
---@param y0 number
---@param x1 number
---@param y1 number
---@param width? number 线宽，默认 `2.0`
---@param gray? integer 默认 `gfx.G.INK`
function gfx.line(x0, y0, x1, y1, width, gray) end

--- 绘制单行文字。`y` 为 `1.15 * px` 行盒顶边（按钮居中：`y = btn_y + (btn_h - px * 1.15) / 2`）。
---@param x number
---@param y number
---@param str string
---@param px? number 字号（10..260），默认 `28`
---@param bold? boolean 是否加粗，默认 `false`
---@param gray? integer 默认 `gfx.G.INK`
---@param align? LumiAlign `0` 左 / `1` 中 / `2` 右，默认 `0`
---@param max_w? number 大于 0 时超宽自动截断加省略号
function gfx.text(x, y, str, px, bold, gray, align, max_w) end

--- 测量单行文字像素宽度。
---@param str string
---@param px? number 默认 `28`
---@param bold? boolean 默认 `false`
---@return number width
function gfx.text_w(str, px, bold) end

--- 自动换行绘制多行文本（保留 `\n` 分段，支持 `byte_off` 零拷贝续排）。
---@param x number
---@param y number
---@param max_w number
---@param str string
---@param px? number 默认 `24`
---@param bold? boolean 默认 `false`
---@param gray? integer 默认 `gfx.G.INK`
---@param max_lines? integer 默认 `4`
---@param align? LumiAlign 默认 `0`
---@param byte_off? integer 1-based 起始字节偏移，默认 `1`
---@param line_h? number 自定义行高像素，`0` 使用默认
---@return integer lines 实际绘制行数
---@return integer next_byte_off 下一页起始 1-based 字节偏移
function gfx.text_lines(x, y, max_w, str, px, bold, gray, max_lines, align, byte_off, line_h) end

--- 仅测量多行文本分页，不绘图。
---@param max_w number
---@param str string
---@param px? number 默认 `24`
---@param bold? boolean 默认 `false`
---@param max_lines? integer 默认 `20`
---@param byte_off? integer 1-based 起始字节偏移，默认 `1`
---@return integer lines
---@return integer next_byte_off
function gfx.measure_lines(max_w, str, px, bold, max_lines, byte_off) end

--- 绘制内置矢量图标。
---@param name LumiIconName
---@param x number
---@param y number
---@param size? number 默认 `28`
---@param stroke_w? number 线宽，默认 `2.2`
---@param gray? integer 默认 `gfx.G.INK`
function gfx.icon(name, x, y, size, stroke_w, gray) end

--- 解码并绘制沙盒 `data/` 中的 JPEG/PNG 图片（C 层解码 + 4×4 Bayer 抖动，不占 Lua 堆）。
---@param rel_path string 沙盒相对路径
---@param x integer
---@param y integer
---@param w integer
---@param h integer
---@param fit? LumiImageFit `"fit"`（默认）或 `"fill"` / `"cover"`
---@return boolean ok
---@return integer|string iw_or_err 成功返回解码宽，失败返回错误码
---@return integer? ih 成功返回解码高
function gfx.image(rel_path, x, y, w, h, fit) end

--- 绘制带白边的二维码。
---@param x integer
---@param y integer
---@param size integer 边长（需 `>= 42`）
---@param text string
---@param dark_gray? integer 默认 `gfx.G.INK`
---@param light_gray? integer 默认 `gfx.G.PAPER`
---@return boolean ok
function gfx.qr(x, y, size, text, dark_gray, light_gray) end

--- 调度墨水屏刷新（多次调用按 `full > gray > page > diff/fast` 合并）。
---@param mode? LumiFlushMode 默认 `"page"`
---@param x? integer 可选局部脏矩形 X
---@param y? integer 可选局部脏矩形 Y
---@param w? integer 可选局部脏矩形宽
---@param h? integer 可选局部脏矩形高
function gfx.flush(mode, x, y, w, h) end

--- 低延迟连续 DU 涂鸦打点（不触发 `on_draw`，每轮主循环推 1 相）。
---@param x integer
---@param y integer
---@param w integer
---@param h integer
---@param black boolean `true` 压黑，`false` 擦白
function gfx.du(x, y, w, h, black) end

--- 登记连续 DU 涂鸦收尾包围盒，抬手闲置 700ms 后自动快灰阶整理残影。
---@param x integer
---@param y integer
---@param w integer
---@param h integer
function gfx.du_end(x, y, w, h) end

-- ============================================================================
-- 2. sys — 系统、定时器、音效与硬件控制
-- ============================================================================

---@class LumiTime
---@field year integer
---@field month integer
---@field day integer
---@field hour integer
---@field min integer
---@field sec integer
---@field wday integer 0=周日..6=周六
---@field unix integer UTC 时间戳
---@field ok boolean 时间是否已同步有效

---@class LumiMemStats
---@field used integer 已用字节
---@field peak integer 峰值字节
---@field limit integer 上限字节（393216）
---@field free integer 剩余可用字节

---@class LumiOrient
---@field land boolean 是否横屏
---@field flip boolean 是否倒置 180°
---@field w integer 整屏逻辑宽
---@field h integer 整屏逻辑高

---@class LumiAppInfo
---@field id string appId
---@field name string 本地化应用名
---@field version string 版本号
---@field from_sd boolean 是否从 SD 卡 `.dap` 加载
---@field signed boolean 是否通过官方签名校验
---@field capabilities string[] 清单声明的能力列表

---@class LumiReadStats
---@field book_count integer
---@field has_book boolean
---@field title string
---@field author string
---@field chapter string
---@field chapter_idx integer 1-based，无书为 0
---@field chapters integer
---@field pct integer 0..100
---@field today_min integer
---@field goal_min integer
---@field goal_pct integer
---@field session_min integer
---@field streak integer 连续阅读天数
---@field month_min integer
---@field month_days integer

---@class LumiSys
sys = {}

--- 获取本地时间与时间戳。
---@return LumiTime
function sys.time() end

--- 获取系统开机以来的单调毫秒数。
---@return integer
function sys.millis() end

--- 获取电池电量百分比与 USB 充电状态。
---@return integer pct 0..100
---@return boolean charging
function sys.battery() end

--- 蜂鸣器播放指定频率音调。
---@param freq? integer 200..8000 Hz，默认 2000
---@param dur_ms? integer 10..1500 ms，默认 100
function sys.beep(freq, dur_ms) end

--- 播放系统提示铃声。
function sys.chime() end

--- 播放轻微按键触控滴答声。
function sys.tick() end

--- 停止当前应用触发的蜂鸣声。
function sys.beep_stop() end

--- 弹出系统底部提示条（2.2 秒自动收起）。
---@param msg string
function sys.toast(msg) end

--- 主动退出应用，返回应用页。
function sys.exit() end

--- 操作 0 号槽周期定时器（`ms <= 0` 停止，最小 100ms）。
---@param ms integer
function sys.set_timer(ms) end

--- 从 `1..7` 槽分配一个定时器（最小 100ms）。
---@param ms integer 触发间隔（ms）
---@param repeat_flag? boolean 是否周期触发，默认 `true`
---@return integer? id
---@return string? err
function sys.timer_start(ms, repeat_flag) end

--- 取消指定槽位定时器（`0..7`）。
---@param id integer
---@return boolean ok
function sys.timer_cancel(id) end

--- 清除全部 8 个定时器。
function sys.timer_clear() end

--- 返回 SDK API 版本号（当前为 `1`）。
---@return integer
function sys.api_version() end

--- 返回固件版本字符串（如 `"1.0.8"`）。
---@return string
function sys.os_version() end

--- 返回运行时能力自省表。
---@return table<string, boolean|integer>
function sys.caps() end

--- 返回当前应用元信息。
---@return LumiAppInfo
function sys.app_info() end

--- 返回 Lua 虚拟机 PSRAM 堆实时占用。
---@return LumiMemStats
function sys.mem() end

--- 写入 4 KiB 应用环形日志缓冲。
---@param msg string
function sys.log(msg) end

--- 读取全部应用环形日志文本。
---@return string
function sys.logs() end

--- 获取当前屏幕方向与整屏尺寸。
---@return LumiOrient
function sys.orientation() end

--- 临时切换应用内方向（退出应用自动恢复）。
---@param land boolean 是否横屏
---@param flip? boolean 是否倒置 180°
---@return boolean ok
function sys.set_orientation(land, flip) end

--- 查询或开关蓝牙翻页器接管（转发至 `on_ble`）。
---@param on? boolean
---@return boolean enabled
function sys.ble_capture(on) end

--- 查询 Wi-Fi 状态。
---@return boolean connected
---@return string ssid
---@return boolean wifi_on
function sys.wifi_status() end

--- 声明应用需要联网，若未连接则自动触发回连。
function sys.wifi_ensure() end

--- 退出当前应用并跳转系统 Wi-Fi 设置页。
function sys.open_wifi() end

--- 阻止自动锁屏（慎用，影响续航）。
---@param on boolean
function sys.keep_awake(on) end

--- 允许在两次定时器之间自动浅睡省电（唤醒触发 `on_wake`）。
---@param on boolean
function sys.doze(on) end

--- 开启/关闭 `on_touch("move", x, y)` 连续拖动事件。
---@param on boolean
function sys.drag_mode(on) end

--- 设置左右两颗屏下键的标签文字/内置图标名；或单参传布尔值切换三键标签显隐。
---@overload fun(visible: boolean)
---@param left? string|LumiIconName|false 左/上键标签（`nil`/`""` 隐藏）
---@param right? string|LumiIconName|false 右/下键标签（`nil`/`""` 隐藏）
function sys.keys(left, right) end

--- 查询或切换屏下三键标签显隐（隐藏释放 34px 边缘并整屏重绘）。
---@param on? boolean
---@return boolean visible
function sys.keys_visible(on) end

--- 返回系统当前语言代码（如 `"zh-CN"`, `"zh-TW"`, `"en"`, `"ja"`）。
---@return string
function sys.lang() end

--- 查询系统内置翻译词条，未命中返回原文。
---@param zh_str string
---@return string
function sys.tr(zh_str) end

--- 返回当前系统是否开启深色模式。
---@return boolean
function sys.dark() end

--- 返回当前阅读进度与统计数据。
---@return LumiReadStats
function sys.read_stats() end

-- ============================================================================
-- 3. fs — 沙盒文件系统与包内只读资源
-- ============================================================================

---@class LumiFileStat
---@field size integer
---@field is_dir boolean
---@field mtime integer

---@class LumiDirEntry
---@field name string
---@field size integer
---@field is_dir boolean

---@class LumiFs
fs = {}

--- 一次性读取沙盒文件（上限 256 KiB）。
---@param rel string 相对路径（映射到 `/sdcard/apps/data/<appId>/<rel>`）
---@return string? data
---@return string? err
function fs.read(rel) end

--- 原子写入沙盒文件（上限 256 KiB，自动建父目录）。
---@param rel string
---@param data string
---@return boolean ok
---@return string? err
function fs.write(rel, data) end

--- 判断沙盒路径是否存在。
---@param rel string
---@return boolean
function fs.exists(rel) end

--- 删除沙盒内文件。
---@param rel string
---@return boolean
function fs.remove(rel) end

--- 列出沙盒目录下文件名（跳过点文件，最多 64 项）。
---@param sub? string 子目录相对路径
---@return string[]
function fs.list(sub) end

--- 获取沙盒文件/目录信息。
---@param rel string
---@return LumiFileStat?
function fs.stat(rel) end

--- 递归创建沙盒内目录。
---@param rel string
---@return boolean ok
---@return string? err
function fs.mkdir(rel) end

--- 移动或重命名沙盒内文件。
---@param old_rel string
---@param new_rel string
---@return boolean ok
---@return string? err
function fs.rename(old_rel, new_rel) end

--- 分块读取沙盒大文件（单次上限 64 KiB）。
---@param rel string
---@param offset? integer 默认 `0`
---@param len? integer 默认 `4096`，上限 `65536`
---@return string? data
---@return string? err
function fs.read_chunk(rel, offset, len) end

--- 分块写入沙盒大文件（单次上限 64 KiB）。
---@param rel string
---@param offset integer 字节偏移，`-1` 表示追加
---@param data string
---@param truncate? boolean 为 `true` 时清空重写
---@return integer? written
---@return string? err
function fs.write_chunk(rel, offset, data, truncate) end

--- 分页列出沙盒目录详细条目。
---@param sub? string
---@param cursor? integer 默认 `0`
---@param limit? integer 默认 `64`，最大 `128`
---@return LumiDirEntry[] entries
---@return integer? next_cursor
function fs.readdir(sub, cursor, limit) end

--- 读取当前 `.dap` 包内 `payload/<rel>` 只读资源（上限 128 KiB）。
---@param rel string
---@return string? data
---@return string? err
function fs.read_asset(rel) end

-- ============================================================================
-- 4. kv — 原子键值存储
-- ============================================================================

---@class LumiKv
kv = {}

--- 读取键值（存储于沙盒 `.kv.json`，上限 64 KiB）。
---@generic T
---@param key string
---@param default? T
---@return any
function kv.get(key, default) end

--- 原子写入键值（支持 string / number / boolean / table；`nil` 等价删除）。
---@param key string
---@param value any
---@return boolean ok
---@return string? err
function kv.set(key, value) end

--- 删除指定键。
---@param key string
---@return boolean ok
---@return string? err
function kv.delete(key) end

--- 返回所有键名数组。
---@return string[]
function kv.keys() end

--- 清空所有键值。
---@return boolean ok
---@return string? err
function kv.clear() end

-- ============================================================================
-- 5. json — JSON 编解码
-- ============================================================================

---@class LumiJson
json = {}

--- 解码 JSON 字符串（最大嵌套 16 层）。
---@param str string
---@return any value
---@return string? err
function json.decode(str) end

--- 编码为紧凑 JSON 字符串。
---@param val any
---@return string?
function json.encode(val) end

-- ============================================================================
-- 6. net — 异步 HTTP / HTTPS 网络（4 并发槽位）
-- ============================================================================

---@class LumiNetRequestOpts
---@field url string `http://` 或 `https://`（< 1024 B）
---@field method? LumiHttpMethod 默认 `"GET"`
---@field headers? table<string, string> 最多 12 条，单条 ≤4 KiB，总计 ≤6 KiB
---@field body? string 请求体（≤64 KiB）
---@field save_to? string 沙盒相对路径（设置后转为流式下载，上限 8 MiB）
---@field max_bytes? integer 内存响应上限（默认 128 KiB，最大 256 KiB）
---@field timeout_ms? integer 超时毫秒（1000..60000，默认 15000）
---@field follow_redirects? boolean 默认 `true`
---@field max_redirects? integer 默认 `4`（0..8）
---@field ua? string 自定义 User-Agent（≤63 B）
---@field insecure? boolean 是否跳过 TLS 证书校验（仅限内网自签，默认 `false`）

---@class LumiNetStatus
---@field wifi_on boolean
---@field connected boolean
---@field ssid string
---@field level integer 信号强度
---@field active integer 当前活跃请求数
---@field max_slots integer 最大并发槽位（4）

---@class LumiNet
net = {}

--- 发起异步 HTTP/HTTPS 请求，结果回调 `on_net`。
---@param opts LumiNetRequestOpts
---@return integer? req_id
---@return string? err
function net.request(opts) end

--- 异步 `GET` 请求便捷封装。
---@param url string
---@param opts? LumiNetRequestOpts
---@return integer? req_id
---@return string? err
function net.get(url, opts) end

--- 异步流式下载落盘便捷封装（上限 8 MiB，不占 Lua 堆）。
---@param url string
---@param save_to string 沙盒相对路径
---@param opts? LumiNetRequestOpts
---@return integer? req_id
---@return string? err
function net.download(url, save_to, opts) end

--- 查询是否有活跃请求。
---@return boolean
function net.busy() end

--- 查询当前活跃请求数（`0..4`）。
---@return integer
function net.active() end

--- 无参查询网络总状态；传 `req_id` 查询单个请求状态（`"pending"` / `"done"` / `nil`）。
---@overload fun(): LumiNetStatus
---@param req_id integer
---@return "pending"|"done"|nil
function net.status(req_id) end

--- 取消指定请求或全部在途请求。
---@param req_id? integer
function net.cancel(req_id) end

--- 声明应用需要联网，未连接时自动拉起回连。
function net.wifi_ensure() end

--- 关闭应用并跳转系统 Wi-Fi 设置页。
function net.open_wifi() end

-- ============================================================================
-- 7. crypto — 哈希与编解码
-- ============================================================================

---@class LumiCrypto
crypto = {}

--- 计算 32 位小写十六进制 MD5。
---@param str string
---@return string
function crypto.md5(str) end

--- 计算 64 位小写十六进制 SHA-256。
---@param str string
---@return string
function crypto.sha256(str) end

--- Base64 编码（输入 ≤128 KiB）。
---@param str string
---@return string? encoded
---@return string? err
function crypto.base64_encode(str) end

--- Base64 解码（兼容标准与 URL-Safe）。
---@param str string
---@return string? decoded
---@return string? err
function crypto.base64_decode(str) end

--- RFC 3986 URL 编码。
---@param str string
---@return string? encoded
---@return string? err
function crypto.url_encode(str) end

--- URL 解码。
---@param str string
---@param plus_as_space? boolean 是否把 `+` 解码为空格
---@return string? decoded
---@return string? err
function crypto.url_decode(str, plus_as_space) end

-- ============================================================================
-- 8. library — 书库查询、指纹与入库
-- ============================================================================

---@class LumiBook
---@field id integer 0-based 书籍 ID
---@field title string
---@field author string
---@field file string 文件名
---@field format string 格式（如 `"EPUB"`, `"TXT"`）
---@field size integer 文件字节数
---@field pct integer 阅读进度 0..100
---@field chapter integer 当前章索引
---@field chapters integer 总章数
---@field byte_off integer 章内字节偏移
---@field order integer 最近阅读序
---@field fav boolean 是否收藏
---@field has_pos boolean 是否有阅读记录

---@class LumiLibrary
library = {}

--- 返回书库书籍总数（0..2048）。
---@return integer
function library.count() end

--- 返回当前在读书籍的 0-based `book_id` 或 `nil`。
---@return integer?
function library.current() end

--- 获取指定书籍信息。
---@param book_id integer
---@return LumiBook?
function library.get(book_id) end

--- 分页列出书籍。
---@param offset? integer 默认 `0`
---@param limit? integer 默认 `50`，最大 `100`
---@return LumiBook[]
function library.list(offset, limit) end

--- 不区分大小写按文件名查找 `book_id`。
---@param filename string
---@return integer?
function library.find_by_file(filename) end

--- 计算书籍文件指纹。`"koreader"` 精确兼容 KOReader `util.partialMD5`。
---@param book_id integer
---@param algo? "koreader"|"md5"|"sha256" 默认 `"koreader"`
---@return string? hex
---@return string? err
function library.hash(book_id, algo) end

--- 将沙盒中的电子书（`.epub/.txt/.mobi/.azw3/.fb2/.cbz`）原子导入 `/sdcard/books/` 并重扫书库。
---@param sandbox_rel string 沙盒内源路径
---@param dest_name? string 可选目标文件名（不含路径）
---@return boolean ok
---@return integer|string? book_id_or_err
function library.import_book(sandbox_rel, dest_name) end

-- ============================================================================
-- 9. reader — 阅读进度、书签与开书
-- ============================================================================

---@class LumiReadProgress
---@field book_id integer
---@field pct integer 0..100
---@field percentage number 0.0..1.0
---@field chapter integer
---@field chapters integer
---@field byte_off integer
---@field file_size integer
---@field has_pos boolean

---@class LumiSetProgressOpts
---@field pct? integer 0..100
---@field percentage? number 0.0..1.0（KOReader 格式）
---@field chapter? integer
---@field byte_off? integer

---@class LumiBookmark
---@field book_id integer
---@field chapter integer
---@field frac number 章内比例 0.0..1.0
---@field text string 摘录预览

---@class LumiReader
reader = {}

--- 获取书籍阅读进度（默认当前在读书）。
---@param book_id? integer
---@return LumiReadProgress?
function reader.get_progress(book_id) end

--- 更新并持久化书籍阅读进度。
---@param book_id integer
---@param opts LumiSetProgressOpts
---@return boolean ok
---@return string? err
function reader.set_progress(book_id, opts) end

--- 关闭当前应用并直接使用系统原生阅读器打开该书。
---@param book_id integer
---@return boolean ok
function reader.open(book_id) end

--- 获取书签列表（省略 `book_id` 返回全库书签）。
---@param book_id? integer
---@return LumiBookmark[]
function reader.bookmarks(book_id) end

-- ============================================================================
-- 10. quotes — 系统书摘管理
-- ============================================================================

---@class LumiQuote
---@field index integer 0-based 索引
---@field text string 书摘正文
---@field book string 书名
---@field chapter string 章节名
---@field book_hash integer
---@field created_at integer

---@class LumiQuotes
quotes = {}

--- 返回系统书摘总数。
---@return integer
function quotes.count() end

--- 获取全部系统书摘列表。
---@return LumiQuote[]
function quotes.list() end

--- 删除指定索引书摘并同步卡上文件。
---@param index integer 0-based
---@return boolean ok
function quotes.delete(index) end

--- 关闭当前应用并跳转打开该书摘对应的书籍位置。
---@param index integer 0-based
---@return boolean ok
function quotes.open(index) end

-- ============================================================================
-- 11. alarm — 系统闹钟管理
-- ============================================================================

---@class LumiAlarmItem
---@field id integer
---@field enabled boolean
---@field hour integer 0..23
---@field min integer 0..59
---@field repeat_mask integer bit0..bit6 对应周日..周六，0 为单次
---@field label string

---@class LumiAlarm
alarm = {}

--- 获取系统闹钟列表。
---@return LumiAlarmItem[]
function alarm.list() end

--- 新增系统闹钟（同步写入硬件 PMU RTC）。
---@param hour integer 0..23
---@param min integer 0..59
---@param repeat_mask? integer 默认 `0`
---@param label? string 默认 `"闹钟"`
---@return integer? id
function alarm.add(hour, min, repeat_mask, label) end

--- 修改系统闹钟。
---@param id integer
---@param enabled boolean
---@param hour integer
---@param min integer
---@param repeat_mask? integer
---@param label? string
---@return boolean ok
function alarm.update(id, enabled, hour, min, repeat_mask, label) end

--- 删除系统闹钟。
---@param id integer
---@return boolean ok
function alarm.remove(id) end

--- 查询距下一次闹钟响铃的剩余秒数与闹钟信息。
---@return integer? sec
---@return integer? hour
---@return integer? min
---@return string? label
function alarm.next() end

--- 获取闹钟蜂鸣主频（Hz）。
---@return integer
function alarm.tone_hz() end

--- 设置闹钟蜂鸣主频（Hz）。
---@param hz integer
function alarm.set_tone_hz(hz) end

--- 获取闹钟预设铃声编号。
---@return integer
function alarm.ring() end

--- 设置闹钟预设铃声编号。
---@param ring_id integer
function alarm.set_ring(ring_id) end

-- ============================================================================
-- 12. lock — 自定义锁屏与动态覆盖层
-- ============================================================================

---@class LumiLockStatus
---@field active boolean 当前是否正使用应用自定义锁屏
---@field style integer 当前系统锁屏样式编号（4 为应用壁纸）
---@field exists boolean
---@field has_image boolean
---@field has_canvas boolean
---@field has_overlay boolean
---@field owner string 设置者 appId
---@field source string `"image"` / `"canvas"` / `"none"`
---@field rev integer 修订号

---@class LumiLockOpts
---@field activate? boolean 是否立即切换系统锁屏为应用壁纸，默认 `true`
---@field clear_overlay? boolean 是否同时清除已有覆盖层，默认 `false`

---@class LumiLockOverlaySpec
---@field base? "auto"|"image"|"canvas"|"paper"|"ink"|"title"|"cover"|"shelf"|"wall"|"read"
---@field hide_wake_tab? boolean
---@field quotes? string[] 最多 64 条轮换语录
---@field quote_mode? "seq"|"daily"|"random"
---@field items? table[] 最多 24 个声明式绘制元素

---@class LumiLock
lock = {}

--- 查询当前自定义锁屏状态。
---@return LumiLockStatus
function lock.status() end

--- 将沙盒内 JPEG/PNG（≤8 MiB）设为自定义锁屏底图。
---@param rel_path string
---@param opts? LumiLockOpts
---@return boolean ok
---@return string? err
function lock.set_image(rel_path, opts) end

--- 抓取当前应用画面作为自定义锁屏底图（自动适配深色正色）。
---@param opts? LumiLockOpts
---@return boolean ok
---@return string? err
function lock.capture(opts) end

--- 设置声明式动态覆盖层（锁屏时系统原生实时渲染变量，≤16 KiB）。
---@param spec_or_json LumiLockOverlaySpec|string
---@param opts? LumiLockOpts
---@return boolean ok
---@return string? err
function lock.set_overlay(spec_or_json, opts) end

--- 清除自定义锁屏并恢复用户原锁屏样式。
---@param what? "all"|"image"|"overlay" 默认 `"all"`
---@return boolean ok
function lock.clear(what) end

-- ============================================================================
-- 13. ui — 系统托管控件
-- ============================================================================

---@class LumiUiInputOpts
---@field title? string 标题（≤47 B）
---@field value? string 初始值（≤191 B）
---@field placeholder? string 占位提示（≤63 B）
---@field max_len? integer 最大长度（1..190，默认 128）
---@field password? boolean 是否密码掩码模式

---@class LumiUi
ui = {}

--- 调起系统原生多语言软键盘，结束后触发 `on_input(ok, text)`。
---@param opts_or_title LumiUiInputOpts|string
---@return boolean ok
function ui.input(opts_or_title) end

-- ============================================================================
-- 14. zip — 流式 ZIP / EPUB 打包
-- ============================================================================

---@class LumiZipEntry
---@field name string 归档内相对路径（< 127 B，不含 `..`）
---@field data? string 内存数据（与 `file` 二选一）
---@field file? string 沙盒相对路径（C 层 4 KiB 流式读取，不占 Lua 堆）

---@class LumiZip
zip = {}

--- 流式打包无压缩 `STORE` ZIP/EPUB 并原子落盘至沙盒（最多 256 条目，单包上限 16 MiB）。
---@param out_rel string
---@param entries LumiZipEntry[]
---@return boolean ok
---@return integer|string total_bytes_or_err
function zip.pack(out_rel, entries) end
