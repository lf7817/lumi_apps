import { describe, expect, test } from 'vitest'
import {
  createCaptureFilename,
  formatRecordingDuration,
  recordingExtensionForMimeType,
  selectRecordingMimeType,
} from '../../src/features/simulator/model/game-capture'

describe('game capture helpers', () => {
  test('selects the first supported recording MIME type', () => {
    expect(
      selectRecordingMimeType(
        (mimeType) => mimeType === 'video/webm;codecs=vp8,opus',
      ),
    ).toBe('video/webm;codecs=vp8,opus')
    expect(
      selectRecordingMimeType(
        (mimeType) => mimeType === 'video/mp4',
      ),
    ).toBe('video/mp4')
    expect(selectRecordingMimeType(() => false)).toBeNull()
  })

  test('sanitizes app ids and builds a local timestamped filename', () => {
    expect(
      createCaptureFilename(
        'lf7817.2048 / 测试',
        'png',
        new Date(2026, 0, 2, 3, 4, 5),
      ),
    ).toBe('lumi-lf7817.2048-20260102-030405.png')
    expect(
      createCaptureFilename('   ', 'webm', new Date(2026, 11, 31, 23, 59, 58)),
    ).toBe('lumi-app-20261231-235958.webm')
  })

  test('formats recording duration and chooses the matching extension', () => {
    expect(formatRecordingDuration(65_999)).toBe('01:05')
    expect(formatRecordingDuration(3_600_000)).toBe('60:00')
    expect(recordingExtensionForMimeType('video/mp4;codecs=avc1')).toBe('mp4')
    expect(recordingExtensionForMimeType('video/webm;codecs=vp9')).toBe('webm')
  })
})
