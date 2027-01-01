import { apps as bundledApps } from 'virtual:lumi-apps'
import { AudioController } from '../runtime/audio'
import {
  parseDapPackage,
  type ParsedDapPackage,
} from '../runtime/dap-package'
import {
  defaultUiState,
  type BundledApp,
  type LocalDapSource,
  type LuaItem,
  type SimCommand,
  type SimSnapshot,
  type SimUiState,
} from '../runtime/protocol'
import { CanvasRenderer } from '../runtime/renderer'
import { shellCaptureLayout } from '../runtime/shell-geometry'
import { SimulatorClient } from '../runtime/simulator-client'
import {
  createCaptureFilename,
  downloadBlob,
  formatRecordingDuration,
  recordingExtensionForMimeType,
  selectRecordingMimeType,
  supportsCanvasRecording,
} from './game-capture'
import { drawShellCapture, loadShellImage } from './shell-capture'
import type {
  SimulatorInputPrompt,
  SimulatorLogEntry,
  SimulatorRecording,
  SimulatorScreen,
  SimulatorState,
  SimulatorTelemetry,
} from './types'

interface ViewportElements {
  displayCanvas: HTMLCanvasElement
  refreshCanvas: HTMLCanvasElement
  deviceWrap: HTMLDivElement
  deviceScreen: HTMLDivElement
}

interface PointerState {
  start: { x: number; y: number }
  last: { x: number; y: number }
  moved: boolean
  lastMoveSent: number
}

interface InputOptions {
  title: string
  value: string
  placeholder: string
  maxLength: number
  password: boolean
}

interface SnapshotOptions {
  reason?: 'launch' | 'reload' | 'clear' | 'relaunch' | 'event'
  reset?: boolean
}

type RecordingStopReason =
  | 'user'
  | 'screen-change'
  | 'app-change'
  | 'capture-change'

interface RecordingSession {
  recorder: MediaRecorder
  stream: MediaStream
  sourceCanvas: HTMLCanvasElement
  captureCanvas: HTMLCanvasElement
  captureContext: CanvasRenderingContext2D
  frameBuffers: [HTMLCanvasElement, HTMLCanvasElement]
  frameContexts: [CanvasRenderingContext2D, CanvasRenderingContext2D]
  frameBufferIndex: number
  frameTrack: CanvasCaptureMediaStreamTrack | null
  frameTimer: number | null
  submitTimer: number | null
  submitDelayTimer: number | null
  clockTimer: number | null
  captureShell: boolean
  shellImage: HTMLImageElement | null
  chunks: Blob[]
  appId: string
  mimeType: string | null
  startedAt: number
  elapsedMs: number
  width: number
  height: number
  stopReason: RecordingStopReason
  errorMessage: string | null
  finalized: boolean
  discarded: boolean
}

const initialLuaState = defaultUiState()
const RECORDING_VIDEO_SYNC_DELAY_MS = 20
const SHELL_PREFERENCE_KEY = 'lumi-sim-shell-v2'

function initialScreen(): SimulatorScreen {
  return {
    width: initialLuaState.width,
    height: initialLuaState.height,
    panelWidth: initialLuaState.panel_width,
    panelHeight: initialLuaState.panel_height,
    landscape: initialLuaState.panel_width > initialLuaState.panel_height,
    barSide: initialLuaState.bar,
    barSize: initialLuaState.bar_size,
  }
}

function formatTime(date = new Date()): string {
  return [date.getHours(), date.getMinutes(), date.getSeconds()]
    .map((part) => String(part).padStart(2, '0'))
    .join(':')
}

function canvasToPngBlob(canvas: HTMLCanvasElement): Promise<Blob | null> {
  return new Promise((resolve) => {
    canvas.toBlob(resolve, 'image/png')
  })
}

function loadBoolean(key: string, fallback: boolean): boolean {
  if (typeof window === 'undefined') {
    return fallback
  }
  try {
    const value = localStorage.getItem(key)
    return value === null ? fallback : value === '1'
  } catch {
    return fallback
  }
}

function saveBoolean(key: string, value: boolean): void {
  try {
    localStorage.setItem(key, value ? '1' : '0')
  } catch {
    // Restricted browser modes can disable localStorage.
  }
}

function loadString(key: string, fallback: string): string {
  try {
    return localStorage.getItem(key) || fallback
  } catch {
    return fallback
  }
}

function saveString(key: string, value: string): void {
  try {
    localStorage.setItem(key, value)
  } catch {
    // Restricted browser modes can disable localStorage.
  }
}

function normalizedState(raw: unknown, fallback: SimUiState): SimUiState {
  const source =
    raw && typeof raw === 'object'
      ? (raw as Record<string, unknown>)
      : {}
  const next = {
    ...fallback,
    ...source,
  } as SimUiState
  const keys = Array.isArray(source.keys)
    ? source.keys
    : Array.isArray(next.keys)
      ? next.keys
      : [null, null]
  next.keys = [keys[0] ?? null, keys[1] ?? null]
  next.keys_visible = next.keys_visible !== false
  next.drag_mode = next.drag_mode === true
  next.keep_awake = next.keep_awake !== false
  next.dark = next.dark === true
  next.timer_ms = Math.max(0, Number(next.timer_ms) || 0)
  next.width = Math.max(1, Number(next.width) || fallback.width)
  next.height = Math.max(1, Number(next.height) || fallback.height)
  next.panel_width = Math.max(
    next.width,
    Number(next.panel_width) || fallback.panel_width,
  )
  next.panel_height = Math.max(
    next.height,
    Number(next.panel_height) || fallback.panel_height,
  )
  next.bar =
    next.bar === 'right' ||
    next.bar === 'left' ||
    next.bar === 'bottom' ||
    next.bar === 'none'
      ? next.bar
      : fallback.bar
  next.bar_size = Math.max(0, Number(next.bar_size) || 0)
  return next
}

function normalizeInputOptions(
  options: unknown,
): InputOptions {
  const value =
    options && typeof options === 'object'
      ? (options as Record<string, unknown>)
      : {}
  return {
    title: String(value.title || '输入'),
    value: String(value.value ?? ''),
    placeholder: String(value.placeholder || ''),
    maxLength: Math.max(0, Number(value.max_len) || 0),
    password: value.password === true,
  }
}

function distanceBetween(
  left: { x: number; y: number },
  right: { x: number; y: number },
): number {
  return Math.hypot(left.x - right.x, left.y - right.y)
}

function resolveSessionId(): string {
  const prefix = 'lumi-sim-web-session:'
  try {
    if (window.name.startsWith(prefix)) {
      const existing = window.name.slice(prefix.length)
      if (existing) {
        return existing
      }
    }
    const id =
      typeof crypto.randomUUID === 'function'
        ? crypto.randomUUID()
        : `${Date.now().toString(36)}-${Math.random().toString(36).slice(2)}`
    window.name = `${prefix}${id}`
    return id
  } catch {
    return `${Date.now().toString(36)}-${Math.random().toString(36).slice(2)}`
  }
}

