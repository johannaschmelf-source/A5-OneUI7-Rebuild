#!/system/bin/sh
# A5 Rebuild — Setup-Skip/Provisioning absichern. Idempotent, laeuft als root bei Boot.
# Die SetupWizard-Pakete sind im Image bereits entfernt (modify_system.sh); das hier
# ist nur Rueckfall, falls device_provisioned bei frischem /data noch 0 ist.

# direkt zum Launcher, kein Setup
settings put global device_provisioned 1
settings put secure user_setup_complete 1
settings put global setup_wizard_has_run 1

# falls doch noch ein SetupWizard existiert: deaktivieren (kein ANR-Sturm)
pm disable-user --user 0 com.google.android.setupwizard 2>/dev/null
pm disable-user --user 0 com.sec.android.app.SecSetupWizard 2>/dev/null

exit 0
