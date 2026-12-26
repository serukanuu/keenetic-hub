#!/opt/bin/sh
# ==============================================================================
#  Keenetic Hub — Modüler OPKG Kontrol Merkezi Kurulum Sihirbazı (v1.0)
#  Tüm Keenetic OPKG (MIPS / MIPSel / ARM / aarch64) modelleriyle uyumludur.
# ==============================================================================
export PATH="/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin"

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/serukanu/keenetic-hub/main}"
HUB_PORT="1111"

c_ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$1"; }
c_info() { printf '\033[1;36m[BİLGİ]\033[0m %s\n' "$1"; }
c_warn() { printf '\033[1;33m[UYARI]\033[0m %s\n' "$1"; }
c_err()  { printf '\033[1;31m[HATA]\033[0m %s\n' "$1"; exit 1; }

echo "================================================================"
echo "   Keenetic Hub — OPKG Ev Ağı Kontrol Merkezi Kurulumu (v1.0)   "
echo "================================================================"

# 1) Ortam Kontrolü
[ -d /opt/etc ] || c_err "OPKG (/opt) bulunamadı! Önce Keenetic'e OPKG (Entware) kurmalısınız."
command -v opkg >/dev/null 2>&1 || c_err "opkg komutu bulunamadı!"

LAN_IP=$(ip -4 addr show br0 2>/dev/null | awk '/inet /{print $2}' | cut -d/ -f1 | head -n 1)
[ -z "$LAN_IP" ] && LAN_IP="192.168.1.1"
WAN_IF=$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' | head -n 1)
[ -z "$WAN_IF" ] && WAN_IF="eth3"
BUDDY_IP=$(ndmc -c "show mws member" 2>/dev/null | awk '/ip:/{print $2; exit}')
[ -z "$BUDDY_IP" ] && BUDDY_IP="$LAN_IP"

c_info "Algılanan LAN IP: ${LAN_IP} | WAN Arayüzü: ${WAN_IF}"

# 2) Kullanıcı Tercihleri
printf "Hava durumu şehir adı [İstanbul]: "
read -r W_CITY </dev/tty
[ -z "$W_CITY" ] && W_CITY="İstanbul"

printf "Enlem (Latitude) [41.0082]: "
read -r W_LAT </dev/tty
[ -z "$W_LAT" ] && W_LAT="41.0082"

printf "Boylam (Longitude) [28.9784]: "
read -r W_LON </dev/tty
[ -z "$W_LON" ] && W_LON="28.9784"

printf "KeenDNS adresiniz (opsiyonel, ör: evim.keenetic.pro, boş geçilebilir): "
read -r KEENDNS </dev/tty
[ -z "$KEENDNS" ] && KEENDNS="ornek.keenetic.pro"

printf "Dış erişim (KeenDNS) şifresi (kullanıcı: admin) [Keenetic123!]: "
read -r EXT_PASS </dev/tty
[ -z "$EXT_PASS" ] && EXT_PASS="Keenetic123!"

printf "MQTT & Ev Otomasyon Merkezi (:1111/mqtt/) kurulsun mu? [E/h]: "
read -r INS_MQTT </dev/tty
[ -z "$INS_MQTT" ] && INS_MQTT="E"

printf "USB HDD SMART Disk Sağlık Takibi kurulsun mu? [E/h]: "
read -r INS_SMART </dev/tty
[ -z "$INS_SMART" ] && INS_SMART="E"

# 3) OPKG Paketleri
c_info "Gerekli OPKG paketleri kuruluyor..."
opkg update >/dev/null 2>&1
PKGS="lighttpd lighttpd-mod-cgi lighttpd-mod-auth lighttpd-mod-authn_file curl jq etherwake vnstat2 cron"
case "$INS_MQTT" in e|E|y|Y) PKGS="$PKGS mosquitto-ssl mosquitto-client-nossl" ;; esac
case "$INS_SMART" in e|E|y|Y) PKGS="$PKGS smartmontools" ;; esac
opkg install $PKGS >/dev/null 2>&1 || c_warn "Bazı paketler kurulamadı, devam ediliyor..."

# 4) Dizinler ve Dosya İndirme
mkdir -p /opt/www/hub/cgi-bin /opt/www/hub/opkg /opt/www/hub/mqtt /opt/etc/lighttpd/conf.d /opt/bin

dl() {
  local src="$1" dst="$2"
  if [ -f "./$src" ]; then
    cp "./$src" "$dst"
  else
    curl -fsSL "${REPO_RAW}/${src}" -o "$dst" || c_err "İndirilemedi: ${src}"
  fi
}

