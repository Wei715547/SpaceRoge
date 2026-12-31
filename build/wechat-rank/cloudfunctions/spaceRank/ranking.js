'use strict'

const { createHash } = require('crypto')

// Private collection. The old compound index is used only during migration.
const COLLECTION = 'space_scores'
const ALL = 'leaders_all'
const WEEK = 'leaders_week'
const KEEP = 1000
const DISPLAY = 100
const PLAYER = /^[0-9a-f]{23}$/
const DAY = 86400000
const CALLSIGNS = ['星辰', '流星', '银河', '星火', '航行者', '领航员']

function weekKey(now) {
  const day = Math.floor((now + 8 * 3600000) / DAY)
  // Day zero of the Unix epoch was a Thursday. Use Monday's local date.
  const monday = day - (day + 3) % 7
  return new Date(monday * DAY).toISOString().slice(0, 10).replace(/-/g, '')
}

function plausible({ score, seconds, kills }) {
  if (!Number.isSafeInteger(score) || score <= 0 || score % 10 !== 0 ||
      !Number.isSafeInteger(kills) || kills < 1 ||
      !Number.isFinite(seconds) || seconds <= 0 || seconds > 86400) return false

  // simulation.gd: up to two rocks + five fragments each per ~0.5 s.
  // A shard awards 20, a rock with a points pickup 600, an elite 1000.
  // At most one 20,000-point boss per 300 s. These bounds only catch
  // obviously impossible reports, they do not verify the entire run.
  const bosses = Math.min(kills, Math.floor(seconds / 300))
  const ordinaryMax = seconds < 30 ? 600 : 1000
  return kills <= 24 * (seconds + 1) &&
    score >= kills * 20 && score <= (kills - bosses) * ordinaryMax + bosses * 20000
}

function entry(player, score, rank) {
  const avatar = parseInt(player.slice(0, 4), 16) % CALLSIGNS.length
  const suffix = parseInt(player.slice(4, 11), 16).toString(36).toUpperCase().padStart(6, '0')
  return { rank, score, name: CALLSIGNS[avatar] + suffix, avatar }
}

// Both boards have fixed document IDs. Player fields are keyed by server-side
// hashes so most submissions can project and update just one field per board.
// Admission order survives score improvements and breaks ties at the cutoff.
function empty(season) {
  return { season, size: 0, serial: 0, cutoff: 0 }
}

function ordered(board) {
  const rows = []
  for (const key of Object.keys(board)) {
    if (key.startsWith('p') && PLAYER.test(key.slice(1))) {
      rows.push({ player: key.slice(1), ...board[key] })
    }
  }
  if (rows.length !== board.size || rows.length > KEEP) throw new Error('Invalid board size')
  return rows.sort((a, b) => b.score - a.score || a.order - b.order)
}

function legacyScore({ _id, period, player, score }) {
  return typeof period === 'string' && (period === 'all' || /^\d{8}$/.test(period)) &&
    typeof player === 'string' && PLAYER.test(player) && _id === period + '_' + player &&
    Number.isSafeInteger(score) && score > 0
}

async function importBoard(collection, period) {
  const board = empty(period)
  // The original records have no admission time. Preserve the previous
  // score/player ordering for these ties.
  while (board.size < KEEP) {
    const { data } = await collection.where({ period }).orderBy('score', 'desc')
      .orderBy('player', 'asc').skip(board.size).limit(Math.min(100, KEEP - board.size)).get()
    if (!data.length) break
    for (const row of data) {
      const { player, score } = row
      if (!legacyScore(row) || board['p' + player]) {
        throw new Error('Invalid legacy score')
      }
      board['p' + player] = { score, order: ++board.serial }
      if (++board.size === KEEP) board.cutoff = score
    }
    if (data.length < 100) break
  }
  return board
}

// Only remove verified v1 score IDs, after BOTH snapshots have committed.
// Never use a paginated query.remove(): the SDK does not honor its limit.
async function cleanupLegacy(db, week, cursor = '') {
  const collection = db.collection(COLLECTION)
  const { data: all } = await collection.doc(ALL).get()
  const { data: current } = await collection.doc(WEEK).get()
  // Verify the committed snapshots before touching any of the old records.
  if (all.season !== 'all' || current.season < week) throw new Error('Missing snapshots')
  ordered(all)
  ordered(current)
  for (let batch = 0; batch < 5; batch++) {
    const { data } = await collection.where({ period: db.command.exists(true), _id: db.command.gt(cursor) })
      .orderBy('_id', 'asc').limit(100).get()
    const ids = []
    for (const row of data) {
      if (!legacyScore(row) || (row.period !== 'all' && row.period > week)) continue
      const board = row.period === 'all' ? all : current
      const key = 'p' + row.player
      // A v1 invocation may have finished during the import. Reconcile a
      // qualifying late score with v2 rather than discarding an improvement.
      if (board.season === row.period && row.score > (board[key]?.score || board.cutoff)) {
        await db.runTransaction(async tx => {
          const doc = tx.collection(COLLECTION).doc(board._id)
          const { change } = await plan(doc, db.command, row.period, key, row.score)
          if (change) await doc.update({ data: change })
        })
      }
      ids.push(row._id)
    }
    if (ids.length) await collection.where({ _id: db.command.in(ids) }).remove()
    if (data.length < 100) {
      await collection.doc(ALL).update({ data: { legacyPending: false, cursor: '' } })
      return true
    }
    cursor = data[data.length - 1]._id
  }
  await collection.doc(ALL).update({ data: { cursor } })
  return false
}

