import {
  Camera,
  LoaderCircle,
  Square,
  Video,
} from 'lucide-react'
import type { SimulatorController } from '../model/simulator-controller'
import { formatRecordingDuration } from '../model/game-capture'
import type { SimulatorState } from '../model/types'

interface SimulatorCaptureControlsProps {
  controller: SimulatorController
  state: SimulatorState
  compact?: boolean
}

export function SimulatorCaptureControls({
  controller,
  state,
  compact = false,
}: SimulatorCaptureControlsProps) {
  const { recording } = state
  const canCapture =
    state.connection === 'online' && state.currentApp !== null
  const isRecording = recording.status === 'recording'
  const isSaving = recording.status === 'saving'
  const duration = formatRecordingDuration(recording.elapsedMs)
  const screenshotDisabled = !canCapture
  const recordDisabled =
    isSaving ||
    (!isRecording &&
      (!canCapture || state.exited || !recording.supported))
  const recordLabel = isSaving
    ? '正在保存录屏'
    : isRecording
      ? `停止录屏，已录制 ${duration}`
      : recording.supported
        ? '录制游戏区域'
        : '当前浏览器不支持游戏区域录屏'
  const buttonClass = compact
    ? `mobile-icon-button${isRecording || isSaving ? ' recording' : ''}`
    : `capture-button${isRecording || isSaving ? ' recording' : ''}`

  return (
    <div
      className={`capture-actions${compact ? ' compact' : ''}`}
      role="group"
      aria-label="游戏画面捕获"
    >
      <button
        type="button"
        className={compact ? 'mobile-icon-button' : 'capture-button'}
        disabled={screenshotDisabled}
        title="截屏游戏区域（PNG）"
        aria-label="截取游戏区域并下载 PNG"
        onClick={() => controller.captureScreenshot()}
      >
        <Camera size={15} strokeWidth={2} aria-hidden="true" />
        {!compact && <span>截屏</span>}
      </button>
      <button
        type="button"
        className={buttonClass}
        disabled={recordDisabled}
        title={recordLabel}
        aria-label={recordLabel}
        aria-pressed={isRecording}
        onClick={() =>
          isRecording
            ? controller.stopRecording()
            : controller.startRecording()
        }
      >
        {isSaving ? (
          <LoaderCircle
            className="capture-spin"
            size={15}
            strokeWidth={2}
            aria-hidden="true"
          />
        ) : isRecording ? (
          <Square
            size={14}
            strokeWidth={2}
            fill="currentColor"
            aria-hidden="true"
          />
        ) : (
          <Video size={15} strokeWidth={2} aria-hidden="true" />
        )}
        {!compact && (
          <span>{isSaving ? '保存中' : isRecording ? '停止' : '录屏'}</span>
        )}
        {!compact && isRecording && (
          <span className="recording-time">{duration}</span>
        )}
      </button>
    </div>
  )
}
