import { ChevronDown, Trash2 } from 'lucide-react'
import { useState } from 'react'
import type { SimulatorController } from '../model/simulator-controller'
import type { SimulatorState } from '../model/types'
import { SimulatorCaptureControls } from './simulator-capture-controls'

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

export function SimulatorMobileBar({
  controller,
  state,
}: SimulatorMobileChromeProps) {
  const app = state.currentApp
  const nextOrientation = state.screen.landscape ? '竖屏' : '横屏'

  return (
    <footer className="mobile-chrome mobile-bar">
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
      <SimulatorCaptureControls
        controller={controller}
        state={state}
        compact
      />
      <button
        type="button"
        className="mobile-icon-button"
        title={`切换到${nextOrientation}`}
        aria-label={`切换到${nextOrientation}`}
        onClick={() =>
          controller.setOrientation(
            state.screen.landscape ? 'portrait' : 'landscape',
          )
        }
      >
        <svg
          className={`mobile-orientation-glyph${state.screen.landscape ? ' landscape' : ''}`}
          width="19"
          height="19"
          viewBox="0 0 19 19"
          fill="none"
          aria-hidden="true"
        >
          <rect
            x="5.25"
            y="1.75"
            width="8.5"
            height="15.5"
            rx="2.5"
            stroke="currentColor"
            strokeWidth="1.6"
          />
          <circle cx="9.5" cy="14.25" r="0.9" fill="currentColor" />
        </svg>
      </button>
      <button
        type="button"
        className="mobile-icon-button danger"
        title="清空数据"
        aria-label="清空当前应用数据"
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
      </button>
    </footer>
  )
}
