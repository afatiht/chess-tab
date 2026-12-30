// Oynanabilir tahta. Ölçüler ve renkler Mac'teki Board/ dosyalarıyla aynıdır; dokunuş için tutulan taş büyür ve parmağın üstüne çıkar.

const names = { p: "piyon", n: "at", b: "fil", r: "kale", q: "vezir", k: "şah" };
const pieceName = (letter) => (letter < "a" ? "beyaz " : "siyah ") + names[letter.toLowerCase()];
export const squareName = (s) => "abcdefgh"[s % 8] + (Math.floor(s / 8) + 1);
const file = (s) => s % 8, rank = (s) => s >> 3;
const promotions = [["q", 4, "Vezir"], ["r", 3, "Kale"], ["b", 2, "Fil"], ["n", 1, "At"]];

/** İki konum arasındaki farkı taş kimliklerini koruyarak uygular (PieceTracker.swift). */
export class Tracker {
  pieces = [];
  nextID = 0;
  constructor(board) { this.sync(board); }
  live(square) { return this.pieces.find((p) => !p.isCaptured && p.square === square); }

  sync(board) {
    const current = Array(64).fill(".");
    for (const p of this.pieces) if (!p.isCaptured) current[p.square] = p.piece;
    if (current.join("") === board) return false;
    const open = new Map();
    for (let s = 0; s < 64; s++) if (board[s] !== ".") open.set(s, board[s]);
    const placed = [];
    let free = [];
    // 1. Yerinde duranlar
    for (const p of this.pieces) {
      if (p.isCaptured) continue;
      if (open.get(p.square) === p.piece) { open.delete(p.square); placed.push({ ...p, hasMoved: false }); } else free.push({ ...p, hasMoved: false });
    }
    // 2. Aynı taşın en yakın yeni karesi, 3. terfi (veya terfinin geri alınması)
    const pair = (fits) => {
      const pairs = [];
      for (const p of free) for (const [s, target] of open) {
        if (fits(p, s, target)) pairs.push([(file(p.square) - file(s)) ** 2 + (rank(p.square) - rank(s)) ** 2, p.id, s]);
      }
      pairs.sort((a, b) => a[0] - b[0] || a[1] - b[1] || a[2] - b[2]);
      for (const [, id, s] of pairs) {
        const p = free.find((q) => q.id === id);
        if (!p || !open.has(s)) continue;
        free = free.filter((q) => q !== p);
        placed.push({ ...p, piece: open.get(s), square: s, hasMoved: true });
        open.delete(s);
      }
    };
    const isPromotion = (from, pawn, to, piece) => pawn.toLowerCase() === "p" && !"pk".includes(piece.toLowerCase())
      && (pawn < "a") === (piece < "a") && rank(from) === (pawn < "a" ? 6 : 1) && rank(to) === (pawn < "a" ? 7 : 0) && Math.abs(file(from) - file(to)) <= 1;
    pair((p, s, target) => p.piece === target);
    pair((p, s, target) => isPromotion(p.square, p.piece, s, target) || isPromotion(s, target, p.square, p.piece));
    // 4. Geri alınan hamlede, az önce alınan taş kaldığı yerden geri gelir
    for (const ghost of this.pieces) {
      if (!ghost.isCaptured || open.get(ghost.square) !== ghost.piece) continue;
      open.delete(ghost.square);
      placed.push({ ...ghost, isCaptured: false, hasMoved: false });
    }
    // 5. Kalanlar: alınanlar solar, yeniler belirir
    for (const p of free) placed.push({ ...p, isCaptured: true });
    for (const s of [...open.keys()].sort((a, b) => a - b)) placed.push({ id: this.nextID++, piece: open.get(s), square: s, isCaptured: false, hasMoved: false });
    this.pieces = placed.sort((a, b) => a.id - b.id);
    return true;
  }
}

function arrowPath(from, to, square) {
  const dx = to[0] - from[0], dy = to[1] - from[1], distance = Math.hypot(dx, dy);
  if (distance <= 1) return "";
  const ux = dx / distance, uy = dy / distance, start = square * 0.24;
  const length = Math.max(0, distance - start - square * 0.08), head = Math.min(square * 0.4, length), neck = length - head;
  const at = (along, side) => `${from[0] + ux * (start + along) - uy * side} ${from[1] + uy * (start + along) + ux * side}`;
  return `M${[at(0, square * 0.045), at(neck + head * 0.14, square * 0.085), at(neck, square * 0.24), at(length, 0),
    at(neck, -square * 0.24), at(neck + head * 0.14, -square * 0.085), at(0, -square * 0.045)].join("L")}Z`;
}

