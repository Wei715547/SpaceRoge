const test = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const { setImmediate: tick } = require("node:timers/promises");
const script = fs.readFileSync(require.resolve("../../tools/wechat/openDataContext"), "utf8");

function player(id, score) {
  const value = JSON.stringify({ wxgame: { score }, token: "key" + id });
  return { openid: String(id), nickname: "星辰" + id, KVDataList: [{ key: "space_best", value }] };
}

// Each instance represents a fresh app process. No friend-list, canvas or
// main-domain storage APIs exist in this mock during background score sync.
function sync() {
  const reads = [], writes = [];
  let onMessage;
  const wx = {
    onMessage(fn) { onMessage = fn; },
    getUserCloudStorage(opts) { reads.push(opts); },
    setUserCloudStorage(opts) { writes.push(opts); },
  };
  vm.runInNewContext(script, { wx });
  return {
    reads, writes,
    best(score) { onMessage({ type: "best", score }); },
    hide() { onMessage({ type: "hide" }); },
  };
}

test("new device or restart protects an evicted player's higher friend score", async () => {
  const first = sync();
  first.best(1200);
  assert.equal(first.reads[0].keyList.join(), "space_best");
  first.reads[0].success({ KVDataList: [] });
  await tick();
  const mine = { KVDataList: first.writes[0].KVDataList };
  const [entry] = mine.KVDataList;
  assert.equal(entry.key, "space_best");
  const { token, wxgame } = JSON.parse(entry.value);
  assert.equal(wxgame.score, 1200);
  assert.ok(token && Number.isInteger(wxgame.update_time));
  first.writes[0].success({});
  await tick();
  const next = sync();
  next.best(300);
  next.reads[0].success(mine);
  await tick();
  next.best(800);
  next.best(1200);
  assert.equal(next.reads.length, 1);
  assert.equal(next.writes.length, 0);
  next.best(1300);
  next.reads[1].success(mine);
  await tick();
  const updated = JSON.parse(next.writes[0].KVDataList[0].value);
  assert.equal(updated.token, token);
  assert.equal(updated.wxgame.score, 1300);
  next.writes[0].success({});
});

test("coalesce in-flight candidates, serialize writes and recheck across devices while hidden", async () => {
  const d = sync();
  d.best(500);
  d.best(700);
  d.hide();
  assert.equal(d.reads.length, 1);
  d.reads[0].success(player(9, 600));
  await tick();
  assert.equal(JSON.parse(d.writes[0].KVDataList[0].value).wxgame.score, 700);
  d.best(950);
  d.best(800);
  d.hide();
  assert.equal(d.reads.length, 1);
  d.writes[0].success({});
  await tick();
  assert.equal(d.reads.length, 2);
  d.reads[1].success(player(9, 1000));
  await tick();
  d.best(950);
  assert.equal(d.reads.length, 2);
  assert.equal(d.writes.length, 1);
});

test("unreadable records prevent writes, failed sync keeps the best candidate for retry", async () => {
  const d = sync();
  d.best(0);
  d.best(4.5);
  assert.equal(d.reads.length, 0);
  d.best(800);
  d.reads[0].fail({ errMsg: "unavailable" });
  await tick();
  d.best(100);
  d.reads[1].success({});
  await tick();
  d.best(100);
  d.reads[2].success({ KVDataList: [{ key: "space_best", value: "?" }] });
  await tick();
  assert.equal(d.writes.length, 0);
  d.best(200);
  d.reads[3].success(player(7, 300));
  await tick();
  assert.equal(JSON.parse(d.writes[0].KVDataList[0].value).wxgame.score, 800);
  d.writes[0].fail({ errMsg: "timeout" });
  await tick();
  d.best(200);
  d.reads[4].success(player(7, 820));
  await tick();
  assert.equal(d.writes.length, 1);
});

