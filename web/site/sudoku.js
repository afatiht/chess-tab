// Sudoku ekranlarının parçaları (Mac'teki Sudoku/ dosyalarının karşılığı). Rakamlar ve metinler Swift'ten (`state.sudoku`) hazır gelir.
import { Avatar, BigButton, Button, Figure, Icon, IconButton, Row } from "./parts.js";
import { h } from "./view.js";

/** "4:05", bir saati geçince "1:04:05" */
export function clock(seconds) {
  const s = Math.max(0, Math.floor(seconds)), two = (n) => String(n).padStart(2, "0");
  return s >= 3600 ? `${Math.floor(s / 3600)}:${two(Math.floor(s / 60) % 60)}:${two(s % 60)}` : `${Math.floor(s / 60)}:${two(s % 60)}`;
}

/** Görüntü alındıktan sonra geçen süre de sayılır; oyuncu iki dakika dokunmazsa saat bekler. */
export function timeOf(view, receivedAt) {
  const since = Math.max(0, (Date.now() - receivedAt) / 1000);
  return { seconds: view.elapsed + Math.min(view.idle, since), isWaiting: !view.solved && since >= view.idle };
}

// MARK: Ölçüler

const heights = {
  roomy: { header: 48, pad: 58, actions: 54, info: 92, gap: 8 },
  compact: { header: 44, pad: 52, actions: 50, info: 76, gap: 6 },
  snug: { header: 42, pad: 46, actions: 48, info: 66, gap: 5 },
  tiny: { header: 40, pad: 42, actions: 46, info: 66, gap: 4 },
};
/** Tablo kalan yeri doldurur; süre ve ipucu kartı en az `info` kadar yer bulur. */
export function measure(width, height) {
  if (width > height * 1.05) {
    const side = Math.min(420, Math.max(270, width * 0.36)), size = Math.floor(Math.min(height, width - side - 14));
    const name = height > 560 ? "roomy" : height > 350 ? "compact" : "snug";
    return { isWide: true, size, name, side: Math.min(420, width - size - 14), rows: heights[name] };
  }
  let best;
  for (const [name, rows] of Object.entries(heights)) {
    const size = Math.floor(Math.min(width, height - rows.header - rows.pad - rows.actions - rows.info - rows.gap * 4));
    best = { isWide: false, size, name, rows };
    if (size >= width * 0.93) break;
  }
  best.size = Math.max(200, best.size);
  return best;
}

// MARK: Tablo

const peers = Array.from({ length: 81 }, (_, cell) => {
  const row = Math.floor(cell / 9), column = cell % 9, all = new Set();
  for (let i = 0; i < 9; i++) {
    all.add(row * 9 + i).add(i * 9 + column);
    all.add((row - (row % 3) + Math.floor(i / 3)) * 9 + column - (column % 3) + (i % 3));
  }
  all.delete(cell);
  return all;
});
const has = (notes, digit) => (notes & (1 << digit)) !== 0;

function cellLabel(view, at, isWrong) {
  const digit = Number(view.entries[at]), noted = [1, 2, 3, 4, 5, 6, 7, 8, 9].filter((n) => has(view.notes[at], n));
  const content = digit ? (view.givens[at] !== "0" ? `${digit}, verilmiş` : String(digit)) : noted.length ? `boş, notlar: ${noted.join(", ")}` : "boş";
  return [`${Math.floor(at / 9) + 1}. satır, ${(at % 9) + 1}. sütun, ${content}`, isWrong && "yanlış", view.hint?.cell === at && "ipucu burada"].filter(Boolean).join(", ");
}

