import type { LuaItem } from "./protocol";

type AudioContextConstructor = typeof AudioContext;

export class AudioController {
  private enabled = true;
  private context: AudioContext | null = null;
  private output: GainNode | null = null;
  private captureDestination: MediaStreamAudioDestinationNode | null = null;
  private readonly activeNodes = new Set<OscillatorNode>();

  setEnabled(enabled: boolean): void {
    this.enabled = enabled;
    if (!enabled) {
      this.stop();
    }
  }

  resume(): void {
    const context = this.ensureContext();
    if (context) {
      this.resumeContext(context);
    }
  }

  startCapture(): MediaStream | null {
    const context = this.ensureContext(true);
    if (
      !context ||
      !this.output ||
      typeof context.createMediaStreamDestination !== "function"
    ) {
      return null;
    }
    this.stopCapture();
    try {
      const destination = context.createMediaStreamDestination();
      this.captureDestination = destination;
      this.output.connect(destination);
      this.resumeContext(context);
      return destination.stream;
    } catch {
      this.stopCapture();
      return null;
    }
  }

  stopCapture(): void {
    const destination = this.captureDestination;
    if (!destination) {
      return;
    }
    if (this.output) {
      try {
        this.output.disconnect(destination);
      } catch {
        // The capture destination may already be disconnected.
      }
    }
    for (const track of destination.stream.getAudioTracks()) {
      track.stop();
    }
    this.captureDestination = null;
  }

  handle(item: LuaItem): void {
    if (!this.enabled) {
      return;
    }
    const action = String(item.action || "");
    if (action === "stop") {
      this.stop();
    } else if (action === "tick") {
      this.scheduleTone(3600, 0, 0.08);
    } else if (action === "chime") {
      this.scheduleTone(880, 0, 0.13);
      this.scheduleTone(1320, 0.13, 0.18);
    } else if (action === "beep") {
      const frequency = Math.max(
        200,
        Math.min(8000, Number(item.freq) || 2000),
      );
      const duration = Math.max(
        10,
        Math.min(1500, Number(item.duration) || 100),
      );
      this.scheduleTone(frequency, 0, duration / 1000);
    }
  }

  stop(): void {
    for (const oscillator of this.activeNodes) {
      try {
        oscillator.stop();
      } catch {
        // The oscillator may already have ended.
      }
    }
    this.activeNodes.clear();
  }

  dispose(): void {
    this.stop();
    this.stopCapture();
    if (this.context) {
      void this.context.close().catch(() => {});
      this.context = null;
    }
    this.output = null;
  }

  private ensureContext(allowDisabled = false): AudioContext | null {
    if (!this.enabled && !allowDisabled) {
      return null;
    }
    const audioWindow = window as typeof window & {
      webkitAudioContext?: AudioContextConstructor;
    };
    const AudioCtor =
      window.AudioContext ?? audioWindow.webkitAudioContext;
    if (!AudioCtor) {
      return null;
    }
    if (!this.context) {
      this.context = new AudioCtor();
    }
    if (!this.output) {
      this.output = this.context.createGain();
      this.output.connect(this.context.destination);
    }
    return this.context;
  }

  private resumeContext(context: AudioContext): void {
    if (context.state === "suspended") {
      void context.resume().catch(() => {});
    }
  }

  private scheduleTone(
    frequency: number,
    delaySeconds: number,
    durationSeconds: number,
  ): void {
    const context = this.ensureContext();
    const output = this.output;
    if (!context || !output) {
      return;
    }
    const oscillator = context.createOscillator();
    const gain = context.createGain();
    const start = context.currentTime + delaySeconds;
    const end = start + durationSeconds;
    oscillator.type = "sine";
    oscillator.frequency.setValueAtTime(frequency, start);
    gain.gain.setValueAtTime(0.0001, start);
    gain.gain.exponentialRampToValueAtTime(0.075, start + 0.012);
    gain.gain.setValueAtTime(0.075, Math.max(start + 0.013, end - 0.02));
    gain.gain.exponentialRampToValueAtTime(0.0001, end);
    oscillator.connect(gain);
    gain.connect(output);
    oscillator.start(start);
    oscillator.stop(end + 0.02);
    this.activeNodes.add(oscillator);
    oscillator.onended = () => {
      this.activeNodes.delete(oscillator);
    };
  }
}
