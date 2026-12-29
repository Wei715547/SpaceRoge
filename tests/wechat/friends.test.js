const test = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const script = fs.readFileSync(require.resolve("../../tools/wechat/openDataContext"), "utf8");

function player(id, score) {
  const value = JSON.stringify({ wxgame: { score }, token: "key" + id });
  return { openid: String(id), nickname: "星辰" + id, KVDataList: [{ key: "space_best", value }] };
}

function display() {
  const labels = new Map(), requests = [], images = [];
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
    getUserCloudStorage(opts) { requests.at(-1).mine = opts; },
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
  send("show", 0);
  return { send, finish, requests, images, at: (x, y) => labels.get(x + "," + y) };
}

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
