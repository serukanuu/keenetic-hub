# Google Drive Pro Yedekleme Kurulum Rehberi

Bu rehber, Keenetic'e bağlı USB diskinizi `rclone` ile gece saatlerinde otomatik olarak Google Drive'a yedeklemenizi sağlar.

## 1. Kendi Google Cloud OAuth Anahtarınızı Oluşturma (Önerilen)

`rclone`'un ortak istemcisi yoğunluktan dolayı hız/erişim limitine takılabilir. Kendi ücretsiz OAuth anahtarınızı 3 dakikada oluşturun:

1. [Google Cloud Console](https://console.cloud.google.com/) adresine girin ve yeni bir proje oluşturun (örn. `rclone-keenetic`).
2. **APIs & Services → Library** bölümünden **Google Drive API** arayıp **Enable** yapın.
3. **Google Auth Platform → Audience** bölümünde **External** seçin ve uygulamayı **Publish App** (Production) durumuna alın *(böylece token 7 günde bir düşmez, kalıcı olur)*.
4. **Clients → Create Client → Desktop App** seçin. Verilen **Client ID** ve **Client Secret** bilgilerini not alın.

## 2. OPKG Üzerinde `rclone` Kurulumu ve Yetkilendirme

```sh
opkg update && opkg install rclone
mkdir -p /opt/etc/rclone
rclone config --config=/opt/etc/rclone/rclone.conf
```

- Yeni remote adı: `gdrive`
- Storage türü: `drive` (Google Drive)
- `client_id` ve `client_secret` alanlarına 1. adımdaki bilgileri yapıştırın.
- Scope: `1` (Full access)
- `Use web browser to automatically authenticate?` → **`n`** seçin.
- Bilgisayarınızda (Windows/Mac) `rclone authorize "drive" "<CLIENT_ID>" "<CLIENT_SECRET>"` çalıştırıp çıkan JSON token'ı modeme yapıştırın.

Doğrulama:
```sh
rclone lsd gdrive: --config=/opt/etc/rclone/rclone.conf
```

## 3. Gece Otomatik Yedekleme Zamanlaması (Vixie Cron)

> **Önemli:** Keenetic OPKG'de Vixie `cron` yalnızca `/opt/var/spool/cron/crontabs/root` dosyasını okur (`/opt/etc/crontab` dosyasını okumaz!).

Örnek gece `02:30 – 07:30` yedekleme satırları:
```sh
crontab -l > /tmp/mycron 2>/dev/null
cat >> /tmp/mycron << 'EOF'
30 2 * * * /opt/bin/rclone copy /tmp/mnt/HDD/Yedeklenecek gdrive:Keenetic-Yedek/ --config=/opt/etc/rclone/rclone.conf >/dev/null 2>&1
30 7 * * * pkill -f "rclone copy" 2>/dev/null || true
EOF
crontab /tmp/mycron && rm -f /tmp/mycron
/opt/etc/init.d/S10cron restart
```

> **İpucu:** Keenetic'te zamanlı yeniden başlatma ("Tazeleme") kullanıyorsanız, yedekleme başlamadan önceye (örn. `02:15`) ayarlayın ki yedekleme yarıda kesilmesin.
