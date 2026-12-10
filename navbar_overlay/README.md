# A5 Navbar-RRO — On-Screen-Navigationsleiste ausblenden

**Ziel:** Die 3-Button-Leiste (Back / Home / Recents) am unteren Rand verschwindet;
der A5 nutzt seine **Hardware-Tasten** (physischer Home-Button + kapazitive
Back/Recents).

## Warum ein RRO und nicht `qemu.hw.mainkeys`?
`qemu.hw.mainkeys=1` steht bereits in beiden build.prop, wird vom A26-Base aber
**ignoriert** (A26 ist ein tastenloses Gerät). Live `cmd overlay enable` /
`settings put secure navigation_mode` werden vom Framework **sofort zurückgesetzt**.
Nur ein **statisches RRO** auf `config_showNavigationBar=false` greift dauerhaft
(wird beim Boot automatisch aktiviert, nicht per Toggle abschaltbar).

## Status: IM BUILD VERDRAHTET (seit 10.12.2026)
`build-system.yml` baut die RRO automatisch (Android SDK build-tools 34 +
platform-35), signiert sie und legt `A5Navbar.apk` nach `overlays/`; von dort
kopiert `modify_system.sh` sie nach `product/overlay`. Static RRO => beim Boot
automatisch aktiv, nicht per Toggle abschaltbar.

**UNGETESTET am Gerät:** Ob das RRO `config_showNavigationBar` (interne
android-Ressource, A15 `overlayable`) auf dem Samsung-Base wirklich greift, zeigt
erst der Flash. Falls die Leiste bleibt -> Gesten-Alternative unten. Falls Nav ganz
weg UND kapazitive Tasten tot: physischer Home-Button bleibt (hardwareverdrahtet),
zur Not Overlay entfernen/reflashen. Nach dem Flash per `adb shell getevent -lp`
prüfen, ob die kapazitiven Tasten KEY_BACK/KEY_APPSELECT senden.

## Manuell bauen (falls nötig) — build-tools + android.jar
```bash
aapt2 compile --dir res -o compiled.flata
aapt2 link -o A5Navbar-unsigned.apk --manifest AndroidManifest.xml \
    -I $ANDROID_SDK/platforms/android-35/android.jar compiled.flata
zipalign -f 4 A5Navbar-unsigned.apk A5Navbar-aligned.apk
apksigner sign --ks a5.ks --ks-pass pass:android A5Navbar.apk A5Navbar-aligned.apk
# -> nach A5_Build/overlays/ ; modify_system.sh kopiert nach product/overlay
```

## Falls `config_showNavigationBar=false` NICHT greift — Alternative Gesten-Nav
Dann `res/values/config.xml` stattdessen auf gesten-Navigation als Default:
```xml
<integer name="config_navBarInteractionMode">2</integer>  <!-- 2 = gestural -->
```
(entfernt die 3 Buttons, zeigt eine Wisch-Leiste — immer bedienbar, auch falls die
kapazitiven Tasten unter dem A26-System keine Events senden).