/** Çerçevesi satranç tahtasınınkiyle aynıdır; kutular tam piksele oturur. */
function Grid({ view, size, select }) {
  const cell = Math.max(1, Math.floor((size - 2 * size * 0.026) / 9)), margin = (size - cell * 9) / 2;
  const { selected, hint } = view, digit = selected != null ? Number(view.entries[selected]) : 0;
  const wrong = new Set(view.wrong), related = new Set(hint?.cells ?? []);
  const cells = Array.from({ length: 81 }, (_, at) => {
    const value = Number(view.entries[at]), isWrong = wrong.has(at), isChosen = at === selected, isHinted = at === hint?.cell;
    const tone = isChosen ? "chosen" : isWrong ? "wrong" : isHinted ? "hint" : related.has(at) ? "related"
      : digit && value === digit ? "same" : selected != null && peers[selected].has(at) ? "peer" : "plain";
    return h("button", {
      key: at, "data-at": at, type: "button", tabindex: at === (selected ?? 0) ? "0" : "-1",
      class: `cell bg-${tone}${view.givens[at] !== "0" ? " given" : ""}${isWrong ? " bad" : ""}${isChosen ? " chosen" : ""}${isHinted ? " hinted" : ""}`,
      "aria-label": cellLabel(view, at, isWrong), "aria-pressed": String(isChosen), onclick: () => select(at),
    }, value ? String(value) : view.notes[at] ? h("span", { class: "notes" },
      [1, 2, 3, 4, 5, 6, 7, 8, 9].map((n) => h("i", { class: n === digit ? "echo" : "" }, has(view.notes[at], n) ? String(n) : ""))) : null);
  });
  const lines = [1, 2, 3, 4, 5, 6, 7, 8].flatMap((i) => {
    const kind = i % 3 ? "" : " thick";
    return [h("i", { key: `v${i}`, class: `sudoku-line v${kind}`, style: `left:${i * cell}px` }), h("i", { key: `h${i}`, class: `sudoku-line h${kind}`, style: `top:${i * cell}px` })];
  });
  return h("div", { class: "board sudoku-board", key: "grid", style: `--size:${size}px;--cell:${cell}px;--margin:${margin}px` },
    h("div", { class: "sudoku-paper", role: "group", "aria-label": "Sudoku tablosu" }, cells, lines));
}

// MARK: Süre, sayaçlar ve ipucu

function Info({ view, time, showsMistakes, on }) {
  const { hint } = view;
  if (hint) return h("section", { class: "card info hint-card", key: "hint", "aria-live": "polite" },
    h("header", null, Icon({ name: hint.kind === "fix" ? "warning" : "bulb.fill", class: "accent" }), h("h2", null, hint.title),
      IconButton({ icon: "x", label: "İpucunu kapat", onclick: on.dismissHint })),
    h("p", null, hint.text), h("small", null, hint.next));
  return h("section", { class: "card info", key: "summary" },
    h("div", { class: "figures" }, Figure({ value: clock(time.seconds), caption: time.isWaiting ? "saat duruyor" : "süre" }), Figure({ value: view.empty, caption: "boş kutu" }),
      showsMistakes && Figure({ value: view.mistakes, caption: "hata" }), Figure({ value: view.hints, caption: "ipucu" })),
    h("p", { class: `tip${view.full && !view.solved ? " warning" : ""}` }, view.tip));
}

// MARK: Rakamlar ve eylemler

function Pad({ view, enter }) {
  const noted = view.noting && view.selected != null ? view.notes[view.selected] : 0;
  return h("div", { class: `line pad${view.noting ? " noting" : ""}`, key: "pad", role: "group", "aria-label": view.noting ? "Rakamlar, not kipi" : "Rakamlar" },
    [1, 2, 3, 4, 5, 6, 7, 8, 9].map((digit) => {
      const left = view.remaining[digit - 1], isNoted = has(noted, digit);
      return h("button", {
        key: digit, type: "button", class: `${isNoted ? "noted" : ""}${left === 0 && !view.noting ? " done" : ""}`, disabled: view.solved,
        "aria-label": left > 0 ? `${digit}, ${left} tane kaldı` : `${digit}, tamamlandı`, "aria-pressed": view.noting ? String(isNoted) : null, onclick: () => enter(digit),
      }, h("b", null, String(digit)), h("small", null, left > 0 ? String(left) : "✓"));
    }));
}

