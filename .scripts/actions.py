#!/usr/bin/env python3
# template:sync
# ----------------------------------------------------------------
# Utility: Generic GitHub Actions CLI Orchestrator & Auditor
# ----------------------------------------------------------------

"""Generic multi-repo GitHub Actions summary, audit, log, rerun and cancel tool."""

import json
import os
import re
import shutil
import subprocess
import sys

OS_PRIORITY = {
    "Linux": 1,
    "FreeBSD": 2,
    "OpenBSD": 3,
    "NetBSD": 4,
    "illumos": 5,
    "macOS": 6,
    "Windows": 7,
}

ACTIVE_STATUSES = {"in_progress", "queued", "waiting", "requested", "pending"}
FAILED_CONCLUSIONS = {"failure", "cancelled", "timed_out", "startup_failure", "action_required"}

SIGNAL_RE = re.compile(
    r"(\b\d+(?:\.\d+)?\s*(?:ms|s)\b|"
    r"\b(?:PASS|FAIL|WARN|ERROR|OK|APROVADO|REPROVADO|ULTRA)\b|"
    r"tests?\s+(?:passed|failed)|Benchmark|Summary|Resumo)",
    re.IGNORECASE,
)

NOISE_RE = re.compile(
    r"(cache\.restoreCache|Skip cache|apt|Failed to fetch|"
    r"qemu-system|ipxe-qemu|warning: terminate|##\[(?:group|endgroup)\])"
)


def run_gh(repo, *args):
    """Execute a gh CLI command inside a repository directory."""
    return subprocess.run(
        ["gh", *args],
        cwd=repo,
        capture_output=True,
        text=True,
        check=False,
    )


def sort_job_key(job):
    """Order known OS jobs consistently while keeping any custom job alphabetical."""
    name = job.get("name", "?")
    for os_name, rank in OS_PRIORITY.items():
        if os_name in name:
            return (rank, name)
    return (99, name)


def status_icon(status, conclusion):
    """Return a status glyph for a workflow run or job."""
    if status != "completed":
        return "⏳"
    if conclusion == "success":
        return "✅"
    if conclusion in FAILED_CONCLUSIONS:
        return "❌"
    if conclusion == "skipped":
        return "⏭️"
    return "❔"


def fetch_latest_runs(repo, limit=15):
    """Return the latest run per workflow name, sorted alphabetically."""
    proc = run_gh(
        repo,
        "run",
        "list",
        "--limit",
        str(limit),
        "--json",
        "databaseId,workflowName,status,conclusion,displayTitle",
    )
    if proc.returncode != 0:
        return None, proc.stderr.strip() or "gh run list failed"
    runs = json.loads(proc.stdout or "[]")
    latest = {}
    for item in runs:
        wf = item.get("workflowName") or "?"
        if wf not in latest or item["databaseId"] > latest[wf]["databaseId"]:
            latest[wf] = item
    return dict(sorted(latest.items())), None


def cmd_summary(repos):
    """Print a concise one-line-per-workflow summary for each repository."""
    for repo in repos:
        if len(repos) > 1:
            print(f"\n=== {repo} ===")
        latest, err = fetch_latest_runs(repo)
        if err:
            print(f"  [ERRO gh] {err}")
            continue
        if not latest:
            print("  (nenhum workflow run encontrado)")
            continue
        for wf, run in latest.items():
            st = run.get("status", "?")
            conc = run.get("conclusion") or st
            icon = status_icon(st, conc)
            rid = run["databaseId"]
            title = run.get("displayTitle", "")
            print(f"  {icon} [{wf}] #{rid} | {st}/{conc} | {title}")
    return 0


