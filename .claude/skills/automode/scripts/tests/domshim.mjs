// domshim.mjs - a minimal DOM, enough for the locators of web-inpage.js. Not a browser: it knows
// tags, attributes, text, visibility and the handful of selector forms the library uses.
import { readFileSync } from "node:fs";
const BLOCK = new Set(["div", "p", "h1", "h2", "h3", "h4", "section", "pre", "li", "ul", "body", "html", "header", "footer", "label"]);
export class El {
  constructor(tag, attrs = {}, kids = []) {
    this.tagName = tag.toUpperCase(); this.tag = tag; this.attrs = { ...attrs }; this.parentElement = null; this.nodes = [];
    for (const k of kids) this.append(k);
  }
  append(k) { if (k instanceof El) k.parentElement = this; this.nodes.push(k); return this; }
  get children() { return this.nodes.filter((n) => n instanceof El); }
  get firstElementChild() { return this.children[0] || null; }
  get hidden() { return "hidden" in this.attrs || (this.parentElement ? this.parentElement.hidden : false); }
  getBoundingClientRect() { return this.hidden ? { width: 0, height: 0 } : { width: 20, height: 10 }; }
  get title() { return this.attrs.title || ""; }
  get disabled() { return "disabled" in this.attrs; }
  get id() { return this.attrs.id || ""; }
  get placeholder() { return this.attrs.placeholder || ""; }
  get type() { return this.attrs.type || (this.tag === "input" ? "text" : ""); }
  get value() { return this.attrs.value ?? ""; }
  get checked() { return "checked" in this.attrs; }
  get readOnly() { return "readonly" in this.attrs; }
  getAttribute(n) { return n in this.attrs ? String(this.attrs[n]) : null; }
  hasAttribute(n) { return n in this.attrs; }
  setAttribute(n, v) { this.attrs[n] = String(v); }
  removeAttribute(n) { delete this.attrs[n]; }
  scrollIntoView() {}
  contains(o) { for (let a = o; a; a = a.parentElement) if (a === this) return true; return false; }
  get textContent() { return this.nodes.map((n) => (n instanceof El ? n.textContent : n)).join(""); }
  get innerText() {
    if (this.hidden) return "";
    const flex = "data-flex" in this.attrs || this.tag === "button";
    return this.nodes.map((n) => (n instanceof El ? (BLOCK.has(n.tag) || flex ? "\n" + n.innerText + "\n" : n.innerText) : n)).join("");
  }
  *walk() { for (const c of this.children) { yield c; yield* c.walk(); } }
  matches(sel) { return sel.split(",").some((s) => matchSimple(this, s.trim())); }
  querySelectorAll(sel) { return [...this.walk()].filter((e) => e.matches(sel)); }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  closest(sel) { for (let a = this; a; a = a.parentElement) if (a.matches(sel)) return a; return null; }
}
function matchSimple(el, s) {
  const m = s.match(/^([a-z0-9]*)((?:#[\w-]+)?)((?:\.[\w-]+)*)((?:\[[^\]]+\])*)$/i);
  if (!m) throw new Error("shim: selector not supported: " + s);
  const [, tag, id, classes, attrs] = m;
  if (tag && el.tag !== tag.toLowerCase()) return false;
  if (id && el.id !== id.slice(1)) return false;
  const cls = (el.attrs.class || "").split(/\s+/);
  for (const c of classes.split(".").filter(Boolean)) if (!cls.includes(c)) return false;
  for (const a of attrs.match(/\[[^\]]+\]/g) || []) {
    const mm = a.match(/^\[([\w-]+)(?:([*$^]?=)["']?([^"'\]]*)["']?)?\]$/);
    if (!mm) throw new Error("shim: attribute selector not supported: " + a);
    const [, n, op, v] = mm; const cur = el.getAttribute(n);
    if (cur == null) return false;
    if (op === "=" && cur !== v) return false;
    if (op === "*=" && !cur.includes(v)) return false;
    if (op === "$=" && !cur.endsWith(v)) return false;
    if (op === "^=" && !cur.startsWith(v)) return false;
  }
  return true;
}
export const h = (tag, attrs, ...kids) => new El(tag, attrs || {}, kids.flat());
export function load(body, { ls = {} } = {}) {
  const html = h("html", null, body);
  const document = { querySelectorAll: (s) => html.querySelectorAll(s), querySelector: (s) => html.querySelector(s), title: "shim" };
  const window = { __TSR_ROUTER__: { options: { context: null } } };
  const location = { pathname: "/quests/olympus/challenges/x", href: "https://shipd.ai/quests/olympus/challenges/x", search: "" };
  const localStorage = { getItem: (k) => (k in ls ? ls[k] : null) };
  const src = readFileSync(new URL("../web-inpage.js", import.meta.url), "utf8");
  return new Function("document", "window", "location", "localStorage", "HTMLTextAreaElement", "HTMLInputElement", "Event", src + "\n;return __oly;")(document, window, location, localStorage, class {}, class {}, class {});
}
