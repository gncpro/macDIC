# macDIC

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [Español](README.es.md) · [Français](README.fr.md) · **Deutsch**

Englische Wörter nachschlagen, vergleichen und sammeln – mit den in macOS integrierten Lexika. Vor allem für koreanische Muttersprachler gedacht, die Englisch lernen.

macDIC ist eine eigenständige **Menüleisten-App**, die keine weitere Software benötigt. Sie läuft ab macOS 14 (KI-Erklärungen ab macOS 26) und ist auf Koreanisch und Englisch verfügbar.

## Installation

Lade `macDIC-<Version>.zip` unter [Releases](https://github.com/General-n-Company/macDIC/releases/latest) herunter, entpacke die Datei und bewege macDIC in den Ordner „Programme“.

## Vorbereitung: Lexika laden

Aktiviere die gewünschten Lexika in den Einstellungen der App „Lexikon“, dann lädt macOS sie. Standardmäßig verwendet macDIC:

- New Ace Englisch–Koreanisch / Koreanisch–Englisch
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

Dieses Repository enthält keine Wörterbuchinhalte. macDIC liest die Lexika auf deinem eigenen Mac.

## Funktionen

- **Schnellsuche:** Drücke deinen Kurzbefehl und tippe los. Die Bedeutungen erscheinen sofort, auf Englisch oder Koreanisch. Mit der Eingabetaste siehst du die vollständige Bedeutung mit Beispielen, mit ⌘Eingabe sicherst du das Wort und mit ⌥Eingabe vergleichst du es.
- **Nachschlagen und vergleichen:** Gib bis zu vier Wörter durch Kommas getrennt ein, um Bedeutungen, Beispiele und Synonyme nebeneinander zu sehen. Bei einem koreanischen Wort werden die passenden englischen Wörter verglichen.
- **Unterschiede:** Die in deinem Mac integrierte Apple-KI erklärt die Unterschiede und wählt das Wort, das in deinen Satz passt. Sie antwortet auf Koreanisch oder Englisch und kann sich irren, prüfe also auch die Definitionen. Nötig sind macOS 26 oder neuer, ein Mac mit Apple Chip (M1 oder neuer) und aktiviertes Apple Intelligence. Ohne Apple Intelligence funktioniert alles andere trotzdem.
- **Vokabelliste:** Sichere Bedeutungen, Beispiele und Notizen und exportiere sie als CSV. Gelöschte Wörter lassen sich aus dem Papierkorb zurückholen. In den Einstellungen kannst du die Wörter nach Sprache gruppieren.
- **iCloud-Sync:** Hält die Vokabelliste über dein eigenes iCloud Drive auf allen Macs mit demselben Apple Account synchron. Ab dem ersten Start eingeschaltet. In den Einstellungen kannst du es ausschalten, dann bleiben die Wörter nur auf diesem Mac. Ein neuer Mac übernimmt auch Sprache, Kurzbefehl und Wörterbuchauswahl. Stattdessen geht auch ein Dropbox-Ordner.
- **Kurzbefehl:** Lege selbst fest, mit welchen Tasten die App ein- und ausgeblendet wird. Anfangs ist keiner gesetzt. Die Schnellsuche öffnet sich mit der englischen Tastatur deines Mac, beim Schließen kehrt die vorherige zurück. Du kannst eine andere Tastatur wählen oder das abschalten.
- **Tastatur:** Alle Funktionen lassen sich ohne Maus nutzen. Mit Tab erreichst du die Tasten, mit den Pfeiltasten wählst du aus, mit der Eingabetaste drückst du sie. In der Schnellsuche vervollständigt → das Wort. Im Hauptfenster wechseln ⌘1, ⌘2 und ⌘3 die Ansicht, ⌘F springt zum Suchfeld. Esc geht einen Schritt zurück: vom Vergleich zum Suchfenster und beim nächsten Drücken ganz hinaus.
- **Sprache:** Richtet sich standardmäßig nach dem System. Ist es nicht auf Koreanisch eingestellt, erscheint die App auf Englisch.
- **Updates:** Einmal täglich wird nach einer neuen Version gesucht und dezent in der Menüleiste darauf hingewiesen. Das lässt sich ausschalten.

Die Vokabelliste liegt unter `~/Library/Application Support/macDIC/vocabulary.json`, dazu kommt eine tägliche Sicherung im Ordner `Backups`.

## Gut zu wissen

macDIC fragt einzelne Lexika über Funktionen von DictionaryServices ab, die Apple nicht dokumentiert. Ein macOS-Update könnte sie unbrauchbar machen, und die App kann nicht im App Store angeboten werden. Dies ist ein privates Projekt ohne Verbindung zu Apple oder den Wörterbuchverlagen.

## Aus dem Quellcode bauen

Du brauchst Xcode 26 oder neuer.

```sh
./build.sh test            # Tests ausführen
./build.sh app install     # App bauen und in /Applications installieren
```

Ohne Developer-ID-Zertifikat wird die App nur für deinen eigenen Mac signiert.

## Lizenz

macDIC ist kostenlos und Open Source unter der [MIT-Lizenz](LICENSE.txt). Alle dürfen es nutzen, verändern und weitergeben, solange der Copyright-Hinweis erhalten bleibt. Die Lizenz gilt nur für macDIC; die Inhalte der Wörterbücher gehören den Verlagen. Für Updates sorgt [Sparkle](https://sparkle-project.org), das eine eigene Lizenz hat.
