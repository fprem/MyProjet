"""Find the files in a project that are worth analysing."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

CODE_EXTENSIONS = {
    ".py", ".js", ".jsx", ".ts", ".tsx", ".java", ".kt", ".kts", ".go", ".rs",
    ".c", ".h", ".cc", ".cpp", ".hpp", ".cs", ".rb", ".php", ".swift", ".dart",
    ".scala", ".sh", ".bash", ".ps1", ".sql", ".r", ".lua", ".m", ".vue",
    ".svelte", ".html", ".css", ".scss", ".yaml", ".yml", ".toml", ".json",
    ".xml", ".gradle",
}
TEXT_EXTENSIONS = {".md", ".rst", ".txt", ".adoc", ".org"}
IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp", ".svg"}

SKIPPED_DIRS = {
    ".git", "node_modules", "vendor", "venv", ".venv", "__pycache__", "dist",
    "build", ".dart_tool", ".gradle", ".idea", ".tox", "target", ".next",
}
SKIPPED_FILES = {
    "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "poetry.lock",
    "Cargo.lock", "pubspec.lock", "composer.lock", "Gemfile.lock", "uv.lock",
}

DEFAULT_MAX_BYTES = 512 * 1024


@dataclass(frozen=True)
class ProjectFile:
    path: str  # relative to the project root, with "/" separators
    kind: str  # "code", "text" or "image"


def kind_of(path: Path) -> str | None:
    suffix = path.suffix.lower()
    if suffix in CODE_EXTENSIONS:
        return "code"
    if suffix in TEXT_EXTENSIONS:
        return "text"
    if suffix in IMAGE_EXTENSIONS:
        return "image"
    return None


def collect_files(root: Path, max_bytes: int = DEFAULT_MAX_BYTES) -> list[ProjectFile]:
    found = []
    for path in root.rglob("*"):
        rel = path.relative_to(root)
        if any(part in SKIPPED_DIRS for part in rel.parts[:-1]):
            continue
        if not path.is_file() or path.is_symlink() or path.name in SKIPPED_FILES:
            continue
        kind = kind_of(path)
        if kind is None or path.stat().st_size > max_bytes:
            continue
        found.append(ProjectFile(rel.as_posix(), kind))
    return sorted(found, key=lambda f: f.path)
