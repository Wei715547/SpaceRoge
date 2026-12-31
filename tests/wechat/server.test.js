'use strict'

const test = require('node:test')
const assert = require('node:assert/strict')
const { handle } = require('../../tools/wechat/cloudfunctions/spaceRank/ranking')

// Only the wx-server-sdk operations used by the handler. Writes are buffered
// until commit, with an optimistic retry when another invocation won the race.
function memoryDb(seed = []) {
  let docs = new Map(seed.map(d => [d._id, d]))
  const stats = { writes: 0, projected: 0, full: 0 }
  const unset = Symbol('unset')
  function collection(store) {
    return {
      doc(key) {
        assert.ok(key.length <= 32)
        return {
          field(fields) { return { get: () => this.get(fields) } },
          async get(fields) {
            const row = store.get(key)
            stats[fields ? 'projected' : 'full']++
            if (!row || !fields) return { data: row || null }
            const data = { _id: key }
            for (const field in fields) if (field in row) data[field] = row[field]
            return { data }
          },
          async set({ data }) {
            stats.writes++
            store.set(key, { ...data, _id: key })
          },
          async update({ data }) {
            assert.ok(store.has(key))
            stats.writes++
            const row = { ...store.get(key), ...data }
            for (const k in data) if (data[k] === unset) delete row[k]
            store.set(key, row)
          }
        }
      },
      where({ period, _id }) {
        const rows = [...store.values()].filter(row => {
          if (_id?.ids) return _id.ids.includes(row._id)
          if (_id && row._id <= _id.gt) return false
          return period.exists ? row.period != null : row.period === period
        })
        const order = []
        let offset = 0, limit = 100
        return {
          orderBy(key, direction) { order.push([key, direction]); return this },
          skip(n) { offset = n; return this },
          limit(n) { limit = n; return this },
          async get() {
            if (order[0]?.[0] === '_id') rows.sort((a,b) => a._id < b._id ? -1 : 1)
            else if (typeof period === 'string') {
              assert.deepEqual(order, [['score', 'desc'], ['player', 'asc']])
              rows.sort((a, b) => b.score - a.score || a.player.localeCompare(b.player))
            }
            return { data: rows.slice(offset, offset + limit) }
          },
          async remove() {
            assert.ok(_id?.ids?.length && _id.ids.length <= 100)
            for (const row of rows) store.delete(row._id)
          }
        }
      }
    }
  }
  return {
    stats,
    entries: () => docs,
    command: { remove: () => unset, in: ids => ({ ids }), exists: exists => ({ exists }), gt: gt => ({ gt }) },
    // A non-transactional collection reference sees later commits.
    collection: () => ({
      doc: key => collection(docs).doc(key),
      where: filter => collection(docs).where(filter)
    }),
    async runTransaction(fn, retries = 3) {
      for (let i = 0; i <= retries; ++i) {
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

function checkSize(db, board, count, cutoff) {
  const doc = db.entries().get(board)
  const entries = Object.keys(doc).filter(k => /^p[0-9a-f]{23}$/.test(k))
  assert.equal(entries.length, count)
  assert.equal(doc.size, count)
  assert.equal(doc.cutoff, cutoff)
}

test('full boards: no write or full read on a miss, earlier ties win, concurrent cutoffs remain valid', async () => {
  const db = memoryDb()
  const request = (id, event, at = monday) => handle(db, 'pilot-' + id, event, at)
  for (let i = 0; i < 999; i++) await request(i, run(i < 997 ? 2500 : 1500))
  await Promise.all([request(999, run(1000)), request(1000, run(500))])
  for (const id of ['leaders_all', 'leaders_week']) checkSize(db, id, 1000, 1000)
  assert.equal((await request(999, week)).me.rank, 1000)
  const before = { ...db.stats }
  for (const score of [500, 1000]) {
    assert.deepEqual(await request(1001, run(score)), { ok: true, best: 0, weekly: 0 })
  }
  await request(0, run(1000))
  assert.equal(db.stats.writes, before.writes)
  assert.equal(db.stats.full, before.full)
  assert.equal(db.stats.projected, before.projected + 6)
  assert.equal((await request(1001, all)).me.rank, 0)
  await request(999, run(3000))
  for (const id of ['leaders_all', 'leaders_week']) checkSize(db, id, 1000, 1500)
  await request(1002, run(1500))
  assert.equal((await request(1002, all)).me.rank, 0)
  await request(1002, run(1600))
  assert.equal((await request(997, all)).me.rank, 1000)
  assert.equal((await request(998, week)).me.rank, 0)
  await Promise.all([request(1003, run(1800)), request(1004, run(1700)), request(998, run(2000))])
  for (const id of ['leaders_all', 'leaders_week']) checkSize(db, id, 1000, 1800)
  assert.equal((await request(1004, all)).me.rank, 0)
  assert.equal((await request(1003, week)).me.rank, 1000)
  assert.equal((await request(998, all)).me.rank, 999)
  assert.equal((await request(999, week)).rows.length, 100)
  const next = monday + 7 * 86400000
  await request(1004, all, next)
  checkSize(db, 'leaders_week', 0, 0)
  assert.deepEqual(await request(1004, run(900), next), { ok: true, best: 0, weekly: 900 })
  assert.equal((await request(1004, week, next)).me.rank, 1)
  await request(1005, run(4000), next - 1)
  assert.equal((await request(1005, week, next)).me.rank, 0)
  assert.equal((await request(1005, all, next)).me.rank, 1)
  checkSize(db, 'leaders_week', 1, 0)
  assert.equal(db.entries().size, 2)
})

function legacy(id, period, score) {
  const player = require('node:crypto').createHash('sha256').update('spaceRank:' + id).digest('hex').slice(0, 23)
  return { _id: period + '_' + player, player, period, score }
}

test('migration retains both maxima, trims real v1 IDs only, and resumes cleanup without reimport', async () => {
  const unrelated = Array.from({ length: 110 }, (_, i) => ({ _id: '000_' + i, period: 'other' }))
  const seed = [...unrelated, legacy('a', '20261221', 8000), legacy('a', 'all', 8000),
    legacy('a', '20261228', 1000), legacy('b', '20261228', 700), legacy('b', 'all', 700)]
  for (let i = 0; i < 1004; i++) seed.push(legacy('old' + i, 'all', 2000 + i * 10))
  const db = memoryDb(seed)
  const request = (id, event) => handle(db, id, event, monday)
  assert.equal((await request('a', week)).me.score, 1000)
  assert.equal(db.entries().get('leaders_all').legacyPending, true)
  await request('b', run(1300))
  assert.equal((await request('b', week)).me.score, 1300)
  assert.equal((await request('a', all)).me.score, 8000)
  assert.equal((await request('b', all)).me.rank, 0)
  checkSize(db, 'leaders_all', 1000, 2050)
  checkSize(db, 'leaders_week', 2, 0)
  assert.equal(db.entries().size, unrelated.length + 2)
  assert.equal(db.entries().get('leaders_all').legacyPending, false)
  for (const row of unrelated) assert.deepEqual(db.entries().get(row._id), row)
})

test('a failed initial snapshot leaves the old collection untouched', async () => {
  const old = legacy('a', 'all', 800)
  const db = memoryDb([old])
  const transact = db.runTransaction
  db.runTransaction = fn => transact(async tx => {
    await fn(tx)
    throw new Error('commit failed')
  })
  await assert.rejects(handle(db, 'a', all, monday), /commit failed/)
  assert.deepEqual([...db.entries().values()], [old])
  db.runTransaction = transact
  assert.equal((await handle(db, 'a', all, monday)).me.score, 800)
})

test('reconcile a higher legacy score arriving during migration before removing its v1 record', async () => {
  const db = memoryDb([legacy('a', 'all', 800), legacy('a', '20261228', 800)])
  const transact = db.runTransaction
  db.runTransaction = async (...args) => {
    const result = await transact(...args)
    db.runTransaction = transact
    const late = legacy('a', 'all', 1200)
    db.entries().set(late._id, late)
    return result
  }
  assert.equal((await handle(db, 'a', all, monday)).me.score, 1200)
  assert.equal((await handle(db, 'a', week, monday)).me.score, 800)
  assert.equal(db.entries().size, 2)
})
