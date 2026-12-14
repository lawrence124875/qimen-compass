# 八宅命卦（2026-12-14，1.11.0）：居家風水段第 2 行插入；課程 17→18 課
BAZHAI = {
 "zh-Hant": "• 八宅命卦：依出生年與性別算出命卦與東西四命，一眼看四吉四凶方位；宅盤可切換八宅判讀房間、看宅命相配，羅盤加八宅圖層，家人也能看。",
 "zh-Hans": "• 八宅命卦：依出生年与性别算出命卦与东西四命，一眼看四吉四凶方位；宅盘可切换八宅判读房间、看宅命相配，罗盘加八宅图层，家人也能看。",
 "en": "• Eight Mansions Kua number: your 4 lucky and 4 unlucky directions, room readings, house match, compass layer.",
 "ja": "• 八宅の命卦：生まれ年と性別から命卦と東四命・西四命を算出し、四吉方・四凶方がひと目でわかります。宅盤を八宅に切り替えて部屋を判読、宅と命の相性、羅盤に八宅レイヤー、家族の命卦も。",
 "ko": "• 팔택 명괘: 출생 연도와 성별로 명괘와 동사명·서사명을 구해 네 길방·네 흉방을 한눈에. 택반을 팔택으로 바꿔 방 판독, 택명 궁합, 나침반 팔택 레이어, 가족 명괘까지.",
 "vi": "• Quái mệnh Bát Trạch: 4 hướng tốt, 4 hướng xấu, đọc phòng, hợp nhà, lớp la bàn.",
 "es": "• Número Kua (Ocho Mansiones): 4 direcciones buenas y 4 malas, cuartos, casa y brújula.",
 "pt-BR": "• Número Kua (Oito Mansões): 4 direções boas e 4 ruins, cômodos, casa e bússola.",
 "id": "• Angka Kua Delapan Rumah: 4 arah baik dan 4 buruk, bacaan ruang, kompas.",
 "th": "• เลขกัวแปดคฤหาสน์: สี่ทิศดีสี่ทิศร้ายจากปีเกิดและเพศ อ่านห้องในผังบ้าน ความเข้ากันของบ้าน และเลเยอร์บนเข็มทิศ",
 "ar": "• رقم كوا (القصور الثمانية): 4 جهات جيدة و4 سيئة، والغرف، وطبقة البوصلة.",
 "fr": "• Nombre Kua (Huit Demeures) : 4 bonnes et 4 mauvaises directions, pièces, boussole.",
 "it": "• Numero Kua (Otto Dimore): 4 direzioni buone e 4 cattive, stanze, bussola.",
 "de": "• Kua-Zahl (Acht Häuser): 4 gute und 4 schlechte Richtungen, Räume, Kompass.",
 "tr": "• Kua sayısı (Sekiz Konak): 4 uğurlu ve 4 uğursuz yön, odalar, ev uyumu ve pusula katmanı.",
 "pl": "• Liczba Kua (Osiem Rezydencji): 4 dobre i 4 złe kierunki, pokoje, kompas.",
}
BAZHAI["es-ES"] = BAZHAI["es-US"] = BAZHAI["es"]
BAZHAI["pt-PT"] = BAZHAI["pt-BR"].replace("cômodos", "divisões").replace("ruins", "más")
for lang, b in BAZHAI.items():
    sec = L[lang]["full"].split("\n\n")
    lines = sec[3].split("\n")
    sec[3] = "\n".join(lines[:2] + [b] + lines[2:])
    L[lang]["full"] = "\n\n".join(sec).replace("17 ", "18 ").replace("17課", "18課").replace("17 課", "18 課").replace("17课", "18课")
# 超過 4000 字的語言：拿掉居家風水段最後一行（搬家方位；地圖段已有目的地吉凶）
for lang in BAZHAI:
    if len(L[lang]["full"]) > 4000:
        sec = L[lang]["full"].split("\n\n")
        sec[3] = "\n".join(sec[3].split("\n")[:-1])
        L[lang]["full"] = "\n\n".join(sec)
