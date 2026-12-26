# Telegram Süper Bot (Aria2 + Torrent Arama + Kontrol) Kurulum Rehberi

Keenetic modeminizde sadece **~2 MB RAM** tüketerek çalışan, Telegram'dan torrent arayıp tek tıkla indirebilen, hız limiti ayarlayabilen ve modem durumunu raporlayan bot kurulumu.

## 1. Kendi Telegram Botunuzu Oluşturma

1. Telegram'da **`@BotFather`** ile sohbet başlatın ve `/newbot` yazın.
2. Botunuza bir isim ve kullanıcı adı (`..._bot`) verin. Verilen **Bot Token**'ı not alın.
3. Kendi **Chat ID** numaranızı öğrenmek için **`@userinfobot`**'a `/start` yazın (çıkan sayı sizin `TG_CHAT_ID` numaranızdır).

## 2. Modemde Ayar Dosyalarını Oluşturma

```sh
opkg update && opkg install jq curl coreutils-base64 aria2

cat > /opt/etc/telegram.conf << 'EOF'
TG_BOT_TOKEN="BURAYA_BOT_TOKEN"
TG_CHAT_ID="BURAYA_CHAT_ID"
EOF
chmod 600 /opt/etc/telegram.conf

cat > /opt/etc/tgbot.conf << 'EOF'
TERMINAL_PIN="1923"
ARIA_RPC="http://127.0.0.1:6800/jsonrpc"
ARIA_SECRET="token:ARIA2_RPC_SIFRENIZ"
WOL_MAC="AA:BB:CC:DD:EE:FF"
EOF
chmod 600 /opt/etc/tgbot.conf
```

> **Güvenlik:** Bot yalnızca `TG_CHAT_ID` içindeki sizin hesabınızdan gelen mesajlara cevap verir. `/cmd <PIN> <komut>` terminal özelliği ek olarak PIN korumalıdır (`TERMINAL_PIN` değerini mutlaka kendinize göre değiştirin).

## 3. Bot Özellikleri ve Komutlar

- **Doğrudan Gönder & İndir:** Sohbete `magnet:?` linki, HTTP linki veya `.torrent` dosyası gönderin → Aria2 anında indirir.
- `/menu` — Butonlu canlı ana kontrol paneli
- `/ara <film/dizi>` — Torrent arar, boyut & seed sayısıyla listeler, tek tıkla indirir
- `/indir` — Aktif indirmeler, hızlar, Duraklat / Devam / Temizle
- `/hiz` — Anlık Aria2 indirme hız limiti (`Sınırsız`, `5M`, `2M`, `1M`, `500K`)
- `/durum` — RAM, CPU, disk, Zapret, VPN ve evde kim var özeti
- `/wol` — Evdeki bilgisayarı uzaktan uyandırır
- `/vpn <site.com>` — Akıllı VPN (`vpn-domains`) listesine alan adı ekler
- `/cmd <PIN> <komut>` — PIN korumalı uzak SSH komutu çalıştırır
