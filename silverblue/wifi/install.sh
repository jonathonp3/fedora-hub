#!/bin/bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SSID="${SSID:-}"

if [ -z "$SSID" ]; then
  echo "SSID is required, for example: SSID=Lightblue sudo ./install.sh" >&2
  exit 1
fi

sudo install -Dm644 "$HERE/iwlwifi-resume.conf" /etc/modprobe.d/iwlwifi-resume.conf
sudo install -Dm755 "$HERE/iwlwifi-sleep.sh" /etc/iwlwifi-sleep.sh
sudo install -Dm644 "$HERE/iwlwifi-reload.service" /etc/systemd/system/iwlwifi-reload.service

sudo systemctl daemon-reload
sudo systemctl enable iwlwifi-reload.service

sudo nmcli connection modify "$SSID" 802-11-wireless.powersave 2

IFACE="$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2 == "wifi" { print $1; exit }')"
if [ -n "$IFACE" ]; then
  sudo iw dev "$IFACE" set power_save off 2>/dev/null || true
fi

echo "Installed iwlwifi resume workaround for $SSID."
echo "Reboot once, then suspend/resume and check /var/log/iwlwifi-resume.log."
