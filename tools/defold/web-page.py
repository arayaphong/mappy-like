#!/usr/bin/env python3
"""web-page: pack the web bundle into one HTML file that runs by opening it (no web server).

    python3 tools/defold/web-page.py [BUNDLE_DIR] [OUT.html]

Defaults: build/defold-bundle/wasm-web/Mappy -> build/defold-bundle/wasm-web/mappy.html.
tools/defold/bundle.sh wasm-web calls it. The page holds the game's assets: keep it out of Git.
"""

import base64
import gzip
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUNDLE = ROOT / "build" / "defold-bundle" / "wasm-web" / "Mappy"

PAGE = """<!DOCTYPE html>
<html lang="th">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Mappy</title>
<meta name="claude:search" content="Mappy, a playable platform arcade game with a mouse policeman, cats, doors and trampolines. Tap to start, then play with the on-screen buttons or the keyboard, with sound. A phone-shaped screen with the pixel-art game on top and its buttons below; fills the screen on a real phone. Test build of the web version.">
<style>
* { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
html, body { margin: 0; height: 100%; overflow: hidden; background: #2b4c9b; }
body { display: grid; place-items: center; font: 17px/1.8 system-ui, sans-serif; color: #fff;
  user-select: none; -webkit-user-select: none; touch-action: none; }
/* A phone standing on the page; on a real phone (below) it is the whole screen. */
#phone { position: relative; overflow: hidden; background: #000; height: min(100dvh - 24px, 844px);
  aspect-ratio: 390 / 844; border: 9px solid #111827; border-radius: 44px; padding: 26px 0 18px;
  display: grid; grid-template: "screen screen screen" auto "pad start door" 1fr / 4fr 2.4fr 3fr; }
#screen { grid-area: screen; display: grid; place-items: center; }
/* !important: the engine sets a size of its own, wrong on screens with more pixels per point. */
#canvas { display: block; outline: none; width: var(--w) !important; height: var(--h) !important; }
#pad, #door, #start { border: 0; padding: 0; color: #fff; font: 700 17px/1 system-ui, sans-serif;
  touch-action: none; cursor: pointer; }
#start { grid-area: start; place-self: center; width: 76px; height: 44px; font-size: 15px;
  border-radius: 22px; background: #374151; }
#pad { grid-area: pad; place-self: center; display: flex; width: 90%; height: min(86%, 100px);
  border-radius: 24px; overflow: hidden; background: #1e3a8a; }
#pad span { flex: 1; display: grid; place-items: center; }
#pad svg { width: 34px; fill: #fff; }
#pad span + span { border-left: 2px solid #000; }
#door { grid-area: door; place-self: center; height: min(86%, 100px); aspect-ratio: 1; border-radius: 50%;
  background: #dc2626; }
#pad .down { background: #3b82f6; }
#door.down, #start.down { filter: brightness(1.6); }
#cover { position: absolute; inset: 0; border: 0; padding: 20px; background: #000; color: inherit; font: inherit;
  cursor: pointer; }
#cover[hidden] { display: none; }
#cover b { font-size: 26px; }
.touch { display: none; }
@media (pointer: coarse) { .touch { display: inline; } .keys { display: none; } }
@media (pointer: coarse), (max-width: 480px) {
  #phone { width: 100vw; height: 100dvh; aspect-ratio: auto; border: 0; border-radius: 0; padding: 0 0 12px; }
}
@media (pointer: coarse) and (orientation: landscape) {
  #phone { padding: 0; grid-template: "pad screen start" 1fr "pad screen door" 1.6fr / 1fr auto 1fr; }
}
</style>
</head>
<body>
<main id="phone">
<div id="screen"><canvas id="canvas" tabindex="1" width="672" height="864"></canvas></div>
<button id="start" tabindex="-1">START</button>
<div id="pad" role="group" aria-label="เดินซ้าย ขวา"><span><svg viewBox="0 0 10 10"><path d="M8 0v10L1 5z"/></svg></span><span><svg viewBox="0 0 10 10"><path d="M2 0v10l7-5z"/></svg></span></div>
<button id="door" tabindex="-1">ประตู</button>
<button id="cover"><b id="cover-title">แตะเพื่อเริ่ม</b><br>
<span class="keys">เดินซ้าย/ขวา: ลูกศร หรือ A D<br>เปิดประตู: Space หรือ Z<br>Start: Enter หรือ 1<br>เมนู Pause: Esc</span>
<span class="touch">เดินด้วยปุ่มลูกศรซ้าย/ขวา<br>เปิดประตูด้วยปุ่มแดง<br>แตะจอเกมหรือ START เพื่อเริ่ม<br>START พักเกมระหว่างเล่น แตะเมนูเลือกได้</span></button>
</main>
@FILES@
<script>
@LOADER@
</script>
<script>
(function () {
  const cover = document.getElementById("cover");
  const title = document.getElementById("cover-title");
  const canvas = document.getElementById("canvas");
  const files = {};
  let state = "ready";

  function stopped(text) {
    state = "stopped";
    title.textContent = text;
    cover.hidden = false;
  }

  async function unpack(el) {
    const packed = Uint8Array.from(atob(el.textContent), c => c.charCodeAt(0));
    el.remove();
    const plain = new Blob([packed]).stream().pipeThrough(new DecompressionStream("gzip"));
    files[el.dataset.name] = await new Response(plain).arrayBuffer();
  }

  function fit() {
    // Standing up, the buttons below the picture keep at least 120 px.
    const beside = matchMedia("(pointer: coarse) and (orientation: landscape)").matches;
    const phone = document.getElementById("phone"), style = getComputedStyle(phone);
    const room = phone.clientHeight - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom);
    const scale = Math.min(beside ? (innerWidth - 280) / 672 : phone.clientWidth / 672, (beside ? room : room - 120) / 864);
    const w = Math.floor(672 * scale), h = Math.floor(864 * scale), ratio = devicePixelRatio || 1;
    canvas.style.setProperty("--w", w + "px");
    canvas.style.setProperty("--h", h + "px");
    canvas.width = Math.floor(w * ratio);
    canvas.height = Math.floor(h * ratio);
  }

  const base = path => path.split("/").pop();
  const text = name => new TextDecoder().decode(files[name]);
  // Every file comes from this page's memory, so the page loads nothing: it runs from disk and
  // on hosts that block other sources, blob: addresses included.
  FileLoader.requestOnce = (url, options, scope) => {
    scope.check();
    const name = base(url), data = files[name];
    if (!data) return Promise.reject(new Error("not in this page: " + url));
    const xhr = { status: 200, readyState: 4, response: options.responseType === "text" ? text(name) : data,
      getResponseHeader: () => null };
    const event = { loaded: data.byteLength, total: data.byteLength };
    FileLoader.notifyProgress(options.progress, data.byteLength, xhr, event, 0);
    return Promise.resolve({ response: xhr.response, url, xhr, event });
  };
  EngineLoader.streamAndInstantiateWasmAsync = EngineLoader.loadAndInstantiateWasmAsync;
  EngineLoader.loadAndRunScriptAsync = async asset => {
    const script = document.createElement("script");
    script.textContent = text(base(asset.url));
    document.body.appendChild(script);
  };
  CUSTOM_PARAMETERS.resize_window_callback = fit;
  CUSTOM_PARAMETERS.start_error = () => stopped("เกมหยุดทำงาน แตะเพื่อเปิดใหม่");

  // The engine tells the page nothing when the game quits: its loop just stops asking for frames.
  // A hidden tab keeps its asked-for frame waiting, so it does not look like a quit.
  let waiting = 0;
  const ask = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = callback => {
    waiting++;
    return ask(time => { waiting--; callback(time); });
  };
  setInterval(() => {
    if (state === "running" && waiting === 0) stopped("จบเกมแล้ว แตะเพื่อเปิดใหม่");
  }, 250);


  // The game starts on a click: browsers allow sound, and give the page the keyboard, only then.
  cover.addEventListener("click", async () => {
    if (state === "stopped") return location.reload();
    if (state !== "ready") return;
    state = "loading";
    title.textContent = "กำลังโหลด...";
    try {
      await Promise.all([...document.querySelectorAll("script[data-name]")].map(unpack));
      fit();
      await EngineLoader.load("canvas", "Mappy");
      if (state !== "loading") return;
      state = "running";
      cover.hidden = true;
      canvas.focus();
    } catch (error) {
      console.error(error);
      stopped("เปิดเกมไม่ได้ แตะเพื่อลองใหม่");
    }
  });
  addEventListener("pointerdown", () => { if (state === "running") canvas.focus(); });

  // The buttons press keys of the keyboard, so the game itself knows nothing about them.
  const KEYS = { left: ["ArrowLeft", 37], right: ["ArrowRight", 39], door: ["Space", 32], start: ["Enter", 13] };
  const pressed = {}; // key -> when it went down
  function send(type, name) {
    const [code, keyCode] = KEYS[name];
    canvas.dispatchEvent(new KeyboardEvent(type, { code, key: code === "Space" ? " " : code, keyCode, which: keyCode,
      bubbles: true, cancelable: true }));
  }
  function press(name, el) {
    if (state !== "running") return;
    el.classList.add("down");
    pressed[name] = performance.now();
    send("keydown", name);
  }
  function release(name, el) {
    el.classList.remove("down");
    const since = pressed[name];
    // A very short tap stays down long enough for the game to see it.
    setTimeout(() => { if (pressed[name] === since) send("keyup", name); }, Math.max(0, 60 - (performance.now() - since)));
  }
  function button(el, pick) {
    let now = null;
    const change = next => {
      if (next === now) return;
      if (now) release(...now);
      now = next;
      if (now) press(...now);
    };
    el.addEventListener("pointerdown", e => { e.preventDefault(); el.setPointerCapture(e.pointerId); change(pick(e)); });
    el.addEventListener("pointermove", e => { if (now) change(pick(e)); });
    for (const type of ["pointerup", "pointercancel", "lostpointercapture"]) el.addEventListener(type, () => change(null));
    el.addEventListener("contextmenu", e => e.preventDefault());
  }
  for (const name of ["door", "start"]) {
    const el = document.getElementById(name), key = [name, el];
    button(el, () => key);
  }
  // One pad for both ways: the thumb slides from left to right without lifting.
  const pad = document.getElementById("pad"), ways = [["left", pad.children[0]], ["right", pad.children[1]]];
  button(pad, e => { const r = pad.getBoundingClientRect(); return ways[e.clientX < r.left + r.width / 2 ? 0 : 1]; });
  fit();
})();
</script>
</body>
</html>
"""

def main():
    bundle = Path(sys.argv[1]) if len(sys.argv) > 1 else BUNDLE
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else bundle.parent / "mappy.html"
    files = sorted(bundle.glob("*.wasm")) + sorted(bundle.glob("*_wasm.js")) + sorted((bundle / "archive").iterdir())
    if len(files) < 4:
        print(f"web-page: no web bundle in {bundle}; run tools/defold/bundle.sh wasm-web", file=sys.stderr)
        return 1
    tags = []
    for path in files:
        data = base64.b64encode(gzip.compress(path.read_bytes(), 9, mtime=0)).decode()
        tags.append(f'<script type="text/plain" data-name="{path.name}">{data}</script>')
    loader = (bundle / "dmloader.js").read_text()
    if "</script" in loader:
        print("web-page: dmloader.js holds </script", file=sys.stderr)
        return 1
    out.write_text(PAGE.replace("@LOADER@", loader).replace("@FILES@", "\n".join(tags)))
    print(f"web-page: {out} ({out.stat().st_size / 1e6:.1f} MB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
