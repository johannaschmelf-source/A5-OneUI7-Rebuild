#!/usr/bin/env bash
# modify_system.sh  <system_root> <preload_dir> <overlays_dir> <patches_dir> <config_dir>
# Wendet alle Rebuild-Aenderungen auf den entpackten EROFS-Baum an.
# Aufruf als root (xattrs/SELinux muessen erhalten bleiben).
# Kein pipefail: 'aapt | sed | head' schliesst die Pipe frueh (SIGPIPE) — das ist
# KEIN Fehler. set -u/-e bleiben fuer echte strukturelle Fehler.
set -eu

ROOT="${1:?system_root fehlt}"
PRELOAD="${2:-}"
OVERLAYS="${3:-}"
PATCHES="${4:-}"
CONFIG="${5:-}"

echo "== System-Root: $ROOT =="

# --- App-Verzeichnisse finden (GSI: system/ kann als Subdir liegen) ---
mapfile -t APPDIRS < <(find "$ROOT" -type d \( -name app -o -name priv-app \) 2>/dev/null)
echo "Gefundene app/priv-app Verzeichnisse: ${#APPDIRS[@]}"

# --- Hilfsfunktion: Paketname einer APK via aapt ---
pkg_of() { aapt dump badging "$1" 2>/dev/null | sed -n "s/^package: name='\\([^']*\\)'.*/\\1/p" | head -1; }

# =====================================================================
# 1) DEBLOAT — Tier 1 (sicher). Quelle: A5_Debloat_Liste.md
# =====================================================================
REMOVE_PKGS=(
  com.sec.android.sdhms
  com.aura.oobe.samsung.gl
  com.samsung.android.rubin.app
  com.sec.android.diagmonagent
  com.samsung.android.dqagent
  com.samsung.android.bbc.bbcagent
  com.samsung.slsi.telephony.silentlogging
  com.samsung.android.da.daagent
  com.sec.android.soagent
  com.samsung.android.aircommandmanager
  com.samsung.android.app.taskedge
  com.samsung.knox.securefolder
  com.samsung.android.knox.attestation
  com.samsung.android.knox.mpos
  com.samsung.android.knox.kfbp
  com.samsung.android.knox.er
  com.samsung.android.kgclient
  com.samsung.android.themestore
  com.sec.android.easyMover
  com.samsung.android.easysetup
  com.samsung.android.mdx.kit
  com.samsung.android.beaconmanager
  com.samsung.android.mapsagent
  com.samsung.android.visual.cloudcore
  com.samsung.android.audiomirroring
  com.samsung.android.setting.multisound
  com.sec.hearingadjust
  com.wsomacp
  com.sec.vsim.ericssonnsds.webapp
  com.samsung.android.privateaccesstokens
  com.google.android.apps.tachyon
  com.google.android.projection.gearhead
  com.google.android.gms.location.history
  # --- Tier 2 (aggressiv, 2026-12-07; Galaxy Store BLEIBT) ---
  # Bixby komplett
  com.samsung.android.bixby.agent
  com.samsung.android.bixby.service
  com.samsung.android.bixbyvision.framework
  com.samsung.android.visionintelligence
  com.samsung.android.app.spage
  com.samsung.systemui.bixby2
  com.samsung.android.bixby.wakeup
  # Samsung Pay / Wallet / Pass
  com.samsung.android.spay
  com.samsung.android.spayfw
  com.samsung.android.samsungpass
  com.samsung.android.samsungpassautofill
  # Knox / Secure Folder Rest
  com.samsung.android.knox.containercore
  com.samsung.android.knox.containeragent
  com.samsung.android.knox.pushmanager
  # AR / Emoji / Sticker / Live
  com.samsung.android.aremoji
  com.samsung.android.ardrawing
  com.samsung.android.arzone
  com.samsung.android.livestickers
  com.samsung.android.service.livedrawing
  # Game-Dienste (GOS throttelt Performance -> raus)
  com.samsung.android.game.gamehome
  com.samsung.android.game.gametools
  com.samsung.android.game.gos
  # Samsung-Ballast (RAM/Autostart)
  com.sec.android.daemonapp
  com.samsung.android.scloud
  com.samsung.android.service.peoplestripe
  com.samsung.android.app.social
  com.samsung.android.app.watchmanager
  com.samsung.android.smartswitchassistant
  com.samsung.android.app.appsedge
  # Google-Ballast
  com.google.android.apps.wellbeing
  com.google.android.feedback
  com.google.android.printservice.recommendation
  com.google.ar.core
)
is_remove() { local p; for p in "${REMOVE_PKGS[@]}"; do [ "$p" = "$1" ] && return 0; done; return 1; }

