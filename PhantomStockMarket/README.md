<p align="center">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="160" alt="PhantomStockMarket icon">
</p>

# PhantomStockMarket

**Ein Börsen-Simulationsspiel für das iPhone.** Du startest mit 10.000 $ Spielgeld, handelst mit
Aktien erfundener Unternehmen, deren Kurse live in der App simuliert werden, und versuchst, dein
Vermögen zu vergrößern.

> **Nur ein Spiel.** Alle Unternehmen, Kurse und Nachrichten sind erfunden und werden auf dem Gerät
> berechnet. Es gibt kein echtes Geld, keine echten Börsenaufträge, kein Konto und keine
> Netzwerkverbindung. Keine Anlageberatung.

**Status: Version 0.1.0 (erste Vorschau).** Eigenständige App, unabhängig von PhantomSign.

## Projektstruktur

Das Repository enthält jetzt zwei eigenständige Apps. PhantomStockMarket liegt vollständig im Ordner
`PhantomStockMarket/` und hat eigenes Xcode-Projekt, eigene Bundle-ID, eigene Tests und einen eigenen
CI-Workflow. Die Original-App PhantomSign wurde nicht verändert.

```
PhantomSign/                          (Repository)
├── App/, Packages/, project.yml …    Original-App PhantomSign (unverändert)
├── ORIGINAL_BACKUP/                  unveränderte Original-IPA + SHA-256 (nur lokal, siehe dort)
├── NEXT_SESSION.md                   nächstes Projekt: Money Clicker
├── .github/workflows/
│   ├── ci.yml                        CI der Original-App (unverändert)
│   └── phantomstockmarket.yml        CI dieser App
└── PhantomStockMarket/
    ├── project.yml                   XcodeGen-Projekt (Bundle-ID app.phantomstockmarket.ios)
    ├── App/
    │   ├── PhantomStockMarketApp.swift   App-Start, Startoptionen, Systemleisten
    │   ├── Model/GameModel.swift         Kurs-Takt, Handel, Speichern
    │   ├── Resources/                    Icon, Farben, Info.plist, Privacy-Manifest
    │   └── UserInterface/
    │       ├── DesignSystem/             Farben, Karten, Buttons, Zahlenformat
    │       ├── Charts/                   interaktiver Kurs-Chart, Sparklines
    │       ├── Launch/                   Ladebildschirm
    │       ├── Navigation/               Tabs
    │       ├── Dashboard/                Übersicht
    │       ├── Market/                   Aktienliste
    │       ├── Stock/                    Aktiendetail + Kauf-/Verkaufsmaske
    │       ├── Portfolio/, Watchlist/, History/, Settings/
    ├── Packages/StockMarketKit/      Spiel-Engine (ohne UI) + Unit-Tests
    ├── UITests/                      UI-Tests mit Screenshots
    ├── Tools/                        IPA-Paketierung, UI-Test-Skript
    └── Design/AppIcon-source.png     Original-Icon-Vorlage
```

## Implementierte Funktionen