function display(start = true) {
  const labels = new Map(), requests = [], images = [];
  const reads = [], writes = [];
  let onMessage;
  const ctx = new Proxy({
    clearRect() { labels.clear(); },
    fillRect(x, y) { if (!x && !y) labels.clear(); },
    fillText(text, x, y) { labels.set(x + "," + y, text); },
    measureText(text) { return { width: text.length * 12 }; },
  }, { get: (target, prop) => target[prop] || (() => {}) });
  const wx = {
    onMessage(fn) { onMessage = fn; },
    getSharedCanvas() { return { getContext: () => ctx }; },
    createImage() { images.push({}); return images.at(-1); },
    getFriendCloudStorage(opts) { requests.push(opts); },
    getUserCloudStorage(opts) {
      const request = requests.at(-1);
      if (request && !request.mine) request.mine = opts;
      else reads.push(opts);
    },
    setUserCloudStorage(opts) { writes.push(opts); },
  };
  vm.runInNewContext(script, { wx, setTimeout, clearTimeout });
  const send = (type, page) => onMessage({ type, page });
  async function finish(data, mine = {}, request = requests.at(-1)) {
    assert.equal(request.keyList.join(), "space_best");
    assert.equal(request.mine.keyList.join(), "space_best");
    request.mine.success(mine);
    request.success({ data });
    await new Promise(resolve => setImmediate(resolve));
  }
  if (start) send("show", 0);
  return {
    send, finish, requests, images, reads, writes,
    best(score) { onMessage({ type: "best", score }); },
    at: (x, y) => labels.get(x + "," + y),
  };
}

test("wait for a pending save before viewing and discard hidden views without reading friends", async () => {
  const d = display(false);
  d.best(900);
  d.send("show", 0);
  d.send("hide");
  d.reads[0].success(player(7, 300));
  await tick();
  assert.equal(d.requests.length, 0);
  d.send("show", 0);
  assert.equal(d.requests.length, 0);
  d.writes[0].success({});
  await tick();
  assert.equal(d.requests.length, 1);
  await d.finish([player(7, 300), player(6, 500)], { KVDataList: d.writes[0].KVDataList });
  assert.equal(d.at(564, 753), "900");
  assert.equal(d.at(44, 745), "1");
  assert.equal(d.at(155, 210), undefined);
});

test("skip malformed records, tie by score and pin the right player by marker", async () => {
  const d = display();
  const mine = player(1, 500);
  mine.avatarUrl = "https://wx.qlogo.cn/mock";
  const tie = { ...player(2, 500), nickname: mine.nickname };
  await d.finish([{ KVDataList: [{ key: "space_best", value: "!" }] }, player(3, 60),
    player(5, -1), player(4, 3.5), tie, mine], { KVDataList: mine.KVDataList });
  assert.deepEqual([34, 118, 202].map(y => d.at(44, y)), ["1", "1", "3"]);
  assert.equal(d.at(155, 294), undefined);
  assert.equal(d.at(564, 753), "500");
  assert.equal(d.images.length, 1);
  d.send("hide");
  d.images[0].onload();
  assert.equal(d.at(564, 753), undefined);
});

test("top 100, eight rows per page, retain self outside the top and clamp pages", async () => {
  const d = display();
  await d.finish(Array.from({ length: 105 }, (_, i) => player(i, 300 - i)), player(106, 40));
  assert.equal(d.at(44, 753), "106");
  assert.equal(d.at(564, 753), "40");
  d.send("prev");
  assert.equal(d.at(296, 690), "第 1 / 13 页");
  d.send("next");
  assert.equal(d.at(44, 42), "9");
  d.send("page", 999);
  assert.equal(d.at(296, 690), "第 13 / 13 页");
  assert.equal(d.at(44, 294), "100");
  assert.equal(d.at(44, 378), undefined);
  assert.equal(d.requests.length, 1);
});

test("ignore stale loads, handle empty, permission and network failures", async () => {
  const d = display();
  d.send("refresh");
  await d.finish([]);
  await d.finish([player(5, 800)], {}, d.requests[0]);
  assert.equal(d.at(44, 753), "未上榜");
  assert.equal(d.at(296, 320), "暂无好友成绩");
  for (const [errMsg, text] of [["auth deny", "未获得好友互动授权"], ["offline", "好友榜加载失败"]]) {
    d.send("refresh");
    d.requests.at(-1).fail({ errMsg });
    await new Promise(resolve => setImmediate(resolve));
    assert.equal(d.at(296, 362), text);
    assert.equal(d.at(44, 753), undefined);
  }
});
