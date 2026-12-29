#!/usr/bin/env python3
"""check_defold_touch: the on-screen controls (L-stick, door, MENU) in the real game window.

Runs the built Defold game under Xvfb and gives it fingers from a script, one simulation step per
picture (defold/main/touch_script.lua): they go through defold/touch/touch.gui_script, Defold-Input
and the engine's own picking, and the test reads back what the game got.

- where the controls sit, standing up (412x840) and lying down (840x412);
- a press anywhere in the stick area sets a new neutral centre, dragging walks relative to it,
  and another finger cannot move that centre;
- walking and opening doors with two fingers, each let go on its own, and very short taps;
- MENU only opens and closes the menu, on every screen; the stick moves in it and the door chooses;
- touching the picture does nothing on the title, on PUSH START and in the pause menu;
- Esc and the phone's Back key toggle the menu on the title and in play, and only QUIT in the
  menu closes the game. It ends the process at once, as on Android (main/quit.lua);
- turning the phone lets go of everything and moves the controls.

    python3 tests/check_defold_touch.py [--no-build]
Needs tools/defold/build.sh and xvfb-run.
"""

import os
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECTC = ROOT / "defold" / "build" / "default" / "game.projectc"
LEGACY_DIR = Path("/opt/defold")
DEFAULT_DIR = LEGACY_DIR if (LEGACY_DIR / "VERSION").is_file() else Path(
    os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")
) / "defold"
ENGINE = Path(os.environ.get("DEFOLD_DIR", DEFAULT_DIR)) / "dmengine"

# The accepted layout: middles in window pixels, how far the stick's edge is, and the picture.
UPRIGHT = {"size": (412, 840), "stick": (104, 704), "door": (318, 704), "menu": (206, 590), "picture": (0, 24, 412)}
LYING = {"size": (840, 412), "stick": (130, 268), "door": (710, 268), "menu": (710, 60), "picture": (260, 0, 320)}
EDGE = 70


class Script:
    """Fingers over time, and what must come of them."""

    def __init__(self, name, layout, scene=None, quits=False):
        self.name, self.at, self.scene, self.quits = name, layout, scene, quits
        self.lines = [f"0 size {layout['size'][0]} {layout['size'][1]}"]
        self.now = 40  # the window has its size by then
        self.wants = []

    def point(self, where, dx=0, dy=0):
        if where == "picture":  # dx, dy in the 224x288 picture
            x, y, width = self.at["picture"]
            return x + dx * width / 224, y + dy * width / 224
        return self.at[where][0] + dx, self.at[where][1] + dy

    def finger(self, how, where, dx=0, dy=0, finger=0, mouse=False):
        x, y = self.point(where, dx, dy)
        who = "mouse" if mouse else f"finger {finger}"
        self.lines.append(f"{self.now} {who} {how} {x:g} {y:g}")

    def wait(self, steps):
        self.now += steps

    def want(self, what, mode=None, menu=None, keys=None):
        """After a few more steps the game must be so (None: any)."""
        self.now += 4
        self.wants.append(("now", self.now, what, mode, menu, keys))
        self.now += 1

    def tap(self, where, dx=0, dy=0, steps=4, mouse=False):
        self.finger("down", where, dx, dy, mouse=mouse)
        self.now += steps
        self.finger("up", where, dx, dy, mouse=mouse)

    def push(self, dx, dy=0):
        self.finger("down", "stick")
        self.wait(1)
        self.finger("move", "stick", dx, dy)

    def swipe(self, dx, dy=0):
        self.push(dx, dy)
        self.wait(4)
        self.finger("up", "stick", dx, dy)

    def want_seen(self, since, what, keys):
        """Between step `since` and now the game must have had exactly these keys, one after another."""
        self.wants.append(("seen", (since, self.now), what, None, None, keys))

    def run(self):
        with tempfile.TemporaryDirectory(prefix="defold-touch-") as tmp:
            script, log, args = (Path(tmp) / n for n in ("script", "log", "args"))
            script.write_text("\n".join(self.lines + [f"{self.now + 5} end"]) + "\n")
            args.write_text(f"touch_script\t{script}\ntouch_log\t{log}\n" + (f"scene\t{self.scene}\n" if self.scene else ""))
            proc = subprocess.run(
                ["xvfb-run", "-a", "-s", "-screen 0 900x900x24", str(ENGINE), "--config=mappy.touch_controls=1",
                 "--config=mappy.direct_quit=1",
                 f"--config=mappy.args_file={args}", str(PROJECTC)],
                capture_output=True, text=True, timeout=120)
            rows = [line.split() for line in log.read_text().splitlines()] if log.exists() else []
        old = [int(r[1]) for r in rows if r[0] == "old-picture"]
        failures = self.check([r for r in rows if r[0] != "old-picture"], proc)
        if old:
            failures.append(f"{self.name}: the screen shows an old picture at {len(old)} steps, first {old[0]}")
        return failures

    def check(self, rows, proc):
        if not rows:
            tail = "\n".join((proc.stdout + proc.stderr).splitlines()[-8:])
            return [f"{self.name}: the game wrote nothing (exit status {proc.returncode})\n{tail}"]
        rows = [(int(r[0]), *r[1:]) for r in rows]

        def at(step):
            return [r for r in rows if r[0] <= step][-1]

        failures = []
        quit_by_player = "mappy: quit at once" in proc.stdout + proc.stderr
        if quit_by_player != self.quits or proc.returncode != 0:
            failures.append(f"{self.name}: the game {'did' if quit_by_player else 'did not'} quit, exit status {proc.returncode}")
        size = "x".join(map(str, self.at["size"]))
        if at(self.now)[1] != size:
            failures.append(f"{self.name}: the window is {at(self.now)[1]}, not {size}")
        for kind, when, what, mode, menu, keys in self.wants:
            if kind == "seen":
                got = [r[4] for r in rows if when[0] < r[0] <= when[1]]
                got = [k for i, k in enumerate(got) if k != "-" and (i == 0 or got[i - 1] != k)]
                if got != keys:
                    failures.append(f"{self.name}: {what}: want {keys}, got {got}")
                continue
            _, _, got_mode, got_menu, got_keys = at(when)
            for label, want, got in (("screen", mode, got_mode), ("menu", menu, got_menu), ("held", keys, got_keys)):
                if want is not None and want != got:
                    failures.append(f"{self.name}: step {when}: {what}: {label} is {got}, not {want}")
        return failures


