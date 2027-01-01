// A drawing layer on top of any page, for you and for Claude.
//
// You: Ctrl+D starts and stops drawing; the bar at the top shows the other keys.
// Claude: tmux/browser-draw.sh sends an "annotate" event to the page, and reads the
// answer from the data-annotate attribute of <html>.
//
// Marks belong to the page, so they scroll with it, and a reload removes them.

(() => {
  const SVG = "http://www.w3.org/2000/svg";
  const TOOLS = { p: ["pen", "Pen"], a: ["arrow", "Arrow"], r: ["box", "Box"], o: ["circle", "Circle"] };
  const YOURS = "#ff4d6d", CLAUDES = "#ffc107";
  let layer, bar, tool = "pen", drawing = false, current = null, count = 0;

  const make = (name, attributes, parent) => {
    const element = document.createElementNS(SVG, name);
    for (const key in attributes) element.setAttribute(key, attributes[key]);
    parent?.append(element);
    return element;
  };

  // The layer starts at the page's upper left corner and shows everything drawn outside
  // its own box, so it never makes the page longer.
  function ready() {
    if (layer?.isConnected) return;
    layer = make("svg", { id: "annotate-layer", width: 1, height: 1 });
    layer.style.cssText = "all:initial;position:absolute;left:0;top:0;width:1px;height:1px;overflow:visible;z-index:2147483646;pointer-events:none";
    document.documentElement.append(layer);
  }

  const origin = () => layer.getBoundingClientRect();

  // from and to are two corners, or the ends of an arrow, in layer coordinates.
  function shape(kind, from, to, group) {
    const [x, y] = [Math.min(from[0], to[0]), Math.min(from[1], to[1])];
    const [w, h] = [Math.abs(to[0] - from[0]), Math.abs(to[1] - from[1])];
    if (kind === "box") return make("rect", { x, y, width: w, height: h, rx: 6 }, group);
    if (kind === "circle") return make("ellipse", { cx: x + w / 2, cy: y + h / 2, rx: w / 2, ry: h / 2 }, group);
    const angle = Math.atan2(to[1] - from[1], to[0] - from[0]), size = Math.min(18, 6 + Math.hypot(w, h) / 4);
    const side = (turn) => `L${to[0] - size * Math.cos(angle + turn)} ${to[1] - size * Math.sin(angle + turn)}`;
    return make("path", { d: `M${from}L${to}${side(0.5)}M${to}${side(-0.5)}` }, group);
  }

  function group(color, id) {
    ready();
    const element = make("g", {
      id: id || `mark-${++count}`, class: "annotate-mark", fill: "none", stroke: color, "stroke-width": 4,
      "stroke-linecap": "round", "stroke-linejoin": "round", "pointer-events": "visiblePainted",
    }, layer);
    element.style.filter = "drop-shadow(0 0 1.5px #000)"; // visible on any background
    return element;
  }

  function label(text, x, y, color, parent) {
    const words = make("text", {
      x, y, fill: color, stroke: "#000", "stroke-width": 4, "paint-order": "stroke", "font-size": 18, "font-weight": 700, "font-family": "sans-serif",
    }, parent);
    words.textContent = text;
  }

  // ---- You ----

  function choose(name) {
    tool = name;
    for (const button of bar?.querySelectorAll("button[data-tool]") || []) {
      button.style.background = button.dataset.tool === name ? "#7aa2f7" : "#3b4261";
      button.style.color = button.dataset.tool === name ? "#1a1b26" : "#d5dcfa";
    }
  }

  const undo = () => [...layer.querySelectorAll(".annotate-mark")].pop()?.remove();
  const clear = () => layer.querySelectorAll(".annotate-mark").forEach((mark) => mark.remove());

  function toggle(on = !drawing) {
    ready();
    drawing = on;
    current = null;
    document.getElementById("annotate-pad")?.remove();
    bar?.remove();
    bar = null;
    if (!on) return;
    // Catches the mouse, so that the page does not react to drawing.
    const pad = document.createElement("div");
    pad.id = "annotate-pad";
    pad.style.cssText = "all:initial;position:fixed;inset:0;z-index:2147483645;cursor:crosshair;touch-action:none";
    pad.addEventListener("pointerdown", down);
    pad.addEventListener("pointermove", move);
    pad.addEventListener("pointerup", up);
    bar = document.createElement("div");
    bar.id = "annotate-bar";
    bar.style.cssText = "all:initial;position:fixed;top:10px;left:50%;transform:translateX(-50%);z-index:2147483647;display:flex;gap:6px;padding:8px;background:#1a1b26;border:1px solid #7aa2f7;border-radius:10px";
    const button = (text, key, action, name) => {
      const element = document.createElement("button");
      element.style.cssText = "all:initial;font:600 14px sans-serif;padding:6px 10px;border-radius:6px;background:#3b4261;color:#d5dcfa;cursor:pointer;white-space:nowrap";
      element.textContent = `${text} (${key})`;
      if (name) element.dataset.tool = name;
      element.addEventListener("click", action);
      bar.append(element);
    };
    for (const key in TOOLS) button(TOOLS[key][1], key, () => choose(TOOLS[key][0]), TOOLS[key][0]);
    button("Undo", "u", undo);
    button("Clear", "c", clear);
    button("Done", "Esc", () => toggle(false));
    document.documentElement.append(pad, bar);
    choose(tool);
  }

  const place = (event) => [event.clientX - origin().x, event.clientY - origin().y];

  function down(event) {
    if (event.button !== 0) return;
    event.preventDefault();
    try { event.target.setPointerCapture(event.pointerId); } catch {}
    const from = place(event);
    current = { from, points: [from], group: group(YOURS) };
  }

  function move(event) {
    if (!current) return;
    if (!(event.buttons & 1)) return up(event); // released outside the window
    const at = place(event);
    current.group.replaceChildren();
    if (tool === "pen") {
      current.points.push(at);
      make("path", { d: "M" + current.points.join("L") }, current.group);
    } else {
      shape(tool, current.from, at, current.group);
    }
  }

  function up() {
    if (current && !current.group.firstChild) current.group.remove(); // only a click
    current = null;
  }

  addEventListener("keydown", (event) => {
    const key = event.key.toLowerCase();
    const plain = !event.ctrlKey && !event.altKey && !event.metaKey;
    let action;
    if (key === "d" && event.ctrlKey && !event.altKey && !event.metaKey && !event.shiftKey) action = () => toggle();
    else if (drawing && key === "escape") action = () => toggle(false);
    else if (drawing && (key === "u" && plain || key === "z" && event.ctrlKey)) action = undo;
    else if (drawing && key === "c" && plain) action = clear;
    else if (drawing && plain && TOOLS[key]) action = () => choose(TOOLS[key][0]);
    if (!action) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    action();
  }, true);

  // ---- Claude ----

  // Places are parts of the window, or of the element "on": 0 is left or top, 1 is
  // right or bottom.
  function add(mark) {
    const target = mark.on && document.querySelector(mark.on);
    if (mark.on && !target) throw new Error(`nothing matches ${mark.on}`);
    const box = target ? target.getBoundingClientRect() : { x: 0, y: 0, width: innerWidth, height: innerHeight };
    const color = mark.color || CLAUDES, element = group(color, mark.id);
    const at = (x, y) => [box.x + x * box.width - origin().x, box.y + y * box.height - origin().y];
    const from = at(mark.x, mark.y), kind = mark.type || "circle";
    if (kind === "text") {
      label(mark.label, ...from, color, element);
    } else {
      const to = kind === "arrow" ? at(mark.x2, mark.y2) : at(mark.x + mark.w, mark.y + mark.h);
      if (![...from, ...to].every(Number.isFinite)) { element.remove(); throw new Error("a place is missing"); }
      shape(kind, from, to, element);
      if (mark.label) label(mark.label, Math.min(from[0], to[0]), Math.max(18, Math.min(from[1], to[1]) - 8), color, element);
    }
    return element.id;
  }

  function list() {
    return [...layer.querySelectorAll(".annotate-mark")].map((mark) => {
      const box = mark.firstChild.getBoundingClientRect(), part = (number) => Math.round(number * 1000) / 1000;
      const under = document.elementsFromPoint(box.x + box.width / 2, box.y + box.height / 2)
        .find((element) => !element.closest("#annotate-layer, #annotate-pad, #annotate-bar"));
      return {
        id: mark.id, by: mark.getAttribute("stroke") === YOURS ? "user" : "claude",
        x: part(box.x / innerWidth), y: part(box.y / innerHeight), w: part(box.width / innerWidth), h: part(box.height / innerHeight),
        over: under && under.tagName.toLowerCase() + (under.id && `#${under.id}`),
        text: under && (under.alt || under.innerText || "").trim().slice(0, 120),
      };
    });
  }

  document.addEventListener("annotate", (event) => {
    let answer;
    try {
      ready();
      const { add: marks = [], remove, clear: all } = JSON.parse(event.detail);
      if (all) clear();
      if (remove) document.getElementById(remove)?.closest(".annotate-mark")?.remove();
      const before = new Set(layer.children);
      try {
        marks.forEach(add);
      } catch (error) { // all of them or none
        [...layer.children].forEach((mark) => before.has(mark) || mark.remove());
        throw error;
      }
      answer = list();
    } catch (error) {
      answer = { error: error.message };
    }
    document.documentElement.setAttribute("data-annotate", JSON.stringify(answer));
  });
})();
