RRO-Overlay-APKs (Runtime Resource Overlays), die nach /system/product/overlay kopiert werden.
Diese erzeugen die "unsichtbaren" Config-Aenderungen OHNE Framework-Recompile:

  A5_Display59.apk   -> config_defaultPeakRefreshRate / config_defaultRefreshRate = 59/60
                        + High-Refresh-/Adaptiv-Option ausblenden (Phantom-120Hz weg, Masterplan §2)

  A5_NavbarButton.apk -> config_showNavigationBar=false fuer den Knopf-Modus
                        (Software-Navbar aus -> nur HW-/kapazitive Tasten; Masterplan §4,
                         KEINE Doppel-Navigation). Wischgesten-Modus bleibt daneben waehlbar.

Bau der Overlays: eigenes kleines Android-Projekt pro Overlay (nur res/values + AndroidManifest mit
targetPackage=android bzw. com.android.systemui), mit aapt2 bauen + signieren. Kommt separat.
Solange leer -> Workflow ueberspringt diesen Schritt.
