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
<meta name="claude:search" content="Mappy, a playable platform arcade game with a mouse policeman, cats, doors and trampolines. Click to start, then play with the keyboard, with sound. Full-window black page with pixel art. Test build of the web version.">
<style>
html, body { margin: 0; height: 100%; background: #000; overflow: hidden; }
body { display: flex; flex-direction: column; align-items: center; justify-content: center; }
#canvas { display: block; outline: none; }
#cover { position: fixed; inset: 0; display: flex; align-items: center; justify-content: center; border: 0;
  background: #000; color: #fff; font: 18px/1.9 system-ui, sans-serif; text-align: center; cursor: pointer; }
#cover[hidden] { display: none; }
#cover b { font-size: 26px; }
</style>
</head>
<body>
<canvas id="canvas" tabindex="1" width="672" height="864"></canvas>
<button id="cover"><span><b id="cover-title">คลิกเพื่อเริ่ม</b><br>
เดินซ้าย/ขวา: ลูกศร หรือ A D<br>เปิดประตู: Space หรือ Z<br>Start: Enter หรือ 1<br>เมนู Pause: Esc</span></button>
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
    const scale = Math.min(innerWidth / 672, innerHeight / 864);
    const w = Math.floor(672 * scale), h = Math.floor(864 * scale), ratio = devicePixelRatio || 1;
    canvas.style.width = w + "px";
    canvas.style.height = h + "px";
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
  CUSTOM_PARAMETERS.start_error = () => stopped("เกมหยุดทำงาน คลิกเพื่อเปิดใหม่");

  // The engine tells the page nothing when the game quits: its loop just stops asking for frames.
  // A hidden tab keeps its asked-for frame waiting, so it does not look like a quit.
  let waiting = 0;
  const ask = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = callback => {
    waiting++;
    return ask(time => { waiting--; callback(time); });
  };
  setInterval(() => {
    if (state === "running" && waiting === 0) stopped("จบเกมแล้ว คลิกเพื่อเปิดใหม่");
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
      stopped("เปิดเกมไม่ได้ คลิกเพื่อลองใหม่");
    }
  });
  addEventListener("pointerdown", () => { if (state === "running") canvas.focus(); });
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