const ready = new WeakMap()
async function prepare(db, week) {
  if (ready.get(db) >= week) return
  const collection = db.collection(COLLECTION)
  const { data: header } = await collection.doc(ALL).field({ season: true, legacyPending: true, cursor: true }).get()
  if (!header) {
    const all = await importBoard(collection, 'all')
    const current = await importBoard(collection, week)
    await db.runTransaction(async tx => {
      const scores = tx.collection(COLLECTION)
      if ((await scores.doc(ALL).get()).data) return
      await scores.doc(ALL).set({ data: { ...all, legacyPending: true } })
      await scores.doc(WEEK).set({ data: current })
    })
  }
  // Roll over even on a read. A late invocation can never reset a newer week.
  await db.runTransaction(async tx => {
    const doc = tx.collection(COLLECTION).doc(WEEK)
    const { data } = await doc.field({ season: true }).get()
    if (!data || data.season < week) await doc.set({ data: empty(week) })
  })
  if (!header || header.legacyPending) {
    if (!await cleanupLegacy(db, week, header?.cursor)) return
  }
  ready.set(db, week)
}

async function plan(doc, command, season, key, score) {
  const { data: board } = await doc.field({
    season: true, size: true, serial: true, cutoff: true, [key]: true
  }).get()
  if (board.season !== season) return { best: 0 } // Previous week, already closed.
  const previous = board[key]
  const best = previous?.score || 0
  if (score <= best || (!previous && score <= board.cutoff)) return { best }

  const change = { [key]: { score, order: previous?.order || board.serial + 1 } }
  if (!previous) {
    change.serial = board.serial + 1
    change.size = Math.min(KEEP, board.size + 1)
  }
  // Only crossing/moving the cutoff needs the whole bounded board. Preserve
  // the first entrants on ties, even when the last distinct score is tied.
  if (change.size === KEEP || (previous && best === board.cutoff)) {
    const rows = ordered((await doc.get()).data)
    if (!previous && board.size === KEEP) {
      const evicted = rows.pop()
      change['p' + evicted.player] = command.remove()
    }
    if (previous) rows.splice(rows.findIndex(row => 'p' + row.player === key), 1)
    change.cutoff = Math.min(score, rows[rows.length - 1].score)
  }
  return { best: score, change }
}

async function submit(db, player, week, score) {
  return db.runTransaction(async tx => {
    const scores = tx.collection(COLLECTION)
    const lifetime = scores.doc(ALL)
    const current = scores.doc(WEEK)
    const all = await plan(lifetime, db.command, 'all', 'p' + player, score)
    const weekly = await plan(current, db.command, week, 'p' + player, score)
    if (all.change) await lifetime.update({ data: all.change })
    if (weekly.change) await current.update({ data: weekly.change })
    return { ok: true, best: all.best, weekly: weekly.best }
  }, 5)
}

async function list(db, player, period) {
  const doc = db.collection(COLLECTION).doc(period === 'all' ? ALL : WEEK)
  const { data } = await doc.get()
  const players = ordered(data)
  let rank = 0
  let me = entry(player, 0, 0)
  const rows = []
  for (const [i, row] of players.entries()) {
    if (!i || row.score !== players[i - 1].score) rank = i + 1
    if (i < DISPLAY) rows.push(entry(row.player, row.score, rank))
    if (row.player === player) me = entry(player, row.score, rank)
  }
  return { ok: true, rows, me }
}

async function handle(db, openid, event, now) {
  if (typeof openid !== 'string' || !openid) return { ok: false, error: 'AUTH' }
  const player = createHash('sha256').update('spaceRank:' + openid).digest('hex').slice(0, 23)
  const week = weekKey(now)
  // Never use identity, timestamps, period keys or profile fields from clients.
  if (event?.action === 'submit') {
    if (!plausible(event)) return { ok: false, error: 'INVALID_SCORE' }
    await prepare(db, week)
    return submit(db, player, week, event.score)
  }
  if (event?.action === 'list' && ['week', 'all'].includes(event.period)) {
    await prepare(db, week)
    return list(db, player, event.period === 'week' ? week : 'all')
  }
  return { ok: false, error: 'INVALID_REQUEST' }
}

module.exports = { handle }
