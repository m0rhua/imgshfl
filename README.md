<p align="center">
  <img src="Docs/AppIcon.png" width="104" height="104" alt="">
</p>
<h1 align="center">imgshfl</h1>
<p align="center"><strong>Rename. Randomize. Convert.</strong></p>
<p align="center">
  <a href="https://github.com/m0rhua/imgshfl/releases/download/v0.9.0-beta/imgshfl-0.9.0-beta-arm64.zip"><img src="Docs/Download.svg" width="240" height="48" alt="Download imgshfl 0.9.0 Beta for macOS on Apple silicon (ZIP)"></a>
</p>
<p align="center"><a href="https://github.com/m0rhua/imgshfl/releases/tag/v0.9.0-beta">0.9.0 Beta</a> · macOS 14+ · Apple silicon</p>

[English](#english) · [Deutsch](#deutsch) · [Français](#français) · [Español](#español)

## English

imgshfl is a native Mac app for renaming and converting images in batches. Review each new file name before you apply it. Your images stay on your Mac.

<p align="center"><img src="Docs/Rename.png" width="752" alt="Rename view with an empty drop area and the default naming pattern"></p>

**This is a beta.** Start with copies and keep a backup. Renaming changes the original file name. Converting creates a separate file.

### Get started

You need a Mac with Apple silicon running macOS 14 or later.

- **From source** — Install Xcode or the Command Line Tools with Swift 6. Extract the source archive, open the folder containing `Package.swift` in Terminal and run `bash Scripts/package.sh`. The encoders are included. The script runs the tests and prints the path to the finished app, initially `dist/imgshfl.app`.
- **From the app archive** — Extract the arm64 ZIP and move `imgshfl.app` to Applications. This beta is signed locally and has no Developer ID signature or [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). If macOS blocks the first launch, verify the download’s origin and follow [Apple’s guidance](https://support.apple.com/en-us/102445). You can also build from source.

Open **imgshfl** and choose a language. **Use macOS language** selects the first supported language in your system list and falls back to English. You can change it later under **Settings** (⌘,). System menus and dialogs may still use the macOS language.

### Rename images

1. Drag files from Finder or click **Choose Images…** (⌘O). If prompted, grant access to the folder shown.
2. Select **Rename**. The default name starts with `imgshfl_` followed by eight random lowercase letters or digits. In **Settings**, choose an optional prefix, a separator and 4–32 random characters. You can combine lowercase letters, uppercase letters and digits. Click **Restore Defaults** and then **Save** to reset the naming pattern and language.
3. Hover over a thumbnail to enlarge it. Move the pointer away to close it. The info button shows details. **Remove** takes an item out of the list without deleting the file.
4. Check the proposed names. Press ⌘↩ to apply all ready rows. Extensions always use lowercase. For example, `IMG_1234.JPG` might become `imgshfl_k8m2x9q4.jpg` and `.pNg` becomes `.png`.

<p align="center"><img src="Docs/Settings.png" width="490" alt="Settings for language, prefix, separator, code length and character groups"></p>

In **Rename**, ⌘Z restores the last batch, including the original extension casing. Undo remains available after **Done** until the next successful rename batch or until you quit. If a file changed or its old name is taken, review the conflict before retrying.

### Convert images

Choose **Convert**, a format and a **File name** option. Keep the original base name or use the naming pattern. Copies go next to the original. If `IMG_1234.webp` exists, the preview suggests `IMG_1234-2.webp`. You can export the same selection again in another format. Undo never deletes exported copies.

<p align="center"><img src="Docs/Convert.png" width="752" alt="Empty Convert view in dark mode with WebP and 85% quality selected"></p>

| Output | Options |
| --- | --- |
| WebP | 70%, 85%, 95% or lossless, with transparency |
| JPEG | 70%, 85% or 95%, transparent areas become white |
| PNG | Lossless compression with transparency |
| TIFF | Uncompressed with an alpha channel |
| BMP, TGA | Transparency support depends on the viewer |

The app applies orientation and renders an 8-bit-per-channel sRGB image. Lossless encoding refers to that result. Photo metadata including GPS, layers and HDR data are omitted. Conversion skips animations, multi-page images and files already in the target format. The limit is 64 megapixels, with a maximum side of 16,383 pixels for WebP and 32,767 for other formats.

### Input and safety

| Input | Extensions |
| --- | --- |
| JPEG, PNG | `jpg`, `jpeg`, `jpe`, `jfif`, `png`, `apng` |
| HEIF, AVIF | `heic`, `heif`, `hif`, `avif` |
| Other images | `tif`, `tiff`, `gif`, `bmp`, `dib`, `webp`, `jp2`, `j2k`, `jxl`, `exr`, `ico`, `psd`, `tga` |
| Camera RAW | `dng`, `cr2`, `cr3`, `crw`, `nef`, `nrw`, `arw`, `srf`, `sr2`, `raf`, `rw2`, `orf`, `pef`, `3fr`, `iiq`, `srw`, `rwl`, `raw` |

- The extension and detected type must match. Decoding depends on macOS and the camera. The `.raw` extension is accepted for recognized Panasonic and Leica files. Oversized or unreadable previews show a placeholder.
- Use local files. Folders, links, network files and cloud placeholders are skipped. Duplicate entries and hard links to the same file count once. Check references in other apps and XMP sidecars before renaming.
- Existing targets are protected. A new name proposed after a conflict needs confirmation. Stop with Esc to keep completed operations. Avoid concurrent edits. If access fails, check folder permissions and try a local APFS volume.
- The sandboxed app needs no account or network access. It stores your preferences, without retaining image lists or permanent folder permissions. Other apps may still sync changes.

### Keyboard shortcuts

Use ⌘O to choose files, ⌘↩ to confirm, ⌫ to remove selected rows or ⌘⌫ to clear the list. Use ⌘Z to undo a rename, ⌘, for settings, ⌘? for help and ⌘Q to quit. Esc closes a dialog, clears the selection or stops the current operation.

### Build and tests

| Command | Result |
| --- | --- |
| `./Scripts/test.sh` | Swift tests using temporary files |
| `./Scripts/package.sh --debug` | Debug app in `.build` |
| `./Scripts/package.sh --test-app` | Integration tests in a separate sandbox |
| `./Scripts/package.sh --test-app --layouts` | 56 layout checks, hover tests and window captures in a logged-in Mac session |
| `./Scripts/package.sh` | Tested arm64 app with local signing and verification |

Later builds use separate subfolders in `dist`. Use the packaging script to include the resources and entitlements.

[GenerateArtwork.swift](Scripts/GenerateArtwork.swift) draws the app icon and the adaptive logo in **About imgshfl**. To uninstall, undo any pending renames you want to reverse, quit and move the app to the Trash. Local settings live in `~/Library/Containers/local.m0rhua.imgshfl`.

**m0rhua** · [MIT license](LICENSE) for the project’s own contributions · [Third-party notices](THIRD_PARTY_NOTICES.md) · [Architecture](ARCHITEKTUR.md). In the app, open **Help → Licenses**.

---

## Deutsch

Mit imgshfl benennst du auf dem Mac mehrere Bilder auf einmal um oder konvertierst sie in ein anderes Format. Du siehst vor dem Bestätigen, welchen Namen jede Datei erhält. Die Verarbeitung läuft auf deinem Mac.

[Startansicht](#english) · [Einstellungen](#rename-images) · [Konvertierung](#convert-images) · [Eingabeformate](#input-and-safety)

**Diese Version ist eine Beta.** Probiere sie zuerst mit Kopien aus und bewahre eine Sicherung auf. Beim Umbenennen ändert sich der Name der Originaldatei. Beim Konvertieren entsteht eine Kopie.

### Installation und erster Start

Du brauchst einen Mac mit Apple Silicon und macOS 14 oder neuer.

- **Aus dem Quellcode** — Installiere Xcode oder die Command Line Tools mit Swift 6. Entpacke das Quellarchiv, öffne im Terminal den Ordner mit `Package.swift` und führe `bash Scripts/package.sh` aus. Die Encoder sind enthalten. Das Skript führt die Tests aus und zeigt am Ende den Pfad zur App an. Beim ersten Build liegt sie unter `dist/imgshfl.app`.
- **Aus dem App-Archiv** — Entpacke die arm64-ZIP-Datei und ziehe `imgshfl.app` in „Programme“. Die Beta ist lokal signiert und hat keine Developer-ID-Signatur oder Apple-Notarisierung. Falls macOS den ersten Start blockiert, prüfe die Herkunft des Downloads und beachte [Apples Hinweise](https://support.apple.com/de-de/102445). Du kannst die App auch selbst aus dem Quellcode bauen.

Wähle beim ersten Start deine Sprache. **Wie macOS** übernimmt die erste unterstützte Sprache deiner Systemliste und sonst Englisch. Unter **Einstellungen** (⌘,) kannst du die Sprache ändern. Systemmenüs und Dialoge können der macOS-Sprache folgen.

### Bilder umbenennen

1. Ziehe Bilder aus dem Finder ins Fenster oder klicke auf **Bilder auswählen …** (⌘O). Gib bei Bedarf den angezeigten Ordner frei.
2. Wähle **Umbenennen**. Auf `imgshfl_` folgen standardmäßig acht zufällige Kleinbuchstaben oder Ziffern. In den **Einstellungen** kannst du ein optionales Präfix, ein Trennzeichen und 4 bis 32 Zeichen festlegen. Kombiniere Kleinbuchstaben, Großbuchstaben und Ziffern nach Bedarf. Mit **Standardwerte** und anschließend **Speichern** setzt du Namensschema und Sprache zurück.
3. Halte den Zeiger über ein Miniaturbild, um es zu vergrößern. Sobald du den Zeiger wegbewegst, schließt sich die Vorschau. Die Infotaste zeigt Dateidetails. **Entfernen** nimmt die Datei aus der Liste und lässt sie auf dem Datenträger unverändert.
4. Prüfe die Namen und bestätige alle bereiten Zeilen mit ⌘↩. Die App schreibt Endungen klein. So wird aus `IMG_1234.JPG` beispielsweise `imgshfl_k8m2x9q4.jpg` und aus `.pNg` wird `.png`.

Mit ⌘Z stellst du unter **Umbenennen** die ursprünglichen Namen einschließlich der Schreibweise der Endungen wieder her. Das geht auch nach **Fertig** bis zur nächsten erfolgreichen Umbenennung eines neuen Stapels oder zum Beenden der App. Hat sich eine Datei geändert oder ist ihr alter Name belegt, prüfe den Konflikt vor einem neuen Versuch.

### Bilder konvertieren

Wähle **Konvertieren**, das Zielformat und unter **Dateiname** die Option **Originalname** oder **Namensschema**. Die Kopie liegt neben dem Original. Ist `IMG_1234.webp` belegt, schlägt die Vorschau `IMG_1234-2.webp` vor. Du kannst dieselbe Auswahl in weitere Formate exportieren. ⌘Z löscht keine Kopien.

| Ausgabe | Optionen |
| --- | --- |
| WebP | 70, 85 oder 95 % oder verlustfrei, mit Transparenz |
| JPEG | 70, 85 oder 95 %, transparente Bereiche werden weiß |
| PNG | Verlustfreie Kompression mit Transparenz |
| TIFF | Unkomprimiert mit Alphakanal |
| BMP, TGA | Die Darstellung von Transparenz hängt vom Zielprogramm ab |

Die App wendet die Bildausrichtung an und erzeugt ein sRGB-Bild mit 8 Bit je Kanal. „Verlustfrei“ bezieht sich auf die Codierung dieses Ergebnisses. Fotometadaten wie GPS-Koordinaten, Ebenen und HDR-Daten entfallen. Animationen, mehrseitige Bilder und Dateien im Zielformat werden übersprungen. Für den Export gelten 64 Megapixel und eine maximale Kantenlänge von 16.383 Pixeln für WebP oder 32.767 Pixeln für die übrigen Formate.

### Dateien und Datenschutz

- Die [Dateiendung](#input-and-safety) muss zum erkannten Bildtyp passen. Die Unterstützung hängt von macOS und der Kamera ab. Für `.raw` erkennt die App Bilder von Panasonic und Leica. Bei zu großen oder unlesbaren Vorschaubildern siehst du einen Platzhalter.
- Verwende lokale Dateien. Die App überspringt Ordner, Verknüpfungen, Netzwerkdateien und Cloud-Platzhalter. Doppelte Einträge und Hardlinks auf dieselbe Datei zählen einmal. Prüfe vor dem Umbenennen Verweise in anderen Apps und XMP-Begleitdateien.
- Bestehende Dateien sind vor Überschreiben geschützt. Bestätige bei Namenskonflikten den neuen Vorschlag. Esc stoppt den Vorgang. Fertige Änderungen bleiben erhalten. Vermeide parallele Bearbeitungen. Prüfe bei Zugriffsproblemen die Schreibrechte und versuche es mit einer lokalen Kopie auf einem APFS-Volume.
- Die App läuft in einer Sandbox und benötigt weder Konto noch Netzwerkzugriff. Sie speichert deine Einstellungen. Dateilisten und dauerhafte Ordnerfreigaben werden nicht gespeichert. Andere Programme können Änderungen synchronisieren.

### Entwicklung

Die [Build- und Testbefehle](#build-and-tests) umfassen Swift-Tests und Tests der Oberfläche in einem eigenen Container. Weitere Builds landen in getrennten Unterordnern von `dist`. [GenerateArtwork.swift](Scripts/GenerateArtwork.swift) zeichnet das App-Symbol und das freigestellte Logo für **Über „imgshfl“**.

Zur Deinstallation stellst du bei Bedarf die alten Dateinamen wieder her, beendest die App und ziehst sie in den Papierkorb. Lokale Einstellungen liegen unter `~/Library/Containers/local.m0rhua.imgshfl`.

**m0rhua** · [MIT-Lizenz](LICENSE) für eigene Beiträge · [Drittanbieter und Lizenzen](THIRD_PARTY_NOTICES.md) · [Architektur](ARCHITEKTUR.md). Die Texte findest du auch unter **Hilfe → Lizenzen**.

---

## Français

imgshfl permet de renommer et de convertir des images par lots sur Mac. Vous pouvez vérifier le nouveau nom de chaque fichier avant de confirmer. Le traitement s’effectue sur votre Mac.

[Accueil](#english) · [Réglages](#rename-images) · [Conversion](#convert-images) · [Formats acceptés](#input-and-safety)

**Cette version est une bêta.** Commencez par des copies et conservez une sauvegarde. Le renommage modifie le nom du fichier d’origine. La conversion crée une copie.

### Installation et premier démarrage

Il vous faut un Mac avec puce Apple sous macOS 14 ou une version ultérieure.

- **À partir du code source** — Installez Xcode ou les Command Line Tools avec Swift 6. Décompressez l’archive du code source. Dans Terminal, ouvrez le dossier contenant `Package.swift` et exécutez `bash Scripts/package.sh`. Les encodeurs sont inclus. Le script lance les tests, puis affiche le chemin de l’app. Après la première compilation, vous la trouverez dans `dist/imgshfl.app`.
- **À partir de l’archive de l’app** — Décompressez le fichier ZIP arm64 et faites glisser `imgshfl.app` dans Applications. La bêta est signée localement, sans signature Developer ID ni notarisation par Apple. Si macOS bloque le premier lancement, vérifiez l’origine du téléchargement et consultez les [conseils d’Apple](https://support.apple.com/fr-fr/102445). Vous pouvez aussi compiler l’app vous-même.

Au premier lancement, choisissez votre langue. L’option **Langue de macOS** utilise la première langue prise en charge dans votre liste, ou l’anglais à défaut. Vous pouvez la modifier dans **Réglages** (⌘,). Certains menus et dialogues système peuvent rester dans la langue de macOS.

### Renommer des images

1. Faites glisser les images depuis le Finder ou cliquez sur **Choisir des images…** (⌘O). Si macOS le demande, autorisez l’accès au dossier indiqué.
2. Sélectionnez **Renommer**. Par défaut, le nom commence par `imgshfl_`, suivi de huit lettres minuscules ou chiffres tirés au hasard. Dans **Réglages**, définissez un préfixe facultatif, un séparateur et un code de 4 à 32 caractères. Vous pouvez combiner minuscules, majuscules et chiffres. Pour réinitialiser le modèle de nom et la langue, cliquez sur **Par défaut**, puis sur **Enregistrer**.
3. Survolez une vignette pour l’agrandir. Éloignez le pointeur pour fermer l’aperçu. Le bouton d’information affiche les détails du fichier. **Retirer** supprime la ligne de la liste sans effacer le fichier.
4. Vérifiez les noms et validez toutes les lignes prêtes avec ⌘↩. Les extensions passent en minuscules. Par exemple, `IMG_1234.JPG` peut devenir `imgshfl_k8m2x9q4.jpg` et `.pNg` devient `.png`.

Dans **Renommer**, ⌘Z rétablit les noms du dernier lot, y compris les majuscules et minuscules des extensions. Cela reste possible après **Terminé**, jusqu’au prochain renommage réussi ou à la fermeture de l’app. Si le fichier a changé ou si son ancien nom est pris, examinez le conflit avant de réessayer.

### Convertir des images

Sélectionnez **Convertir** et le format souhaité. Sous **Nom du fichier**, choisissez **Nom d’origine** ou **Modèle de nom**. La copie est créée dans le dossier d’origine. Si `IMG_1234.webp` existe déjà, l’aperçu propose `IMG_1234-2.webp`. Vous pouvez exporter la même sélection dans d’autres formats. ⌘Z conserve les copies.

| Format | Options |
| --- | --- |
| WebP | 70, 85 ou 95 % ou compression sans perte, avec transparence |
| JPEG | 70, 85 ou 95 %, les zones transparentes deviennent blanches |
| PNG | Compression sans perte avec transparence |
| TIFF | Sans compression, avec canal alpha |
| BMP, TGA | L’affichage de la transparence dépend du logiciel utilisé |

L’app applique l’orientation et produit une image sRGB de 8 bits par canal. La compression sans perte s’applique à ce résultat. Les métadonnées photo, dont les coordonnées GPS, les calques et les données HDR sont exclus. L’app ignore les animations, les images de plusieurs pages et les fichiers déjà au format cible. La limite est de 64 mégapixels, avec un maximum de 16 383 pixels par côté pour WebP et de 32 767 pour les autres formats.

### Fichiers et confidentialité

- L’[extension](#input-and-safety) doit correspondre au type détecté. La prise en charge dépend de macOS et de l’appareil photo. Pour `.raw`, l’app accepte les fichiers Panasonic et Leica reconnus. Une icône remplace les aperçus trop volumineux ou illisibles.
- Utilisez des fichiers locaux. Les dossiers, les liens, les fichiers réseau et les fichiers en ligne non téléchargés sont ignorés. Les doublons et les liens physiques vers un même fichier comptent une seule fois. Avant de renommer, vérifiez les références dans les autres apps et les fichiers annexes XMP.
- Les fichiers existants sont protégés contre l’écrasement. En cas de conflit, confirmez le nouveau nom proposé. Échap interrompt l’opération et conserve les modifications terminées. Évitez les modifications simultanées. En cas de problème d’accès, vérifiez les droits d’écriture et essayez une copie locale sur un volume APFS.
- L’app fonctionne dans un bac à sable, sans compte ni accès réseau. Elle conserve vos préférences sans enregistrer la liste des images ni les autorisations permanentes d’accès aux dossiers. D’autres apps peuvent synchroniser les modifications.

### Développement

Les [commandes de compilation et de test](#build-and-tests) couvrent les tests Swift et les tests d’interface dans un conteneur séparé. Les compilations suivantes sont placées dans des sous-dossiers de `dist`. [GenerateArtwork.swift](Scripts/GenerateArtwork.swift) dessine l’icône et le logo sur fond transparent de la fenêtre **À propos d’imgshfl**.

Pour désinstaller l’app, rétablissez les noms d’origine si nécessaire, quittez l’app et placez-la dans la corbeille. Les préférences locales se trouvent dans `~/Library/Containers/local.m0rhua.imgshfl`.

**m0rhua** · [Licence MIT](LICENSE) pour les contributions propres au projet · [Licences des tiers](THIRD_PARTY_NOTICES.md) · [Architecture](ARCHITEKTUR.md). Dans l’app, ouvrez **Aide → Licences**.

---

## Español

Con imgshfl puedes cambiar el nombre de varias imágenes a la vez y convertirlas a otros formatos en tu Mac. Antes de confirmar, puedes revisar el nuevo nombre de cada archivo. Todo el proceso se lleva a cabo en tu Mac.

[Ventana principal](#english) · [Ajustes](#rename-images) · [Conversión](#convert-images) · [Formatos de entrada](#input-and-safety)

**Esta versión es una beta.** Empieza con copias y conserva una copia de seguridad. Al renombrar, cambia el nombre del archivo original. Al convertir, se crea una copia.

### Instalación y primer inicio

Necesitas un Mac con chip de Apple y macOS 14 o posterior.

- **Desde el código fuente** — Instala Xcode o las Command Line Tools con Swift 6. Descomprime el archivo de código fuente, abre en Terminal la carpeta que contiene `Package.swift` y ejecuta `bash Scripts/package.sh`. Los codificadores están incluidos. El script ejecuta las pruebas y muestra la ruta de la app. Tras la primera compilación la encontrarás en `dist/imgshfl.app`.
- **Desde el archivo de la app** — Descomprime el ZIP para arm64 y arrastra `imgshfl.app` a Aplicaciones. La beta está firmada localmente, sin firma de Developer ID ni notarización de Apple. Si macOS bloquea el primer inicio, comprueba el origen de la descarga y consulta las [indicaciones de Apple](https://support.apple.com/es-es/102445). También puedes compilar la app a partir del código fuente.

Elige el idioma al abrir la app por primera vez. **Idioma de macOS** utiliza el primer idioma compatible de tu lista o el inglés si ninguno es compatible. Puedes cambiarlo en **Ajustes** (⌘,). Algunos menús y cuadros de diálogo del sistema pueden seguir en el idioma de macOS.

### Renombrar imágenes

1. Arrastra las imágenes desde el Finder o haz clic en **Seleccionar imágenes…** (⌘O). Si macOS te lo pide, permite el acceso a la carpeta indicada.
2. Elige **Renombrar**. De forma predeterminada, el nombre empieza por `imgshfl_` seguido de ocho letras minúsculas o dígitos aleatorios. En **Ajustes**, elige un prefijo opcional, un separador y un código de 4 a 32 caracteres. Puedes combinar minúsculas, mayúsculas y dígitos. Para restablecer el patrón de nombre y el idioma, pulsa **Restablecer** y después **Guardar**.
3. Pasa el puntero sobre una miniatura para ampliarla. Al retirarlo, se cierra la vista previa. El botón de información muestra los detalles del archivo. **Quitar** retira la fila de la lista sin borrar el archivo.
4. Revisa los nombres y confirma todas las filas listas con ⌘↩. Las extensiones se escriben en minúsculas. Por ejemplo, `IMG_1234.JPG` puede pasar a llamarse `imgshfl_k8m2x9q4.jpg` y `.pNg` pasa a `.png`.

En **Renombrar**, ⌘Z recupera los nombres del último lote, incluidas las mayúsculas y minúsculas originales de las extensiones. Puedes hacerlo incluso después de pulsar **Listo**, hasta que renombres otro lote correctamente o cierres la app. Si un archivo ha cambiado o su nombre anterior ya está en uso, revisa el conflicto antes de volver a intentarlo.

### Convertir imágenes

Elige **Convertir** y el formato de destino. En **Nombre de archivo**, selecciona **Nombre original** o **Patrón de nombre**. La copia se guarda en la misma carpeta que el original. Si ya existe `IMG_1234.webp`, la vista previa propone `IMG_1234-2.webp`. Puedes exportar la misma selección a otros formatos. ⌘Z conserva las copias.

| Formato | Opciones |
| --- | --- |
| WebP | 70, 85 o 95 % o compresión sin pérdida, con transparencia |
| JPEG | 70, 85 o 95 %, las zonas transparentes pasan a ser blancas |
| PNG | Compresión sin pérdida con transparencia |
| TIFF | Sin compresión, con canal alfa |
| BMP, TGA | La visualización de la transparencia depende del programa utilizado |

La app aplica la orientación y genera una imagen sRGB de 8 bits por canal. La compresión sin pérdida se aplica a ese resultado. Se omiten los metadatos de la foto, incluidas las coordenadas GPS, las capas y los datos HDR. La app omite animaciones, imágenes de varias páginas y archivos que ya tienen el formato de destino. El límite es de 64 megapíxeles y un máximo de 16 383 píxeles por lado para WebP o 32 767 para los demás formatos.

### Archivos y privacidad

- La [extensión](#input-and-safety) debe coincidir con el tipo detectado. La compatibilidad depende de macOS y de la cámara. Para `.raw` se aceptan archivos reconocidos de Panasonic y Leica. Si la vista previa es demasiado grande o ilegible, aparece un icono en su lugar.
- Utiliza archivos locales. La app omite carpetas, enlaces, archivos de red y archivos de la nube pendientes de descarga. Los duplicados y los enlaces físicos al mismo archivo cuentan una sola vez. Antes de renombrar, comprueba las referencias en otras apps y los archivos XMP asociados.
- Los archivos existentes están protegidos contra sobrescritura. En caso de conflicto, confirma el nuevo nombre propuesto. Esc detiene la operación y conserva los cambios ya realizados. Evita las ediciones simultáneas. Si falla el acceso, comprueba los permisos de escritura y prueba con una copia local en un volumen APFS.
- La app funciona en un entorno aislado, sin cuenta ni acceso a la red. Guarda tus preferencias sin conservar listas de imágenes ni permisos permanentes de acceso a carpetas. Otras apps pueden sincronizar los cambios.

### Desarrollo

Los [comandos de compilación y prueba](#build-and-tests) incluyen pruebas de Swift y de interfaz en un contenedor independiente. Las compilaciones posteriores se guardan en subcarpetas distintas de `dist`. [GenerateArtwork.swift](Scripts/GenerateArtwork.swift) dibuja el icono y el logotipo con fondo transparente de **Acerca de imgshfl**.

Para desinstalar la app, recupera los nombres originales si lo necesitas, cierra la app y arrástrala a la papelera. Las preferencias locales están en `~/Library/Containers/local.m0rhua.imgshfl`.

**m0rhua** · [Licencia MIT](LICENSE) para las contribuciones propias del proyecto · [Licencias de terceros](THIRD_PARTY_NOTICES.md) · [Arquitectura](ARCHITEKTUR.md). En la app, abre **Ayuda → Licencias**.
