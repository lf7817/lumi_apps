import type { BundledApp, SimUiState } from '../runtime/protocol'

export type ConnectionStatus =
  | 'online'
  | 'connecting'
  | 'retrying'
  | 'offline'

export interface SimulatorLogEntry {
  id: number
  level: string
  text: string
  time: string
}

export interface SimulatorInputPrompt {
  id: number
  title: string
  value: string
  placeholder: string
  maxLength: number
  password: boolean
}

export interface SimulatorScreen {
  width: number
  height: number
  panelWidth: number
  panelHeight: number
  landscape: boolean
  barSide: 'bottom' | 'left' | 'right' | 'none'
  barSize: number
}

export interface SimulatorToast {
  id: number
  text: string
}

export interface SimulatorRecording {
  status: 'idle' | 'recording' | 'saving'
  elapsedMs: number
  supported: boolean
}

export interface SimulatorState {
  apps: BundledApp[]
  currentApp: BundledApp | null
  connection: ConnectionStatus
  luaState: SimUiState
  errorMessage: string | null
  exited: boolean
  logs: SimulatorLogEntry[]
  activeInput: SimulatorInputPrompt | null
  toast: SimulatorToast | null
  soundEnabled: boolean
  showRefresh: boolean
  showShell: boolean
  einkCalibrated: boolean
  wifiEnabled: boolean
  draggingFile: boolean
  recording: SimulatorRecording
  screen: SimulatorScreen
}

export interface SimulatorTelemetry {
  pointer: { x: number; y: number } | null
  refresh: {
    mode: string
    width: number
    height: number
    x: number
    y: number
  } | null
}
