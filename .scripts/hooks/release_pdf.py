#!/usr/bin/env python3
# template:sync
"""Collect compiled PDF artifacts, render release notes, and publish latest release."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import quote
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

EXPECTED_WORKFLOWS = (
    ".github/workflows/latex-pdf.yml",
    ".github/workflows/pandoc-pdf.yml",
)


def _write_output(key: str, value: str) -> None:
    output_path = os.environ.get("GITHUB_OUTPUT")
    if output_path:
        with open(output_path, "a", encoding="utf-8") as fh:
            fh.write(f"{key}={value}\n")


def _cmd_collect() -> int:
    repo = os.environ["GITHUB_REPOSITORY"]
    sha = os.environ["TARGET_SHA"]
    trigger_id = os.environ.get("TRIGGER_ID", "")
    trigger_path = os.environ.get("TRIGGER_PATH", "")
    trigger_conclusion = os.environ.get("TRIGGER_CONCLUSION", "")

    expected = [wf for wf in EXPECTED_WORKFLOWS if Path(wf).is_file()]
    if not expected:
        print("Nenhum workflow de compilação PDF encontrado.")
        _write_output("ready", "false")
        return 0

    raw = subprocess.check_output(
        ["gh", "api", f"repos/{repo}/actions/runs?head_sha={sha}&per_page=100"],
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    latest_by_path: dict[str, dict[str, object]] = {}
    for run in json.loads(raw).get("workflow_runs", []):
        if run.get("event") == "pull_request":
            continue
        path = str(run.get("path", ""))
        if path in expected and path not in latest_by_path:
            latest_by_path[path] = run

    if trigger_id and trigger_path in expected:
        entry = latest_by_path.get(trigger_path, {"id": int(trigger_id), "path": trigger_path})
        entry["status"] = "completed"
        entry["conclusion"] = trigger_conclusion or "success"
        latest_by_path[trigger_path] = entry

    run_ids: list[str] = []
    for wf in expected:
        run = latest_by_path.get(wf)
        if not run or run.get("status") != "completed":
            print(f"Aguardando conclusão de {wf} para o commit {sha}...")
            _write_output("ready", "false")
            return 0
        if run.get("conclusion") != "success":
            print(f"Pipeline {wf} falhou com status: {run.get('conclusion')}", file=sys.stderr)
            return 1
        run_ids.append(str(run["id"]))

    dist_dir, tmp_dir = Path("dist"), Path("dist_tmp")
    dist_dir.mkdir(parents=True, exist_ok=True)
    seen: dict[str, Path] = {}
    for rid in run_ids:
        if tmp_dir.exists():
            shutil.rmtree(tmp_dir)
        tmp_dir.mkdir(parents=True, exist_ok=True)
        subprocess.run(["gh", "run", "download", rid, "--pattern", "pdf-*", "--dir", str(tmp_dir)], check=True)
        for pdf in sorted(tmp_dir.rglob("*.pdf")):
            if pdf.name in seen:
                print(f"Aviso: PDF duplicado sobrescrito ({pdf.name}): {pdf} vs {seen[pdf.name]}", file=sys.stderr)
            seen[pdf.name] = pdf
            shutil.copy2(pdf, dist_dir / pdf.name)

    if tmp_dir.exists():
        shutil.rmtree(tmp_dir)
    pdfs = sorted(dist_dir.glob("*.pdf"))
    if not pdfs:
        print("Erro: Nenhum PDF baixado em dist/.", file=sys.stderr)
        return 1
    print(f"Coletados {len(pdfs)} PDF(s) em dist/.")
    _write_output("ready", "true")
    return 0


def _collect_release_map(dist_pdfs: set[str]) -> list[tuple[str, str]]:
    makefile = Path("Makefile")
    if not makefile.is_file():
        return []
    txt = makefile.read_text(encoding="utf-8", errors="ignore")
    if not any(line.startswith("release-map:") for line in txt.splitlines()):
        return []
    out = subprocess.check_output(
        ["make", "-s", "release-map"],
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    entries: list[tuple[str, str]] = []
    for raw_line in out.splitlines():
        if "\t" not in raw_line:
            continue
        src_path, pdf_name = [part.strip() for part in raw_line.split("\t", 1)]
        if pdf_name in dist_pdfs:
            entries.append((src_path.removeprefix("./"), pdf_name))
    return entries


def _resolve_tz(tz_name: str):
    """Resolve ``tz_name`` via ``ZoneInfo``, falling back to UTC if tzdata is absent."""
    try:
        return ZoneInfo(tz_name), tz_name
    except (ZoneInfoNotFoundError, KeyError, ValueError):
        return timezone.utc, "UTC"


def _pdf_link(base_url: str, pdf_name: str, emoji: str) -> str:
    """Format a Markdown download bullet with a URL-quoted PDF filename."""
    return f"- {emoji} [`{pdf_name}`]({base_url}/{quote(pdf_name)})"


def _cmd_notes() -> int:
    repo = os.environ["GITHUB_REPOSITORY"]
    sha = os.environ["TARGET_SHA"]
    tz_name = os.environ.get("RELEASE_TZ", "America/Sao_Paulo")
    heading = os.environ.get("RELEASE_HEADING", "# 📚 Biblioteca de Documentos Compilados")
    description = os.environ.get("RELEASE_DESCRIPTION", "Artefatos em PDF compilados e publicados automaticamente pelo pipeline de CI/CD.")
    cta = os.environ.get("RELEASE_CTA", "Clique em qualquer documento abaixo para download direto:")
    total_label = os.environ.get("RELEASE_TOTAL_LABEL", "Total de Documentos")
    section_heading = os.environ.get("RELEASE_SECTION_HEADING", "## 📦 Arquivos Disponíveis para Download")
    default_bucket = os.environ.get("RELEASE_DEFAULT_BUCKET", "Documentos")
    emoji = os.environ.get("RELEASE_EMOJI", "📄")
    tz_obj, resolved_tz = _resolve_tz(tz_name)
    tz_label = os.environ.get(
        "RELEASE_TZ_LABEL",
        "Horário de Brasília" if resolved_tz == "America/Sao_Paulo" else resolved_tz,
    )
    now_str = datetime.now(tz_obj).strftime("%d/%m/%Y %H:%M")

    dist_pdfs = {p.name for p in Path("dist").glob("*.pdf")}
    mapped = _collect_release_map(dist_pdfs)
    base_url = f"https://github.com/{repo}/releases/download/latest"
    lines = [
        heading, "", description, cta, "",
        f"- **Repositório:** `{repo}`",
        f"- **Commit:** `{sha}`",
        f"- **Data de Geração:** `{now_str} ({tz_label})`",
        f"- **{total_label}:** `{len(dist_pdfs)} PDF(s)`",
        "", "---", "", section_heading, "",
    ]

    if mapped:
        tree: dict[str, dict[str, list[str]]] = defaultdict(lambda: defaultdict(list))
        direct: dict[str, list[str]] = defaultdict(list)
        mapped_names: set[str] = set()
        for src_clean, pdf_name in sorted(mapped):
            mapped_names.add(pdf_name)
            parts = [p for p in src_clean.split("/") if p]
            if len(parts) >= 3:
                tree[parts[0]]["/".join(parts[1:-1])].append(pdf_name)
            elif len(parts) == 2:
                direct[parts[0]].append(pdf_name)
            else:
                direct[default_bucket].append(pdf_name)
        for pdf_name in sorted(dist_pdfs - mapped_names):
            direct["Outros"].append(pdf_name)
        for top in sorted(set(tree) | set(direct), key=str.lower):
            title_top = top if any(c.isupper() for c in top) else top.capitalize()
            lines.extend([f"### 📂 {title_top}", ""])
            for pdf_name in sorted(set(direct.get(top, []))):
                lines.append(_pdf_link(base_url, pdf_name, emoji))
            for sub in sorted(tree.get(top, {})):
                lines.append(f"- **{sub}/**")
                for pdf_name in sorted(set(tree[top][sub])):
                    lines.append("  " + _pdf_link(base_url, pdf_name, emoji))
            lines.append("")
    else:
        for pdf_name in sorted(dist_pdfs):
            lines.append(_pdf_link(base_url, pdf_name, emoji))
        lines.append("")

    Path("release_note.md").write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")
    return 0


def _cmd_publish() -> int:
    title, target_sha = os.environ["RELEASE_TITLE"], os.environ["TARGET_SHA"]
    pdfs = sorted(str(p) for p in Path("dist").glob("*.pdf"))
    if not pdfs:
        print("Erro: Nenhum PDF em dist/ para publicar.", file=sys.stderr)
        return 1
    exists = subprocess.run(
        ["gh", "release", "view", "latest"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    ).returncode == 0
    if exists:
        subprocess.run(
            ["gh", "release", "upload", "latest", *pdfs, "--clobber"],
            check=True,
        )
        subprocess.run(
            [
                "gh", "release", "edit", "latest",
                "--title", title,
                "--notes-file", "release_note.md",
                "--target", target_sha,
            ],
            check=True,
        )
    else:
        subprocess.run(
            [
                "gh", "release", "create", "latest",
                "--title", title,
                "--notes-file", "release_note.md",
                "--target", target_sha,
                *pdfs,
            ],
            check=True,
        )
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="PDF release pipeline helper.")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("collect", help="Verify PDF build workflows and download artifacts.")
    sub.add_parser("notes", help="Generate release_note.md from dist/ and Makefile release-map.")
    sub.add_parser("publish", help="Recreate the latest GitHub release with collected PDFs.")
    args = parser.parse_args(argv)
    return {"collect": _cmd_collect, "notes": _cmd_notes, "publish": _cmd_publish}[args.command]()


if __name__ == "__main__":
    raise SystemExit(main())
