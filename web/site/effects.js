// Galibiyet kutlaması ve demlenen çay; CelebrationView.swift ile TeaGlassView.swift'in aynısı.

const isStill = matchMedia("(prefers-reduced-motion: reduce)");
const ratio = () => Math.min(devicePixelRatio || 1, 3);

// MARK: Kutlama

const duration = 2.6;
const cream = "rgb(250 242 224)";
const palette = [["rgb(28 158 168)", "rgb(18 115 128)"], ["rgb(33 74 153)", "rgb(23 51 112)"], ["rgb(209 66 46)", "rgb(158 43 31)"],
  ["rgb(224 168 66)", "rgb(179 125 41)"], ["rgb(41 125 92)", "rgb(26 92 66)"]];

/** Sekiz köşeli Selçuklu yıldızı */
const star = new Path2D();
for (let i = 0; i < 16; i++) {
  const angle = (i * Math.PI) / 8, radius = i % 2 ? 0.43 : 0.56;
  star.lineTo(Math.cos(angle) * radius, Math.sin(angle) * radius);
}
star.closePath();
const petal = new Path2D("M0-.62C.52-.12.36.5 0 .55C-.36.5-.52-.12 0-.62Z");

const pieces = Array.from({ length: 96 }, (_, index) => {
  /** Dizine bağlı, tekrarlanabilir 0..<1 değeri */
  const value = (salt) => { const raw = Math.sin(index * 12.9898 + salt * 78.233) * 43758.5453; return raw - Math.floor(raw); };
  const fromLeft = index % 2 === 0, inward = 0.15 + 1.75 * value(2);
  const [front, back] = palette[Math.floor(value(1) * 5) % 5];
  return {
    kind: (index >> 1) % 4, front, back, x: fromLeft ? 0.03 : 0.97, y: 0.97,
    dx: fromLeft ? inward : -inward, dy: -1.5 - 1.6 * value(3), side: 10 + 9 * value(4), delay: 0.22 * value(5),
    phase: 2 * Math.PI * value(6), spin: (value(7) - 0.5) * 5, flip: 4 + 5 * value(8),
  };
});

function drawPiece(context, piece, width, height, time, fade) {
  if (time <= 0) return;
  // Hava direnci altında hareketin kapalı çözümü: kare hızından bağımsız, durum tutmaz.
  const drag = 2.2, fall = 0.64, eased = (1 - Math.exp(-drag * time)) / drag;
  const across = piece.x + piece.dx * eased + Math.sin(time * 3.1 + piece.phase) * 0.018 * Math.min(1, time);
  const down = piece.y + fall * time + (piece.dy - fall) * eased;
  if (across < -0.05 || across > 1.05 || down < -0.05 || down > 1.05) return;
  const turn = Math.cos(piece.flip * time + piece.phase), face = turn >= 0 ? piece.front : piece.back;
  context.save();
  context.globalAlpha = fade;
  context.translate(across * width, down * height);
  context.rotate(piece.phase + piece.spin * time);
  context.scale(piece.side, piece.side * Math.max(Math.abs(turn), 0.12));
  context.fillStyle = face;
  if (piece.kind === 0) {
    context.fill(star);
    context.fillStyle = cream;
    context.beginPath();
    context.arc(0, 0, 0.17, 0, 7);
    context.fill();
  } else if (piece.kind === 1) {
    context.fillStyle = cream;
    context.fillRect(-0.44, -0.44, 0.88, 0.88);
    context.fillStyle = face;
    context.scale(0.72, 0.72);
    context.fill(star);
  } else if (piece.kind === 2) context.fill(petal);
  else context.fillRect(-0.6, -0.17, 1.2, 0.34);
  context.restore();
}

let party = null;
export function celebrate() {
  party?.stop();
  const canvas = document.createElement("canvas");
  canvas.className = "celebration";
  document.body.append(canvas);
  const width = (canvas.width = canvas.clientWidth * ratio()), height = (canvas.height = canvas.clientHeight * ratio());
  const context = canvas.getContext("2d");
  const began = performance.now();
  let frame;
  const stop = () => { cancelAnimationFrame(frame); canvas.remove(); party = null; };
  party = { stop };
  const draw = () => {
    const time = (performance.now() - began) / 1000;
    if (time > duration) return stop();
    context.clearRect(0, 0, width, height);
    if (isStill.matches) {
      // Hareket yerine yalnız ılık bir ışıltı
      const accent = getComputedStyle(document.body).getPropertyValue("--accent"), radius = Math.max(width, height) * 0.62;
      const glow = context.createRadialGradient(width / 2, height / 2, 0, width / 2, height / 2, radius);
      glow.addColorStop(0, accent);
      glow.addColorStop(1, "transparent");
      context.globalAlpha = Math.sin((Math.PI * time) / duration) ** 2 * 0.38;
      context.fillStyle = glow;
      context.fillRect(0, 0, width, height);
    } else {
      const fade = Math.min(1, Math.max(0, (duration - time) / 0.6)), scale = ratio();
      context.save();
      context.scale(scale, scale);
      for (const piece of pieces) drawPiece(context, piece, width / scale, height / scale, time - piece.delay, fade);
      context.restore();
    }
    frame = requestAnimationFrame(draw);
  };
  draw();
}

