#!/usr/bin/env python3
"""
BACKUP ENGINE - FEDORA 44 / WSL

Inventario Markdown y TXT.
ZIP independientes por entrada.
Exclusiones compartidas.
Manejo seguro de nombres especiales.
Backups: exclusivamente Backups/zips.
"""

from __future__ import annotations

import fnmatch
import os
import stat
import sys
import zipfile
import tempfile

from pathlib import Path
from datetime import datetime


# ============================================================
# CONFIGURACIÓN
# ============================================================

ITEMS = [
    "Backups",
    "Dev",
    "Notes",
    "Pictures",
    "Projects",
    "Scripts",
    "Tools",
    "wsl-inventory-20261214-233142.txt",
    "wsl-reports",
    "xampp-dump.sql",
    "dnf-php-paquetes.txt",
]

EXCLUDED_DIRS = {
    # Control de versiones
    ".git",
    ".svn",
    ".hg",
    ".bzr",
    # JavaScript
    "node_modules",
    "bower_components",
    ".npm",
    ".pnpm-store",
    ".yarn-cache",
    # PHP
    "vendor",
    # Python
    "__pycache__",
    ".pytest_cache",
    ".mypy_cache",
    ".ruff_cache",
    ".tox",
    ".nox",
    ".venv",
    "venv",
    "env",
    "site-packages",
    ".ipynb_checkpoints",
    # Java / Kotlin
    ".gradle",
    "target",
    # Compilación
    "build",
    "out",
    "CMakeFiles",
    # Frontend
    ".next",
    ".nuxt",
    ".output",
    ".angular",
    ".svelte-kit",
    "coverage",
    "storybook-static",
    ".turbo",
    ".parcel-cache",
    ".vite",
    # Infraestructura
    ".terraform",
    ".vagrant",
    ".docker",
    # Cachés
    ".cache",
    "cache",
    "tmp",
    "temp",
    # Rust
    ".rustup",
    # Editores
    ".history",
    ".fleet",
    # Sistema
    "lost+found",
    "RECYCLER",
    "$RECYCLE.BIN",
    "System Volume Information",
}

EXCLUDED_DIR_PATTERNS = (".Trash-*",)

EXCLUDED_FILES = (
    "*.log",
    "*.tmp",
    "*.temp",
    "*.bak",
    "*.old",
    "*.swp",
    "*.swo",
    "*~",
    "*.pid",
    "*.seed",
    "*.stackdump",
    "*.core",
    ".DS_Store",
    "Thumbs.db",
    "desktop.ini",
    ".directory",
    "CMakeCache.txt",
)


# ============================================================
# INICIALIZACIÓN
# ============================================================

MODE = sys.argv[1]
SOURCE_ROOT = Path(sys.argv[2]).resolve()
OUTPUT_DIR = Path(sys.argv[3]).resolve()

TIMESTAMP = datetime.now().strftime("%Y%m%d-%H%M%S")

ERROR_FILE = OUTPUT_DIR / f"errores-inventario-{TIMESTAMP}.log"
TREE_FILE = OUTPUT_DIR / f"inventario-{TIMESTAMP}.md"
TREE_TXT = OUTPUT_DIR / f"arbol-{TIMESTAMP}.txt"
SUMMARY_FILE = OUTPUT_DIR / f"resumen-backup-{TIMESTAMP}.md"

errors: list[str] = []
warnings: list[str] = []
manifests: dict[str, list[tuple[Path, str, bool]]] = {}


def log(message: str) -> None:
    print(f"\n[{datetime.now():%H:%M:%S}] {message}")


def record_error(path: Path | str, error: Exception | str) -> None:
    message = f"{path}: {error}"
    errors.append(message)
    print(f"AVISO: {message}", file=sys.stderr)


def record_warning(message: str) -> None:
    warnings.append(message)
    print(f"AVISO: {message}", file=sys.stderr)


