#!/opt/bin/sh
export PATH="/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin"
TMP="/tmp/hotspot_raw.json"
OUT="/tmp/home_presence.json"
KNOWN="/opt/etc/known_macs.txt"
STATE_DIR="/tmp/presence_state"
TG_CONF="/opt/etc/telegram.conf"
MQTT_HOST="192.168.1.1"
mkdir -p "$STATE_DIR"

curl -s --max-time 4 http://127.0.0.1:79/rci/show/ip/hotspot > "$TMP" 2>/dev/null
[ -s "$TMP" ] || exit 0

# Parse active MACs, names, IPs cleanly via awk
ACTIVE_LIST="/tmp/active_hosts.txt"
awk '
/"mac":/ { gsub(/[",]/,"",$2); mac=tolower($2); ip=""; name=""; host=""; act=0 }
/"ip":/ { gsub(/[",]/,"",$2); ip=$2 }
/"hostname":/ { sub(/.*"hostname":[[:space:]]*"/,""); sub(/".*/,""); host=$0 }
/"name":/ { if(name==""){ sub(/.*"name":[[:space:]]*"/,""); sub(/".*/,""); if($0!="Home" && $0!="Guest") name=$0 } }
/"active":/ { if($2 ~ /true/){ lbl=(name!=""?name:(host!=""?host:mac)); print mac "|" ip "|" lbl } }
' "$TMP" > "$ACTIVE_LIST"

is_on() { grep -qi "^$1|" "$ACTIVE_LIST" && echo 1 || echo 0; }

USER1=$(is_on "aa:bb:cc:dd:ee:01")
USER2=$(is_on "aa:bb:cc:dd:ee:02")
KLIMA=$(is_on "aa:bb:cc:dd:ee:04")
LAMBA=$(is_on "aa:bb:cc:dd:ee:05")
TV=$(is_on "aa:bb:cc:dd:ee:06")
BOX=$(is_on "aa:bb:cc:dd:ee:07")
CAM=$(is_on "aa:bb:cc:dd:ee:08")
ACT_CNT=$(wc -l < "$ACTIVE_LIST" | tr -d ' ')

# 3-minute grace period before marking home empty
if [ "$USER1" = "1" ] || [ "$USER2" = "1" ]; then
  echo 0 > "$STATE_DIR/away_cnt"
  HOME_ST="evde"
else
  AC=$(cat "$STATE_DIR/away_cnt" 2>/dev/null)
  AC=$(( ${AC:-0} + 1 ))
  echo "$AC" > "$STATE_DIR/away_cnt"
  if [ "$AC" -ge 3 ]; then HOME_ST="bos"; else HOME_ST=$(cat "$STATE_DIR/home_st" 2>/dev/null || echo "evde"); fi
fi
echo "$HOME_ST" > "$STATE_DIR/home_st"

# Publish to Mosquitto MQTT (retained)
if command -v mosquitto_pub >/dev/null 2>&1; then
  [ "$USER1" = "1" ] && S_V="home" || S_V="away"
  [ "$USER2" = "1" ] && M_V="home" || M_V="away"
  mosquitto_pub -h "$MQTT_HOST" -t "keenetic/presence/kullanici1" -m "$S_V" -r 2>/dev/null
  mosquitto_pub -h "$MQTT_HOST" -t "keenetic/presence/kullanici2" -m "$M_V" -r 2>/dev/null
  mosquitto_pub -h "$MQTT_HOST" -t "keenetic/presence/home" -m "$HOME_ST" -r 2>/dev/null
  mosquitto_pub -h "$MQTT_HOST" -t "keenetic/presence/active_count" -m "$ACT_CNT" -r 2>/dev/null
fi

# Write compact JSON for Hub
ACT_JSON="["
afirst=1
while IFS="|" read -r mac ip lbl; do
  [ -z "$mac" ] && continue
  case "$mac" in
    aa:bb:cc:dd:ee:01) lbl="Kullanici1" ;;
    aa:bb:cc:dd:ee:02) lbl="Kullanici2" ;;
    __WOL_MAC__) lbl="PC" ;;
    aa:bb:cc:dd:ee:03) lbl="Buddy 5" ;;
    aa:bb:cc:dd:ee:04) lbl="Klima" ;;
    aa:bb:cc:dd:ee:05) lbl="Xiaomi Lamba" ;;
    aa:bb:cc:dd:ee:06) lbl="LG TV" ;;
    aa:bb:cc:dd:ee:07) lbl="Android Box" ;;
    aa:bb:cc:dd:ee:08) lbl="Kamera" ;;
  esac
  elbl=$(printf "%s" "$lbl" | sed "s/\"//g")
  [ "$afirst" -eq 1 ] && afirst=0 || ACT_JSON="${ACT_JSON},"
  ACT_JSON="${ACT_JSON}\"${elbl}\""
