# A5 2017 One UI 7 — Rebuild-Pipeline (GitHub Actions, EROFS-Image-Mod)

Baut die modifizierte `system.img` aus der One-UI-7-GSI-Basis — **ohne Full-Source-Build** (bei einem GSI-Port nicht möglich). Prinzip: EROFS-System-Image entpacken → Änderungen anwenden (Debloat, sdhms raus, Preload-Apps, Props, Overlays, services.jar-Patch) → als EROFS neu packen → als Release hochladen.

Alle inhaltlichen Änderungen stehen in `A5_Rebuild_Masterplan.md` + `A5_Debloat_Liste.md` (im Projektordner).

---

## Einmalige Einrichtung (im Chrome/GitHub)
1. **Repo anlegen:** z. B. `A5-OneUI7-Rebuild` (privat reicht).
2. **Diese Dateien hochladen** (Ordnerstruktur beibehalten):
   ```
   .github/workflows/build-system.yml
   scripts/modify_system.sh
   preload/        (APKs zum Reinbacken — siehe unten)
   overlays/       (RRO-Overlay-APKs: Navbar, Display — später)
   patches/        (services.jar-Patch, camera feature-xml, injector)
   config/         (prop-Snippets)
   ```
3. **Basis-Image als Release-Asset hochladen** (GitHub-Release-Assets erlauben max. 2 GB/Datei — darum die Teile):
   - Release-Tag z. B. `base-v1`.
   - Assets: `system_erofs.img.part00` (1900 MB) + `system_erofs.img.part01` (1456 MB) aus `Downloads\ROMs\A5_OneUI7_GSI\`.
   - Der Workflow lädt beide, fügt sie wieder zusammen (`cat part00 part01 > system_erofs.img`).
4. **Preload-APKs in `preload/` legen** (fehlen am Gerät, siehe Debloat-Liste):
   - `SecGallery.apk` → `com.sec.android.gallery3d` (Samsung Gallery, Version zur Build-Basis passend)
   - `GalaxyStore.apk` → `com.sec.android.app.samsungapps`
   - `GoogleApp.apk` → `com.google.android.googlequicksearchbox`
   - `SecCamera.apk` → `com.sec.android.app.camera` (liegt schon in `Downloads\`, v12.0.01.85)
   > Groß → entweder per git-lfs, oder ebenfalls als Release-Asset und im Workflow ziehen.
5. **Actions starten:** Tab „Actions" → „Build A5 System" → „Run workflow". Ergebnis-`system.img` landet unter Release/Artifacts.

---

## Was der Workflow automatisch macht (`modify_system.sh`)
- **Debloat Tier 1** (Paketliste im Script, aus `A5_Debloat_Liste.md`): sdhms, Aura/AppCloud, Rubin, diagmon/dq/bbc/silentlogging, SecureFolder+Knox-Teile, ThemeStore, S-Pen-/Edge-Apps.
- **Preload** der APKs aus `preload/` nach `/system/priv-app` bzw. `/system/app`.
- **Props** aus `config/` (lmkd, zram, Display) in die `build.prop` / `*.prop` mergen.
- **Overlays** aus `overlays/` nach `/system/product/overlay` kopieren.
- **Patches** aus `patches/` anwenden (services.jar ersetzen, camera feature-xml, injector-allow-list).

---

## ⚠️ Ehrliche Stolpersteine (müssen beim ersten Build verifiziert werden)
- **SELinux-Kontexte:** EROFS speichert `security.selinux`-xattrs pro Datei. Beim Entpacken/Neupacken müssen die erhalten bleiben, sonst **bootet das System nicht**. Der Workflow nutzt `fsck.erofs --extract` (behält xattrs) + `mkfs.erofs` als root. Nach dem ersten Build auf dem Gerät prüfen (logcat/avc-denials); notfalls `file_contexts` explizit mitgeben.
- **EROFS-Kompression identisch halten:** Script liest die Kompression der Basis mit `dump.erofs` und packt mit derselben (`-z…`). Sonst evtl. größer/inkompatibel.
- **services.jar-Patch:** Der Build-Type-Guard-Patch (für Preload-Apps + Sideload) ist der GLEICHE dexlib2/smali-Eingriff wie der bestehende KnoxGuard-Patch. Die gepatchte `services.jar` gehört nach `patches/` (fertig gepatcht) — der Workflow ersetzt sie nur, er patcht nicht selbst (zu fragil im CI).
- **Preload-Versionen:** Gallery/Store müssen zur A26-/One-UI-7-Basis passen (Abhängigkeiten wie MotionPhoto/Editor), sonst Absturz. Erst einzeln testen.
- **Signierung:** GSI-System-Image braucht i. d. R. keine Neu-Signierung des Images selbst; einzelne hinzugefügte System-APKs sollten platform-signiert ODER über privapp-permissions + den services.jar-Guard-Bypass laufen.

## Kernel / OC (separat)
OC-Kernel läuft NICHT über diese System-Pipeline, sondern als eigener Kernel-Build (AnyKernel3, `universal78X0-3.18`). Es existiert bereits `boot_los22_oc_2002_1352.img` (2002/1352) in `Downloads\ROMs\A5_LOS22.2\` — als Startpunkt für die OC-Abstimmung (siehe Masterplan §6).
