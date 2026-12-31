import { useEffect, useRef, useState } from 'react'
import { SimulatorController } from '../model/simulator-controller'
import { useSimulatorState } from '../model/use-simulator'
import { SimulatorInputDialog } from './simulator-input-dialog'
import {
  SimulatorMobileDock,
  SimulatorMobileHeader,
} from './simulator-mobile-chrome'
import { SimulatorSidebar } from './simulator-sidebar'
import { SimulatorStage } from './simulator-stage'
import './simulator.css'

export function SimulatorPage() {
  const [controller] = useState(() => new SimulatorController())
  const state = useSimulatorState(controller)
  const deviceWrapRef = useRef<HTMLDivElement>(null)
  const deviceScreenRef = useRef<HTMLDivElement>(null)
  const displayCanvasRef = useRef<HTMLCanvasElement>(null)
  const refreshCanvasRef = useRef<HTMLCanvasElement>(null)

  useEffect(() => {
    const displayCanvas = displayCanvasRef.current
    const refreshCanvas = refreshCanvasRef.current
    const deviceWrap = deviceWrapRef.current
    const deviceScreen = deviceScreenRef.current
    if (!displayCanvas || !refreshCanvas || !deviceWrap || !deviceScreen) {
      return
    }
    controller.attachViewport({
      displayCanvas,
      refreshCanvas,
      deviceWrap,
      deviceScreen,
    })
    void controller.start()
    return () => controller.dispose()
  }, [controller])

  return (
    <div className="lumi-simulator">
      <div className="app-shell">
        <SimulatorSidebar controller={controller} state={state} />
        <div className="simulator-workspace">
          <SimulatorMobileHeader controller={controller} state={state} />
          <SimulatorStage
            controller={controller}
            state={state}
            deviceWrapRef={deviceWrapRef}
            deviceScreenRef={deviceScreenRef}
            displayCanvasRef={displayCanvasRef}
            refreshCanvasRef={refreshCanvasRef}
          />
          <SimulatorMobileDock controller={controller} state={state} />
        </div>
      </div>
      {state.activeInput && (
        <SimulatorInputDialog
          controller={controller}
          prompt={state.activeInput}
        />
      )}
    </div>
  )
}