def cmd_audit(repos):
    """Print structured per-job status, failure tails and generic test signals."""
    failed_jobs = 0
    active_jobs = 0
    for repo in repos:
        print(f"\n==================== {repo} ====================")
        latest, err = fetch_latest_runs(repo)
        if err:
            print(f"  [ERRO gh] {err}")
            continue
        if not latest:
            print("  (nenhum workflow run encontrado)")
            continue
        for wf, run in latest.items():
            rid = str(run["databaseId"])
            st = run.get("status", "?")
            conc = run.get("conclusion") or "running"
            title = run.get("displayTitle", "")
            print(f"\n  [{wf}] run {rid} | status={st} | conclusion={conc} | {title}")
            jp = run_gh(repo, "run", "view", rid, "--json", "jobs")
            if jp.returncode != 0 or not jp.stdout.strip():
                continue
            jobs = sorted(json.loads(jp.stdout).get("jobs", []), key=sort_job_key)
            for job in jobs:
                jname = job.get("name", "?")
                jst = job.get("status", "?")
                jconc = job.get("conclusion") or "running"
                jid = str(job["databaseId"])
                t_start = (job.get("startedAt") or "")[11:19]
                t_end = (job.get("completedAt") or "")[11:19]
                icon = status_icon(jst, jconc)
                print(f"    {icon} {jname:<28} | {jst}/{jconc} | {t_start} -> {t_end}")
                if jst != "completed":
                    active_jobs += 1
                elif jconc in FAILED_CONCLUSIONS:
                    failed_jobs += 1
                    fl = run_gh(repo, "run", "view", "--job", jid, "--log-failed").stdout
                    tail = [ln for ln in fl.splitlines() if ln.strip()][-35:]
                    if tail:
                        print("       [LOG FAILED - ultimas 35 linhas]")
                        for ln in tail:
                            print("         " + ln)
                elif jconc == "success":
                    jl = run_gh(repo, "run", "view", "--job", jid, "--log").stdout
                    hits = [
                        ln
                        for ln in jl.splitlines()
                        if SIGNAL_RE.search(ln) and not NOISE_RE.search(ln)
                    ][-8:]
                    if hits:
                        print("       [SINAIS]")
                        for ln in hits:
                            print("         " + ln[-160:])
    print(
        f"\nResumo: {len(repos)} repo(s) | "
        f"{failed_jobs} job(s) com falha/cancelamento | "
        f"{active_jobs} job(s) em andamento"
    )
    return 0


def _emit_empty_log_fallback(repo, rid, flag, proc):
    """Print stderr, job statuses, steps and view annotations when gh logs are empty."""
    print(f"  [AVISO] {flag} sem saida (rc={proc.returncode}); exibindo diagnostico por job:")
    if proc.stderr and proc.stderr.strip():
        print(f"  [stderr] {proc.stderr.strip()}")
    jp = run_gh(repo, "run", "view", rid, "--json", "jobs")
    if jp.returncode == 0 and jp.stdout.strip():
        jobs = sorted(json.loads(jp.stdout).get("jobs", []), key=sort_job_key)
        for job in jobs:
            jname, jst = job.get("name", "?"), job.get("status", "?")
            jconc = job.get("conclusion") or jst
            jid = job.get("databaseId", "?")
            print(f"  {status_icon(jst, jconc)} {jname} ({jid}) | {jst}/{jconc}")
            if jconc not in ("success", "skipped"):
                steps = [
                    s for s in (job.get("steps") or [])
                    if (s.get("conclusion") or s.get("status") or "") not in ("success", "skipped")
                ]
                for step in steps:
                    sc = step.get("conclusion") or step.get("status") or "?"
                    print(f"    - [{sc}] {step.get('name', '?')}")
                if not steps:
                    print("    - (sem steps executados; possivel cancelamento antes de adquirir runner)")
    vp = run_gh(repo, "run", "view", rid)
    if vp.stdout and vp.stdout.strip():
        print("  [gh run view]")
        sys.stdout.write(vp.stdout.rstrip() + "\n")


