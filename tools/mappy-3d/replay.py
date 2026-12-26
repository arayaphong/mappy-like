"""Compare M02 before and after D056 from 4× captures at half-step intervals."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "meowky-3d" / "replay"))
from stride import build_page


def hold(run, direction):
    # Use the same approach to the door, then hold one direction through the clip.
    lines = [line for line in run.input.read_text().splitlines() if int(line.split()[0]) < 1485]
    lines.extend([f"1485 p1_{direction} press", f"1605 p1_{direction} release"])
    run.input.write_text("\n".join(lines) + "\n")


# Each guide marks the center column of the planted sole on row 1023 after D056.
SCENES = {
    "left": dict(
        case="replay-pilot-r8-tramps", title="ด่าน 8 ซ้าย", frames=range(1502*2, 1526*2+1),
        crop=[470, 940, 208, 104], guide=559,
        chapters=[(1516.5, "ลงเท้า"), (1517, "ลงน้ำหนัก"), (1517.5, "เฟรมแทรก"), (1518, "ก้าวต่อ")],
        note="ลองสลับระหว่าง 1517 กับ 1517.5 ก่อนแก้รองเท้าไถลไปทางซ้าย 6 พิกเซล หลังแก้เท้าที่แตะพื้นอยู่ตรงเส้นประ",
        cues=[(1502, "เดินซ้าย"), (1516.5, "ดูเท้าที่แตะพื้น"), (1518.5, "เดินซ้าย")],
        focus=[1516.5, 1518],
    ),
    "right": dict(
        case="round8", title="ด่าน 8 ขวา", frames=range(1485*2, 1509*2+1),
        prepare=lambda run: hold(run, "right"), crop=[590, 940, 208, 104], guide=664,
        chapters=[(1489, "ลงเท้า"), (1491, "ลงน้ำหนัก"), (1491.5, "เฟรมแทรก"), (1492, "ก้าวต่อ")],
        note="กดขวาค้างตั้งแต่จังหวะ 1485 ลองสลับระหว่าง 1491 กับ 1491.5 แล้วดูว่าเท้าข้างที่รับน้ำหนักขยับจากเส้นประไหม",
        cues=[(1485, "เดินขวา"), (1489, "ดูเท้าที่แตะพื้น"), (1492.5, "เดินขวา")],
        focus=[1489, 1492],
    ),
    "blocked": dict(
        case="round8", title="ติดประตู", frames=range(1485*2, 1501*2+1),
        prepare=lambda run: hold(run, "left"), crop=[524, 940, 208, 104], guide=623,
        chapters=[(1485, "ติดประตู"), (1487, "กดค้าง"), (1488.5, "ก่อนยก"), (1501, "ท้ายคลิป")],
        note="กดซ้ายค้างที่ประตูปิดในด่าน 8 แมปปี้ไปต่อไม่ได้ทั้งสองภาพ ลองดูว่ารองเท้ายังก้าวอยู่กับที่ไหม",
        cues=[(1485, "กดซ้ายค้าง")], focus=[1485, 1501],
    ),
    "round1": dict(
        case="wave-clear", title="ด่าน 1", frames=range(1000*2, 1024*2+1),
        crop=[560, 940, 208, 104], guide=672,
        chapters=[(1008, "ลงเท้า"), (1008.5, "เฟรมแทรก"), (1009, "จังหวะเต็ม"), (1009.5, "แทรกถัดไป")],
        note="ด่าน 1 ระยะก้าวเฉลี่ยตรงอยู่แล้ว ลองเลื่อนทีละครึ่งจังหวะเพื่อดูเท้าที่เคยสั่นไปมาระหว่างก้าว",
        cues=[(1000, "เดินซ้าย"), (1008, "ดูเท้าที่แตะพื้น"), (1012, "เดินซ้าย")],
        focus=[1008, 1011.5],
    ),
}


if __name__ == "__main__":
    build_page(__doc__, SCENES, source_dir="d056", destination="mappy-stride-fix", samples=2,
               act="M02", title="จังหวะก้าวของแมปปี้", before="D057", after="D056", download="Mappy-Stride")
