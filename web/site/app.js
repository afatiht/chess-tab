// Ekranlar. Görünen her şey Swift'ten gelen görüntüden (`state`) ve buradaki birkaç geçici durumdan (`ui`) çizilir.
import { Art, Sounds } from "./art.js";
import { Board } from "./board.js";
import { catalog, version } from "./catalog.js";
import { celebrate, TeaGlass } from "./effects.js";
import { Game } from "./game.js";
import { Avatar, BigButton, Button, Card, Field, Figure, Icon, IconButton, NickAvatar, Note, RivalAvatar, Row, signed, Title, Toggle } from "./parts.js";
import { GrowthCard, HistoryCard, RankAvatar, RankCard, RecordCard, RivalsCard } from "./stats.js";
import { clock, DailyCard, LevelCard, measure as measureSudoku, SudokuTable, timeOf } from "./sudoku.js";
import { h, render } from "./view.js";

let game, state, art, sounds;
const root = document.getElementById("app");
const act = (name, args) => game.do(name, args);

const ui = {
  screen: "game", duel: null, sheet: null, isEnding: false, isLeaving: false,
  opponent: null, color: localStorage.getItem("chesstab-renk") ?? "white",
  /** Kart anahtarı → "bekliyor", "açık", "kapandı" */
  card: { key: null, status: "" },
  copied: null, toast: null, isWelcoming: false,
  sync: { isEntering: false, text: "", isVisible: false, isEndingSync: false, message: null },
  nick: { draft: null, isTooShort: false },
  join: { isEntering: false, text: "", message: null },
  position: { isEntering: false, text: "", message: null, isConfirming: false },
  isResetting: false, canInstall: null,
  /** Defter: bakılan dönem (0: hepsi, boş: olağan), gösterilen geçmiş satırı, grafikte seçili maç */
  book: { span: null, rows: 8, pick: null, showsRanks: false },
  /** Sudoku: seçim ekranında işaretli bulmaca ("daily" ya da düzeyin sırası), çözüm kartı kapatılan bulmaca */
  sudoku: { choice: null, seen: null },
};
const set = (change) => { Object.assign(ui, change); draw(); };

// MARK: Gezinme

const depth = () => history.state?.depth ?? 0;
/** Açık duran oyunun masası: en alttaki ekran */
const tableScreen = () => (state.active === "sudoku" && state.sudoku.open ? "sudoku" : "game");
const kinds = { game: "chess", sudoku: "sudoku" };
/** Geçmiş en alta sarılırken varılacak masa. Bu sırada menü ayrıca geri gitmez; en alttaki kayıt varınca bu masayla yazılır. */
let unwinding = null;

/** Telefonun geri hareketi de çalışsın diye her ekran geçmişe yazılır. */
function go(screen, duel = null) {
  // Masada bulmaca yoksa önce biri seçilir.
  if (screen === "sudoku" && !state.sudoku.open) screen = "sudokuHome";
  if (screen === "newGame") {
    // Yeni oyun ekranı maçın durumunu gösterir; bulmacadaysak önce masaya döneriz.
    act("exitPuzzle");
    ui.opponent = null;
  }
  // Masaya oturulan oyun açık oyundur; sayfa bir dahaki sefere onunla açılır.
  if (kinds[screen] && kinds[screen] !== state.active) act("game", { text: kinds[screen] });
  if (screen === ui.screen && duel === ui.duel) return set({ sheet: null });
  if (kinds[screen]) {
    if (depth() > 0) { unwinding = screen; history.go(-depth()); } else history.replaceState({ screen, depth: 0 }, "");
  } else if (history.state?.isSheet) history.replaceState({ screen, duel, depth: depth() }, "");
  else history.pushState({ screen, duel, depth: depth() + 1 }, "");
  show(screen, duel);
}
function show(screen, duel = null) {
  Object.assign(ui, {
    screen, duel, sheet: null, isEnding: false, isLeaving: false, isWelcoming: false, isResetting: false,
    book: { ...ui.book, rows: 8, pick: null, showsRanks: false }, join: { isEntering: false, text: "", message: null }, nick: { draft: null, isTooShort: false },
    sudoku: { ...ui.sudoku, choice: null },
  });
  game.table = screen === "duel" ? duel : null;
  watch();
  scrollTo(0, 0);
  draw();
}
/** Menü de geçmişe yazılır: geri hareketi uygulamadan çıkmaz, menüyü kapatır. */
function openSheet(sheet) {
  history.pushState({ screen: ui.screen, duel: ui.duel, depth: depth() + 1, isSheet: true }, "");
  set({ sheet });
}
function closeSheet(steps = 1) {
  if (history.state?.isSheet && !unwinding) history.go(-steps);
  set({ sheet: null });
}
const back = () => (depth() > 0 ? history.back() : go(tableScreen()));
/** Sudokunun süresi yalnız tablosu göz önündeyken işler. */
let isAttending = null;
function attend() {
  const isOn = ui.screen === "sudoku" && !document.hidden;
  if (isOn !== isAttending) { isAttending = isOn; act("sudokuActive", { isOn }); }
}
const watch = () => { act("watch", { table: document.hidden ? null : game.table }); attend(); };

// MARK: Pano ve paylaşma

async function copy(text, key) {
  try { await navigator.clipboard.writeText(text); } catch {
    const area = document.createElement("textarea");
    area.value = text;
    document.body.append(area);
    area.select();
    document.execCommand("copy");
    area.remove();
  }
  set({ copied: key });
  clearTimeout(copy.timer);
  copy.timer = setTimeout(() => set({ copied: null }), 1600);
}
const CopyButton = ({ label, done = "Kopyalandı", id, text, stacked, disabled }) => Button({
  label: ui.copied === id ? done : label, icon: ui.copied === id ? "check" : "copy", stacked, disabled, onclick: () => copy(text(), id),
});
async function paste(done) { try { done((await navigator.clipboard.readText()).trim()); } catch { toast("Pano okunamadı. Alana basılı tutup yapıştır."); } }

function toast(text, action) {
  set({ toast: { text, action } });
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => set({ toast: null }), action ? 7000 : 3500);
}

/** Davete, telefonda dokununca masaya oturtan bağlantı eklenir. Kod `#`den sonradır; sunucuya gitmez. */
const invitation = (duel) => `${duel.invitation}\n\nYa da doğrudan buradan otur:\n${location.origin}${location.pathname}#davet=${duel.code}`;

// MARK: Ölçüler

const heights = {
  roomy: { header: 48, message: 44, taken: 22, coach: 42, detail: 82, strip: 36, scrub: 38, actions: 54, gap: 8 },
  compact: { header: 44, message: 38, taken: 19, coach: 36, detail: 68, strip: 32, scrub: 34, actions: 50, gap: 5 },
  snug: { header: 42, message: 36, taken: 18, coach: 34, detail: 50, strip: 30, scrub: 0, actions: 48, gap: 4 },
  tiny: { header: 40, message: 34, taken: 0, coach: 32, detail: 34, strip: 28, scrub: 0, actions: 46, gap: 4 },
};
/** Satırlar sabit yüksekliktedir; oyun sırasında hiçbir şey zıplamaz. Tahta kalan yeri doldurur. */
function measure() {
  const box = root.getBoundingClientRect(), style = getComputedStyle(root);
  const width = box.width - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
  const height = box.height - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom);
  if (ui.screen === "sudoku") return measureSudoku(width, height);
  const bar = state.settings.evalBar && ui.screen === "game" ? 14 : 0;
  const isDetailed = state.settings.coach && state.settings.detailed && ui.screen === "game";
  if (width > height * 1.05) {
    const side = Math.min(420, Math.max(270, width * 0.36)), size = Math.floor(Math.min(height, width - side - bar - 14));
    const isTall = height > 560, name = isTall ? "roomy" : height > 350 ? "compact" : "snug";
    return { isWide: true, isTall, size, name, bar, side: Math.min(420, width - size - bar - 14), rows: { ...heights[name], scrub: height > 290 ? heights[name].scrub || 32 : 0, coach: isTall ? 90 : isDetailed && height > 350 ? 58 : heights[name].coach } };
  }
  const usable = width - bar;
  let best;
  for (const [name, rows] of Object.entries(heights)) {
    const coach = isDetailed ? rows.detail : rows.coach;
    const lines = [rows.header, rows.message, rows.taken, rows.taken, coach, rows.strip, rows.scrub, rows.actions].filter(Boolean);
    const size = Math.floor(Math.min(usable, height - lines.reduce((a, b) => a + b) - rows.gap * lines.length));
    best = { isWide: false, isTall: false, size, name, bar, rows: { ...rows, coach } };
    if (size >= usable * 0.93) break;
  }
  best.size = Math.max(200, best.size);
  return best;
}