def cmd_logs(repos, all_logs=False):
    """Stream failed-only or full logs, falling back to job details when empty."""
    flag = "--log" if all_logs else "--log-failed"
    for repo in repos:
        if len(repos) > 1:
            print(f"\n==================== {repo} ====================")
        latest, err = fetch_latest_runs(repo)
        if err:
            print(f"  [ERRO gh] {err}")
            continue
        for wf, run in latest.items():
            conc = run.get("conclusion") or ""
            if not all_logs and conc not in FAILED_CONCLUSIONS:
                continue
            rid = str(run["databaseId"])
            print(f"\n--- [{repo}] [{wf}] run {rid} ({flag}) ---")
            proc = run_gh(repo, "run", "view", rid, flag)
            if proc.stdout and proc.stdout.strip():
                sys.stdout.write(proc.stdout.rstrip("\n") + "\n")
                if proc.returncode != 0 and proc.stderr:
                    sys.stderr.write(proc.stderr)
            else:
                _emit_empty_log_fallback(repo, rid, flag, proc)
    return 0


def cmd_rerun(repos):
    """Rerun only failed or cancelled jobs from the latest run of each workflow."""
    for repo in repos:
        latest, err = fetch_latest_runs(repo)
        if err:
            print(f"  [ERRO gh] {repo}: {err}")
            continue
        for wf, run in latest.items():
            conc = run.get("conclusion") or ""
            if conc not in FAILED_CONCLUSIONS:
                continue
            rid = str(run["databaseId"])
            proc = run_gh(repo, "run", "rerun", rid, "--failed")
            msg = proc.stdout.strip() or proc.stderr.strip() or "requested"
            print(f"  [{repo}] [{wf}] rerun #{rid}: {msg}")
    return 0


def cmd_cancel(repos):
    """Cancel all active (in_progress, queued, waiting, pending) workflow runs."""
    cancelled = 0
    for repo in repos:
        proc = run_gh(
            repo,
            "run",
            "list",
            "--limit",
            "20",
            "--json",
            "databaseId,workflowName,status,displayTitle",
        )
        if proc.returncode != 0:
            print(f"  [ERRO gh] {repo}: {proc.stderr.strip()}")
            continue
        runs = json.loads(proc.stdout or "[]")
        for run in runs:
            st = run.get("status", "")
            if st not in ACTIVE_STATUSES:
                continue
            rid = str(run["databaseId"])
            wf = run.get("workflowName", "?")
            res = run_gh(repo, "run", "cancel", rid)
            msg = res.stdout.strip() or res.stderr.strip() or "cancelled"
            print(f"  🛑 [{repo}] [{wf}] cancel #{rid} (was {st}): {msg}")
            cancelled += 1
    print(f"\nCancelamento concluído: {cancelled} run(s) interrompido(s).")
    return 0


def main():
    """Parse CLI arguments and dispatch the requested GitHub Actions command."""
    if len(sys.argv) < 2:
        print("Uso: actions.py <summary|audit|logs-failed|logs-all|rerun|cancel> [repo ...]")
        return 1
    if not shutil.which("gh"):
        print("Erro: GitHub CLI (gh) não encontrado.", file=sys.stderr)
        return 1

    action = sys.argv[1]
    candidates = sys.argv[2:] or ["."]
    repos = [r for r in candidates if os.path.exists(os.path.join(r, ".git"))]
    if not repos:
        print("Aviso: nenhum repositório Git válido encontrado nos alvos informados.")
        return 0

    dispatch = {
        "summary": cmd_summary,
        "audit": cmd_audit,
        "logs-failed": lambda rs: cmd_logs(rs, all_logs=False),
        "logs-all": lambda rs: cmd_logs(rs, all_logs=True),
        "rerun": cmd_rerun,
        "cancel": cmd_cancel,
    }
    handler = dispatch.get(action)
    if handler is None:
        print(f"Erro: ação desconhecida '{action}'.", file=sys.stderr)
        return 1
    return handler(repos)


if __name__ == "__main__":
    sys.exit(main())
