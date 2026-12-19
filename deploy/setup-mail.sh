#!/usr/bin/env bash
# Turns on the sign-in emails. Run as root on the VPS (104.237.11.225): it asks for the Resend API key (nothing shows while you paste it),
# checks it with Resend, keeps it in a root-only file, and restarts the game. Running it again replaces the key.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run this as root."; exit 1; }
while :; do
  read -rsp "Paste the Resend API key, then press Enter (Ctrl+C stops): " RAW </dev/tty; echo
  N=${#RAW}
  K=$(printf '%s' "$RAW" | grep -oE 're_[A-Za-z0-9_]{10,}' | head -n 1 || true) # leaves out what a paste may add around it
  unset RAW
  if [ -z "$K" ]; then
    [ "$N" = 0 ] && echo "Nothing arrived. Click in this window, then paste." || echo "There is no key in what arrived ($N characters). Copy it again with Resend's copy button."
    continue
  fi
  # a send-only key is not allowed to read the domains; a key that does not exist gets another answer
  A=$(printf 'header = "Authorization: Bearer %s"\n' "$K" | curl -s --max-time 15 -K - https://api.resend.com/domains || true)
  case "$A" in
    *restricted_api_key*|*'"data"'*) echo "Resend knows this key."; break;;
    "") echo "Resend did not answer. Try again in a moment.";;
    *) echo "Resend does not know this key (${#K} characters). Copy it again with Resend's copy button.";;
  esac
done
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