const make = (name, parent) => { const el = document.createElement("div"); el.className = name; parent?.append(el); return el; };

export class Board {
  drag = null;
  press = null;
  annotations = [];
  draft = null;
  cursor = null;
  picked = 0;

  /** `act(komut, alanlar)`: oyuna iletir. `art`: taş ve doku kaynağı */
  constructor(act, art) {
    this.act = act;
    this.art = art;
    this.el = make("board");
    this.el.tabIndex = 0;
    this.labels = make("labels", this.el);
    this.field = make("field", this.el);
    this.surface = document.createElement("canvas");
    this.surface.className = "surface";
    this.field.append(this.surface);
    this.marks = make("marks", this.field);
    this.hoverMark = make("hover", this.field);
    this.pieces = make("pieces", this.field);
    this.arrows = make("arrows", this.field);
    this.badge = make("badge-spot", this.field);
    this.cells = make("cells", this.field);
    this.picker = make("picker-spot", this.field);
    this.slots = new Map();
    this.makeCells();
    this.listen();
  }

  // MARK: Ölçüler

  column(s) { return this.bottom === "w" ? file(s) : 7 - file(s); }
  row(s) { return this.bottom === "w" ? 7 - rank(s) : rank(s); }
  center(s) { return [(this.column(s) + 0.5) * this.square, (this.row(s) + 0.5) * this.square]; }
  squareAt([x, y]) {
    const column = Math.floor(x / this.square), row = Math.floor(y / this.square);
    if (column < 0 || column > 7 || row < 0 || row > 7) return null;
    return this.bottom === "w" ? (7 - row) * 8 + column : row * 8 + 7 - column;
  }

  // MARK: Çizim

  update(store, settings, size) {
    const isResized = this.size !== size || this.hasLabels !== settings.coordinates;
    const isFlipped = this.bottom !== store.bottom;
    this.store = store;
    this.settings = settings;
    this.bottom = store.bottom;
    if (isResized) {
      this.size = size;
      this.hasLabels = settings.coordinates;
      const wanted = size * (settings.coordinates ? 0.046 : 0.026), ratio = devicePixelRatio || 1;
      this.square = Math.max(1, Math.floor(((size - 2 * wanted) / 8) * ratio) / ratio);
      this.margin = (size - this.square * 8) / 2;
      this.el.style.cssText = `--size:${size}px;--square:${this.square}px;--margin:${this.margin}px`;
    }
    if (isResized || isFlipped) this.drawLabels();
    if (isResized || this.theme !== settings.theme) {
      this.theme = settings.theme;
      this.art.paint(this.surface, settings.theme, Math.round(this.square * 8 * (devicePixelRatio || 1)));
    }
    this.el.classList.toggle("past", !store.live);
    this.el.classList.toggle("still", isResized);

    this.tracker ??= new Tracker(store.board);
    if (this.tracker.sync(store.board)) {
      this.annotations = [];
      this.draft = null;
      if (this.drag && this.tracker.live(this.drag.from)?.id !== this.drag.id) this.endDrag();
    }
    if (!store.promotion) this.picked = 0;
    this.drawPieces(isFlipped && !isResized ? "flip" : null);
    this.drawMarks();
    this.drawArrows();
    this.drawBadge();
    this.drawPicker();
    this.describeCells();
  }

  drawLabels() {
    const { margin, square, size } = this;
    let html = "";
    if (this.hasLabels) for (let i = 0; i < 8; i++) {
      const letter = "abcdefgh"[this.bottom === "w" ? i : 7 - i], number = this.bottom === "w" ? 8 - i : i + 1;
      html += `<b style="left:${margin + (i + 0.5) * square}px;top:${size - margin * 0.46}px">${letter}</b>`
        + `<b style="left:${margin * 0.46}px;top:${margin + (i + 0.5) * square}px">${number}</b>`;
    }
    this.labels.innerHTML = html;
  }

  spot(p) {
    if (this.drag?.id === p.id) return this.drag.at;
    // Terfi seçilirken piyon son yatayda bekler.
    if (this.store.promotion && !p.isCaptured && p.square === this.store.promotion[0]) return this.center(this.store.promotion[1]);
    return this.center(p.square);
  }