// MARK: Oyun ekranı

const boards = { game: null, duel: null };
let boardOwner = null;
const headerTea = new TeaGlass(34), waitingTea = new TeaGlass(72, 120), searchTea = new TeaGlass(34, 120);

/** Masalar arasında taşlar uçuşmasın diye her masanın tahtası ayrıdır. */
function boardFor(store) {
  const name = ui.screen === "duel" ? "duel" : "game";
  if (name === "duel" && boardOwner !== ui.duel) { boards.duel = null; boardOwner = ui.duel; }
  boards[name] ??= new Board(act, art);
  boards[name].update(store, state.settings, layout.size);
  return boards[name];
}
let layout;

const vars = (rows) => Object.entries(rows).map(([k, v]) => `--${k}:${v}px`).join(";");

function Table({ store, header, message, coach, actions, card, banner }) {
  const { rows, isWide } = layout;
  const board = boardFor(store);
  const isMatch = store.isMatch, isDuel = ui.screen === "duel";
  const boardRow = h("div", { class: "board-row", key: "board" },
    h("div", { class: "board-host" }, h("div", { node: board.el, key: board }),
      !store.live && h("button", { class: "past-tag", onclick: () => act("live"), "aria-label": "Canlı konuma dön" }, Icon({ name: "history" }), "Geçmişe bakıyorsun"),
      card),
    layout.bar > 0 && h("div", { class: "eval", role: "img", "aria-label": `Değerlendirme: ${store.evaluation}`, title: store.evaluation, style: isMatch ? null : "visibility:hidden" },
      h("i", { class: store.bottom === "w" ? "white" : "black", style: `transform:scaleY(${store.share})` })));
  const lines = [
    h("header", { class: "line header", key: "header" }, header),
    !isWide && h("div", { class: "spacer", key: "spacer" }),
    h("div", { class: "line message", key: "message", "aria-live": "polite" }, message),
    rows.taken > 0 && h("div", { class: "line taken", key: "top" }, Taken({ store, side: 0 }), h("em", null, store.opening ?? "")),
    !isWide && boardRow,
    rows.taken > 0 && h("div", { class: "line taken", key: "bottom" }, Taken({ store, side: 1 }),
      store.accuracy != null && h("span", { class: "accuracy", title: "Hamlelerinin en iyi hamlelere yakınlığı" }, `İsabet %${store.accuracy}`)),
    h("div", { class: `line coach${layout.isTall ? " tall" : ""}`, key: "coach" }, coach),
    Strip({ store }),
    rows.scrub > 0 && TimeMachine({ store }),
    h("div", { class: "line actions", key: "actions" }, actions),
  ];
  return h("main", { class: `table ${layout.name}${isWide ? " wide" : ""}${layout.isTall ? " tall" : ""}`, key: isDuel ? `duel${ui.duel}` : "game",
    style: `${vars(rows)};--board:${layout.size}px;--side:${layout.side ?? 0}px;--bar:${layout.bar}px` },
  banner, isWide ? h("div", { class: "split", key: "split" }, boardRow, h("div", { class: "side" }, lines)) : lines);
}

function Taken({ store, side }) {
  const letters = store.taken[side], lead = store.lead[side], color = (store.bottom === "w") === (side === 1) ? "Beyaz" : "Siyah";
  // Koyu temada siyah taşlar zeminde seçilmez; altlarına tahtanın açık karesinden bir şerit konur.
  return h("div", { class: `pieces-taken${color === "Beyaz" && letters ? " on-strip" : ""}`, role: "img", "aria-label": `${color} ${letters.length} taş aldı${lead > 0 ? `, ${lead} puan önde` : ""}` },
    letters && h("span", null, [...letters].map((letter) => h("img", { src: art.piece(state.settings.pieces, letter), alt: "" }))),
    lead > 0 && h("small", null, `+${lead}`));
}

function CoachLine({ store }) {
  const { coach } = store;
  if (!coach) return null;
  if (!coach.quality) return [Icon({ name: coach.icon, class: "accent" }), h("p", null, coach.text)];
  return [h("b", { class: `badge q-${coach.quality}` }, art.qualities[coach.quality].symbol), h("p", null, h("strong", null, `${coach.san} · ${coach.title}. `), coach.text)];
}

function Strip({ store }) {
  const chip = (ply) => {
    const index = ply - 1, quality = store.qualities[index], marked = quality && quality !== "good" && quality !== "book" ? art.qualities[quality] : null;
    return [store.numbers[index] && h("small", { key: `n${ply}` }, store.numbers[index]),
      h("button", { key: ply, class: store.ply === ply ? "current" : "", onclick: () => act("view", { number: ply }), "aria-label": [store.numbers[index], store.moves[index], marked?.title].filter(Boolean).join(" ") },
        store.moves[index], marked && h("b", { class: `t-${quality}` }, marked.symbol))];
  };
  return h("div", { class: "line strip", key: "strip", "aria-label": "Hamle listesi", ref: (el) => { el.onscroll = null; } },
    h("button", { key: 0, class: store.ply === 0 ? "current" : "", "aria-label": "Başlangıç konumu", onclick: () => act("view", { number: 0 }) }, Icon({ name: "home" })),
    store.moves.map((_, i) => chip(i + 1)),
    store.ending && h("strong", { key: "end" }, store.ending.winner === "" ? "½–½" : store.ending.winner === "w" ? "1–0" : "0–1"));
}

function TimeMachine({ store }) {
  const { count, ply } = store, inset = 1.5;
  const x = (at) => (count ? inset + ((100 - inset * 2) * at) / count : inset), y = (value) => 84 - 80 * Math.min(1, Math.max(0, value));
  const line = store.graph.length ? [[x(0), y(0.5)], ...store.graph.map(([at, value]) => [x(at), y(value)]), [x(count), y(store.graph.at(-1)[1])]] : [];
  const path = line.map(([a, b], i) => `${i ? "L" : "M"}${a.toFixed(2)} ${b.toFixed(2)}`).join("");
  return h("div", { class: "line scrub", key: "scrub" },
    IconButton({ icon: "previous", label: "Önceki hamle", disabled: ply === 0, onclick: () => act("back") }),
    h("div", { class: "track" },
      h("div", { class: "graph", html: path ? `<svg viewBox="0 0 100 100" preserveAspectRatio="none"><path class="area" d="${path}L${x(count)} 84L${x(0)} 84Z"/><path class="curve" d="${path}"/></svg>` : "" }),
      h("input", { type: "range", min: 0, max: Math.max(count, 1), step: 1, value: count ? ply : 1, disabled: count === 0, "aria-label": "Zaman makinesi", "aria-valuetext": `${ply}. hamle, toplam ${count}`,
        style: `--at:${count ? (100 * ply) / count : 100}%`, oninput: (event) => { const number = Number(event.target.value); if (number !== state[ui.screen === "duel" ? "duel" : "game"].store?.ply) act("view", { number }); } })),
    IconButton({ icon: "next", label: "Sonraki hamle", disabled: store.live, onclick: () => act("forward") }),
    h("button", { class: `live${store.live ? "" : " behind"}`, disabled: store.live, onclick: () => act("live"), "aria-label": store.live ? "Güncel konumdasın" : "Güncel konuma dön" }, h("i"), "Canlı"));
}

const MenuButton = () => Button({ label: "Menü", icon: "menu", stacked: true, onclick: () => openSheet("menu") });

