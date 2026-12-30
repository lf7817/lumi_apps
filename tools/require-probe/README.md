# Require Probe

用于确认目标固件是否提供官方 SDK 的沙盒 `require`。

```bash
python3 tools/pack_dap.py tools/require-probe -o dist
```

把 `dist/lf7817.require-probe.dap` 复制到设备的 `/sdcard/apps/`，在「设置 → 未知来源应用」中允许本地包后启动。

探针会显示：

- 固件版本和 API 版本
- `sys.caps().require`
- `type(require)`
- `require("lib.probe")` 是否成功
- 第二次 `require` 是否返回同一张表
- 不存在的模块是否被拒绝

全部通过时显示 `PASS`；否则按行查看失败项。右侧物理键可重新检测，左侧物理键退出。
