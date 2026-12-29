'use strict'

const cloud = require('wx-server-sdk')
const { handle } = require('./ranking')

cloud.init({ env: cloud.DYNAMIC_CURRENT_ENV })
// A new pilot legitimately has no document for the selected period.
const db = cloud.database({ throwOnNotFound: false })

exports.main = async event => {
  try {
    return await handle(db, cloud.getWXContext().OPENID, event, Date.now())
  } catch (error) {
    console.error('spaceRank database failure', error.errCode || error.code || 'unknown')
    return { ok: false, error: 'UNAVAILABLE' }
  }
}
