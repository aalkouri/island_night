#!/usr/bin/env bash
# Turns on the sign-in emails. Run as root on games-server: it asks for the Resend API key (nothing shows while you paste it),
# keeps it in a root-only file, and restarts the game. Running it again replaces the key.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run this as root."; exit 1; }
read -rsp "Paste the Resend API key, then press Enter: " K </dev/tty; echo
case "$K" in re_*) ;; *) echo "That does not look like a Resend key (they start with re_). Nothing was changed."; exit 1;; esac
(umask 077; printf 'RESEND_API_KEY=%s\n' "$K" > /etc/island-night.env)
chmod 600 /etc/island-night.env
unset K
mkdir -p /etc/systemd/system/game.service.d
# read after override.conf, so it wins over the MAIL_MODE=log there
cat > /etc/systemd/system/game.service.d/zz-mail.conf <<'E'
[Service]
EnvironmentFile=/etc/island-night.env
Environment=MAIL_MODE=send
Environment="MAIL_FROM=Island Night <no-reply@alkouri.com>"
E
systemctl daemon-reload
systemctl restart game
sleep 2
systemctl is-active --quiet game && echo "Done. Sign-in emails are on." || { echo "The game did not start:"; journalctl -u game -n 20 --no-pager; exit 1; }
