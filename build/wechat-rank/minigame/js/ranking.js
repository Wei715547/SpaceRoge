// Godot receives JSON for the global boards only. The friend list never
// leaves the open data context. Its on-screen canvas covers the list area.
export function createRankBridge(wx, env) {
  let initialized = false;
  let sequence = 0;
  let result = "";
  let submission = "";
  let lastSubmit = Promise.resolve();
  let candidate = 0;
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

  function supportsOverlay() {
    const info = wx.getAppBaseInfo ? wx.getAppBaseInfo() : wx.getSystemInfoSync();
    const [major, minor, patch] = (info.SDKVersion || "0.0.0").split(".").map(Number);
    return major > 3 || (major === 3 && (minor > 6 || (minor === 6 && patch >= 6)));
  }

  function parkCanvas(canvas) {
    Object.assign(canvas.style, { left: "-10px", top: "-10px", width: "1px", height: "1px" });
  }

  function openContext() {
    if (context) return context;
    // The first call fixes the canvas mode for this session. On older clients
    // the offscreen context can still maintain a score without displaying it.
    const ctx = supportsOverlay()
      ? wx.getOpenDataContext({ sharedCanvasMode: "screenCanvas" })
      : wx.getOpenDataContext();
    if (ctx && ctx.canvas && ctx.canvas.style) parkCanvas(ctx.canvas);
    context = ctx;
    return context;
  }

  function publishBest(score) {
    if (Number.isSafeInteger(score) && score > candidate) candidate = score;
    if (!candidate) return;
    // Only the open data context can compare against the player's actual
    // stored maximum. A global leaderboard entry can be evicted at any time.
    openContext().postMessage({ type: "best", score: candidate });
  }

  function hideFriends() {
    if (!context || !visible) return;
    visible = false;
    parkCanvas(context.canvas);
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
    if (!supportsOverlay()) return { error: "UPGRADE" };
    const scope = "scope.WxFriendInteraction";
    const auth = await call(wx, settings ? "openSetting" : "getSetting", {}, 60000);
    if (id !== sequence) return;
    if (auth.authSetting[scope] === false) return { error: "DENIED" };
    if (!auth.authSetting[scope]) {
      try { await call(wx, "authorize", { scope }, 60000); }
      catch (_) { return { error: "DENIED" }; }
    }
    await lastSubmit;
    if (id !== sequence) return;
    const ctx = openContext();
    if (!ctx || !ctx.canvas || !ctx.canvas.style) return { error: "UPGRADE" };
    if (ctx.canvas.width !== 592) ctx.canvas.width = 592;
    if (ctx.canvas.height !== 800) ctx.canvas.height = 800;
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
    if (period === "all") {
      // Retry delivery even when the player no longer has a global entry.
      try {
        publishBest(board.me && board.me.score);
        if (submission === "friend_error") submission = "done";
      } catch (_) { /* A friend sync problem cannot block the global board. */ }
    }
    return board;
  }

  return {
    submit(score, kills, seconds) {
      submission = "pending";
      const pending = lastSubmit.then(async () => {
        const data = await cloud({ action: "submit", score: Number(score), kills: Number(kills), seconds: Number(seconds) });
        // Either global board may omit the player. Only send a candidate
        // after the server has accepted this run, never from the local save.
        try { publishBest(Math.max(score, data.best || 0, data.weekly || 0)); }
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
