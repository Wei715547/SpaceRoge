import test from "node:test";
import assert from "node:assert/strict";
import { setImmediate as tick } from "node:timers/promises";
import { createRankBridge } from "../../tools/wechat/ranking.js";

const scope = "scope.WxFriendInteraction";
const granted = { authSetting: { [scope]: true } };
const board = score => ({ ok: true, me: { score }, rows: [] });

// Keep callbacks pending so the test can choose the precise order of replies.
function setup(t) {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const calls = [], events = [], init = [], permissions = [];
  const size = { windowWidth: 400, windowHeight: 800 };
  const canvas = { style: {} };
  const wx = {
    cloud: {
      init(opts) { init.push(opts); },
      callFunction(opts) { calls.push(opts); },
    },
    getAppBaseInfo: () => ({ SDKVersion: "3.6.6" }),
    getWindowInfo: () => size,
    getOpenDataContext(opts) {
      events.push(opts);
      return { canvas, postMessage(msg) { events.push(msg); } };
    },
  };
  for (const method of ["getSetting", "openSetting", "authorize"]) {
    wx[method] = opts => permissions.push({ method, ...opts });
  }
  const bridge = createRankBridge(wx, "mock-env");
  return { bridge, init, calls, permissions, events, canvas, size, wx };
}

test("wait for settlement, publish the server's all-time best, then read the week", async t => {
  const { bridge, init, calls, events, permissions, canvas } = setup(t);
  bridge.submit(200, 5, 45);
  bridge.load("week");
  await tick();
  assert.equal(bridge.submission(), "pending");
  assert.equal(calls.length, 1);
  assert.equal(calls[0].name, "spaceRank");
  assert.deepEqual(calls[0].data, { action: "submit", score: 200, kills: 5, seconds: 45 });
  calls[0].success({ result: { ok: true, weekly: 300, best: 1200 } });
  await tick();
  assert.deepEqual(events, [
    { sharedCanvasMode: "screenCanvas" }, { type: "best", score: 1200 },
  ]);
  assert.equal(canvas.style.width, "1px");
  assert.equal(canvas.width, undefined);
  assert.equal(permissions.length, 0);
  assert.equal(bridge.submission(), "done");
  assert.deepEqual(calls[1].data, { action: "list", period: "week" });
  calls[1].success({ result: board(300) });
  await tick();
  assert.deepEqual(JSON.parse(bridge.take()), board(300));
  assert.equal(bridge.take(), "");
  assert.deepEqual(init, [{ env: "mock-env" }]);
  assert.equal(calls.length, 2);
  assert.equal(events.length, 2);
});

test("a valid score outside both global boards still reaches friend storage", async t => {
  const { bridge, calls, events } = setup(t);
  bridge.submit(300, 5, 45);
  await tick();
  calls[0].success({ result: { ok: true, best: 0, weekly: 0 } });
  await tick();
  assert.equal(calls.length, 1);
  assert.deepEqual(events.at(-1), { type: "best", score: 300 });
  assert.equal(bridge.submission(), "done");
});

test("an obsolete response cannot overwrite the new board or publish a stale score", async t => {
  const { bridge, calls, events } = setup(t);
  bridge.load("all");
  await tick();
  bridge.load("week");
  await tick();
  calls[1].success({ result: board(90) });
  await tick();
  calls[0].success({ result: board(400) });
  await tick();
  assert.deepEqual(JSON.parse(bridge.take()), board(90));
  assert.deepEqual(events, []);
  bridge.load("week");
  await tick();
  bridge.close();
  calls[2].fail({ errMsg: "offline" });
  await tick();
  assert.equal(bridge.take(), "");
});

test("a failed upload never publishes and does not block subsequent retrieval", async t => {
  t.mock.method(console, "warn", () => {});
  const { bridge, calls, events } = setup(t);
  bridge.submit(200, 5, 45);
  bridge.load("week");
  await tick();
  calls[0].fail({ errMsg: "offline" });
  await tick();
  assert.equal(bridge.submission(), "failed");
  assert.deepEqual(events, []);
  calls[1].success({ result: { ok: false, error: "AUTH" } });
  await tick();
  assert.deepEqual(JSON.parse(bridge.take()), { error: "UNAVAILABLE" });
});

