#!/opt/bin/sh
export PATH="/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin"
RULES="/opt/etc/mqtt_rules.conf"
LOG="/tmp/mqtt_auto.log"
MQTT_HOST="192.168.1.1"

json_esc() {
  printf '%s' "$1" | tr '\t' ' ' | tr -d '\000-\010\013-\037' | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\r\n'
}

ACTION=$(printf '%s' "$QUERY_STRING" | sed -n 's/.*action=\([^&]*\).*/\1/p')
ID=$(printf '%s' "$QUERY_STRING" | sed -n 's/.*id=\([^&]*\).*/\1/p' | tr -cd 'a-zA-Z0-9_-')
[ -z "$ACTION" ] && ACTION="state"

printf "Content-Type: application/json; charset=utf-8\r\n\r\n"

case "$ACTION" in
  state)
    PRES=$(cat /tmp/home_presence.json 2>/dev/null); [ -z "$PRES" ] && PRES="{}"
    MQ_ON=$(ps w | grep "mosquitto" | grep -v grep >/dev/null 2>&1 && echo true || echo false)
    printf '{"mosquitto":%s,"presence":%s,"rules":[' "$MQ_ON" "$PRES"
    first=1
    if [ -f "$RULES" ]; then
      while IFS='|' read -r id en name trig targ act aarg; do
        case "$id" in ""|\#*) continue ;; esac
        [ "$first" -eq 1 ] && first=0 || printf ','
        printf '{"id":"%s","enabled":%s,"name":"%s","trigger":"%s","trig_arg":"%s","action":"%s","act_arg":"%s"}' \
          "$(json_esc "$id")" \
          "$([ "$en" = "1" ] && echo true || echo false)" \
          "$(json_esc "$name")" \
          "$(json_esc "$trig")" \
          "$(json_esc "$targ")" \
          "$(json_esc "$act")" \
          "$(json_esc "$aarg")"
      done < "$RULES"
    fi
    printf '],"topics":['
    tfirst=1
    mosquitto_sub -h "$MQTT_HOST" -t '#' -W 1 -v 2>/dev/null | head -n 40 | while IFS= read -r line; do
      [ -z "$line" ] && continue
      top="${line%% *}"
      val="${line#* }"
      [ "$tfirst" -eq 1 ] && tfirst=0 || printf ','
      printf '{"topic":"%s","val":"%s"}' "$(json_esc "$top")" "$(json_esc "$val")"
    done
    LTXT=$(tail -n 20 "$LOG" 2>/dev/null | awk '{printf "%s\\n", $0}' | sed 's/\\/\\\\/g; s/"/\\"/g' | sed 's/\\\\n/\\n/g')
    printf '],"log":"%s"}' "$LTXT"
    ;;

  add)
    # POST body: name|trigger|trig_arg|action|act_arg
    BODY=$(cat | tr -d '\r\n')
    IFS='|' read -r name trig targ act aarg << EOF2
$BODY
EOF2
    if [ -z "$name" ] || [ -z "$trig" ] || [ -z "$act" ]; then
      printf '{"ok":false,"error":"Eksik alan"}'
      exit 0
    fi
    NID="r$(date +%s)"
    printf '%s|1|%s|%s|%s|%s|%s\n' "$NID" "$name" "$trig" "$targ" "$act" "$aarg" >> "$RULES"
    printf '{"ok":true,"id":"%s"}' "$NID"
    ;;

  toggle)
    if [ -n "$ID" ] && [ -f "$RULES" ]; then
      awk -F'|' -v OFS='|' -v tid="$ID" '$1==tid{$2=($2=="1"?"0":"1")} {print}' "$RULES" > /tmp/mr.tmp && mv /tmp/mr.tmp "$RULES"
      printf '{"ok":true}'
    else
      printf '{"ok":false}'
    fi
    ;;

  delete)
    if [ -n "$ID" ] && [ -f "$RULES" ]; then
      grep -v "^${ID}|" "$RULES" > /tmp/mr.tmp && mv /tmp/mr.tmp "$RULES"
      printf '{"ok":true}'
    else
      printf '{"ok":false}'
    fi
    ;;

  test)
    if [ -n "$ID" ] && /opt/bin/mqtt-rules-eval.sh --test "$ID"; then
      printf '{"ok":true}'
    else
      printf '{"ok":false,"error":"Kural bulunamadı"}'
    fi
    ;;

  pub)
    # POST body: topic|retain(0/1)|message
    BODY=$(cat | tr -d '\r\n')
    IFS='|' read -r top ret msg << EOF2
$BODY
EOF2
    if [ -z "$top" ]; then
      printf '{"ok":false,"error":"Konu (topic) boş"}'
      exit 0
    fi
    if [ "$ret" = "1" ]; then
      mosquitto_pub -h "$MQTT_HOST" -t "$top" -m "$msg" -r 2>/dev/null
    else
      mosquitto_pub -h "$MQTT_HOST" -t "$top" -m "$msg" 2>/dev/null
    fi
    printf '{"ok":true}'
    ;;

  *)
    printf '{"ok":false,"error":"Bilinmeyen islem"}'
    ;;
esac
