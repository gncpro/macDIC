# macDIC

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · **Español** · [Français](README.fr.md) · [Deutsch](README.de.md)

Busca, compara y reúne palabras inglesas con los diccionarios incluidos en macOS. Está pensado sobre todo para coreanos que estudian inglés. La IA de Apple incluida en tu Mac explica en qué se diferencian las palabras parecidas y elige la que encaja en tu frase.

<img src="docs/macdic-en.png" width="600" alt="Pantallas de macDIC: buscar una palabra, comparar palabras parecidas con la IA de Apple y guardarlas en la lista">

**[⬇ Descargar macDIC](https://github.com/gncpro/macDIC/releases/latest)**

macDIC es una **app para la barra de menús** que funciona por sí sola, sin instalar nada más. Requiere macOS 14 o posterior (las explicaciones con IA necesitan macOS 26 o posterior y un Mac con chip de Apple) y está disponible en coreano e inglés.

## IA de Apple

macDIC usa el modelo de IA de Apple incluido en tu Mac, el mismo que emplea Apple Intelligence.

- **Explica las diferencias:** compara de dos a cuatro palabras y te dirá cuándo se usa cada una y qué la distingue de las demás. La explicación aparece automáticamente.
- **Elige la palabra adecuada:** escribe la frase o la situación que tienes en mente y elegirá la mejor de las palabras que estás comparando, con el motivo.
- **Sugiere palabras inglesas:** si los diccionarios no dan una traducción inglesa de una palabra coreana, como 완성도, sugiere algunas en la búsqueda rápida. Para las demás palabras coreanas, pulsa ⌘I. Las sugerencias llevan la marca «AI». Pueden contener errores, así que comprueba el significado que aparece con cada una.
- **Parte del diccionario:** recibe las definiciones y los ejemplos de los diccionarios de tu Mac, que siguen a la vista para que puedas comprobarlos.
- **Todo queda en tu Mac:** el modelo funciona en el propio dispositivo. Tus palabras y frases no se envían a ningún servidor de IA, y no hace falta cuenta, clave de API ni pago.
- **Se guarda en tu vocabulario:** al guardar una comparación, la explicación se guarda con ella como nota.

Las explicaciones aparecen en coreano o en inglés, según el idioma de la app.

**Requisitos:** macOS 26 o posterior, un Mac con chip de Apple (M1 o posterior) y Apple Intelligence activado. Sin ello, todo lo demás funciona igual y macDIC muestra el motivo en los ajustes.

**Ten en cuenta:** la IA puede equivocarse y siempre elige una de tus palabras, aunque ninguna encaje. Consulta también las definiciones.

## Instalación

Descarga `macDIC-<versión>.zip` desde [Releases](https://github.com/gncpro/macDIC/releases/latest), descomprímelo y mueve macDIC a la carpeta Aplicaciones.

## Antes de empezar: descarga los diccionarios

Activa los diccionarios que quieras en los ajustes de la app Diccionario y macOS los descargará. macDIC usa estos por omisión:

- Diccionario New Ace inglés-coreano / coreano-inglés
- New Oxford American Dictionary
- Oxford American Writer's Thesaurus

Este repositorio no contiene ningún diccionario. macDIC lee los que tienes en tu Mac.

## Funciones

- **Búsqueda rápida:** pulsa tu atajo y empieza a escribir. Los significados aparecen al momento, en inglés o en coreano. Pulsa Intro para ver el significado completo y los ejemplos, ⌘Intro para guardar la palabra o ⌥Intro para compararla.
- **Buscar y comparar:** escribe hasta cuatro palabras separadas por comas para ver significados, ejemplos y sinónimos en paralelo. Si escribes una palabra coreana, compara las palabras inglesas equivalentes. También puede mostrar palabras japonesas y francesas: activa un diccionario japonés-inglés o francés-inglés en la app Diccionario y actívalo después en los ajustes de macDIC. Para volver a ocultar el idioma, desactívalo en «Also Show for Korean Words». macOS no incluye ningún diccionario que relacione directamente el coreano con estos idiomas, así que la búsqueda pasa por el inglés y algún resultado puede no ser exacto.
- **Escuchar:** pulsa ⌘L para oír una palabra en inglés estadounidense. Las palabras con dos pronunciaciones, como *record*, se leen tal como indica el diccionario. En la ventana de comparación se leen todas las palabras por orden. En los ajustes puedes cambiar a coreano, japonés o francés (un idioma cada vez) y elegir la voz. macDIC usa las voces de macOS. Para una más natural, abre Ajustes del Sistema > Accesibilidad > Lectura y voz, haz clic en ⓘ junto a «Voz del sistema» y descarga una; recomendamos la versión de alta calidad de Nathan (unos 120 MB).
- **Vocabulario:** guarda significados, ejemplos y notas, y expórtalos como CSV. Las palabras eliminadas se pueden recuperar de la papelera. En los ajustes puedes agruparlas por idioma.
- **Sincronización con iCloud:** mantiene el vocabulario al día en los Mac con la misma cuenta de Apple, a través de tu propio iCloud Drive. Se activa al abrir la app por primera vez y puedes desactivarla en los ajustes para guardar todo solo en este Mac. Un Mac nuevo también recibe el idioma, el atajo y los diccionarios elegidos. También puedes usar una carpeta de Dropbox.
- **Atajo:** elige las teclas para mostrar u ocultar la app. Al principio no hay ninguna. La búsqueda rápida se abre con el teclado inglés de tu Mac y, al cerrarla, vuelve el teclado anterior. Puedes elegir otro teclado o desactivarlo. Si tu Mac tiene dos o más teclados, cambia de uno a otro con ⌘K o con el botón de la ventana de búsqueda.
- **Teclado:** Todas las funciones se pueden usar sin ratón. Pulsa Tab para llegar a los botones, las flechas para elegir e Intro para pulsar. En la búsqueda rápida, → completa la palabra. En la ventana principal, ⌘1, ⌘2 y ⌘3 cambian de vista y ⌘F va al campo de búsqueda. Esc retrocede un paso: de la comparación a la ventana de búsqueda y, al pulsarla otra vez, la cierra.
- **Idioma:** sigue el del sistema. Si no es coreano, la app aparece en inglés.
- **Actualizaciones:** busca una versión nueva una vez al día y la indica discretamente en la barra de menús. Puedes desactivarlo.

El vocabulario se guarda en `~/Library/Application Support/macDIC/vocabulary.json`, con una copia diaria en la carpeta `Backups`.

## Ten en cuenta

macDIC consulta cada diccionario mediante funciones de DictionaryServices que Apple no documenta. Una actualización de macOS podría hacer que dejen de funcionar, y la app no puede publicarse en el App Store. macDIC es un proyecto gratuito y de código abierto de General & Company, sin relación con Apple ni con las editoriales de los diccionarios.

## Compilar desde el código fuente

Necesitas Xcode 26 o posterior.

```sh
./build.sh test            # ejecuta las pruebas
./build.sh app install     # compila la app y la instala en /Applications
```

Sin un certificado Developer ID, la app se firma solo para usarla en tu propio Mac.

## Apoya el proyecto

macDIC es gratis. Si te resulta útil, puedes invitarme a un café :)

[![Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/beret21)

## Licencia

macDIC es software gratuito y de código abierto con [licencia MIT](LICENSE.txt). Cualquiera puede usarlo, modificarlo y redistribuirlo si conserva el aviso de copyright. La licencia cubre solo macDIC; el contenido de los diccionarios pertenece a sus editoriales. De las actualizaciones se encarga [Sparkle](https://sparkle-project.org), que tiene su propia licencia.
