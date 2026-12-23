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
<meta name="claude:search" content="Mappy, a playable platform arcade game with a mouse policeman, cats, doors and trampolines. Play with the on-screen stick, door and menu buttons or the keyboard, with sound. A phone-shaped screen with the pixel-art game on top and its controls below; fills the screen on a real phone. Test build of the web version.">
<style>
* { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
html, body { margin: 0; height: 100%; overflow: hidden; background: #2b4c9b; }
body { display: grid; place-items: center; font: 17px/1.8 system-ui, sans-serif; color: #fff;
  user-select: none; -webkit-user-select: none; touch-action: none; }
/* A phone standing on the page; on a real phone (below) it is the whole screen. */
#phone { position: relative; overflow: hidden; background: #000; height: min(100dvh - 24px, 844px);
  aspect-ratio: 390 / 844; border: 9px solid #111827; border-radius: 44px; }
/* !important: the engine sets a size of its own, wrong on screens with more pixels per point. */
#canvas { display: block; outline: none; width: var(--w) !important; height: var(--h) !important; }
#cover { position: absolute; inset: 0; border: 0; padding: 20px; background: #000; color: inherit; font: inherit;
  cursor: pointer; }
#cover[hidden] { display: none; }
#cover b { font-size: 26px; }
.touch { display: none; }
@media (pointer: coarse) { .touch { display: inline; } .keys { display: none; } }
@media (pointer: coarse), (max-width: 480px) {
  #phone { width: 100vw; height: 100dvh; aspect-ratio: auto; border: 0; border-radius: 0; }
}
</style>
</head>
<body>
<main id="phone">
<canvas id="canvas" tabindex="1" width="672" height="864"></canvas>
<button id="cover"><b id="cover-title">แตะเพื่อเริ่ม</b><br>
<span class="keys">เดินซ้าย/ขวา: ลูกศร หรือ A D<br>เปิดประตู: Space หรือ Z<br>Start: Enter หรือ 1<br>เมนู Pause: Esc</span>
<span class="touch">แตะพื้นที่ควบคุมฝั่งซ้ายแล้วลากเพื่อเดิน<br>ยกนิ้วเพื่อหยุด<br>เปิดประตูด้วยปุ่มรูปประตู<br>MENU เริ่มเกม และพักเกมระหว่างเล่น<br>ในเมนูเลื่อนด้วยก้าน เลือกด้วยปุ่มประตู</span></button>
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
    // The canvas is the whole phone: the game itself places the picture and its controls.
    const phone = document.getElementById("phone"), ratio = devicePixelRatio || 1;
    const w = phone.clientWidth, h = phone.clientHeight;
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
  // The page is shaped like a phone everywhere, so the game's on-screen controls always show.
  CUSTOM_PARAMETERS.engine_arguments.push("--config=mappy.touch_controls=1");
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


  // Defold samples the keyboard once per frame. If Escape goes up before
  // that sample, deliver its release just after the frame. A blur cancels
  // the press immediately so it cannot trigger Pause or Quit on return.
  let escapeDown = false, releasePending = false, escapeFrame = null;
  function releaseEscape() {
    if (!escapeDown) return;
    escapeDown = releasePending = false;
    escapeFrame = null;
    window.dispatchEvent(new KeyboardEvent("keyup", {
      key: "Escape", code: "Escape", keyCode: 27, which: 27
    }));
  }
  addEventListener("keydown", e => {
    if (state !== "running" || e.key !== "Escape" || e.repeat || document.activeElement !== canvas) return;
    escapeDown = true;
    releasePending = false;
    const id = ask(() => {
      if (escapeFrame !== id) return;
      escapeFrame = null;
      if (releasePending) releaseEscape();
    });
    escapeFrame = id;
  }, true);
  addEventListener("keyup", e => {
    if (e.key !== "Escape") return;
    if (escapeFrame === null) {
      escapeDown = false;
      return;
    }
    releasePending = true;
    e.stopImmediatePropagation();
  }, true);
  addEventListener("blur", releaseEscape);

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

  canvas.addEventListener("contextmenu", e => e.preventDefault());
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
