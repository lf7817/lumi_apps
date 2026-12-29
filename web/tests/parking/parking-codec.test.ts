import { describe, expect, test } from 'vitest'
import {
  decodeParkingContact,
  formatPhone,
  formatPlate,
  normalizePhone,
  validateParkingSearch,
} from '../../src/features/parking/codec/parking-contact'

describe('parking contact codec', () => {
  test('decodes the compact QR payload with label and plate', () => {
    expect(
      decodeParkingContact({
        d: 'BhOAAAAAH___CeW8oOWFiOeUnwgGQTEyMzQ1',
      }),
    ).toEqual({
      phone: '13800000001',
      label: '张先生',
      plate: '沪A12345',
    })
  })

  test('decodes a compact payload without optional metadata', () => {
    expect(decodeParkingContact({ d: 'ABOAAAAAH___' })).toEqual({
      phone: '13800000001',
      label: '',
      plate: '',
    })
  })

  test('keeps compatibility with legacy parameters', () => {
    expect(
      decodeParkingContact({
        v: '1',
        p: '+86 138-0000-0001',
        n: '5byg5YWI55Sf',
      }),
    ).toEqual({
      phone: '+8613800000001',
      label: '张先生',
      plate: '',
    })
  })

  test('rejects unsupported legacy versions and malformed labels', () => {
    expect(
      decodeParkingContact({ v: '2', p: '13800000001' }),
    ).toBeNull()
    const tooLong = Buffer.from('九个中文字符用来测试', 'utf8').toString(
      'base64url',
    )
    expect(
      decodeParkingContact({ v: '1', p: '13800000001', n: tooLong }),
    ).toBeNull()
  })

  test('normalizes and formats contact details', () => {
    expect(normalizePhone('+86 138-0000-0001')).toBe('+8613800000001')
    expect(formatPhone('13800000001')).toBe('138 0000 0001')
    expect(formatPhone('+8613800000001')).toBe('+861 380000 0001')
    expect(formatPlate('沪A12345')).toBe('沪A·12345')
  })

  test('validates the route search fields', () => {
    expect(
      validateParkingSearch({
        d: 'payload',
        p: 12,
        n: null,
        extra: 'ignored',
      }),
    ).toEqual({
      d: 'payload',
      p: undefined,
      n: undefined,
      v: undefined,
    })
  })
})
