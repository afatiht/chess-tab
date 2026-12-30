// Küçük çizim çekirdeği: `h` ağacı kurar, `render` yalnız değişeni sayfaya işler. Dış kitaplık yoktur.

export function h(tag, props, ...children) {
  if (typeof tag === "function") return tag(props ?? {}, ...children);
  return { tag, props: props ?? {}, key: props?.key, children: children.flat(Infinity).filter((c) => c != null && c !== false && c !== true) };
}

const roots = new WeakMap();
export function render(tree, container) {
  const next = [tree].flat().filter(Boolean);
  if (!roots.has(container)) container.replaceChildren();
  patchChildren(container, roots.get(container) ?? [], next);
  roots.set(container, next);
}

function create(node) {
  if (typeof node !== "object") return document.createTextNode(node);
  // `node`: başka bir parçanın kendi yönettiği öğe (tahta gibi)
  const el = node.props.node ?? document.createElement(node.tag);
  setProps(el, {}, node.props);
  if (!node.props.node) patchChildren(el, [], node.children);
  node.props.ref?.(el);
  return el;
}

function setProps(el, old, props) {
  for (const name of new Set([...Object.keys(old), ...Object.keys(props)])) {
    const value = props[name];
    if (name === "key" || name === "node" || name === "ref") continue;
    if (name === "value") { if (value != null && el.value !== String(value)) el.value = value; continue; }
    if (value === old[name]) continue;
    if (name.startsWith("on")) el[name] = value ?? null;
    else if (name === "html") el.innerHTML = value ?? "";
    else if (name === "class") el.className = value ?? "";
    else if (name === "checked" || name === "disabled") el[name] = Boolean(value);
    else if (value == null || value === false) el.removeAttribute(name);
    else el.setAttribute(name, value === true ? "" : value);
  }
}

const kind = (node) => (typeof node === "object" ? node.tag : "#");
const element = Symbol("öğe");
const elements = new WeakMap();

function patchChildren(parent, old, next) {
  const kept = elements.get(parent) ?? [];
  const keyed = new Map(), loose = [];
  old.forEach((node, i) => {
    const entry = { node, [element]: kept[i], isUsed: false };
    if (node?.key != null) keyed.set(node.key, entry); else loose.push(entry);
  });
  let at = 0;
  const result = next.map((node) => {
    let entry;
    if (node?.key != null) entry = keyed.get(node.key);
    else {
      // Aynı türden sıradaki anahtarsız öğe
      for (let i = at; i < loose.length; i++) if (kind(loose[i].node) === kind(node)) { entry = loose[i]; at = i + 1; break; }
    }
    if (!entry || entry.isUsed || kind(entry.node) !== kind(node) || entry.node.props?.node !== node.props?.node) return create(node);
    entry.isUsed = true;
    const el = entry[element];
    if (typeof node !== "object") { if (entry.node !== node) el.data = node; return el; }
    setProps(el, entry.node.props, node.props);
    if (!node.props.node && node.props.html == null) patchChildren(el, entry.node.children, node.children);
    return el;
  });
  for (const el of kept) if (!result.includes(el)) el.remove();
  let before = parent.firstChild;
  for (const el of result) {
    if (el === before) before = before.nextSibling; else parent.insertBefore(el, before);
  }
  elements.set(parent, result);
}
