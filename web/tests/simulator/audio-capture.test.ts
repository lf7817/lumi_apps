// @vitest-environment jsdom

import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest'
import { AudioController } from '../../src/features/simulator/runtime/audio'

class FakeAudioNode {
  connections: unknown[] = []

  connect(destination: unknown): unknown {
    this.connections.push(destination)
    return destination
  }

  disconnect(destination?: unknown): void {
    if (destination === undefined) {
      this.connections = []
      return
    }
    this.connections = this.connections.filter((node) => node !== destination)
  }
}

class FakeAudioParam {
  setValueAtTime = vi.fn()
  exponentialRampToValueAtTime = vi.fn()
}

class FakeGainNode extends FakeAudioNode {
  gain = new FakeAudioParam()
}

class FakeOscillatorNode extends FakeAudioNode {
  type = 'sine'
  frequency = new FakeAudioParam()
  start = vi.fn()
  stop = vi.fn()
  onended: (() => void) | null = null
}

class FakeMediaDestinationNode extends FakeAudioNode {
  track = { stop: vi.fn() }
  stream = {
    getAudioTracks: () => [this.track],
  }
}

class FakeAudioContext {
  static instances: FakeAudioContext[] = []

  destination = new FakeAudioNode()
  currentTime = 0
  state: AudioContextState = 'suspended'
  gains: FakeGainNode[] = []
  oscillators: FakeOscillatorNode[] = []
  mediaDestinations: FakeMediaDestinationNode[] = []
  resume = vi.fn(async () => {
    this.state = 'running'
  })
  close = vi.fn(async () => {
    this.state = 'closed'
  })

  constructor() {
    FakeAudioContext.instances.push(this)
  }

  createGain(): GainNode {
    const node = new FakeGainNode()
    this.gains.push(node)
    return node as unknown as GainNode
  }

  createOscillator(): OscillatorNode {
    const node = new FakeOscillatorNode()
    this.oscillators.push(node)
    return node as unknown as OscillatorNode
  }

  createMediaStreamDestination(): MediaStreamAudioDestinationNode {
    const node = new FakeMediaDestinationNode()
    this.mediaDestinations.push(node)
    return node as unknown as MediaStreamAudioDestinationNode
  }
}

const originalAudioContext = window.AudioContext

beforeEach(() => {
  FakeAudioContext.instances = []
  Object.defineProperty(window, 'AudioContext', {
    configurable: true,
    writable: true,
    value: FakeAudioContext,
  })
})

afterEach(() => {
  Object.defineProperty(window, 'AudioContext', {
    configurable: true,
    writable: true,
    value: originalAudioContext,
  })
})

describe('audio recording capture', () => {
  test('routes game tones to both the speaker and capture stream', () => {
    const audio = new AudioController()

    const captured = audio.startCapture()
    const context = FakeAudioContext.instances[0]!
    const master = context.gains[0]!
    const destination = context.mediaDestinations[0]!

    expect(captured).toBe(destination.stream)
    expect(master.connections).toContain(context.destination)
    expect(master.connections).toContain(destination)
    expect(context.resume).toHaveBeenCalledOnce()

    audio.handle({ action: 'beep', freq: 880, duration: 80 })
    const tone = context.oscillators[0]!
    const toneGain = context.gains[1]!
    expect(tone.connections).toContain(toneGain)
    expect(toneGain.connections).toContain(master)

    audio.stopCapture()
    expect(master.connections).not.toContain(destination)
    expect(destination.track.stop).toHaveBeenCalledOnce()

    audio.dispose()
    expect(context.close).toHaveBeenCalledOnce()
  })

  test('keeps a silent capture track when simulated sound is disabled', () => {
    const audio = new AudioController()
    audio.setEnabled(false)

    const captured = audio.startCapture()
    const context = FakeAudioContext.instances[0]!
    const master = context.gains[0]!
    const destination = context.mediaDestinations[0]!

    expect(captured).toBe(destination.stream)
    expect(master.connections).toContain(context.destination)
    expect(master.connections).toContain(destination)

    audio.handle({ action: 'beep', freq: 880, duration: 80 })
    expect(context.oscillators).toHaveLength(0)
    audio.stopCapture()
  })
})
