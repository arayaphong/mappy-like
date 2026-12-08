---
id: state-table-bonus-round
title: ตารางสถานะรอบโบนัส
category: logic
confidence: partial
sources:
  - knowledge/maps/states.yaml (object bonus)
  - master scenario: coin-start กับการตั้งค่า RAM, tests/masters/states/bonus-secret.inputs
verify_cmd: python3 tests/check_state_catalog.py
updated: 2026-12-07
---

# ตารางสถานะรอบโบนัส

สรุปภาษาไทยของแถวใน [`states.yaml`](../maps/states.yaml) วัตถุ `bonus` (วิธีอ่านตารางดู[ตารางสถานะ Mappy และแทรมโพลีน](state-table-mappy-and-trampoline.md)) master ไปถึงรอบโบนัสด้วยการตั้งค่า RAM เท่านั้น (`--poke 1450:2031=01,2032=01` ให้ผ่านด่าน 2 แล้วเข้าด่าน 3) แถวทั้งหมดจึงเป็น `partial` ลำดับเฟรมของแต่ละหน้าอยู่ใน[รอบโบนัส](bonus-round.md)

| ตัวแปร | ที่อยู่ | ความหมายและการเปลี่ยนค่า | ความมั่นใจ | ดูบน master |
| --- | --- | --- | --- | --- |
| `bonus.balloon` | `$2400` | ลูกโป่ง 16 ช่อง (ช่อง 0 เป็นของ Goro): ไบต์ 0 แตกแล้ว ไบต์ 1 ไทล์ ตำแหน่ง และธงของ Goro ตั้งตามตารางชุดทั่วไปบวกชุดที่สองตามด่าน Mappy แตะแตกได้เฟรมละลูก ลูกโป่งโยกสลับภาพทุก 40 เฟรมขณะเพลงเล่น | บางส่วน | `rom-probe.py watch --scenario coin-start --from 1751 --to 1967 --poke 1450:2031=01,2032=01 2400:2407,2408:240F,2410:2417,2418:241F,2420:2427,2428:242F,2430:2437,2438:243F,2440:2447,2448:244F,2450:2457,2458:245F,2460:2467,2468:246F,2470:2477,2478:247F` |
| `bonus.pop_count` | `$139E` | จำนวนลูกโป่งที่แตกในรอบนี้ (รวมของ Goro) 16 คือครบ หน้า EARNINGS หักลูกของ Goro ออกเหลือจำนวนลูกแดง | บางส่วน | `rom-probe.py watch --scenario coin-start --from 2009 --to 2013 --poke 1450:2031=01,2032=01 139E` |
| `bonus.goro_popped` | `$139F` | ลูกโป่ง Goro แตก (ตั้งพร้อมธงผ่านด่าน `$2032`) ช่วงเล่นจบและ Goro วิ่ง | บางส่วน | `rom-probe.py watch --scenario coin-start --from 2009 --to 2013 --poke 1450:2031=01,2032=01 139F` |
| `bonus.secret_count` | `$1515` | ลำดับปุ่มลับระหว่างเล่น: ปุ่มประตู P1 3 ครั้ง, 1P start 3 ครั้ง, 2P start 3 ครั้ง ผิดลำดับเริ่มใหม่ ครบ 9 ในด่าน 11 หน้า EARNINGS พิมพ์ข้อความลิขสิทธิ์ | บางส่วน | `rom-probe.py watch --scenario coin-start --from 2117 --to 2121 --poke 1450:2031=01,2032=01 1515` |

