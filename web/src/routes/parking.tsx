import {
  createFileRoute,
  lazyRouteComponent,
} from '@tanstack/react-router'
import { validateParkingSearch } from '@/features/parking/codec/parking-contact'

const ParkingPage = lazyRouteComponent(
  () => import('@/features/parking/components/parking-page'),
  'ParkingPage',
)

export const Route = createFileRoute('/parking')({
  component: ParkingPage,
  validateSearch: validateParkingSearch,
  head: () => ({
    meta: [
      { title: '停车联系 · Lumi Apps' },
      {
        name: 'description',
        content: '临时停车联系页：扫码后一键拨打车主电话。',
      },
      { name: 'referrer', content: 'no-referrer' },
    ],
  }),
})
