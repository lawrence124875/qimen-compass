#!/usr/bin/env python3
"""把 play_stats.py 產生的 OUT/latest.md 轉成好讀的中文並加密，寫成 OUT/tg/latest.enc 與 latest.ts，
由 play_stats.yml 推到本 repo 的 telegram-outbox 分支；tw-stock-alert 的 telegram-relay 定時取走、解密，
用台股 App 的 Telegram 機器人送到 Lawrence 的私人對話。
公開 repo：只存密文（X25519 + AES-GCM），日誌不印任何數字。
  OUT=out python3 telegram_report.py
"""
import base64, os, re, sys, time, zlib
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

RELAY_PUBKEY = 'LIR6inZde+oJdPJkxgr3WFy1DWMP6Btapu76lCDc9VA='

NAMES = {
    'TW': '台灣', 'HK': '香港', 'MO': '澳門', 'CN': '中國', 'JP': '日本', 'KR': '韓國', 'SG': '新加坡',
    'MY': '馬來西亞', 'TH': '泰國', 'VN': '越南', 'ID': '印尼', 'PH': '菲律賓', 'MM': '緬甸', 'KH': '柬埔寨',
    'IN': '印度', 'PK': '巴基斯坦', 'BD': '孟加拉', 'LK': '斯里蘭卡', 'NP': '尼泊爾', 'UZ': '烏茲別克',
    'KZ': '哈薩克', 'AM': '亞美尼亞', 'AZ': '亞塞拜然', 'GE': '喬治亞', 'TR': '土耳其', 'IR': '伊朗',
    'IQ': '伊拉克', 'SA': '沙烏地', 'AE': '阿聯', 'QA': '卡達', 'KW': '科威特', 'IL': '以色列', 'JO': '約旦',
    'YE': '葉門', 'EG': '埃及', 'MA': '摩洛哥', 'TN': '突尼西亞', 'DZ': '阿爾及利亞', 'NG': '奈及利亞',
    'KE': '肯亞', 'ET': '衣索比亞', 'ZA': '南非', 'RW': '盧安達', 'SD': '蘇丹', 'MG': '馬達加斯加', 'GH': '迦納',
    'US': '美國', 'CA': '加拿大', 'MX': '墨西哥', 'BR': '巴西', 'AR': '阿根廷', 'CL': '智利', 'CO': '哥倫比亞',
    'PE': '秘魯', 'UY': '烏拉圭', 'NI': '尼加拉瓜', 'VE': '委內瑞拉', 'EC': '厄瓜多',
    'GB': '英國', 'IE': '愛爾蘭', 'FR': '法國', 'DE': '德國', 'NL': '荷蘭', 'BE': '比利時', 'LU': '盧森堡',
    'CH': '瑞士', 'AT': '奧地利', 'IT': '義大利', 'ES': '西班牙', 'PT': '葡萄牙', 'GR': '希臘', 'SE': '瑞典',
    'NO': '挪威', 'DK': '丹麥', 'FI': '芬蘭', 'IS': '冰島', 'PL': '波蘭', 'CZ': '捷克', 'SK': '斯洛伐克',
    'HU': '匈牙利', 'RO': '羅馬尼亞', 'BG': '保加利亞', 'HR': '克羅埃西亞', 'RS': '塞爾維亞', 'SI': '斯洛維尼亞',
    'UA': '烏克蘭', 'BY': '白俄羅斯', 'RU': '俄羅斯', 'LT': '立陶宛', 'LV': '拉脫維亞', 'EE': '愛沙尼亞',
    'AU': '澳洲', 'NZ': '紐西蘭', 'ZZ': '未知',
}

def friendly(md: str) -> str:
    md = re.sub(r'\b([A-Z]{2})(?= \d)', lambda m: NAMES.get(m.group(1), m.group(1)), md)
    md = md.replace('## ', '【').replace('# ', '')
    lines = [(l + '】' if l.startswith('【') else l) for l in md.splitlines()]
    return '\n'.join(lines).replace('**', '').strip()

def encrypt(text: str) -> str:
    pub = X25519PublicKey.from_public_bytes(base64.b64decode(RELAY_PUBKEY))
    eph = X25519PrivateKey.generate()
    key = HKDF(hashes.SHA256(), 32, None, b'lclab-telegram-relay-v1').derive(eph.exchange(pub))
    nonce = os.urandom(12)
    ct = AESGCM(key).encrypt(nonce, zlib.compress(text.encode('utf-8'), 9), None)
    raw = eph.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)
    return base64.b64encode(raw + nonce + ct).decode()

def main():
    out = os.environ.get('OUT', 'out')
    text = friendly(open(os.path.join(out, 'latest.md'), encoding='utf-8').read())
    os.makedirs(os.path.join(out, 'tg'), exist_ok=True)
    open(os.path.join(out, 'tg', 'latest.enc'), 'w').write(encrypt(text))
    open(os.path.join(out, 'tg', 'latest.ts'), 'w').write(str(int(time.time())))
    print('::notice title=Telegram::已加密寫入 outbox')

if __name__ == '__main__':
    main()