| กฎการวาด | วาดจาก | กฎ | ความมั่นใจ |
| --- | --- | --- | --- |
| `bonus.intro_card` | `flow.mode`, `bonus.balloon` | หน้าเปิดรอบโบนัส: BONUS ROUND กับเพลง แล้ว STING, รูปลูกโป่ง, BEFORE และโน้ตเพลงตามเฟรมที่กำหนด | บางส่วน |
| `bonus.intro_card_cocktail` | `flow.mode` | ตู้ cocktail ตาผู้เล่น 2: โน้ตเพลงของหน้าเปิดรอบโบนัสอยู่ที่ `$6EA7` แทน `$84B9` (ต้องเปลี่ยน DIP ชนิดตู้ จึงทำไม่ได้) | สมมติฐาน |
| `bonus.course_tiles` | `flow.mode` | ฉากรอบโบนัส: ผนัง 9 คอลัมน์ พื้นทุก 32 ช่องว่างตามตาราง แทรมโพลีนตามรายการ | บางส่วน |
| `bonus.balloon_sprites` | `bonus.balloon` | งาน 20 วาดลูกโป่งที่ยังไม่แตกและอยู่ในหน้าต่างเป็นสไปรต์ของช่อง ลูกที่แตกหรืออยู่นอกหน้าต่างซ่อน | บางส่วน |
| `bonus.balloon_sprites_cocktail` | `bonus.balloon` | ตู้ cocktail ตาผู้เล่น 2: สไปรต์ลูกโป่งใหญ่ของ Goro เลื่อน 16 px (ต้องเปลี่ยน DIP ชนิดตู้ จึงทำไม่ได้) | สมมติฐาน |
| `bonus.goro_pop` | `bonus.balloon` | Goro แตกลูกช่อง 6 หรือ 7 ตอนจบการวิ่ง สไปรต์ลูกนั้นถูกซ่อน | บางส่วน |
| `bonus.earnings` | `bonus.pop_count`, `bonus.goro_popped` | หน้า EARNINGS: ลูกแดง × 200, ลูก Goro × 2000, PERFECT GAME 5000 ตามเฟรมที่กำหนด | บางส่วน |
| `bonus.secret_text` | `bonus.secret_count`, `flow.round` | ลำดับปุ่มลับครบในด่าน 11: พิมพ์ข้อความลิขสิทธิ์สองบรรทัดที่เฟรม 486 ของหน้า EARNINGS | บางส่วน |

## ถ้า...แล้วเกิดอะไร

### เก็บลูกโป่งทันหรือไม่ทัน

รอบโบนัสมีลูกโป่งแดง 15 ลูก (ลูกละ 200) และลูกโป่ง Goro 1 ลูก ช่วงเล่นจบด้วยสามทาง แล้วรอ 46 เฟรม (47 หลังตกบ่อ) เข้าหน้า EARNINGS:

- **แตกลูกโป่ง Goro:** ธงผ่านด่านถูกตั้ง (`bonus.goro_popped` 0 → 1) เพลงหยุด Goro ปีนปล่องซ้ายสุดขึ้นไป ด่านที่ `(ดัชนีด่าน + 1) & $0C` ไม่ใช่ 0 (ด่าน 7, 11, 15, ...) เมื่อถึงยอดเขาแตกลูกช่อง 6 (หรือ 7) ให้ถ้ายังเหลือ (`bonus.balloon` 0 → 1 นับใน `bonus.pop_count` เหมือนที่ Mappy แตก) ได้ 2000
- **Mappy ตกบ่อ** (`mappy.caught`): ไม่เสียชีวิต แค่จบช่วงเล่น
- **เพลงจบ** (ไม่ทัน): จบช่วงเล่นด้วยลูกที่แตกแล้วเท่านั้น

หน้า EARNINGS ให้ลูกแดงที่แตก × 200, ลูก Goro × 2000 และ PERFECT GAME 5000 เมื่อแตกครบ 15 ลูกแดงและลูก Goro รวมเต็ม 10,000 คะแนน ดูการนับบน master: `python3 tools/rom-probe.py watch --scenario coin-start --from 1450 --to 3300 --poke 1450:2031=01,2032=01 139E:139F` (ไม่กดปุ่ม Mappy ตกบ่อที่ 3,088 และ EARNINGS เริ่ม 3,135) PERFECT GAME ดูด้วยการตั้งลูกที่แตกครบ (`partial`): `python3 tools/rom-probe.py watch --scenario coin-start --from 3100 --to 3580 --poke 1450:2031=01,2032=01 --poke 3100:139E=10,139F=01,2032=01 0000:0FFF` (หน้า EARNINGS เขียนลงหน่วยความจำจอ: PERFECT GAME และ 5000 ที่ 3,476–3,497 รวม 10000 ที่ 3,579) และลูกแดง 5 ลูก `--poke 3100:139E=05` แทน (1,000) `reimpl/` ตรวจด้วย `check_bonus_round`, `check_bonus_tally_perfect` และ `check_bonus_goro_run` ใน `tests/check_range_and_assets.py`

### กดลำดับปุ่มลับในด่าน 11

ครบ 9 ครั้งตามลำดับระหว่างเล่นในด่านดัชนี `$0A` หน้า EARNINGS พิมพ์ข้อความลิขสิทธิ์สองบรรทัดที่เฟรม 486 กดผิดหนึ่งครั้งนับใหม่ สคริปต์ปุ่ม `tests/masters/states/bonus-secret.inputs` ทำให้เกิดใน master
