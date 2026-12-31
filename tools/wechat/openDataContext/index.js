// This file runs only in WeChat's open data context. Friend identities, scores
// and images stay here. The main game controls the screenCanvas placement.
const KEY = "space_best";
const LIMIT = 100;
const PAGE_SIZE = 8;
const MINT = "#5bffe1";
const SOFT = "#a8bfeb";
const MEDALS = ["#ffda49", "#d5ecff", "#ffac77"];
let ctx, board;
const images = new Map();
// These survive page changes and hide/show, independent of the canvas.
let candidate = 0;
let confirmed = 0;
let saving = null;

function record(user) {
  if (!user || !Array.isArray(user.KVDataList)) return null;
  const pair = user.KVDataList.find(item => item && item.key === KEY);
  if (!pair) return null;
  try {
    const { wxgame, token } = JSON.parse(pair.value);
    if (!Number.isSafeInteger(wxgame.score) || wxgame.score <= 0) return null;
    return {
      score: wxgame.score, token, id: user.openid || "",
      name: user.nickname || "飞行员", avatar: user.avatarUrl || "",
    };
  } catch (_) {
    return null;
  }
}

function rank(friends, mine) {
  const players = friends.map(record).filter(Boolean);
  // Match the opaque marker from the player's own KV. Never assume a unique
  // nickname, avatar, score or position in the list returned by WeChat.
  let self = null;
  if (mine) {
    self = mine.token && players.find(p => p.token === mine.token);
    if (self) {
      // The friend's view of a just-published score may lag the personal KV.
      self.score = Math.max(self.score, mine.score);
    } else {
      self = { ...mine, name: "我" };
      players.push(self);
    }
  }
  players.sort((a, b) => b.score - a.score || a.id.localeCompare(b.id));
  players.forEach((p, i) => {
    p.rank = i && p.score === players[i - 1].score ? players[i - 1].rank : i + 1;
  });
  // Rank before truncating so the footer works even outside the top 100.
  return { rows: players.slice(0, LIMIT), self };
}

function label(value, x, y, size, color, align = "center", width = 580) {
  ctx.fillStyle = color;
  ctx.textAlign = align;
  ctx.textBaseline = "middle";
  ctx.font = "bold " + size + "px sans-serif";
  let text = String(value).replace(/[\r\n\t\u202a-\u202e\u2066-\u2069]/g, "");
  if (ctx.measureText(text).width > width) {
    const chars = Array.from(text);
    while (chars.length && ctx.measureText(chars.join("") + "…").width > width) chars.pop();
    text = chars.join("") + "…";
  }
  ctx.fillText(text, x, y);
}

function strip(y, height, color) {
  const top = y - height / 2, bottom = y + height / 2;
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.moveTo(18, top);
  ctx.arcTo(592, top, 592, bottom, 18);
  ctx.arcTo(592, bottom, 0, bottom, 18);
  ctx.arcTo(0, bottom, 0, top, 18);
  ctx.arcTo(0, top, 592, top, 18);
  ctx.closePath();
  ctx.fill();
}

function medal(n, y) {
  const tint = MEDALS[n - 1];
  ctx.strokeStyle = ctx.fillStyle = tint;
  ctx.lineWidth = 4;
  for (const x of [28, 60]) {
    ctx.beginPath();
    ctx.arc(x, y - 8, 8, 0, Math.PI * 2);
    ctx.stroke();
  }
  ctx.beginPath();
  ctx.moveTo(26, y - 22);
  ctx.lineTo(62, y - 22);
  ctx.lineTo(59, y - 3);
  ctx.quadraticCurveTo(44, y + 19, 29, y - 3);
  ctx.fill();
  ctx.fillRect(41, y + 6, 6, 11);
  ctx.fillRect(31, y + 16, 26, 5);
  label(n, 44, y - 8, 22, "#101437");
}

function avatar(url, y, color) {
  if (url && !images.has(url)) {
    const image = wx.createImage();
    const entry = { image, ready: false };
    images.set(url, entry);
    image.onload = () => {
      if (images.get(url) !== entry) return;
      entry.ready = true;
      draw();
    };
    try { image.src = url; } catch (_) { /* Keep the star if WeChat blocks the image. */ }
  }
  const cached = images.get(url);
  ctx.save();
  ctx.fillStyle = "#344985";
  ctx.strokeStyle = color;
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.arc(109, y, 27, 0, Math.PI * 2);
  ctx.fill();
  ctx.stroke();
  ctx.clip();
  if (cached && cached.ready) ctx.drawImage(cached.image, 82, y - 27, 54, 54);
  else label("★", 109, y, 27, color);
  ctx.restore();
}

