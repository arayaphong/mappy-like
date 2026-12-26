"""Compare G02 at 4× before and after D055. PNG numbers are twice the simulation step."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "meowky-3d" / "replay"))
from stride import build_page

WAVE = dict(case="wave-clear", crop=[420, 688, 192, 96], guide=538.5)
SCENES = {
    "round8": dict(
        case="round8", title="ด่าน 8", frames=range(1495*2, 1520*2+1),
        crop=[404, 298, 204, 102], guide=553.5,
        chapters=[(1501, "ลงน้ำหนัก"), (1501.5, "เฟรมแทรก"), (1502, "ดูระยะไถล"), (1502.5, "สลับข้าง")],
        note="เส้นประผ่านกลางเท้าด้านขวาในภาพที่ 1501 เลื่อนไปที่ 1501.5 และ 1502 เพื่อดูว่าเท้าข้างเดิมอยู่กับที่ไหม",
        cues=[(1495, "เดินในด่าน 8"), (1501, "ดูเท้าด้านขวา"), (1502.5, "ถ่ายน้ำหนัก"), (1503, "เดินในด่าน 8")],
        focus=[1501, 1502],
    ),
    "round1": dict(
        **WAVE, title="ด่าน 1", frames=range(1854*2, 1877*2+1),
        chapters=[(1861, "ลงน้ำหนัก"), (1861.5, "เฟรมแทรก"), (1862, "จังหวะเต็ม"), (1862.5, "แทรกถัดไป")],
        note="ลองสลับระหว่าง 1861 กับ 1861.5 เพื่อดูเท้าที่แตะเส้นประ เฟรมแทรกอยู่กึ่งกลางระหว่างสองจังหวะเต็มของเกม",
        cues=[(1854, "เดินในด่าน 1"), (1861, "ดูเท้าด้านขวา"), (1863.5, "เดินในด่าน 1")],
        focus=[1861, 1863],
    ),
    "hurry": dict(
        **WAVE, title="หลัง HURRY", frames=range(1989*2, 2005*2+1),
        chapters=[(1989, "ก่อนเดิน"), (1989.5, "เฟรมแทรก"), (1990, "ก้าวต่อ"), (1991, "สลับข้าง")],
        note="ตั้งให้ป้าย HURRY ขึ้นกลางก้าวในด่าน 1 เริ่มดูที่จังหวะสุดท้ายก่อนเดินต่อ โกโร่ยังเดินด้วยความเร็วเดิม",
        cues=[(1989, "ก่อนเดินต่อ"), (1989.5, "เดินต่อหลัง HURRY")],
        focus=[1989, 1991],
    ),
}


if __name__ == "__main__":
    build_page(__doc__, SCENES, source_dir="d055", destination="goro-stride-fix", samples=2,
               act="G02", title="จังหวะก้าวของโกโร่", before="D054", after="D055", download="Goro-Stride")