  drawPieces(motion) {
    const { store, square, slots } = this;
    const seen = new Set();
    for (const p of this.tracker.pieces) {
      seen.add(p.id);
      let slot = slots.get(p.id);
      if (!slot) {
        slot = { el: make("piece appearing", this.pieces) };
        slot.tilt = make("tilt", slot.el);
        slot.image = new Image();
        slot.image.draggable = false;
        slot.image.alt = "";
        slot.tilt.append(slot.image);
        slots.set(p.id, slot);
      }
      const source = this.art.piece(this.settings.pieces, p.piece);
      if (slot.source !== source) slot.image.src = slot.source = source;
      const isLifted = this.drag?.id === p.id;
      const isHidden = p.isCaptured || (store.promotion && p.square === store.promotion[1]);
      slot.el.className = `piece${isLifted ? " lifted" : ""}${isLifted && this.drag.isTouch ? " touched" : ""}${p.isCaptured ? " captured" : isHidden ? " hidden" : ""}`
        + `${!p.isCaptured && store.ending?.fallen === p.square ? " fallen" : ""}${motion ? ` ${motion}` : ""}`;
      slot.el.style.zIndex = isLifted ? 3 : p.isCaptured ? 0 : p.hasMoved ? 2 : 1;
      const [x, y] = this.spot(p);
      slot.el.style.transform = `translate(${x - square / 2}px,${y - square / 2}px)`;
    }
    for (const [id, slot] of slots) if (!seen.has(id)) { slot.el.remove(); slots.delete(id); }

    // Ön hamlenin gölgesi
    const { premove } = store;
    const letter = premove && store.board[premove[0]];
    if (letter && letter !== ".") {
      this.ghost ??= new Image();
      this.ghost.className = "ghost";
      const [x, y] = this.center(premove[1]);
      this.ghost.src = this.art.piece(this.settings.pieces, letter);
      this.ghost.style.transform = `translate(${x - square / 2}px,${y - square / 2}px)`;
      this.pieces.append(this.ghost);
    } else this.ghost?.remove();
  }

  put(name, s) { return `<i class="${name}" style="left:${this.column(s) * this.square}px;top:${this.row(s) * this.square}px"></i>`; }

  drawMarks() {
    const { store } = this;
    let html = "";
    if (store.last) html += this.put("last-from", store.last[0]) + this.put("last-to", store.last[1]);
    if (store.hint) html += store.hint.map((s) => this.put("hint", s)).join("");
    if (store.premove) html += store.premove.map((s) => this.put("premove", s)).join("");
    if (store.selected != null) html += this.put("selected", store.selected);
    if (store.check != null) html += this.put("check", store.check);
    if (this.settings.targets) for (const s of store.targets) {
      const isPawnTake = store.selected != null && store.board[store.selected].toLowerCase() === "p" && file(store.selected) !== file(s);
      html += this.put(store.board[s] !== "." || isPawnTake ? "take" : "target", s);
    }
    for (const a of this.annotations) if (a.from === a.to) html += this.put("ring", a.from);
    if (this.draft && this.draft.from === this.draft.to) html += this.put("ring draft", this.draft.from);
    if (this.cursor != null) html += this.put("cursor", this.cursor);
    if (html !== this.markHTML) this.marks.innerHTML = this.markHTML = html;
  }

  drawArrows() {
    const { square, store } = this, arrow = (from, to, name) => `<path class="${name}" d="${arrowPath(this.center(from), this.center(to), square)}"/>`;
    let html = this.annotations.filter((a) => a.from !== a.to).map((a) => arrow(a.from, a.to, "note")).join("");
    if (this.draft && this.draft.from !== this.draft.to) html += arrow(this.draft.from, this.draft.to, "note draft");
    if (store.hint) {
      const [a, b] = store.hint.map((s) => this.center(s));
      // Kaynaktan hedefe doğru uzayarak belirir.
      const reach = Math.hypot(b[0] - a[0], b[1] - a[1]) + square;
      html += `<clipPath id="uzanan"><circle class="reach" cx="${a[0]}" cy="${a[1]}" r="${reach}" style="transform-origin:${a[0]}px ${a[1]}px"/></clipPath>`
        + `<g clip-path="url(#uzanan)">${arrow(store.hint[0], store.hint[1], "help")}</g>`;
    }
    if (html === this.arrowHTML) return;
    this.arrowHTML = html;
    this.arrows.innerHTML = html ? `<svg viewBox="0 0 ${square * 8} ${square * 8}">${html}</svg>` : "";
  }

