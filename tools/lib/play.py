"""Scenarios, buttons, screen situations and scripted-play plans.

A scenario is a YAML file tests/masters/NAME.yaml:

    name: idle                 # no-input: no `steps`
    frames: 20000              # ceiling; the recording may stop earlier
    stop: {on: title, count: 2}   # end just before the 2nd time `title` starts
    from: 0                    # first frame kept (optional)
    to: 6311                   # last frame kept (optional; replaces `stop`)

    name: coin-start           # scripted-play: `steps`
    frames: 3000
    steps:
      - on: title
        do: insert-coin
      - on: credit
        do: press start1
      - on: ready
      - on: not ready
        do:
          - hold p1_right 60
          - press p1_button

Each step waits for its situation (`on: NAME` until it is seen, `on: not NAME`
until it is no longer seen), then runs its actions in order. A step may have
only `on:` (just wait) or only `do:`. `not NAME` is true as soon as NAME is
off screen, so wait for NAME first when the point is that it has gone. Actions:
`press BUTTON` (hold 4 frames), `hold BUTTON N`, `release BUTTON`,
`down BUTTON` (and leave it pressed), `wait N`, and `insert-coin` (press coin1).
`play FILE` (FILE under tests/, events `FRAME BUTTON press|release`) applies a
fixed input script on its own frames; it must be the first action of a first
step without `on:`, so its frame numbers are the frames of the run.
tools/mame/trace.lua runs the compiled plan once per VBlank inside MAME and
writes the events it applied; those events, not the script, are what a
program under test receives (--input), so both sides get the same input on
the same frame.

Situations live in tests/masters/situations.yaml. Each is a region of the
upright screen (as the cabinet shows it) and the 64-bit FNV-1a hash of the
same region of the raster (unrotated 288 x 224 0xAARRGGBB) when the
situation is on screen. The region and hash are numbers, not pixels.
"""

import hashlib
from dataclasses import dataclass, field
from pathlib import Path

from master import MASTERS, MasterError

WIDTH, HEIGHT = 288, 224  # raster, unrotated
SCREEN_WIDTH, SCREEN_HEIGHT = 224, 288  # upright, as the cabinet shows it
SITUATIONS = MASTERS / "situations.yaml"
PRESS_FRAMES = 4
BUTTONS = ("coin1", "coin2", "service1", "start1", "start2",
           "p1_left", "p1_right", "p1_button", "p2_left", "p2_right", "p2_button", "service_mode")


def _on_key(value):
    """YAML 1.1 reads the key `on` as true; give it its name back."""
    if isinstance(value, dict):
        return {("on" if key is True else key): _on_key(item) for key, item in value.items()}
    if isinstance(value, list):
        return [_on_key(item) for item in value]
    return value


def yaml_load(path):
    import yaml
    try:
        return _on_key(yaml.safe_load(Path(path).read_text()))
    except yaml.YAMLError as error:
        raise MasterError(f"{path}: {error}") from None


# --- screen geometry and hashing ---------------------------------------------------

def screen_to_raster(box):
    """An upright screen box (x, y, w, h) as the raster box it comes from.

    The upright screen is the raster turned 90 degrees clockwise (Pillow's
    ROTATE_270), so screen (sx, sy) is raster (sy, HEIGHT - 1 - sx).
    """
    x, y, w, h = box
    if x < 0 or y < 0 or x + w > SCREEN_WIDTH or y + h > SCREEN_HEIGHT or w < 1 or h < 1:
        raise MasterError(f"screen box {box} is outside the 224 x 288 screen")
    return (y, HEIGHT - x - w, h, w)


