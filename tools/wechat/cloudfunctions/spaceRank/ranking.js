'use strict'

const { createHash } = require('crypto')

// Private collection. Compound index: period ASC, score DESC, player ASC.
const COLLECTION = 'space_scores'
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

async function submit(db, player, week, score) {
  // Read both records in the same order on every retry. A delayed previous
  // week's report can never overwrite the new week or a higher lifetime best.
  return db.runTransaction(async transaction => {
    const collection = transaction.collection(COLLECTION)
    const lifetime = collection.doc('all_' + player)
    const current = collection.doc(week + '_' + player)
    const best = (await lifetime.get()).data?.score || 0
    const weekly = (await current.get()).data?.score || 0
    if (score > best) await lifetime.set({ data: { player, period: 'all', score } })
    if (score > weekly) await current.set({ data: { player, period: week, score } })
    return { ok: true, best: Math.max(best, score), weekly: Math.max(weekly, score) }
  })
}

async function list(db, player, period) {
  const collection = db.collection(COLLECTION)
  const { data } = await collection.where({ period }).orderBy('score', 'desc')
    .orderBy('player', 'asc').limit(100).get()
  let rank = 0
  let me
  const rows = data.map((doc, i) => {
    if (!i || doc.score !== data[i - 1].score) rank = i + 1
    const row = entry(doc.player, doc.score, rank)
    if (doc.player === player) me = row
    return row
  })
  if (!me) {
    const mine = (await collection.doc(period + '_' + player).get()).data
    if (!mine) {
      me = entry(player, 0, 0)
    } else {
      // Competition ranking (1, 1, 3) also holds across the top-100 cutoff.
      const higher = await collection.where({ period, score: db.command.gt(mine.score) }).count()
      me = entry(player, mine.score, higher.total + 1)
    }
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
    return submit(db, player, week, event.score)
  }
  if (event?.action === 'list' && ['week', 'all'].includes(event.period)) {
    return list(db, player, event.period === 'week' ? week : 'all')
  }
  return { ok: false, error: 'INVALID_REQUEST' }
}

module.exports = { handle }
