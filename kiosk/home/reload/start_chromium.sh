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
# Retry because the HDMI output may not be registered yet at boot.
for i in 1 2 3 4 5; do
  if wlr-randr --output HDMI-A-1 --mode 1920x1080@60.000 --transform 270 >> "$LOG" 2>&1; then
    echo "wlr-randr: display configured on attempt $i" >> "$LOG"
    break
  fi
  echo "wlr-randr: attempt $i failed, retrying in 5s..." >> "$LOG"
  sleep 5
done

# Run Chromium in a restart loop. If it crashes (non-zero exit),
# wait briefly and relaunch. Exit cleanly only on status 0 (shutdown).
while true; do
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
  echo "Chromium exited with status $STATUS" >> "$LOG"

  # Exit 0 means clean shutdown (system poweroff/reboot) — don't restart
  if [ "$STATUS" -eq 0 ]; then
    break
  fi

  echo "Restarting Chromium in 5 seconds..." >> "$LOG"
  sleep 5
done
