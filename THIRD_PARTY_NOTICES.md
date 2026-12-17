# Komponenten und Lizenzen

## imgshfl

© 2026 m0rhua. Die [MIT-Lizenz](LICENSE) gilt für die eigenen Beiträge zu imgshfl. Dazu gehören der Swift-Code, die Tests, die Build-Skripte, die Übersetzungen, die Dokumentation, die Grafik des App-Symbols und die Anbindung der Encoder in [ImageWriter.c](Vendor/ImageWriter.c) und [ImageWriter.h](Vendor/include/ImageWriter.h). Bei der Weitergabe von Kopien oder wesentlichen Teilen ist der MIT-Text einschließlich des Copyright-Hinweises beizubehalten.

Die folgenden Komponenten unterliegen ihren eigenen Bedingungen. Das Build-Skript übernimmt die Lizenztexte und den zusätzlichen Patenthinweis unverändert in `Contents/Resources/Licenses.txt`. Du erreichst sie über **Hilfe → imgshfl-Hilfe → Lizenzen**. Bewahre diese Datei bei der Weitergabe der App auf.

## libwebp 1.6.0

Der WebP-Export verwendet [libwebp](https://github.com/webmproject/libwebp/tree/v1.6.0) von Google und den [Projektbeteiligten](Vendor/libwebp/AUTHORS). Die unverändert übernommenen C- und Header-Dateien liegen unter `Vendor/libwebp`. Enthalten sind `sharpyuv` sowie `src/enc`, `src/dec`, `src/dsp`, `src/utils` und `src/webp`.

- [BSD-3-Clause](Vendor/libwebp/COPYING) und [zusätzliche Patentregelung](Vendor/libwebp/PATENTS)
- [Quellarchiv 1.6.0](https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.6.0.tar.gz)
- SHA-256 des Quellarchivs `e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564`

Bei einer Weitergabe als Quellcode oder als App müssen der Copyright-Hinweis, die Bedingungen und der Haftungsausschluss erhalten bleiben. Die Namen von Google und den Projektbeteiligten dürfen ohne vorherige schriftliche Erlaubnis nicht zur Empfehlung oder Bewerbung abgeleiteter Produkte verwendet werden. Die Patentregelung enthält eigene Grenzen und eine Klausel zum Erlöschen der gewährten Rechte bei bestimmten Patentstreitigkeiten.

## stb_image_write 1.19

Die Ausgabe von JPEG, PNG, BMP und TGA verwendet [stb_image_write.h von Sean Barrett](https://github.com/nothings/stb/blob/6b5799bae8a1fe3792691ef4b72ae26434c3e799/stb_image_write.h). Das Projekt nutzt die [MIT-Option](Vendor/stb-LICENSE.txt) der Doppellizenz. Der [Originalheader](Vendor/stb_image_write.h) enthält beide Lizenztexte. Der Copyright-Hinweis und der MIT-Text werden auch mit der App ausgeliefert.

- Stand `6b5799bae8a1fe3792691ef4b72ae26434c3e799`
- SHA-256 des Headers `5d89edc8bffd848f3e138b2a1dbec67aadbed591894bde16ade7c83dc233af9b`

## zlib

Für die PNG-Kompression wird die mit macOS gelieferte zlib von Jean-loup Gailly und Mark Adler dynamisch eingebunden. Der [Lizenzhinweis](Vendor/zlib-LICENSE.txt) stammt aus dem Header `zlib.h` des macOS SDK (Version 1.2.12 des Headers). Die App enthält keine eigene Kopie der zlib-Bibliothek. Die [Projektseite](https://www.zlib.net/) enthält weitere Informationen.

## macOS

SwiftUI, AppKit, Foundation, Core Graphics und Image I/O sind Plattformbestandteile. Die App verwendet sie über die Schnittstellen von macOS. Das Apple SDK, Systembibliotheken, Systemschriften und Systemsymbole gehören nicht zum Lieferumfang. Die Abbildungen der Oberfläche in der Dokumentation zeigen einige dieser Systemelemente in ihrer Verwendung innerhalb der App. Die MIT-Lizenz des Projekts erteilt keine Rechte an Bestandteilen Dritter.
