Fertig gepatchte Dateien, die der Workflow nur noch EINSETZT (nicht selbst patcht — zu fragil im CI):

  services.jar   -> Build-Type-Guard neutralisiert (INSTALL_FAILED_REJECTED_BY_BUILDTYPE),
                    gleicher dexlib2/smali-Eingriff wie der bestehende KnoxGuard-Patch.
                    Noetig, damit Preload-Apps (Gallery/Store/Google/Camera) laufen und
                    sideloadbar/updatebar sind. Wird nach /system/framework/services.jar ersetzt.

  *.xml          -> Camera Feature-XML (SUPPORT_SENSOR_CROP=false, LIVE_FOCUS/Portrait/PAF aus)
                    + Injector-Allow-List (fehlende samsung.android.*-Tags als Stubs).
                    Zielpfade im modify_system.sh ergaenzen (Abschnitt 4), sobald die genauen
                    Pfade der Basis feststehen.

Das Patchen der services.jar selbst passiert lokal/einmalig (apktool/baksmali -> smali-Edit ->
rebuild -> hier ablegen). Siehe A5_Rebuild_Masterplan.md §3.