  drawBadge() {
    const { badge } = this.store;
    let html = "";
    if (badge) {
      const [x, y] = this.center(badge.square);
      html = `<span class="badge q-${badge.quality}" style="left:${x + this.square * 0.36}px;top:${y - this.square * 0.36}px">${this.art.qualities[badge.quality].symbol}</span>`;
    }
    const key = badge ? `${badge.ply}${badge.quality}${html}` : "";
    if (key !== this.badgeKey) { this.badgeKey = key; this.badge.innerHTML = html; }
  }

  drawPicker() {
    const { promotion } = this.store;
    const key = promotion ? `${promotion}${this.picked}${this.size}${this.bottom}` : "";
    if (key === this.pickerKey) return;
    const isNew = !this.pickerKey;
    this.pickerKey = key;
    if (!promotion) { this.picker.innerHTML = ""; return; }
    // Vezir her zaman terfi karesinin üstünde durur.
    const opensDown = this.row(promotion[1]) === 0;
    const order = opensDown ? promotions : [...promotions].reverse();
    const isWhite = rank(promotion[1]) === 7;
    this.picker.innerHTML = `<div class="shade"></div><div class="picker ${opensDown ? "down" : "up"}${isNew ? " opening" : ""}" role="dialog" aria-label="Terfi seçimi" style="left:${this.column(promotion[1]) * this.square}px">`
      + order.map(([letter, kind, name]) => `<button data-kind="${kind}" aria-label="${name}"${kind === promotions[this.picked][1] ? ' class="picked"' : ""}><img alt="" draggable="false" src="${this.art.piece(this.settings.pieces, isWhite ? letter.toUpperCase() : letter)}"></button>`).join("") + "</div>";
  }

  // MARK: Ekran okuyucu

  makeCells() {
    this.cells.setAttribute("role", "group");
    this.cells.setAttribute("aria-label", "Satranç tahtası");
    this.cellButtons = Array.from({ length: 64 }, (_, i) => {
      const cell = document.createElement("button");
      cell.tabIndex = -1;
      // Parmak ve fare tahtanın kendi girdisinden geçer; bu yalnız ekran okuyucunun tıklamasıdır.
      cell.onclick = (event) => { if (event.detail === 0) this.act("tap", { square: this.squareAt([(i % 8 + 0.5) * this.square, ((i >> 3) + 0.5) * this.square]) }); };
      this.cells.append(cell);
      return cell;
    });
  }

  describeCells() {
    const { store } = this;
    this.cellButtons.forEach((cell, i) => {
      const s = this.bottom === "w" ? (7 - (i >> 3)) * 8 + (i % 8) : (i >> 3) * 8 + 7 - (i % 8), letter = store.board[s];
      const parts = [squareName(s), letter === "." ? "boş" : pieceName(letter)];
      if (store.selected === s) parts.push("seçili");
      if (store.targets.includes(s)) parts.push(letter === "." ? "gidilebilir" : "alınabilir");
      if (store.check === s) parts.push("şah altında");
      if (store.last?.[1] === s) parts.push("son hamle");
      if (store.hint?.includes(s)) parts.push("ipucu");
      const label = parts.join(", ");
      if (cell.label !== label) cell.setAttribute("aria-label", (cell.label = label));
    });
  }

  // MARK: Girdi

  point(event) {
    const box = this.field.getBoundingClientRect();
    return [event.clientX - box.left, event.clientY - box.top];
  }

