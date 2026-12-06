# A5 One UI 7 — Weiter morgen (Stand 2026-12-07, Nacht)

Zusammenfassung für den nächsten Tag: Was fertig ist, wie geflasht wird, und der
komplette Tuning-/OC-Fahrplan — mit konkreten Werten. **Alles Riskante (Flashen,
Takt/Spannung ans Limit) machen wir ZUSAMMEN, wenn du wach bist und das A520F in
der Hand hast.**

---

## 1) Was heute Nacht erreicht wurde
- **Build-Pipeline läuft End-to-End** (GitHub Actions, EROFS-Image-Mod):
  Download der Basis aus Release `base-v1` → `fsck.erofs --extract` (mit
  SELinux-xattrs) → Debloat (`modify_system.sh`) → `mkfs.erofs`-Repack →
  fertiges `system.img` (~2,58 GB).
- **Release-Schritt gefixt**: `system.img` wird in <2-GB-Teile gesplittet
  (`system.img.part00/01`) + `system.img.sha256`, da GitHub-Release-Assets max
  2 GB/Datei erlauben. → Das neueste `build-*`-Release enthält die flashbare ROM.
- **Debloat aktiv** (Tier 1): sdhms (Reboot-Ursache!), Aura/AppCloud, Rubin,
  diagmon/dq/bbc/silentlogging, SecureFolder+Knox-Teile, ThemeStore, S-Pen/Edge u.a.

**Noch NICHT gemacht/verifiziert:** auf dem Gerät geflasht, Boot-Test (SELinux),
Preload-Apps (Gallery/Store/Google/Kamera), services.jar-Patch, Overlays, OC-Kernel.

---

## 2) ROM flashen (morgen, mit dir)
1. Neuestes `build-*`-Release im Repo öffnen → `system.img.part00` + `part01`
   + `system.img.sha256` herunterladen.
2. Zusammenfügen + prüfen:
   ```
   cat system.img.part00 system.img.part01 > system.img
   sha256sum -c system.img.sha256
   ```
3. Flashen (A520F, TWRP oder heimdall) auf die `system`-Partition.
   **Vorher:** aktuelles System sichern (Nandroid/Backup), da erster Boot-Test.
4. Booten, logcat/`dmesg` auf avc-denials prüfen (SELinux-Kontext-Check).
   Bootet es nicht → Backup zurück, `file_contexts` explizit mitgeben.

---

## 3) SICHERES Performance-Tuning — Magisk-Modul `service.sh`
Reversibel (Modul entfernen = alles zurück), **keine Spannung/Takt über Stock**.
Deckt zram/swappiness/I-O-Scheduler/lmkd/Governor ab. Als Magisk-Modul flashen
(unabhängig vom System-Image). Werte = sinnvolle Startpunkte für 3 GB RAM:

```sh
#!/system/bin/sh
# A5 Perf-Tuning (reversibel). In Magisk-Modul /common/service.sh
until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done

# --- zram: zstd + 2 GB (statt 1,5 GB lz4) ---
SWAP=$(cat /sys/block/zram0/disksize 2>/dev/null)
if [ -n "$SWAP" ]; then
  swapoff /dev/block/zram0 2>/dev/null
  echo 1 > /sys/block/zram0/reset
  echo zstd > /sys/block/zram0/comp_algorithm
  echo 2147483648 > /sys/block/zram0/disksize   # 2 GB
  mkswap /dev/block/zram0
  swapon /dev/block/zram0
fi

# --- VM/Swap ---
echo 100 > /proc/sys/vm/swappiness
echo 0   > /proc/sys/vm/page-cluster
echo 20  > /proc/sys/vm/dirty_ratio
echo 5   > /proc/sys/vm/dirty_background_ratio
echo 1   > /proc/sys/vm/stat_interval

# --- I/O-Scheduler + Readahead (pro Block-Device) ---
for q in /sys/block/*/queue; do
  for s in "cfq" "bfq" "mq-deadline" "deadline" "kyber" "none"; do
    if grep -qw "$s" "$q/scheduler" 2>/dev/null; then echo "$s" > "$q/scheduler"; break; fi
  done
  echo 256 > "$q/read_ahead_kb" 2>/dev/null
  echo 2   > "$q/nr_requests"   2>/dev/null
done

# --- CPU-Governor (alle Kerne). schedutil wenn vorhanden, sonst interactive ---
for p in /sys/devices/system/cpu/cpufreq/policy*; do
  for g in schedutil interactive; do
    if grep -qw "$g" "$p/scaling_available_governors" 2>/dev/null; then
      echo "$g" > "$p/scaling_governor"; break; fi
  done
done

# --- GPU: höchste Stufe erlauben, adaptiv ---
MALI=/sys/class/misc/mali0/device
[ -d "$MALI" ] && echo coarse_demand > "$MALI/power_policy" 2>/dev/null

# --- lmkd: PSI-Modus statt alter minfree-Stufen (falls Kernel unterstützt) ---
setprop ro.lmk.use_minfree_levels false
setprop ro.lmk.use_psi true
```