def start_script(name, layout, mouse):
    s = Script(name, layout)
    s.want("opens on the title", "attract", "-", "-")
    for x, y in ((112, 100), (20, 270), (112, 156)):
        s.tap("picture", x, y, mouse=mouse)
        s.want("the title takes no touch on the picture", "attract", "-", "-")
    s.tap("stick", -EDGE, mouse=mouse)
    s.want("the stick does not start", "attract")
    s.tap("menu", mouse=mouse)
    s.want("MENU opens the menu on the title", "attract", "menu0", "-")
    s.tap("picture", 112, 132, mouse=mouse)
    s.want("which takes no touch on the picture", "attract", "menu0", "-")
    s.swipe(0, EDGE)
    s.want("QUIT is the second row", "attract", "menu2")
    s.swipe(0, EDGE)
    s.want("and RESUME follows it", "attract", "menu0")
    s.tap("menu", mouse=mouse)
    s.want("MENU closes it", "attract", "-", "-")
    s.wait(4)
    s.tap("menu", mouse=mouse)
    s.wait(4)
    s.tap("door", mouse=mouse)
    s.want("the door chooses RESUME and starts nothing", "attract", "-", "-")
    s.wait(4)
    s.tap("door", mouse=mouse)
    s.want("the door leaves the title", "credit")
    s.wait(75)  # PUSH START slides in
    s.tap("picture", 112, 92, mouse=mouse)
    s.want("PUSH START takes no touch on the picture", "credit", "-", "-")
    s.tap("menu", mouse=mouse)
    s.want("MENU opens the menu on PUSH START", "credit", "menu0", "-")
    s.tap("menu", mouse=mouse)
    s.want("and closes it", "credit", "-", "-")
    s.wait(4)
    s.tap("door", mouse=mouse)
    s.want("the door starts the game", "story_intro")
    s.tap("menu", mouse=mouse)
    s.want("the menu opens over the story too", "story_intro", "menu0", "-")
    return s


