# Timeline ของฉาก `idle`

สร้างจาก `tests/masters/idle.timeline.yaml` ด้วย `python3 tools/timeline-sheet.py idle` แก้ที่ไฟล์ YAML แล้วสร้างใหม่ อย่าแก้ไฟล์นี้โดยตรง

![timeline ของฉาก idle](idle-timeline.png)

ฉากนี้มี 7,800 เฟรม หนึ่งเฟรมยาว 16.5 ms เวลาในตารางนับจาก cold boot (ต้นเฟรม `from` ถึงจบเฟรม `to`)

| ส่วน | เฟรม | เวลา | id | ฉาก | คำอธิบาย |
| --- | ---: | ---: | --- | --- | --- |
| boot | 0–286 | 0:00.00–0:04.74 | `boot-ram-test` | RAM test | จอเต็มไปด้วยลายตัวอักษรและสีสุ่ม เกมเขียนทับ video RAM เป็นช่วงๆ น่าจะเป็นการทดสอบ RAM |
| boot | 287–409 | 0:04.74–0:06.77 | `boot-black` | black | จอดำทุกพิกเซล (0xFF000000) |
| boot | 410–746 | 0:06.77–0:12.33 | `boot-sprite-test` | sprite test | sprite รูป Mappy จำนวนมากเคลื่อนเป็นแนวเฉียง น่าจะเป็นการทดสอบ sprite (ยังไม่ยืนยัน) |
| boot | 747–778 | 0:12.33–0:12.85 | `boot-self-test` | self-test | หน้าทดสอบตัวเอง ขึ้นทีละบรรทัด: RAM OK (747), ROM OK (769), I/O OK (775) |
| boot | 779–781 | 0:12.85–0:12.90 | `boot-settings` | settings | หน้าการตั้งค่าจาก DIP switch ค่าเริ่มต้น: 1 COIN 1 CREDIT, RANK A, MAPPY 3, SOUND 00, ATS ON, RND OFF, 1ST BONUS 20000 / 2ND 70000 PTS, UPRIGHT ขึ้นเพียง 3 เฟรม |
| boot | 782–788 | 0:12.90–0:13.02 | `boot-scroll` | SCROLL 00 | ข้อความอื่นถูกลบ เหลือ SCROLL 00 |
| boot | 789–801 | 0:13.02–0:13.23 | `boot-header` | score header | จอว่าง มีแถบคะแนนด้านบน (1UP, HIGH SCORE 20000) และ CREDIT 0 ด้านล่าง |
| loop 1 | 802–1,016 | 0:13.23–0:16.78 | `title` | title | ไตเติล: NAMCO PRESENTS. (เฟรม 802 เริ่มรอบของโหมดสาธิต) ตามด้วยโลโก้ MAPPY (834) และ © 1983 NAMCO |
| loop 1 | 1,017–1,974 | 0:16.78–0:32.59 | `starring` | starring | แนะนำตัวละคร STARRING: MAPPY (Micro Police), GORO (Boss the Big Kit), MEOWKY (Naughty Folks) |
| loop 1 | 1,975–2,101 | 0:32.59–0:34.68 | `howto-house` | how to play | สาธิตวิธีเล่น: ฉากบ้านพร้อมโลโก้ ยังไม่มีข้อความ |
| loop 1 | 2,102–2,268 | 0:34.68–0:37.44 | `howto-trampoline` | trampoline | สาธิต JUMP ON TRAMPOLINE (10 PTS) |
| loop 1 | 2,269–2,299 | 0:37.44–0:37.95 | `howto-gap-1` | how to play | ระหว่างหัวข้อสาธิต ไม่มีข้อความ |
| loop 1 | 2,300–2,491 | 0:37.95–0:41.12 | `howto-door` | door | สาธิต WHEN HIT BY DOOR |
| loop 1 | 2,492–2,567 | 0:41.12–0:42.37 | `howto-gap-2` | how to play | ระหว่างหัวข้อสาธิต ไม่มีข้อความ |
| loop 1 | 2,568–3,450 | 0:42.37–0:56.94 | `howto-microwave` | microwave | สาธิต MICROWAVE และการเก็บของได้คะแนน |
| loop 1 | 3,451–3,631 | 0:56.94–0:59.93 | `howto-copyright` | copyright | ฉากบ้านพร้อม © 1983 NAMCO ALL RIGHTS RESERVED |
| loop 1 | 3,632–5,532 | 0:59.93–1:31.29 | `demo-play` | demo play | ฉากเล่นสาธิต: ด่านเต็ม มีแมว ประตู ของที่เก็บ และขึ้น GAME OVER |
| loop 1 | 5,533–5,758 | 1:31.29–1:35.02 | `top5-draw` | TOP 5 drawing | จอเกือบดำ แล้วค่อยๆ วาดตาราง TOP 5 |
| loop 1 | 5,759–6,234 | 1:35.02–1:42.88 | `top5` | TOP 5 | ตาราง TOP 5: BEH 20000, UHO 19870, HOY 17560, DAP 12130, PYA 10320 |
| loop 1 | 6,235–6,311 | 1:42.88–1:44.15 | `blank` | blank | จอว่าง เหลือแถบคะแนน |
| loop 2 | 6,312–6,526 | 1:44.15–1:47.70 | `title-2` | title (loop 2) | ไตเติลรอบที่สอง เริ่ม 5,510 เฟรมหลังรอบแรก ภาพของโลโก้ (6,344) ต่างจากรอบแรก (834) 40 พิกเซลที่มุมจอ |
| loop 2 | 6,527–7,484 | 1:47.70–2:03.50 | `starring-2` | starring (loop 2) | แนะนำตัวละครรอบที่สอง |
| loop 2 | 7,485–7,799 | 2:03.50–2:08.70 | `howto-house-2` | how to play (loop 2) | สาธิตวิธีเล่นรอบที่สอง ฉาก idle จบที่เฟรม 7,799 ระหว่างช่วงนี้ |
