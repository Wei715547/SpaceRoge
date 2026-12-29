// Godot receives JSON for the global boards only. The friend list never
// leaves the open data context. Its on-screen canvas covers the list area.
export function createRankBridge(wx, env) {
  let initialized = false;
  let sequence = 0;
  let result = "";
  let submission = "";
  let lastSubmit = Promise.resolve();
  let lastPublish = Promise.resolve();
  let friendBest = 0;
  let context = null;
  let visible = false;
  let area = null;

  function call(target, method, options, timeout = 12000) {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error(method + " timed out")), timeout);
      const finish = fn => value => { clearTimeout(timer); fn(value); };
      try {
        target[method]({ ...options, success: finish(resolve), fail: finish(reject) });
      } catch (err) {
        finish(reject)(err);
      }
    });
  }

  async function cloud(data) {
    if (!initialized) {
      wx.cloud.init({ env });
      initialized = true;
    }
    const res = await call(wx.cloud, "callFunction", { name: "spaceRank", data });
    if (!res.result || !res.result.ok) {
      throw new Error((res.result && res.result.error) || "UNAVAILABLE");
    }
    return res.result;
  }

  function publishBest(score) {
    // A history refresh and a run ending can both request a write. Compare
    // against the last committed score after earlier writes have finished.
    const write = lastPublish.then(() => writeBest(score));
    lastPublish = write.catch(() => {});
    return write;
  }

  async function writeBest(score) {
    if (!Number.isSafeInteger(score) || score <= friendBest) return;
    // This marker only disambiguates the current player inside the isolated
    // canvas, including ties. It is neither an account ID nor a credential.
    const token = Date.now().toString(36) + Math.random().toString(36).slice(2);
    const value = JSON.stringify({
      wxgame: { score, update_time: Math.floor(Date.now() / 1000) }, token,
    });
    await call(wx, "setUserCloudStorage", { KVDataList: [{ key: "space_best", value }] }, 6000);
    friendBest = score;
  }

  function hideFriends() {
    if (!context || !visible) return;
    visible = false;
    Object.assign(context.canvas.style, { left: "-10px", top: "-10px", width: "1px", height: "1px" });
    context.postMessage({ type: "hide" });
  }

  function layout() {
    if (!visible || !area) return;
    const info = wx.getWindowInfo ? wx.getWindowInfo() : wx.getSystemInfoSync();
    const px = x => Math.round(x) + "px";
    const [x, y, w, h] = area;
    Object.assign(context.canvas.style, {
      left: px(x * info.windowWidth), top: px(y * info.windowHeight),
      width: px(w * info.windowWidth), height: px(h * info.windowHeight),
    });
  }

  async function showFriends(id, settings) {
    const info = wx.getAppBaseInfo ? wx.getAppBaseInfo() : wx.getSystemInfoSync();
    const [major, minor, patch] = (info.SDKVersion || "0.0.0").split(".").map(Number);
    if (major < 3 || (major === 3 && (minor < 6 || (minor === 6 && patch < 6)))) {
      return { error: "UPGRADE" };
    }
    const scope = "scope.WxFriendInteraction";
    const auth = await call(wx, settings ? "openSetting" : "getSetting", {}, 60000);
    if (id !== sequence) return;
    if (auth.authSetting[scope] === false) return { error: "DENIED" };
    if (!auth.authSetting[scope]) {
      try { await call(wx, "authorize", { scope }, 60000); }
      catch (_) { return { error: "DENIED" }; }
    }
    await lastSubmit;
    await lastPublish;
    if (id !== sequence) return;
    if (!context) {
      const ctx = wx.getOpenDataContext({ sharedCanvasMode: "screenCanvas" });
      if (!ctx || !ctx.canvas || !ctx.canvas.style) return { error: "UPGRADE" };
      ctx.canvas.width = 592;
      ctx.canvas.height = 800;
      context = ctx;
    }
    visible = true;
    layout();
    context.postMessage({ type: "show", page: 0 });
    return { ok: true };
  }

  async function showGlobal(id, period) {
    await lastSubmit;
    if (id !== sequence) return;
    const board = await cloud({ action: "list", period });
    if (id !== sequence) return;
    if (period === "all" && board.me && board.me.score > friendBest) {
      // Repair a failed friend write in the background, without blocking the list.
      publishBest(board.me.score).then(() => {
        if (submission === "friend_error") submission = "done";
      }).catch(() => {});
    }
    return board;
  }

  return {
    submit(score, kills, seconds) {
      submission = "pending";
      const pending = lastSubmit.then(async () => {
        const data = await cloud({ action: "submit", score: Number(score), kills: Number(kills), seconds: Number(seconds) });
        try { await publishBest(data.best); }
        catch (_) { return "friend_error"; }
        return "done";
      }).catch(err => {
        console.warn("[spaceRank] submit", err.errMsg || err.message);
        return "failed";
      });
      lastSubmit = pending;
      pending.then(status => { if (lastSubmit === pending) submission = status; });
    },
    submission() { return submission; },
    position(x, y, width, height) {
      area = [x, y, width, height];
      layout();
    },
    load(period) {
      const id = ++sequence;
      result = "";
      hideFriends();
      // Open settings in the button event itself, before any asynchronous work.
      const request = period === "friends" || period === "settings"
        ? showFriends(id, period === "settings") : showGlobal(id, period);
      request.then(data => {
        if (id === sequence && data) result = JSON.stringify(data);
      }).catch(err => {
        if (id !== sequence) return;
        hideFriends();
        console.warn("[spaceRank] load", err.errMsg || err.message);
        result = JSON.stringify({ error: "UNAVAILABLE" });
      });
    },
    take() {
      const response = result;
      result = "";
      return response;
    },
    turn(next) {
      if (visible) context.postMessage({ type: next ? "next" : "prev" });
    },
    close() {
      ++sequence;
      result = "";
      area = null;
      hideFriends();
    },
  };
}
