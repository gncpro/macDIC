# macDIC

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [Español](README.es.md) · **Français** · [Deutsch](README.de.md)

Cherchez, comparez et rassemblez des mots anglais grâce aux dictionnaires intégrés à macOS. L'outil s'adresse surtout aux Coréens qui apprennent l'anglais. L'IA d'Apple intégrée à votre Mac explique ce qui distingue les mots proches et choisit celui qui convient à votre phrase.

<img src="docs/macdic-en.png" width="600" alt="Écrans de macDIC : chercher un mot, comparer des mots proches avec l’IA d’Apple et les enregistrer dans la liste">

**[⬇ Télécharger macDIC](https://github.com/gncpro/macDIC/releases/latest)**

macDIC est une **app de barre des menus** autonome, qui ne nécessite aucun autre logiciel. Elle fonctionne sous macOS 14 ou ultérieur (les explications par IA nécessitent macOS 26 ou ultérieur et un Mac avec puce Apple) et existe en coréen et en anglais.

## IA d'Apple

macDIC utilise le modèle d'IA d'Apple intégré à votre Mac, celui d'Apple Intelligence.

- **Explique les différences :** comparez de deux à quatre mots, et l'IA indique quand employer chacun et ce qui le distingue des autres. L'explication s'affiche automatiquement.
- **Choisit le bon mot :** décrivez la phrase ou la situation que vous avez en tête, et l'IA retient le meilleur des mots comparés en expliquant pourquoi.
- **Suggère des mots anglais :** si les dictionnaires ne donnent pas d'équivalent anglais pour un mot coréen, comme 완성도, l'IA en suggère dans la recherche rapide. Pour les autres mots coréens, appuyez sur ⌘I. Les suggestions portent la mention « AI ». Elles peuvent être fausses : vérifiez le sens affiché avec chacune.
- **S'appuie sur le dictionnaire :** l'IA reçoit les définitions et les exemples des dictionnaires de votre Mac, qui restent affichés pour que vous puissiez vérifier.
- **Reste sur votre Mac :** le modèle fonctionne sur l'appareil. Vos mots et vos phrases ne sont pas envoyés à un serveur d'IA, et il ne faut ni compte, ni clé d'API, ni paiement.
- **S'ajoute à votre carnet :** lorsque vous enregistrez une comparaison, l'explication est conservée avec elle sous forme de note.

Les explications sont en coréen ou en anglais, selon la langue de l'app.

**Configuration requise :** macOS 26 ou ultérieur, un Mac avec puce Apple (M1 ou ultérieure) et Apple Intelligence activé. Sans cela, tout le reste fonctionne et macDIC en indique la raison dans ses réglages.

**À savoir :** l'IA peut se tromper et choisit toujours un de vos mots, même si aucun ne convient. Vérifiez aussi les définitions.

## Installation

Téléchargez `macDIC-<version>.zip` depuis [Releases](https://github.com/gncpro/macDIC/releases/latest), décompressez-le et placez macDIC dans le dossier Applications.

## Avant de commencer : télécharger les dictionnaires

Activez les dictionnaires voulus dans les réglages de l'app Dictionnaire et macOS les télécharge. macDIC utilise par défaut :

- Dictionnaire New Ace anglais-coréen / coréen-anglais
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

Ce dépôt ne contient aucun dictionnaire. macDIC lit ceux de votre Mac.

## Fonctions

- **Recherche rapide :** appuyez sur votre raccourci et commencez à écrire. Les sens s'affichent au fil de la saisie, en anglais ou en coréen. Entrée affiche le sens complet et les exemples, ⌘Entrée enregistre le mot et ⌥Entrée le compare.
- **Recherche et comparaison :** saisissez jusqu'à quatre mots séparés par des virgules pour voir côte à côte leurs sens, exemples et synonymes. Avec un mot coréen, l'app compare les mots anglais correspondants. L'app peut aussi afficher des mots japonais et français : activez un dictionnaire japonais-anglais ou français-anglais dans l'app Dictionnaire, puis activez-le dans les réglages de macDIC. Pour masquer à nouveau la langue, désactivez-la sous « Also Show for Korean Words ». macOS n'a pas de dictionnaire reliant directement le coréen à ces langues : la recherche passe par l'anglais et certains résultats peuvent être inexacts.
- **Écouter :** appuyez sur ⌘L pour entendre un mot en anglais américain. Les mots qui ont deux prononciations, comme *record*, sont lus comme l'indique le dictionnaire. Dans la fenêtre de comparaison, tous les mots sont lus l'un après l'autre. Les réglages permettent de passer au coréen, au japonais ou au français (une langue à la fois) et de choisir la voix. macDIC utilise les voix de macOS. Pour une voix plus naturelle, ouvrez Réglages Système > Accessibilité > Lire et énoncer, cliquez sur ⓘ à côté de « Voix système » et téléchargez-en une ; nous recommandons la version haute qualité de Nathan (environ 120 Mo).
- **Carnet de vocabulaire :** enregistrez sens, exemples et notes, puis exportez-les en CSV. Les mots supprimés peuvent être récupérés dans la corbeille. Les réglages permettent de grouper les mots par langue.
- **Synchro iCloud :** synchronise le carnet entre les Mac du même compte Apple, via votre propre iCloud Drive. Activée dès le premier lancement, elle se désactive dans les réglages pour tout garder sur ce Mac. Un nouveau Mac reprend aussi la langue, le raccourci et le choix des dictionnaires. Un dossier Dropbox peut servir à la place.
- **Raccourci :** choisissez les touches qui affichent ou masquent l'app. Aucune n'est définie au départ. La recherche rapide s'ouvre avec le clavier anglais de votre Mac et le clavier d'origine revient à la fermeture. Vous pouvez choisir un autre clavier ou désactiver cette option. Si votre Mac a plusieurs claviers, passez de l'un à l'autre avec ⌘K ou le bouton de la fenêtre de recherche.
- **Clavier :** Toutes les fonctions s'utilisent sans souris. Appuyez sur Tab pour atteindre les boutons, sur les flèches pour choisir et sur Entrée pour valider. Dans la recherche rapide, → complète le mot. Dans la fenêtre principale, ⌘1, ⌘2 et ⌘3 changent de vue et ⌘F va au champ de recherche. Échap revient d'une étape : de la comparaison à la fenêtre de recherche, puis la ferme.
- **Langue :** celle du système par défaut. S'il n'est pas en coréen, l'app s'affiche en anglais.
- **Mises à jour :** l'app cherche une nouvelle version une fois par jour et la signale discrètement dans la barre des menus. Cette option peut être désactivée.

Le carnet est enregistré dans `~/Library/Application Support/macDIC/vocabulary.json`, avec une sauvegarde par jour dans le dossier `Backups`.

## Bon à savoir

macDIC interroge chaque dictionnaire au moyen de fonctions de DictionaryServices qu'Apple ne documente pas. Une mise à jour de macOS peut les rendre inopérantes, et l'app ne peut pas être proposée sur l'App Store. macDIC est un projet gratuit et open source de General & Company, sans lien avec Apple ou les éditeurs des dictionnaires.

## Compiler depuis les sources

Xcode 26 ou une version ultérieure est nécessaire.

```sh
./build.sh test            # lance les tests
./build.sh app install     # compile l'app et l'installe dans /Applications
```

Sans certificat Developer ID, l'app est signée uniquement pour votre propre Mac.

## Soutenir le projet

macDIC est gratuit. S'il vous est utile, vous pouvez m'offrir un café :)

[![Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/beret21)

## Licence

macDIC est un logiciel gratuit et open source, sous [licence MIT](LICENSE.txt). Chacun peut l'utiliser, le modifier et le redistribuer à condition de conserver la mention de copyright. La licence ne couvre que macDIC ; le contenu des dictionnaires appartient à leurs éditeurs. Les mises à jour sont gérées par [Sparkle](https://sparkle-project.org), qui a sa propre licence.
