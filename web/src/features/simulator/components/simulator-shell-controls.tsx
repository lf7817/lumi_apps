import type { SimulatorController } from '../model/simulator-controller'

interface SimulatorShellControlsProps {
  controller: SimulatorController
}

export function SimulatorShellControls({
  controller,
}: SimulatorShellControlsProps) {
  return (
    <div
      className="device-controls"
      role="group"
      aria-label="机身实体按键"
    >
      <button
        type="button"
        className="shell-key left"
        title="左键（on_key(0)）"
        aria-label="物理左键"
        onClick={() => controller.sendSoftKey(0, '左键')}
      />
      <button
        type="button"
        className="shell-key home"
        title="中键（首页）"
        aria-label="物理中键（首页）"
        onClick={() => controller.exitApp()}
      />
      <button
        type="button"
        className="shell-key right"
        title="右键（on_key(2)）"
        aria-label="物理右键"
        onClick={() => controller.sendSoftKey(2, '右键')}
      />
    </div>
  )
}