function GameScreen() {
  const store = state.game, person = art.person(store.opponent);
  const isPuzzle = !store.isMatch;
  headerTea.update(store.thinking, art.theme(state.settings.theme).isDark);
  const header = [
    isPuzzle ? Avatar({ colors: ["D9A441", "8C4A1F"], symbol: "puzzle", size: 38 }) : Avatar({ colors: person.colors, symbol: person.symbol, size: 38 }),
    h("div", { class: "identity" }, h("b", null, isPuzzle ? store.puzzleTitle : person.name), h("span", null, isPuzzle ? store.puzzleGoal : `${person.title} · ${person.rating}`)),
    h("div", { class: `tea-spot${store.thinking ? " brewing" : ""}`, key: "tea", title: "Rakibin düşünüyor" }, h("canvas", { node: headerTea.el, key: "canvas" })),
    (state.hub.newsText || state.hub.turns > 0) && IconButton({ key: "duels", icon: "people", active: true, label: state.hub.newsText ?? "Gerçek rakibinle masada sıra sende", onclick: () => (state.hub.newsTable ? go("duel", state.hub.newsTable) : go("tables")) }),
    IconButton({ key: "sudoku", icon: "grid", label: "Sudoku’ya geç", onclick: () => go("sudoku") }),
    state.sync.key && h("button", { key: "sync", class: "icon-button sync-mark", "aria-label": syncLabel(), title: syncLabel(), onclick: () => go("settings") }, Icon({ name: "devices" }), h("b", { class: `sync-dot ${state.sync.status}` })),
  ];
  const message = isPuzzle
    ? h("p", { class: `puzzle ${store.puzzleStatus}`, key: store.puzzleStatus }, Icon({ name: { solving: "eye", wrong: "wrong", solved: "solved" }[store.puzzleStatus] }), store.status)
    : store.speech ? h("p", { class: "bubble", key: store.speech, "aria-label": `Rakibin diyor ki: ${store.speech}` }, h("span", null, store.speech)) : h("p", { class: "status", key: "status" }, store.status);
  const banner = [Notice(), Conflict(), InstallHint({ place: "game" })];
  return Table({ store, header, message, coach: CoachLine({ store }), actions: GameActions({ store }), banner, card: ResultCard({ store }) });
}

function GameActions({ store }) {
  const button = (label, icon, onclick, more) => Button({ label, icon, onclick, stacked: true, ...more });
  const hint = button("İpucu", "bulb", () => act("hint"), { disabled: !store.canHint });
  const flip = button("Çevir", "flip", () => act("flip"));
  if (!store.isMatch) return [
    store.puzzleStatus === "wrong" ? button("Tekrar dene", "restart", () => act("retryPuzzle"), { prominent: true }) : [button("Baştan", "restart", () => act("retryPuzzle"), { disabled: store.count === 0 }), hint],
    flip, button("Maça dön", "undo", () => act("exitPuzzle"), { prominent: store.puzzleStatus === "solved" }), MenuButton()];
  if (store.ending) return [button("Rövanş", "swap", () => act("rematch"), { prominent: true }), button("Yeni oyun", "plus", () => go("newGame")), flip, MenuButton()];
  if (ui.isEnding && store.count > 0) return [
    button("Terk et", "flag.fill", () => { ui.isEnding = false; act("resign"); }, { danger: true }),
    // Ortada: "Bitir"e çift dokunma yanlışlıkla terk ettirmesin.
    button("Vazgeç", "x", () => set({ isEnding: false })),
    button("Berabere", "equal", () => { ui.isEnding = false; act("offerDraw"); })];
  return [button("Geri al", "undo", () => act("undo"), { disabled: !store.canUndo }), hint,
    button("Bitir", "flag", () => set({ isEnding: true }), { disabled: store.count === 0 }), flip, MenuButton()];
}

/** Sonuç kartının ne zaman görüneceği: son hamlenin tahtada görülmesine izin verilir. */
function presentResult(isFirst) {
  const store = ui.screen === "duel" ? state.duel?.store : state.game;
  const key = store?.ending ? `${ui.duel ?? ""}|${ui.screen === "duel" ? state.duel.number : ""}|${store.count}|${store.ending.title}|${store.ending.reason}` : null;
  if (key === ui.card.key) return;
  ui.card = { key, status: isFirst ? "açık" : "bekliyor" };
  if (key && !isFirst) setTimeout(() => { if (ui.card.key === key && ui.card.status === "bekliyor") set({ card: { key, status: "açık" } }); }, 1100);
}

function CardFrame({ ending }, ...children) {
  const close = () => set({ card: { ...ui.card, status: "kapandı" } });
  return h("div", { class: "result", key: "result", onclick: (event) => { if (event.target === event.currentTarget) close(); } },
    h("div", { class: "result-card", role: "dialog", "aria-label": ending.title },
      IconButton({ icon: "x", label: "Tahtaya bak", onclick: close }), h("h1", null, ending.title), h("p", null, ending.reason), children));
}

function ResultCard({ store }) {
  if (ui.card.status !== "açık" || !store.ending || !store.live) return null;
  return CardFrame({ ending: store.ending },
    store.ending.note && h("p", { class: "remark" }, store.ending.note),
    h("div", { class: "figures" }, Figure({ value: Math.floor((store.count + 1) / 2), caption: "hamle" }),
      store.accuracy != null && Figure({ value: `%${store.accuracy}`, caption: "isabet" }),
      Figure({ value: state.stats.rating, caption: store.ending.change != null ? `puan (${signed(store.ending.change)})` : "puanın" })),
    BigButton({ label: `Rövanş: bu kez ${store.player === "w" ? "siyahla" : "beyazla"}`, onclick: () => act("rematch") }),
    Row({}, Button({ label: "Yeni oyun", onclick: () => go("newGame") }), Button({ label: "Gelişimin", onclick: () => go("stats") }), CopyButton({ label: "PGN", done: "Tamam", id: "card-pgn", text: () => act("pgn").text })));
}

// MARK: Gerçek rakip masası

function DuelScreen() {
  const duel = state.duel, { store } = duel;
  const header = [IconButton({ icon: "back", label: "Masalara dön", onclick: back }), RivalAvatar({ nick: duel.nick, size: 38, online: duel.online }),
    h("div", { class: "identity" }, h("b", null, duel.nick ?? "Boş sandalye"), h("span", null, duel.presence))];
  const leave = () => { act("leave"); if (depth() > 0) history.back(); else go("tables"); };
  let message;
  if (ui.isLeaving) message = h("div", { class: "ask", key: "leave" }, h("p", null, duel.leaving), Button({ label: "Vazgeç", onclick: () => set({ isLeaving: false }) }), Button({ label: "Kalk", danger: true, onclick: leave }));
  else if (duel.problem) message = h("p", { class: "status warning", key: "problem" }, duel.problem);
  // Laf öneriyi örtmesin: hamle yapmak öneriyi geri çevirir.
  else if (duel.drawOffer) message = h("div", { class: "ask", key: "draw" }, h("p", null, `${duel.nick ?? "Rakibin"} beraberlik öneriyor.`), Button({ label: "Oynayalım", onclick: () => act("duelAnswer", { isOn: false }) }), Button({ label: "Kabul", prominent: true, onclick: () => act("duelAnswer", { isOn: true }) }));
  else if (duel.remark) message = h("p", { class: "bubble", key: duel.remark, "aria-label": `Rakibin diyor ki: ${duel.remark}` }, h("span", null, duel.remark));
  else message = h("p", { class: "status", key: "status" }, duel.status);
  if (!duel.hasBoard) return WaitingRoom({ duel, header, message });

  const button = (label, icon, onclick, more) => Button({ label, icon, onclick, stacked: true, ...more });
  const isStuck = duel.rivalGone || Boolean(duel.problem);
  const remarks = button("Laf at", "chat", () => openSheet("remarks"), { disabled: isStuck });
  const rematch = button(duel.wantsRematch ? "Bekleniyor" : duel.rematchAsked ? "Kabul et" : "Rövanş", "swap", () => act("duelRematch"), { prominent: true, disabled: duel.wantsRematch });
  const actions = !duel.running ? [!isStuck && rematch, remarks]
    : ui.isEnding ? [button("Terk et", "flag.fill", () => { ui.isEnding = false; act("duelResign"); }, { danger: true }), button("Vazgeç", "x", () => set({ isEnding: false }))]
      : [remarks, button("Berabere", "equal", () => act("duelDraw"), { disabled: !duel.canOfferDraw }), button("Terk et", "flag", () => set({ isEnding: true }), { disabled: store.count === 0 })];
  const coach = h("div", { class: "score" }, NickAvatar({ nick: state.hub.nick, size: 26 }), h("b", null, state.hub.nick), h("span", null, `· ${duel.color}`), duel.score && h("small", null, duel.score));
  let card = null;
  if (ui.card.status === "açık" && store.ending && store.live) card = CardFrame({ ending: store.ending },
    h("div", { class: "figures" }, Figure({ value: duel.mine, caption: "sen" }), Figure({ value: duel.draws, caption: "berabere" }), Figure({ value: duel.rival, caption: "rakip" })),
    !duel.rivalGone && BigButton({ label: duel.wantsRematch ? "Cevap bekleniyor" : duel.rematchAsked ? "Rövanşı kabul et" : "Rövanş", disabled: duel.wantsRematch, onclick: () => act("duelRematch") }));
  return Table({ store, header, message, coach, card, actions: [actions, button("Menü", "menu", () => openSheet("duel"))] });
}