def save_errors() -> None:
    with ERROR_FILE.open("w", encoding="utf-8") as file:
        for message in errors:
            file.write(message + "\n")

        for message in warnings:
            file.write("AVISO: " + message + "\n")


# ============================================================
# EXCLUSIONES
# ============================================================


def excluded_directory(name: str) -> bool:
    if name in EXCLUDED_DIRS:
        return True

    return any(fnmatch.fnmatchcase(name, pattern) for pattern in EXCLUDED_DIR_PATTERNS)


def excluded_file(name: str) -> bool:
    return any(fnmatch.fnmatchcase(name, pattern) for pattern in EXCLUDED_FILES)


# ============================================================
# RUTAS
# ============================================================


def get_source(item: str) -> Path:
    if item == "Backups":
        return SOURCE_ROOT / "Backups" / "zips"

    return SOURCE_ROOT / item


def get_prefix(item: str) -> str:
    if item == "Backups":
        return "zips"

    return item


def inside_output(path: Path) -> bool:
    try:
        path.resolve().relative_to(OUTPUT_DIR)
        return True
    except ValueError:
        return False


def display_path(path: str) -> str:
    if any(ord(char) < 32 or ord(char) == 127 for char in path):
        return repr(path)

    return path


# ============================================================
# RECORRIDO
# ============================================================


def collect_item(item: str) -> list[tuple[Path, str, bool]]:
    """
    Devuelve:
        ruta absoluta, ruta relativa, es directorio.

    No sigue enlaces simbólicos.
    """

    source = get_source(item)
    manifest = []

    if not source.exists():
        record_warning(f"Entrada inexistente: {item}")
        return manifest

    try:
        source_info = source.lstat()
    except OSError as error:
        record_error(source, error)
        return manifest

    if stat.S_ISLNK(source_info.st_mode):
        record_warning(f"Enlace simbólico omitido: {source}")
        return manifest

    if stat.S_ISREG(source_info.st_mode):
        if not excluded_file(source.name):
            manifest.append((source, source.name, False))
        return manifest

    if not stat.S_ISDIR(source_info.st_mode):
        record_warning(f"Tipo no soportado: {source}")
        return manifest

    def on_walk_error(error: OSError) -> None:
        record_error(error.filename or source, error)

    for current_root, directories, filenames in os.walk(
        source,
        topdown=True,
        followlinks=False,
        onerror=on_walk_error,
    ):
        current = Path(current_root)

        directories.sort(key=str.casefold)
        filenames.sort(key=str.casefold)

        kept_directories = []

        for directory in directories:
            if excluded_directory(directory):
                continue

            full_path = current / directory

            try:
                info = full_path.lstat()
            except OSError as error:
                record_error(full_path, error)
                continue

            if stat.S_ISLNK(info.st_mode):
                record_warning(f"Enlace omitido: {full_path}")
                continue

            if not stat.S_ISDIR(info.st_mode):
                continue

            if inside_output(full_path):
                continue

            kept_directories.append(directory)

            relative = full_path.relative_to(source).as_posix()
            manifest.append((full_path, relative, True))

        directories[:] = kept_directories

        for filename in filenames:
            if excluded_file(filename):
                continue

            full_path = current / filename

            try:
                info = full_path.lstat()
            except OSError as error:
                record_error(full_path, error)
                continue

            if stat.S_ISLNK(info.st_mode):
                record_warning(f"Enlace omitido: {full_path}")
                continue

            if not stat.S_ISREG(info.st_mode):
                continue

            if inside_output(full_path):
                continue

            relative = full_path.relative_to(source).as_posix()
            manifest.append((full_path, relative, False))

    return manifest


# ============================================================
# INVENTARIO
# ============================================================


def build_tree(item: str) -> list[str]:
    source = get_source(item)
    manifest = manifests[item]

    if not source.exists():
        return ["NO ENCONTRADO"]

    if source.is_file():
        return [display_path(item)]

    if item == "Backups":
        lines = ["zips/"]
    else:
        lines = []

    prefix = get_prefix(item)

    for _, relative, is_directory in manifest:
        entry = f"{prefix}/{relative}"

        if is_directory:
            entry += "/"

        lines.append(display_path(entry))

    if not manifest:
        lines.append("(sin archivos)")

    return lines