  listen() {
    const { field } = this;
    field.addEventListener("contextmenu", (event) => event.preventDefault());
    field.addEventListener("pointerdown", (event) => {
      if (event.target.closest(".picker") || !this.store) return;
      if (this.press && event.pointerId !== this.press.pointer) return;
      if (this.store.promotion) { this.act("cancelPromotion"); return; }
      field.setPointerCapture(event.pointerId);
      const at = this.point(event), square = this.squareAt(at);
      if (event.button === 2 || (event.button === 0 && event.ctrlKey)) {
        if (this.drag) return this.endDrag();
        this.press = null;
        this.draft = square == null ? null : { from: square, to: square };
        this.drawMarks();
        return;
      }
      if (event.button !== 0) return;
      this.annotations = [];
      this.cursor = null;
      this.press = square == null ? null : { square, at, pointer: event.pointerId };
      this.drawMarks();
      this.drawArrows();
    });
    field.addEventListener("pointermove", (event) => {
      const at = this.point(event);
      if (this.draft) {
        const to = this.squareAt(at);
        if (to != null && to !== this.draft.to) { this.draft.to = to; this.drawMarks(); this.drawArrows(); }
        return;
      }
      if (!this.press) return this.showPointer(at);
      if (event.pointerId !== this.press.pointer) return;
      const isTouch = event.pointerType !== "mouse";
      if (!this.drag) {
        const { square } = this.press, start = this.press.at;
        if (Math.hypot(at[0] - start[0], at[1] - start[1]) <= (isTouch ? 6 : 3)) return;
        const piece = this.tracker.live(square);
        if (!piece || this.store.promotion || !this.store.movable.includes(square)) return;
        this.drag = { id: piece.id, from: square, at, isTouch };
        this.act("beginDrag", { square });
        if (!this.drag) return;
      }
      this.drag.at = at;
      const slot = this.slots.get(this.drag.id);
      if (slot) slot.el.style.transform = `translate(${at[0] - this.square / 2}px,${at[1] - this.square / 2}px)`;
      this.hover(this.squareAt(at));
    });
    field.addEventListener("pointerup", (event) => {
      if (this.draft) {
        const { from, to } = this.draft, at = this.annotations.findIndex((a) => a.from === from && a.to === to);
        if (at < 0) this.annotations.push(this.draft); else this.annotations.splice(at, 1);
        this.draft = null;
        this.drawMarks();
        this.drawArrows();
        return;
      }
      const { press } = this;
      if (!press || event.pointerId !== press.pointer) return;
      this.press = null;
      const target = this.squareAt(this.point(event));
      if (!this.drag) { if (target === press.square) this.act("tap", { square: target }); return; }
      const isAccepted = target != null && target !== this.drag.from && this.act("drop", { square: this.drag.from, other: target }).ok;
      // Taş parmağın altından hedefe oturur, başlangıç karesine dönmez.
      this.drag = null;
      this.hover(null);
      this.drawPieces(isAccepted ? "settling" : "returning");
    });
    field.addEventListener("pointercancel", () => { this.draft = null; this.press = null; if (this.drag) this.endDrag(); });
    this.picker.addEventListener("click", (event) => {
      const kind = event.target.closest("button")?.dataset.kind;
      if (kind) this.act("promote", { number: Number(kind) });
    });
    this.el.addEventListener("keydown", (event) => {
      if (event.metaKey || event.ctrlKey || event.altKey || event.shiftKey || event.target !== this.el) return;
      if (this.key(event.key)) { event.preventDefault(); event.stopPropagation(); }
    });
    this.el.addEventListener("blur", () => { this.cursor = null; if (this.store) this.drawMarks(); });
  }

  showPointer(at) {
    const s = this.squareAt(at);
    this.field.style.cursor = s == null ? "" : this.store.targets.includes(s) ? "pointer" : this.store.movable.includes(s) ? "grab" : "";
  }

  hover(s) {
    if (s === this.drag?.from) s = null;
    if (s == null) { this.hoverMark.className = "hover"; return; }
    this.hoverMark.className = `hover shown${this.store.targets.includes(s) ? " legal" : ""}`;
    this.hoverMark.style.transform = `translate(${this.column(s) * this.square}px,${this.row(s) * this.square}px)`;
  }

  endDrag() {
    this.press = null;
    this.drag = null;
    this.hover(null);
    this.drawPieces("returning");
  }

  // MARK: Klavye

  key(key) {
    const { store } = this;
    const arrow = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] }[key];
    if (arrow) {
      const [dx, dy] = arrow;
      if (store.promotion) {
        const step = dx + (this.row(store.promotion[1]) === 0 ? dy : -dy);
        this.picked = (this.picked + step + 4) % 4;
        this.drawPicker();
      } else if (this.cursor != null) {
        this.cursor = this.squareAt([(this.column(this.cursor) + dx + 0.5) * this.square, (this.row(this.cursor) + dy + 0.5) * this.square]) ?? this.cursor;
      } else if (dy === 0) return false; // imleç yokken ←/→ zaman makinesinindir
      else this.cursor = store.selected ?? store.board.indexOf(store.player === "w" ? "K" : "k");
      this.drawMarks();
      return true;
    }
    if (key === "Enter" || key === " ") {
      if (store.promotion) { this.act("promote", { number: promotions[this.picked][1] }); return true; }
      if (this.cursor == null) return false;
      this.act("tap", { square: this.cursor });
      return true;
    }
    if (key === "Escape") {
      if (store.promotion) { this.act("cancelPromotion"); return true; }
      if (store.selected == null && !store.premove && this.cursor == null && !this.annotations.length) return false;
      this.cursor = null;
      this.annotations = [];
      this.act("clearSelection");
      return true;
    }
    return false;
  }
}
