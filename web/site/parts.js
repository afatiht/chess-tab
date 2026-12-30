// Ekranların ortak parçaları (PanelStyle.swift ve ThemedStyles.swift'in karşılığı).
import { h } from "./view.js";
import { Symbol_ } from "./symbols.js";

export const Icon = Symbol_;
export const signed = (n) => (n > 0 ? `+${n}` : n < 0 ? `−${-n}` : "0");

/** Dar satır düğmesi. `stacked`: simge üstte, başparmakla kolay basılır. */
export function Button({ label, icon, onclick, prominent, disabled, stacked, title, key, danger }) {
  return h("button", {
    key, class: `button${prominent ? " prominent" : ""}${stacked ? " stacked" : ""}${danger ? " danger" : ""}`, type: "button", onclick, disabled, title: title ?? null, "aria-label": title ?? null,
  }, icon && Icon({ name: icon }), h("span", null, label));
}

/** Ekranın tek asıl eylemi */
export const BigButton = ({ label, onclick, disabled, key }) => h("button", { key, class: "big", type: "button", onclick, disabled }, label);

export const IconButton = ({ icon, label, onclick, disabled, active, key, badge }) => h("button", {
  key, class: `icon-button${active ? " active" : ""}`, type: "button", onclick, disabled, "aria-label": label, title: label,
}, Icon({ name: icon }), badge && h("b", { class: "dot" }));

export const Avatar = ({ colors, symbol, size }) => h("span", {
  class: "avatar", style: `--size:${size}px;background:linear-gradient(135deg,#${colors[0]},#${colors[1]})`,
}, Icon({ name: symbol, size: size * 0.56 }));

const nickColors = [["C2683A", "7A2E1D"], ["2F7F86", "14464F"], ["7B5EA7", "3E2A63"], ["4E8F5B", "234C31"], ["B8497A", "64203F"],
  ["3F6DB5", "1D355F"], ["C79A2E", "7A5510"], ["6B7A8F", "343E4D"]];
const nickSymbols = ["cup", "crown", "hare", "tortoise", "bird", "fish", "leaf", "moon", "umbrella", "ferry", "tram", "paw", "flame", "key.fill", "bulb.fill"];

/** Takma addan hep aynı renk ve simgeyi çıkarır; Mac'tekiyle aynı sonucu verir. */
export function NickAvatar({ nick, size }) {
  let hash = 5381n;
  for (const c of nick) hash = BigInt.asUintN(64, hash * 33n) ^ BigInt(c.codePointAt(0));
  return Avatar({ colors: nickColors[Number(hash % 8n)], symbol: nickSymbols[Number((hash >> 5n) % 15n)], size });
}
export const RivalAvatar = ({ nick, size, online }) => h("span", { class: "with-dot" },
  nick ? NickAvatar({ nick, size }) : Avatar({ colors: ["8A8A8A", "4A4A4A"], symbol: "envelope", size }),
  online && h("b", { class: "online", "aria-label": "Bağlı" }));

export const Note = ({ warning }, text) => h("p", { class: warning ? "note warning" : "note" }, text);
export const Title = (_, text) => h("h2", null, text);
export const Card = ({ title, key }, ...children) => h("section", { class: "card", key }, title && Title({}, title), children);
export const Row = (_, ...children) => h("div", { class: "row" }, children);

export const Figure = ({ value, caption }) => h("div", { class: "figure" }, h("b", null, String(value)), h("span", null, caption));

export const Toggle = ({ label, detail, isOn, onchange }) => h("label", { class: "toggle" },
  h("span", null, label, detail && h("small", null, detail)),
  h("input", { type: "checkbox", role: "switch", checked: isOn, onchange: (event) => onchange(event.target.checked) }));

export const Field = ({ label, placeholder, value, oninput, onsubmit, isCode, key }) => h("textarea", {
  key, class: isCode ? "field code" : "field", rows: isCode ? 2 : 1, placeholder, value, "aria-label": label, autocapitalize: isCode ? "characters" : "words",
  autocomplete: "off", autocorrect: "off", spellcheck: "false", enterkeyhint: "done",
  ref: (el) => setTimeout(() => el.focus()), oninput: (event) => oninput(event.target.value),
  onkeydown: (event) => { if (event.key === "Enter") { event.preventDefault(); onsubmit(); } },
});
