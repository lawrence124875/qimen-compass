"""2026-12-29 搜尋關鍵字：簡短說明加「年度運勢」，完整說明加 2027 年運、星盤／占星、婚嫁、八卦等常搜的詞。
由 aso_listing.py 在 aso_listing_annual.py 之後載入。年份每年底改一次（下次 2027-12：2027→2028、羊→猴、丁未→戊申）。
字詞是依各語言慣用說法挑的，沒有搜尋量數據。"""
# ruff: noqa: F821
import re as _re2

# (簡短說明, 年度運勢, 多人擇時)；None＝沿用
KEYWORDS = {
 "zh-Hant": ("奇門遁甲排盤＋風水羅盤：即時找吉方八門，擇日擇時、年度運勢、農民曆黃曆、今日吉色、宅盤與本命盤。",
             "• 年度運勢報告：2027 丁未羊年流年運勢，依生日看一整年的總評、事業財運感情、全年吉方與 12 個月重點，可做成圖卡分享。",
             "• 多人共同擇時：選幾位家人，一起找結婚嫁娶、搬家入宅、簽約、遠行都合適的好日子；吉時可加入行事曆、設提醒或傳給家人。"),
 "zh-Hans": ("奇门遁甲排盘＋风水罗盘：实时找吉方八门，择日择时、年度运势、老黄历、今日吉色、宅盘与本命盘。",
             "• 年度运势报告：2027 丁未羊年流年运势，依生日看一整年的总评、事业财运感情、全年吉方与 12 个月重点，可做成图卡分享。",
             "• 多人共同择时：选几位家人，一起找结婚嫁娶、搬家入宅、签约、远行都合适的好日子；吉时可加入日历、设提醒或传给家人。"),
 "en": ("Qi Men Dun Jia feng shui compass: lucky days, directions, yearly horoscope.",
        "• Annual report: your 2027 Chinese astrology forecast, a yearly horoscope from your birthday with career, wealth, love, lucky directions and all 12 months.",
        "• Group timing: find a wedding or moving date that suits the whole family, with calendar reminders."),
 "ja": ("奇門遁甲の盤を実際の方位に重ねる風水コンパス。吉方位、吉日の日取り、年間運勢、暦、家相、本命盤。",
        "• 年間運勢レポート：2027年（丁未・未年）の運勢を生年月日から。一年の総評、仕事運・金運・恋愛運、吉方位、12 か月の要点を表示。画像カードで共有も。",
        "• 複数人の日時選び：家族を選んで、結婚（入籍・結婚式）・引っ越し・契約・旅行にみんなが合う吉日を探せます。リマインダー設定や家族への送信も。"),
 "ko": ("기문둔갑 국을 실제 방위에 겹친 풍수 나침반. 길한 방위, 택일·길시, 신년운세, 기문 달력, 집 풍수, 본명반.",
        "• 연간 운세 리포트: 2027년 정미년(양띠 해) 신년운세. 생일로 보는 한 해 총평, 직업운·재물운·연애운, 올해의 길방과 12개월 핵심. 이미지 카드로 공유.",
        "• 여러 사람 택시: 가족을 골라 결혼 날짜·이사 날짜·계약·여행에 모두에게 맞는 시간을 찾고, 알림 설정이나 가족에게 전송도 가능."),
 "vi": ("La bàn phong thủy Kỳ Môn Độn Giáp: hướng tốt, xem ngày tốt, vận năm, lá số.",
        "• Báo cáo vận năm 2027 Đinh Mùi: xem vận hạn theo ngày sinh, sự nghiệp, tài lộc, tình duyên, hướng tốt và 12 tháng.",
        "• Chọn giờ cho nhiều người: xem ngày tốt cưới hỏi, chuyển nhà hợp cho cả nhà, có nhắc lịch."),
 "es": ("Brújula feng shui Qi Men Dun Jia: direcciones, fechas y horóscopo chino anual.",
        "• Informe anual 2027: horóscopo de astrología china según tu nacimiento, con carrera, dinero, amor, direcciones favorables y los 12 meses.",
        "• Fechas en grupo: día de boda o mudanza bueno para toda la familia, con aviso."),
 "pt-BR": ("Bússola feng shui Qi Men Dun Jia: direções, datas e horóscopo chinês anual.",
           "• Relatório anual 2027: horóscopo de astrologia chinesa pelo seu nascimento, com carreira, dinheiro, amor, direções favoráveis e os 12 meses.",
           "• Datas em grupo: dia de casamento ou mudança bom para toda a família, com lembrete."),
 "id": ("Kompas feng shui Qi Men Dun Jia: arah hoki, hari baik, ramalan tahunan, rumah.",
        "• Laporan tahunan 2027: ramalan astrologi Tionghoa dari tanggal lahir, karier, keuangan, asmara, arah hoki, dan 12 bulan.",
        "• Waktu bersama: hari baik pernikahan atau pindah rumah untuk seluruh keluarga, dengan pengingat."),
 "th": ("เข็มทิศฮวงจุ้ยฉีเหมินตุ้นเจี่ย: ทิศมงคล ฤกษ์ดี ดวงประจำปี ปฏิทินจีน ผังบ้าน",
        "• รายงานดวงประจำปี 2570 (2027): ดูดวงทั้งปีจากวันเกิด การงาน การเงิน ความรัก ทิศมงคล และทั้ง 12 เดือน แชร์เป็นภาพได้",
        "• หาฤกษ์หลายคน: หาฤกษ์แต่งงาน ฤกษ์ขึ้นบ้านใหม่ที่เหมาะกับทุกคนในครอบครัว พร้อมตั้งเตือนในปฏิทิน"),
 "ar": ("بوصلة فنغ شوي بنظام تشي من دون جيا: اتجاهات، مواعيد مناسبة، توقعات سنوية.",
        "• التقرير السنوي 2027: توقعات الفلك الصيني حسب تاريخ ميلادك في المهنة والمال والحب والاتجاهات الميمونة والأشهر الاثني عشر.",
        "• توقيت جماعي: موعد زواج أو انتقال يناسب العائلة كلها مع تذكير."),
 "fr": ("Boussole feng shui Qi Men Dun Jia : directions, dates, horoscope chinois annuel.",
        "• Rapport annuel 2027 : horoscope d'astrologie chinoise selon votre naissance, carrière, argent, amour, directions fastes et les 12 mois.",
        "• Moments à plusieurs : date de mariage ou de déménagement pour toute la famille, avec rappel."),
 "it": ("Bussola feng shui Qi Men Dun Jia: direzioni, date e oroscopo cinese annuale.",
        "• Rapporto annuale 2027: oroscopo di astrologia cinese dalla tua nascita, con carriera, denaro, amore, direzioni propizie e i 12 mesi.",
        "• Tempi di gruppo: data di matrimonio o trasloco adatta a tutta la famiglia, con promemoria."),
 "de": ("Feng-Shui-Kompass, Qi Men Dun Jia: Glücksrichtungen, Termine, Jahreshoroskop.",
        "• Jahresbericht 2027: Jahreshoroskop der chinesischen Astrologie nach deinem Geburtsdatum, mit Karriere, Geld, Liebe, Glücksrichtungen und allen 12 Monaten.",
        "• Gemeinsame Termine: Hochzeitstermin oder Umzugstag für die ganze Familie, mit Erinnerung."),
 "tr": ("Qi Men Dun Jia feng shui pusulası: uğurlu yönler, günler, Çin astrolojisi.",
        "• 2027 yıllık rapor: doğum tarihinize göre Çin astrolojisi yorumu; kariyer, para, aşk, uğurlu yönler ve 12 ay.",
        "• Birlikte zamanlama: tüm aileye uygun düğün veya taşınma gününü hatırlatmayla bulun."),
 "pl": ("Kompas feng shui Qi Men Dun Jia: pomyślne kierunki, daty, horoskop roczny.",
        "• Raport roczny 2027: horoskop chińskiej astrologii według daty urodzenia, kariera, pieniądze, miłość, pomyślne kierunki i 12 miesięcy.",
        "• Wspólne terminy: data ślubu lub przeprowadzki dobra dla całej rodziny, z przypomnieniem."),
 "nl": ("Feng shui kompas Qi Men Dun Jia: richtingen, jaarhoroscoop. App in het Engels.",
        "• Jaarrapport 2027: jaarhoroscoop uit de Chinese astrologie op basis van je geboortedatum, met carrière, geld, liefde, gunstige richtingen en alle 12 maanden.",
        "• Samen plannen: een trouwdatum of verhuisdag die voor het hele gezin past, met herinnering."),
 "sv": ("Feng shui-kompass Qi Men Dun Jia: riktningar, årshoroskop. Appen på engelska.",
        "• Årsrapport 2027: årshoroskop i kinesisk astrologi från ditt födelsedatum, med karriär, pengar, kärlek, gynnsamma riktningar och alla 12 månader.",
        "• Gemensam tid: bröllopsdatum eller flyttdag som passar hela familjen, med påminnelse."),
}
KEYWORDS["es-ES"] = KEYWORDS["es-US"] = KEYWORDS["es"]
KEYWORDS["pt-PT"] = KEYWORDS["pt-BR"]
for _lang, (_short, _annual, _joint) in KEYWORDS.items():
    L[_lang]["short"] = _short
    _sec = L[_lang]["full"].split("\n\n")
    _k = 1 if _lang in ("nl", "sv") else 0
    _dates, _house, _personal = (_sec[i + _k].split("\n") for i in (2, 3, 4))
    assert _dates[2] == ANNUAL[_lang][1] and _personal[1] == ANNUAL[_lang][0], _lang
    _dates[2], _personal[1] = _joint, _annual
    if _lang in ("zh-Hant", "zh-Hans"):
        _t = _lang == "zh-Hant"
        _dates = [x.replace("今日奇門黃曆：", "今日奇門黃曆（農民曆）：").replace("今日奇门黄历：", "今日奇门黄历（老黄历）：") for x in _dates]
        _sec[0] = _sec[0].replace("的風水羅盤。", "的風水羅盤（指南針）。", 1) if _t else _sec[0].replace("的风水罗盘。", "的风水罗盘（指南针）。", 1)
    elif _lang not in ("ja", "ko", "vi", "th", "ar"):
        _w = "baguá" if _lang.startswith("pt") else "bagua"
        _house[1] = _re2.sub(r"\)", f", {_w})", _house[1], count=1)

    def _join():
        s = list(_sec)
        for i, x in ((2, _dates), (3, _house), (4, _personal)):
            s[i + _k] = "\n".join(x)
        return "\n\n".join(s)

    if len(_join()) > 4000:  # 拿掉「本命串接」（羅盤、宅盤、擇時各條已提到個人吉方）
        print(f"{_lang} 刪去：{_personal.pop(4)[:70]}")
    L[_lang]["full"] = _join()
