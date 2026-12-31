// @vitest-environment jsdom

import { afterEach, describe, expect, test, vi } from 'vitest'
import { cleanup, render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import {
  RouterProvider,
  createMemoryHistory,
  createRouter,
} from '@tanstack/react-router'
import { routeTree } from '../../src/routeTree.gen'

function renderParking(url: string) {
  const router = createRouter({
    routeTree,
    history: createMemoryHistory({ initialEntries: [url] }),
  })
  render(<RouterProvider router={router} />)
  return router
}

afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

describe('parking page', () => {
  test('renders the validated contact and opens the native dial link', async () => {
    renderParking('/parking?d=BhOAAAAAH___CeW8oOWFiOeUnwgGQTEyMzQ1')

    const call = await screen.findByRole('link', {
      name: '拨打车主电话 138 0000 0001',
    })
    expect(call).toHaveAttribute('href', 'tel:13800000001')
    expect(screen.getByText('张先生')).toBeInTheDocument()
    expect(screen.getByText('车牌 沪A·12345')).toBeInTheDocument()
    expect(screen.getByText('联系信息已确认')).toBeInTheDocument()
    expect(screen.queryByText(/模拟器/)).toBeNull()
    expect(document.title).toBe('停车联系 · 张先生')
  })

  test('copies the raw phone number as a fallback', async () => {
    const user = userEvent.setup()
    const writeText = vi.spyOn(navigator.clipboard, 'writeText')
    renderParking('/parking?d=BhOAAAAAH___CeW8oOWFiOeUnwgGQTEyMzQ1')

    await user.click(
      await screen.findByRole('button', { name: '复制号码备用' }),
    )

    expect(writeText).toHaveBeenCalledWith('13800000001')
    expect(
      screen.getByRole('button', { name: '号码已复制' }),
    ).toBeInTheDocument()
  })

  test('shows a focused error state for an invalid code', async () => {
    renderParking('/parking?v=2&p=13800000001')

    expect(
      await screen.findByRole('heading', { name: '链接信息不完整' }),
    ).toBeInTheDocument()
    expect(screen.queryByRole('link', { name: /拨打车主电话/ })).toBeNull()
    expect(screen.queryByRole('link', { name: /模拟器/ })).toBeNull()
    expect(
      screen
        .queryAllByRole('link')
        .filter((link) => link.getAttribute('href')?.includes('simulator')),
    ).toEqual([])
    expect(document.title).toBe('停车联系 · 信息不完整')
  })
})
