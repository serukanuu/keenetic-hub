#!/opt/bin/sh
# Keenetic Hub — Temiz Kaldırma Betiği
export PATH="/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin"

echo "Keenetic Hub kaldırılıyor..."
rm -rf /opt/www/hub
rm -f /opt/etc/lighttpd/conf.d/90-keenetic-hub.conf
rm -f /opt/bin/hub-netmon.sh /opt/bin/home-presence.sh /opt/bin/mqtt-rules-eval.sh /opt/bin/hdd-smart-check.sh

if [ -f /opt/var/spool/cron/crontabs/root ]; then
  sed '/# BEGIN KEENETIC_HUB_JOBS/,/# END KEENETIC_HUB_JOBS/d' /opt/var/spool/cron/crontabs/root > /tmp/kh_rm_cron
  crontab /tmp/kh_rm_cron 2>/dev/null || mv /tmp/kh_rm_cron /opt/var/spool/cron/crontabs/root
  rm -f /tmp/kh_rm_cron
  [ -x /opt/etc/init.d/S10cron ] && /opt/etc/init.d/S10cron restart </dev/null >/dev/null 2>&1
fi

[ -x /opt/etc/init.d/S80lighttpd ] && /opt/etc/init.d/S80lighttpd restart </dev/null >/dev/null 2>&1
echo "[OK] Keenetic Hub başarıyla kaldırıldı."