function WaitingRoom({ duel, header, message }) {
  waitingTea.update(!duel.problem, art.theme(state.settings.theme).isDark);
  return h("main", { class: "waiting", key: `waiting${duel.id}`, style: "--header:48px;--message:44px" },
    h("header", { class: "line header" }, header), h("div", { class: "line message", "aria-live": "polite" }, message),
    h("div", { class: "middle" },
      !duel.problem && h("canvas", { node: waitingTea.el, key: "tea" }),
      h("h1", null, duel.waitingTitle),
      duel.code && h("div", { class: "invite-code" }, duel.code),
      duel.code && Row({}, navigator.share && Button({ label: "Daveti gönder", icon: "share", prominent: true, onclick: () => navigator.share({ text: invitation(duel) }).catch(() => {}) }),
        CopyButton({ label: "Daveti kopyala", id: "invite", text: () => invitation(duel) }), CopyButton({ label: "Yalnız kodu", id: "code", text: () => duel.code })),
      duel.waitingNote && Note({}, duel.waitingNote)),
    h("footer", null, Button({ label: duel.problem ? "Masadan kalk" : "Vazgeç", onclick: () => set({ isLeaving: true }) })));
}

// MARK: Alt ekranlar

/** Başlık üstte, geri dönüş ayrıca başparmağın altında */
const Page = ({ title, footer, key, trailing }, ...children) => h("main", { class: "page", key: key ?? title },
  h("header", null, IconButton({ icon: "back", label: "Geri", onclick: back }), h("h1", null, title), trailing),
  h("div", { class: "scroll" }, h("div", { class: "column" }, children)),
  h("footer", null, h("button", { class: "back-button", "aria-label": "Oyuna dön", onclick: () => go(tableScreen()) }, Icon({ name: "back" })), footer ?? h("button", { class: "button", onclick: () => go(tableScreen()) }, "Oyuna dön")));

function EntryCard({ colors, symbol, title, detail, trailing, onclick }) {
  return h("button", { class: "entry", onclick }, Avatar({ colors, symbol, size: 38 }), h("span", null, h("b", null, title), h("small", null, detail)), trailing ?? Icon({ name: "open" }));
}

function NewGameScreen() {
  const { daily, hub, stats } = state, selected = ui.opponent ?? state.game.opponent;
  const start = () => {
    localStorage.setItem("chesstab-renk", ui.color);
    act("newGame", { number: catalog.people.findIndex((p) => p.id === selected), text: ui.color });
    navigator.storage?.persist?.();
    go("game");
  };
  const king = (letter) => h("img", { src: art.piece(state.settings.pieces, letter), alt: "" });
  const footer = h("div", { class: "start" },
    h("div", { class: "colors", role: "radiogroup", "aria-label": "Renk" }, [["white", "Beyaz", "Beyazla oyna, ilk hamle senin", king("K")], ["black", "Siyah", "Siyahla oyna, ilk hamle rakibin", king("k")],
      ["random", "Rastgele", "Rengi kura belirlesin", h("span", { class: "half" }, king("K"), king("k"))]].map(([id, label, title, image]) =>
      h("button", { key: id, class: ui.color === id ? "selected" : "", role: "radio", "aria-checked": String(ui.color === id), "aria-label": title, onclick: () => set({ color: id }) }, image, label))),
    state.abandonment && h("p", { class: "note warning" }, Icon({ name: "warning" }), state.abandonment === "loss" ? "Kaybettiğin oyunu bırakırsan yenilgi sayılacak." : "Rakibinle süren oyunun silinecek."),
    BigButton({ label: "Masaya otur", onclick: start }));
  return Page({ title: "Müdavimler", footer },
    Notice(), Conflict(), InstallHint({ place: "newGame" }),
    h("button", { class: "entry plain", key: "book", onclick: () => go("stats") }, RankAvatar({ size: 38 }),
      h("span", null, h("b", null, `${stats.rank} · ${stats.rating} puan`), h("small", null, "Gelişimin, geçmiş oyunların ve derecen")), Icon({ name: "open" })),
    EntryCard({ colors: ["2F7F86", "14464F"], symbol: "people", title: "Gerçek rakiple oyna", onclick: () => go("tables"),
      detail: hub.turns > 0 ? (hub.turns === 1 ? "Bir masada sıra sende" : `${hub.turns} masada sıra sende`) : hub.tables.length ? `${hub.tables.length} masan var` : "Arkadaşını davet et ya da rakip bul" }),
    EntryCard({ colors: ["D9A441", "8C4A1F"], symbol: daily.solved ? "check" : "puzzle", title: "Günün bulmacası", detail: daily.solved ? "Bugünkünü çözdün, yarın yenisi gelecek." : daily.goal,
      trailing: stats.puzzleStreak > 0 ? h("em", { title: "Aralıksız çözdüğün gün sayısı" }, Icon({ name: "flame" }), `${stats.puzzleStreak} gün`) : null, onclick: () => { act("dailyPuzzle"); go("game"); } }),
    h("button", { class: "entry plain", key: "sudoku", onclick: () => go("sudoku") }, Avatar({ colors: catalog.sudoku.colors, symbol: "grid", size: 38 }),
      h("span", null, h("b", null, "Sudoku"), h("small", null, state.sudoku.invitation)), Icon({ name: "open" })),
    h("div", { class: "people", role: "radiogroup", "aria-label": "Rakip" }, catalog.people.map((person) => {
      const isSelected = person.id === selected, wins = stats.beaten[person.id] ?? 0;
      return h("button", { key: person.id, class: `person${isSelected ? " selected" : ""}`, role: "radio", "aria-checked": String(isSelected), onclick: () => set({ opponent: person.id }) },
        Avatar({ colors: person.colors, symbol: person.symbol, size: 44 }),
        h("span", null, h("span", { class: "who" }, h("b", null, person.name), h("small", null, person.title), h("strong", null, String(person.rating))),
          h("span", { class: "bio" }, person.bio),
          h("span", { class: "tags" }, person.style, wins > 0 ? h("i", { class: "t-best" }, `${wins} kez yendin`) : person.id === stats.matched && h("i", { class: "accent" }, "Tam dengin"))));
    })));
}

// MARK: Sudoku

/** Görüntünün alındığı an; sudokunun saati buradan sayar. */
let receivedAt = Date.now();