c_info "Hub ve OPKG Web dosyaları kuruluyor..."
dl "files/hub/index.html"        "/opt/www/hub/index.html"
dl "files/hub/cgi-bin/hub.sh"    "/opt/www/hub/cgi-bin/hub.sh"
dl "files/hub/opkg/index.html"   "/opt/www/hub/opkg/index.html"
dl "files/hub/cgi-bin/opkg.sh"   "/opt/www/hub/cgi-bin/opkg.sh"
dl "files/bin/hub-netmon.sh"     "/opt/bin/hub-netmon.sh"
chmod +x /opt/www/hub/cgi-bin/hub.sh /opt/www/hub/cgi-bin/opkg.sh /opt/bin/hub-netmon.sh

# Placeholder'ları kullanıcının değerleriyle değiştir
for f in /opt/www/hub/index.html /opt/www/hub/cgi-bin/hub.sh; do
  sed -i \
    -e "s|__KEENDNS__|${KEENDNS}|g" \
    -e "s|__WEATHER_CITY__|${W_CITY}|g" \
    -e "s|__WEATHER_LAT__|${W_LAT}|g" \
    -e "s|__WEATHER_LON__|${W_LON}|g" \
    -e "s|__BUDDY_IP__|${BUDDY_IP}|g" \
    -e "s|__WOL_MAC__|00:00:00:00:00:00|g" \
    -e "s|192\.168\.1\.1|${LAN_IP}|g" \
    "$f"
done

# 5) vnStat2 WAN arayüzü
sed -i "s|^Interface .*|Interface \"${WAN_IF}\"|" /opt/etc/vnstat.conf 2>/dev/null || true
[ -x /opt/etc/init.d/S32vnstat2 ] && /opt/etc/init.d/S32vnstat2 restart </dev/null >/dev/null 2>&1

# 6) Lighttpd yapılandırması + Keenetic S80lighttpd çakışma düzeltmesi
printf 'admin:%s\n' "$EXT_PASS" > /opt/etc/lighttpd/htpasswd
chmod 600 /opt/etc/lighttpd/htpasswd

cat > /opt/etc/lighttpd/conf.d/90-keenetic-hub.conf << EOF
server.modules += ( "mod_cgi", "mod_auth", "mod_authn_file" )
\$SERVER["socket"] == ":${HUB_PORT}" {
  server.document-root = "/opt/www/hub"
  index-file.names = ( "index.html" )
  cgi.assign = ( ".sh" => "/opt/bin/sh" )
  \$HTTP["remoteip"] == "127.0.0.1" {
    auth.backend = "plain"
    auth.backend.plain.userfile = "/opt/etc/lighttpd/htpasswd"
    auth.require = ( "/" => ( "method" => "basic", "realm" => "Keenetic Hub", "require" => "valid-user" ) )
  }
}
EOF

# KeeneticOS /usr/sbin/lighttpd ile pidof çakışmasını kalıcı önleyen S80lighttpd
cat > /opt/etc/init.d/S80lighttpd << 'EOF'
#!/bin/sh
export PATH=/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin
BIN="/opt/sbin/lighttpd"
CONF="/opt/etc/lighttpd/lighttpd.conf"
get_pids() { ps w | grep "$BIN" | grep "$CONF" | grep -v grep | awk '{print $1}'; }
case "$1" in
  start)   P=$(get_pids); [ -n "$P" ] && exit 0; "$BIN" -f "$CONF" ;;
  stop)    P=$(get_pids); [ -n "$P" ] && kill $P 2>/dev/null ;;
  restart) "$0" stop; sleep 1; "$0" start ;;
  status)  P=$(get_pids); [ -n "$P" ] && echo "alive ($P)" || { echo "dead"; exit 1; } ;;
esac
EOF
chmod +x /opt/etc/init.d/S80lighttpd
/opt/etc/init.d/S80lighttpd restart </dev/null >/dev/null 2>&1

# 7) Opsiyonel: MQTT & Ev Otomasyon Merkezi
case "$INS_MQTT" in
  e|E|y|Y)
    c_info "MQTT & Otomasyon Merkezi (:1111/mqtt/) kuruluyor..."
    dl "files/hub/mqtt/index.html"    "/opt/www/hub/mqtt/index.html"
    dl "files/hub/cgi-bin/mqtt.sh"    "/opt/www/hub/cgi-bin/mqtt.sh"
    dl "files/bin/home-presence.sh"   "/opt/bin/home-presence.sh"
    dl "files/bin/mqtt-rules-eval.sh" "/opt/bin/mqtt-rules-eval.sh"
    chmod +x /opt/www/hub/cgi-bin/mqtt.sh /opt/bin/home-presence.sh /opt/bin/mqtt-rules-eval.sh
    sed -i "s|192\.168\.1\.1|${LAN_IP}|g" /opt/www/hub/mqtt/index.html /opt/www/hub/cgi-bin/mqtt.sh /opt/bin/home-presence.sh /opt/bin/mqtt-rules-eval.sh

    mkdir -p /opt/etc/mosquitto
    cat > /opt/etc/mosquitto/mosquitto.conf << EOF