| Funktion | Umsetzung |
|---|---|
| Startkapital 10.000 $ | ✅ Neues Spiel startet mit 10.000 $ Bargeld |
| Fiktive Aktien | ✅ 12 erfundene Unternehmen in 7 Branchen, mit Beschreibung und Risikostufe |
| Live wirkende Kurse | ✅ Neuer Kurs alle 2 Sekunden, solange die App offen ist; Kurse blinken grün/rot bei Änderung |
| Simulation | ✅ Zufallsbewegung, Marktgleichlauf, Rückkehr zum „fairen Wert“, Trend, zufällige Unternehmensnachrichten mit Kurssprüngen |
| Markt läuft weiter | ✅ Nach dem Schließen wird die verpasste Zeit beim nächsten Start in Minutenschritten nachsimuliert (max. 24 Std.) |
| Kaufen / Verkaufen | ✅ Ganze Stück, keine Gebühren; Stückzahl per +/−, Eingabe, 1/10/25 %/Max; Prüfung auf Bargeld und Bestand |
| Portfolio | ✅ Depotwert, Kaufwert, Bargeld, Aufteilung als Ringdiagramm, alle Positionen |
| Gewinn / Verlust | ✅ Offener G/V je Position und gesamt, realisierter G/V beim Verkauf (Durchschnittskosten-Methode), G/V seit Spielstart |
| Gesamtvermögen | ✅ Bargeld + Depotwert, mit eigenem Verlaufs-Chart |
| Interaktive Charts | ✅ Swift Charts, Zeiträume 10 Min / 1 Std / 6 Std / 24 Std, Finger über den Chart ziehen zeigt Wert und Uhrzeit |
| Transaktionshistorie | ✅ Nach Tagen gruppiert, Filter Alle/Käufe/Verkäufe, G/V je Verkauf |
| Watchlist | ✅ Stern auf der Aktienseite, Liste mit Wischen zum Entfernen und Umsortieren |
| Spielstand speichern | ✅ JSON-Datei im privaten App-Ordner, atomar geschrieben; automatisch alle 15 s, nach jedem Trade und beim Verlassen der App |
| Spiel zurücksetzen | ✅ In den Einstellungen, mit Sicherheitsabfrage |
| Dashboard | ✅ Vermögen, Kennzahlen, Top-Gewinner/-Verlierer (24 Std.), Positionen, Marktnachrichten |
| Design | ✅ Schwarz/Dunkelgrau, Neon-Grün für Gewinne, Rot für Verluste, abgerundete Karten, Zahlen-Animationen, Haptik |
| Beschädigter Spielstand | ✅ Wird nicht gelöscht, sondern als `savegame-unreadable-….json` beiseitegelegt; neues Spiel startet |

Bewusst **nicht** enthalten: echte Börsendaten, Internetverbindung, Bruchteile von Aktien, Gebühren,
Leerverkäufe, Limit-Orders, iPad-Layout (die App ist nur für das iPhone, Hochformat).

## Technologie

- Swift 5, SwiftUI, Swift Charts, Observation (`@Observable`) – **iOS 17 oder neuer**
- Spiel-Engine `StockMarketKit` als Swift Package, nur Foundation, mit XCTest-Unit-Tests
  (Zufallszahlen mit Startwert → reproduzierbare Tests)
- XcodeGen erzeugt das Xcode-Projekt aus `project.yml`
- GitHub Actions (macOS-Runner) baut, testet und paketiert – **kein Mac nötig**
- Lizenz: GPL-2.0-or-later (Design-System und Build-Skripte stammen aus PhantomSign)

## Build-Anleitung

### Automatisch (empfohlen, ohne Mac)

Jeder Push auf den Branch `phantomstockmarket` (oder `main`), der Dateien in `PhantomStockMarket/`
ändert, startet den Workflow **PhantomStockMarket** (`.github/workflows/phantomstockmarket.yml`):

1. Sicherheitsprüfung (keine Zertifikate, Schlüssel, Tokens, E-Mail-Adressen)
2. Unit-Tests der Spiel-Engine: `swift test --package-path PhantomStockMarket/Packages/StockMarketKit`
3. Release-Build für das iPhone ohne Signatur → IPA
4. UI-Tests im iPhone-Simulator mit Screenshots aller Bildschirme

Manuell starten: GitHub → Actions → PhantomStockMarket → *Run workflow*.

### Lokal auf einem Mac (Xcode 16+)

```bash
brew install xcodegen
cd PhantomStockMarket
xcodegen generate
open PhantomStockMarket.xcodeproj           # oder:
swift test --package-path Packages/StockMarketKit
```

## IPA erstellen und installieren

