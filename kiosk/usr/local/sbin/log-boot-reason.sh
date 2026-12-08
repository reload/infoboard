#!/usr/bin/env bash
# Logs every boot with a best-effort "reason" inferred from the previous boot's journal.
# CSV columns: timestamp,host,boot_id,reason,details
# Reasons: scheduled-reboot | scheduled-shutdown-then-poweron | manual-reboot | manual-poweron | crash | power-loss | unknown

set -euo pipefail

LOG="/var/log/bootlog.csv"
LOCK="/var/run/log-boot-reason.lock"

TS="$(date --iso-8601=seconds)"
BOOT_ID="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || echo unknown)"
HOST="$(hostname 2>/dev/null || echo unknown)"
REASON="unknown"
DETAILS=""

# --- file lock to avoid double-writes ---
exec 9>"$LOCK" || true
if ! flock -n 9; then
  exit 0
fi

# --- ensure CSV exists with header ---
if [ ! -f "$LOG" ]; then
  install -m 0644 -o root -g root /dev/null "$LOG"
  echo "timestamp,host,boot_id,reason,details" >> "$LOG"
fi

# --- idempotent: skip if this boot_id already logged ---
if grep -q "$BOOT_ID" "$LOG" 2>/dev/null; then
  exit 0
fi

have_prev_boot() {
  journalctl --quiet --no-pager -b -1 > /dev/null 2>&1
}

jgrep_prev_any() {
  # $1: extended regex
  journalctl --quiet --no-pager -b -1 2>/dev/null | grep -qiE "$1"
}

jgrep_prev_unit() {
  # $1: unit, $2: pattern
  journalctl --quiet --no-pager -b -1 -u "$1" 2>/dev/null | grep -qiE "$2"
}

# --- decide reason based on previous boot ---
if ! have_prev_boot; then
  REASON="unknown"
  DETAILS="no previous boot in journal"
else
  # Match scheduled timer services.
  # systemd 252+ (Bookworm) logs "Finished <desc>" for oneshot services,
  # older versions log "Started <desc>". Match both, plus the description text.
  if jgrep_prev_unit "scheduled-reboot.service" "Started|Finished|Reboot the system at scheduled time"; then
    REASON="scheduled-reboot"
    DETAILS="scheduled-reboot.service ran in previous boot"
  elif jgrep_prev_unit "scheduled-shutdown.service" "Started|Finished|Shutdown the system at scheduled time"; then
    REASON="scheduled-shutdown-then-poweron"
    DETAILS="scheduled-shutdown.service ran before this boot (clean poweroff)"
  else
    # Clean end markers (PID1/targets), not tied to systemd-shutdown unit
    CLEAN_REBOOT=false
    CLEAN_POWEROFF=false
    SHUTTING_DOWN=false

    if jgrep_prev_any "Reached target reboot\.target|systemd-reboot\.service|Rebooting"; then
      CLEAN_REBOOT=true
    fi
    if jgrep_prev_any "Reached target poweroff\.target|systemd-poweroff\.service|Powering off"; then
      CLEAN_POWEROFF=true
    fi
    if jgrep_prev_any "Shutting down\."; then
      SHUTTING_DOWN=true
    fi

    # Real crash indicators from kernel ring buffer of previous boot
    CRASH=false
    if journalctl --quiet --no-pager -b -1 -k 2>/dev/null | grep -qiE \
        "Kernel panic - not syncing|(^| )panic:|Oops:|BUG:|soft lockup - CPU|hard LOCKUP|hung task|task .* blocked for more than"; then
      CRASH=true
    fi

    # Decide with priority: clean markers > crash > power-loss
    if $CLEAN_REBOOT; then
      REASON="manual-reboot"
      DETAILS="clean reboot detected (PID1/target markers)"
    elif $CLEAN_POWEROFF; then
      REASON="manual-poweron"
      DETAILS="previous boot ended cleanly (poweroff)"
    elif $SHUTTING_DOWN; then
      REASON="manual-reboot"
      DETAILS="clean shutdown in previous boot ('Shutting down.' marker)"
    elif $CRASH; then
      REASON="crash"
      DETAILS="panic/oops/lockup/hung-task seen in previous boot kernel log"
    else
      REASON="power-loss"
      DETAILS="no clean reboot/poweroff markers in previous boot"
    fi
  fi
fi

# --- write CSV (keep it human-readable; avoid commas in details) ---
DETAILS_CLEAN="${DETAILS//,/;}"
echo "$TS,$HOST,$BOOT_ID,$REASON,$DETAILS_CLEAN" >> "$LOG"

exit 0
