// @vitest-environment jsdom

import { afterEach, describe, expect, test, vi } from 'vitest'
import { cleanup, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import type { SimulatorController } from '../../src/features/simulator/model/simulator-controller'
import type { SimulatorState } from '../../src/features/simulator/model/types'
import { SimulatorMobileBar } from '../../src/features/simulator/components/simulator-mobile-chrome'

const app = {
  id: 'lf7817.magic-tower-classic',
  key: 'magic-tower-classic',
  name: '魔塔·经典',
  hasIcon: false,
}

function createState(): SimulatorState {
  return {
    connection: 'online',
    currentApp: app,
    apps: [app],
    exited: false,
    recording: {
      status: 'idle',
      elapsedMs: 0,
      supported: true,
    },
    screen: { landscape: false },
    showShell: true,
    einkCalibrated: true,
    showRefresh: true,
    soundEnabled: true,
    wifiEnabled: true,
  } as unknown as SimulatorState
}

function createController() {
  return {
    launchSelectedApp: vi.fn(),
    captureScreenshot: vi.fn(),
    startRecording: vi.fn(),
    stopRecording: vi.fn(),
    setOrientation: vi.fn(),
    setShowShell: vi.fn(),
    setEinkCalibrated: vi.fn(),
    setShowRefresh: vi.fn(),
    setSoundEnabled: vi.fn(),
    setWifiEnabled: vi.fn(),
    reloadApp: vi.fn(),
    clearAppData: vi.fn(),
  } as unknown as SimulatorController
}

afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

describe('simulator mobile chrome', () => {
  test('opens a settings sheet with every simulator toggle', async () => {
    const user = userEvent.setup()
    const controller = createController()
    render(
      <SimulatorMobileBar
        controller={controller}
        state={createState()}
      />,
    )

    expect(
      screen.queryByRole('dialog', { name: '模拟器设置' }),
    ).not.toBeInTheDocument()

    const settingsButton = screen.getByRole('button', {
      name: '打开模拟器设置',
    })
    await user.click(settingsButton)

    expect(
      screen.getByRole('dialog', { name: '模拟器设置' }),
    ).toBeInTheDocument()
    expect(settingsButton).toHaveAttribute('aria-expanded', 'true')

    const labels = [
      '显示机身外壳',
      '墨水屏灰阶校准',
      '显示刷新区域',
      '模拟提示音',
      '模拟 Wi-Fi（直连浏览器网络）',
    ]
    for (const label of labels) {
      expect(
        screen.getByRole('checkbox', { name: label }),
      ).toBeChecked()
    }

    await user.click(
      screen.getByRole('checkbox', { name: '显示机身外壳' }),
    )
    await user.click(
      screen.getByRole('checkbox', { name: '墨水屏灰阶校准' }),
    )
    await user.click(
      screen.getByRole('checkbox', { name: '显示刷新区域' }),
    )
    await user.click(
      screen.getByRole('checkbox', { name: '模拟提示音' }),
    )
    await user.click(
      screen.getByRole('checkbox', {
        name: '模拟 Wi-Fi（直连浏览器网络）',
      }),
    )

    expect(controller.setShowShell).toHaveBeenCalledWith(false)
    expect(controller.setEinkCalibrated).toHaveBeenCalledWith(false)
    expect(controller.setShowRefresh).toHaveBeenCalledWith(false)
    expect(controller.setSoundEnabled).toHaveBeenCalledWith(false)
    expect(controller.setWifiEnabled).toHaveBeenCalledWith(false)
  })

  test('offers reload and clear-data actions inside the settings sheet', async () => {
    const user = userEvent.setup()
    const controller = createController()
    vi.spyOn(window, 'confirm').mockReturnValue(true)
    render(
      <SimulatorMobileBar
        controller={controller}
        state={createState()}
      />,
    )

    await user.click(
      screen.getByRole('button', { name: '打开模拟器设置' }),
    )
    await user.click(
      screen.getByRole('button', { name: '重新加载' }),
    )
    expect(controller.reloadApp).toHaveBeenCalledWith('reload')
    expect(
      screen.queryByRole('dialog', { name: '模拟器设置' }),
    ).not.toBeInTheDocument()

    await user.click(
      screen.getByRole('button', { name: '打开模拟器设置' }),
    )
    await user.click(
      screen.getByRole('button', { name: '清空数据' }),
    )
    expect(window.confirm).toHaveBeenCalledWith(
      '清空 魔塔·经典 的当前标签页存档？',
    )
    expect(controller.clearAppData).toHaveBeenCalledOnce()
  })
})