function SudokuScreen() {
  const view = state.sudoku;
  const on = {
    select: (square) => act("sudokuSelect", { square }), enter: (number) => act("sudokuEnter", { number }), erase: () => act("sudokuErase"),
    undo: () => act("sudokuUndo"), notes: () => act("sudokuNotes", { isOn: !view.noting }), hint: () => act("sudokuHint"), dismissHint: () => act("sudokuDismissHint"),
    next: () => act("sudokuNew", { number: view.level }), choose: () => go("sudokuHome"), chess: () => go("game"), menu: () => openSheet("sudoku"),
    hideCard: () => set({ sudoku: { ...ui.sudoku, seen: view.givens } }),
  };
  const notice = view.notice && h("div", { class: "card notice", key: "notice", role: "status" }, Icon({ name: "warning", class: "warn" }), h("p", null, view.notice),
    IconButton({ icon: "x", label: "Uyarıyı kapat", onclick: () => act("dismissSudokuNotice") }));
  return SudokuTable({ view, catalog, layout, time: timeOf(view, receivedAt), showsMistakes: state.settings.sudokuChecks, isCardHidden: ui.sudoku.seen === view.givens, on, banner: notice });
}

function SudokuHomeScreen() {
  const view = state.sudoku, choice = ui.sudoku.choice ?? (view.daily.solved ? (view.open ? view.level : 0) : "daily");
  const choose = (value) => set({ sudoku: { ...ui.sudoku, choice: value } });
  // Seçilen bulmaca zaten masada, yarım duruyor.
  const isContinuing = choice === "daily" && view.daily.open;
  const start = () => {
    if (choice === "daily") act("sudokuDaily"); else act("sudokuNew", { number: choice });
    navigator.storage?.persist?.();
    go("sudoku");
  };
  const footer = h("div", { class: "start solo" },
    view.hasProgress && !isContinuing && h("p", { class: "note warning" }, Icon({ name: "warning" }), "Yarım kalan bulmacan silinecek."),
    BigButton({ label: isContinuing ? "Kaldığın yerden sür" : "Başla", onclick: start }));
  return Page({ title: "Sudoku", footer, trailing: view.summary && h("small", null, view.summary) },
    h("div", { class: "people", role: "radiogroup", "aria-label": "Bulmaca" },
      DailyCard({ view, isSelected: choice === "daily", select: () => choose("daily") }),
      catalog.sudoku.levels.map((level, number) => LevelCard({ level, number, record: view.records[number], isSelected: choice === number, select: () => choose(number) }))));
}

let bookCache = { key: null, view: null };
function StatsScreen() {
  const { stats } = state, { book } = ui, isShared = Boolean(state.sync.key), { people } = catalog;
  const key = `${stats.version}|${book.span}|${book.rows}`;
  if (bookCache.key !== key) bookCache = { key, view: JSON.parse(game.ask("progress", { other: book.rows, ...(book.span != null && { number: book.span }) }).text) };
  const { view } = bookCache, turn = (change) => set({ book: { ...ui.book, ...change } });
  const choose = (pick) => { if (pick !== ui.book.pick) turn({ pick }); };
  return Page({ title: "Defter" }, h("div", { class: "halves" },
    h("div", { class: "stack", key: "growth" },
      RankCard({ view, rating: stats.rating, people, isOpen: book.showsRanks, toggle: () => turn({ showsRanks: !book.showsRanks }) }),
      GrowthCard({ view, pick: book.pick, choose, chooseSpan: (span) => turn({ span, pick: null }) })),
    h("div", { class: "stack", key: "games" },
      HistoryCard({ view, people, isShared, more: () => turn({ rows: book.rows + 25 }), openSettings: () => go("settings") }),
      RecordCard({ stats }), RivalsCard({ view, people }),
      ui.isResetting
        ? h("div", { class: "confirm", key: "reset" }, Note({}, isShared ? "Puanın, geçmişin ve serilerin bütün cihazlarında silinecek. Bu geri alınamaz." : "Puanın, geçmişin ve serilerin silinecek. Bu geri alınamaz."),
          Row({}, Button({ label: "Vazgeç", onclick: () => set({ isResetting: false }) }), Button({ label: "Defteri sil", danger: true, onclick: () => { ui.isResetting = false; ui.book = { ...ui.book, pick: null }; act("resetStats"); } })))
        : Button({ label: "Defteri sıfırla…", key: "reset-ask", onclick: () => set({ isResetting: true }) }))));
}

function SettingsScreen() {
  const { settings } = state;
  const toggle = (name, label, detail) => Toggle({ label, detail, isOn: settings[name], onchange: (isOn) => act(name, { isOn }) });
  return Page({ title: "Ayarlar" },
    Card({ title: "Görünüm" },
      h("div", { class: "swatches", role: "radiogroup", "aria-label": "Tema" }, catalog.themes.map((theme) => h("button", { key: theme.id, class: theme.id === settings.theme ? "selected" : "", role: "radio", "aria-checked": String(theme.id === settings.theme), onclick: () => act("theme", { text: theme.id }) },
        h("span", null, h("canvas", { ref: (el) => art.paint(el, theme.id, 384) }), h("img", { src: art.piece(settings.pieces, "N"), alt: "" })), theme.name))),
      h("div", { class: "sets", role: "radiogroup", "aria-label": "Taş takımı" }, catalog.sets.map((set) => h("button", { key: set.id, class: set.id === settings.pieces ? "selected" : "", role: "radio", "aria-checked": String(set.id === settings.pieces), onclick: () => act("pieces", { text: set.id }) },
        h("span", null, ["K", "n", "R"].map((letter) => h("img", { src: art.piece(set.id, letter), alt: "" }))), set.name)))),
    Card({ title: "Ses" }, toggle("sound", "Ses efektleri"),
      h("div", { class: "volume" }, Icon({ name: "sound" }), h("input", { type: "range", min: 0, max: 1, step: 0.01, value: settings.volume, disabled: !settings.sound, style: `--at:${settings.volume * 100}%`, "aria-label": "Ses düzeyi",
        oninput: (event) => act("volume", { value: Number(event.target.value) }), onchange: () => sounds.play("move") }), Icon({ name: "sound.on" }))),
    Card({ title: "Oyun" }, toggle("coach", "Koç", "Hamle rozetleri ve yorumlar"), toggle("detailed", "Detaylı açıklama", "Koç, hamleleri notasyonla değil sözcüklerle anlatır"),
      toggle("chatter", "Rakibin sohbeti", "Konuşma balonları"), toggle("evalBar", "Değerlendirme çubuğu"), toggle("targets", "Gidilebilecek kareler"), toggle("coordinates", "Koordinatlar")),
    Card({ title: "Sudoku" }, toggle("sudokuChecks", "Hataları göster", "Yanlış rakam yazıldığı anda işaretlenir ve sayılır")),
    SyncCard(), PositionCard(), InstallHint({ place: "settings" }),
    h("p", { class: "version" }, `ChessTab ${version}`));
}

const syncLabel = () => {
  const { sync } = state;
  if (sync.problem) return `Senkron: ${sync.problem}`;
  if (sync.status === "online") return sync.devices > 1 ? `Senkron bağlı, ${sync.devices} cihaz açık` : "Senkron bağlı";
  return sync.status === "connecting" ? "Senkron bağlanıyor" : "Senkron çevrimdışı; hamlelerin bağlanınca gönderilecek";
};