echo "== DEBLOAT: scanne APKs und entferne Tier-1-Pakete =="
removed=0
for d in "${APPDIRS[@]}"; do
  # jede unmittelbare App-Unterordner-APK pruefen
  while IFS= read -r apk; do
    [ -f "$apk" ] || continue
    pk="$(pkg_of "$apk")" || pk=""
    [ -z "$pk" ] && continue || true
    if is_remove "$pk"; then
      appdir="$(dirname "$apk")"
      echo "  - entferne $pk  ($appdir)"
      rm -rf "$appdir"
      removed=$((removed+1))
    fi
  done < <(find "$d" -maxdepth 2 -name '*.apk' 2>/dev/null)
done
echo "  => $removed Pakete entfernt"

# =====================================================================
# 2) PRELOAD — fehlende System-Apps reinbacken
#    Mapping Dateiname -> Zielordner (priv-app, da System-Rechte noetig)
# =====================================================================
if [ -n "$PRELOAD" ] && [ -d "$PRELOAD" ]; then
  # Ziel-Basis: das priv-app unter dem groessten System-Teil finden
  PRIV="$(find "$ROOT" -type d -name priv-app | head -1)"
  echo "== PRELOAD nach: $PRIV =="
  declare -A MAP=(
    [SecGallery.apk]=SecGallery
    [GalaxyStore.apk]=SamsungAppStore
    [GoogleApp.apk]=Velvet
    [SecCamera.apk]=SecCamera
  )
  for f in "$PRELOAD"/*.apk; do
    [ -f "$f" ] || continue
    base="$(basename "$f")"
    sub="${MAP[$base]:-${base%.apk}}"
    dest="$PRIV/$sub"
    echo "  + $base -> $dest"
    mkdir -p "$dest"
    cp "$f" "$dest/$sub.apk"
    chmod 644 "$dest/$sub.apk"
    # SELinux-Kontext passend setzen (wie Nachbar-App), sonst Boot-Problem
    refctx="$(find "$PRIV" -maxdepth 2 -name '*.apk' ! -path "$dest/*" | head -1)"
    if [ -n "$refctx" ]; then
      chcon --reference="$refctx" "$dest/$sub.apk" 2>/dev/null || true
      chcon --reference="$(dirname "$refctx")" "$dest" 2>/dev/null || true
    fi
  done
else
  echo "== PRELOAD: kein preload/ Verzeichnis, uebersprungen =="
fi

# =====================================================================
# 3) OVERLAYS — RRO-APKs (Navbar-Modi, Display 59Hz) nach product/overlay
# =====================================================================
if [ -n "$OVERLAYS" ] && [ -d "$OVERLAYS" ] && compgen -G "$OVERLAYS/*.apk" >/dev/null; then
  OVL="$(find "$ROOT" -type d -path '*product/overlay' | head -1)"
  [ -z "$OVL" ] && OVL="$(find "$ROOT" -type d -name overlay | head -1)"
  echo "== OVERLAYS nach: $OVL =="
  for f in "$OVERLAYS"/*.apk; do
    echo "  + $(basename "$f")"
    cp "$f" "$OVL/"; chmod 644 "$OVL/$(basename "$f")"
  done
else
  echo "== OVERLAYS: nichts zu tun =="
fi

# =====================================================================
# 4) PATCHES — services.jar (Build-Type-Guard), camera feature-xml, injector
# =====================================================================
if [ -n "$PATCHES" ] && [ -d "$PATCHES" ]; then
  if [ -f "$PATCHES/services.jar" ]; then
    tgt="$(find "$ROOT" -type f -name services.jar | head -1)"
    echo "== PATCH: services.jar ersetzen -> $tgt =="
    refctx="$tgt"
    cp "$PATCHES/services.jar" "$tgt"; chmod 644 "$tgt"
    chcon --reference="$refctx" "$tgt" 2>/dev/null || true
  fi
  # camera feature-xml / injector: nach gleichem Muster kopieren, falls vorhanden
  for extra in "$PATCHES"/*.xml; do
    [ -f "$extra" ] || continue
    echo "== PATCH-Hinweis: $extra bitte an Zielpfad kopieren (manuell im Script ergaenzen) =="
  done
else
  echo "== PATCHES: kein patches/ Verzeichnis =="
fi

# =====================================================================
# 5) PROPS — build.prop Ergaenzungen (lmkd/zram/Display). Quelle: config/*.prop
# =====================================================================
BUILDPROP="$(find "$ROOT" -type f -name build.prop | head -1)"
if [ -n "$CONFIG" ] && [ -d "$CONFIG" ] && [ -n "$BUILDPROP" ]; then
  echo "== PROPS mergen in: $BUILDPROP =="
  for pf in "$CONFIG"/*.prop; do
    [ -f "$pf" ] || continue
    echo "  + $(basename "$pf")"
    printf '\n# --- A5 Rebuild: %s ---\n' "$(basename "$pf")" >> "$BUILDPROP"
    cat "$pf" >> "$BUILDPROP"
  done
else
  echo "== PROPS: nichts zu mergen =="
fi

echo "== modify_system.sh fertig =="
