# macDIC

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · **Español** · [Français](README.fr.md) · [Deutsch](README.de.md)

Busca, compara y reúne palabras inglesas con los diccionarios incluidos en macOS. Está pensado sobre todo para coreanos que estudian inglés.

macDIC es una **app para la barra de menús** que funciona por sí sola, sin instalar nada más. Requiere macOS 14 o posterior (26 o posterior para las explicaciones con IA) y está disponible en coreano e inglés.

## Instalación

Descarga `macDIC-<versión>.zip` desde [Releases](https://github.com/General-n-Company/macDIC/releases/latest), descomprímelo y mueve macDIC a la carpeta Aplicaciones.

## Antes de empezar: descarga los diccionarios

Activa los diccionarios que quieras en los ajustes de la app Diccionario y macOS los descargará. macDIC usa estos por omisión:

- Diccionario New Ace inglés-coreano / coreano-inglés
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

Este repositorio no contiene ningún diccionario. macDIC lee los que tienes en tu Mac.

## Funciones

- **Búsqueda rápida:** pulsa tu atajo y empieza a escribir. Los significados aparecen al momento, en inglés o en coreano. Pulsa Intro para ver el significado completo y los ejemplos, ⌘Intro para guardar la palabra o ⌥Intro para compararla.
- **Buscar y comparar:** escribe hasta cuatro palabras separadas por comas para ver significados, ejemplos y sinónimos en paralelo. Si escribes una palabra coreana, compara las palabras inglesas equivalentes.
- **Diferencias:** la IA de Apple incluida en tu Mac explica en qué se diferencian las palabras y elige la que encaja en tu frase. Responde en coreano o en inglés y puede equivocarse, así que consulta también las definiciones. Requiere macOS 26 o posterior, un Mac con chip de Apple (M1 o posterior) y Apple Intelligence activado. Sin Apple Intelligence, todo lo demás funciona igual.
- **Vocabulario:** guarda significados, ejemplos y notas, y expórtalos como CSV. Las palabras eliminadas se pueden recuperar de la papelera. En los ajustes puedes agruparlas por idioma.
- **Sincronización con iCloud:** mantiene el vocabulario al día en los Mac con la misma cuenta de Apple, a través de tu propio iCloud Drive. Se activa al abrir la app por primera vez y puedes desactivarla en los ajustes para guardar todo solo en este Mac. Un Mac nuevo también recibe el idioma, el atajo y los diccionarios elegidos. También puedes usar una carpeta de Dropbox.
- **Atajo:** elige las teclas para mostrar u ocultar la app. Al principio no hay ninguna. La búsqueda rápida se abre con el teclado inglés de tu Mac y, al cerrarla, vuelve el teclado anterior. Puedes elegir otro teclado o desactivarlo.
- **Teclado:** Todas las funciones se pueden usar sin ratón. Pulsa Tab para llegar a los botones, las flechas para elegir e Intro para pulsar. En la búsqueda rápida, → completa la palabra. En la ventana principal, ⌘1, ⌘2 y ⌘3 cambian de vista y ⌘F va al campo de búsqueda. Esc retrocede un paso: de la comparación a la ventana de búsqueda y, al pulsarla otra vez, la cierra.
- **Idioma:** sigue el del sistema. Si no es coreano, la app aparece en inglés.
- **Actualizaciones:** busca una versión nueva una vez al día y la indica discretamente en la barra de menús. Puedes desactivarlo.

El vocabulario se guarda en `~/Library/Application Support/macDIC/vocabulary.json`, con una copia diaria en la carpeta `Backups`.

## Ten en cuenta

macDIC consulta cada diccionario mediante funciones de DictionaryServices que Apple no documenta. Una actualización de macOS podría hacer que dejen de funcionar, y la app no puede publicarse en el App Store. Es un proyecto personal sin relación con Apple ni con las editoriales de los diccionarios.

## Compilar desde el código fuente

Necesitas Xcode 26 o posterior.

```sh
./build.sh test            # ejecuta las pruebas
./build.sh app install     # compila la app y la instala en /Applications
```

Sin un certificado Developer ID, la app se firma solo para usarla en tu propio Mac.

## Licencia

macDIC es software gratuito y de código abierto con [licencia MIT](LICENSE.txt). Cualquiera puede usarlo, modificarlo y redistribuirlo si conserva el aviso de copyright. La licencia cubre solo macDIC; el contenido de los diccionarios pertenece a sus editoriales. De las actualizaciones se encarga [Sparkle](https://sparkle-project.org), que tiene su propia licencia.
