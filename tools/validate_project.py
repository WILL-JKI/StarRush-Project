#!/usr/bin/env python3
"""Validação estrutural e headless do StarRush, sem dependências externas.

Uso:
    python3 tools/validate_project.py [--skip-godot] [--godot /caminho/Godot]

O binário também pode vir da variável de ambiente GODOT_BIN. Quando nenhum
binário é informado e ele não está no PATH, a parte estrutural ainda roda e a
parte do Godot é relatada como pulada; no CI, GODOT_BIN é obrigatório pelo
workflow.
"""

from __future__ import annotations

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]
EXPECTED_VERSION = "0.2.0-alpha"
EXPECTED_NUMERIC_VERSION = "0.2.0.0"
MAIN_SCENES = (
    "res://arenas/main_menu.tscn",
    "res://arenas/debug_hub.tscn",
    "res://arenas/boss_arena.tscn",
    "res://arenas/natural_plains.tscn",
    "res://arenas/arena.tscn",
)
REQUIRED_FILES = (
    "project.godot",
    "export_presets.cfg",
    "icon.svg",
    "README.md",
    "CHANGELOG.md",
    "CONTRIBUTING.md",
    ".github/workflows/validate.yml",
    ".github/workflows/export.yml",
    "core/localization.gd",
    "core/localization_catalog.gd",
)


