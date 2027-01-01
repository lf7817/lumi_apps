import type { RefObject } from 'react'
import shellImageUrl from '../assets/lumi-shell.webp'
import type { SimulatorController } from '../model/simulator-controller'
import type { SimulatorState } from '../model/types'
import { useSimulatorTelemetry } from '../model/use-simulator'
import { SimulatorCaptureControls } from './simulator-capture-controls'
import { SimulatorShellControls } from './simulator-shell-controls'

interface SimulatorStageProps {
  controller: SimulatorController
  state: SimulatorState
  deviceWrapRef: RefObject<HTMLDivElement | null>
  deviceScreenRef: RefObject<HTMLDivElement | null>
  displayCanvasRef: RefObject<HTMLCanvasElement | null>
  refreshCanvasRef: RefObject<HTMLCanvasElement | null>
}

export function SimulatorStage({
  controller,
  state,
  deviceWrapRef,
  deviceScreenRef,
  displayCanvasRef,
  refreshCanvasRef,
}: SimulatorStageProps) {
  const telemetry = useSimulatorTelemetry(controller)
  const { screen, luaState } = state
  const uiSuffix =
    screen.width === screen.panelWidth && screen.height === screen.panelHeight
      ? ''
      : ` · UI ${screen.width}×${screen.height}`
  const keys = luaState.keys
  const showSystemBar =
    luaState.keys_visible && screen.barSide !== 'none'
  const shellOrientationClass =
    state.showShell && screen.landscape
      ? screen.barSide === 'left'
        ? ' shell-rotate-left'
        : ' shell-rotate-right'
      : ''
  const leftKey = keys[0] == null || keys[0] === '' ? '左键' : String(keys[0])
  const rightKey =
    keys[1] == null || keys[1] === '' ? '右键' : String(keys[1])
  const pointer = telemetry.pointer
  const refresh = telemetry.refresh

  return (
    <main className="stage">
      <div className="stage-topbar">
        <div className="device-label">
          <span className="eyebrow">Lumi for Pico · 固件 1.0.8</span>
          <span id="screenMeta">
            {screen.panelWidth} × {screen.panelHeight}
            {uiSuffix} · {screen.landscape ? '横屏' : '竖屏'}
          </span>
        </div>
        <div className="runtime-pills">
          <span
            className={`pill${state.wifiEnabled ? ' active' : ''}`}
          >
            {state.wifiEnabled ? 'Wi-Fi 已连接' : 'Wi-Fi 离线'}
          </span>
          <span
            className={`pill${luaState.drag_mode ? ' active' : ''}`}
          >
            {luaState.drag_mode ? '拖拽模式' : '触摸模式'}
          </span>
          <span
            className={`pill${luaState.timer_ms > 0 ? ' active' : ''}`}
          >
            {luaState.timer_ms > 0
              ? `定时器 ${luaState.timer_ms}ms`
              : '无定时器'}
          </span>
        </div>
      </div>

      <div ref={deviceWrapRef} className="device-wrap">
        <div
          className={`device-shell${state.showShell ? ' with-image-shell' : ''}${shellOrientationClass}`}
        >
          <div className="device-bezel">
            <div ref={deviceScreenRef} className="device-screen">
              <canvas
                ref={displayCanvasRef}
                className="screen-canvas display-canvas"
                tabIndex={-1}
                aria-label="Lumi 屏幕预览"
              />
              <canvas
                ref={refreshCanvasRef}
                className="screen-canvas refresh-canvas"
                aria-hidden="true"
              />

              {state.errorMessage && (
                <div className="error-overlay" role="status">
                  运行错误：{state.errorMessage.split('\n')[0]}
                </div>
              )}

              {state.exited && (
                <div className="exit-overlay">
                  <div className="exit-card">
                    <strong>应用已退出</strong>
                    <p>
                      已触发 <code>on_exit</code>
                    </p>
                    <button
                      type="button"
                      onClick={() => void controller.reloadApp('relaunch')}
                    >
                      重新运行
                    </button>
                  </div>
                </div>
              )}

              {showSystemBar && (
                <div
                  className={`system-bar ${screen.barSide}`}
                  aria-label="系统软键"
                >
                  <button
                    type="button"
                    className={`softkey${leftKey === '左键' ? ' empty' : ''}`}
                    onClick={() => controller.sendSoftKey(0, '左键')}
                  >
                    {leftKey}
                  </button>
                  <button
                    type="button"
                    className="softkey home"
                    title="退出到首页"
                    onClick={() => controller.exitApp()}
                  >
                    首页
                  </button>
                  <button
                    type="button"
                    className={`softkey${rightKey === '右键' ? ' empty' : ''}`}
                    onClick={() => controller.sendSoftKey(2, '右键')}
                  >
                    {rightKey}
                  </button>
                </div>
              )}
            </div>
          </div>
          {state.showShell && (
            <div className="shell-visual">
              <img
                className="shell-image"
                src={shellImageUrl}
                alt=""
                draggable={false}
              />
              <SimulatorShellControls controller={controller} />
            </div>
          )}
        </div>
      </div>

      <div className="stage-footer">
        <div className="stage-metrics">
          <span id="pointerCoords">
            {pointer
              ? `x ${Math.round(pointer.x)} · y ${Math.round(pointer.y)}`
              : 'x — · y —'}
          </span>
          <span id="refreshInfo">
            {refresh
              ? `刷新: ${refresh.mode} ${refresh.width}×${refresh.height} @ ${refresh.x},${refresh.y}`
              : '等待刷新'}
          </span>
        </div>
        <SimulatorCaptureControls controller={controller} state={state} />
      </div>

      {state.toast && (
        <div key={state.toast.id} className="toast" role="status">
          {state.toast.text}
        </div>
      )}

      {state.draggingFile && (
        <div className="drop-overlay" aria-hidden="true">
          <div className="drop-card">
            <strong>松开以预览 DAP 包</strong>
            <span>
              .dap（ZIP）· 校验 manifest、i18n、图标与 payload/main.lua
            </span>
          </div>
        </div>
      )}
    </main>
  )
}
