"""1.13.0（2026-12-29）：年度運勢報告（本命段第一條）、多人共同擇時（擇日段第二條）、每月應驗回顧（盤記之後）。由 aso_listing.py 載入。"""
# ruff: noqa: F821
import re as _re

# (年度運勢, 多人擇時, 每月回顧)
ANNUAL = {
 "zh-Hant": ("• 年度運勢報告：依生日看一整年的總評、事業財運感情、全年吉方與 12 個月重點，可做成圖卡分享。",
             "• 多人共同擇時：選幾位家人，一起找結婚、搬家、簽約、遠行都合適的時間；吉時可加入行事曆、設提醒或傳給家人。",
             "• 每月應驗回顧：每月整理紀錄，看哪一類問題最符合。"),
 "zh-Hans": ("• 年度运势报告：依生日看一整年的总评、事业财运感情、全年吉方与 12 个月重点，可做成图卡分享。",
             "• 多人共同择时：选几位家人，一起找结婚、搬家、签约、远行都合适的时间；吉时可加入日历、设提醒或传给家人。",
             "• 每月应验回顾：每月整理记录，看哪一类问题最符合。"),
 "en": ("• Annual report: your year at a glance, with career, wealth, love, lucky directions and all 12 months.",
        "• Group timing: find a time that suits the whole family, with calendar reminders.",
        "• Monthly review: see which kind of record matched most."),
 "ja": ("• 年間運勢レポート：生年月日から一年の総評、仕事・金運・恋愛、吉方位、12 か月の要点を表示。画像カードで共有も。",
        "• 複数人の日時選び：家族を選んで、結婚・引っ越し・契約・旅行にみんなが合う時間を探せます。リマインダー設定や家族への送信も。",
        "• 毎月の振り返り：どの種類の記録が最も一致したかを確認。"),
 "ko": ("• 연간 운세 리포트: 생일로 보는 한 해 총평, 직업·재물·연애, 올해의 길방과 12개월 핵심. 이미지 카드로 공유.",
        "• 여러 사람 택시: 가족을 골라 결혼·이사·계약·여행에 모두에게 맞는 시간을 찾고, 알림 설정이나 가족에게 전송도 가능.",
        "• 월간 돌아보기: 어떤 종류의 기록이 가장 일치했는지 확인."),
 "vi": ("• Báo cáo vận năm: tổng quan cả năm, sự nghiệp, tài lộc, tình cảm, hướng tốt và 12 tháng.",
        "• Chọn giờ cho nhiều người: tìm giờ hợp cho cả nhà, có nhắc lịch.",
        "• Nhìn lại hằng tháng: loại ghi chép nào khớp nhất."),
 "es": ("• Informe anual: tu año de un vistazo, con carrera, dinero, amor, direcciones favorables y los 12 meses.",
        "• Fechas en grupo: un momento bueno para toda la familia, con aviso.",
        "• Repaso mensual: qué tipo de registro coincidió más."),
 "pt-BR": ("• Relatório anual: seu ano num relance, com carreira, dinheiro, amor, direções favoráveis e os 12 meses.",
           "• Datas em grupo: um momento bom para toda a família, com lembrete.",
           "• Revisão mensal: qual tipo de registro mais coincidiu."),
 "id": ("• Laporan tahunan: gambaran setahun, karier, keuangan, asmara, arah baik, dan 12 bulan.",
        "• Waktu bersama: temukan waktu yang cocok untuk seluruh keluarga, dengan pengingat.",
        "• Tinjauan bulanan: jenis catatan mana yang paling sesuai."),
 "th": ("• รายงานดวงประจำปี: ภาพรวมทั้งปี การงาน การเงิน ความรัก ทิศมงคล และทั้ง 12 เดือน แชร์เป็นภาพได้",
        "• หาฤกษ์หลายคน: เลือกคนในครอบครัว แล้วหาเวลาที่เหมาะกับทุกคน พร้อมตั้งเตือนในปฏิทิน",
        "• ทบทวนประจำเดือน: ดูว่าบันทึกประเภทใดตรงที่สุด"),
 "ar": ("• التقرير السنوي: نظرة على سنتك في المهنة والمال والحب والاتجاهات الميمونة والأشهر الاثني عشر.",
        "• توقيت جماعي: وقت يناسب العائلة كلها مع تذكير.",
        "• مراجعة شهرية: أي نوع من السجلات كان الأكثر تطابقًا."),
 "fr": ("• Rapport annuel : carrière, argent, amour, directions fastes et les 12 mois.",
        "• Moments à plusieurs : une heure qui convient à toute la famille, avec rappel.",
        "• Bilan mensuel : quel type de note a été le plus juste."),
 "it": ("• Rapporto annuale: il tuo anno in sintesi, con carriera, denaro, amore, direzioni propizie e i 12 mesi.",
        "• Tempi di gruppo: un momento adatto a tutta la famiglia, con promemoria.",
        "• Riepilogo mensile: quale tipo di nota ha corrisposto di più."),
 "de": ("• Jahresbericht: dein Jahr auf einen Blick, mit Karriere, Geld, Liebe, Glücksrichtungen und allen 12 Monaten.",
        "• Gemeinsame Termine: eine Zeit, die für die ganze Familie passt, mit Erinnerung.",
        "• Monatsrückblick: welche Einträge am besten zutrafen."),
 "tr": ("• Yıllık rapor: kariyer, para, aşk, uğurlu yönler ve 12 ayla yılınıza genel bakış.",
        "• Birlikte zamanlama: tüm aileye uygun zamanı hatırlatmayla bulun.",
        "• Aylık değerlendirme: en çok hangi kayıt türü tuttu."),
 "pl": ("• Raport roczny: twój rok w skrócie, kariera, pieniądze, miłość, pomyślne kierunki i 12 miesięcy.",
        "• Wspólne terminy: czas odpowiedni dla całej rodziny, z przypomnieniem.",
        "• Przegląd miesiąca: który rodzaj wpisów był najtrafniejszy."),
 "nl": ("• Jaarrapport: je jaar in één oogopslag, met carrière, geld, liefde, gunstige richtingen en alle 12 maanden.",
        "• Samen plannen: een tijd die voor het hele gezin past, met herinnering.",
        "• Maandoverzicht: welk soort notitie het vaakst klopte."),
 "sv": ("• Årsrapport: ditt år i korthet med karriär, pengar, kärlek, gynnsamma riktningar och alla 12 månader.",
        "• Gemensam tid: en tid som passar hela familjen, med påminnelse.",
        "• Månadsöversikt: vilken typ av anteckning som stämde bäst."),
}
ANNUAL["es-ES"] = ANNUAL["es-US"] = ANNUAL["es"]
ANNUAL["pt-PT"] = tuple(x.replace("registro", "registo") for x in ANNUAL["pt-BR"])
for lang, (annual, joint, review) in ANNUAL.items():
    sec = L[lang]["full"].split("\n\n")
    k = 1 if lang in ("nl", "sv") else 0  # 這兩語開頭多一段「App 介面為英文」
    dates, personal, charts, learn = (sec[i + k].split("\n") for i in (2, 4, 5, 6))
    dates.insert(2, joint)
    personal.insert(1, annual)
    learn[:] = [_re.sub(r"\b13\b|13(?=[課课강])", "18", x) for x in learn]
    learn.append(review)

    def build():
        s = list(sec)
        for i, x in ((2, dates), (4, personal), (5, charts), (6, learn)):
            s[i + k] = "\n".join(x)
        return "\n\n".join(s)

    # 超過 4000 字：依序拿掉「靜坐與營業時段」（18 種情境已含）、「神煞圖鑑」、「發訊息時機」、「吉時通知」
    for x, words in (
        (dates, "Meditat|Medytac|Medita|Meditas|Médita|Thiền|التأمل"),
        (charts, "Glossa|Glosario|Glossário|Kamus|Từ điển|معجم|sözlüğü|Słownicz|Lexikon"),
        (dates, "Best time to send|Momento para enviar|Hora de enviar|Waktu kirim|Thời điểm gửi|وقت الإرسال|Moment d'envoi|Bästa tid att skicka|Beste moment om|Gönderme zamanı|Momento|Zeitpunkt|Kiedy"),
        (dates, "Notifica|Powiadomienia|Meldingen|Benachrichtig"),
    ):
        if len(build()) <= 4000:
            break
        for i, line in enumerate(x):
            if i and _re.search(words, line.split(":")[0]):
                print(f"{lang} 刪去：{x.pop(i)[:60]}")
                break
    L[lang]["full"] = build()
