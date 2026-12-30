export interface BrowserLuaConfig {
  appDir: string;
  dataDir: string;
  panelWidth: number;
  panelHeight: number;
  appId: string;
  appName: string;
  lang?: string;
  version?: string;
  capabilities?: string[];
}

const INPUT_LOOP_MARKER = "\nfor line in host_io.lines() do";

const ADAPTER_HEADER = String.raw`
local __lumi_output = {}
local __lumi_host_io = io
local __lumi_host_os = os

local function __lumi_read_bytes(path)
  local encoded = __lumi_host_read_bytes(path)
  if encoded == "-" then
    return nil
  end
  return (encoded:gsub("..", function(value)
    return string.char(tonumber(value, 16))
  end))
end

local function __lumi_write_bytes(path, data)
  local encoded = data:gsub(".", function(value)
    return string.format("%02x", string.byte(value))
  end)
  return __lumi_host_write_bytes(path, encoded)
end

__lumi_host_io.stdout = {
  write = function(self, ...)
    for index = 1, select("#", ...) do
      __lumi_output[#__lumi_output + 1] = tostring(select(index, ...))
    end
    return self
  end,
  flush = function(self)
    return self
  end,
}

__lumi_host_io.open = function(path, mode)
  mode = mode or "r"
  if mode:find("w", 1, true) or mode:find("a", 1, true) then
    local file = {}
    function file:write(...)
      local chunks = {}
      for index = 1, select("#", ...) do
        chunks[#chunks + 1] = tostring(select(index, ...))
      end
      local ok = __lumi_write_bytes(path, table.concat(chunks))
      if not ok then
        return nil, "write failed"
      end
      return self
    end
    function file:close()
      return true
    end
    return file
  end

  local data = __lumi_read_bytes(path)
  if data == nil then
    return nil, "No such file or directory"
  end
  return {
    read = function(self, format)
      if format == nil or format == "a" or format == "*a" then
        return data
      end
      return nil
    end,
    close = function(self)
      return true
    end,
  }
end

__lumi_host_os.remove = function(path)
  local ok = __lumi_host_remove(path)
  if ok then
    return true
  end
  return nil, "No such file or directory"
end

package.preload.lfs = function()
  return {
    dir = function(path)
      local entries = __lumi_host_list(path) or {}
      local index = 0
      return function()
        index = index + 1
        return entries[index]
      end
    end,
  }
end
`;

const ADAPTER_FOOTER = String.raw`
function __lumi_dispatch_line(line)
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
  return __lumi_take_output()
end

function __lumi_take_output()
  local result = host_table.concat(__lumi_output)
  __lumi_output = {}
  return result
end
`;

function luaString(value: string): string {
  return JSON.stringify(value);
}

function luaValue(value: string | number): string {
  return typeof value === "number" ? String(value) : luaString(value);
}

export function buildBrowserLua(
  runtimeSource: string,
  config: BrowserLuaConfig,
): string {
  const markerIndex = runtimeSource.indexOf(INPUT_LOOP_MARKER);
  if (markerIndex < 0) {
    throw new Error(
      "simulator_runtime.lua no longer contains the expected stdin loop",
    );
  }
  const runtimeWithoutInputLoop = runtimeSource.slice(0, markerIndex);
  const args = [
    config.appDir,
    config.dataDir,
    config.panelWidth,
    config.panelHeight,
    config.appId,
    config.appName,
    config.lang ?? "zh",
    config.version ?? "1.0.0",
    JSON.stringify(config.capabilities ?? []),
  ]
    .map(luaValue)
    .join(", ");
  return [
    ADAPTER_HEADER,
    `arg = {${args}}`,
    runtimeWithoutInputLoop,
    ADAPTER_FOOTER,
  ].join("\n");
}
