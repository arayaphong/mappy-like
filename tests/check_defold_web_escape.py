"""Run after tools/defold/bundle.sh wasm-web with Python Playwright and Chromium."""
from pathlib import Path
from shutil import which

from playwright.sync_api import sync_playwright


def main():
    html = Path(__file__).resolve().parents[1] / "build/defold-bundle/wasm-web/mappy.html"
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=which("chromium"), args=["--enable-unsafe-swiftshader"])
        page = browser.new_page()
        page.route("http://localhost/game", lambda route: route.fulfill(path=html))
        page.goto("http://localhost/game")
        cover = page.locator("#cover")
        cover.click()
        cover.wait_for(state="hidden")
        page.wait_for_function("document.activeElement === document.querySelector('#canvas')")
        # Deliver both events in one JS task, so no engine frame can separate them.
        tap = """mode => {
            const events = mode === "held" ? ["keydown"] : ["keydown", "keyup"];
            for (const type of events) {
                document.activeElement.dispatchEvent(new KeyboardEvent(type, {
                    key: "Escape", code: "Escape", keyCode: 27, which: 27, bubbles: true
                }));
            }
            if (mode !== "tap") {
                window.dispatchEvent(new Event("blur"));
                window.dispatchEvent(new Event("focus"));
            }
        }"""
        for mode in ("held", "released"):
            page.evaluate(tap, mode)
            page.wait_for_timeout(1000)
            assert cover.is_hidden(), f"{mode} Escape survived focus loss"
        page.evaluate(tap, "tap")
        cover.wait_for(state="visible", timeout=5000)
        assert "จบเกมแล้ว" in cover.inner_text(), cover.inner_text()
        browser.close()
    print("ok: web Escape cancelled on blur, next same-frame tap quits the title")


if __name__ == "__main__":
    main()
