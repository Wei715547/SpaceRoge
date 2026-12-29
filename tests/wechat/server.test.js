'use strict'

const test = require('node:test')
const assert = require('node:assert/strict')
const { handle } = require('../../tools/wechat/cloudfunctions/spaceRank/ranking')

// Only the wx-server-sdk operations used by the handler. Writes are buffered
// until commit, with an optimistic retry when another invocation won the race.
function memoryDb() {
  let docs = new Map()
  function collection(store) {
    return {
      doc(key) {
        assert.ok(key.length <= 32)
        return {
          async get() { return { data: store.get(key) || null } },
          async set({ data }) { store.set(key, data) }
        }
      },
      where({ period, score }) {
        const rows = [...store.values()].filter(row =>
          row.period === period && (!score || row.score > score.gt))
        const order = []
        return {
          orderBy(key, direction) { order.push([key, direction]); return this },
          limit(n) {
            assert.deepEqual(order, [['score', 'desc'], ['player', 'asc']])
            rows.sort((a, b) => b.score - a.score || a.player.localeCompare(b.player))
            return { async get() { return { data: rows.slice(0, n) } } }
          },
          async count() { return { total: rows.length } }
        }
      }
    }
  }
  return {
    command: { gt: gt => ({ gt }) },
    collection: () => collection(docs),
    async runTransaction(fn) {
      for (let i = 0; i < 4; ++i) {
        const original = docs
        const staged = new Map(original)
        const result = await fn({ collection: () => collection(staged) })
        if (original !== docs) continue
        docs = staged
        return result
      }
      throw new Error('too many conflicts')
    }
  }
}

const monday = Date.parse('2026-12-28T00:00:00+08:00')
const all = { action: 'list', period: 'all' }
const week = { action: 'list', period: 'week' }
const run = (score, kills = 5, seconds = 45) => ({ action: 'submit', score, kills, seconds })

test('server identity only, unranked pilot, invalid requests, score bounds', async () => {
  const db = memoryDb()
  const request = event => handle(db, 'first-pilot', event, monday)
  assert.equal((await handle(db, '', { ...run(1000), openid: 'fake' }, monday)).error, 'AUTH')
  assert.equal((await request({ action: 'list', period: '20261228' })).error, 'INVALID_REQUEST')
  for (const bad of [run(-1), run(0), run(102), run('100'), run(NaN), run(10, 1),
    run(300, 0), run(4000, 100, 1), run(20000, 1, 299), run(500, 1, Infinity)]) {
    assert.equal((await request(bad)).error, 'INVALID_SCORE')
  }
  const empty = await request(week)
  assert.equal(empty.me.rank, 0)
  assert.equal(empty.me.score, 0)
  assert.deepEqual(empty.rows, [])
  for (const valid of [run(20, 1, 5), run(600, 1, 5), run(1000, 1, 32), run(20000, 1, 310)]) {
    assert.equal((await request(valid)).ok, true)
  }
})

test('transactions retain maxima across concurrent uploads and Monday in Beijing', async () => {
  const db = memoryDb()
  const request = (event, time = monday) => handle(db, 'pilot-private-id', event, time)
  const spoofed = { ...run(3000), timestamp: monday, openid: 'another', period: 'all' }
  await request(spoofed, monday - 1)
  assert.equal((await request(week)).me.rank, 0)
  assert.equal((await request(all)).me.score, 3000)
  await Promise.all([request(run(1000)), request(run(2400)), request(run(500))])
  assert.deepEqual(await request(run(1000)), { ok: true, best: 3000, weekly: 2400 })
  assert.equal((await request(week)).me.score, 2400)
  assert.equal((await request(all)).me.score, 3000)
  assert.equal((await handle(db, 'another', all, monday)).me.rank, 0)
  assert.equal((await request(week, Date.parse('2027-01-01T00:00:00+08:00'))).me.score, 2400)
})

test('stable order, ties across 100, exact personal rank, restricted public fields', async () => {
  const db = memoryDb()
  const request = (id, event) => handle(db, 'private-' + id, event, monday)
  for (let i = 0; i < 102; ++i) {
    await request(i, run(i < 99 ? 2000 : i < 101 ? 1000 : 500))
  }
  const board = await request(101, all)
  assert.equal(board.rows.length, 100)
  assert.equal(board.rows[98].rank, 1)
  assert.equal(board.rows[99].rank, 100)
  assert.equal(board.me.rank, 102)
  for (const id of [99, 100]) assert.equal((await request(id, week)).me.rank, 100)
  assert.deepEqual(board, await request(101, week))
  assert.ok(!JSON.stringify(board).includes('private-'))
  for (const row of [...board.rows, board.me]) {
    assert.deepEqual(Object.keys(row).sort(), ['avatar', 'name', 'rank', 'score'])
    assert.ok(row.avatar >= 0 && row.avatar < 6)
  }
})