function SyncCard() {
  const { sync } = state, local = ui.sync;
  const change = (values) => set({ sync: { ...local, ...values } });
  const run = (name, args, after) => { const { ok, problem } = act(name, args); change(ok ? { isEntering: false, text: "", message: null, isEndingSync: false, isVisible: false, ...after } : { message: problem }); };
  const message = local.message && Note({ warning: true }, local.message);
  if (!sync.key) {
    const join = () => run("enterKey", { text: local.text });
    return Card({ title: "Cihazlar arası senkron" },
      Note({}, "Aynı oyuna Mac’inden, telefonundan ve tabletinden devam et; hamlelerin anında diğerinde görünür. Birinde anahtar oluştur, ötekilere aynı anahtarı gir. Oyun şifrelenerek taşınır."),
      local.isEntering
        ? [Field({ key: "key", label: "Senkron anahtarı", placeholder: "CT-XXXX-XXXX-…", value: local.text, isCode: true, oninput: (text) => change({ text, message: null }), onsubmit: join }),
          Row({}, Button({ label: "Vazgeç", onclick: () => change({ isEntering: false, text: "", message: null }) }), Button({ label: "Yapıştır", onclick: () => paste((text) => change({ text })) }), Button({ label: "Bağlan", prominent: true, onclick: join }))]
        : Row({}, Button({ label: "Anahtarım var", prominent: true, onclick: () => change({ isEntering: true, message: null }) }), Button({ label: "Anahtar oluştur", onclick: () => run("createKey", {}, { isVisible: true }) })),
      message);
  }
  const text = { connecting: "Bağlanıyor…", online: sync.devices > 1 ? `Bağlı · ${sync.devices} cihaz açık` : "Bağlı · yalnız bu cihaz açık", offline: "Çevrimdışı", halted: "Durduruldu" }[sync.status] ?? "Kapalı";
  return Card({ title: "Cihazlar arası senkron" },
    h("div", { class: "sync-status" }, h("b", { class: `sync-dot ${sync.status}` }), h("span", null, text), (sync.status === "offline" || sync.status === "halted") && Button({ label: "Yeniden dene", onclick: () => act("retrySync") })),
    sync.problem && Note({ warning: true }, sync.problem),
    h("div", { class: "key" }, local.isVisible ? sync.key : "CT-••••-••••-••••-••••-••••-••••-••••-••••-••••"),
    Row({}, Button({ label: local.isVisible ? "Gizle" : "Göster", icon: local.isVisible ? "eye.off" : "eye", onclick: () => change({ isVisible: !local.isVisible }) }), CopyButton({ label: "Kopyala", id: "key", text: () => sync.key })),
    Note({}, "Bu anahtarı diğer cihazındaki ChessTab’a gir. Anahtarı bilen herkes oyununu görür ve senin yerine oynayabilir; başkasıyla paylaşma."),
    local.isEndingSync
      ? [Note({}, "Bu cihaz ayrılacak. Oyunun ve defterin burada kalır. Yeniden bağlanmak için anahtarı saklamalısın."), Row({}, Button({ label: "Vazgeç", onclick: () => change({ isEndingSync: false }) }), Button({ label: "Kapat", danger: true, onclick: () => run("endSync") }))]
      : Button({ label: "Senkronu kapat…", onclick: () => change({ isEndingSync: true }) }),
    message);
}

function PositionCard() {
  const local = ui.position, change = (values) => set({ position: { ...local, ...values } });
  const empty = { isEntering: false, text: "", message: null, isConfirming: false };
  const load = (isSure) => {
    const text = local.text.trim(), { problem } = act("checkFEN", { text });
    if (problem) return change({ message: problem.replace("Panoda", "Yazdığında").replace("Panodaki", "Bu") });
    if (state.abandonment && !isSure) return change({ isConfirming: true, message: null });
    act("loadFEN", { text });
    ui.position = empty;
    go("game");
  };
  return Card({ title: "Konum ve kayıt" },
    local.isEntering
      ? [Field({ key: "fen", label: "FEN konumu", placeholder: "rnbqkbnr/pppppppp/… w KQkq - 0 1", value: local.text, isCode: true, oninput: (text) => change({ text, message: null, isConfirming: false }), onsubmit: () => load(false) }),
        local.isConfirming && Note({ warning: true }, state.abandonment === "loss" ? "Bu konum yüklenirse kaybettiğin oyun yenilgi sayılacak." : "Bu konum yüklenirse süren oyunun silinecek."),
        Row({}, Button({ label: "Vazgeç", onclick: () => set({ position: empty }) }), !local.isConfirming && Button({ label: "Yapıştır", onclick: () => paste((text) => change({ text })) }), Button({ label: "Konumu yükle", prominent: true, onclick: () => load(local.isConfirming) }))]
      : Row({}, Button({ label: "FEN yükle", icon: "paste", onclick: () => change({ isEntering: true }) }), CopyButton({ label: "PGN kopyala", id: "pgn", text: () => act("pgn").text, disabled: !state.game.isMatch || state.game.count === 0 })),
    local.message && Note({ warning: true }, local.message));
}

function TablesScreen() {
  const { hub } = state;
  const attempt = (name, args) => { const { ok, text, problem } = act(name, args); if (ok) go("duel", text); else set({ join: { ...ui.join, message: problem } }); };
  const join = () => attempt("join", { text: ui.join.text });
  const saveNick = () => { if (act("nick", { text: ui.nick.draft }).ok) set({ nick: { draft: null, isTooShort: false } }); else set({ nick: { ...ui.nick, isTooShort: true } }); };
  searchTea.update(hub.searching, art.theme(state.settings.theme).isDark);
  return Page({ title: "Gerçek rakip" },
    Card({ key: "nick" }, h("div", { class: "nick" }, NickAvatar({ nick: hub.nick, size: 46 }), h("span", null, h("b", null, hub.nick), h("small", null, "Kıraathanede seni böyle tanırlar"))),
      ui.nick.draft == null
        ? Row({}, Button({ label: "Başka ad ver", icon: "dice", onclick: () => act("reroll") }), Button({ label: "Kendim yazayım", icon: "pencil", onclick: () => set({ nick: { draft: hub.nick, isTooShort: false } }) }))
        : [Field({ key: "nick", label: "Takma ad", placeholder: "Takma adın", value: ui.nick.draft, oninput: (draft) => set({ nick: { draft, isTooShort: false } }), onsubmit: saveNick }),
          Row({}, Button({ label: "Vazgeç", onclick: () => set({ nick: { draft: null, isTooShort: false } }) }), Button({ label: "Kaydet", prominent: true, onclick: saveNick })),
          Note({ warning: ui.nick.isTooShort }, ui.nick.isTooShort ? "En az iki harf yaz." : "Yalnız arkadaşların görür. Tanımadığın rakiplere, elle yazdığın ad yerine kıraathanenin verdiği bir ad gösterilir.")]),
    hub.saveProblem && Note({ warning: true }, hub.saveProblem),
    hub.tables.length > 0 && h("section", { class: "tables", key: "tables" }, Title({}, "Masaların"), hub.tables.map((table) => h("button", { key: table.id, class: `entry${table.myTurn ? " turn" : ""}`, onclick: () => go("duel", table.id) },
      RivalAvatar({ nick: table.nick, size: 38, online: table.online }), h("span", null, h("b", null, table.nick ?? "Boş sandalye"), h("small", null, table.summary)),
      table.played && h("strong", { "aria-label": `${table.mine} galibiyet, ${table.rival} yenilgi` }, `${table.mine}–${table.rival}`), table.news && h("i", { class: "news", "aria-label": "Yeni haber" })))),
    Card({ title: "Arkadaşınla oyna", key: "friend" }, Note({}, "Bir davet kodu oluşturup arkadaşına gönder. Kodu girince masa kurulur, sonraki oyunlarda koda gerek kalmaz. Arkadaşın Mac’ten de telefondan da katılabilir."),
      ui.join.isEntering
        ? [Field({ key: "code", label: "Davet kodu", placeholder: "KAHVE-XXXX-XXXX-…", value: ui.join.text, isCode: true, oninput: (text) => set({ join: { ...ui.join, text, message: null } }), onsubmit: join }),
          Row({}, Button({ label: "Vazgeç", onclick: () => set({ join: { isEntering: false, text: "", message: null } }) }), Button({ label: "Yapıştır", onclick: () => paste((text) => set({ join: { ...ui.join, text } })) }), Button({ label: "Masaya otur", prominent: true, onclick: join }))]
        : Row({}, Button({ label: "Arkadaş çağır", icon: "person.plus", prominent: true, onclick: () => attempt("invite") }), Button({ label: "Kodum var", icon: "key", onclick: () => set({ join: { isEntering: true, text: "", message: null } }) })),
      ui.join.message && Note({ warning: true }, ui.join.message)),
    Card({ title: "Tanımadığın biriyle oyna", key: "stranger" }, hub.searching
      ? [h("div", { class: "searching" }, h("canvas", { node: searchTea.el, key: "tea" }), Note({}, "Salona bakılıyor… Bu sayfa açık kaldıkça rakip aranır.")), Button({ label: "Aramayı bırak", onclick: () => act("search", { isOn: false }) })]
      : [Note({}, "O an rakip arayan biriyle eşleşirsin."), Button({ label: "Rakip bul", icon: "people", prominent: true, onclick: () => act("search", { isOn: true }) }), hub.searchProblem && Note({ warning: true }, hub.searchProblem)]));
}