export class SimulatorController {
  private readonly listeners = new Set<() => void>()
  private readonly telemetryListeners = new Set<() => void>()
  private readonly audio = new AudioController()
  private readonly localDapSources = new Map<string, LocalDapSource>()

  private apps: BundledApp[] = [...bundledApps]
  private currentApp: BundledApp | null = null
  private connection: SimulatorState['connection'] = 'connecting'
  private luaState: SimUiState = initialLuaState
  private errorMessage: string | null = null
  private exited = false
  private logs: SimulatorLogEntry[] = []
  private activeInput: SimulatorInputPrompt | null = null
  private inputQueue: InputOptions[] = []
  private toast: SimulatorState['toast'] = null
  private soundEnabled = true
  private showRefresh = true
  private showShell = true
  private einkCalibrated = true
  private wifiEnabled = true
  private draggingFile = false
  private screen: SimulatorScreen = initialScreen()
  private telemetry: SimulatorTelemetry = { pointer: null, refresh: null }
  private recording: SimulatorRecording = {
    status: 'idle',
    elapsedMs: 0,
    supported: supportsCanvasRecording(),
  }

  private client: SimulatorClient | null = null
  private renderer: CanvasRenderer | null = null
  private viewportElements: ViewportElements | null = null
  private viewportCleanup: Array<() => void> = []
  private resizeObserver: ResizeObserver | null = null
  private generation = -1
  private stateEpoch = 0
  private sessionId = ''
  private eventQueue: Promise<void> = Promise.resolve()
  private pointerState: PointerState | null = null
  private activePointerId: number | null = null
  private hoverPoint: { x: number; y: number } | null = null
  private toastTimer: ReturnType<typeof setTimeout> | null = null
  private telemetryFrame: number | null = null
  private layoutFrame: number | null = null
  private logSequence = 0
  private inputSequence = 0
  private toastSequence = 0
  private dragDepth = 0
  private recordingSession: RecordingSession | null = null
  private recordingStarting = false

  private state: SimulatorState = this.createState()

  subscribe = (listener: () => void): (() => void) => {
    this.listeners.add(listener)
    return () => this.listeners.delete(listener)
  }

  getSnapshot = (): SimulatorState => this.state

  subscribeTelemetry = (listener: () => void): (() => void) => {
    this.telemetryListeners.add(listener)
    return () => this.telemetryListeners.delete(listener)
  }

  getTelemetry = (): SimulatorTelemetry => this.telemetry

  attachViewport(elements: ViewportElements): void {
    if (this.renderer) {
      return
    }

    this.viewportElements = elements
    this.renderer = new CanvasRenderer(
      elements.displayCanvas,
      elements.refreshCanvas,
      elements.deviceWrap,
      elements.deviceScreen,
      () => this.handleRendererLayout(),
    )
    this.renderer.setShowRefresh(this.showRefresh)
    this.renderer.setShellVisible(this.showShell)
    this.renderer.setEinkCalibrated(this.einkCalibrated)
    this.resizeObserver = new ResizeObserver(() => this.renderer?.updateScale())
    this.resizeObserver.observe(elements.deviceWrap)

    const listen = <K extends keyof WindowEventMap>(
      target: Window,
      type: K,
      listener: (event: WindowEventMap[K]) => void,
      options?: boolean | AddEventListenerOptions,
    ): void => {
      target.addEventListener(type, listener, options)
      this.viewportCleanup.push(() =>
        target.removeEventListener(type, listener, options),
      )
    }

    listen(window, 'resize', () => this.renderer?.updateScale())
    listen(window, 'keydown', (event) => this.handleKeyDown(event))
    listen(window, 'dragenter', (event) => this.handleDragEnter(event))
    listen(window, 'dragover', (event) => this.handleDragOver(event))
    listen(window, 'dragleave', (event) => this.handleDragLeave(event))
    listen(window, 'drop', (event) => void this.handleDrop(event))

    const canvas = elements.displayCanvas
    const pointerDown = (event: PointerEvent) => this.handlePointerDown(event)
    const pointerMove = (event: PointerEvent) => this.handlePointerMove(event)
    const pointerUp = (event: PointerEvent) =>
      this.finishPointer(event, false)
    const pointerCancel = (event: PointerEvent) =>
      this.finishPointer(event, true)
    const pointerLeave = () => {
      if (!this.pointerState) {
        this.hoverPoint = null
        this.scheduleTelemetry()
      }
    }
    canvas.addEventListener('pointerdown', pointerDown)
    canvas.addEventListener('pointermove', pointerMove)
    canvas.addEventListener('pointerup', pointerUp)
    canvas.addEventListener('pointercancel', pointerCancel)
    canvas.addEventListener('pointerleave', pointerLeave)
    this.viewportCleanup.push(
      () => canvas.removeEventListener('pointerdown', pointerDown),
      () => canvas.removeEventListener('pointermove', pointerMove),
      () => canvas.removeEventListener('pointerup', pointerUp),
      () => canvas.removeEventListener('pointercancel', pointerCancel),
      () => canvas.removeEventListener('pointerleave', pointerLeave),
    )

    const resumeAudio = () => this.audio.resume()
    document.addEventListener('pointerdown', resumeAudio, { once: true })
    this.viewportCleanup.push(() =>
      document.removeEventListener('pointerdown', resumeAudio),
    )
  }

  async start(): Promise<void> {
    if (this.client || !this.renderer) {
      return
    }

    this.soundEnabled = loadBoolean('lumi-sim-sound', true)
    this.showRefresh = loadBoolean('lumi-sim-refresh', true)
    this.showShell = loadBoolean(SHELL_PREFERENCE_KEY, true)
    this.einkCalibrated = loadBoolean('lumi-sim-eink', true)
    this.wifiEnabled = loadBoolean('lumi-sim-wifi', true)
    this.audio.setEnabled(this.soundEnabled)
    this.renderer.setShowRefresh(this.showRefresh)
    this.renderer.setShellVisible(this.showShell)
    this.renderer.setEinkCalibrated(this.einkCalibrated)
    if (this.showShell) {
      void loadShellImage().catch(() => {})
    }
    this.syncScreen()

    this.sessionId = resolveSessionId()
    this.client = new SimulatorClient()
    this.client.onEvent((snapshot) => {
      if (!this.currentApp || snapshot.appId !== this.currentApp.key) {
        return
      }
      if (snapshot.generation < this.generation) {
        return
      }
      this.applySnapshot(snapshot, { reason: 'event' })
    })

    this.setConnection('connecting')
    if (!this.loadApps()) {
      this.setConnection('offline')
      this.publish()
      return
    }

    const query = new URLSearchParams(window.location.search)
    const requestedApp = query.get('app')
    const rememberedApp = loadString('lumi-sim-app', '')
    const matchesApp = (app: BundledApp, value: string | null): boolean =>
      value !== null &&
      (app.key === value ||
        app.id === value ||
        app.sourceDirectory === value)
    const preferred =
      this.apps.find((app) => matchesApp(app, requestedApp))?.key ??
      this.apps.find((app) => matchesApp(app, rememberedApp))?.key ??
      this.apps[0]?.key
    const orientation = loadString('lumi-sim-orientation', 'portrait')
    if (preferred) {
      await this.launchApp(preferred, orientation)
    }
  }