// MARK: Çay

const rgb = (r, g, b, a = 1) => `rgb(${r} ${g} ${b} / ${a})`;
const smooth = (value) => { const v = Math.min(Math.max(value, 0), 1); return v * v * (3 - 2 * v); };
const settleTime = 1.5;

function silhouette(inset, isClosed) {
  const path = new Path2D(), top = 23, bottom = 84 - inset * 1.6, rim = 21 - inset, waist = 12 - inset, belly = 20 - inset, base = 11.5 - inset;
  const x = (v) => 50 + v;
  path.moveTo(x(-rim), top);
  path.bezierCurveTo(x(1.5 - rim), top + 10, x(-waist), top + 13, x(-waist), top + 22);
  path.bezierCurveTo(x(-waist), top + 30, x(-belly), top + 32, x(-belly), top + 42);
  path.bezierCurveTo(x(-belly), top + 50, x(-base - 2.5), bottom - 7, x(-base), bottom - 2.5);
  path.quadraticCurveTo(x(0.6 - base), bottom, x(4 - base), bottom + 0.4);
  path.quadraticCurveTo(x(0), bottom + 1.4, x(base - 4), bottom + 0.4);
  path.quadraticCurveTo(x(base - 0.6), bottom, x(base), bottom - 2.5);
  path.bezierCurveTo(x(base + 2.5), bottom - 7, x(belly), top + 50, x(belly), top + 42);
  path.bezierCurveTo(x(belly), top + 32, x(waist), top + 30, x(waist), top + 22);
  path.bezierCurveTo(x(waist), top + 13, x(rim - 1.5), top + 10, x(rim), top);
  if (isClosed) path.closePath();
  return path;
}
const glass = silhouette(0, true), rimless = silhouette(0, false), inner = silhouette(2, true);
const foot = new Path2D("M38.5 82Q39 84.4 42.5 84.6Q50 85.4 57.5 84.6Q61 84.4 61.5 82");
const shine = new Path2D("M35.5 30Q40 36 41.5 43M35 59Q33.6 66 36.5 72");
const cube = new Path2D("M74 80L82 78.5L86 80.5L86 87L78 88.5L74 86.5Z"), cubeSide = new Path2D("M78 82L86 80.5L86 87L78 88.5Z");
const ellipse = (x, y, rx, ry) => { const path = new Path2D(); path.ellipse(x, y, rx, ry, 0, 0, 7); return path; };

