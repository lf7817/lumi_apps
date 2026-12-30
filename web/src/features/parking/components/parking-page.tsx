import { useEffect, useRef, useState } from 'react'
import { Link, useSearch } from '@tanstack/react-router'
import {
  ArrowLeft,
  CarFront,
  Check,
  Copy,
  PhoneCall,
  ShieldCheck,
  TriangleAlert,
} from 'lucide-react'
import { Button } from '@/components/ui/button'
import { cn } from '@/lib/utils'
import { copyText } from '@/shared/lib/clipboard'
import {
  decodeParkingContact,
  formatPhone,
  formatPlate,
  type ParkingContact,
} from '../codec/parking-contact'

function useCopyFeedback() {
  const [state, setState] = useState<'idle' | 'copied' | 'failed'>('idle')
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null)

  useEffect(
    () => () => {
      if (timer.current !== null) {
        clearTimeout(timer.current)
      }
    },
    [],
  )

  const copy = async (text: string) => {
    const copied = await copyText(text)
    setState(copied ? 'copied' : 'failed')
    if (timer.current !== null) {
      clearTimeout(timer.current)
    }
    timer.current = setTimeout(() => {
      setState('idle')
      timer.current = null
    }, 1800)
  }

  return { state, copy }
}

function StatusPill({
  ready,
  children,
}: {
  ready: boolean
  children: React.ReactNode
}) {
  return (
    <span
      className={cn(
        'inline-flex items-center gap-2 rounded-full border px-3 py-1.5 text-xs font-semibold',
        ready
          ? 'border-white/12 bg-white/8 text-[#dcebe0]'
          : 'border-[#e49a8e]/20 bg-[#a9483d]/14 text-[#f1c2ba]',
      )}
    >
      <span
        className={cn(
          'size-1.5 rounded-full',
          ready ? 'bg-[#a8d7b6]' : 'bg-[#ec9b8e]',
        )}
      />
      {children}
    </span>
  )
}

function ContactCard({ contact }: { contact: ParkingContact }) {
  const { state: copyState, copy } = useCopyFeedback()
  const effectiveLabel = contact.label || '临时停靠车辆'
  const isWechat = /MicroMessenger/i.test(navigator.userAgent)
  const displayPhone = formatPhone(contact.phone)

  useEffect(() => {
    document.title = contact.label
      ? `停车联系 · ${contact.label}`
      : contact.plate
        ? `停车联系 · ${formatPlate(contact.plate)}`
        : '停车联系'
  }, [contact.label, contact.plate])

  return (
    <div className="overflow-hidden rounded-[2rem] border border-[#183e2c]/12 bg-[#fbf8ef] shadow-[0_30px_90px_rgba(33,57,42,0.14)] sm:rounded-[3rem]">
      <div className="grid lg:grid-cols-[1.03fr_0.97fr]">
        <section className="relative overflow-hidden bg-[#174b36] px-6 py-8 text-[#f3f6ed] sm:px-10 sm:py-11 lg:min-h-[660px] lg:px-12 lg:py-12">
          <div className="pointer-events-none absolute -top-24 -right-24 size-72 rounded-full border border-white/8" />
          <div className="pointer-events-none absolute -top-8 -right-8 size-40 rounded-full border border-white/8" />
          <div className="relative flex h-full flex-col">
            <div className="flex items-center justify-between gap-4">
              <span className="inline-flex items-center gap-2 font-mono text-[0.64rem] tracking-[0.2em] text-white/55 uppercase">
                <span className="h-px w-6 bg-white/35" />
                Park &amp; call
              </span>
              <StatusPill ready>联系信息已确认</StatusPill>
            </div>

            <div className="mt-14 lg:mt-20">
              <p className="text-sm text-[#bcd6c5]/80">临时停车 · 请多包涵</p>
              <h1 className="mt-4 font-heading text-[clamp(2.8rem,6vw,5.4rem)] leading-[0.93] font-semibold tracking-[-0.065em]">
                别着急，
                <br />
                <span className="text-[#b9d8c2]">我来挪车。</span>
              </h1>
              <p className="mt-6 max-w-md text-sm leading-7 text-white/62 sm:text-base">
                如果我的车挡住了你，点击电话按钮，就能直接联系到我。
              </p>
            </div>

            <div className="mt-auto pt-12">
              <div className="flex items-center gap-4 rounded-2xl border border-white/10 bg-white/6 p-4 backdrop-blur-sm">
                <span className="grid size-12 shrink-0 place-items-center rounded-2xl bg-[#dbe7d8] font-heading text-lg font-semibold text-[#173427]">
                  {effectiveLabel.slice(0, 1)}
                </span>
                <div className="min-w-0 flex-1">
                  <p className="font-mono text-[0.58rem] tracking-[0.16em] text-white/42 uppercase">
                    车主登记
                  </p>
                  <p className="mt-1 truncate font-semibold text-white">
                    {effectiveLabel}
                  </p>
                  {contact.plate && (
                    <p className="mt-0.5 text-xs text-white/48">
                      车牌 {formatPlate(contact.plate)}
                    </p>
                  )}
                </div>
                <span className="hidden rounded-full border border-[#a8d4b5]/20 px-2.5 py-1 text-[0.66rem] text-[#badbc4] sm:inline">
                  已留电话
                </span>
              </div>
              <p className="mt-4 flex items-start gap-2 text-[0.7rem] leading-5 text-white/38">
                <ShieldCheck
                  className="mt-0.5 size-3.5 shrink-0"
                  aria-hidden="true"
                />
                本页信息来自你扫描的停车码，仅用于挪车沟通。
              </p>
            </div>
          </div>
        </section>

        <section className="relative flex flex-col px-6 py-8 sm:px-10 sm:py-11 lg:min-h-[660px] lg:px-12 lg:py-12">
          <div className="relative mb-8 overflow-hidden rounded-[1.7rem] border border-[#234532]/10 bg-[#e7ecdf] p-5">
            <div className="absolute inset-x-0 bottom-6 h-px bg-[#244e38]/15" />
            <div className="absolute top-5 right-5 font-mono text-[0.58rem] tracking-[0.17em] text-[#42624f]/55 uppercase">
              Please move your car
            </div>
            <div className="relative flex h-36 items-center justify-center">
              <div className="absolute left-0 h-px w-14 bg-[#315d45]/20" />
              <div className="absolute right-0 h-px w-20 bg-[#315d45]/20" />
              <div className="grid size-24 place-items-center rounded-[2rem] border border-[#244a36]/12 bg-[#f8f5eb] shadow-[0_16px_35px_rgba(35,65,45,0.13)]">
                <CarFront
                  className="size-11 text-[#234b36]"
                  strokeWidth={1.45}
                  aria-hidden="true"
                />
              </div>
            </div>
          </div>

          <div className="flex flex-1 flex-col justify-center">
            <p className="font-mono text-[0.64rem] tracking-[0.18em] text-[#607168] uppercase">
              One tap to call
            </p>
            <p className="mt-4 font-heading text-[clamp(2rem,5vw,3.3rem)] leading-none font-semibold tracking-[-0.05em] text-[#18251d]">
              {displayPhone}
            </p>
            <p className="mt-3 text-sm leading-6 text-[#657269]">
              点击后由系统拨号确认，不会在网页内直接拨出。
            </p>

            <Button
              asChild
              className="mt-7 h-14 w-full rounded-2xl bg-[#1c593e] px-5 text-base font-semibold text-white shadow-[0_16px_35px_rgba(28,89,62,0.22)] hover:bg-[#154b33]"
            >
              <a
                href={`tel:${contact.phone}`}
                aria-label={`拨打车主电话 ${displayPhone}`}
              >
                <PhoneCall className="size-5" aria-hidden="true" />
                一键拨打车主电话
              </a>
            </Button>

            <Button
              type="button"
              variant="outline"
              className="mt-3 h-12 w-full rounded-2xl border-[#234532]/14 bg-transparent text-[#284638] hover:bg-[#e7ecdf]"
              onClick={() => void copy(contact.phone)}
            >
              {copyState === 'copied' ? (
                <Check aria-hidden="true" />
              ) : (
                <Copy aria-hidden="true" />
              )}
              {copyState === 'copied'
                ? '号码已复制'
                : copyState === 'failed'
                  ? '复制失败，请长按号码'
                  : '复制号码备用'}
            </Button>

            {isWechat && (
              <p className="mt-4 rounded-xl border border-[#c6a05a]/20 bg-[#f5ead0] px-3.5 py-3 text-xs leading-5 text-[#725c31]">
                在微信内如无法直接拨号，可以先复制号码，再打开系统电话应用。
              </p>
            )}
          </div>

          <p className="mt-8 border-t border-[#234532]/8 pt-4 text-center text-[0.68rem] text-[#7a857d]">
            不保存、不上传，本页不附加任何第三方脚本。
          </p>
        </section>
      </div>
    </div>
  )
}

