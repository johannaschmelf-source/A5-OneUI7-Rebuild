Hier die APKs ablegen, die als System-App reingebacken werden sollen.
Dateinamen EXAKT so (das modify_system.sh-Mapping erwartet sie):

  SecGallery.apk   -> com.sec.android.gallery3d        (Samsung Gallery, Version zur A26/One-UI-7-Basis passend)
  GalaxyStore.apk  -> com.sec.android.app.samsungapps   (Galaxy Store; dann Samsung-Account NICHT debloaten)
  GoogleApp.apk    -> com.google.android.googlequicksearchbox  (Google-App/Suche)
  SecCamera.apk    -> com.sec.android.app.camera         (liegt schon in Downloads\, v12.0.01.85 arm64)

Gross (>50 MB) -> per git-lfs committen ODER als Release-Asset hochladen und im Workflow ziehen.
Galaxy AI: NICHT moeglich auf dieser Hardware (siehe A5_Debloat_Liste.md). Ersatz: Gemini-App.