function row(player, y, footer) {
  const { rank, name, avatar: url, score } = player;
  const tint = footer ? MINT : "#fffcf2";
  if (rank && rank <= 3) medal(rank, y);
  else label(rank || "未上榜", 44, y, rank && rank < 1000 ? 26 : 20, rank ? tint : SOFT, "center", 80);
  avatar(url, y, footer ? MINT : MEDALS[rank - 1] || SOFT);
  if (footer) label("我的排名", 155, y - 16, 20, MINT, "left");
  label(name, 155, footer ? y + 15 : y, footer ? 22 : 25, "#fffcf2", "left", 216);
  label(score || 0, 564, y, String(score).length > 8 ? 23 : 30,
    footer ? MINT : MEDALS[0], "right", 184);
}

function draw() {
  ctx.fillStyle = "#182451";
  ctx.fillRect(0, 0, 592, 800);
  if (board.message) {
    label(board.message, 296, 362, 28, "#d5ecff");
    if (board.detail) label(board.detail, 296, 412, 23, SOFT);
    return;
  }
  const pages = Math.max(1, Math.ceil(board.rows.length / PAGE_SIZE));
  board.page = Math.max(0, Math.min(board.page, pages - 1));
  const start = board.page * PAGE_SIZE;
  const rows = board.rows.slice(start, start + PAGE_SIZE);
  const self = board.self || { name: "我", rank: 0 };
  for (const url of images.keys()) {
    if (url !== self.avatar && !rows.some(p => p.avatar === url)) images.delete(url);
  }
  rows.forEach((p, i) => {
    const y = 42 + i * 84;
    if (i % 2 === 0) strip(y, 78, "#213363");
    row(p, y, false);
  });
  if (!rows.length) {
    label("暂无好友成绩", 296, 320, 30, "#d5ecff");
    label("完成一局，留下你的最高分", 296, 372, 23, SOFT);
  }
  if (rows.length) label("第 " + (board.page + 1) + " / " + pages + " 页", 296, 690, 22, SOFT);
  strip(753, 86, "#134960");
  ctx.lineWidth = 2;
  ctx.strokeStyle = MINT;
  ctx.stroke();
  row(self, 753, true);
}

function request(method, data = { keyList: [KEY] }) {
  return new Promise((resolve, reject) => {
    wx[method]({ ...data, success: resolve, fail: reject });
  });
}

async function saveBest() {
  while (candidate > confirmed) {
    // The global top list can forget a player. Even on a fresh install,
    // compare against their own WeChat record before each possible write.
    const mine = await request("getUserCloudStorage");
    const previous = record(mine);
    if (!mine || !Array.isArray(mine.KVDataList) ||
        (!previous && mine.KVDataList.some(item => item && item.key === KEY))) {
      throw new Error("Cannot verify existing friend score");
    }
    if (previous) confirmed = Math.max(confirmed, previous.score);
    if (candidate <= confirmed) return;
    // Keep the marker stable when the two read APIs see different revisions.
    const token = (previous && previous.token) ||
      Date.now().toString(36) + Math.random().toString(36).slice(2);
    const score = candidate;
    const value = JSON.stringify({
      wxgame: { score, update_time: Math.floor(Date.now() / 1000) }, token,
    });
    await request("setUserCloudStorage", { KVDataList: [{ key: KEY, value }] });
    confirmed = score;
  }
}

function publish(score) {
  if (!Number.isSafeInteger(score) || score <= 0) return;
  candidate = Math.max(candidate, score);
  if (saving || candidate <= confirmed) return;
  // Never start another write until WeChat resolves this one. On failure,
  // retain the maximum for the next settlement or history request.
  saving = saveBest().catch(() => {
    console.warn("[spaceRank] friend score sync deferred");
  }).then(() => { saving = null; });
}

function clear() {
  if (board) clearTimeout(board.timer);
  board = null;
  images.clear();
  if (ctx) ctx.clearRect(0, 0, 592, 800);
}

function show(page) {
  clear();
  ctx = wx.getSharedCanvas().getContext("2d");
  const state = board = { page, message: "正在加载好友榜…" };
  draw();
  const fail = err => {
    if (state !== board) return;
    clearTimeout(state.timer);
    const denied = /auth|deny|denied|permission|scope/i.test(err && err.errMsg);
    state.message = denied ? "未获得好友互动授权" : "好友榜加载失败";
    state.detail = denied ? "请在小游戏设置中允许好友互动" : "请检查网络后重试";
    draw();
  };
  state.timer = setTimeout(fail, 12000);
  async function fetchBoard() {
    if (saving) await saving;
    if (state !== board) return;
    const [result, mine] = await Promise.all([
      request("getFriendCloudStorage"), request("getUserCloudStorage"),
    ]);
    if (state !== board) return;
    clearTimeout(state.timer);
    Object.assign(state, rank(result.data, record(mine)), { message: "" });
    draw();
  }
  fetchBoard().catch(fail);
}

wx.onMessage(({ type, page, score }) => {
  if (type === "best") return publish(score);
  if (type === "hide") return clear();
  if (type === "show") return show(Number.isInteger(page) ? page : 0);
  if (!board) return;
  if (type === "refresh") return show(board.page);
  if (!board.message) {
    if (type === "prev") board.page--;
    if (type === "next") board.page++;
    if (type === "page" && Number.isInteger(page)) board.page = page;
  }
  draw();
});
