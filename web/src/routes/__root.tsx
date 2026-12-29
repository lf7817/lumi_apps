import {
  HeadContent,
  Link,
  Outlet,
  ScrollRestoration,
  createRootRoute,
} from '@tanstack/react-router'
import { AlertTriangle, ArrowLeft } from 'lucide-react'
import { Button } from '@/components/ui/button'

function RootLayout() {
  return (
    <>
      <HeadContent />
      <Outlet />
      <ScrollRestoration />
    </>
  )
}

function NotFoundPage() {
  return (
    <main className="grid min-h-svh place-items-center bg-[#f4f1e8] px-6">
      <div className="max-w-lg text-center">
        <p className="font-mono text-xs tracking-[0.22em] text-[#6a766d] uppercase">
          404 · Not Found
        </p>
        <h1 className="mt-5 font-heading text-4xl font-semibold tracking-[-0.04em] text-[#172019]">
          这一页还在纸上。
        </h1>
        <p className="mt-4 leading-7 text-[#5f6b62]">
          地址可能已经变化，或者页面尚未加入 Lumi Apps。
        </p>
        <Button asChild size="lg" className="mt-8">
          <Link to="/">
            <ArrowLeft aria-hidden="true" />
            打开模拟器
          </Link>
        </Button>
      </div>
    </main>
  )
}

function ErrorPage() {
  return (
    <main className="grid min-h-svh place-items-center bg-[#f4f1e8] px-6">
      <div className="max-w-lg rounded-[2rem] border border-[#9c443b]/20 bg-[#fffaf1] p-8 text-center shadow-xl">
        <AlertTriangle className="mx-auto size-8 text-[#a23f35]" />
        <h1 className="mt-5 font-heading text-2xl font-semibold">
          页面加载失败
        </h1>
        <p className="mt-3 leading-7 text-[#5f6b62]">
          当前版本可能已经更新，刷新页面即可载入最新资源。
        </p>
        <Button className="mt-6" onClick={() => window.location.reload()}>
          重新加载
        </Button>
      </div>
    </main>
  )
}

export const Route = createRootRoute({
  component: RootLayout,
  notFoundComponent: NotFoundPage,
  errorComponent: ErrorPage,
  head: () => ({
    meta: [
      { charSet: 'utf-8' },
      { name: 'viewport', content: 'width=device-width, initial-scale=1.0' },
    ],
    links: [
      {
        rel: 'icon',
        type: 'image/svg+xml',
        href: `${import.meta.env.BASE_URL}favicon.svg`,
      },
    ],
  }),
})