  dispose(): void {
    this.stateEpoch += 1
    this.discardRecording()
    this.recording = {
      status: 'idle',
      elapsedMs: 0,
      supported: this.recording.supported,
    }
    this.client?.dispose()
    this.client = null
    this.audio.dispose()
    this.clearToast()
    if (this.telemetryFrame !== null) {
      cancelAnimationFrame(this.telemetryFrame)
      this.telemetryFrame = null
    }
    if (this.layoutFrame !== null) {
      cancelAnimationFrame(this.layoutFrame)
      this.layoutFrame = null
    }
    this.resizeObserver?.disconnect()
    this.resizeObserver = null
    this.renderer?.dispose()
    for (const cleanup of this.viewportCleanup) {
      cleanup()
    }
    this.viewportCleanup = []
    this.viewportElements = null
    this.renderer = null
    this.pointerState = null
    this.activePointerId = null
    this.hoverPoint = null
    this.inputQueue = []
    this.activeInput = null
    this.connection = 'connecting'
    this.publish()
  }

  async launchSelectedApp(appKey: string): Promise<void> {
    await this.launchApp(appKey, this.currentOrientation())
  }

  async reloadApp(reason: 'reload' | 'relaunch' = 'reload'): Promise<void> {
    if (!this.currentApp || !this.client) {
      return
    }
    this.stateEpoch += 1
    const epoch = this.stateEpoch
    this.setConnection('connecting')
    try {
      const snapshot = await this.client.reload()
      if (epoch !== this.stateEpoch) {
        return
      }
      this.applySnapshot(snapshot, { reason, reset: true })
    } catch (error) {
      if (epoch !== this.stateEpoch) {
        return
      }
      this.handleOperationError('重新加载失败', error)
    }
  }

  async clearAppData(): Promise<void> {
    if (!this.currentApp || !this.client) {
      return
    }
    this.stateEpoch += 1
    const epoch = this.stateEpoch
    this.setConnection('connecting')
    try {
      const snapshot = await this.client.clearData()
      if (epoch !== this.stateEpoch) {
        return
      }
      this.applySnapshot(snapshot, { reason: 'clear', reset: true })
    } catch (error) {
      if (epoch !== this.stateEpoch) {
        return
      }
      this.handleOperationError('清空数据失败', error)
    }
  }

  setOrientation(orientation: 'portrait' | 'landscape'): void {
    this.sendResize(orientation)
  }

  toggleOrientation(): void {
    this.setOrientation(
      this.currentOrientation() === 'portrait' ? 'landscape' : 'portrait',
    )
  }

  setShowRefresh(enabled: boolean): void {
    this.showRefresh = enabled
    saveBoolean('lumi-sim-refresh', enabled)
    this.renderer?.setShowRefresh(enabled)
    this.scheduleTelemetry()
    this.publish()
  }

  setShowShell(enabled: boolean): void {
    if (this.showShell === enabled) {
      return
    }
    if (this.recording.status === 'recording') {
      this.stopRecordingFor('capture-change')
    }
    this.showShell = enabled
    saveBoolean(SHELL_PREFERENCE_KEY, enabled)
    this.renderer?.setShellVisible(enabled)
    if (enabled) {
      void loadShellImage().catch(() => {})
    }
    this.publish()
  }

  setEinkCalibrated(enabled: boolean): void {
    if (this.einkCalibrated === enabled) {
      return
    }
    if (this.recording.status === 'recording') {
      this.stopRecordingFor('capture-change')
    }
    this.einkCalibrated = enabled
    saveBoolean('lumi-sim-eink', enabled)
    this.renderer?.setEinkCalibrated(enabled)
    this.publish()
  }

  setSoundEnabled(enabled: boolean): void {
    this.soundEnabled = enabled
    saveBoolean('lumi-sim-sound', enabled)
    this.audio.setEnabled(enabled)
    this.publish()
  }

  setWifiEnabled(enabled: boolean): void {
    this.wifiEnabled = enabled
    saveBoolean('lumi-sim-wifi', enabled)
    this.syncScreen()
    this.appendLog('event', `模拟 Wi-Fi：${enabled ? '已连接' : '离线'}`)
    this.publish()
    if (!this.currentApp || !this.client) {
      return
    }
    void this.client
      .setWifi(enabled)
      .then((snapshot) => {
        if (
          this.currentApp &&
          snapshot.appId === this.currentApp.key &&
          snapshot.generation >= this.generation
        ) {
          this.applySnapshot(snapshot, { reason: 'event' })
        }
      })
      .catch((error: unknown) => {
        const message = error instanceof Error ? error.message : String(error)
        this.appendLog('error', `切换模拟 Wi-Fi 失败：${message}`)
        this.publish()
      })
  }

  refreshBundledApps(): void {
    this.apps = [...bundledApps]
    this.showToast('应用已随构建打包；更新 apps/ 后需重新构建或部署')
    this.publish()
  }

