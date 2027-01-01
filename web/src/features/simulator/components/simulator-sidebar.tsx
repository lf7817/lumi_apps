import { useEffect, useRef, useState } from 'react'
import type { SimulatorController } from '../model/simulator-controller'
import type { SimulatorState } from '../model/types'

interface SimulatorSidebarProps {
  controller: SimulatorController
  state: SimulatorState
}

const connectionLabels: Record<SimulatorState['connection'], string> = {
  online: 'Lua 运行中（当前标签页独立会话）',
  connecting: '正在准备 Lua 运行时',
  retrying: '正在重试',
  offline: '模拟器不可用',
}

function downloadUrl(appId: string): string {
  return `${import.meta.env.BASE_URL}downloads/${encodeURIComponent(appId)}.dap`
}

function AppIcon({
  app,
}: {
  app: SimulatorState['apps'][number] | undefined
}) {
  const [failed, setFailed] = useState(false)

  if (!app || !app.hasIcon || !app.iconDataUrl || failed) {
    return (app?.name || app?.id || 'APP').slice(0, 3).toUpperCase()
  }
  return (
    <img
      src={app.iconDataUrl}
      alt=""
      onError={() => setFailed(true)}
    />
  )
}

function ToggleRow({
  id,
  label,
  checked,
  onChange,
}: {
  id: string
  label: string
  checked: boolean
  onChange: (checked: boolean) => void
}) {
  return (
    <label className="toggle-row" htmlFor={id}>
      <span>{label}</span>
      <input
        id={id}
        type="checkbox"
        checked={checked}
        onChange={(event) => onChange(event.target.checked)}
      />
      <span className="switch" aria-hidden="true" />
    </label>
  )
}

