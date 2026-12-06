# Intel BE200 WiFi resume fix

Workaround for Intel Wi-Fi 7 BE200 adapters that fail to reconnect after
`s2idle` suspend/resume.

Verified on:

```text
Lenovo Yoga Pro 7 14IAH10 (83KF)
Intel Wi-Fi 7 BE200 (8086:272b)
Fedora Silverblue 45
Kernel 7.3.3
iwlwifi firmware 107.1b444747.0
```

## Symptom

After resume, NetworkManager reports:

```text
wpa_supplicant couldn't grab this interface
```

The kernel reports:

```text
iwlwifi: ADVANCED_SYSASSERT
iwlwifi: timeout waiting for FW reset ACK
```

NetworkManager and DHCP are not the cause. The firmware is already dead when
NetworkManager tries to reconnect.

## Background: why this was hard

This failed intermittently for roughly a year after the laptop was purchased.
Every visible layer pointed at the wrong place:

- NetworkManager looked responsible because it reported the reconnect failure.
- `wpa_supplicant` looked responsible because it could not grab the interface.
- DHCP never ran, so it looked like a lease or driver reconnect issue.

The useful evidence only appeared after a resume, where the kernel reported:

```text
iwlwifi: ADVANCED_SYSASSERT
iwlwifi: timeout waiting for FW reset ACK
```

Two things made the workaround easy to miss:

1. A conventional `/etc/systemd/system-sleep` hook is silently ignored on this
   Fedora image. `systemd-sleep` scans `/usr/lib/systemd/system-sleep`, but
   Silverblue keeps `/usr` immutable.
2. The BE200 firmware lives in `linux-firmware`, not the Lenovo BIOS capsule.
   `fwupd` exposes a working BIOS update path, but there was no newer BIOS to
   install.

The working fix therefore uses a normal `sleep.target` service in `/etc` to
unload and reload `iwlwifi`, and disables the BE200 11be/power-save path. It is
a workaround, not a firmware fix. Retest after future kernel, `linux-firmware`,
or BIOS updates so the workaround can eventually be removed.

## Why the usual sleep hook does not work

Fedora's `systemd-sleep` scans `/usr/lib/systemd/system-sleep`. On Silverblue,
`/usr` is immutable, and a script in `/etc/systemd/system-sleep` is ignored.

This fix uses a normal `sleep.target` service in `/etc`, which works on the
Atomic desktop.

## Files

```text
iwlwifi-resume.conf      module option: disable_11be=1 power_save=0
iwlwifi-sleep.sh         pre/post driver reload
iwlwifi-reload.service   systemd sleep.target service
install.sh               installs all of the above
```

Installed locations:

```text
/etc/modprobe.d/iwlwifi-resume.conf
/etc/iwlwifi-sleep.sh
/etc/systemd/system/iwlwifi-reload.service
```

## Install

Identify the WiFi connection name:

```bash
nmcli -t -f NAME,TYPE connection show | grep wireless
```

Install:

```bash
cd silverblue/wifi
SSID="Lightblue" sudo ./install.sh
```

Replace `Lightblue` with your connection name.

Reboot once to apply `disable_11be=1`, then suspend/resume and verify:

```bash
sudo cat /var/log/iwlwifi-resume.log
nmcli device status
journalctl -b -k | grep -i iwlwifi
```

Expected log:

```text
... action=pre
... action=post
```

## Service behavior

Before sleep:

```text
nmcli networking off
modprobe -r iwlmld
modprobe -r iwlwifi
```

After resume:

```text
modprobe iwlwifi
modprobe iwlmld
nmcli networking on
systemctl restart NetworkManager
```

The service is enabled at boot:

```text
iwlwifi-reload.service: enabled
```

## Rollback

```bash
sudo systemctl disable --now iwlwifi-reload.service
sudo rm -f /etc/systemd/system/iwlwifi-reload.service
sudo rm -f /etc/iwlwifi-sleep.sh
sudo rm -f /etc/modprobe.d/iwlwifi-resume.conf
sudo systemctl daemon-reload
SSID="Lightblue" sudo nmcli connection modify "$SSID" 802-11-wireless.powersave 0
```

Then reboot.

## Trade-offs

- WiFi 7 / 802.11be is disabled; the adapter falls back to WiFi 6/6E.
- WiFi power saving is disabled, which can increase battery use.
- Reconnection takes a few seconds after resume.

Remove the workaround if a later `linux-firmware`, kernel, or BIOS update fixes
the BE200 resume crash.