function Actions({ view, on }) {
  const button = (label, icon, onclick, more) => Button({ label, icon, onclick, stacked: true, ...more });
  const menu = button("Menü", "menu", on.menu);
  if (view.solved) return [button("Yeni bulmaca", "plus", on.next, { prominent: true, title: "Aynı düzeyde yeni bir bulmaca" }), button("Düzey seç", "sliders", on.choose), button("Satranç", "board", on.chess), menu];
  return [button("Geri al", "undo", on.undo, { disabled: !view.canUndo }), button("Sil", "eraser", on.erase, { disabled: !view.canErase }),
    button("Not", "pencil", on.notes, { prominent: view.noting, title: view.noting ? "Not kipini kapat" : "Rakamları küçük not olarak yaz" }),
    button(view.hint ? (view.hint.kind === "fix" ? "Sil" : "Yerleştir") : "İpucu", "bulb", on.hint, { prominent: Boolean(view.hint), title: view.hint ? "İpucunu uygula" : "Sıradaki adımı gerekçesiyle göster" }), menu];
}

function SolvedCard({ view, level, time, showsMistakes, on }) {
  return h("div", { class: "result", key: "result", onclick: (event) => { if (event.target === event.currentTarget) on.hideCard(); } },
    h("div", { class: "result-card", role: "dialog", "aria-label": "Çözdün!" },
      IconButton({ icon: "x", label: "Tabloya bak", onclick: on.hideCard }), h("h1", null, "Çözdün!"), h("p", null, view.note),
      h("div", { class: "figures" }, Figure({ value: clock(time.seconds), caption: "süre" }), showsMistakes && Figure({ value: view.mistakes, caption: "hata" }), Figure({ value: view.hints, caption: "ipucu" })),
      BigButton({ label: `Yeni bulmaca: ${level.name}`, onclick: on.next }), Row({}, Button({ label: "Düzey seç", onclick: on.choose }))));
}

// MARK: Masa

const vars = (rows) => Object.entries(rows).map(([k, v]) => `--${k}:${v}px`).join(";");

/** `on`: oyuncunun yapabildikleri; `time`: `timeOf`un verdiği süre; `banner`: masanın üstündeki uyarılar. */
export function SudokuTable({ view, catalog, layout, time, showsMistakes, isCardHidden, on, banner }) {
  const { rows, isWide, size } = layout, level = catalog.sudoku.levels[view.level];
  const header = h("header", { class: "line header", key: "header" },
    Avatar({ colors: catalog.sudoku.colors, symbol: "grid", size: 38 }),
    h("div", { class: "identity" }, h("b", null, view.title), h("span", null, view.detail)),
    IconButton({ icon: "board", label: "Satranca geç", onclick: on.chess }));
  const grid = h("div", { class: "board-row", key: "board" }, h("div", { class: "board-host" }, Grid({ view, size, select: on.select }),
    view.solved && !isCardHidden && SolvedCard({ view, level, time, showsMistakes, on })));
  const lines = [header, !isWide && grid, Info({ view, time, showsMistakes, on }), Pad({ view, enter: on.enter }), h("div", { class: "line actions", key: "actions" }, Actions({ view, on }))];
  return h("main", { class: `table sudoku ${layout.name}${isWide ? " wide" : ""}`, key: "sudoku", style: `${vars(rows)};--board:${size}px;--side:${layout.side ?? 0}px;--bar:0px` },
    banner, isWide ? h("div", { class: "split", key: "split" }, grid, h("div", { class: "side" }, lines)) : lines);
}

// MARK: Bulmaca seçimi

export const DailyCard = ({ view, isSelected, select }) => h("button", { class: "entry", key: "daily", type: "button", role: "radio", "aria-checked": String(isSelected), onclick: select },
  Avatar({ colors: ["D9A441", "8C4A1F"], symbol: view.daily.solved ? "check" : "calendar", size: 44 }),
  h("span", null, h("b", null, "Günün sudokusu"), h("small", null, view.daily.detail)),
  view.daily.streak > 0 && h("em", { title: "Aralıksız çözdüğün gün sayısı" }, Icon({ name: "flame" }), `${view.daily.streak} gün`));

export const LevelCard = ({ level, number, record, isSelected, select }) => h("button", { class: `person level${isSelected ? " selected" : ""}`, key: number, type: "button", role: "radio", "aria-checked": String(isSelected), onclick: select },
  h("span", { class: "avatar level-badge", "aria-hidden": "true", style: `--size:44px;background:linear-gradient(135deg,#${level.colors[0]},#${level.colors[1]})` }, String(number + 1)),
  h("span", null, h("b", null, level.name), h("small", null, level.detail), h("small", { class: "record" }, record)));
