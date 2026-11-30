import assert from 'node:assert/strict'
import test from 'node:test'
import { formatDisplayLabel } from '../src/lib/format-display-label.ts'

test('formats status and event values for display without changing source values', () => {
  assert.equal(formatDisplayLabel('IN_PROGRESS'), 'In progress')
  assert.equal(formatDisplayLabel('pending_scan'), 'Pending scan')
  assert.equal(formatDisplayLabel('tender_published'), 'Tender published')
  assert.equal(formatDisplayLabel('verified'), 'Verified')
})

test('handles absent and whitespace-only display labels', () => {
  assert.equal(formatDisplayLabel(null), 'Not specified')
  assert.equal(formatDisplayLabel(undefined), 'Not specified')
  assert.equal(formatDisplayLabel('  '), 'Not specified')
})
