#!/opt/bin/sh
export PATH="/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin"
RULES="/opt/etc/mqtt_rules.conf"
LOG="/tmp/mqtt_auto.log"
TG_CONF="/opt/etc/telegram.conf"
MQTT_HOST="192.168.1.1"

run_action() {
  local act="$1" arg="$2" rname="$3"
  local dt=$(date "+%d.%m %H:%M")
  case "$act" in
    telegram)
      if [ -f "$TG_CONF" ]; then
        . "$TG_CONF"
        [ -n "$TG_BOT_TOKEN" ] && [ -n "$TG_CHAT_ID" ] && \
          curl -s -X POST "https://api.telegram.org/bot${TG_BOT_TOKEN}/sendMessage" \
            -d "chat_id=${TG_CHAT_ID}" \
            --data-urlencode "text=${arg:-Otomasyon tetiklendi: $rname}" >/dev/null 2>&1
      fi
      ;;
    wol)
      MAC="${arg:-__WOL_MAC__}"
      etherwake -i br0 "$MAC" >/dev/null 2>&1
      ;;
    mqtt_pub)
      TOP="${arg%%=*}"
      MSG="${arg#*=}"
      [ -n "$TOP" ] && mosquitto_pub -h "$MQTT_HOST" -t "$TOP" -m "$MSG" -r 2>/dev/null
      ;;
    webhook)
      [ -n "$arg" ] && curl -fsSL --max-time 6 "$arg" >/dev/null 2>&1
      ;;
    aria_pause)
      curl -s --max-time 4 -X POST -H "Content-Type: application/json" \
        -d '{"jsonrpc":"2.0","id":"auto","method":"aria2.pauseAll","params":["token:ARIA2_SECRET"]}' \
        http://127.0.0.1:6800/jsonrpc >/dev/null 2>&1
      ;;
    aria_resume)
      curl -s --max-time 4 -X POST -H "Content-Type: application/json" \
        -d '{"jsonrpc":"2.0","id":"auto","method":"aria2.unpauseAll","params":["token:ARIA2_SECRET"]}' \
        http://127.0.0.1:6800/jsonrpc >/dev/null 2>&1
      ;;
  esac
  echo "[$dt] TETİKLENDİ: $rname ($act)" >> "$LOG"
  tail -n 60 "$LOG" > /tmp/mqtt_auto.tmp && mv /tmp/mqtt_auto.tmp "$LOG"
}

# Manual single-rule test mode: mqtt-rules-eval.sh --test <rule_id>
if [ "$1" = "--test" ] && [ -n "$2" ]; then
  LINE=$(grep "^$2|" "$RULES" 2>/dev/null | head -n 1)
  [ -z "$LINE" ] && exit 1
  IFS='|' read -r id en name trig targ act aarg << EOF2
$LINE
EOF2
  run_action "$act" "$aarg" "[TEST] $name"
  exit 0
fi

# Event-driven evaluation: receives space-separated events like "kullanici1_home home_occupied"
EVENTS="$*"
NOW_HM=$(date "+%H:%M")
[ -f "$RULES" ] || exit 0

while IFS='|' read -r id en name trig targ act aarg; do
  case "$id" in ""|\#*) continue ;; esac
  [ "$en" = "1" ] || continue
  MATCH=0
  if [ "$trig" = "time_eq" ]; then
    [ "$targ" = "$NOW_HM" ] && MATCH=1
  else
    for ev in $EVENTS; do
      [ "$ev" = "$trig" ] && MATCH=1
    done
  fi
  if [ "$MATCH" = "1" ]; then
    run_action "$act" "$aarg" "$name"
  fi
done < "$RULES"
