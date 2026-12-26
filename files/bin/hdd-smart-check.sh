#!/opt/bin/sh
export PATH="/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin"
TG_CONF="/opt/etc/telegram.conf"
SMART_FLAG="-d sat,12"
FORCE_REPORT="$1"

HDD_PCT=$(df /tmp/mnt/HDD 2>/dev/null | awk 'NR==2{gsub(/%/,"",$5); print $5}')
HDD_INFO=$(df -h /tmp/mnt/HDD 2>/dev/null | awk 'NR==2{print $3"/"$2" ("$5")"}')
OPKG_PCT=$(df /opt 2>/dev/null | awk 'NR==2{gsub(/%/,"",$5); print $5}')
IO_ERR=$(dmesg 2>/dev/null | grep -ciE "I/O error.*sda|ext4.*error.*sda|Buffer I/O error"); IO_ERR=${IO_ERR:-0}

ALERT=0
SMART_TXT="USB kutusu SMART desteklemiyor (Çekirdek I/O izleme aktif)"
if [ -n "$SMART_FLAG" ] || smartctl -H /dev/sda 2>/dev/null | grep -qiE "PASSED|OK|FAILED"; then
  HLTH=$(smartctl -H $SMART_FLAG /dev/sda 2>/dev/null | grep -iE "overall-health|SMART Health" | head -n 1)
  TEMP=$(smartctl -A $SMART_FLAG /dev/sda 2>/dev/null | awk '/Temperature_Celsius|Airflow_Temperature/{print $10; exit}')
  BAD=$(smartctl -A $SMART_FLAG /dev/sda 2>/dev/null | awk '/Reallocated_Sector|Current_Pending|Offline_Uncorrectable/{s+=$10} END{print s+0}')
  SMART_TXT="${HLTH:-OK} | Sıcaklık: ${TEMP:-?}°C | Bad Sector: ${BAD:-0}"
  printf '%s' "$HLTH" | grep -qi "FAIL" && ALERT=1
  [ "${BAD:-0}" -gt 0 ] && ALERT=1
  [ "${TEMP:-0}" -ge 55 ] && ALERT=1
fi

[ "${IO_ERR:-0}" -gt 0 ] && ALERT=1
[ "${HDD_PCT:-0}" -ge 90 ] && ALERT=1
[ "${OPKG_PCT:-0}" -ge 85 ] && ALERT=1

if [ "$ALERT" -eq 1 ] || [ "$FORCE_REPORT" = "--report" ]; then
  if [ -f "$TG_CONF" ]; then
    . "$TG_CONF"
    [ "$ALERT" -eq 1 ] && ICON="⚠️ DİSK UYARISI" || ICON="💽 Haftalık Disk Sağlık Raporu"
    MSG="${ICON}
HDD: ${HDD_INFO:-?} | OPKG: %${OPKG_PCT:-?}
SMART: ${SMART_TXT}
Çekirdek I/O Hatası: ${IO_ERR:-0}"
    [ -n "$TG_BOT_TOKEN" ] && [ -n "$TG_CHAT_ID" ] &&       curl -s -X POST "https://api.telegram.org/bot${TG_BOT_TOKEN}/sendMessage"         -d "chat_id=${TG_CHAT_ID}"         --data-urlencode "text=${MSG}" >/dev/null 2>&1
  fi
fi
printf '{"ok":%s,"bad":%s,"io":%s,"checked":"%s"}\n' "$([ "$ALERT" -eq 0 ] && echo true || echo false)" "${BAD:-0}" "${IO_ERR:-0}" "$(date '+%d.%m %H:%M')" > /tmp/hdd_smart.json
echo "HDD_CHECK_OK: alert=${ALERT} hdd=${HDD_INFO} io_err=${IO_ERR} smart=${SMART_TXT}"
