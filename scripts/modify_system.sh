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
  # SetupWizard komplett raus — loeste beim Erststart ANR-/Notification-Sturm aus,
  # der system_server-Watchdog ausloeste (Neustart-Schleife). Ohne Setup-Activity
  # bootet AM direkt zum Launcher. Siehe config/20-setup-skip.prop + init/.
  com.google.android.setupwizard
  com.sec.android.app.SecSetupWizard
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
  [ -z "$OVL" ] && OVL="$(find "$ROOT" -type d -name overlay ! -path '*apex*' | head -1)"
  # Falls gar kein overlay-Ordner existiert: unter einem product-Dir anlegen
  if [ -z "$OVL" ]; then
    PROD="$(find "$ROOT" -maxdepth 3 -type d -name product ! -path '*apex*' | head -1)"
    [ -z "$PROD" ] && PROD="$(find "$ROOT" -maxdepth 2 -type d -name system | head -1)/product"
    OVL="$PROD/overlay"
    echo "== OVERLAYS: kein overlay-Ordner -> lege $OVL an =="
    mkdir -p "$OVL"
    ref="$(find "$ROOT" -type d -name etc | head -1)"
    [ -n "$ref" ] && chcon --reference="$ref" "$OVL" 2>/dev/null || true
    [ -n "$PROD" ] && chcon --reference="$ref" "$PROD" 2>/dev/null || true
  fi
  echo "== OVERLAYS nach: $OVL =="
  for f in "$OVERLAYS"/*.apk; do
    echo "  + $(basename "$f")"
    cp "$f" "$OVL/"; chmod 644 "$OVL/$(basename "$f")"
    # SELinux-Kontext wie eine vorhandene Overlay-APK, sonst wird sie nicht geladen
    aref="$(find "$ROOT" -type f -path '*overlay*.apk' ! -name "$(basename "$f")" | head -1)"
    [ -n "$aref" ] && chcon --reference="$aref" "$OVL/$(basename "$f")" 2>/dev/null || true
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
# WICHTIG: die HAUPT-/system/build.prop treffen (nicht system_ext/product/vendor).
# Diese wird von init am fruehesten importiert; dort gesetzte Props (z.B.
# drm.service.enabled) triggern die passenden init-rc 'on property'-Regeln.
# Fallback-Kette, falls das Layout anders ist.
BUILDPROP="$(find "$ROOT" -type f -path '*/system/build.prop' ! -path '*system_ext*' ! -path '*product*' ! -path '*vendor*' ! -path '*apex*' | head -1)"
[ -z "$BUILDPROP" ] && BUILDPROP="$(find "$ROOT" -maxdepth 1 -type f -name build.prop | head -1)"
[ -z "$BUILDPROP" ] && BUILDPROP="$(find "$ROOT" -type f -name build.prop ! -path '*apex*' | head -1)"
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

# =====================================================================
# 6) INIT — Stabilisierungs-rc (VM/Swap-Tuning) + Provisioning-Script
#    rc -> /system/etc/init/ ; script -> /system/bin/
#    (file_contexts beim Repack vergibt system_file anhand des Pfads)
# =====================================================================
if [ -n "$CONFIG" ] && [ -d "$CONFIG/init" ]; then
  echo "-- Layout-Diagnose: build.prop & etc/init im Baum --"
  find "$ROOT" -type f -name build.prop ! -path '*apex*' 2>/dev/null | sed 's/^/     prop: /'
  find "$ROOT" -type d -path '*/etc/init' ! -path '*apex*' 2>/dev/null | sed 's/^/     init: /'
  # HAUPT-/system/etc/init treffen (nicht system_ext/product/vendor), sonst Fallback.
  INITDIR="$(find "$ROOT" -type d -path '*/system/etc/init' ! -path '*system_ext*' ! -path '*product*' ! -path '*vendor*' ! -path '*apex*' | head -1)"
  [ -z "$INITDIR" ] && INITDIR="$(find "$ROOT" -type d -path '*/etc/init' ! -path '*apex*' | head -1)"
  # bevorzugt .../system/bin, sonst .../bin im Root; apex-bins ausschliessen
  BINDIR="$(find "$ROOT" -maxdepth 3 -type d -name bin -path '*/system/bin' ! -path '*apex*' | head -1)"
  [ -z "$BINDIR" ] && BINDIR="$(find "$ROOT" -maxdepth 2 -type d -name bin ! -path '*apex*' | head -1)"
  echo "== INIT: rc -> $INITDIR ; scripts -> $BINDIR =="
  if [ -n "$INITDIR" ]; then
    for rc in "$CONFIG"/init/*.rc; do
      [ -f "$rc" ] || continue
      b="$(basename "$rc")"; echo "  + $b"
      cp "$rc" "$INITDIR/$b"; chmod 644 "$INITDIR/$b"
      ref="$(find "$INITDIR" -maxdepth 1 -name '*.rc' ! -name "$b" | head -1)"
      [ -n "$ref" ] && chcon --reference="$ref" "$INITDIR/$b" 2>/dev/null || true
    done
  else
    echo "  !! kein etc/init gefunden — rc NICHT installiert"
  fi
  if [ -n "$BINDIR" ]; then
    for sc in "$CONFIG"/init/*.sh; do
      [ -f "$sc" ] || continue
      b="$(basename "$sc")"; echo "  + $b"
      cp "$sc" "$BINDIR/$b"; chmod 755 "$BINDIR/$b"
      ref="$(find "$BINDIR" -maxdepth 1 -type f -name 'sh' | head -1)"
      [ -n "$ref" ] && chcon --reference="$ref" "$BINDIR/$b" 2>/dev/null || true
    done
  fi
else
  echo "== INIT: kein config/init/ — uebersprungen =="
fi

# =====================================================================
# 7) VERIFIKATION — kritische Fixes im Log bestaetigen
# =====================================================================
echo "== VERIFY: drm.service.enabled in build.prop? =="
if [ -n "${BUILDPROP:-}" ] && grep -q '^drm.service.enabled=true' "$BUILDPROP"; then
  echo "  OK: drm.service.enabled=true in $BUILDPROP"
else
  echo "  !! FEHLT: drm.service.enabled NICHT gesetzt — system_server-DRM-Crash droht!"
fi
echo "== VERIFY: installierte A5-init-rc =="
find "$ROOT" -name 'a5-*.rc' ! -path '*apex*' 2>/dev/null | sed 's/^/     /' || true

echo "== modify_system.sh fertig =="