test("retry failed delivery even if a global top-list entry was evicted", async t => {
  const { bridge, calls, events, wx } = setup(t);
  const original = wx.getOpenDataContext;
  wx.getOpenDataContext = () => { throw new Error("not ready"); };
  bridge.submit(200, 5, 45);
  await tick();
  calls[0].success({ result: { ok: true, best: 900 } });
  await tick();
  assert.equal(bridge.submission(), "friend_error");
  wx.getOpenDataContext = original;
  bridge.load("all");
  await tick();
  calls[1].success({ result: board(0) });
  await tick();
  assert.deepEqual(events.at(-1), { type: "best", score: 900 });
  assert.deepEqual(JSON.parse(bridge.take()), board(0));
  assert.equal(bridge.submission(), "done");
});

test("history repair and later runs only pass the highest valid candidate", async t => {
  const { bridge, calls, events } = setup(t);
  bridge.load("all");
  await tick();
  calls[0].success({ result: board(500) });
  await tick();
  for (const score of [900, 200]) {
    bridge.submit(score, 5, 45);
    await tick();
    calls.at(-1).success({ result: { ok: true, best: score } });
    await tick();
  }
  assert.deepEqual(events.slice(1).map(m => m.score), [500, 900, 900]);
  assert.equal(calls.length, 3);
  assert.equal(bridge.submission(), "done");
});

test("older clients can post their score without opening a visible friend canvas", async t => {
  const { bridge, calls, events, wx, permissions } = setup(t);
  wx.getAppBaseInfo = () => ({ SDKVersion: "3.6.5" });
  bridge.submit(200, 5, 45);
  await tick();
  calls[0].success({ result: { ok: true, best: 200 } });
  await tick();
  bridge.load("friends");
  await tick();
  assert.deepEqual(JSON.parse(bridge.take()), { error: "UPGRADE" });
  assert.deepEqual(events, [undefined, { type: "best", score: 200 }]);
  assert.deepEqual(permissions, []);
});

test("respect denial and ignore authorization granted after the board closed", async t => {
  const { bridge, permissions, events } = setup(t);
  bridge.load("friends");
  await tick();
  permissions.shift().success({ authSetting: { [scope]: false } });
  await tick();
  assert.deepEqual(JSON.parse(bridge.take()), { error: "DENIED" });
  bridge.load("settings");
  await tick();
  assert.equal(permissions[0].method, "openSetting");
  permissions.shift().success({ authSetting: {} });
  await tick();
  assert.equal(permissions[0].scope, scope);
  bridge.close();
  permissions.shift().success({});
  await tick();
  assert.equal(bridge.take(), "");
  assert.deepEqual(events, []);
});

test("resize only a visible friend canvas, keeping it hidden after close", async t => {
  const { bridge, size, canvas, permissions, events } = setup(t);
  bridge.load("friends");
  bridge.position(.1, .2, .8, .5);
  await tick();
  permissions.shift().success(granted);
  await tick();
  assert.deepEqual(JSON.parse(bridge.take()), { ok: true });
  assert.deepEqual(canvas.style, { left: "40px", top: "160px", width: "320px", height: "400px" });
  size.windowHeight = 1000;
  bridge.position(.1, .2, .8, .5);
  assert.equal(canvas.style.height, "500px");
  bridge.turn(true);
  bridge.close();
  const hiddenStyle = { ...canvas.style };
  assert.equal(hiddenStyle.width, "1px");
  bridge.turn(false);
  bridge.position(.1, .2, .8, .5);
  assert.deepEqual(canvas.style, hiddenStyle);
  assert.deepEqual(events, [
    { sharedCanvasMode: "screenCanvas" }, { type: "show", page: 0 },
    { type: "next" }, { type: "hide" },
  ]);
});