function InvalidCard() {
  useEffect(() => {
    document.title = '停车联系 · 信息不完整'
  }, [])

  return (
    <div className="mx-auto max-w-xl rounded-[2rem] border border-[#174b36]/12 bg-[#fbf8ef] p-8 text-center shadow-[0_30px_90px_rgba(33,57,42,0.12)] sm:p-12">
      <span className="mx-auto grid size-14 place-items-center rounded-2xl bg-[#f0dfd4] text-[#9c463b]">
        <TriangleAlert className="size-6" aria-hidden="true" />
      </span>
      <p className="mt-6 font-mono text-[0.64rem] tracking-[0.18em] text-[#7b867e] uppercase">
        Invalid parking code
      </p>
      <h1 className="mt-3 font-heading text-3xl font-semibold tracking-[-0.045em] text-[#1a291f]">
        链接信息不完整
      </h1>
      <p className="mx-auto mt-4 max-w-md text-sm leading-7 text-[#657269]">
        这个停车码缺少有效的联系电话，或者二维码内容已经损坏。请让车主重新生成停车码。
      </p>
      <Button
        asChild
        className="mt-8 h-11 rounded-xl bg-[#1c593e] px-5 hover:bg-[#154b33]"
      >
        <Link to="/simulator">
          <ArrowLeft aria-hidden="true" />
          打开模拟器
        </Link>
      </Button>
    </div>
  )
}

export function ParkingPage() {
  const search = useSearch({ from: '/parking' })
  const contact = decodeParkingContact(search)

  return (
    <div className="min-h-svh bg-[#f1eee3] text-[#172019]">
      <div className="relative overflow-hidden">
        <div className="pointer-events-none absolute -top-64 right-0 size-[40rem] rounded-full bg-[#dce5d5]/65 blur-3xl" />
        <main className="relative mx-auto w-full max-w-[1260px] px-4 py-8 sm:px-7 sm:py-12 lg:py-16">
          {contact ? <ContactCard contact={contact} /> : <InvalidCard />}
        </main>
      </div>
    </div>
  )
}
