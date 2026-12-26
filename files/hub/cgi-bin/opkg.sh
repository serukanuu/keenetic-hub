#!/bin/sh
export PATH="/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin"

json_esc() {
  printf "%s" "$1" | tr "\t" " " | tr -d "\000-\010\013-\037" | sed "s/\\\\/\\\\\\\\/g; s/\"/\\\\\"/g" | tr -d "\r\n"
}

ACTION=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*action=\([^&]*\).*/\1/p")
Q=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*q=\([^&]*\).*/\1/p" | sed "s/%20/ /g; s/+/ /g" | tr -cd "a-zA-Z0-9._+-")
PKG=$(printf "%s" "$QUERY_STRING" | sed -n "s/.*pkg=\([^&]*\).*/\1/p" | tr -cd "a-zA-Z0-9._+-")
[ -z "$ACTION" ] && ACTION="installed"

printf "Content-Type: application/json; charset=utf-8\r\n\r\n"

case "$ACTION" in
  installed)
    printf "{\"items\":["
    first=1
    opkg list-installed 2>/dev/null | while IFS= read -r line; do
      [ -z "$line" ] && continue
      name=$(printf "%s" "$line" | awk -F" - " "{print \$1}")
      ver=$(printf "%s" "$line" | awk -F" - " "{print \$2}")
      [ "$first" -eq 1 ] && first=0 || printf ","
      printf "{\"name\":\"%s\",\"ver\":\"%s\"}" "$(json_esc "$name")" "$(json_esc "$ver")"
    done
    printf "]}"
    ;;

  search)
    printf "{\"items\":["
    if [ -n "$Q" ]; then
      first=1
      opkg list 2>/dev/null | grep -i "$Q" | head -n 60 | while IFS= read -r line; do
        name=$(printf "%s" "$line" | awk -F" - " "{print \$1}")
        ver=$(printf "%s" "$line" | awk -F" - " "{print \$2}")
        desc=$(printf "%s" "$line" | awk -F" - " "{print \$3}")
        [ -z "$name" ] && continue
        [ "$first" -eq 1 ] && first=0 || printf ","
        printf "{\"name\":\"%s\",\"ver\":\"%s\",\"desc\":\"%s\"}" \
          "$(json_esc "$name")" "$(json_esc "$ver")" "$(json_esc "$desc")"
      done
    fi
    printf "]}"
    ;;

  update)
    OUT=$(opkg update 2>&1 | tail -n 30 | tr "\t" " " | tr -d "\000-\010\013-\037" | sed "s/\\\\/\\\\\\\\/g; s/\"/\\\\\"/g" | awk "{printf \"%s\\\\n\", \$0}")
    printf "{\"ok\":true,\"out\":\"%s\"}" "$OUT"
    ;;

  install|remove)
    if [ -z "$PKG" ]; then
      printf "{\"ok\":false,\"out\":\"Gecersiz paket adi\"}"
      exit 0
    fi
    OUT=$(opkg "$ACTION" "$PKG" 2>&1 | tail -n 40 | tr "\t" " " | tr -d "\000-\010\013-\037" | sed "s/\\\\/\\\\\\\\/g; s/\"/\\\\\"/g" | awk "{printf \"%s\\\\n\", \$0}")
    printf "{\"ok\":true,\"out\":\"%s\"}" "$OUT"
    ;;

  *) printf "{\"ok\":false}" ;;
esac
