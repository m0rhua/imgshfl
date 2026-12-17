# Architektur von imgshfl

imgshfl ist ein Swift-Paket für macOS ab Version 14. Die Mindestversion ermöglicht die Zustandsverwaltung mit `@Observable` und den nativen Zugang zu den Einstellungen über `SettingsLink`. Das Paket trennt das Fenster, die Dateiverarbeitung und die Bildausgabe. SwiftUI bildet die Zustände im Hauptfenster ab. AppKit übernimmt die systemeigenen Dateidialoge und Menübefehle. Die Dateilogik lässt sich mit temporären Bildern ohne laufendes Fenster testen.

| Modul | Aufgabe |
| --- | --- |
| [imgshfl](Sources/imgshfl) | Fenster, Einstellungen, Sprachen, Menübefehle und zeitlich begrenzter Zugriff auf die Auswahl |
| [imgshflCore](Sources/imgshflCore) | Eingabeprüfung, Vorschau, Namensvergabe, Dateisystemoperationen, Rücknahme und Konvertierung |
| [CImageExport](Vendor/ImageWriter.c) | Schmale C-Schnittstelle für WebP, JPEG, PNG, BMP und TGA |
| [Tests](Tests/imgshflCoreTests) | Automatisierte Datei-, Format- und Übersetzungsprüfungen |

## Fenster und Zustände

`WorkspaceModel` verwaltet die Auswahl auf dem Hauptthread. Jede Zeile hat eine stabile Kennung. Vorschau, Ergebnis und Rücknahme sind getrennte Phasen. Während der Dateiarbeit blockiert das Modell eine zweite Ausführung. Menü und Schaltflächen verwenden dieselben Aktionen. Längere Vorgänge laufen außerhalb der Bedienoberfläche. Fortschrittsmeldungen werden einem konkreten Auftrag zugeordnet, damit ein alter Auftrag kein neueres Ergebnis ersetzt.

Beim ersten Start öffnet sich die Sprachwahl. `AppText` lädt die vier Übersetzungstabellen aus dem Bundle. Die Auswahl der Sprache und das validierte Namensschema werden über `UserDefaults` gespeichert. Das Namensschema ist versioniert. Die Liste der Bilder, die Zugriffsrechte und das Rücknahmeprotokoll bleiben im Arbeitsspeicher.

## Vom Finder zur Vorschau

1. `DropReceiver` fordert beim Ablegen sofort die Datei-URLs der einzelnen `NSItemProvider` an und ordnet die asynchronen Antworten wieder in Eingabereihenfolge. Der alternative Weg über `NSOpenPanel` führt zur gleichen Eingabestruktur.
2. `AccessSession` hält die benötigten Zugriffe für die Auswahl und die Rücknahme. Bei fehlenden Ordnerrechten kann der Nutzer den angezeigten Elternordner gezielt freigeben. Die App prüft den gewählten Pfad. Es werden keine dauerhaften Zugriffs-Bookmarks angelegt.
3. `FileInspector` prüft, ob die Datei lokal verfügbar und regulär ist. Zu ihrer Identität gehören Volume, Inode und Erstellungszeit. Größe und Änderungszeit ergänzen den Vergleich. `ImagePolicy` vergleicht den von Image I/O erkannten Typ mit der Dateiendung. Die Lesezugriffe laufen über einen geöffneten Dateideskriptor und `pread`.
4. `RenamePlanner` untersucht bis zu vier Gruppen mit je 32 Einträgen parallel. Danach vergibt er die Namen in Eingabereihenfolge. Mehrere Einträge mit derselben Dateiidentität werden erkannt. Das reine Berechnen der Vorschau verändert keine Quelldatei und erzeugt keine Zieldatei.

## Bildvorschau

Jede sichtbare Zeile reserviert 32 × 32 Punkte für das Miniaturbild. Beim Überfahren lädt die App nach 180 Millisekunden eine größere Ansicht neben dem Bild. Diese Ebene nimmt keine Klicks an und verändert weder die Auswahl noch die Zeilenhöhe. Beim Verlassen, Scrollen oder Schließen verschwindet sie.

`ImagePreviewSource` bestimmt aus dem Ergebnis von Umbenennung und Rücknahme den aktuellen Pfad. Der Lesezugriff prüft den Dateistand aus der Vorschau erneut. `ImagePreviewLoader` erzeugt die Ansichten nacheinander außerhalb des Hauptthreads mit Image I/O. Die längste Seite ist auf 80 bzw. 640 Pixel begrenzt. Es gelten dieselben Grenzen wie bei der Konvertierung mit maximal 64 Millionen Bildpunkten und 32.767 Pixeln Kantenlänge. Die Vorschau erzeugt keine eigenen Dateien. Die App hält die benötigten Freigaben, solange Zeilen angezeigt werden oder eine Rücknahme möglich ist.

## Vergabe und Reservierung von Namen

`NamingScheme` prüft Präfix, Länge und Zeichengruppen. `NameGenerator` zieht jedes Zeichen mit `SystemRandomNumberGenerator` und `Int.random(in:using:)` aus dem erlaubten Alphabet. Für Tests lässt sich ein deterministischer Generator einsetzen. Die Endung wird unabhängig vom Alphabet in Kleinbuchstaben angehängt.

