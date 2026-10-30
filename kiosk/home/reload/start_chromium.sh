#!/bin/bash
export DISPLAY=:0
sleep 15
LOG=/home/reload/chromium_startup.log

# Keep log from growing unbounded: truncate to last 500 lines on each launch
if [ -f "$LOG" ] && [ "$(wc -l < "$LOG")" -gt 500 ]; then
  tail -500 "$LOG" > "${LOG}.tmp" && mv "${LOG}.tmp" "$LOG"
fi

echo "=== $(date) === Starting chromium" >> "$LOG"

# Ensure display is set to portrait mode (1080p, rotated 270°).
# Retry because the HDMI output may not be registered yet at boot, or may
# be missing while the TV is off or re-negotiating HDMI.
configure_display() {
  for i in 1 2 3 4 5; do
    if wlr-randr --output HDMI-A-1 --mode 1920x1080@60.000 --transform 270 >> "$LOG" 2>&1; then
      echo "wlr-randr: display configured on attempt $i" >> "$LOG"
      return 0
    fi
    echo "wlr-randr: attempt $i failed, retrying in 5s..." >> "$LOG"
    sleep 5
  done
  return 1
}

# Run Chromium in a restart loop. Chromium also exits with status 0 when the
# HDMI output disappears (TV off, input switch, hotplug), so restart on any
# exit and only stop when the system is actually shutting down.
while true; do
  configure_display

  chromium-browser 'https://infoboard.reload.dk/index.php?0#mainboard' \
    --incognito \
    --kiosk \
    --start-maximized \
    --noerrdialogs \
    --disable-infobars \
    --disable-translate \
    --hide-scrollbars \
    --mute-audio \
    >> "$LOG" 2>&1

  STATUS=$?
  echo "=== $(date) === Chromium exited with status $STATUS" >> "$LOG"

  if [ "$(systemctl is-system-running 2>/dev/null)" = "stopping" ]; then
    echo "System is shutting down, not restarting Chromium" >> "$LOG"
    break
  fi

  echo "Restarting Chromium in 5 seconds..." >> "$LOG"
  sleep 5
done