def play_script(name, layout):
    s = Script(name, layout, scene="play")
    s.want("in the game", "play", "-", "-")
    # The old right edge becomes the new centre. Keep tracking outside the stick area.
    s.finger("down", "stick", EDGE)
    s.want("touching the old right edge does not walk", keys="-")
    s.finger("move", "stick", 2 * EDGE)
    s.want("dragging right past the area walks right", keys="p1_right")
    s.wait(30)
    s.want("for as long as it is touched", keys="p1_right")
    s.finger("move", "stick", EDGE)
    s.want("back at the exact press point stops", keys="-")
    s.finger("move", "stick")
    s.want("the original centre is now to the left", keys="p1_left")
    s.finger("move", "stick", 2 * EDGE)
    s.want("sliding over turns round", keys="p1_right")
    s.finger("up", "stick", 2 * EDGE)
    s.want("letting go stops", keys="-")
    # A new origin outside the original base, even while another finger lands in the same area.
    s.finger("down", "stick", -EDGE, -105)
    s.want("a new press starts at rest", keys="-")
    s.finger("move", "stick", 0, -105)
    s.want("dragging from outside the old base", keys="p1_right")
    s.finger("down", "stick", EDGE, finger=1)
    s.wait(1)
    s.finger("move", "stick", 0, finger=1)
    s.want("another finger cannot take the stick", keys="p1_right")
    s.finger("up", "stick", 0, finger=1)
    s.want("lifting the second finger keeps walking", keys="p1_right")
    s.finger("up", "stick", 0, -105)
    s.want("lifting the owner stops", keys="-")
    since = s.now
    for side in (1, -1, 1, -1):
        s.swipe(side * EDGE)
        s.wait(5)
    s.want_seen(since, "quick changes of side", ["p1_right", "p1_left"] * 2)
    s.wait(5)
    since = s.now
    s.finger("tap", "stick", EDGE)
    s.wait(10)
    s.want_seen(since, "an edge tap without a drag never walks", [])
    # Two fingers, each let go on its own, in both orders.
    s.push(EDGE)
    s.want("walking", keys="p1_right")
    s.finger("down", "door", finger=1)
    s.want("a second finger opens a door", keys="p1_right+p1_button")
    s.finger("up", "door", finger=1)
    s.want("walking goes on", keys="p1_right")
    s.finger("down", "door", finger=1)
    s.wait(4)
    s.finger("up", "stick", EDGE)
    s.want("the door stays held", keys="p1_button")
    s.finger("up", "door", finger=1)
    s.want("all let go", keys="-")
    s.wait(4)
    since = s.now
    s.finger("tap", "door")
    s.wait(10)
    s.want_seen(since, "a very short press of the door", ["p1_button"])
    # The mouse must work again after lifting the last real finger.
    s.finger("down", "stick", mouse=True)
    s.wait(1)
    s.finger("move", "stick", EDGE, mouse=True)
    s.want("mouse drag after touch", keys="p1_right")
    s.finger("up", "stick", EDGE, mouse=True)
    s.want("mouse release after touch", keys="-")
    since = s.now
    s.tap("door", mouse=True)
    s.wait(6)
    s.want_seen(since, "mouse door after touch", ["p1_button"])
    # The picture, during play and under the pause menu.
    s.tap("picture", 112, 156)
    s.want("the picture takes no touch during play", "play", "-", "-")
    s.tap("menu", -20)  # In portrait, the left part of MENU overlaps the stick area.
    s.want("MENU opens the pause menu", "play", "menu0", "-")
    for y in (132, 156, 180):
        s.tap("picture", 112, y)
        s.want("the menu takes no touch on the picture", "play", "menu0", "-")
    s.swipe(0, EDGE)
    s.want("the stick moves down", menu="menu1")
    s.swipe(-40, EDGE)
    s.want("also pushed a little aside", menu="menu2")
    s.swipe(0, -EDGE)
    s.want("and up", menu="menu1")
    s.swipe(0, -EDGE)
    s.want("up again", menu="menu0")
    s.tap("door")
    s.want("the door chooses RESUME", "play", "-", "-")
    s.tap("menu")
    s.want("the menu again", menu="menu0")
    s.tap("menu")
    s.want("MENU closes it", "play", "-", "-")
    s.wait(4)
    s.tap("menu")
    s.wait(4)
    s.swipe(0, -EDGE)
    s.want("up from RESUME is QUIT", "play", "menu2")
    s.tap("menu")
    s.want("MENU on QUIT still only closes it", "play", "-", "-")
    s.wait(4)
    s.tap("menu")
    s.wait(4)
    s.swipe(0, EDGE)
    s.wait(4)
    s.tap("door")
    s.want("the door chooses END GAME", "credit", "-", "-")
    return s


