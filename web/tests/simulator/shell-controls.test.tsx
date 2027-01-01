// @vitest-environment jsdom

import { afterEach, describe, expect, test, vi } from 'vitest'
import { cleanup, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import type { SimulatorController } from '../../src/features/simulator/model/simulator-controller'
import { SimulatorShellControls } from '../../src/features/simulator/components/simulator-shell-controls'

afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

describe('simulator shell controls', () => {
  test('maps the three physical keys to left, home, and right actions', async () => {
    const user = userEvent.setup()
    const controller = {
      sendSoftKey: vi.fn(),
      exitApp: vi.fn(),
    } as unknown as SimulatorController
    render(<SimulatorShellControls controller={controller} />)

    await user.click(
      screen.getByRole('button', { name: '物理左键' }),
    )
    await user.click(
      screen.getByRole('button', { name: '物理中键（首页）' }),
    )
    await user.click(
      screen.getByRole('button', { name: '物理右键' }),
    )

    expect(controller.sendSoftKey).toHaveBeenNthCalledWith(1, 0, '左键')
    expect(controller.exitApp).toHaveBeenCalledOnce()
    expect(controller.sendSoftKey).toHaveBeenNthCalledWith(2, 2, '右键')
  })
})