export function SimulatorSidebar({
  controller,
  state,
}: SimulatorSidebarProps) {
  const fileInputRef = useRef<HTMLInputElement>(null)
  const logRef = useRef<HTMLDivElement>(null)
  const app = state.currentApp

  useEffect(() => {
    const node = logRef.current
    if (node) {
      node.scrollTop = node.scrollHeight
    }
  }, [state.logs.length])

  return (
    <aside className="sidebar">
      <header className="brand">
        <div className="brand-mark" aria-hidden="true">
          L
        </div>
        <div>
          <h1>Lumi Lua 模拟器</h1>
          <p>浏览器内 Lua 预览</p>
        </div>
        <nav className="brand-links" aria-label="相关链接">
          <a
            className="brand-link"
            href="https://sb.hi.cn/"
            target="_blank"
            rel="noopener noreferrer"
            title="打开 Lumi 网站"
          >
            Lumi ↗
          </a>
          <a
            className="brand-link"
            href="https://dot.mindreset.tech/docs/read_0"
            target="_blank"
            rel="noopener noreferrer"
            title="打开小纸 Pico 文档"
          >
            小纸 Pico ↗
          </a>
          <a
            className="brand-link"
            href="https://github.com/lf7817/lumi_apps"
            target="_blank"
            rel="noopener noreferrer"
            title="打开 GitHub 仓库"
          >
            GitHub ↗
          </a>
        </nav>
      </header>

      <section className="panel app-panel">
        <div className="panel-heading">
          <span>应用</span>
          <button
            type="button"
            className="icon-button"
            title="刷新内置应用列表"
            aria-label="刷新内置应用列表"
            onClick={() => controller.refreshBundledApps()}
          >
            ↻
          </button>
        </div>
        <div className="app-picker-row">
          <div className="app-icon" aria-hidden="true">
            <AppIcon key={app?.key ?? 'empty'} app={app ?? undefined} />
          </div>
          <select
            id="appSelect"
            aria-label="选择应用"
            value={app?.key ?? ''}
            disabled={state.apps.length === 0}
            onChange={(event) => {
              void controller.launchSelectedApp(event.target.value)
            }}
          >
            {state.apps.map((item) => (
              <option key={item.key} value={item.key}>
                {item.name || item.id}
                {item.origin === 'dap' ? ' · DAP' : ''}
              </option>
            ))}
          </select>
        </div>
        <div className="app-meta">
          <div className="app-name-row">
            <div className="app-name">
              {app ? app.name || app.id : '没有应用'}
            </div>
            {app && (
              <span
                className={`origin-badge${app.origin === 'dap' ? ' dap' : ''}`}
              >
                {app.origin === 'dap' ? 'DAP 包' : '源码'}
              </span>
            )}
          </div>
          <div className="app-desc">
            {app
              ? app.description ||
                (app.author ? `作者：${app.author}` : '暂无描述')
              : '在 apps/<app-id>/src/main.lua 添加应用后重新构建站点。'}
          </div>
        </div>

        {app?.origin === 'source' ? (
          <a
            className="download-button"
            href={downloadUrl(app.id)}
            download={`${app.id}.dap`}
            title={`下载 ${app.name || app.id}（DAP，复制到 /sdcard/apps/）`}
          >
            <span className="download-button-label">下载应用</span>
            <span className="download-button-hint">DAP · /sdcard/apps/</span>
          </a>
        ) : (
          <span
            className="download-button disabled"
            aria-disabled="true"
            title={
              app?.origin === 'dap'
                ? '本地 DAP 包已直接用于模拟器预览'
                : undefined
            }
          >
            <span className="download-button-label">下载应用</span>
            <span className="download-button-hint">
              {app?.origin === 'dap' ? '本地 DAP' : 'DAP · /sdcard/apps/'}
            </span>
          </span>
        )}

        <button
          type="button"
          className="dap-dropzone"
          onClick={() => fileInputRef.current?.click()}
        >
          <span className="dap-dropzone-label">拖入本地 .dap 包预览</span>
          <span className="dap-dropzone-hint">或点击选择 DAP 文件</span>
        </button>
        <input
          ref={fileInputRef}
          type="file"
          accept=".dap,application/zip,application/x-zip-compressed"
          className="hidden"
          onChange={(event) => {
            const file = event.target.files?.[0]
            event.target.value = ''
            if (file) {
              void controller.loadDapFile(file)
            }
          }}
        />
        {app?.manifestError && (
          <div className="inline-warning">
            manifest.json 解析失败：{app.manifestError}
          </div>
        )}
      </section>

      <section className="panel controls-panel">
        <div className="panel-heading">
          <span>设备</span>
        </div>
        <div
          className="segmented"
          role="group"
          aria-label="屏幕方向"
        >
          <button
            type="button"
            className={!state.screen.landscape ? 'active' : ''}
            onClick={() => controller.setOrientation('portrait')}
          >
            竖屏 684×1216
          </button>
          <button
            type="button"
            className={state.screen.landscape ? 'active' : ''}
            onClick={() => controller.setOrientation('landscape')}
          >
            横屏 1216×684
          </button>
        </div>
        <div className="action-grid">
          <button
            type="button"
            onClick={() => void controller.reloadApp('reload')}
          >
            重新加载
          </button>
          <button
            type="button"
            className="danger-ghost"
            disabled={!app}
            onClick={() => {
              if (
                app &&
                window.confirm(
                  `清空 ${app.name || app.id} 的当前标签页存档？`,
                )
              ) {
                void controller.clearAppData()
              }
            }}
          >
            清空数据
          </button>
        </div>
        <ToggleRow
          id="shellToggle"
          label="显示机身外壳"
          checked={state.showShell}
          onChange={(checked) => controller.setShowShell(checked)}
        />
        <ToggleRow
          id="refreshToggle"
          label="显示刷新区域"
          checked={state.showRefresh}
          onChange={(checked) => controller.setShowRefresh(checked)}
        />
        <ToggleRow
          id="soundToggle"
          label="模拟提示音"
          checked={state.soundEnabled}
          onChange={(checked) => controller.setSoundEnabled(checked)}
        />
        <ToggleRow
          id="wifiToggle"
          label="模拟 Wi-Fi（直连浏览器网络）"
          checked={state.wifiEnabled}
          onChange={(checked) => controller.setWifiEnabled(checked)}
        />
        <p className="session-note">
          每个标签页运行独立的 Lua 虚拟机；刷新保留本轮存档，新标签页之间不共享状态。
        </p>
      </section>

      <section className="panel shortcuts-panel">
        <div className="panel-heading">
          <span>操作提示</span>
        </div>
        <div className="shortcut-row">
          <kbd>拖动</kbd>
          <span>触摸 + 系统滑动</span>
        </div>
        <div className="shortcut-row">
          <kbd>方向键</kbd>
          <span>模拟四向手势</span>
        </div>
        <div className="shortcut-row">
          <kbd>[</kbd>
          <kbd>]</kbd>
          <span>左键 / 右键</span>
        </div>
        <div className="shortcut-row">
          <kbd>O</kbd>
          <span>切换横竖屏</span>
        </div>
        <div className="shortcut-row">
          <kbd>R</kbd>
          <span>重新加载应用</span>
        </div>
      </section>

      <section className="panel log-panel">
        <div className="panel-heading">
          <span>运行日志</span>
          <button
            type="button"
            className="text-button"
            onClick={() => controller.clearLogs()}
          >
            清空
          </button>
        </div>
        <div
          ref={logRef}
          className="log-list"
          aria-live="polite"
        >
          {state.logs.map((entry) => (
            <div
              key={entry.id}
              className={`log-entry log-${entry.level}`}
            >
              <span className="log-time">{entry.time}</span>
              <span className="log-message">{entry.text}</span>
            </div>
          ))}
        </div>
      </section>

      <footer className="sidebar-footer">
        <span>Lua 5.4 · WASM · 标签页隔离</span>
        <span
          className={`status-dot ${state.connection}`}
          title={connectionLabels[state.connection]}
        />
      </footer>
    </aside>
  )
}
