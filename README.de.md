# macDIC

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [Español](README.es.md) · [Français](README.fr.md) · **Deutsch**

Englische Wörter nachschlagen, vergleichen und sammeln – mit den in macOS integrierten Lexika. Vor allem für koreanische Muttersprachler gedacht, die Englisch lernen. Die in deinem Mac integrierte Apple-KI erklärt, worin sich ähnliche Wörter unterscheiden, und wählt das Wort, das in deinen Satz passt.

<img src="docs/macdic-en.png" width="600" alt="macDIC in drei Schritten: Wort nachschlagen, ähnliche Wörter mit der Apple-KI vergleichen und in der Vokabelliste sichern">

**[⬇ macDIC laden](https://github.com/gncpro/macDIC/releases/latest)**

macDIC ist eine eigenständige **Menüleisten-App**, die keine weitere Software benötigt. Sie läuft ab macOS 14 (KI-Erklärungen ab macOS 26 auf einem Mac mit Apple Chip) und ist auf Koreanisch und Englisch verfügbar.

## Apple-KI

macDIC nutzt das in deinem Mac integrierte KI-Modell von Apple, auf dem auch Apple Intelligence beruht.

- **Erklärt die Unterschiede:** Vergleiche zwei bis vier Wörter, und die KI sagt dir, wann man welches verwendet und was es von den anderen unterscheidet. Die Erklärung erscheint automatisch.
- **Wählt das passende Wort:** Gib den Satz oder die Situation ein, um die es dir geht. Die KI wählt das beste der verglichenen Wörter und begründet die Wahl.
- **Schlägt englische Wörter vor:** Wenn die Lexika für ein koreanisches Wort wie 완성도 keine englische Entsprechung haben, schlägt die KI in der Schnellsuche welche vor. Bei anderen koreanischen Wörtern drückst du ⌘I. Die Vorschläge sind mit „AI“ gekennzeichnet. Sie können falsch sein, also prüfe die jeweils angezeigte Bedeutung.
- **Stützt sich auf das Wörterbuch:** Sie erhält die Definitionen und Beispiele aus den Lexika auf deinem Mac. Diese bleiben sichtbar, damit du sie prüfen kannst.
- **Bleibt auf deinem Mac:** Das Modell läuft auf dem Gerät. Deine Wörter und Sätze werden an keinen KI-Server gesendet, und du brauchst weder Account noch API-Schlüssel und zahlst nichts.
- **Landet in der Vokabelliste:** Wenn du einen Vergleich sicherst, wird die Erklärung als Notiz mitgesichert.

Die Erklärungen erscheinen je nach Sprache der App auf Koreanisch oder Englisch.

**Voraussetzungen:** macOS 26 oder neuer, ein Mac mit Apple Chip (M1 oder neuer) und aktiviertes Apple Intelligence. Ohne funktioniert alles andere trotzdem, und macDIC zeigt den Grund in den Einstellungen an.

**Beachte:** Die KI kann sich irren und wählt immer eines deiner Wörter, auch wenn keines passt. Prüfe also auch die Definitionen.

## Installation

Lade `macDIC-<Version>.zip` unter [Releases](https://github.com/gncpro/macDIC/releases/latest) herunter, entpacke die Datei und bewege macDIC in den Ordner „Programme“.

## Vorbereitung: Lexika laden

Aktiviere die gewünschten Lexika in den Einstellungen der App „Lexikon“, dann lädt macOS sie. Standardmäßig verwendet macDIC:

- New Ace Englisch–Koreanisch / Koreanisch–Englisch
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

Dieses Repository enthält keine Wörterbuchinhalte. macDIC liest die Lexika auf deinem eigenen Mac.

## Funktionen

- **Schnellsuche:** Drücke deinen Kurzbefehl und tippe los. Die Bedeutungen erscheinen sofort, auf Englisch oder Koreanisch. Mit der Eingabetaste siehst du die vollständige Bedeutung mit Beispielen, mit ⌘Eingabe sicherst du das Wort und mit ⌥Eingabe vergleichst du es.
- **Nachschlagen und vergleichen:** Gib bis zu vier Wörter durch Kommas getrennt ein, um Bedeutungen, Beispiele und Synonyme nebeneinander zu sehen. Bei einem koreanischen Wort werden die passenden englischen Wörter verglichen. Auch japanische und französische Wörter lassen sich anzeigen: Aktiviere in der App „Lexikon“ ein japanisch-englisches oder französisch-englisches Wörterbuch und schalte es dann in den Einstellungen von macDIC ein. Unter „Also Show for Korean Words“ lässt sich die Sprache wieder ausblenden. macOS hat kein Wörterbuch, das Koreanisch direkt mit diesen Sprachen verbindet, deshalb läuft die Suche über das Englische und einzelne Treffer können ungenau sein.
- **Anhören:** Mit ⌘L hörst du ein Wort in amerikanischem Englisch. Wörter mit zwei Aussprachen, etwa *record*, werden so gelesen, wie es das Lexikon angibt. Im Vergleichsfenster werden alle Wörter nacheinander vorgelesen. In den Einstellungen kannst du zu Koreanisch, Japanisch oder Französisch wechseln (jeweils eine Sprache) und eine Stimme wählen. macDIC nutzt die Stimmen von macOS. Eine natürlichere Stimme lädst du unter Systemeinstellungen > Bedienungshilfen > Lesen & Sprechen mit ⓘ neben „Systemstimme“; empfohlen ist Nathan in hoher Qualität (etwa 120 MB).
- **Vokabelliste:** Sichere Bedeutungen, Beispiele und Notizen und exportiere sie als CSV. Gelöschte Wörter lassen sich aus dem Papierkorb zurückholen. In den Einstellungen kannst du die Wörter nach Sprache gruppieren.
- **iCloud-Sync:** Hält die Vokabelliste über dein eigenes iCloud Drive auf allen Macs mit demselben Apple Account synchron. Ab dem ersten Start eingeschaltet. In den Einstellungen kannst du es ausschalten, dann bleiben die Wörter nur auf diesem Mac. Ein neuer Mac übernimmt auch Sprache, Kurzbefehl und Wörterbuchauswahl. Stattdessen geht auch ein Dropbox-Ordner.
- **Kurzbefehl:** Lege selbst fest, mit welchen Tasten die App ein- und ausgeblendet wird. Anfangs ist keiner gesetzt. Die Schnellsuche öffnet sich mit der englischen Tastatur deines Mac, beim Schließen kehrt die vorherige zurück. Du kannst eine andere Tastatur wählen oder das abschalten. Hat dein Mac mehrere Tastaturen, wechselst du im Suchfenster mit ⌘K oder der Taste rechts zwischen ihnen.
- **Tastatur:** Alle Funktionen lassen sich ohne Maus nutzen. Mit Tab erreichst du die Tasten, mit den Pfeiltasten wählst du aus, mit der Eingabetaste drückst du sie. In der Schnellsuche vervollständigt → das Wort. Im Hauptfenster wechseln ⌘1, ⌘2 und ⌘3 die Ansicht, ⌘F springt zum Suchfeld. Esc geht einen Schritt zurück: vom Vergleich zum Suchfenster und beim nächsten Drücken ganz hinaus.
- **Sprache:** Richtet sich standardmäßig nach dem System. Ist es nicht auf Koreanisch eingestellt, erscheint die App auf Englisch.
- **Updates:** Einmal täglich wird nach einer neuen Version gesucht und dezent in der Menüleiste darauf hingewiesen. Das lässt sich ausschalten.

Die Vokabelliste liegt unter `~/Library/Application Support/macDIC/vocabulary.json`, dazu kommt eine tägliche Sicherung im Ordner `Backups`.

## Gut zu wissen

macDIC fragt einzelne Lexika über Funktionen von DictionaryServices ab, die Apple nicht dokumentiert. Ein macOS-Update könnte sie unbrauchbar machen, und die App kann nicht im App Store angeboten werden. macDIC ist ein kostenloses Open-Source-Projekt von General & Company ohne Verbindung zu Apple oder den Wörterbuchverlagen.

## Aus dem Quellcode bauen

Du brauchst Xcode 26 oder neuer.

```sh
./build.sh test            # Tests ausführen
./build.sh app install     # App bauen und in /Applications installieren
```

Ohne Developer-ID-Zertifikat wird die App nur für deinen eigenen Mac signiert.

## Unterstützen

macDIC ist kostenlos. Wenn dir die App hilft, kannst du mir gern einen Kaffee ausgeben :)

[![Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/beret21)

## Lizenz

macDIC ist kostenlos und Open Source unter der [MIT-Lizenz](LICENSE.txt). Alle dürfen es nutzen, verändern und weitergeben, solange der Copyright-Hinweis erhalten bleibt. Die Lizenz gilt nur für macDIC; die Inhalte der Wörterbücher gehören den Verlagen. Für Updates sorgt [Sparkle](https://sparkle-project.org), das eine eigene Lizenz hat.
