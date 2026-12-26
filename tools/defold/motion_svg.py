"""Bake the looping SMIL used by MSVG019–022 into row-major Defold sheets."""

from bisect import bisect_right
import json
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ET

from PIL import Image


TOOLS = Path(__file__).resolve().parents[1]
SOURCES = {
    # One sample per half simulation step (8.25 ms). The last sample precedes the loop boundary.
    "sprites/balloon_red": ("MSVG019-balloon_red.svg", 160),
    "sprites/balloon_goro": ("MSVG020-balloon_goro.svg", 160),
    "sprites/bell": ("MSVG021-bell.svg", 240),
    "sprites/microwave": ("MSVG022-microwave.svg", 168),
    "sprites/score_1000": ("SVG021-score-1000.svg", 1),
}
COLUMNS = 16
SCALE = 4
SVG = "{http://www.w3.org/2000/svg}"
NUMBER = re.compile(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[Ee][-+]?\d+)?")


def _ease(x, x1, y1, x2, y2):
    """SMIL keySplines: invert the cubic's time coordinate before evaluating its value."""
    if x == 0 or x == 1:
        return x

    def cubic(t, a, b):
        return 3 * t * (1 - t) * ((1 - t) * a + t * b) + t ** 3

    lo, hi = 0.0, 1.0
    for _ in range(22):
        mid = (lo + hi) / 2
        if cubic(mid, x1, x2) < x:
            lo = mid
        else:
            hi = mid
    return cubic((lo + hi) / 2, y1, y2)


def _track(node, period):
    """Compile one animation into a sampler; all clips here repeat on a common clock."""
    a = node.attrib
    attr = a["attributeName"]
    begin = float(a.get("begin", "0s").removesuffix("s"))
    if begin > 0 or a.get("repeatCount") != "indefinite":
        raise ValueError("Expected a looping animation starting at or before zero")
    values = a["values"].split(";") if "values" in a else [a["from"], a["to"]]
    times = [i / (len(values) - 1) for i in range(len(values))]
    if "keyTimes" in a:
        times = list(map(float, a["keyTimes"].split(";")))
    if len(times) != len(values) or times[0] != 0 or times[-1] != 1 or times != sorted(set(times)):
        raise ValueError(f"Invalid keyTimes for {attr}")
    mode = a.get("calcMode", "linear")
    if mode == "spline":
        splines = [tuple(map(float, row.split())) for row in a["keySplines"].split(";")]
        if len(splines) != len(times) - 1 or any(len(row) != 4 for row in splines):
            raise ValueError(f"Invalid keySplines for {attr}")
    elif mode != "linear":
        raise ValueError(f"Unsupported SMIL calcMode: {mode}")

    if attr == "stroke":
        points = [bytes.fromhex(value.removeprefix("#")) for value in values]
    elif attr in ("d", "opacity", "transform"):
        # Preserve the path commands and interpolate corresponding numbers. Separate
        # tokens even when a negative coordinate in the source had no leading space.
        templates = [" ".join(NUMBER.sub("{:.6f} ", v).split()) for v in values]
        if len(set(templates)) != 1:
            raise ValueError(f"Mismatched animation commands for {attr}")
        template = templates[0]
        if attr == "transform":
            template = a["type"] + "(" + template + ")"
        points = [list(map(float, NUMBER.findall(v))) for v in values]
    else:
        raise ValueError(f"Unsupported SMIL attribute: {attr}")

    def at(phase):
        t = (phase - begin / period) % 1
        i = bisect_right(times, t) - 1
        u = (t - times[i]) / (times[i + 1] - times[i])
        if mode == "spline":
            u = _ease(u, *splines[i])
        sample = [p + (q - p) * u for p, q in zip(points[i], points[i + 1])]
        if attr == "stroke":
            return "#" + bytes(round(c) for c in sample).hex()
        return template.format(*sample)

    return at


def _frames(filename, count):
    root = ET.parse(TOOLS / "msvg" / filename).getroot()
    period = 0.0
    tracks = []
    for target in root.iter():
        for node in list(target):
            if node.tag in (SVG + "animate", SVG + "animateTransform"):
                duration = float(node.attrib["dur"].removesuffix("s"))
                if duration <= 0 or (period and period != duration):
                    raise ValueError(f"{filename}: expected a common positive duration")
                period = duration
                tracks.append((target, node.attrib["attributeName"], _track(node, period)))
                target.remove(node)
    if bool(tracks) != (count > 1):
        raise ValueError(f"{filename}: unexpected animation count")
    frames = []
    for i in range(count):
        for target, name, sample in tracks:
            target.set(name, sample(i / count))
        frames.append(ET.tostring(root, encoding="unicode"))
    return int(root.attrib["width"]), int(root.attrib["height"]), period, frames


def render(render_scale=1):
    """Return sprite name -> (RGBA sheet, frame count, period in seconds)."""
    batches = {key: _frames(*spec) for key, spec in SOURCES.items()}
    frames = [frame for _, _, _, group in batches.values() for frame in group]
    output = subprocess.run(
        ["node", str(TOOLS / "house-svg/render-motion.mjs")],
        input=json.dumps([SCALE, frames]).encode(), stdout=subprocess.PIPE, check=True,
    ).stdout
    results = {}
    offset = 0
    for key, (w, h, period, group) in batches.items():
        count = len(group)
        cols = min(COLUMNS, count)
        # Both atlas densities use the same 4x source, with 4 or 2 samples per output axis.
        fw, fh = w * render_scale, h * render_scale
        sheet = Image.new("RGBA", (cols * fw, ((count + cols - 1) // cols) * fh))
        size = w * h * SCALE * SCALE * 4
        for i in range(count):
            # resvg returns premultiplied RGBA. Average before unpremultiplying to
            # retain the colour of fine strings and translucent wave edges.
            image = Image.frombytes("RGBa", (w * SCALE, h * SCALE), output[offset:offset + size])
            offset += size
            image = image.resize((fw, fh), Image.Resampling.BOX).convert("RGBA")
            if not image.getbbox():
                raise ValueError(f"{key}: empty frame {i}")
            sheet.paste(image, (i % cols * fw, i // cols * fh))
        results[key] = sheet, count, period
    if offset != len(output):
        raise ValueError("Unexpected size of resvg frame data")
    return results
