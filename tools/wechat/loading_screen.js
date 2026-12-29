// Draw in logical pixels. The loader owns the DPR transform and WebGL blit.
const advice = [
  "抵制不良游戏，拒绝盗版游戏。注意自我保护，谨防受骗上当。",
  "适度游戏益脑，沉迷游戏伤身。合理安排时间，享受健康生活。",
];

function ready(image) {
  return image && image.complete && image.width > 0 && image.height > 0;
}

function pill(ctx, x, y, width, height, color) {
  const r = height / 2;
  ctx.beginPath();
  ctx.arc(x + r, y + r, r, Math.PI / 2, 1.5 * Math.PI);
  ctx.arc(x + width - r, y + r, r, -Math.PI / 2, Math.PI / 2);
  ctx.closePath();
  ctx.fillStyle = color;
  ctx.fill();
}

function drawProgress(ctx, cx, cy, width, fraction) {
  const height = Math.max(4, Math.round(width * 0.07));
  const x = cx - width / 2, y = cy - height / 2;
  pill(ctx, x - 3, y - 3, width + 6, height + 7, "#0b1237");
  pill(ctx, x - 1.5, y - 1.5, width + 3, height + 3, "#95dcff");
  pill(ctx, x, y, width, height, "#19295b");
  if (fraction > 0) {
    const fill = ctx.createLinearGradient(0, y, 0, y + height);
    fill.addColorStop(0, "#a6faff");
    fill.addColorStop(0.22, "#45dfff");
    fill.addColorStop(0.58, "#1aa8f9");
    fill.addColorStop(1, "#2266da");
    pill(ctx, x + 1, y + 1, Math.max(height - 2, (width - 2) * fraction), height - 2, fill);
  }
  const percent = (fraction * 100).toFixed(1) + "%";
  ctx.font = "bold " + Math.round(height * 0.65) + "px sans-serif";
  ctx.strokeStyle = "#102558";
  ctx.lineWidth = 2.5;
  ctx.strokeText(percent, cx, cy);
  ctx.fillStyle = "#ffffff";
  ctx.fillText(percent, cx, cy);
}

function drawNotice(ctx, cx, bottom, width, badge) {
  const badgeW = Math.round(width * 0.15);
  const badgeH = badgeW * 104 / 80;
  const left = cx - width / 2;
  const textW = width - badgeW - width * 0.024;
  const textX = left + textW / 2;
  const fontSize = textW / advice[0].length;
  const cy = bottom - badgeH / 2;
  ctx.font = "bold " + Math.round(fontSize * 1.42) + "px sans-serif";
  ctx.fillStyle = "#f3f9ff";
  ctx.fillText("健康游戏忠告", textX, cy - fontSize * 1.75);
  ctx.font = fontSize.toFixed(2) + "px sans-serif";
  ctx.fillStyle = "#d5ecff";
  advice.forEach((line, i) => {
    ctx.fillText(line, textX, cy + fontSize * (0.32 + i * 1.5), textW);
  });
  if (ready(badge)) ctx.drawImage(badge, left + width - badgeW, bottom - badgeH, badgeW, badgeH);
}

export function drawLoadingScreen(ctx, size, info, loader) {
  const { width: w, height: h } = size;
  const { bgImage, logoImage, ratingImage, progress } = loader;
  const cx = w / 2;
  ctx.save();
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  if (ready(bgImage)) {
    const scale = Math.max(w / bgImage.width, h / bgImage.height);
    const bw = bgImage.width * scale, bh = bgImage.height * scale;
    ctx.drawImage(bgImage, (w - bw) / 2, (h - bh) / 2, bw, bh);
  } else {
    ctx.fillStyle = "#0a1032";
    ctx.fillRect(0, 0, w, h);
  }

  const unit = Math.min(w, h * 0.68, 520);
  const barY = Math.round(h * 0.515);
  if (ready(logoImage)) {
    const lw = unit * 0.72, lh = lw * logoImage.height / logoImage.width;
    ctx.drawImage(logoImage, cx - lw / 2, barY - unit * 0.096 - lh, lw, lh);
  }
  drawProgress(ctx, cx, barY, unit * 0.84, progress / 3);

  // Keep the text and the original badge above the home indicator.
  const safeBottom = info.safeArea && info.safeArea.bottom;
  const inset = safeBottom ? Math.max(0, (info.screenHeight || h) - safeBottom) : 0;
  const bottom = h - Math.max(h * 0.05, inset + 12);
  const shade = ctx.createLinearGradient(0, bottom - unit * 0.32, 0, bottom);
  shade.addColorStop(0, "rgba(4,9,32,0)");
  shade.addColorStop(1, "rgba(4,9,32,0.8)");
  ctx.fillStyle = shade;
  ctx.fillRect(0, 0, w, h);
  drawNotice(ctx, cx, bottom, unit * 0.93, ratingImage);
  ctx.restore();
}