Am einfachsten: die IPA aus dem Release
[PhantomStockMarket 0.1.0](https://github.com/anpiex12/PhantomSign/releases/tag/phantomstockmarket-v0.1.0)
direkt in Safari auf dem iPhone herunterladen und mit ESign installieren. Alternativ aus einem CI-Lauf:

1. GitHub → **Actions** → Workflow **PhantomStockMarket** → letzter grüner Lauf.
2. Unter *Artifacts* **PhantomStockMarket-unsigned-ipa** herunterladen (ZIP mit
   `PhantomStockMarket-unsigned.ipa` und `.sha256`). Artefakte werden nach 30 Tagen gelöscht.
3. Optional prüfen: `sha256sum -c PhantomStockMarket-unsigned.ipa.sha256`
4. IPA auf das iPhone bringen (z. B. Dateien-App) und mit **ESign** und deinem eigenen Zertifikat
   signieren und installieren – genauso wie bei PhantomSign.

Lokal auf einem Mac (nach `xcodegen generate`):

```bash
xcodebuild build -project PhantomStockMarket.xcodeproj -scheme PhantomStockMarket \
  -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/device \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
bash Tools/package_ipa.sh build/device/Build/Products/Release-iphoneos/PhantomStockMarket.app dist
```

`package_ipa.sh` prüft die fertige IPA selbst (genau `Payload/PhantomStockMarket.app`, Programmdatei
vorhanden, Bundle-ID korrekt, kein Provisioning-Profil).

PhantomStockMarket hat eine **eigene Bundle-ID** (`app.phantomstockmarket.ios`) und kann daher
**neben** PhantomSign installiert werden, ohne es zu ersetzen.

## Build- und Teststatus

Stand 18.12.2026, Commit `5d5602b`, GitHub-Actions-Run 50347954540:

| Prüfung | Ergebnis |
|---|---|
| Sicherheitsprüfung | ✅ bestanden |
| Unit-Tests der Spiel-Engine (`swift test`, macOS) | ✅ alle bestanden |
| Release-Build für das iPhone (ohne Signatur) | ✅ erfolgreich |
| IPA-Selbsttest (`package_ipa.sh`) und eigene Prüfung nach dem Download | ✅ ZIP intakt, nur `PhantomStockMarket.app`, Bundle-ID `app.phantomstockmarket.ios`, Version 0.1.0, iOS 17.0, kein Provisioning-Profil |
| UI-Tests im iPhone-Simulator (12 Tests: alle Bildschirme, Kaufen, abgelehnter Verkauf, Watchlist, Zurücksetzen) | ✅ 12 von 12 bestanden |
| Test auf einem echten iPhone mit ESign | ⏳ noch offen |

**Download:** Release [PhantomStockMarket 0.1.0](https://github.com/anpiex12/PhantomSign/releases/tag/phantomstockmarket-v0.1.0)
(Pre-Release, enthält nur `PhantomStockMarket-unsigned.ipa`)
SHA-256: `b611a0b26107bbec371ebcb722d8eb80553106747e46df7da291db1241c3af1c`

## Offene Aufgaben

- [ ] Auf einem echten iPhone mit ESign installieren und testen (Start, Handel, Speichern nach
      Neustart, Nachsimulation nach längerer Pause, Haptik)
- [ ] Branch `phantomstockmarket` nach erfolgreichem Gerätetest nach `main` übernehmen
      (dann in `project.yml` den Quellcode-Link `SM_SOURCE_CODE_URL` auf `main` umstellen)
- [ ] Optional: Release-Workflow für PhantomStockMarket, damit künftige Releases automatisch entstehen (0.1.0 wurde von Hand aus dem geprüften CI-Artefakt erstellt)
- [ ] Ideen: Bestenliste/Ziele, Limit-Orders, Dividenden, mehr Unternehmen, iPad-Layout, Lokalisierung (Englisch)

## Nächstes Projekt: Money Clicker

Ein Idle-Clicker-Spiel als dritte, eigenständige App (Geld durch Tippen, Upgrades, automatisches
Einkommen, Prestige-System, eigene IPA). Noch **nicht** begonnen – Details in
[`../NEXT_SESSION.md`](../NEXT_SESSION.md).