def generate_inventory() -> None:
    now = datetime.now().astimezone().isoformat(timespec="seconds")

    markdown = [
        "# Inventario limpio WSL",
        "",
        f"- Fecha: {now}",
        f"- Origen: `{SOURCE_ROOT}`",
        f"- Destino: `{OUTPUT_DIR}`",
        "- Plataforma: Fedora 44 / WSL",
        "",
        "## Árbol de archivos",
        "",
        "```text",
    ]

    text_lines = []

    for item in ITEMS:
        log(f"Inventariando: {item}")

        markdown.extend(["", f"===== {item} ====="])
        text_lines.extend(["", f"===== {item} ====="])

        entries = build_tree(item)

        markdown.extend(entries)
        text_lines.extend(entries)

    markdown.extend(
        [
            "```",
            "",
            "## Exclusiones",
            "",
            "- Dependencias descargables.",
            "- Directorios de control de versiones.",
            "- Cachés.",
            "- Temporales.",
            "- Artefactos regenerables.",
            "- Enlaces simbólicos.",
            "- Backups: exclusivamente Backups/zips.",
            "",
            "## Directorios conservados",
            "",
            "- `.idea`",
            "- `.vscode`",
            "- `.github`",
            "- `.husky`",
            "- Configuraciones de proyectos.",
            "- Código fuente.",
            "",
            "## Incidencias",
            "",
            f"- Errores: {len(errors)}",
            f"- Avisos: {len(warnings)}",
            "",
            f"Registro: `{ERROR_FILE.name}`",
        ]
    )

    TREE_FILE.write_text(
        "\n".join(markdown) + "\n",
        encoding="utf-8",
    )

    TREE_TXT.write_text(
        "\n".join(text_lines) + "\n",
        encoding="utf-8",
    )

    print(f"\nMarkdown: {TREE_FILE}")
    print(f"Árbol TXT: {TREE_TXT}")


# ============================================================
# COMPRESIÓN
# ============================================================


def generate_zip(item: str) -> bool:
    source = get_source(item)
    manifest = manifests[item]

    if not source.exists() or not manifest:
        return False

    prefix = get_prefix(item)
    archive_name = item.replace("/", "_")

    archive = OUTPUT_DIR / f"{archive_name}-{TIMESTAMP}.zip"

    descriptor, temporary_name = tempfile.mkstemp(
        prefix=f".{archive_name}-",
        suffix=".partial.zip",
        dir=OUTPUT_DIR,
    )

    os.close(descriptor)
    temporary_archive = Path(temporary_name)

    errors_before = len(errors)

    log(f"Comprimiendo: {item}")

    try:
        with zipfile.ZipFile(
            temporary_archive,
            "w",
            compression=zipfile.ZIP_DEFLATED,
            compresslevel=6,
            allowZip64=True,
        ) as zip_file:
            for path, relative, is_directory in manifest:
                archive_path = prefix if source.is_file() else f"{prefix}/{relative}"

                if is_directory:
                    archive_path += "/"

                try:
                    if is_directory:
                        info = zipfile.ZipInfo(archive_path)
                        info.external_attr = (stat.S_IFDIR | 0o755) << 16
                        zip_file.writestr(info, b"")
                    else:
                        zip_file.write(path, archive_path)

                except (OSError, RuntimeError, ValueError) as error:
                    raise RuntimeError(f"No se pudo añadir {path}: {error}") from error

        if len(errors) != errors_before:
            raise RuntimeError("Se detectaron errores durante la compresión.")

        with zipfile.ZipFile(temporary_archive, "r") as zip_file:
            corrupted = zip_file.testzip()

            if corrupted:
                raise RuntimeError(f"ZIP corrupto: {corrupted}")

        os.replace(temporary_archive, archive)

        print(f"OK: {archive.name} ({len(manifest)} entradas)")

        return True

    except Exception as error:
        record_error(item, error)
        temporary_archive.unlink(missing_ok=True)

        print(
            f"ERROR: ZIP descartado: {item}",
            file=sys.stderr,
        )

        return False


