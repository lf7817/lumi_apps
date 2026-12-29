import {
  createFileRoute,
  lazyRouteComponent,
} from '@tanstack/react-router'

const SimulatorPage = lazyRouteComponent(
  () => import('@/features/simulator/components/simulator-page'),
  'SimulatorPage',
)

export const Route = createFileRoute('/simulator')({
  component: SimulatorPage,
  pendingComponent: () => (
    <div className="grid min-h-svh place-items-center bg-[#111713] font-mono text-sm text-white/45">
      正在载入 Lua 运行时…
    </div>
  ),
  head: () => ({
    meta: [
      { title: 'Lumi Lua 模拟器 · Lumi Apps' },
      {
        name: 'description',
        content:
          '在浏览器中运行的小纸 Pico（Lumi）Lua 应用模拟器，每个标签页使用独立的 Lua 5.4 WebAssembly 会话。',
      },
    ],
  }),
})
