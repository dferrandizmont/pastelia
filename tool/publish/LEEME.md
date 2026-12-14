# Exportar Pastelia al repositorio público

[English](LEEME.en.md)

Ejecuta estos comandos desde la raíz de la copia fuente con Git y Python 3.
Los scripts funcionan sin red. El autor y el committer son siempre
Daniel Mont Ferrandiz <dev@mainshai.com>. Si el ejecutable de Python tiene
otro nombre o ruta, usa `PUBLIC_PYTHON`.

## Primera exportación

Con los cambios revisados ya confirmados en `main`, elige una carpeta vacía o
que aún no exista, fuera del repositorio de origen.

```sh
sh tool/publish/export_public.sh main ../pastelia-public
git -C ../pastelia-public show --stat HEAD
```

El resultado tiene la rama `main`, un solo commit titulado
`Initial public release of Pastelia`, un árbol limpio y ningún remoto.
Revísalo antes de enlazarlo con `github.com/dferrandizmont/pastelia` para su
publicación.

## Versiones siguientes

Prepara en el commit fuente una sección `## X.Y.Z · fecha` de `CHANGELOG.md` con
las viñetas de la versión. `CHANGELOG.md` está en inglés (lo que va a GitHub
va en inglés) y sus viñetas pasan tal cual al cuerpo del commit público; si la
sección no existe, es `Unreleased` o no tiene viñetas, el comando falla.
`CHANGELOG.es.md` es la copia en español: se publica, pero no se lee.

Usa un clon local y limpio del repositorio público, en la rama `main` y al día
con su referencia local `origin/main`. Ambas ramas deben apuntar al mismo commit.

```sh
sh tool/publish/update_public.sh main ../pastelia-public X.Y.Z
git -C ../pastelia-public show --stat HEAD
```

El comando actualiza el árbol, añade un commit `Pastelia X.Y.Z` sobre el
historial público y crea una etiqueta anotada `vX.Y.Z` con la identidad
pública. Si la etiqueta ya existe, conserva su referencia, pero solo si apunta
a un commit del historial público comprobado; si apunta fuera de él, el comando
aborta. La publicación del commit y la etiqueta se realiza aparte.

Antes de sustituir el clon, el comando aborta si el clon tiene una operación de
Git pendiente (cherry-pick, merge, revert, rebase…), si algún fichero está
marcado `assume-unchanged` o `skip-worktree` (ocultaría ediciones locales que se
perderían), si falta algún objeto local, o si el commit creado no tiene la
identidad pública como autor y committer. Git no puede usar la red en ningún
momento: los transportes están bloqueados y no se descargan objetos ausentes.

## Selección y comprobaciones

`allowlist.txt` define las rutas a partir del exportador que estás ejecutando.
Los bytes salen del commit que indiques. Se incluyen la aplicación Flutter,
la web, los textos legales, las imágenes de los README, las fuentes y el
generador de marca, los metadatos de texto de Fastlane, los archivos públicos
de la raíz, Maestro, la CI de GitHub Actions y estos scripts.

La selección rechaza rutas privadas, enlaces simbólicos, submódulos y
atributos de Git que oculten o reescriban un archivo. La guarda comprueba los
nombres y los bytes de los archivos en busca de referencias internas, rutas
personales, direcciones privadas, posibles secretos y binarios imprevistos.
Si detecta un problema, indica el archivo sin mostrar el contenido que activó
la guarda. Los scripts preparan el árbol en un directorio temporal y comprueban
que los blobs y modos del índice coincidan con el commit fuente antes de
crear el commit público.

```sh
python -B -m unittest discover -s tool/publish -p 'test_*.py'
```