# ============================================================
# RESUMEN
# ============================================================


def generate_summary(
    successful: list[str],
    failed: list[str],
    skipped: list[str],
) -> None:

    lines = [
        "# Resumen de respaldo WSL",
        "",
        f"- Fecha: {datetime.now().astimezone().isoformat()}",
        f"- Origen: `{SOURCE_ROOT}`",
        f"- Destino: `{OUTPUT_DIR}`",
        "",
        "## Resultado",
        "",
        f"- ZIP correctos: {len(successful)}",
        f"- ZIP fallidos: {len(failed)}",
        f"- Entradas omitidas: {len(skipped)}",
        "",
        "## ZIP correctos",
        "",
    ]

    lines.extend(f"- `{name}`" for name in successful)

    lines.extend(
        [
            "",
            "## ZIP fallidos",
            "",
        ]
    )

    lines.extend(f"- `{name}`" for name in failed)

    lines.extend(
        [
            "",
            "## Entradas omitidas",
            "",
        ]
    )

    lines.extend(f"- `{name}`" for name in skipped)

    lines.extend(
        [
            "",
            "## Política",
            "",
            "- Sin dependencias descargables.",
            "- Sin cachés.",
            "- Sin temporales.",
            "- Sin artefactos regenerables.",
            "- Sin enlaces simbólicos.",
            "- Backups: exclusivamente Backups/zips.",
            "- Originales sin modificaciones.",
            "",
            "## Incidencias",
            "",
            f"- Errores: {len(errors)}",
            f"- Avisos: {len(warnings)}",
            f"- Registro: `{ERROR_FILE.name}`",
        ]
    )

    if failed or errors:
        lines.extend(
            [
                "",
                "**ATENCIÓN: respaldo con incidencias.**",
            ]
        )
    else:
        lines.extend(
            [
                "",
                "**Respaldo finalizado sin errores registrados.**",
            ]
        )

    SUMMARY_FILE.write_text(
        "\n".join(lines) + "\n",
        encoding="utf-8",
    )


# ============================================================
# EJECUCIÓN PRINCIPAL
# ============================================================


def main() -> int:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    if not SOURCE_ROOT.is_dir():
        print("ERROR: origen inexistente.", file=sys.stderr)
        return 1

    try:
        OUTPUT_DIR.relative_to(SOURCE_ROOT)
    except ValueError:
        pass
    else:
        print(
            "ERROR: el destino está dentro del origen.",
            file=sys.stderr,
        )
        return 1

    log("FASE 1: INVENTARIO LIMPIO")

    for item in ITEMS:
        manifests[item] = collect_item(item)

    save_errors()
    generate_inventory()
    save_errors()

    if MODE == "inventory":
        log("Inventario terminado. No se generaron ZIP.")
        return 1 if errors else 0

    log("FASE 2: GENERACIÓN DE ZIP")

    successful = []
    failed = []
    skipped = []

    for item in ITEMS:
        source = get_source(item)

        if not source.exists() or not manifests[item]:
            skipped.append(item)
            continue

        if generate_zip(item):
            successful.append(item)
        else:
            failed.append(item)

    save_errors()

    generate_summary(
        successful,
        failed,
        skipped,
    )

    log("RESULTADO FINAL")
    print(f"ZIP correctos: {len(successful)}")
    print(f"ZIP fallidos: {len(failed)}")
    print(f"Entradas omitidas: {len(skipped)}")
    print(f"Errores registrados: {len(errors)}")

    return 1 if failed or errors else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("\nProceso interrumpido.", file=sys.stderr)
        sys.exit(130)
    except Exception as error:
        print(f"\nERROR FATAL: {error}", file=sys.stderr)
        traceback.print_exc()
        sys.exit(1)
