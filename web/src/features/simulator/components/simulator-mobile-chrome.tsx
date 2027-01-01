import {
  ChevronDown,
  RotateCcw,
  Settings2,
  Trash2,
  X,
} from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import type { SimulatorController } from '../model/simulator-controller'
import type { SimulatorState } from '../model/types'
import { SimulatorCaptureControls } from './simulator-capture-controls'
import { SimulatorSettingsToggles } from './simulator-settings'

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
  const [settingsOpen, setSettingsOpen] = useState(false)
  const settingsButtonRef = useRef<HTMLButtonElement>(null)
  const closeButtonRef = useRef<HTMLButtonElement>(null)

  useEffect(() => {
    if (!settingsOpen) {
      return
    }
    closeButtonRef.current?.focus()
    const closeOnEscape = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setSettingsOpen(false)
        settingsButtonRef.current?.focus()
      }
    }
    window.addEventListener('keydown', closeOnEscape)
    return () => window.removeEventListener('keydown', closeOnEscape)
  }, [settingsOpen])

  const closeSettings = () => {
    setSettingsOpen(false)
    settingsButtonRef.current?.focus()
  }

  const clearCurrentApp = () => {
    if (
      app &&
      window.confirm(
        `清空 ${app.name || app.id} 的当前标签页存档？`,
      )
    ) {
      closeSettings()
      void controller.clearAppData()
    }
  }

  return (
    <>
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
          ref={settingsButtonRef}
          type="button"
          className="mobile-icon-button"
          title="模拟器设置"
          aria-label="打开模拟器设置"
          aria-haspopup="dialog"
          aria-controls="mobileSettingsSheet"
          aria-expanded={settingsOpen}
          onClick={() => setSettingsOpen(true)}
        >
          <Settings2 size={17} strokeWidth={2} aria-hidden="true" />
        </button>
      </footer>

      {settingsOpen && (
        <div className="mobile-settings-layer">
          <div
            className="mobile-settings-backdrop"
            aria-hidden="true"
            onClick={closeSettings}
          />
          <section
            id="mobileSettingsSheet"
            className="mobile-settings-sheet"
            role="dialog"
            aria-modal="true"
            aria-labelledby="mobileSettingsTitle"
          >
            <header className="mobile-settings-header">
              <div>
                <span className="mobile-settings-eyebrow">
                  当前标签页
                </span>
                <h2 id="mobileSettingsTitle">模拟器设置</h2>
              </div>
              <button
                ref={closeButtonRef}
                type="button"
                className="mobile-settings-close"
                title="关闭设置"
                aria-label="关闭模拟器设置"
                onClick={closeSettings}
              >
                <X size={18} strokeWidth={2} aria-hidden="true" />
              </button>
            </header>
            <div className="mobile-settings-toggles">
              <SimulatorSettingsToggles
                controller={controller}
                state={state}
                idPrefix="mobile"
              />
            </div>
            <div className="mobile-settings-actions">
              <button
                type="button"
                disabled={!app}
                onClick={() => {
                  closeSettings()
                  void controller.reloadApp('reload')
                }}
              >
                <RotateCcw
                  size={15}
                  strokeWidth={2}
                  aria-hidden="true"
                />
                <span>重新加载</span>
              </button>
              <button
                type="button"
                className="danger-ghost"
                disabled={!app}
                onClick={clearCurrentApp}
              >
                <Trash2 size={15} strokeWidth={2} aria-hidden="true" />
                <span>清空数据</span>
              </button>
            </div>
          </section>
        </div>
      )}
    </>
  )
}
