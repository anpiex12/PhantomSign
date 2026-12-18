# Nächste Session

## Nächstes Projekt: Money Clicker

Status: **noch nicht begonnen** (bewusst für die nächste Session vorgemerkt).

### Auftrag

- Die bestehende Original-App (**PhantomSign v0.5**) dient als Grundlage.
- Eine **separate Kopie** für Money Clicker erstellen – die Original-App und PhantomStockMarket bleiben unverändert.
- Ein **Idle-Clicker-Spiel** entwickeln:
  - Geld durch Tippen verdienen.
  - Upgrades kaufen.
  - Automatisches Einkommen freischalten.
  - Prestige-System hinzufügen.
- Modernes iOS-Design verwenden.
- Eine **eigenständige IPA** erstellen (eigene Bundle-ID, unsigniert, für ESign).

### Vorschlag für die Umsetzung (bewährtes Vorgehen aus PhantomStockMarket)

1. Zuerst prüfen, dass das Backup unverändert ist:
   `cd ORIGINAL_BACKUP && sha256sum -c Original_App_BACKUP.ipa.sha256`
2. Neuer Ordner `MoneyClicker/` mit eigener Struktur, analog zu `PhantomStockMarket/`:
   - `project.yml` (XcodeGen, Bundle-ID z. B. `app.moneyclicker.ios`)
   - `App/` (SwiftUI-Oberfläche, Design-System aus der Original-App kopieren und anpassen)
   - `Packages/MoneyClickerKit/` (Spiellogik ohne UI, mit Unit-Tests: Einkommen, Upgrade-Kosten, Prestige, Offline-Einnahmen, Speichern)
   - `UITests/`, `Tools/package_ipa.sh`, eigener Workflow `.github/workflows/moneyclicker.yml`
3. Auf einem eigenen Branch arbeiten (z. B. `moneyclicker`), damit `main` unberührt bleibt.
4. Build und Tests laufen über GitHub Actions (kein Mac nötig); die IPA erst als fertig melden,
   wenn der CI-Lauf grün ist und das Artefakt heruntergeladen und geprüft wurde.

### Wichtige Pfade

| Was | Wo |
|---|---|
| Original-IPA (Backup, schreibgeschützt) | `ORIGINAL_BACKUP/Original_App_BACKUP.ipa` |
| Original-Quellcode | Branch `main`, Tag `original-phantomsign-v0.5`, `ORIGINAL_BACKUP/Original_Source_5c38e19.zip` |
| PhantomStockMarket | Branch `phantomstockmarket`, Ordner `PhantomStockMarket/` |
| Doku PhantomStockMarket | `PhantomStockMarket/README.md` |