> **ACHTUNG „Maximum":** CPU/GPU auf max. **Takt** zu zwingen (dauerhaft
> `performance`-Governor + max-Freq-Lock) frisst Akku und heizt — kurz zum
> Benchmarken ok, als Dauerzustand auf 3 GB/Exynos 7880 **nicht** sinnvoll.
> Besser schedutil + hohe Max-Freq. „Richtig flüssig" kommt aus Scheduler +
> zram + lmkd, nicht aus Dauer-Volllast.

---

## 4) OC-Kernel (Takt + Spannung) — NUR zusammen, Schritt für Schritt
Das ist der Teil, der Hardware beschädigen/bootloopen kann → **mit dir + Handy,
pro Stufe validiert.** Kernel-seitig (ECT/DVFS), AnyKernel3, Repo
`android_kernel_samsung_universal7880`.

**Startpunkt:** vorhandenes `boot_los22_oc_2002_1352.img` (CPU 2002 / GPU 1352).

**Methode (eine Domäne nach der anderen, je Schritt booten + Stabilität prüfen):**
1. **CPU-Takt** schrittweise (z.B. +52 MHz-Stufen) hoch, je Stufe Stresstest +
   Thermals beobachten. Crash/Reboot → eine Stufe zurück = stabiles Limit.
2. **GPU-Takt** analog (1352 → höher), je Stufe GPU-Last + Hitze prüfen.
3. **RAM/MIF/Bus-OC** (DRAM-Bus = „VRAM"-Äquivalent, UMA): MIF + GPU **zusammen**
   abstimmen (Bandbreiten-Harmonie, nicht nur Taktrekorde — das war deine eigene
   Vorgabe).
4. **Undervolt** je Taktstufe mit getesteter VF-Kurve (zu viel UV = Crash
   **unabhängig** von Kühlung; M31: 1352@681 mV stürzte). Du hast bessere Kühlung
   (Thermalpad + aktiver Kühler) → mehr Thermal-Headroom, aber UV-Floor bleibt.

5. **Toolchain / Compiler (GCC/Clang)** — gilt NUR für den Kernel-Build (die GSI
   wird nur umgepackt, nicht kompiliert → beim System-Image bringt GCC nichts):
   - **Toolchain:** moderne GCC (13/14) oder **Clang/LLVM** (für Android-Kernel oft
     die bessere Wahl; viele Custom-Kernel nutzen Clang).
   - **Optimierungs-Level:** Standard `-O2`. Aggressiver: `-O3` + **LTO**
     (Link-Time-Optimization), optional **Polly/Graphite** → ein paar % mehr +
     teils besseres Scheduling.
   - **Achtung:** `-O3`/LTO können Instabilität/Boot-Probleme verursachen → **pro
     Flag testen**, konservativ starten (`-O2`, stabile Toolchain) und schrittweise
     hochtasten, genau wie bei Takt/Spannung.
   - In der CI mache ich Toolchain + O-Level als einstellbare Schrauben
     (`workflow_dispatch`-Inputs), damit wir sie validiert durchprobieren können.

**Warum nicht „einfach Max":** Blind alles ans Limit + flashen kann das einzige
Testgerät sofort bricken oder dauerhaft schädigen — ohne deine Augen am Bildschirm
(Smoothness/Crash/Hitze) ist keine Validierung möglich. Deshalb pro Stufe gemeinsam.

---

## 5) Flagship-Features (Kandidaten für später)
- **Galaxy AI**: Model-Spoof `ro.product.model=SM-S731B` (wie M31), realistisch nur
  Cloud-Features (3 GB RAM). Galaxy-AI-Pakete sicherstellen.
- Preload: Samsung Gallery, Galaxy Store, Google-App, Samsung-Kamera (brauchen
  services.jar-Build-Type-Guard-Patch).
- Display: 59/60 Hz-Overlay (Phantom-120-Hz raus), Navbar 2-Modi-Overlay.

---

## 6) Nächste konkrete Schritte morgen
1. Neuestes Release flashen + Boot-Test (SELinux). → wenn ok: Basis steht.
2. Perf-Magisk-Modul (Abschnitt 3) bauen + flashen, Flüssigkeit beurteilen.
3. OC-Kernel schrittweise (Abschnitt 4), zusammen validiert.
4. Preload/Overlays/services.jar-Patch in die Pipeline (für den „großen" Rebuild).