def mouse_script():
    s = Script("mouse drag", UPRIGHT, scene="play")
    # The lower margin, just to the right and then to the left of the halfway line.
    s.finger("down", "stick", 110, 110, mouse=True)
    s.wait(1)
    s.finger("move", "stick", 0, 110, mouse=True)
    s.want("dragging in from the right half does nothing", keys="-")
    s.finger("up", "stick", 0, 110, mouse=True)
    s.wait(1)
    s.finger("down", "stick", 95, 110, mouse=True)
    s.want("mouse press starts at rest", keys="-")
    s.finger("move", "stick", 0, 110, mouse=True)
    s.want("dragging left from the bottom of the area", keys="p1_left")
    s.finger("up", "stick", 0, 110, mouse=True)
    s.want("mouse release stops", keys="-")
    return s


def key(s, name, how="tap"):
    s.lines.append(f"{s.now} key {name} {how}")


def quit_key_scripts(action, label):
    title = Script(f"{label} on the title, then QUIT", UPRIGHT, quits=True)
    title.want("opens on the title", "attract", "-", "-")
    key(title, action)
    title.want(f"short {label} opens the menu", "attract", "menu0")
    key(title, action)
    title.want(f"short {label} closes it", "attract", "-")
    key(title, action)
    title.wait(4)
    title.swipe(0, EDGE)
    title.want("on QUIT", "attract", "menu2")
    title.tap("door")
    title.wait(60)
    play = Script(f"{label} in play, then QUIT", UPRIGHT, scene="play", quits=True)
    play.want("in the game", "play", "-", "-")
    key(play, action)
    play.want(f"short {label} opens the pause menu", "play", "menu0")
    key(play, action)
    play.want(f"short {label} closes it", "play", "-")
    key(play, action, "down")
    play.want(f"held {label} opens it only once", "play", "menu0")
    key(play, action, "up")
    play.wait(3)
    key(play, action, "down")
    play.wait(3)
    key(play, action, "up")
    play.want(f"{label} closes it", "play", "-")
    play.tap("menu")
    play.wait(4)
    for _ in range(2):
        play.swipe(0, EDGE)
        play.wait(4)
    play.want("on QUIT", "play", "menu2")
    play.tap("door")
    play.wait(60)
    return [title, play]


def turn_script():
    s = Script("turning the phone", UPRIGHT, scene="play")
    s.push(EDGE)
    s.want("walking", keys="p1_right")
    s.at = LYING
    s.lines.append(f"{s.now} size {LYING['size'][0]} {LYING['size'][1]}")
    s.wait(20)
    s.want("turning lets go", keys="-")
    s.finger("up", "stick", EDGE)
    s.wait(4)
    s.push(-EDGE)
    s.want("the stick works in its new place", keys="p1_left")
    s.finger("down", "door", finger=1)
    s.want("so does the door", keys="p1_left+p1_button")
    return s


def static_checks():
    """What the run above cannot see: the engine's own events, and the web page."""
    failures = []
    binding = (ROOT / "defold" / "input" / "game.input_binding").read_text()
    for source, action in (("MOUSE_BUTTON_LEFT", "touch"), ("TOUCH_MULTI", "touch_multi"),
                           ("KEY_BACK", "key_back"), ("KEY_ESC", "key_esc")):
        if not re.search(rf'input: {source}\s+action: "{action}"\s', binding):
            failures.append(f"game.input_binding: {source} is not bound to {action}")
    page = (ROOT / "tools" / "defold" / "web-page.py").read_text()
    if 'engine_arguments.push("--config=mappy.touch_controls=1")' not in page:
        failures.append("web-page.py: the page does not turn the on-screen controls on")
    return failures


def main():
    if "--no-build" not in sys.argv[1:]:
        subprocess.run(["bash", str(ROOT / "tools" / "defold" / "build.sh")], check=True)
    scripts = [start_script("start, standing up", UPRIGHT, False), start_script("start, lying down, mouse", LYING, True),
               play_script("play, standing up", UPRIGHT), play_script("play, lying down", LYING), turn_script(),
               mouse_script(), *quit_key_scripts("key_back", "Back"), *quit_key_scripts("key_esc", "Esc")]
    failures = static_checks()
    with ThreadPoolExecutor(3) as pool:
        for result in pool.map(Script.run, scripts):
            failures += result
    for failure in failures:
        print("FAIL:", failure)
    if failures:
        return 1
    print(f"ok: the on-screen controls do what was agreed ({sum(len(s.wants) for s in scripts)} checks in "
          f"{len(scripts)} runs of the game window)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
