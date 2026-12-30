// "Defter" ekranının kartları. Rakamlar, dönemler ve metinler Swift'ten (`progress` komutu) hazır gelir.
import { Avatar, Button, Card, Figure, Note, signed } from "./parts.js";
import { h } from "./view.js";

const percent = (value) => (value == null ? "–" : `%${value}`);
/** Dereceyi gösteren altın taç */
export const RankAvatar = ({ size }) => Avatar({ colors: ["D9A441", "8C4A1F"], symbol: "crown", size });

// MARK: Derece

export function RankCard({ view, rating, people, isOpen, toggle }) {
  return Card({ key: "rank" },
    h("div", { class: "rank" }, RankAvatar({ size: 46 }),
      h("div", null, h("b", null, view.rank), h("span", null, h("strong", null, String(rating)), " puan")),
      h("small", null, `En yüksek ${view.best}`)),
    view.next && h("div", { class: "climb" }, h("span", null, String(view.floor)),
      h("i", { role: "img", "aria-label": view.rankNote }, h("b", { style: `width:${(view.ratio * 100).toFixed(1)}%` })), h("span", null, `${view.next.name} ${view.next.floor}`)),
    Note({}, [view.rankNote, view.settlingNote].filter(Boolean).join(" ")),
    isOpen && h("ol", { class: "steps" }, view.steps.map((step) => {
      const person = people.find((p) => p.id === step.regular), isMine = step.name === view.rank;
      return h("li", { key: step.name, class: isMine ? "mine" : null }, h("b", null, step.name), h("span", null, `${step.floor}+`),
        h("small", null, isMine ? "Buradasın" : person ? person.name : "Boş sandalye"));
    })),
    Button({ label: isOpen ? "Dereceleri gizle" : "Bütün dereceler", onclick: toggle }));
}

// MARK: Gelişim

/** Bir grafiğin çerçevesi: ızgara, eksen sayıları, çizimler ve seçili maçın çizgisi. Yükseklikler ve yerler yüzdedir. */
function Plot({ name, ticks, low, high, marks, count, pick, dot, body, choose, move, label, text }) {
  const y = (value) => 100 - (100 * (value - low)) / (high - low), x = (i) => (100 * i) / Math.max(1, count - 1);
  const at = (event) => {
    const box = event.currentTarget.getBoundingClientRect();
    choose(Math.round(Math.min(1, Math.max(0, (event.clientX - box.left) / box.width)) * (count - 1)));
  };
  return h("div", { class: `plot ${name}` },
    ticks.map((v) => h("small", { key: v, style: `top:${y(v)}%` }, String(v))),
    h("div", {
      class: "canvas", tabindex: "0", role: "slider", "aria-label": label, "aria-valuemin": "0", "aria-valuemax": String(count - 1), "aria-valuenow": String(pick ?? count - 1), "aria-valuetext": text,
      onpointerdown: at, onpointermove: at, onpointerleave: (event) => { if (event.pointerType === "mouse") choose(null); },
      onkeydown: (event) => { const step = { ArrowLeft: -1, ArrowDown: -1, ArrowRight: 1, ArrowUp: 1, Home: -count, End: count }[event.key]; if (event.key === "Escape") choose(null); else if (step) { event.preventDefault(); move(step); } },
    },
      h("div", { class: "ink", html: `<svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">${body(x, y)}</svg>` }),
      (marks ?? []).map((mark) => h("em", { key: mark.name, class: `${y(mark.floor) < 14 ? "under " : ""}${mark.isTrailing ? "trailing" : ""}`, style: `top:${y(mark.floor)}%` }, h("span", null, `${mark.name} ${mark.floor}`))),
      pick != null && h("i", { key: "line", class: "crosshair", style: `left:${x(pick)}%` }),
      dot != null && h("i", { key: "dot", class: "dot", style: `left:${x(pick ?? count - 1)}%;top:${y(dot)}%` })));
}

const line = (points) => points.map(([x, y], i) => `${i ? "L" : "M"}${x.toFixed(2)} ${y.toFixed(2)}`).join("");

