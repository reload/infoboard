# Raspberry Pi 5 – Kiosk Display

Denne RPi 5 har ét job: vise infoboard-URL'en i en fuldskærms kiosk-browser.

Se `~/CHANGELOG.txt` for historik over ændringer.

## Hardware

- **Pi:** Raspberry Pi 5, 2 GB RAM, 29 GB SD-kort
- **Skærm:** Samsung 43" The Sero Smart 4K TV (HDMI-A-1), monteret i højformat
- **Opløsning:** 1920x1080@60Hz, transform 270 (portrait)
- **Strøm:** Ekstern wifi-stikkontakt tænder Pi'en om morgenen

## Display-stack

- **labwc** (Wayland compositor) via **lightdm** med autologin (bruger `reload`)
- **kanshi** (`~/.config/kanshi/config`) håndterer HDMI-profiler (1080p portrait)
- **wlr-randr** i startup-scriptet sætter rotation eksplicit som fallback

Desktop-komponenter (pcmanfm, wf-panel-pi, lxpanel m.fl.) er fjernet for at
spare RAM via tre mekanismer:
- `/etc/xdg/labwc/autostart` — tilpasset til kun at starte kanshi + xdg-autostart
- `~/.config/lxsession/LXDE-pi/autostart` — tom fil, overskriver LXDE-defaults
- `~/.config/autostart/*.desktop` — `Hidden=true` overrides for polkit, xcompmgr m.fl.

## Kiosk-browser

Chromium kører i kiosk-tilstand med URL'en:
`https://infoboard.reload.dk/index.php?0#mainboard`

Autostart: `~/.config/autostart/kiosk.desktop`
Script: `~/start_chromium.sh`

Scriptet:
1. Venter 15 sek. på at display-stacken er klar
2. Trimmer logfilen til max 500 linjer
3. Kører Chromium i en restart-loop. Før hver start forsøges `wlr-randr`
   op til 5 gange (5 sek. interval), så portrait-tilstanden genskabes.
4. Genstarter Chromium efter 5 sek. uanset exit-status. Chromium afslutter
   også med status 0, når HDMI-output forsvinder (TV slukket, input-skift,
   hotplug), så loopet stopper kun når systemet lukker ned
   (`systemctl is-system-running` = `stopping`)

Log: `~/chromium_startup.log`

## TV-kontrol via HDMI-CEC

```bash
# Tænd TV
cec-ctl -d /dev/cec0 --to 0 --image-view-on
# Sæt Pi'en som aktiv kilde
cec-ctl -d /dev/cec0 --to 0 --active-source phys-addr=1.0.0.0
```

## Fjernadgang

- **SSH:** `ssh reload@raspberrypi.local`
- **RPi Connect:** Aktivt (wayvnc user-service)

## Planlagt nedlukning

**Shutdown** hver hverdag (Mon–Fri) kl. 16:25 via systemd-timer.
Pi'en slukker helt; wifi-stikkontakten tænder den igen næste morgen.

Filer:
- `/etc/systemd/system/scheduled-shutdown.service`
- `/etc/systemd/system/scheduled-shutdown.timer`

Der findes også en reboot-timer (`scheduled-reboot.timer`, dagligt kl. 08:15)
som pt. er deaktiveret:

```bash
sudo systemctl enable --now scheduled-reboot.timer
```

## Boot-logging

Tidspunkt og årsag for hver boot logges i `/var/log/bootlog.csv`.
Tjenesten venter på NTP-sync (`time-sync.target` via
`systemd-time-wait-sync.service`) for korrekte timestamps.

Script: `/usr/local/sbin/log-boot-reason.sh`
Service: `/etc/systemd/system/log-boot.service`

Mulige årsager: `scheduled-reboot`, `scheduled-shutdown-then-poweron`,
`manual-reboot`, `manual-poweron`, `crash`, `power-loss`, `unknown`.

```bash
tail -20 /var/log/bootlog.csv | column -t -s,
```

## Deaktiverede services

Følgende er deaktiveret da de er unødvendige for kiosk-drift:
cups, cups-browsed, ModemManager, bluetooth, hciuart, triggerhappy,
udisks2, accounts-daemon, pulseaudio, gnome-keyring, gcr-ssh-agent.