function drawTea(context, side, isDark, level, steam, time) {
  context.setTransform(side / 100, 0, 0, side / 100, 0, 0);
  context.clearRect(0, 0, 100, 100);
  context.lineCap = context.lineJoin = "round";
  const point = (100 / side) * ratio();
  const fill = (path, style) => { context.fillStyle = style; context.fill(path); };
  const stroke = (path, style, width) => { context.strokeStyle = style; context.lineWidth = width; context.stroke(path); };
  const blend = (x0, y0, x1, y1, stops) => { const g = context.createLinearGradient(x0, y0, x1, y1); stops.forEach(([at, color]) => g.addColorStop(at, color)); return g; };

  const plate = ellipse(50, 86, 43, 9);
  fill(ellipse(50, 91, 38, 6), rgb(0, 0, 0, 0.18));
  fill(plate, blend(8, 80, 92, 94, [[0, rgb(255, 253, 247)], [0.5, rgb(241, 231, 214)], [1, rgb(213, 196, 170)]]));
  stroke(ellipse(50, 85.6, 37.5, 7), rgb(181, 50, 42), Math.max(1.2, 0.6 * point));
  stroke(plate, isDark ? rgb(0, 0, 0, 0.15) : rgb(90, 62, 44, 0.45), Math.max(1, 0.5 * point));
  fill(ellipse(52, 86.5, 20, 4), rgb(110, 40, 15, 0.28));

  fill(glass, rgb(255, 255, 255, isDark ? 0.13 : 0.5));
  const top = 80 - Math.min(Math.max(level, 0), 1) * 49;
  context.save();
  context.clip(inner);
  // Tavşan kanı
  context.fillStyle = blend(50, 30, 50, 82, [[0, rgb(217, 88, 28)], [0.45, rgb(181, 48, 15)], [1, rgb(124, 21, 8)]]);
  context.fillRect(20, top, 60, 90 - top);
  // Camın yuvarlaklığı: kenarlar koyu, solda ışık
  context.fillStyle = blend(28, 50, 72, 50, [[0, rgb(60, 5, 0, 0.35)], [0.3, rgb(255, 170, 70, 0.28)], [0.6, rgb(255, 120, 40, 0)], [1, rgb(60, 5, 0, 0.4)]]);
  context.fillRect(20, top, 60, 90 - top);
  fill(ellipse(50, top, 20, 2.2), rgb(240, 138, 60));
  context.restore();

  stroke(rimless, isDark ? rgb(255, 248, 235, 0.78) : rgb(70, 48, 36, 0.62), Math.max(1.3, 0.85 * point));
  stroke(foot, rgb(90, 40, 20, 0.45), Math.max(1, 0.6 * point));
  stroke(ellipse(50, 23, 21, 2.8), rgb(217, 164, 65), Math.max(1.3, 0.8 * point));
  stroke(shine, rgb(255, 255, 255, 0.75), 2);

  fill(cube, "#fff");
  stroke(cube, rgb(90, 62, 44, 0.5), Math.max(0.8, 0.4 * point));
  fill(cubeSide, rgb(150, 120, 90, 0.25));
  if (steam <= 0.01) return;
  for (let i = 0; i < 3; i++) {
    const phase = (time * 0.45 + i * 0.37) % 1, sway = Math.sin(time * 1.7 + i * 2) * 1.5, x = 41 + i * 9, y = 20 - phase * 6;
    const strength = Math.sin(Math.PI * phase) * steam * (isDark ? 0.75 : 0.6);
    stroke(new Path2D(`M${x} ${y}C${x - 5 + sway} ${y - 4} ${x + 5 + sway} ${y - 9} ${x + sway} ${y - 13}`),
      isDark ? rgb(255, 250, 240, strength) : rgb(110, 85, 70, strength), Math.max(1.8, point));
  }
}

/** İnce belli bardak: rakip düşünürken boşalıp ağır ağır dolar ve tüter; hamle yapılınca durulur. */
export class TeaGlass {
  isBrewing = false;
  pour = null;
  /** `limit`: pil harcamasın diye bu kadar saniye sonra durulur. */
  constructor(size, limit = Infinity) {
    this.limit = limit;
    this.el = document.createElement("canvas");
    this.el.className = "tea";
    this.el.width = this.el.height = Math.round(size * ratio());
    this.el.style.width = this.el.style.height = `${size}px`;
    this.el.setAttribute("aria-hidden", "true");
  }
  update(isBrewing, isDark) {
    if (isDark !== this.isDark) { this.isDark = isDark; this.draw(); }
    if (!isBrewing) this.isSpent = false;
    if (isBrewing === this.isBrewing || this.isSpent) {
      if (this.pour && !this.frame) this.tick();
      return;
    }
    this.isBrewing = isBrewing;
    const [level, steam] = this.now();
    this.pour = { isBrewing, start: performance.now(), level, steam };
    this.tick();
  }
  now() {
    if (!this.pour) return [1, 0];
    const { isBrewing, start, level, steam } = this.pour, time = (performance.now() - start) / 1000;
    if (!isBrewing) return [level + (1 - level) * smooth(time / 0.8), steam * (1 - smooth(time / (settleTime - 0.1)))];
    const drain = 0.45, bottom = 0.08;
    return [time < drain ? level + (bottom - level) * smooth(time / drain) : bottom + 0.82 * (1 - Math.exp(-(time - drain) / 2.4)),
      steam + (1 - steam) * smooth(time / 0.9)];
  }
  draw() {
    const context = this.el.getContext("2d"), side = this.el.width;
    if (isStill.matches) return drawTea(context, side, this.isDark, this.isBrewing ? 0.55 : 1, this.isBrewing ? 1 : 0, 0.8);
    drawTea(context, side, this.isDark, ...this.now(), (performance.now() / 1000) % 3600);
  }
  tick = () => {
    cancelAnimationFrame(this.frame);
    this.frame = 0;
    this.draw();
    const time = this.pour ? (performance.now() - this.pour.start) / 1000 : Infinity;
    if (isStill.matches || !this.pour) return;
    if (this.isBrewing && time > this.limit) { this.update(false, this.isDark); this.isSpent = true; return; }
    if (!this.isBrewing && time > settleTime) { this.pour = null; this.draw(); return; }
    if (this.el.isConnected || time < 1) this.frame = requestAnimationFrame(this.tick);
  };
}