done < "$ACTIVE_LIST"
ACT_JSON="${ACT_JSON}]"
printf '{"home":"%s","kullanici1":%s,"kullanici2":%s,"klima":%s,"lamba":%s,"tv":%s,"box":%s,"cam":%s,"active":%s,"active_list":%s,"updated":"%s"}\n' \
  "$HOME_ST" \
  "$([ "$USER1" = "1" ] && echo true || echo false)" \
  "$([ "$USER2" = "1" ] && echo true || echo false)" \
  "$([ "$KLIMA" = "1" ] && echo true || echo false)" \
  "$([ "$LAMBA" = "1" ] && echo true || echo false)" \
  "$([ "$TV" = "1" ] && echo true || echo false)" \
  "$([ "$BOX" = "1" ] && echo true || echo false)" \
  "$([ "$CAM" = "1" ] && echo true || echo false)" \
  "${ACT_CNT:-0}" "$ACT_JSON" "$(date '+%H:%M')" > "$OUT"

# Check for brand-new unknown MAC addresses
if [ -f "$KNOWN" ]; then
  while IFS='|' read -r mac ip lbl; do
    [ -z "$mac" ] && continue
    if ! grep -qi "^${mac}$" "$KNOWN"; then
      echo "$mac" >> "$KNOWN"
      if [ -f "$TG_CONF" ]; then
        . "$TG_CONF"
        [ -n "$TG_BOT_TOKEN" ] && [ -n "$TG_CHAT_ID" ] && \
          curl -s -X POST "https://api.telegram.org/bot${TG_BOT_TOKEN}/sendMessage" \
            -d "chat_id=${TG_CHAT_ID}" \
            --data-urlencode "text=🔔 Ağa Yeni Cihaz Bağlandı: ${lbl} (IP: ${ip} | MAC: ${mac})" >/dev/null 2>&1
      fi
    fi
  done < "$ACTIVE_LIST"
fi

# Edge-triggered automation events
EVENTS=""
chk_ev() {
  local key="$1" cur="$2" ev_on="$3" ev_off="$4"
  local pf="$STATE_DIR/prev_${key}"
  local prev=$(cat "$pf" 2>/dev/null)
  echo "$cur" > "$pf"
  [ -z "$prev" ] && return
  [ "$prev" = "$cur" ] && return
  if [ "$cur" = "1" ] || [ "$cur" = "evde" ]; then
    [ -n "$ev_on" ] && EVENTS="$EVENTS $ev_on"
  else
    [ -n "$ev_off" ] && EVENTS="$EVENTS $ev_off"
  fi
}
chk_ev "home" "$HOME_ST" "home_occupied" "home_empty"
chk_ev "kullanici1" "$USER1" "kullanici1_home" "kullanici1_away"
chk_ev "kullanici2" "$USER2" "kullanici2_home" "kullanici2_away"
chk_ev "klima" "$KLIMA" "klima_on" "klima_off"
chk_ev "tv" "$TV" "tv_on" "tv_off"
/opt/bin/mqtt-rules-eval.sh $EVENTS >/dev/null 2>&1