`NameAllocator` reserviert Vorschläge je Ordner, beachtet die Groß- und Kleinschreibung des Volumes und fragt vorhandene Einträge ohne Verfolgung symbolischer Links ab. Für Zufallscodes gibt es pro Datei bis zu 64 Versuche. Beim Export mit Originalnamen zählt der Planer ab der zweiten Kopie bis zum ersten freien Namen weiter. Die Suche lässt sich abbrechen. Beim Hinzufügen weiterer Dateien oder beim Anpassen der Qualität bleiben gültige Vorschläge bestehen. Ein geändertes Namensschema verwirft davon abhängige Vorschläge.

## Ausführung und Rücknahme

`RenameEngine` arbeitet die bestätigten Zeilen nacheinander ab. `NSFileCoordinator` koordiniert den Zugriff mit teilnehmenden Programmen. `Directory` hält das Verzeichnis offen. Der Schreibvorgang wird nur auf Volumes mit Unterstützung für exklusives Umbenennen angeboten.

`ExclusiveRenamer` prüft Verzeichnis und Quelle erneut. Der Systemaufruf `renameatx_np` mit `RENAME_EXCL` und `RENAME_NOFOLLOW_ANY` schützt den Zielnamen auch bei einer Kollision nach der Vorschau. Die Identität wird anschließend nochmals verglichen. Belegt ein anderes Programm das Ziel, muss der Nutzer den Ersatzvorschlag ausdrücklich bestätigen. Schlägt die Prüfung nach der Änderung fehl, zeigt die App einen unklaren Zustand an.

Die einzelne Umbenennung ist atomar. Ein kompletter Stapel kann teilweise gelingen. Zwischen der letzten Prüfung und dem Systemaufruf kann ein fremder Prozess die Quelle austauschen. Die Metadatenprüfung ist kein kryptografischer Inhaltsvergleich. Für wichtige Daten sind unabhängige Sicherungen sinnvoll.

`UndoBatch` merkt sich erfolgreich umbenannte Dateien mit dem exakten Originalnamen. Die Rücknahme läuft in umgekehrter Reihenfolge und nutzt dieselben Prüfungen. Erfolgreich zurückgesetzte Einträge fallen aus dem Protokoll. Fehlgeschlagene bleiben für einen weiteren Versuch verfügbar. Erst ein neuer erfolgreicher Umbenennungsstapel ersetzt das Protokoll. Es endet spätestens mit dem Prozess.

## Export

`Conversion` übernimmt Format, Qualität und Namensoption in den Vorschlag. Vor der Decodierung prüft sie Bildanzahl, Typ und Abmessungen. Image I/O wendet die Orientierung an. Core Graphics zeichnet das Einzelbild in einen 8-Bit-sRGB-Puffer. JPEG erhält einen weißen Hintergrund. Die Fotometadaten der Quelle werden nicht weitergereicht.

`ImageWriter.c` erhält nur den Bildpuffer und die Encoderparameter. libwebp erzeugt WebP. stb_image_write schreibt JPEG, PNG, BMP und TGA und verwendet für PNG die zlib des Systems. Der Swift-Code schreibt unkomprimiertes TIFF mit assoziiertem Alpha. Image I/O prüft am Ergebnis Format, Bildanzahl, Status und Abmessungen.

`CopyExporter` erzeugt eine temporäre Datei mit exklusivem Zugriff im Zielordner. Es schreibt die Daten in Blöcken, synchronisiert sie und prüft vor der Übergabe erneut Quelle, Ordner und Dateigröße. Erst die fertige Datei erhält den bestätigten Namen. Bei einem Fehler prüft der Exporter vor dem Aufräumen die Identität seiner temporären Datei. Bei einem Prozessabsturz kann eine versteckte temporäre Datei zurückbleiben. Keine Exportoperation beansprucht einen Eintrag in `UndoBatch`.

## Build und Qualitätssicherung

`Scripts/package.sh` baut ein arm64-Bundle, erzeugt das Symbol über Core Graphics, ergänzt Sprachen und Lizenztexte, setzt die Sandbox-Berechtigungen und verifiziert die lokale Signatur. Die Rechte beschränken sich auf App Sandbox und Lese-/Schreibzugriff auf die Nutzerauswahl.

Die Tests verwenden synthetische Dateien. Sie vergleichen unter anderem SHA-256-Werte vor und nach Änderungen, prüfen alle Endungen und die Vorschau für 10.000 Bilder und decodieren die erzeugten Ausgaben erneut. Der zusätzliche Integrationstest wird ausschließlich mit `APP_INTEGRATION_TEST` kompiliert. Er läuft in einem getrennten Container und prüft die Übergabe von Datei-Providern, Menübefehle, Konflikte, Export, Sprachen und Lizenzen. Mit `--layouts` misst er zusätzlich die Positionen von Tabelle, Moduswahl und Exportfeldern bei 506 und 752 Punkten Fensterbreite. Pro Breite vergleicht er vier Sprachen und sieben Aktionen. Die Toleranz für Rundungen beträgt einen Punkt. Die Prüfung umfasst außerdem die Größe der Miniaturbilder, schnelles Überfahren, Öffnen und Schließen der großen Ansicht ohne Änderung der Auswahl sowie das Infofenster in beiden Darstellungen.

[Build- und Testbefehle](README.md#entwicklung) · [Komponenten und Lizenzen](THIRD_PARTY_NOTICES.md)
