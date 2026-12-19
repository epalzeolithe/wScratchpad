# wScratchpad

Éditeur de texte macOS (SwiftUI + SwiftData) qui s'ouvre instantanément depuis un raccourci global, sous forme d'un « tiroir » glissant du bord de l'écran. Chaque tiroir est une feuille volante éphémère, pilotable en ligne de commande avec `pad`.

- Plateforme : macOS 26+, agent sans icône dans le Dock (icône dans la barre des menus).
- Bundle : `com.epalzeolithe.wScratchpad` — catégorie Outils pour développeurs.
- Schéma d'URL : `wscratchpad://` (ouvre le tiroir ; `wscratchpad://new?text=…` crée une feuille).

## Fonctionnalités
- Option+Espace (personnalisable) ouvre/ferme le tiroir ; Cmd+N nouvelle feuille, Cmd+Entrée copie et ferme, Échap ferme sans perte.
- Feuilles éphémères (1 h par défaut) : effacement (corbeille 24 h), archivage ou épinglage automatique ; barre latérale (50 dernières, recherche plein texte).
- Palette Cmd+K : tri, dédoublonnage, JSON joli/minifié, base64, URL, casse, regex, scripts personnalisés, aperçu avant/après.
- Mode pipe (Cmd+Maj+P) : commande shell (5 s max), résultat en direct, réinjection.
- Glisser-déposer sur l'icône de la barre des menus ; glisser la feuille vers le Finder ou une app.
- Coloration syntaxique légère, détection du langage, thèmes, compteur lignes/mots/tokens.

## CLI `pad`
Embarquée dans l'app (`wScratchpad.app/Contents/MacOS/pad`) ; installation depuis Réglages › Commande pad.
```
echo foo | pad      # envoie du texte      pad -o                   # lit la feuille courante
pad open fichier    # ouvre un fichier     export EDITOR="pad -w"   # git, crontab…
```
Communication par socket Unix local (`~/Library/Application Support/wScratchpad/pad.sock`), sans réseau ; l'app est lancée si elle est fermée.

## Numéro de build
Comme les autres projets : `Scripts/build-number.sh` (phase de script après compilation) incrémente `CFBundleVersion` quand les sources changent ; compteur dans `.build-number`, date dans `ScratchpadBuildDate`. Affiché dans la barre d'état, le menu de la barre des menus et les Réglages.

## Compilation
Projet généré par XcodeGen (`project.yml`) :
```
xcodegen generate
xcodebuild -project wScratchpad.xcodeproj -scheme wScratchpad -destination 'platform=macOS' -allowProvisioningUpdates build
```
Icône : `swift Scripts/generate-icon.swift`.
