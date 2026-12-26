# IPTV (`xupnpd2`), Aria2 → MiniDLNA Otomatik Taşıma & Türkçe Altyazı Rehberi

## 1. IPTV Sunucusu (`xupnpd2` — Transcode Yok, ~%2 CPU)

```sh
opkg update && opkg install xupnpd2
mkdir -p /tmp/mnt/HDD/IPTV
```
`/opt/etc/xupnpd2/xupnpd.cfg` içinde `media_root=/tmp/mnt/HDD/IPTV/` ve `http_port=4044` ayarlayıp `/opt/etc/init.d/S94xupnpd2 restart` çalıştırın.
- Hub (`:1111`) üzerindeki IPTV kartındaki `🔑` butonundan M3U linkinizi yapıştırıp **`Çek`** demeniz yeterlidir.
- Smart TV (LG/Samsung) veya Android Box'ta (VLC / Kodi / Nova Player) yerel ağ DLNA sunucusu olarak otomatik görünür.

## 2. Aria2 İndirmelerinin Anında TV'ye (MiniDLNA) Düşmesi

MiniDLNA'nın her indirmede yarım saat yeniden tarama yapmasının 2 sebebi vardır: veritabanının medya klasörü içinde olması ve yarım inmiş dosyaların taranması.

1. Keenetic'te DLNA veritabanını ayrı gizli klasöre alın:
   ```cli
   dlna db-directory HDD:/.dlna_db
   dlna directory HDD:/Bitenler
   system configuration save
   ```
2. `/opt/etc/aria2.conf` içinde indirme klasörünü geçici klasöre ayarlayın ve bitiş kancasını ekleyin:
   ```ini
   dir=/tmp/mnt/HDD/Indiriliyor
   on-download-complete=/opt/bin/aria2-on-complete.sh
   ```
3. İndirme %100 bittiğinde aynı disk içinde anlık (`0.01 sn`) taşıma yapan kanca betiği (`/opt/bin/aria2-on-complete.sh`):
   ```sh
   #!/opt/bin/sh
   SRC_DIR="/tmp/mnt/HDD/Indiriliyor"
   DST_DIR="/tmp/mnt/HDD/Bitenler"
   FILEPATH="$3"
   [ -z "$FILEPATH" ] && exit 0
   case "$FILEPATH" in
     "$SRC_DIR"/*)
       TOP="${FILEPATH#$SRC_DIR/}"; TOP="${TOP%%/*}"
       [ -e "$SRC_DIR/$TOP" ] && mv -f "$SRC_DIR/$TOP" "$DST_DIR/"
       [ -x /opt/bin/fetch-tr-sub.sh ] && /opt/bin/fetch-tr-sub.sh "$DST_DIR/$TOP"
       ;;
   esac
   ```

## 3. Otomatik Türkçe `.srt` Altyazı İndirme

OpenSubtitles REST API üzerinden (API anahtarı gerekmeden) inen `.mkv`/`.mp4` filmin birebir aynı adıyla `.srt` Türkçe altyazısını yanına indirir:
```sh
curl -4 -s -H "User-Agent: VLSub 0.11.1" \
  "https://rest.opensubtitles.org/search/query-film%20adi/sublanguageid-tur" \
  | jq -r '[.[] | select(.SubFormat=="srt")] | sort_by(-(.SubDownloadsCnt|tonumber)) | .[0].SubDownloadLink'
```
İndirilen `.gz` dosyası `gunzip -c` ile doğrudan filmin yanına `.srt` olarak açıldığında LG TV / Android Box altyazıyı otomatik algılar.
