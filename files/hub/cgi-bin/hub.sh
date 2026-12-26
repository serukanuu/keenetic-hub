#!/bin/sh
export PATH="/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin"

json_esc() {
  printf "%s" "$1" | tr "\t" " " | tr -d "\000-\010\013-\037" | sed "s/\\\\/\\\\\\\\/g; s/\"/\\\\\"/g" | tr -d "\r\n"
}

ACTION=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*action=\([^&]*\).*/\1/p")
SVC=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*svc=\([^&]*\).*/\1/p")
MAC=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*mac=\([^&]*\).*/\1/p" | sed "s/%3A/:/g; s/%3a/:/g")
SRC=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*src=\([^&]*\).*/\1/p")
[ -z "$ACTION" ] && ACTION="status"

printf "Content-Type: application/json; charset=utf-8\r\n\r\n"

is_proc() {
  ps w | grep -E "$1" | grep -v grep >/dev/null 2>&1 && echo "true" || echo "false"
}

case "$ACTION" in
  status)
    LOAD=$(cut -d" " -f1-3 /proc/loadavg 2>/dev/null)
    UP=$(awk "{d=int(\$1/86400);h=int((\$1%86400)/3600);m=int((\$1%3600)/60); printf \"%dg %ds %ddk\", d, h, m}" /proc/uptime 2>/dev/null)
    MEM_TOT=$(awk "/MemTotal/{printf \"%d\", \$2/1024}" /proc/meminfo)
    MEM_AV=$(awk "/MemAvailable/{printf \"%d\", \$2/1024}" /proc/meminfo)
    MEM_USED=$((MEM_TOT - MEM_AV))
    TEMP=$(ndmc -c "show interface WifiMaster0" 2>/dev/null | awk "/temperature:/{print \$2; exit}")
    [ -z "$TEMP" ] && TEMP="-"
    WAN_IP=$(ip -4 addr show ppp1 2>/dev/null | awk "/inet /{print \$2}" | cut -d/ -f1)
    [ -z "$WAN_IP" ] && WAN_IP="-"
    LAST_BKP=$(cat /opt/etc/rclone/last_sysbackup.txt 2>/dev/null | tr -d "\r\n")
    [ -z "$LAST_BKP" ] && LAST_BKP="Henuz alinmadi"

    VN_DAY=$(vnstat -i ppp1 --oneline b 2>/dev/null | awk -F";" "{printf \"%.2f GB / %.2f GB\", \$4/1073741824, \$5/1073741824}")
    VN_MON=$(vnstat -i ppp1 --oneline b 2>/dev/null | awk -F";" "{printf \"%.2f GB\", \$11/1073741824}")
    [ -z "$VN_DAY" ] && VN_DAY="0.00 GB / 0.00 GB"
    [ -z "$VN_MON" ] && VN_MON="0.00 GB"

    BM=$(ndmc -c "show mws member" 2>/dev/null)
    B_TX=$(printf "%s\n" "$BM" | awk "/txrate:/{print \$2; exit}")
    B_RSSI=$(printf "%s\n" "$BM" | awk "/rssi:/{print \$2; exit}")
    B_ASSOC=$(printf "%s\n" "$BM" | awk "/associations:/{print \$2; exit}")
    S_BUDDY="false"
    [ -n "$B_TX" ] && S_BUDDY="true"

    S_ZAPRET=$(is_proc "/opt/zapret/nfq/nfqws")
    S_FB=$(is_proc "filebrowser")
    S_ARIA=$(is_proc "aria2c")
    S_NETDATA=$(is_proc "netdata")
    S_HM=$(is_proc "keenetic_zapret_otomasyon")
    S_CRON=$(is_proc "cron -s")
    S_SSH=$(is_proc "dropbear.*222|/opt/sbin/dropbear")
    S_IPERF=$(is_proc "iperf3 -s")
    S_VNSTAT=$(is_proc "vnstatd")
    S_MQTT=$(is_proc "mosquitto")
    S_IPTV=$(is_proc "xupnpd2")
    S_SIB=$(is_proc "shellinaboxd")
    S_TGBOT=$(is_proc "keenetic-tgbot.sh")
    S_WG=$(ndmc -c "show interface Wireguard0" 2>/dev/null | grep -q "online: yes" && echo true || echo false)
    S_YEDEK="false"
    if [ -f /tmp/rclone_backup.lock ]; then
      p=$(cat /tmp/rclone_backup.lock 2>/dev/null)
      [ -n "$p" ] && kill -0 "$p" 2>/dev/null && S_YEDEK="true"
    fi

    printf "{"
    printf "\"last_sysbackup\":\"%s\",\"load\":\"%s\",\"uptime\":\"%s\",\"temp\":\"%s\",\"wan_ip\":\"%s\"," \
      "$(json_esc "$LAST_BKP")" "$LOAD" "$UP" "$TEMP" "$WAN_IP"
    printf "\"mem_used\":%d,\"mem_total\":%d,\"mem_avail\":%d," "$MEM_USED" "$MEM_TOT" "$MEM_AV"
    printf "\"vnstat\":{\"day\":\"%s\",\"month\":\"%s\"}," "$(json_esc "$VN_DAY")" "$(json_esc "$VN_MON")"
    printf "\"buddy_info\":{\"txrate\":\"%s\",\"rssi\":\"%s\",\"clients\":\"%s\"}," "${B_TX:-0}" "${B_RSSI:--}" "${B_ASSOC:-0}"
    PRES=$(cat /tmp/home_presence.json 2>/dev/null); [ -z "$PRES" ] && PRES="null"
    SMRT=$(cat /tmp/hdd_smart.json 2>/dev/null); [ -z "$SMRT" ] && SMRT="null"
    printf "\"smart\":%s," "$SMRT"
    printf "\"presence\":%s," "$PRES"
    printf "\"vpn_domains\":["
    vfirst=1
    ndmc -c "show running-config" 2>/dev/null | sed -n "/^object-group fqdn vpn-domains/,/^!/p" | awk "/include /{print \$2}" | while IFS= read -r dom; do
      [ -z "$dom" ] && continue
      [ "$vfirst" -eq 1 ] && vfirst=0 || printf ","
      printf "\"%s\"" "$(json_esc "$dom")"
    done
    printf "],"
    printf "\"disks\":["
    dfirst=1
    for m in HDD Sync Opkg; do
      line=$(df -h "/tmp/mnt/$m" 2>/dev/null | tail -n 1)
      [ -z "$line" ] && continue
      sz=$(echo "$line" | awk "{print \$2}")
      us=$(echo "$line" | awk "{print \$3}")
      av=$(echo "$line" | awk "{print \$4}")
      pc=$(echo "$line" | awk "{print \$5}" | tr -d "%")
      [ "$dfirst" -eq 1 ] && dfirst=0 || printf ","
      printf "{\"name\":\"%s\",\"size\":\"%s\",\"used\":\"%s\",\"avail\":\"%s\",\"pct\":%s}" "$m" "$sz" "$us" "$av" "${pc:-0}"
    done
    printf "],"
    printf "\"services\":{"
    printf "\"zapret\":%s,\"filebrowser\":%s,\"aria2\":%s,\"netdata\":%s," "$S_ZAPRET" "$S_FB" "$S_ARIA" "$S_NETDATA"
    printf "\"healthmon\":%s,\"cron\":%s,\"ssh\":%s,\"iperf3\":%s," "$S_HM" "$S_CRON" "$S_SSH" "$S_IPERF"
    printf "\"yedek\":%s,\"vnstat\":%s,\"mosquitto\":%s,\"iptv\":%s,\"shellinabox\":%s,\"wg0\":%s,\"tgbot\":%s,\"buddy\":%s" "$S_YEDEK" "$S_VNSTAT" "$S_MQTT" "$S_IPTV" "$S_SIB" "$S_WG" "$S_TGBOT" "$S_BUDDY"
    printf "}}"
    ;;

  clients)
    curl -s "http://127.0.0.1:79/rci/show/ip/hotspot" 2>/dev/null
    ;;

  netcheck)
    D_HTTP=$(curl -4 -I -s -o /dev/null -w "%{http_code}" --max-time 5 https://discord.com 2>/dev/null)
    ZAP_OK="false"
    [ "$D_HTTP" = "200" ] || [ "$D_HTTP" = "301" ] || [ "$D_HTTP" = "302" ] && ZAP_OK="true"
    DOMS="ad.doubleclick.net pagead2.googlesyndication.com google-analytics.com ads.tiktok.com hotjar.com sentry.io taboola.com outbrain.com connect.facebook.net analytics.google.com adservice.google.com static.ads-twitter.com ads.linkedin.com ads.pinterest.com ad.mail.ru mc.yandex.ru pixel.advertising.com static.criteo.net sb.scorecardresearch.com api.mixpanel.com"
    TOT=0; BLK=0
    for dom in $DOMS; do
      TOT=$((TOT + 1))
      ip=$(nslookup "$dom" 2>&1 | awk "/^Address/{a=\$3} END{print a}")
      case "$ip" in 0.0.0.0|::|"") BLK=$((BLK + 1)) ;; esac
    done
    PCT=$((BLK * 100 / TOT))
    AD_OK="false"; [ "$PCT" -ge 70 ] && AD_OK="true"
    printf "{\"ok\":true,\"zapret_ok\":%s,\"discord_http\":\"%s\",\"adblock_ok\":%s,\"ad_pct\":%d,\"ad_blk\":%d,\"ad_tot\":%d}" "$ZAP_OK" "$D_HTTP" "$AD_OK" "$PCT" "$BLK" "$TOT"
    ;;

  logs)
    printf "{\"log\":\""
    case "$SRC" in
      healthmon) tail -n 30 /tmp/healthmon.log 2>/dev/null ;;
      backup)    tail -n 30 /tmp/rclone-backup.log 2>/dev/null ;;
      net)       /opt/bin/hub-netmon.sh ;;
      *)         ndmc -c "show log" 2>/dev/null | tail -n 30 ;;
    esac | tr "\t" " " | tr -d "\000-\010\013-\037" | sed "s/\\\\/\\\\\\\\/g; s/\"/\\\\\"/g" | awk "{printf \"%s\\\\n\", \$0}"
    printf "\"}"
    ;;

  reboot_buddy)
    ndmc -c "mws member aa:bb:cc:dd:ee:03 reboot" >/dev/null 2>&1
    printf "{\"ok\":true}"
    ;;

  sysbackup)
    OUT=$(/opt/bin/keenetic-full-config-backup.sh 2>/dev/null)
    case "$OUT" in
      BACKUP_OK:*) printf "{\"ok\":true,\"info\":\"%s\"}" "${OUT#BACKUP_OK:}" ;;
      *)           printf "{\"ok\":false}" ;;
    esac
    ;;

  speedtest)
    PING_MS=$(ping -c 3 -W 2 1.1.1.1 2>/dev/null | awk -F"/" "/round-trip/{printf \"%.1f\", \$4}")
    [ -z "$PING_MS" ] && PING_MS="-"
    DL_BPS=$(curl -4 -s -o /dev/null -w "%{speed_download}" --max-time 6 "http://fsn1-speed.hetzner.com/100MB.bin" 2>/dev/null)
    DL_MBPS=$(awk -v b="${DL_BPS:-0}" "BEGIN{printf \"%.1f\", (b*8)/1000000}")
    UP_BPS=$(dd if=/dev/zero bs=1048576 count=5 2>/dev/null | curl -4 -s -A "Mozilla/5.0" -o /dev/null -w "%{speed_upload}" --max-time 10 -X POST --data-binary @- "https://speed.cloudflare.com/__up" 2>/dev/null)
    UP_MBPS=$(awk -v b="${UP_BPS:-0}" "BEGIN{printf \"%.1f\", (b*8)/1000000}")
    TS=$(date "+%H:%M:%S")
    printf "{\"ok\":true,\"ping\":\"%s\",\"down\":\"%s\",\"up\":\"%s\",\"time\":\"%s\"}" "$PING_MS" "$DL_MBPS" "$UP_MBPS" "$TS"
    ;;

  iptv_m3u)
    URL=$(cat | tr -d "\r\n")
    [ -z "$URL" ] && [ -f /opt/etc/xupnpd2/m3u_url.txt ] && URL=$(cat /opt/etc/xupnpd2/m3u_url.txt)
    case "$URL" in
      http://*|https://*)
        mkdir -p /tmp/mnt/HDD/IPTV /opt/etc/xupnpd2
        if curl -fsSL -A "VLC/3.0" --max-time 25 -o /tmp/iptv_new.m3u "$URL" && [ -s /tmp/iptv_new.m3u ]; then
          mv /tmp/iptv_new.m3u /tmp/mnt/HDD/IPTV/kanallar.m3u
          printf "%s" "$URL" > /opt/etc/xupnpd2/m3u_url.txt
          CNT=$(grep -c "#EXTINF" /tmp/mnt/HDD/IPTV/kanallar.m3u 2>/dev/null)
          /opt/etc/init.d/S94xupnpd2 restart </dev/null >/dev/null 2>&1
          printf "{\"ok\":true,\"count\":%d}" "${CNT:-0}"
        else
          rm -f /tmp/iptv_new.m3u
          printf "{\"ok\":false,\"error\":\"M3U indirilemedi\"}"
        fi
        ;;
      *) printf "{\"ok\":false,\"error\":\"Gecersiz URL (http/https olmali)\"}" ;;
    esac
    ;;

  vpn_add)
    DOM=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*domain=\([^&]*\).*/\1/p" | tr -cd "a-zA-Z0-9.-" | tr "A-Z" "a-z")
    if [ -n "$DOM" ]; then
      ndmc -c "object-group fqdn vpn-domains include $DOM" >/dev/null 2>&1
      ndmc -c "system configuration save" >/dev/null 2>&1
      printf "{\"ok\":true,\"domain\":\"%s\"}" "$DOM"
    else printf "{\"ok\":false}"; fi
    ;;
  vpn_del)
    DOM=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*domain=\([^&]*\).*/\1/p" | tr -cd "a-zA-Z0-9.-" | tr "A-Z" "a-z")
    if [ -n "$DOM" ]; then
      ndmc -c "object-group fqdn vpn-domains no include $DOM" >/dev/null 2>&1
      ndmc -c "system configuration save" >/dev/null 2>&1
      printf "{\"ok\":true,\"domain\":\"%s\"}" "$DOM"
    else printf "{\"ok\":false}"; fi
    ;;
  aria_add_url)
    /opt/bin/hub-aria-add.sh url
    ;;
  aria_add_torrent)
    /opt/bin/hub-aria-add.sh torrent
    ;;
  weather)
    WFILE="/tmp/hub_weather.json"
    NOW=$(date +%s)
    MT=$(date -r "$WFILE" +%s 2>/dev/null || echo 0)
    if [ ! -s "$WFILE" ] || [ $((NOW - MT)) -gt 900 ] || ! grep -q "current" "$WFILE" 2>/dev/null; then
      RAW=$(curl -4 -s --max-time 6 "https://api.open-meteo.com/v1/forecast?latitude=__WEATHER_LAT__&longitude=__WEATHER_LON__&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=Europe%2FIstanbul&forecast_days=3" 2>/dev/null)
      if printf "%s" "$RAW" | grep -q "temperature_2m"; then printf "%s" "$RAW" > "$WFILE"; fi
    fi
    cat "$WFILE" 2>/dev/null || printf "{}"
    ;;
  ping)
    p1() { ping -c 1 -W 1 "$1" 2>/dev/null | sed -n "s/.*time=\([0-9.]*\).*/\1/p" | head -n 1; }
    p1 __BUDDY_IP__ > /tmp/p_b5 & p1 1.1.1.1 > /tmp/p_cf & p1 8.8.8.8 > /tmp/p_gg & p1 10.66.66.1 > /tmp/p_wg & wait
    B5=$(cat /tmp/p_b5 2>/dev/null); CF=$(cat /tmp/p_cf 2>/dev/null); GG=$(cat /tmp/p_gg 2>/dev/null); WG=$(cat /tmp/p_wg 2>/dev/null)
    rm -f /tmp/p_b5 /tmp/p_cf /tmp/p_gg /tmp/p_wg
    printf "{\"buddy\":\"%s\",\"cf\":\"%s\",\"google\":\"%s\",\"vpn\":\"%s\"}" "${B5:--}" "${CF:--}" "${GG:--}" "${WG:--}"
    ;;
  wol)
    if echo "$MAC" | grep -qE "^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$"; then
      /opt/bin/etherwake -i br0 "$MAC" 2>/dev/null
      printf "{\"ok\":true,\"mac\":\"%s\"}" "$MAC"
    else
      printf "{\"ok\":false,\"error\":\"Gecersiz MAC adresi\"}"
    fi
    ;;

  start|stop|restart)
    case "$SVC" in
      zapret)
        if [ "$ACTION" = "restart" ]; then
          /opt/zapret/init.d/sysv/zapret stop </dev/null >/dev/null 2>&1
          /opt/zapret/init.d/sysv/zapret start </dev/null >/dev/null 2>&1
        else
          /opt/zapret/init.d/sysv/zapret "$ACTION" </dev/null >/dev/null 2>&1
        fi
        ;;
      filebrowser) /opt/etc/init.d/S99filebrowser "$ACTION" </dev/null >/dev/null 2>&1 ;;
      aria2)       /opt/etc/init.d/S81aria2 "$ACTION" </dev/null >/dev/null 2>&1 ;;
      vnstat)      /opt/etc/init.d/S32vnstat2 "$ACTION" </dev/null >/dev/null 2>&1 ;;
      tgbot) /opt/etc/init.d/S95tgbot "$ACT" </dev/null >/dev/null 2>&1 ;;
      mosquitto)   /opt/etc/init.d/S80mosquitto "$ACTION" </dev/null >/dev/null 2>&1 ;;
      shellinabox) /opt/etc/init.d/S88shellinaboxd "$ACTION" </dev/null >/dev/null 2>&1 ;;
      iptv)        /opt/etc/init.d/S94xupnpd2 "$ACTION" </dev/null >/dev/null 2>&1 ;;
      iperf3)
        if [ "$ACTION" = "start" ] || [ "$ACTION" = "restart" ]; then
          pkill iperf3 2>/dev/null || true
          /opt/bin/iperf3 -s -D </dev/null >/dev/null 2>&1
        else
          pkill iperf3 2>/dev/null || true
        fi
        ;;
      netdata)
        if [ "$ACTION" = "start" ] || [ "$ACTION" = "restart" ]; then
          chmod +x /opt/etc/init.d/S60netdata
          /opt/etc/init.d/S60netdata "$ACTION" </dev/null >/dev/null 2>&1
        else
          /opt/etc/init.d/S60netdata stop </dev/null >/dev/null 2>&1
          chmod -x /opt/etc/init.d/S60netdata
        fi
        ;;
      healthmon) /opt/etc/init.d/S99zkm_healthmon "$ACTION" </dev/null >/dev/null 2>&1 ;;
      cron)      /opt/etc/init.d/S10cron "$ACTION" </dev/null >/dev/null 2>&1 ;;
      *)         printf "{\"ok\":false,\"error\":\"invalid service\"}"; exit 0 ;;
    esac
    printf "{\"ok\":true}"
    ;;

  *) printf "{\"ok\":false}" ;;
esac