// MARK: Şeritler ve alttan açılan menüler

const Notice = () => state.notice && h("div", { class: "card notice", key: "notice", role: "status" }, Icon({ name: "warning", class: "warn" }), h("p", null, state.notice.replace("diske", "tarayıcıya")), IconButton({ icon: "x", label: "Uyarıyı kapat", onclick: () => act("dismissNotice") }));

function Conflict() {
  const { local, remote } = state.sync;
  if (!local) return null;
  const time = (ms) => { const date = new Date(ms), isToday = date.toDateString() === new Date().toDateString(); return date.toLocaleString("tr-TR", isToday ? { hour: "2-digit", minute: "2-digit" } : { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" }); };
  const choice = (title, side, isOn) => { const person = art.person(side.opponent); return h("button", { onclick: () => act("resolve", { isOn }) }, Avatar({ colors: person.colors, symbol: person.symbol, size: 30 }), h("span", null, h("b", null, title), h("span", null, person.name), h("small", null, `${side.detail} · ${time(side.time)}`))); };
  return h("section", { class: "card conflict", key: "conflict" }, h("b", null, "İki cihazda farklı oyun var. Hangisi sürsün?"),
    Row({}, choice("Bu cihazdaki oyun", local, true), choice("Diğer cihazdaki oyun", remote, false)), h("small", null, "Seçmediğin oyun bırakılır, defterine dokunulmaz."));
}

const isApple = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
const isInstalled = () => navigator.standalone || matchMedia("(display-mode: standalone)").matches;

/** Ana ekrandaki uygulama tam ekran açılır ve iOS onun kaydını silmez. */
function InstallHint({ place }) {
  if (isInstalled() || place === "game" || (!isApple && !ui.canInstall)) return null;
  if (place === "newGame" && localStorage.getItem("chesstab-kurulum")) return null;
  const close = () => { localStorage.setItem("chesstab-kurulum", "1"); draw(); };
  return h("section", { class: "card install", key: "install" }, Icon({ name: "phone", class: "accent" }),
    h("div", null, h("b", null, "Uygulama gibi kullan"), isApple
      ? h("p", null, "Safari’de Paylaş ", Icon({ name: "share" }), " düğmesine, sonra “Ana Ekrana Ekle”ye dokun. Tam ekran ve internetsiz açılır, oyunun da silinmez.")
      : h("p", null, "Ana ekranına ekle: tam ekran ve internetsiz açılır."),
    ui.canInstall && Button({ label: "Yükle", prominent: true, onclick: () => { ui.canInstall.prompt(); set({ canInstall: null }); } })),
    place === "newGame" && IconButton({ icon: "x", label: "Kapat", onclick: close }));
}

function Sheet() {
  if (!ui.sheet) return null;
  const close = () => closeSheet();
  const item = (label, icon, onclick, disabled) => h("button", { key: label, onclick: () => { onclick(); closeSheet(); }, disabled }, Icon({ name: icon }), label);
  let items;
  if (ui.sheet === "menu") items = [item("Yeni oyun", "plus", () => go("newGame")), item("Gerçek rakip", "people", () => go("tables")), item("Günün bulmacası", "puzzle", () => act("dailyPuzzle")), item("Sudoku", "grid", () => go("sudoku")), item("Defter ve istatistikler", "book", () => go("stats")),
    h("hr", { key: "a" }), item("PGN kopyala", "copy", () => { copy(act("pgn").text, "menu"); toast("Oyunun kaydı kopyalandı."); }, !state.game.isMatch || state.game.count === 0), item("Konumu kopyala (FEN)", "copy", () => { copy(act("fen").text, "menu"); toast("Konum kopyalandı."); }),
    h("hr", { key: "b" }), item("Ayarlar", "gear", () => go("settings"))];
  else if (ui.sheet === "sudoku") items = [item("Yeni sudoku…", "plus", () => go("sudokuHome")), item("Baştan başla", "restart", () => act("sudokuRestart"), !state.sudoku.hasProgress),
    h("hr", { key: "a" }), item("Satranca geç", "board", () => go("game")), h("hr", { key: "b" }), item("Ayarlar", "gear", () => go("settings"))];
  else if (ui.sheet === "duel") items = [item("Tahtayı çevir", "flip", () => act("flip")), item("PGN kopyala", "copy", () => { copy(act("pgn").text, "menu"); toast("Oyunun kaydı kopyalandı."); }, state.duel?.store.count === 0),
    h("hr", { key: "a" }), h("button", { key: "tables", onclick: () => closeSheet(2) }, Icon({ name: "people" }), "Masalara dön"), item("Masadan kalk…", "x", () => set({ isLeaving: true }))];
  else items = catalog.remarks.map((line, number) => h("button", { key: line, onclick: () => { act("say", { number }); closeSheet(); } }, line));
  return h("div", { class: "sheet-shade", key: "sheet", onclick: (event) => { if (event.target === event.currentTarget) close(); } },
    h("div", { class: "sheet", role: "menu" }, h("div", { class: "items" }, items), h("button", { class: "close", onclick: close }, "Kapat")));
}

// MARK: Çizim

let paintedTheme = null;
function applyTheme() {
  const theme = art.theme(state.settings.theme);
  if (paintedTheme === theme.id) return;
  paintedTheme = theme.id;
  const style = document.documentElement.style;
  for (const [name, hex] of Object.entries(theme.colors)) style.setProperty(`--${name}`, `#${hex}`);
  for (const [name, hex] of Object.entries(theme.qualities)) style.setProperty(`--q-${name}`, `#${hex}`);
  document.documentElement.dataset.dark = theme.isDark;
  style.colorScheme = theme.isDark ? "dark" : "light";
  document.querySelector("meta[name=theme-color]").content = `#${theme.colors.background}`;
  // Bir sonraki açılış ilk andan doğru renkte başlasın.
  localStorage.setItem("chesstab-zemin", theme.colors.background);
}

let shownPly = "";
function draw() {
  if (!state) return;
  applyTheme();
  if (ui.screen === "duel" && !state.duel) return go("tables");
  if (ui.screen === "sudoku" && !state.sudoku.open) return go("game");
  presentResult(false);
  layout = measure();
  const screens = { game: GameScreen, newGame: NewGameScreen, stats: StatsScreen, settings: SettingsScreen, tables: TablesScreen, duel: DuelScreen, sudoku: SudokuScreen, sudokuHome: SudokuHomeScreen };
  render([screens[ui.screen](), Sheet(), ui.toast && h("button", { class: "toast", key: ui.toast.text, role: "status", onclick: () => { const { action } = ui.toast; ui.toast = null; action?.(); draw(); } }, ui.toast.text)], root);

  const store = ui.screen === "duel" ? state.duel?.store : ui.screen === "game" ? state.game : null;
  const key = store ? `${ui.screen}${ui.duel}${store.ply}/${store.count}${layout.name}` : "";
  if (key !== shownPly) {
    shownPly = key;
    const strip = root.querySelector(".strip"), current = strip?.querySelector(".current");
    if (current) strip.scrollTo({ left: current.offsetLeft - (strip.clientWidth - current.offsetWidth) / 2, top: current.offsetTop - (strip.clientHeight - current.offsetHeight) / 2, behavior: "smooth" });
  }
  followSudoku();
}

/** Sudokunun saati işlerken ekran saniyede bir yenilenir; ok tuşlarıyla gezilirken odak seçili kutuyu izler. */
let ticker = null;
function followSudoku() {
  const isOpen = ui.screen === "sudoku", view = state.sudoku;
  const runs = isOpen && !view.solved && (Date.now() - receivedAt) / 1000 < view.idle;
  if (runs && !ticker) ticker = setInterval(draw, 1000);
  else if (!runs && ticker) { clearInterval(ticker); ticker = null; }
  const focused = document.activeElement;
  if (isOpen && view.selected != null && focused?.classList.contains("cell") && Number(focused.dataset.at) !== view.selected) {
    root.querySelector(`.cell[data-at="${view.selected}"]`)?.focus({ preventScroll: true });
  }
}

const arrows = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] };
/** Mac'teki tuşlar: oklar gezdirir, rakam yazar, N not kipini açar. Boşluk düğmelere kalır. */
function sudokuKey(event) {
  const { key } = event;
  if (arrows[key]) act("sudokuMove", { number: arrows[key][0], other: arrows[key][1] });
  else if (/^[1-9]$/.test(key)) act("sudokuEnter", { number: Number(key) });
  else if (key === "Backspace" || key === "Delete" || key === "0") act("sudokuErase");
  else if (key.toLowerCase() === "n") act("sudokuNotes", { isOn: !state.sudoku.noting });
  else if (key === "Escape" && state.sudoku.hint) act("sudokuDismissHint");
  else return;
  event.preventDefault();
}

// MARK: Duyurular

const live = document.getElementById("live");
let said = "", spokenCount = {};
function announce() {
  const store = ui.screen === "duel" ? state.duel?.store : state.game, owner = ui.duel ?? "maç";
  if (!store || ui.screen === "sudoku" || ui.screen === "sudokuHome") return;
  let text = "";
  if (store.ending) text = [store.spoken, store.ending.title, store.ending.reason].filter(Boolean).join(" ");
  else if (store.spoken && store.count > (spokenCount[owner] ?? Infinity)) text = store.spoken;
  else if (store.hint && store.coach) text = store.coach.text;
  else return void (spokenCount[owner] = store.count);
  spokenCount[owner] = store.count;
  const key = `${owner}${store.count}${text}`;
  if (key !== said) { said = key; live.textContent = text; }
}

/** Sudokuda ekran okuyucuya söylenenler */
function announceSudoku(event) {
  const view = state.sudoku;
  const text = { hint: view.hint && `${view.hint.title}. ${view.hint.text}`, illegal: "Bu rakam buraya uymuyor.", puzzleSolved: `Çözdün! Süre ${clock(view.elapsed)}.` }[event];
  if (text) live.textContent = text;
}

// MARK: Açılış

let lastMatch = null, lastNews = null;
function changed() {
  state = game.state;
  receivedAt = Date.now();
  sounds.setVolume(state.settings.sound ? state.settings.volume : 0);
  if (ui.isWelcoming && state.sync.key && state.game.count > 0) go("game");
  if (state.hub.matched && state.hub.matched !== lastMatch) { lastMatch = state.hub.matched; go("duel", lastMatch); }
  const { newsText, newsTable } = state.hub, news = newsText ? newsTable + newsText : null;
  if (news !== lastNews) {
    lastNews = news;
    if (news && ui.duel !== newsTable) toast(newsText, () => go("duel", newsTable));
  }
  if (!state.game.count) ui.isEnding = false;
  draw();
  announce();
}

function joinFromLink() {
  const code = new URLSearchParams(location.hash.slice(1)).get("davet");
  if (!code) return;
  history.replaceState(history.state, "", location.pathname);
  const { ok, text, problem } = act("join", { text: code });
  if (ok) go("duel", text); else { go("tables"); set({ join: { isEntering: true, text: code, message: problem } }); }
}

/** Oyun aynı anda tek sekmede açık durur; yoksa sekmeler birbirinin kaydını ezer. */
function claim(isStealing) {
  return new Promise((resolve) => {
    if (!navigator.locks) return resolve(true);
    navigator.locks.request("chesstab", isStealing ? { steal: true } : { ifAvailable: true }, (lock) => {
      if (!lock) return resolve(false);
      resolve(true);
      return new Promise(() => {});
    }).catch(() => { if (game) game.isStopped = true; location.reload(); });
  });
}

function fail(title, text, label, action) {
  render(h("main", { class: "stopped", key: "stopped" }, h("img", { src: "icon-192.png", alt: "", width: 84, height: 84 }), h("h1", null, title), h("p", null, text), label && BigButton({ label, onclick: action })), root);
}

async function open() {
  const module = await WebAssembly.compileStreaming(fetch("chesstab.wasm")).catch(async () => WebAssembly.compile(await (await fetch("chesstab.wasm")).arrayBuffer()));
  game = await Game.open(module);
  const make = (message) => game.make(message);
  art = new Art(catalog, make);
  sounds = new Sounds(catalog, make);
  game.onEvent = (event) => {
    sounds.play(event);
    if (event === "win" || event === "puzzleSolved") celebrate();
    if (ui.screen === "sudoku") announceSudoku(event);
  };
  state = game.state;
  // Sayfa, bırakılan oyunla açılır.
  if (state.active === "sudoku" && state.sudoku.open) ui.screen = "sudoku";
  else if (state.untouched) { ui.screen = "newGame"; ui.isWelcoming = true; }
  history.replaceState({ screen: ui.screen, depth: 0 }, "");
  presentResult(true);
  game.onChange = changed;
  changed();
  attend();

  addEventListener("popstate", (event) => {
    let entry = event.state;
    if (unwinding) {
      entry = { screen: unwinding, depth: 0 };
      unwinding = null;
      history.replaceState(entry, "");
    }
    if (!entry) return;
    // En alttaki kayıt hangi oyunla yazılmış olursa olsun açık oyunun masasıdır.
    const screen = entry.depth || !kinds[entry.screen] ? entry.screen : tableScreen();
    if (screen === ui.screen && (entry.duel ?? null) === ui.duel) set({ sheet: null }); else show(screen, entry.duel);
  });
  addEventListener("hashchange", joinFromLink);
  new ResizeObserver(() => draw()).observe(root);
  document.addEventListener("visibilitychange", watch);
  addEventListener("keydown", (event) => {
    if (event.target.closest?.("input,textarea") || event.altKey) return;
    const isSudoku = ui.screen === "sudoku" && !ui.sheet;
    if (event.metaKey || event.ctrlKey) {
      if (isSudoku && event.key.toLowerCase() === "z" && !event.shiftKey) { event.preventDefault(); act("sudokuUndo"); }
      return;
    }
    if (event.key === "Escape" && ui.sheet) return closeSheet();
    if (isSudoku) return sudokuKey(event);
    if (event.key === "Escape" && ui.screen !== "game" && ui.screen !== "sudoku") return back();
    if (ui.screen !== "game" && ui.screen !== "duel") return;
    if (event.key === "ArrowLeft") act("back");
    if (event.key === "ArrowRight") act("forward");
  });
  addEventListener("beforeinstallprompt", (event) => { event.preventDefault(); set({ canInstall: event }); });
  joinFromLink();
}

async function launch(isStealing) {
  if (!(await claim(isStealing))) return fail("ChessTab başka bir sekmede açık", "Oyunun karışmasın diye aynı anda tek sekmede oynanır.", "Burada aç", () => launch(true));
  try { await open(); } catch (error) {
    console.error(error);
    fail("ChessTab açılamadı", "Bağlantını denetleyip yeniden dene. Sürerse tarayıcını güncelle.", "Yeniden dene", () => location.reload());
  }
}

// Yeni sürüm arkada iner; sayfa göz önünde değilken ya da açılışta devreye girer.
if ("serviceWorker" in navigator) {
  const opened = Date.now(), hadWorker = Boolean(navigator.serviceWorker.controller);
  let waiting = null;
  const renew = () => { if (waiting && (document.hidden || Date.now() - opened < 4000)) waiting.postMessage("devral"); };
  document.addEventListener("visibilitychange", renew);
  navigator.serviceWorker.addEventListener("controllerchange", () => { if (hadWorker) { game?.do("save"); location.reload(); } });
  navigator.serviceWorker.register("sw.js").then((registration) => {
    const follow = (worker) => worker?.addEventListener("statechange", () => { if (worker.state === "installed" && hadWorker) { waiting = worker; renew(); } });
    if (registration.waiting && hadWorker) { waiting = registration.waiting; renew(); }
    follow(registration.installing);
    registration.addEventListener("updatefound", () => follow(registration.installing));
    document.addEventListener("visibilitychange", () => { if (!document.hidden) registration.update().catch(() => {}); });
  }).catch((error) => console.warn(error));
}
launch(false);
