// @vitest-environment jsdom

import { afterEach, describe, expect, test, vi } from 'vitest'
import { cleanup, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import type { SimulatorController } from '../../src/features/simulator/model/simulator-controller'
import type {
  SimulatorRecording,
  SimulatorState,
} from '../../src/features/simulator/model/types'
import { SimulatorCaptureControls } from '../../src/features/simulator/components/simulator-capture-controls'

interface StateOverrides {
  connection?: SimulatorState['connection']
  currentApp?: SimulatorState['currentApp']
  exited?: boolean
  recording?: Partial<SimulatorRecording>
}

function createState(overrides: StateOverrides = {}): SimulatorState {
  return {
    connection: 'online',
    currentApp: {
      id: 'lf7817.2048',
      key: '2048',
      name: '2048',
    } as SimulatorState['currentApp'],
    exited: false,
    recording: {
      status: 'idle',
      elapsedMs: 0,
      supported: true,
      ...overrides.recording,
    },
    ...overrides,
  } as SimulatorState
}

function createController() {
  return {
    captureScreenshot: vi.fn(),
    startRecording: vi.fn(),
    stopRecording: vi.fn(),
  } as unknown as SimulatorController
}

afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

describe('simulator capture controls', () => {
  test('captures a screenshot and starts recording', async () => {
    const user = userEvent.setup()
    const controller = createController()
    render(
      <SimulatorCaptureControls
        controller={controller}
        state={createState()}
      />,
    )

    await user.click(
      screen.getByRole('button', {
        name: '截取游戏区域并下载 PNG',
      }),
    )
    await user.click(
      screen.getByRole('button', { name: '录制游戏区域' }),
    )

    expect(controller.captureScreenshot).toHaveBeenCalledOnce()
    expect(controller.startRecording).toHaveBeenCalledOnce()
  })

  test('shows elapsed time and stops an active recording', async () => {
    const user = userEvent.setup()
    const controller = createController()
    render(
      <SimulatorCaptureControls
        controller={controller}
        state={createState({
          recording: { status: 'recording', elapsedMs: 65_000 },
        })}
      />,
    )

    expect(screen.getByText('01:05')).toBeInTheDocument()
    const stop = screen.getByRole('button', {
      name: '停止录屏，已录制 01:05',
    })
    expect(stop).toHaveAttribute('aria-pressed', 'true')
    await user.click(stop)

    expect(controller.stopRecording).toHaveBeenCalledOnce()
  })

  test('disables unavailable capture actions and saving state', () => {
    const controller = createController()
    const { rerender } = render(
      <SimulatorCaptureControls
        controller={controller}
        state={createState({
          recording: { supported: false },
        })}
      />,
    )

    expect(
      screen.getByRole('button', {
        name: '截取游戏区域并下载 PNG',
      }),
    ).toBeEnabled()
    expect(
      screen.getByRole('button', {
        name: '当前浏览器不支持游戏区域录屏',
      }),
    ).toBeDisabled()

    rerender(
      <SimulatorCaptureControls
        controller={controller}
        state={createState({
          connection: 'offline',
          currentApp: null,
        })}
      />,
    )
    expect(
      screen.getByRole('button', {
        name: '截取游戏区域并下载 PNG',
      }),
    ).toBeDisabled()
    expect(
      screen.getByRole('button', { name: '录制游戏区域' }),
    ).toBeDisabled()

    rerender(
      <SimulatorCaptureControls
        controller={controller}
        state={createState({ exited: true })}
      />,
    )
    expect(
      screen.getByRole('button', {
        name: '截取游戏区域并下载 PNG',
      }),
    ).toBeEnabled()
    expect(
      screen.getByRole('button', { name: '录制游戏区域' }),
    ).toBeDisabled()

    rerender(
      <SimulatorCaptureControls
        controller={controller}
        state={createState({
          recording: { status: 'saving', elapsedMs: 12_000 },
        })}
      />,
    )
    expect(
      screen.getByRole('button', { name: '正在保存录屏' }),
    ).toBeDisabled()
  })

  test('renders compact icon controls with the same accessible actions', () => {
    const controller = createController()
    render(
      <SimulatorCaptureControls
        controller={controller}
        state={createState()}
        compact
      />,
    )

    expect(
      screen.getByRole('button', {
        name: '截取游戏区域并下载 PNG',
      }),
    ).toBeInTheDocument()
    expect(
      screen.getByRole('button', { name: '录制游戏区域' }),
    ).toBeInTheDocument()
  })
})
