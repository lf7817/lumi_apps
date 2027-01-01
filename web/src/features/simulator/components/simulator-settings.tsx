import type { SimulatorController } from '../model/simulator-controller'
import type { SimulatorState } from '../model/types'

interface SimulatorSettingsTogglesProps {
  controller: SimulatorController
  state: SimulatorState
  idPrefix?: string
}

interface ToggleRowProps {
  id: string
  label: string
  checked: boolean
  onChange: (checked: boolean) => void
}

function ToggleRow({
  id,
  label,
  checked,
  onChange,
}: ToggleRowProps) {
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

export function SimulatorSettingsToggles({
  controller,
  state,
  idPrefix = '',
}: SimulatorSettingsTogglesProps) {
  const controlId = (id: string) =>
    idPrefix ? `${idPrefix}-${id}` : id

  return (
    <>
      <ToggleRow
        id={controlId('shellToggle')}
        label="显示机身外壳"
        checked={state.showShell}
        onChange={(checked) => controller.setShowShell(checked)}
      />
      <ToggleRow
        id={controlId('einkColorToggle')}
        label="墨水屏灰阶校准"
        checked={state.einkCalibrated}
        onChange={(checked) => controller.setEinkCalibrated(checked)}
      />
      <ToggleRow
        id={controlId('refreshToggle')}
        label="显示刷新区域"
        checked={state.showRefresh}
        onChange={(checked) => controller.setShowRefresh(checked)}
      />
      <ToggleRow
        id={controlId('soundToggle')}
        label="模拟提示音"
        checked={state.soundEnabled}
        onChange={(checked) => controller.setSoundEnabled(checked)}
      />
      <ToggleRow
        id={controlId('wifiToggle')}
        label="模拟 Wi-Fi（直连浏览器网络）"
        checked={state.wifiEnabled}
        onChange={(checked) => controller.setWifiEnabled(checked)}
      />
    </>
  )
}