  async loadDapFile(file: File): Promise<void> {
    if (!file.name.toLowerCase().endsWith('.dap')) {
      const message = `请选择 .dap 文件（收到 ${file.name}）`
      this.appendLog('error', `DAP 预览失败：${message}`)
      this.showToast(`DAP 预览失败：${message}`)
      this.publish()
      return
    }
    try {
      const bytes = new Uint8Array(await file.arrayBuffer())
      const pkg = await parseDapPackage(bytes, file.name)
      const app = this.addLocalDapApp(pkg)
      this.appendLog(
        'info',
        `已载入 DAP 包：${file.name}（appId=${pkg.appId}，v${pkg.version}）`,
      )
      this.publish()
      await this.launchApp(app.key, this.currentOrientation())
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error)
      this.appendLog('error', `DAP 预览失败：${message}`)
      this.showToast(`DAP 预览失败：${message}`)
      this.publish()
    }
  }

  finishInput(ok: boolean, text: string): void {
    if (!this.activeInput) {
      return
    }
    this.activeInput = null
    void this.enqueueEvent({ cmd: 'input', ok, text: ok ? text : '' })
    this.appendLog('event', ok ? `输入框确认：${text}` : '输入框取消')
    this.showNextInput()
    this.publish()
  }

  sendSoftKey(key: number, label: string): void {
    if (this.exited) {
      return
    }
    this.appendLog('event', `${label} → on_key(${key})`)
    this.publish()
    void this.enqueueEvent({ cmd: 'key', key })
  }

  exitApp(): void {
    if (this.exited) {
      return
    }
    this.appendLog('event', '首页 → 退出应用')
    this.publish()
    void this.enqueueEvent({ cmd: 'exit' })
  }

  clearLogs(): void {
    this.logs = []
    this.publish()
  }

  async captureScreenshot(): Promise<void> {
    const canvas = this.viewportElements?.displayCanvas
    if (!canvas || !this.currentApp || this.connection !== 'online') {
      this.showToast('请等待应用运行后再截屏')
      this.publish()
      return
    }

    const appId = this.currentApp.id
    const includeShell = this.showShell
    try {
      let blob: Blob | null
      if (includeShell) {
        const image = await loadShellImage()
        const layout = shellCaptureLayout(
          this.screen.landscape,
          this.screen.barSide,
        )
        const output = document.createElement('canvas')
        output.width = layout.width
        output.height = layout.height
        const context = output.getContext('2d')
        if (!context) {
          throw new Error('无法创建截屏画布')
        }
        drawShellCapture(context, {
          image,
          gameCanvas: canvas,
          screen: this.screen,
          luaState: this.luaState,
          einkCalibrated: this.einkCalibrated,
        })
        blob = await canvasToPngBlob(output)
      } else {
        blob = await canvasToPngBlob(canvas)
      }

      if (!blob) {
        this.appendLog('error', '截屏失败：浏览器未返回 PNG 数据')
        this.showToast('截屏失败：浏览器未返回 PNG 数据')
        this.publish()
        return
      }
      const filename = createCaptureFilename(appId, 'png')
      downloadBlob(blob, filename)
      this.appendLog(
        'event',
        `已保存截屏：${filename}${includeShell ? '（含机身外壳）' : ''}`,
      )
      this.showToast(`截屏已保存：${filename}`)
      this.publish()
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error)
      this.appendLog('error', `截屏失败：${message}`)
      this.showToast(`截屏失败：${message}`)
      this.publish()
    }
  }

  async startRecording(): Promise<void> {
    if (this.recording.status !== 'idle' || this.recordingStarting) {
      return
    }
    const canvas = this.viewportElements?.displayCanvas
    if (!canvas || !this.currentApp || this.connection !== 'online') {
      this.showToast('请等待应用运行后再录屏')
      this.publish()
      return
    }
    if (this.exited) {
      this.showToast('应用已退出，请重新运行后再录屏')
      this.publish()
      return
    }
    if (!supportsCanvasRecording()) {
      this.recording = {
        status: 'idle',
        elapsedMs: 0,
        supported: false,
      }
      this.appendLog('warn', '当前浏览器不支持 Canvas 录屏')
      this.showToast('当前浏览器不支持游戏区域录屏')
      this.publish()
      return
    }

    let shellImage: HTMLImageElement | null = null
    if (this.showShell) {
      this.recordingStarting = true
      try {
        shellImage = await loadShellImage()
      } catch (error) {
        this.recordingStarting = false
        const message = error instanceof Error ? error.message : String(error)
        this.appendLog('error', `无法开始录屏：${message}`)
        this.showToast(`无法开始录屏：${message}`)
        this.publish()
        return
      }
      this.recordingStarting = false
      if (
        this.recording.status !== 'idle' ||
        this.viewportElements?.displayCanvas !== canvas ||
        !this.currentApp ||
        this.connection !== 'online' ||
        this.exited
      ) {
        return
      }
    }

    const includeShell = this.showShell && shellImage !== null
    const shellLayout = shellCaptureLayout(
      this.screen.landscape,
      this.screen.barSide,
    )
    const outputWidth = includeShell ? shellLayout.width : canvas.width
    const outputHeight = includeShell ? shellLayout.height : canvas.height
    let stream: MediaStream | null = null
    let hasAudio = false
    try {
      const mimeType = selectRecordingMimeType((type) =>
        MediaRecorder.isTypeSupported(type),
      )
      const captureCanvas = document.createElement('canvas')
      captureCanvas.width = outputWidth
      captureCanvas.height = outputHeight
      const captureContext = captureCanvas.getContext('2d')
      if (!captureContext) {
        throw new Error('无法创建录屏画布')
      }
      if (!includeShell) {
        captureContext.drawImage(canvas, 0, 0)
      }
      const frameBufferA = document.createElement('canvas')
      frameBufferA.width = outputWidth
      frameBufferA.height = outputHeight
      const frameContextA = frameBufferA.getContext('2d')
      const frameBufferB = document.createElement('canvas')
      frameBufferB.width = outputWidth
      frameBufferB.height = outputHeight
      const frameContextB = frameBufferB.getContext('2d')
      if (!frameContextA || !frameContextB) {
        throw new Error('无法创建录屏缓冲画布')
      }

      stream = captureCanvas.captureStream(0)
      let videoTrack = stream.getVideoTracks()[0] as
        | CanvasCaptureMediaStreamTrack
        | undefined
      let frameTrack: CanvasCaptureMediaStreamTrack | null = null
      if (videoTrack && typeof videoTrack.requestFrame === 'function') {
        frameTrack = videoTrack
      } else {
        for (const track of stream.getTracks()) {
          track.stop()
        }
        stream = captureCanvas.captureStream(30)
      }

      const audioStream = this.audio.startCapture()
      const audioTrack = audioStream?.getAudioTracks()[0]
      if (audioTrack) {
        stream.addTrack(audioTrack)
        hasAudio = true
      } else if (audioStream) {
        this.audio.stopCapture()
      }

      const options: MediaRecorderOptions = {
        videoBitsPerSecond: includeShell ? 10_000_000 : 6_000_000,
      }
      if (mimeType) {
        options.mimeType = mimeType
      }
      const recorder = new MediaRecorder(stream, options)
      const session: RecordingSession = {
        recorder,
        stream,
        sourceCanvas: canvas,
        captureCanvas,
        captureContext,
        frameBuffers: [frameBufferA, frameBufferB],
        frameContexts: [frameContextA, frameContextB],
        frameBufferIndex: 0,
        frameTrack,
        frameTimer: null,
        submitTimer: null,
        submitDelayTimer: null,
        clockTimer: null,
        captureShell: includeShell,
        shellImage,
        chunks: [],
        appId: this.currentApp.id,
        mimeType,
        startedAt: Date.now(),
        elapsedMs: 0,
        width: canvas.width,
        height: canvas.height,
        stopReason: 'user',
        errorMessage: null,
        finalized: false,
        discarded: false,
      }

      recorder.addEventListener('dataavailable', (event) => {
        if (event.data.size > 0) {
          session.chunks.push(event.data)
        }
      })
      recorder.addEventListener('error', (event) => {
        const error = (event as Event & {
          error?: { message?: string }
        }).error
        this.handleRecorderError(session, error?.message)
      })
      recorder.addEventListener('stop', () => {
        this.finalizeRecording(session)
      })

      this.recordingSession = session
      recorder.start(1000)
      this.recording = {
        status: 'recording',
        elapsedMs: 0,
        supported: true,
      }
      this.scheduleRecordingTimers(session)
      const captureLabel = includeShell ? '机身外壳与游戏画面' : '游戏区域'
      if (hasAudio) {
        this.appendLog('event', `开始录制${captureLabel}（含音频轨道）`)
        this.showToast(`开始录制${captureLabel}（含游戏声音）`)
      } else {
        this.appendLog('warn', '当前浏览器无法捕获游戏声音，录屏将无音轨')
        this.appendLog('event', `开始录制${captureLabel}`)
        this.showToast(`开始录制${captureLabel}（无音轨）`)
      }
      this.publish()
    } catch (error) {
      this.audio.stopCapture()
      for (const track of stream?.getTracks() ?? []) {
        track.stop()
      }
      this.recordingSession = null
      this.recording = {
        status: 'idle',
        elapsedMs: 0,
        supported: true,
      }
      const message = error instanceof Error ? error.message : String(error)
      this.appendLog('error', `录屏失败：${message}`)
      this.showToast(`无法开始录屏：${message}`)
      this.publish()
    }
  }

  stopRecording(): void {
    this.stopRecordingFor('user')
  }

  private createState(): SimulatorState {
    return {
      apps: this.apps,
      currentApp: this.currentApp,
      connection: this.connection,
      luaState: this.luaState,
      errorMessage: this.errorMessage,
      exited: this.exited,
      logs: this.logs,
      activeInput: this.activeInput,
      toast: this.toast,
      soundEnabled: this.soundEnabled,
      showRefresh: this.showRefresh,
      showShell: this.showShell,
      einkCalibrated: this.einkCalibrated,
      wifiEnabled: this.wifiEnabled,
      draggingFile: this.draggingFile,
      recording: this.recording,
      screen: this.screen,
    }
  }

  private publish(): void {
    this.state = this.createState()
    for (const listener of this.listeners) {
      listener()
    }
  }

  private scheduleTelemetry(): void {
    if (this.telemetryFrame !== null) {
      return
    }
    this.telemetryFrame = requestAnimationFrame(() => {
      this.telemetryFrame = null
      const refresh = this.renderer?.refreshState
      const point = this.pointerState?.last ?? this.hoverPoint
      this.telemetry = {
        pointer: point ? { x: point.x, y: point.y } : null,
        refresh: refresh
          ? {
              mode: refresh.mode,
              width: refresh.w,
              height: refresh.h,
              x: refresh.x,
              y: refresh.y,
            }
          : null,
      }
      for (const listener of this.telemetryListeners) {
        listener()
      }
    })
  }

  private appendLog(level: string, text: string): void {
    const entry: SimulatorLogEntry = {
      id: ++this.logSequence,
      level,
      text,
      time: formatTime(),
    }
    this.logs = [...this.logs.slice(-399), entry]
  }

  private showToast(text: string): void {
    this.clearToast()
    this.toast = { id: ++this.toastSequence, text }
    this.toastTimer = setTimeout(() => {
      this.toast = null
      this.toastTimer = null
      this.publish()
    }, 2400)
  }

  private clearToast(): void {
    if (this.toastTimer !== null) {
      clearTimeout(this.toastTimer)
      this.toastTimer = null
    }
    this.toast = null
  }

  private scheduleRecordingTimers(session: RecordingSession): void {
    const captureFrame = () => {
      if (session.finalized || session.recorder.state !== 'recording') {
        return
      }
      try {
        const context = session.frameContexts[session.frameBufferIndex]!
        if (session.captureShell && session.shellImage) {
          drawShellCapture(context, {
            image: session.shellImage,
            gameCanvas: session.sourceCanvas,
            screen: this.screen,
            luaState: this.luaState,
            einkCalibrated: this.einkCalibrated,
          })
        } else {
          context.drawImage(session.sourceCanvas, 0, 0)
        }
        session.frameBufferIndex = session.frameBufferIndex === 0 ? 1 : 0
      } catch {
        // The MediaRecorder error event provides the user-facing failure.
      }
    }
    const submitFrame = () => {
      if (session.finalized || session.recorder.state !== 'recording') {
        return
      }
      try {
        const readyIndex = session.frameBufferIndex === 0 ? 1 : 0
        session.captureContext.clearRect(
          0,
          0,
          session.captureCanvas.width,
          session.captureCanvas.height,
        )
        session.captureContext.drawImage(
          session.frameBuffers[readyIndex]!,
          0,
          0,
        )
        session.frameTrack?.requestFrame()
      } catch {
        // The MediaRecorder error event provides the user-facing failure.
      }
    }
    captureFrame()
    session.frameTimer = window.setInterval(captureFrame, 33)
    session.submitDelayTimer = window.setTimeout(() => {
      session.submitDelayTimer = null
      submitFrame()
      if (!session.finalized && session.recorder.state === 'recording') {
        session.submitTimer = window.setInterval(submitFrame, 33)
      }
    }, RECORDING_VIDEO_SYNC_DELAY_MS)
    session.clockTimer = window.setInterval(() => {
      if (
        this.recordingSession !== session ||
        this.recording.status !== 'recording'
      ) {
        return
      }
      this.recording = {
        ...this.recording,
        elapsedMs: Math.max(0, Date.now() - session.startedAt),
      }
      this.publish()
    }, 250)
  }

  private clearRecordingTimers(session: RecordingSession): void {
    if (session.frameTimer !== null) {
      clearInterval(session.frameTimer)
      session.frameTimer = null
    }
    if (session.submitTimer !== null) {
      clearInterval(session.submitTimer)
      session.submitTimer = null
    }
    if (session.submitDelayTimer !== null) {
      clearTimeout(session.submitDelayTimer)
      session.submitDelayTimer = null
    }
    if (session.clockTimer !== null) {
      clearInterval(session.clockTimer)
      session.clockTimer = null
    }
  }

  private stopRecordingFor(reason: RecordingStopReason): void {
    const session = this.recordingSession
    if (
      !session ||
      session.finalized ||
      this.recording.status !== 'recording'
    ) {
      return
    }
    session.stopReason = reason
    session.elapsedMs = Math.max(0, Date.now() - session.startedAt)
    this.recording = {
      status: 'saving',
      elapsedMs: session.elapsedMs,
      supported: this.recording.supported,
    }
    this.clearRecordingTimers(session)
    this.publish()

    try {
      session.recorder.stop()
    } catch (error) {
      session.errorMessage =
        error instanceof Error ? error.message : String(error)
      this.finalizeRecording(session)
    }
  }

  private handleRecorderError(
    session: RecordingSession,
    message?: string,
  ): void {
    if (session.finalized) {
      return
    }
    session.errorMessage = message || '浏览器录屏中断'
    this.clearRecordingTimers(session)
    if (
      this.recordingSession === session &&
      this.recording.status === 'recording'
    ) {
      session.elapsedMs = Math.max(0, Date.now() - session.startedAt)
      this.recording = {
        status: 'saving',
        elapsedMs: session.elapsedMs,
        supported: this.recording.supported,
      }
      this.publish()
    }
    if (session.recorder.state === 'inactive') {
      this.finalizeRecording(session)
      return
    }
    try {
      session.recorder.stop()
    } catch {
      this.finalizeRecording(session)
    }
  }

  private finalizeRecording(session: RecordingSession): void {
    if (session.finalized) {
      return
    }
    session.finalized = true
    this.clearRecordingTimers(session)
    this.audio.stopCapture()
    for (const track of session.stream.getTracks()) {
      track.stop()
    }
    if (this.recordingSession === session) {
      this.recordingSession = null
    }
    if (session.discarded) {
      return
    }

    const elapsedMs =
      session.elapsedMs > 0
        ? session.elapsedMs
        : Math.max(0, Date.now() - session.startedAt)
    this.recording = {
      status: 'idle',
      elapsedMs: 0,
      supported: this.recording.supported,
    }
    if (session.errorMessage) {
      this.appendLog('error', `录屏失败：${session.errorMessage}`)
      this.showToast(`录屏失败：${session.errorMessage}`)
      this.publish()
      return
    }

    const mimeType =
      session.recorder.mimeType || session.mimeType || 'video/webm'
    const blob = new Blob(session.chunks, { type: mimeType })
    if (blob.size === 0) {
      this.appendLog('error', '录屏失败：浏览器未返回视频数据')
      this.showToast('录屏失败：浏览器未返回视频数据')
      this.publish()
      return
    }

    const extension = recordingExtensionForMimeType(mimeType)
    const filename = createCaptureFilename(
      session.appId,
      extension,
      new Date(session.startedAt),
    )
    downloadBlob(blob, filename)
    const duration = formatRecordingDuration(elapsedMs)
    const prefix =
      session.stopReason === 'screen-change'
        ? '屏幕已变化，'
        : session.stopReason === 'app-change'
          ? '已切换应用，'
          : session.stopReason === 'capture-change'
            ? '外壳显示已变化，'
            : ''
    this.appendLog(
      'event',
      `${prefix}录屏已保存：${filename}（${duration}）`,
    )
    this.showToast(`${prefix}录屏已保存：${filename}（${duration}）`)
    this.publish()
  }

  private discardRecording(): void {
    const session = this.recordingSession
    if (!session) {
      return
    }
    session.discarded = true
    session.finalized = true
    this.clearRecordingTimers(session)
    this.audio.stopCapture()
    for (const track of session.stream.getTracks()) {
      track.stop()
    }
    this.recordingSession = null
    if (session.recorder.state !== 'inactive') {
      try {
        session.recorder.stop()
      } catch {
        // The recording stream has already been torn down.
      }
    }
  }

  private setConnection(connection: SimulatorState['connection']): void {
    this.connection = connection
    this.publish()
  }

  private handleOperationError(label: string, error: unknown): void {
    this.setConnection('offline')
    const message = error instanceof Error ? error.message : String(error)
    this.appendLog('error', `${label}：${message}`)
    this.showToast(`${label}：${message}`)
    this.publish()
  }

  private loadApps(): boolean {
    this.apps = [...bundledApps]
    this.publish()
    return this.apps.length > 0
  }

  private addLocalDapApp(pkg: ParsedDapPackage): BundledApp {
    const key = `dap:${pkg.appId}`
    this.localDapSources.set(key, {
      id: pkg.appId,
      name: pkg.name,
      main: pkg.main,
      version: pkg.version,
      capabilities: pkg.capabilities,
      files: pkg.files,
    })
    const app: BundledApp = {
      id: pkg.appId,
      key,
      origin: 'dap',
      name: pkg.name,
      author: '',
      description: `本地 DAP 包：${pkg.fileName} · v${pkg.version}`,
      hasIcon: pkg.iconDataUrl !== null,
      iconDataUrl: pkg.iconDataUrl,
      manifestError: null,
      version: pkg.version,
      fileName: pkg.fileName,
    }
    const index = this.apps.findIndex((candidate) => candidate.key === key)
    if (index >= 0) {
      this.apps = this.apps.map((candidate, candidateIndex) =>
        candidateIndex === index ? app : candidate,
      )
    } else {
      this.apps = [...this.apps, app]
    }
    return app
  }

  private showNextInput(): void {
    if (this.activeInput || this.inputQueue.length === 0) {
      return
    }
    const next = this.inputQueue.shift()
    if (!next) {
      return
    }
    this.activeInput = {
      ...next,
      id: ++this.inputSequence,
    }
  }

  private enqueueInput(options: unknown): void {
    this.inputQueue.push(normalizeInputOptions(options))
    this.showNextInput()
  }

  private processItems(items: LuaItem[], replaying: boolean): void {
    for (const item of items) {
      if (!item || typeof item !== 'object') {
        continue
      }
      if (item.op) {
        this.renderer?.apply(item)
        continue
      }
      switch (item.type) {
        case 'screen':
          this.renderer?.configure(
            item.width,
            item.height,
            item.panel_width,
            item.panel_height,
            item.bar,
            item.bar_size,
          )
          break
        case 'state':
          this.luaState = normalizedState(item, this.luaState)
          break
        case 'log':
          this.appendLog(String(item.level || 'info'), String(item.text || ''))
          break
        case 'error': {
          const message = `${item.source || 'app'}: ${item.text || 'unknown error'}`
          this.appendLog('error', message)
          this.errorMessage = message
          break
        }
        case 'toast':
          if (!replaying) {
            const text = String(item.text || '')
            this.showToast(text)
            this.appendLog('info', `提示：${text}`)
          }
          break
        case 'audio':
          if (!replaying) {
            this.audio.handle(item)
          }
          break
        case 'ui_input':
          if (!replaying) {
            this.enqueueInput(item.options)
          }
          break
        case 'exit':
          this.exited = true
          break
        case 'timer':
          this.luaState = normalizedState(
            { timer_ms: Number(item.ms) || 0 },
            this.luaState,
          )
          break
        default:
          break
      }
    }
  }

  private applySnapshot(
    snapshot: SimSnapshot,
    options: SnapshotOptions = {},
  ): void {
    const reset =
      options.reset === true || snapshot.generation !== this.generation
    if (reset) {
      this.generation = snapshot.generation
      this.errorMessage = null
      this.exited = false
      this.activeInput = null
      this.inputQueue = []
      this.audio.stop()
      this.logs = []
      this.luaState = normalizedState(snapshot.state, defaultUiState())
      const app = this.apps.find(
        (candidate) => candidate.key === snapshot.appId,
      )
      if (app) {
        this.currentApp = app
      }
      this.renderer?.configure(
        snapshot.state.width,
        snapshot.state.height,
        snapshot.state.panel_width,
        snapshot.state.panel_height,
        snapshot.state.bar,
        snapshot.state.bar_size,
      )
      this.processItems(snapshot.items, true)
      this.luaState = normalizedState(snapshot.state, this.luaState)
      if (snapshot.lastError) {
        this.errorMessage = snapshot.lastError
      }
      this.exited = snapshot.exited

      const reason = options.reason || 'launch'
      if (reason === 'launch') {
        const previewLabel =
          this.currentApp?.origin === 'dap'
            ? `DAP 包预览${this.currentApp.fileName ? `：${this.currentApp.fileName}` : ''}`
            : '源码预览'
        this.appendLog(
          'event',
          `已启动 ${this.currentApp?.name || snapshot.appId}（${previewLabel} · 浏览器内 Lua 5.4 · 当前标签页独立会话）`,
        )
      } else if (reason === 'reload') {
        this.appendLog('event', '应用已重新加载')
      } else if (reason === 'clear') {
        this.appendLog('event', '应用数据已清空并重新启动')
      } else if (reason === 'relaunch') {
        this.appendLog('event', '应用已重新运行')
      }
    } else {
      this.processItems(snapshot.items, false)
      this.luaState = normalizedState(snapshot.state, this.luaState)
      if (snapshot.lastError && !this.errorMessage) {
        this.errorMessage = snapshot.lastError
      }
      this.exited = snapshot.exited
    }
    this.connection = 'online'
    this.syncScreen()
    this.scheduleTelemetry()
    this.publish()
  }

  private currentOrientation(): 'portrait' | 'landscape' {
    return this.renderer
      ? this.renderer.panelWidth > this.renderer.panelHeight
        ? 'landscape'
        : 'portrait'
      : this.screen.landscape
        ? 'landscape'
        : 'portrait'
  }

  private currentOrientationSize(
    explicitOrientation: string | null = null,
  ): { width: number; height: number } {
    const orientation =
      explicitOrientation || this.currentOrientation()
    return orientation === 'landscape'
      ? { width: 1216, height: 684 }
      : { width: 684, height: 1216 }
  }

  private async launchApp(
    appKey: string,
    orientation: string | null = null,
  ): Promise<void> {
    const app = this.apps.find((candidate) => candidate.key === appKey)
    if (!app || !this.client) {
      return
    }
    const previousAppKey = this.currentApp?.key ?? null
    if (previousAppKey && previousAppKey !== app.key) {
      this.stopRecordingFor('app-change')
    }
    this.stateEpoch += 1
    const epoch = this.stateEpoch
    this.currentApp = app
    this.setConnection('connecting')
    const size = this.currentOrientationSize(orientation)
    try {
      const localApp =
        app.origin === 'dap' ? this.localDapSources.get(app.key) : undefined
      const snapshot = await this.client.launch(
        app.key,
        size.width,
        size.height,
        this.sessionId,
        localApp,
        this.wifiEnabled,
      )
      if (epoch !== this.stateEpoch) {
        return
      }
      if (app.origin === 'source') {
        saveString('lumi-sim-app', app.key)
      }
      saveString(
        'lumi-sim-orientation',
        size.width > size.height ? 'landscape' : 'portrait',
      )
      this.applySnapshot(snapshot, { reason: 'launch', reset: true })
    } catch (error) {
      if (epoch !== this.stateEpoch) {
        return
      }
      this.handleOperationError('启动失败', error)
    }
  }

  private enqueueEvent(command: SimCommand): Promise<void> {
    const epoch = this.stateEpoch
    this.eventQueue = this.eventQueue
      .then(async () => {
        if (epoch !== this.stateEpoch || !this.client) {
          return
        }
        const snapshot = await this.client.command(command)
        if (epoch !== this.stateEpoch) {
          return
        }
        this.applySnapshot(snapshot, { reason: 'event' })
      })
      .catch((error: unknown) => {
        const message = error instanceof Error ? error.message : String(error)
        this.appendLog('error', `事件发送失败：${message}`)
        this.setConnection('offline')
      })
    return this.eventQueue
  }

  private sendResize(orientation: string): void {
    if (this.exited) {
      void this.launchApp(this.currentApp?.key ?? '', orientation)
      return
    }
    const size = this.currentOrientationSize(orientation)
    if (
      this.renderer &&
      size.width === this.renderer.panelWidth &&
      size.height === this.renderer.panelHeight
    ) {
      return
    }
    this.stopRecordingFor('screen-change')
    saveString('lumi-sim-orientation', orientation)
    void this.enqueueEvent({
      cmd: 'resize',
      width: size.width,
      height: size.height,
    })
    this.appendLog('event', `旋转屏幕：${size.width}×${size.height}`)
    this.publish()
  }

  private handleRendererLayout(): void {
    if (!this.renderer) {
      return
    }
    if (this.layoutFrame !== null) {
      return
    }
    this.layoutFrame = requestAnimationFrame(() => {
      this.layoutFrame = null
      if (!this.renderer) {
        return
      }
      this.syncScreen()
      this.scheduleTelemetry()
      this.publish()
    })
  }

  private syncScreen(): void {
    if (!this.renderer) {
      return
    }
    const nextScreen: SimulatorScreen = {
      width: this.renderer.width,
      height: this.renderer.height,
      panelWidth: this.renderer.panelWidth,
      panelHeight: this.renderer.panelHeight,
      landscape: this.renderer.panelWidth > this.renderer.panelHeight,
      barSide: this.renderer.barSide,
      barSize: this.renderer.barSize,
    }
    const session = this.recordingSession
    if (
      session &&
      this.recording.status === 'recording' &&
      (nextScreen.width !== session.width ||
        nextScreen.height !== session.height)
    ) {
      this.stopRecordingFor('screen-change')
    }
    this.screen = nextScreen
  }

  private focusPlayArea(): void {
    this.viewportElements?.displayCanvas.focus({ preventScroll: true })
  }

  private handlePointerDown(event: PointerEvent): void {
    if (!this.renderer || (event.pointerType === 'mouse' && event.button !== 0)) {
      return
    }
    this.audio.resume()
    this.focusPlayArea()
    const point = this.renderer.logicalPoint(event.clientX, event.clientY)
    this.activePointerId = event.pointerId
    this.pointerState = {
      start: point,
      last: point,
      moved: false,
      lastMoveSent: 0,
    }
    this.viewportElements?.displayCanvas.setPointerCapture(event.pointerId)
    this.hoverPoint = point
    this.scheduleTelemetry()
    void this.enqueueEvent({
      cmd: 'touch',
      ev: 'down',
      x: Math.round(point.x),
      y: Math.round(point.y),
    })
    event.preventDefault()
  }

  private handlePointerMove(event: PointerEvent): void {
    if (!this.renderer) {
      return
    }
    const point = this.renderer.logicalPoint(event.clientX, event.clientY)
    this.hoverPoint = point
    if (!this.pointerState || event.pointerId !== this.activePointerId) {
      this.scheduleTelemetry()
      return
    }
    this.pointerState.last = point
    if (distanceBetween(this.pointerState.start, point) > 5) {
      this.pointerState.moved = true
    }
    if (
      this.luaState.drag_mode &&
      performance.now() - this.pointerState.lastMoveSent >= 16
    ) {
      this.pointerState.lastMoveSent = performance.now()
      void this.enqueueEvent({
        cmd: 'touch',
        ev: 'move',
        x: Math.round(point.x),
        y: Math.round(point.y),
      })
    }
    this.scheduleTelemetry()
  }

  private finishPointer(event: PointerEvent, cancelled: boolean): void {
    if (
      !this.renderer ||
      !this.pointerState ||
      event.pointerId !== this.activePointerId
    ) {
      return
    }
    const active = this.pointerState
    const point = cancelled
      ? active.last
      : this.renderer.logicalPoint(event.clientX, event.clientY)
    this.pointerState = null
    this.activePointerId = null
    this.hoverPoint = point
    this.scheduleTelemetry()

    void this.enqueueEvent({
      cmd: 'touch',
      ev: 'up',
      x: Math.round(point.x),
      y: Math.round(point.y),
    })
    if (cancelled) {
      return
    }

    const dx = point.x - active.start.x
    const dy = point.y - active.start.y
    const threshold = Math.max(
      36,
      Math.min(this.renderer.width, this.renderer.height) * 0.08,
    )
    if (
      active.moved &&
      !this.luaState.drag_mode &&
      Math.max(Math.abs(dx), Math.abs(dy)) >= threshold
    ) {
      if (Math.abs(dx) >= Math.abs(dy)) {
        const fingerDirection = dx > 0 ? '右滑' : '左滑'
        const callbackValue = dx > 0 ? -1 : 1
        void this.enqueueEvent({ cmd: 'swipe', dir: callbackValue })
        this.appendLog(
          'gesture',
          `${fingerDirection} → on_swipe(${callbackValue})`,
        )
      } else {
        const fingerDirection = dy > 0 ? '下滑' : '上滑'
        const callbackValue = dy > 0 ? 1 : -1
        void this.enqueueEvent({ cmd: 'vswipe', dir: callbackValue })
        this.appendLog(
          'gesture',
          `${fingerDirection} → on_vswipe(${callbackValue})`,
        )
      }
      this.publish()
    } else if (!active.moved) {
      this.appendLog(
        'event',
        `点击 (${Math.round(point.x)}, ${Math.round(point.y)})`,
      )
      this.publish()
    }
  }

  private sendKeyboardGesture(key: string): void {
    if (this.exited || this.luaState.drag_mode) {
      return
    }
    const mapping: Record<
      string,
      { command: SimCommand; text: string }
    > = {
      ArrowLeft: {
        command: { cmd: 'swipe', dir: 1 },
        text: '← on_swipe(1)',
      },
      ArrowRight: {
        command: { cmd: 'swipe', dir: -1 },
        text: '→ on_swipe(-1)',
      },
      ArrowUp: {
        command: { cmd: 'vswipe', dir: -1 },
        text: '↑ on_vswipe(-1)',
      },
      ArrowDown: {
        command: { cmd: 'vswipe', dir: 1 },
        text: '↓ on_vswipe(1)',
      },
    }
    const action = mapping[key]
    if (!action) {
      return
    }
    this.appendLog('gesture', action.text)
    this.publish()
    void this.enqueueEvent(action.command)
  }

  private handleKeyDown(event: KeyboardEvent): void {
    if (this.activeInput && event.key === 'Escape') {
      event.preventDefault()
      this.finishInput(false, '')
      return
    }
    const target = event.target
    const typing =
      target instanceof HTMLInputElement ||
      target instanceof HTMLSelectElement ||
      target instanceof HTMLTextAreaElement
    if (typing || this.activeInput) {
      return
    }
    if (event.metaKey || event.ctrlKey || event.altKey) {
      return
    }
    if (
      event.key === 'ArrowUp' ||
      event.key === 'ArrowDown' ||
      event.key === 'ArrowLeft' ||
      event.key === 'ArrowRight'
    ) {
      event.preventDefault()
      this.sendKeyboardGesture(event.key)
    } else if (event.key === '[') {
      this.sendSoftKey(0, '左键')
    } else if (event.key === ']') {
      this.sendSoftKey(2, '右键')
    } else if (event.key.toLowerCase() === 'o') {
      this.toggleOrientation()
    } else if (event.key.toLowerCase() === 'r') {
      void this.reloadApp('reload')
    }
  }

  private hasFiles(event: DragEvent): boolean {
    return Array.from(event.dataTransfer?.types ?? []).includes('Files')
  }

  private handleDragEnter(event: DragEvent): void {
    if (!this.hasFiles(event)) {
      return
    }
    event.preventDefault()
    this.dragDepth += 1
    this.draggingFile = true
    this.publish()
  }

  private handleDragOver(event: DragEvent): void {
    if (!this.hasFiles(event)) {
      return
    }
    event.preventDefault()
    if (event.dataTransfer) {
      event.dataTransfer.dropEffect = 'copy'
    }
  }

  private handleDragLeave(event: DragEvent): void {
    if (this.dragDepth === 0) {
      return
    }
    this.dragDepth = Math.max(0, this.dragDepth - 1)
    if (this.dragDepth === 0 || event.relatedTarget === null) {
      this.dragDepth = 0
      this.draggingFile = false
      this.publish()
    }
  }

  private async handleDrop(event: DragEvent): Promise<void> {
    const files = Array.from(event.dataTransfer?.files ?? [])
    if (files.length === 0) {
      return
    }
    event.preventDefault()
    this.dragDepth = 0
    this.draggingFile = false
    this.publish()
    const dapFile = files.find((candidate) =>
      candidate.name.toLowerCase().endsWith('.dap'),
    )
    if (!dapFile) {
      const message = '请拖入 .dap 文件'
      this.appendLog('error', `DAP 预览失败：${message}`)
      this.showToast(`DAP 预览失败：${message}`)
      this.publish()
      return
    }
    if (files.length > 1) {
      this.showToast('一次预览一个 DAP 包，已选择第一个 .dap 文件')
      this.publish()
    }
    await this.loadDapFile(dapFile)
  }
}
