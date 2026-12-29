import { useSyncExternalStore } from 'react'
import type { SimulatorController } from './simulator-controller'

export function useSimulatorState(controller: SimulatorController) {
  return useSyncExternalStore(
    controller.subscribe,
    controller.getSnapshot,
    controller.getSnapshot,
  )
}

export function useSimulatorTelemetry(controller: SimulatorController) {
  return useSyncExternalStore(
    controller.subscribeTelemetry,
    controller.getTelemetry,
    controller.getTelemetry,
  )
}