export function GrowthCard({ view, pick, choose, chooseSpan }) {
  const { points } = view, count = points.length;
  if (count < 2) return Card({ key: "growth", title: "Gelişimin" }, Note({}, "İlk maçını bitirince puanının ve isabetinin seyri burada görünecek."));
  const shown = pick != null && pick < count ? pick : null, point = points[shown ?? count - 1];
  const move = (step) => choose(Math.min(count - 1, Math.max(0, (shown ?? count - 1) + step)));
  const judged = points.map((p, i) => ({ ...p, i })).filter((p) => p.accuracy != null);
  const text = [`${point.rating} puan`, point.change != null && signed(point.change), point.accuracy != null && `isabet ${percent(point.accuracy)}`, point.caption].filter(Boolean).join(", ");
  const common = { count, pick: shown, choose, move, text };
  return Card({ key: "growth", title: "Gelişimin" },
    view.spans.length > 1 && h("div", { class: "colors spans", role: "radiogroup", "aria-label": "Dönem" }, view.spans.map((span) =>
      h("button", { key: String(span), class: span === view.span ? "selected" : "", role: "radio", "aria-checked": String(span === view.span), onclick: () => chooseSpan(span) }, span ? `Son ${span}` : "Tümü"))),
    h("div", { class: "readout" }, h("b", null, String(point.rating)), " puan",
      point.change != null && h("strong", null, signed(point.change)), point.accuracy != null && h("span", null, `isabet ${percent(point.accuracy)}`), h("small", null, point.caption)),
    Plot({
      ...common, name: "points", label: "Puanının seyri", ticks: view.ticks, low: view.low, high: view.high, marks: view.lines, dot: point.rating,
      body: (x, y) => { const curve = line(points.map((p, i) => [x(i), y(p.rating)])); return `<path class="area" d="${curve}L100 100L0 100Z"/><path class="curve" d="${curve}"/>`; },
    }),
    h("div", { class: "ends" }, h("span", null, `${view.first}. maç`), view.last > view.first && h("span", null, `${view.last}. maç`)),
    h("div", { class: "figures" }, Figure({ value: signed(view.change), caption: "puan" }), Figure({ value: percent(view.score), caption: "başarı" }),
      Figure({ value: percent(view.accuracy), caption: "isabet" }), Figure({ value: view.moves ?? "–", caption: "hamle" })),
    judged.length > 1 ? [
      h("h3", { key: "title" }, "Hamlelerinin isabeti", h("small", null, h("i", { class: "key-dot" }), "maç", h("i", { class: "key-line" }), "son 5 maçın ortalaması")),
      Plot({
        ...common, name: "accuracy", label: "İsabetinin seyri", ticks: view.accuracyTicks, low: view.accuracyLow, high: 100, dot: shown != null ? point.accuracy : null,
        body: (x, y) => `${judged.map((p) => `<path class="spot" d="M${x(p.i).toFixed(2)} ${y(p.accuracy).toFixed(2)}h0"/>`).join("")}<path class="curve" d="${line(judged.map((p) => [x(p.i), y(p.trend)]))}"/>`,
      })] : Note({}, "Koç açıkken oynadığın maçlarda hamlelerinin isabeti de burada görünür."));
}

// MARK: Geçmiş oyunlar

export function HistoryCard({ view, people, more, isShared, openSettings }) {
  const rest = view.known - view.rows.length;
  return Card({ key: "history", title: "Geçmiş oyunların" },
    view.rows.length ? h("ol", { class: "history" }, view.rows.map((row) => {
      const person = people.find((p) => p.id === row.opponent);
      return h("li", { key: row.id }, h("i", { class: `badge ${row.outcome}`, role: "img", "aria-label": row.title }, row.letter),
        h("div", null, h("b", null, person.name), h("small", null, [row.when, row.detail].filter(Boolean).join(" · "))),
        h("div", { class: "gain" }, h("b", null, row.change != null ? signed(row.change) : "–"), row.accuracy != null && h("small", null, `isabet ${percent(row.accuracy)}`)));
    })) : Note({}, "Müdavimlerle bitirdiğin maçlar burada sıralanacak."),
    rest > 0 && Button({ label: `Daha eskiler (${rest})`, onclick: more }),
    !isShared && !view.rows.length && Button({ label: "Başka cihazdaki defterini getir", icon: "devices", onclick: openSettings }));
}

// MARK: Sonuçlar ve rakipler

const Shares = ({ wins, draws, losses }) => h("div", { class: "shares", "aria-hidden": "true" },
  [[wins, "won"], [draws, "drawn"], [losses, "lost"]].map(([count, name]) => count > 0 && h("i", { key: name, class: name, style: `flex:${count}` })));

export const RecordCard = ({ stats }) => Card({ key: "record", title: "Sonuçların" },
  h("div", { class: "figures" }, Figure({ value: stats.games, caption: "oyun" }), Figure({ value: stats.wins, caption: "galibiyet" }), Figure({ value: stats.draws, caption: "beraberlik" }), Figure({ value: stats.losses, caption: "mağlubiyet" })),
  stats.games > 0 && Shares(stats),
  h("div", { class: "figures" }, Figure({ value: stats.streak, caption: "galibiyet serisi" }), Figure({ value: stats.bestStreak, caption: "en iyi seri" }), Figure({ value: stats.solved, caption: "bulmaca" }), Figure({ value: stats.puzzleStreak, caption: "bulmaca serisi" })));

export const RivalsCard = ({ view, people }) => Card({ key: "rivals", title: "Müdavimlere karşı" },
  view.rivalries.map((rival) => {
    const person = people.find((p) => p.id === rival.opponent), games = rival.wins + rival.draws + rival.losses;
    return h("div", { class: `rival${games ? "" : " never"}`, key: person.id }, Avatar({ colors: person.colors, symbol: person.symbol, size: 28 }), h("b", null, person.name),
      games ? h("div", { role: "img", "aria-label": `${rival.wins} galibiyet, ${rival.draws} beraberlik, ${rival.losses} mağlubiyet` }, h("small", null, `${rival.wins} G · ${rival.draws} B · ${rival.losses} M`), Shares(rival)) : h("small", null, "Henüz oynamadın"));
  }),
  view.rivalryNote && Note({}, view.rivalryNote));