def fnv1a64(raster, box):
    """64-bit FNV-1a of a raster region, row by row, as trace.lua computes it."""
    x, y, w, h = box
    value = 0xCBF29CE484222325
    for row in range(y, y + h):
        start = 4 * (row * WIDTH + x)
        for byte in raster[start:start + 4 * w]:
            value = ((value ^ byte) * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return f"{value:016x}"


@dataclass
class Situation:
    name: str
    what: str
    screen: tuple
    raster: tuple
    hash: str

    def seen(self, raster):
        return fnv1a64(raster, self.raster) == self.hash


def load_situations(path=SITUATIONS):
    data = yaml_load(path) or {}
    result = {}
    for name, entry in data.items():
        screen = tuple(entry["screen"])
        raster = screen_to_raster(screen)
        if tuple(entry.get("raster", raster)) != raster:
            raise MasterError(f"{path}: {name}: raster box {entry['raster']} does not match "
                              f"screen box {list(screen)}")
        result[name] = Situation(name, entry.get("what", ""), screen, raster,
                                 str(entry["fnv1a64"]).lower())
    return result


def situations_file(situations, path):
    """The detector list trace.lua reads (MAPPY_SITUATIONS)."""
    Path(path).write_text("".join(
        f"{s.name} {s.raster[0]} {s.raster[1]} {s.raster[2]} {s.raster[3]} {s.hash}\n"
        for s in situations.values()))


# --- scenarios ------------------------------------------------------------------

@dataclass
class Scenario:
    name: str
    frames: int
    first: int = 0
    last: int | None = None
    stop: tuple | None = None   # (situation, count)
    steps: list = field(default_factory=list)
    checkpoints: dict = field(default_factory=dict)  # name -> (from_frame, to_frame)
    text: str = ""              # the file as written, for its digest

    @property
    def scripted(self):
        return bool(self.steps)

    @property
    def script_sha256(self):
        return hashlib.sha256(self.text.encode()).hexdigest()


def _parse_checkpoints(raw, frames, path):
    if raw is None:
        return {}
    if not isinstance(raw, dict):
        raise MasterError(f"{path}: checkpoints must be a mapping of NAME: [FROM, TO]")
    out = {}
    for cp_name, bounds in raw.items():
        if (not isinstance(cp_name, str) or not isinstance(bounds, (list, tuple))
                or len(bounds) != 2 or not all(isinstance(v, int) for v in bounds)):
            raise MasterError(f"{path}: checkpoint {cp_name!r} needs [FROM, TO] integers")
        a, b = bounds
        if not (0 <= a <= b < frames):
            raise MasterError(f"{path}: checkpoint {cp_name!r} ({a}..{b}) outside 0..{frames - 1}")
        out[cp_name] = (a, b)
    return out


def resolve_checkpoint(scenario_name, checkpoint_name, directory=MASTERS):
    """Return (from_frame, to_frame) for a named checkpoint in NAME.yaml or NAME.timeline.yaml."""
    directory = Path(directory)
    yaml_path = directory / f"{scenario_name}.yaml"
    if yaml_path.exists():
        scenario = load_scenario(scenario_name, directory)
        if checkpoint_name in scenario.checkpoints:
            return scenario.checkpoints[checkpoint_name]
    timeline_path = directory / f"{scenario_name}.timeline.yaml"
    if timeline_path.exists():
        tdata = yaml_load(timeline_path) or {}
        for seg in tdata.get("segments") or []:
            if seg.get("id") == checkpoint_name:
                return int(seg["from"]), int(seg["to"])
    raise MasterError(f"Unknown checkpoint {checkpoint_name!r} for scenario {scenario_name}")


def load_scenario(name, directory=MASTERS):
    path = Path(directory) / f"{name}.yaml"
    if not path.exists():
        raise MasterError(f"No scenario {path}")
    text = path.read_text()
    data = yaml_load(path) or {}
    known = {"name", "frames", "from", "to", "stop", "steps", "checkpoints"}
    if set(data) - known:
        raise MasterError(f"{path}: unknown keys {sorted(set(data) - known)}")
    if data.get("name") != name:
        raise MasterError(f"{path}: name is {data.get('name')!r}, expected {name!r}")
    frames = data.get("frames")
    if not isinstance(frames, int) or frames < 1:
        raise MasterError(f"{path}: frames must be a positive integer")
    first, last = data.get("from", 0), data.get("to")
    if not isinstance(first, int) or first < 0 or (last is not None and not first <= last < frames):
        raise MasterError(f"{path}: need 0 <= from <= to < frames")
    stop = None
    if "stop" in data:
        if last is not None:
            raise MasterError(f"{path}: use either `to` or `stop`")
        on, count = data["stop"].get("on"), data["stop"].get("count", 1)
        if not isinstance(on, str) or not isinstance(count, int) or count < 1:
            raise MasterError(f"{path}: stop needs `on: SITUATION` and a positive `count`")
        stop = (on, count)
    checkpoints = _parse_checkpoints(data.get("checkpoints"), frames, path)
    scenario = Scenario(name, frames, first, last, stop, data.get("steps") or [], checkpoints, text)
    compile_plan(scenario, load_situations())  # validates the steps
    return scenario


def _action(words, where):
    if not words:
        raise MasterError(f"{where}: empty action")
    verb, args = words[0], words[1:]
    def button(index=0):
        if len(args) <= index or args[index] not in BUTTONS:
            raise MasterError(f"{where}: {' '.join(words)!r} needs one of {', '.join(BUTTONS)}")
        return args[index]
    def count(index):
        if len(args) <= index or not args[index].isdigit() or int(args[index]) < 1:
            raise MasterError(f"{where}: {' '.join(words)!r} needs a positive frame count")
        return int(args[index])
    if verb == "insert-coin" and not args:
        return [f"down coin1", f"wait {PRESS_FRAMES}", "up coin1"]
    if verb == "press" and len(args) == 1:
        return [f"down {button()}", f"wait {PRESS_FRAMES}", f"up {button()}"]
    if verb == "hold" and len(args) == 2:
        return [f"down {button()}", f"wait {count(1)}", f"up {button()}"]
    if verb in ("down", "release") and len(args) == 1:
        return [f"{'down' if verb == 'down' else 'up'} {button()}"]
    if verb == "wait" and len(args) == 1:
        return [f"wait {count(0)}"]
    raise MasterError(f"{where}: unknown action {' '.join(words)!r}")


def _play_plan(path, where):
    """Plan instructions that apply the events of an input file on their frames
    (an event of frame F is applied in callback F - 2; see trace.lua)."""
    if not path.is_file():
        raise MasterError(f"{where}: no input file {path}")
    plan, at = [], 0
    for frame, button, action in read_events(path):
        if frame < 2 or frame - 2 < at:
            raise MasterError(f"{where}: {path.name}: event at frame {frame} out of order or before frame 2")
        if frame - 2 > at:
            plan.append(f"wait {frame - 2 - at}")
            at = frame - 2
        plan.append(f"{'down' if action == 'press' else 'up'} {button}")
    return plan


def compile_plan(scenario, situations):
    """The instruction list trace.lua runs (MAPPY_PLAN)."""
    plan = []
    for number, step in enumerate(scenario.steps, 1):
        where = f"{scenario.name}.yaml step {number}"
        if not isinstance(step, dict) or set(step) - {"on", "do"} or not step:
            raise MasterError(f"{where}: a step has `on:`, `do:` or both")
        if "on" in step:
            on = str(step["on"]).split()
            negate = len(on) == 2 and on[0] == "not"
            name = on[-1]
            if len(on) not in (1, 2) or (len(on) == 2 and not negate) or name not in situations:
                raise MasterError(f"{where}: unknown situation {step['on']!r}; "
                                  f"known: {', '.join(sorted(situations))}")
            plan.append(f"until {'!' if negate else ''}{name} {scenario.frames}")
        actions = step.get("do", [])
        actions = actions if isinstance(actions, list) else [actions]
        for action in actions:
            words = str(action).split()
            if words and words[0] == "play":
                if plan or len(words) != 2:
                    raise MasterError(f"{where}: `play FILE` must be the first action, before any `on:`")
                plan.extend(_play_plan(MASTERS.parent / words[1], where))
                continue
            plan.extend(_action(words, where))
    if scenario.stop and scenario.stop[0] not in situations:
        raise MasterError(f"{scenario.name}.yaml: unknown stop situation {scenario.stop[0]!r}")
    return plan


# --- input events -----------------------------------------------------------------

def read_events(path):
    """Events `FRAME BUTTON press|release`, checked for order and consistency."""
    events, held = [], set()
    for number, line in enumerate(Path(path).read_text().splitlines(), 1):
        words = line.split("#", 1)[0].split()
        if not words:
            continue
        if (len(words) != 3 or not words[0].isdigit() or words[1] not in BUTTONS
                or words[2] not in ("press", "release")):
            raise MasterError(f"{path}:{number}: expected FRAME BUTTON press|release")
        frame, button, action = int(words[0]), words[1], words[2]
        if events and frame < events[-1][0]:
            raise MasterError(f"{path}:{number}: frame {frame} comes before {events[-1][0]}")
        if (action == "press") == (button in held):
            raise MasterError(f"{path}:{number}: {button} {action} while already "
                              f"{'pressed' if button in held else 'released'}")
        (held.add if action == "press" else held.discard)(button)
        events.append((frame, button, action))
    return events


def events_text(events):
    return "".join(f"{frame} {button} {action}\n" for frame, button, action in events)


def events_sha256(events):
    return hashlib.sha256(events_text(events).encode()).hexdigest()
