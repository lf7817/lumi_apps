import { ChevronDown, Trash2 } from 'lucide-react'
import { useState } from 'react'
import type { SimulatorController } from '../model/simulator-controller'
import type { SimulatorState } from '../model/types'

interface SimulatorMobileChromeProps {
  controller: SimulatorController
  state: SimulatorState
}

function MobileAppIcon({
  app,
}: {
  app: SimulatorState['apps'][number] | undefined
}) {
  const [failed, setFailed] = useState(false)

  if (!app || !app.hasIcon || !app.iconDataUrl || failed) {
    return (app?.name || app?.id || 'APP').slice(0, 2).toUpperCase()
  }
  return (
    <img
      src={app.iconDataUrl}
      alt=""
      onError={() => setFailed(true)}
    />
  )
}

export function SimulatorMobileHeader({
  controller,
  state,
}: SimulatorMobileChromeProps) {
  const app = state.currentApp

  return (
    <header className="mobile-chrome mobile-header">
      <label className="mobile-app-picker">
        <span className="mobile-app-icon" aria-hidden="true">
          <MobileAppIcon key={app?.key ?? 'empty'} app={app ?? undefined} />
        </span>
        <span className="mobile-app-name">
          {app ? app.name || app.id : '选择应用'}
        </span>
        <ChevronDown
          className="mobile-app-chevron"
          size={18}
          strokeWidth={2}
          aria-hidden="true"
        />
        <select
          className="mobile-app-select"
          aria-label="切换应用"
          value={app?.key ?? ''}
          disabled={state.apps.length === 0}
          onChange={(event) => {
            void controller.launchSelectedApp(event.target.value)
          }}
        >
          {state.apps.map((item) => (
            <option key={item.key} value={item.key}>
              {item.name || item.id}
            </option>
          ))}
        </select>
      </label>
    </header>
  )
}

export function SimulatorMobileDock({
  controller,
  state,
}: SimulatorMobileChromeProps) {
  const app = state.currentApp

  return (
    <footer className="mobile-chrome mobile-dock">
      <div
        className="mobile-orientation"
        role="group"
        aria-label="屏幕方向"
      >
        <button
          type="button"
          className={!state.screen.landscape ? 'active' : ''}
          aria-pressed={!state.screen.landscape}
          onClick={() => controller.setOrientation('portrait')}
        >
          <svg
            width="13"
            height="17"
            viewBox="0 0 13 17"
            fill="none"
            aria-hidden="true"
          >
            <rect
              x="1.25"
              y="1.25"
              width="10.5"
              height="14.5"
              rx="2.5"
              stroke="currentColor"
              strokeWidth="1.5"
            />
          </svg>
          <span>竖屏</span>
        </button>
        <button
          type="button"
          className={state.screen.landscape ? 'active' : ''}
          aria-pressed={state.screen.landscape}
          onClick={() => controller.setOrientation('landscape')}
        >
          <svg
            width="17"
            height="13"
            viewBox="0 0 17 13"
            fill="none"
            aria-hidden="true"
          >
            <rect
              x="1.25"
              y="1.25"
              width="14.5"
              height="10.5"
              rx="2.5"
              stroke="currentColor"
              strokeWidth="1.5"
            />
          </svg>
          <span>横屏</span>
        </button>
      </div>
      <button
        type="button"
        className="mobile-clear-data"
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
        <Trash2 size={16} strokeWidth={2} aria-hidden="true" />
        <span>清空数据</span>
      </button>
    </footer>
  )
}
