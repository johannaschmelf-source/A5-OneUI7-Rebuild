#!/system/bin/sh
# A5 Perf Tuning — laeuft bei jedem Boot als root (Magisk service.sh).
# Reversibel: Modul entfernen stellt Stock wieder her. KEINE Spannung/Takt ueber Stock.
# Gemessener Ausgangszustand (2026-12-07): zram=lz4 1.5G, swappiness=100, lmkd=PSI (ok).

until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
sleep 20   # etwas Luft lassen, damit beim zram-Umbau genug RAM frei ist

log(){ echo "a5_perf: $*" > /dev/kmsg 2>/dev/null; }

# --- zram: lz4 -> zstd, 2 GB (bessere Kompression = effektiv mehr RAM) ---
# Nur umbauen, wenn aktuell wenig in Swap liegt (sonst OOM-Risiko beim swapoff).
ZRAM=/sys/block/zram0
if [ -d "$ZRAM" ]; then
  USED_KB=$(awk '/zram0/{print $4}' /proc/swaps 2>/dev/null)
  [ -z "$USED_KB" ] && USED_KB=0
  if [ "$USED_KB" -lt 200000 ]; then
    swapoff /dev/block/zram0 2>/dev/null
    echo 1 > "$ZRAM/reset" 2>/dev/null
    if grep -q zstd "$ZRAM/comp_algorithm" 2>/dev/null; then
      echo zstd > "$ZRAM/comp_algorithm" 2>/dev/null
    fi
    echo 2147483648 > "$ZRAM/disksize" 2>/dev/null   # 2 GB
    mkswap /dev/block/zram0 >/dev/null 2>&1
    swapon /dev/block/zram0 -p 32767 2>/dev/null
    log "zram neu: $(cat $ZRAM/comp_algorithm) size=$(cat $ZRAM/disksize)"
  else
    log "zram-Umbau uebersprungen (USED=${USED_KB}KB zu hoch)"
  fi
fi

# --- VM / Swap-Verhalten ---
echo 100 > /proc/sys/vm/swappiness
echo 0   > /proc/sys/vm/page-cluster
echo 20  > /proc/sys/vm/dirty_ratio
echo 5   > /proc/sys/vm/dirty_background_ratio
echo 1   > /proc/sys/vm/stat_interval

# --- I/O-Scheduler + Readahead (pro Block-Device) ---
for q in /sys/block/*/queue; do
  for s in bfq mq-deadline cfq deadline kyber none; do
    if grep -qw "$s" "$q/scheduler" 2>/dev/null; then echo "$s" > "$q/scheduler" 2>/dev/null; break; fi
  done
  echo 256 > "$q/read_ahead_kb" 2>/dev/null
done

# --- CPU-Governor: schedutil wenn vorhanden, sonst interactive (KEIN Overclock) ---
for p in /sys/devices/system/cpu/cpufreq/policy*; do
  for g in schedutil interactive; do
    if grep -qw "$g" "$p/scaling_available_governors" 2>/dev/null; then
      echo "$g" > "$p/scaling_governor" 2>/dev/null; break; fi
  done
done

# --- GPU (Mali): hoechste Stufe adaptiv erlauben (kein fester Overclock) ---
for MALI in /sys/class/misc/mali0/device /sys/class/kgsl/kgsl-3d0/devfreq; do
  [ -e "$MALI/power_policy" ] && echo coarse_demand > "$MALI/power_policy" 2>/dev/null
done

log "fertig"
