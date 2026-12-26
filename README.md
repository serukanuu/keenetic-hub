# Keenetic Hub — OPKG Ev Ağı Kontrol Merkezi

Keenetic router'lar (MIPS, MIPSel, ARM/aarch64) için **sıfır ek RAM** (`lighttpd` + `/bin/sh` CGI) prensibiyle geliştirilmiş modern, koyu/açık temalı, sürükle-bırak destekli kontrol paneli ve OPKG yönetim paketi.

## Özellikler

- **Keenetic Hub (`:1111`):**
  - Koyu / Açık tema geçişi (tüm alt panellerle senkron)
  - Sürükle-bırak özelleştirilebilir widget düzeni
  - Canlı sistem verileri (Uptime, Sıcaklık, CPU, RAM, WAN IP, Diskler, USB HDD SMART durumu)
  - Hareketli SVG ikonlu **3 günlük Hava Durumu** (Open-Meteo), **Mini Radyo** (Türk Halk Müziği, Türkçe Müzik, Lo-Fi — ileri/geri + ses hafızalı), **Canlı Ping Radarı** ve **Aktif Cihazlar**
  - Tek tık **İnternet Hız Testi**, **Reklam Engelleme & DPI Skoru**, **Wake-on-LAN** (Keenetic cihaz listesinden otomatik senkron), **Akıllı VPN (Split-Tunnel)** domain yönetimi
- **OPKG Web Paket Yöneticisi (`:1111/opkg/`):** SSH açmadan tarayıcıdan Entware paketi arama, kurma ve kaldırma.
- **MQTT & Ev Otomasyon Merkezi (`:1111/mqtt/`):** Mosquitto (`:1883`) ile kod yazmadan görsel **EĞER → YAP** kuralları, canlı varlık takibi ve yabancı cihaz alarmı.
- **Güvenli Çift Erişim:** Yerel ağda şifresiz, KeenDNS üzerinden dışarıdan erişimde otomatik Basic Auth korumalı.
- **`S80lighttpd` Kalıcı Düzeltmesi:** Yeniden başlatmalarda KeeneticOS'un yerleşik `lighttpd` servisiyle yaşanan `pidof` çakışmasını otomatik çözer.

## Tek Satırda Kurulum

Keenetic OPKG SSH bağlantınızdan (varsayılan port `222`) şu komutu çalıştırın:

```sh
curl -fsSL https://raw.githubusercontent.com/serukanu/keenetic-hub/main/install.sh | sh
```

Kurulum sihirbazı LAN IP'nizi, WAN arayüzünüzü ve Mesh düğümünüzü otomatik algılar; şehir ve isteğe bağlı modülleri (`MQTT`, `HDD SMART`) sorar, kurulum sonunda otomatik `HTTP 200` testi yapar.

## Uzaktan Erişim (KeenDNS — Port Açmaya Gerek Yok!)

- **Ev içinden (`http://192.168.1.1:1111/`):** Hiçbir port veya güvenlik duvarı ayarı gerekmez, kurulum bittiği anda şifresiz açılır.
- **İş yerinden / dışarıdan (`https://hub.alanadiniz.keenetic.pro/`):**
  - Port yönlendirme (Port Forwarding) **açmanıza gerek yoktur!**
  - Kurulum sırasında KeenDNS alan adınızı girerseniz `install.sh` bunu **otomatik olarak** Keenetic'in yerleşik HTTPS ters proxy'sine (`ip http proxy hub → 127.0.0.1:1111`) ekler ve kurulumda belirlediğiniz `admin` şifresiyle korur.
  - İsterseniz Keenetic arayüzünden de elle ekleyebilirsiniz: **Alan Adı (KeenDNS) → 4. Seviye Alan Adları → Ekle → Ad: `hub`, Hedef: `Bu Keenetic (127.0.0.1)`, Port: `1111`, HTTPS**.

## Kaldırma

```sh
curl -fsSL https://raw.githubusercontent.com/serukanu/keenetic-hub/main/uninstall.sh | sh
```

## Gelişmiş Kurulum Rehberleri (`docs/`)

Kişisel hesap, OAuth veya harici sunucu gerektiren gelişmiş özellikler için adım adım rehberler:

- [Google Drive Pro Yedekleme Paneli (`:2222`) Kurulum Rehberi](docs/GOOGLE-DRIVE-YEDEKLEME.md)
- [Telegram Süper Bot (Aria2 + Torrent Arama + PIN'li Terminal) Rehberi](docs/TELEGRAM-BOT-KURULUMU.md)
- [Oracle Cloud WireGuard VPN + AdGuard Home (DoT) + Split-Tunnel Rehberi](docs/ORACLE-CLOUD-VPN-ADGUARD.md)
- [IPTV (`xupnpd2`), Aria2 → MiniDLNA Otomatik Taşıma & Türkçe Altyazı Rehberi](docs/IPTV-VE-DLNA-ALTYAZI.md)

## Sık Sorulan Sorular

- **Hangi Keenetic modellerinde çalışır?** OPKG (Entware) destekleyen tüm modellerde (Hero DSL, Hopper, Ultra, Peak, Giant, Viva, Extra vb.) çalışır.
- **Modemin RAM'ini yorar mı?** Hayır; tüm paneller statik HTML + anlık çalışan `/bin/sh` CGI betikleridir (arka planda ek RAM tüketmez).
- **Yeniden başlatınca panel kapanır mı?** Hayır; kurulum betiği `S80lighttpd` çakışmasını otomatik düzelttiği için her yeniden başlatmada otomatik açılır.

## Lisans

[MIT](LICENSE)