def read_text(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def require(condition: bool, message: str, errors: list[str]) -> None:
    if not condition:
        errors.append(message)


def validate_structure() -> list[str]:
    errors: list[str] = []

    for relative in REQUIRED_FILES:
        require((ROOT / relative).is_file(), f"arquivo obrigatório ausente: {relative}", errors)
    if errors:
        return errors

    project = read_text("project.godot")
    require('config/name="StarRush"' in project, "project.godot: nome não é StarRush", errors)
    require(
        f'config/version="{EXPECTED_VERSION}"' in project,
        f"project.godot: versão esperada {EXPECTED_VERSION}",
        errors,
    )
    require('config/description="' in project, "project.godot: descrição ausente", errors)
    require('config/icon="res://icon.svg"' in project, "project.godot: ícone ausente", errors)
    require('"4.8"' in project, "project.godot: feature 4.8 ausente", errors)
    require(
        'run/main_scene="res://arenas/main_menu.tscn"' in project,
        "project.godot: cena principal inesperada",
        errors,
    )

    presets = read_text("export_presets.cfg")
    for preset_name, platform, output in (
        ("Windows Desktop", "Windows Desktop", "build/windows/StarRush.exe"),
        ("Linux", "Linux", "build/linux/StarRush.x86_64"),
    ):
        require(f'name="{preset_name}"' in presets, f"preset ausente: {preset_name}", errors)
        require(f'platform="{platform}"' in presets, f"plataforma ausente: {platform}", errors)
        require(f'export_path="{output}"' in presets, f"saída ausente: {output}", errors)
    require(presets.count('binary_format/architecture="x86_64"') == 2, "presets: arquitetura x86_64 nos dois", errors)
    require(presets.count("binary_format/embed_pck=true") == 2, "presets: PCK embutido nos dois", errors)
    require(
        presets.count(f'application/file_version="{EXPECTED_NUMERIC_VERSION}"') == 2,
        "presets: file_version divergente",
        errors,
    )
    require(
        presets.count(f'application/product_version="{EXPECTED_NUMERIC_VERSION}"') == 2,
        "presets: product_version divergente",
        errors,
    )
    require(presets.count('application/product_name="StarRush"') == 2, "presets: product_name divergente", errors)
    require(presets.count('application/icon="res://icon.svg"') == 2, "presets: ícone divergente", errors)
    for excluded in (".github/*", "tools/*", "tests/*", "smoke/*", "characters/tsuba/source/*", "addons/*"):
        require(presets.count(excluded) == 2, f"presets: exclusão ausente nos dois: {excluded}", errors)

    changelog = read_text("CHANGELOG.md")
    require(f"[{EXPECTED_VERSION}]" in changelog, "CHANGELOG.md: seção da versão atual ausente", errors)

    validate_workflow = read_text(".github/workflows/validate.yml")
    export_workflow = read_text(".github/workflows/export.yml")
    for label, workflow in (("validate.yml", validate_workflow), ("export.yml", export_workflow)):
        require("\t" not in workflow, f"{label}: YAML não pode conter tabulação", errors)
        require('GODOT_RELEASE: "4.8-stable"' in workflow, f"{label}: Godot 4.8 não fixado", errors)
        require("actions/checkout@v4" in workflow, f"{label}: checkout não fixado", errors)
        require("actions/cache@v4" in workflow, f"{label}: cache ausente", errors)
        require("tools/validate_project.py" in workflow, f"{label}: validação local não executada", errors)
    require("workflow_dispatch:" in export_workflow, "export.yml: disparo manual ausente", errors)
    require("actions/upload-artifact@v4" in export_workflow, "export.yml: upload de artefatos ausente", errors)
    require("export_templates" in export_workflow, "export.yml: templates não instalados", errors)

    require(
        'Localization="*res://core/localization.gd"' in project,
        "project.godot: autoload Localization ausente",
        errors,
    )
    settings = read_text("core/game_settings.gd")
    require('"language_mode": "auto"' in settings, "game_settings.gd: language_mode padrão ausente", errors)
    require(
        '"camera_mode_preference": "third_person"' in settings,
        "game_settings.gd: terceira pessoa deve continuar o padrão",
        errors,
    )
    require('"id": "toggle_camera"' in settings, "game_settings.gd: toggle_camera não remapeável", errors)
    require("toggle_camera={" in project, "project.godot: ação toggle_camera ausente", errors)
    localization_catalog = read_text("core/localization_catalog.gd")
    keyed = re.findall(r'"([a-z][a-z0-9_.]+)": \{"pt":', localization_catalog)
    require(len(keyed) >= 5, "localization_catalog.gd: poucas chaves estáveis", errors)
    for key in keyed:
        pattern = rf'"{re.escape(key)}": \{{"pt": "(?:[^"\\]|\\.)*", "en": "(?:[^"\\]|\\.)*"\}}'
        require(re.search(pattern, localization_catalog) is not None, f"localization_catalog.gd: chave sem pt/en: {key}", errors)
    require("const SOURCE_EN" in localization_catalog, "localization_catalog.gd: SOURCE_EN ausente", errors)

    menu = read_text("arenas/main_menu.gd")
    require(
        'ProjectSettings.get_setting("application/config/version"' in menu,
        "main_menu.gd: versão do projeto não é exibida",
        errors,
    )
    hub = read_text("arenas/debug_hub.gd")
    require(
        'ProjectSettings.get_setting("application/config/version"' in hub,
        "debug_hub.gd: versão do projeto não é exibida",
        errors,
    )

    gitignore = read_text(".gitignore")
    for pattern in (".godot/", "build/", "*.log", "starrush_save.json", "starrush_settings.json"):
        require(pattern in gitignore, f".gitignore: padrão ausente: {pattern}", errors)

    return errors


def find_godot(explicit: str | None) -> str | None:
    candidates = [explicit, os.environ.get("GODOT_BIN"), shutil.which("godot"), shutil.which("Godot")]
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return candidate
    return None


def run_godot(godot: str, args: list[str], label: str, timeout: int = 180) -> list[str]:
    with tempfile.TemporaryDirectory(prefix="starrush-validate-") as temp_dir:
        log_path = Path(temp_dir) / "godot.log"
        command = [godot, "--headless", "--path", str(ROOT), "--log-file", str(log_path), *args]
        try:
            completed = subprocess.run(
                command,
                cwd=ROOT,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=timeout,
                check=False,
            )
        except subprocess.TimeoutExpired:
            return [f"{label}: timeout de {timeout}s"]
        output = completed.stdout or ""
        if log_path.is_file():
            output += "\n" + log_path.read_text(encoding="utf-8", errors="replace")
        errors: list[str] = []
        if completed.returncode != 0:
            errors.append(f"{label}: Godot saiu com código {completed.returncode}")
        for marker in ("ERROR:", "SCRIPT ERROR:"):
            if marker in output:
                excerpt = next((line.strip() for line in output.splitlines() if marker in line), marker)
                errors.append(f"{label}: {excerpt}")
        return errors


def validate_with_godot(godot: str) -> list[str]:
    errors: list[str] = []
    version = subprocess.run(
        [godot, "--version"], text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30, check=False
    )
    version_text = (version.stdout or "").strip()
    print(f"Godot: {version_text or 'versão desconhecida'} ({godot})")
    if not re.match(r"^4\.8(?:\.|\b)", version_text):
        errors.append(f"Godot esperado 4.8, encontrado: {version_text or 'desconhecido'}")
        return errors

    errors.extend(run_godot(godot, ["--import", "--quit-after", "3"], "import"))
    for scene in MAIN_SCENES:
        errors.extend(run_godot(godot, [scene, "--quit-after", "180"], f"cena {scene}"))
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skip-godot", action="store_true", help="valida somente a estrutura")
    parser.add_argument("--godot", help="caminho do executável Godot 4.8")
    args = parser.parse_args()

    errors = validate_structure()
    if errors:
        print("Falhas estruturais:")
        for error in errors:
            print(f"- {error}")
        return 1
    print("Estrutura, versão, presets e workflows: OK")

    if args.skip_godot:
        print("Godot: pulado por --skip-godot")
        return 0

    godot = find_godot(args.godot)
    if godot is None:
        print("Godot: binário não encontrado; import/cenas pulados (defina GODOT_BIN)")
        return 0

    errors = validate_with_godot(godot)
    if errors:
        print("Falhas no Godot:")
        for error in errors:
            print(f"- {error}")
        return 1
    print("Import e cenas principais headless: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
