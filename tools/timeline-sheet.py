#!/usr/bin/env python3
"""timeline-sheet: render a scenario's timeline as a table and an image.

    python3 tools/timeline-sheet.py NAME

Reads tests/masters/NAME.timeline.yaml, checks that its segments are
contiguous and cover every frame of the scenario, then writes

  docs/scenarios/NAME.md                 the table, with the image embedded
  docs/scenarios/NAME-timeline.png       one screen per segment

Both are in Git: the image is a small preview for the documentation.

The image needs the stored master images (python3 tools/master-record.py
NAME); the table does not. Screens are rotated to the cabinet's upright view.
Frame times are the start of each frame's window: frame f begins at
f x 16.5 ms after cold boot.
"""

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))

from master import MASTERS, ROOT, STORE, Master, MasterError  # noqa: E402

FRAME_SECONDS = 0.0165
DOCS = ROOT / "docs" / "scenarios"


def load(name):
    import yaml
    path = MASTERS / f"{name}.timeline.yaml"
    if not path.exists():
        raise MasterError(f"No timeline {path}")
    data = yaml.safe_load(path.read_text())
    frames, segments = data["frames"], data["segments"]
    expected = 0
    for segment in segments:
        for field in ("id", "from", "to", "show", "title", "th"):
            if field not in segment:
                raise MasterError(f"{path}: segment {segment.get('id', '?')} has no {field}")
        if segment["from"] != expected or segment["to"] < segment["from"]:
            raise MasterError(f"{path}: segment {segment['id']} starts at {segment['from']}, "
                              f"expected {expected}")
        if not segment["from"] <= segment["show"] <= segment["to"]:
            raise MasterError(f"{path}: segment {segment['id']} shows frame {segment['show']} "
                              f"outside it")
        expected = segment["to"] + 1
    if expected != frames:
        raise MasterError(f"{path}: segments end at frame {expected - 1}, scenario has {frames}")
    return data


def clock(seconds):
    minutes, rest = divmod(seconds, 60)
    return f"{int(minutes)}:{rest:05.2f}"


def table(data):
    name = data["scenario"]
    lines = [f"# Timeline ของฉาก `{name}`", "",
             f"สร้างจาก `tests/masters/{name}.timeline.yaml` ด้วย `python3 tools/timeline-sheet.py {name}` "
             f"แก้ที่ไฟล์ YAML แล้วสร้างใหม่ อย่าแก้ไฟล์นี้โดยตรง", "",
             f"![timeline ของฉาก {name}]({name}-timeline.png)", "",
             f"ฉากนี้มี {data['frames']:,} เฟรม หนึ่งเฟรมยาว 16.5 ms เวลาในตารางนับจาก cold boot "
             f"(ต้นเฟรม `from` ถึงจบเฟรม `to`)", "",
             "| ส่วน | เฟรม | เวลา | id | ฉาก | คำอธิบาย |",
             "| --- | ---: | ---: | --- | --- | --- |"]
    for s in data["segments"]:
        start, end = s["from"] * FRAME_SECONDS, (s["to"] + 1) * FRAME_SECONDS
        lines.append(f"| {s.get('part', '')} | {s['from']:,}–{s['to']:,} | {clock(start)}–{clock(end)} "
                     f"| `{s['id']}` | {s['title']} | {s['th']} |")
    return "\n".join(lines) + "\n"


def image(data, store):
    from PIL import Image, ImageDraw
    master = Master(data["scenario"], store=store)
    segments = data["segments"]
    width, height, columns = 224, 288, min(10, len(segments))
    rows = (len(segments) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * (width + 6), rows * (height + 34)), (40, 40, 40))
    draw = ImageDraw.Draw(sheet)
    for index, s in enumerate(segments):
        path = master.image_path(s["show"])
        if not path.exists():
            raise MasterError(f"No stored image for frame {s['show']}; "
                              f"run tools/master-record.py {data['scenario']}")
        x, y = (index % columns) * (width + 6), (index // columns) * (height + 34)
        screen = Image.open(path).convert("RGB").transpose(Image.Transpose.ROTATE_270)
        sheet.paste(screen, (x, y + 32))
        draw.text((x + 3, y + 3), f"{s['from']}-{s['to']}", fill="white")
        draw.text((x + 3, y + 17), s["title"], fill=(255, 220, 120))
    out = DOCS / f"{data['scenario']}-timeline.png"
    sheet.convert("P", palette=Image.Palette.ADAPTIVE, colors=64).save(out, optimize=True)
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("scenario")
    parser.add_argument("--store", type=Path, default=STORE)
    parser.add_argument("--no-image", action="store_true", help="write only the table")
    args = parser.parse_args()
    try:
        data = load(args.scenario)
        if data["scenario"] != args.scenario:
            raise MasterError(f"timeline names scenario {data['scenario']}, not {args.scenario}")
        DOCS.mkdir(parents=True, exist_ok=True)
        doc = DOCS / f"{args.scenario}.md"
        doc.write_text(table(data))
        print(f"Wrote {doc.relative_to(ROOT)} ({len(data['segments'])} segments)")
        if not args.no_image:
            print(f"Wrote {image(data, args.store).relative_to(ROOT)}")
        return 0
    except (MasterError, OSError, KeyError) as error:
        print(error, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