listener 1883 ${LAN_IP}
allow_anonymous true
persistence false
EOF
    [ -x /opt/etc/init.d/S80mosquitto ] && /opt/etc/init.d/S80mosquitto restart </dev/null >/dev/null 2>&1
    curl -s http://127.0.0.1:79/rci/show/ip/hotspot 2>/dev/null | grep -oE '"mac"[[:space:]]*:[[:space:]]*"[^"]+"' | sed 's/.*"mac"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' | tr 'A-Z' 'a-z' | sort -u > /opt/etc/known_macs.txt
    /opt/bin/home-presence.sh >/dev/null 2>&1
    ;;
esac

# 8) Opsiyonel: USB HDD SMART Takibi
case "$INS_SMART" in
  e|E|y|Y)
    c_info "USB HDD SMART Takibi kuruluyor..."
    dl "files/bin/hdd-smart-check.sh" "/opt/bin/hdd-smart-check.sh"
    chmod +x /opt/bin/hdd-smart-check.sh
    GOOD_FL=""
    for fl in "-d sat,12" "-d sat" "-d usbjmicron" "-d usbsunplus" ""; do
      if smartctl -H $fl /dev/sda 2>/dev/null | grep -qiE "PASSED|OK|FAILED"; then GOOD_FL="$fl"; break; fi
    done
    sed -i "s|^SMART_FLAG=.*|SMART_FLAG=\"${GOOD_FL}\"|" /opt/bin/hdd-smart-check.sh
    /opt/bin/hdd-smart-check.sh >/dev/null 2>&1
    ;;
esac

# 9) Aktif Vixie Cron Kaydı (/opt/var/spool/cron/crontabs/root)
mkdir -p /opt/var/spool/cron/crontabs
touch /opt/var/spool/cron/crontabs/root
sed '/# BEGIN KEENETIC_HUB_JOBS/,/# END KEENETIC_HUB_JOBS/d' /opt/var/spool/cron/crontabs/root > /tmp/kh_cron.tmp
echo "# BEGIN KEENETIC_HUB_JOBS" >> /tmp/kh_cron.tmp
[ -x /opt/bin/home-presence.sh ] && echo "* * * * * /opt/bin/home-presence.sh >/dev/null 2>&1" >> /tmp/kh_cron.tmp
[ -x /opt/bin/hdd-smart-check.sh ] && echo "0 12 * * * /opt/bin/hdd-smart-check.sh >/dev/null 2>&1" >> /tmp/kh_cron.tmp
echo "# END KEENETIC_HUB_JOBS" >> /tmp/kh_cron.tmp
crontab /tmp/kh_cron.tmp 2>/dev/null || mv /tmp/kh_cron.tmp /opt/var/spool/cron/crontabs/root
rm -f /tmp/kh_cron.tmp
[ -x /opt/etc/init.d/S10cron ] && /opt/etc/init.d/S10cron restart </dev/null >/dev/null 2>&1

# 10) KeenDNS Uzak Erişim Proxy (Opsiyonel — Port açmadan HTTPS!)
if [ "$KEENDNS" != "ornek.keenetic.pro" ] && command -v ndmc >/dev/null 2>&1; then
  c_info "KeenDNS HTTPS uzak erişim proxy'si (hub.${KEENDNS}) ekleniyor..."
  ndmc -c "ip http proxy hub" >/dev/null 2>&1
  ndmc -c "ip http proxy hub upstream http 127.0.0.1 ${HUB_PORT}" >/dev/null 2>&1
  ndmc -c "ip http proxy hub domain ndns" >/dev/null 2>&1
  ndmc -c "ip http proxy hub ssl redirect" >/dev/null 2>&1
  ndmc -c "system configuration save" >/dev/null 2>&1
  c_ok "Uzaktan erişim hazır: https://hub.${KEENDNS}/ (admin / ${EXT_PASS})"
fi

# 11) Otomatik Canlı Doğrulama Testi
sleep 1
CODE=$(curl -s -o /dev/null -w "%{http_code}" "http://${LAN_IP}:${HUB_PORT}/")
if [ "$CODE" = "200" ]; then
  c_ok "Kurulum başarıyla tamamlandı! (Hub HTTP 200)"
  echo ""
  echo "  Ana Panel     : http://${LAN_IP}:${HUB_PORT}/"
  echo "  OPKG Mağazası : http://${LAN_IP}:${HUB_PORT}/opkg/"
  [ -f /opt/www/hub/mqtt/index.html ] && echo "  MQTT Otomasyon: http://${LAN_IP}:${HUB_PORT}/mqtt/"
  echo "  Dış Erişim    : admin / ${EXT_PASS} (KeenDNS üzerinden)"
  echo ""
else
  c_warn "Hub HTTP ${CODE} döndürdü. Kontrol için: /opt/etc/init.d/S80lighttpd status"
fi
