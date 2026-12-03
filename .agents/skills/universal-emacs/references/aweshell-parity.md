# 🐚 Governança de Paridade: Universal Shell & Aweshell

Este documento estabelece as diretrizes canônicas para manter a simetria funcional, estética e ergonômica entre o **Universal Shell** (`Shell/`) e o módulo **Aweshell** (`Editor/Emacs/usr/local/aweshell/`).

---

## 🧭 O Papel do Aweshell no Ecossistema

O **Aweshell** não é um emulador de terminal desacoplado. Ele é o embaixador e runtime do Universal Shell operando dentro do runtime Emacs Lisp (Eshell) em Linux, FreeBSD, OpenBSD, NetBSD, macOS e Windows.

---

## 🏛️ Invariantes de Simetria

1. **Paridade de Temas de Prompt (`Git` + `Got` + `MSYS2`):**
    - O Aweshell implementa nativamente os 3 layouts canônicos do shell (`aweshell/theme-multi`, `aweshell/theme-pill`, `aweshell/theme-micro`) com fallback Raw TTY.
    - A detecção de VCS cobre repositórios Git (`.git`) e worktrees Game of Trees (`.got/head-ref` + `got status`), além de exibir `MSYSTEM` quando ativo no Windows/MSYS2.
    - Qualquer refinamento tipográfico ou cromático em `Shell/theme/` deve ser refletido em `aweshell-theme.el`.

2. **Ponte Multiplataforma (`UNIX` + `Windows`):**
    - No Linux e FreeBSD, funções declaradas no Eshell carregam dinamicamente `$SHELL_REPO_DIR/shell.sh` (e `$VAULT_DIR/vault.sh` quando aplicável), despachando comandos de consulta inline no buffer e fluxos interativos/`sudo`/`doas` via `eat`/`vterm`/`ansi-term`.
    - No Windows (`windows-nt`), o Aweshell despacha via `pwsh` (fallback `powershell`) carregando `target/windows/powershell/profile.ps1` (e `vault.ps1`), abrindo comandos visuais via `conhost.exe --feature pty` (`eat`).
    - Comandos cobertos: `upall`, `upstp`/`setup`, `upsh`, `uprc`, `uped`, `upvt`, `upagy`, `upext`, `upmodes`, `upsys`, `cleansys`, `upgit`, `psgit`, `resh`, `bsh`, `cleancache`, `vault-*`, `runtime`/`rt`, `agy-*`.

3. **Paridade VCS (`Git` & `Got`):**
    - `eshell-command-aliases-list` não deve sombrear dispatchers `eshell/*`.
    - `vs`/`gs`/`vcs-status`, `vd`/`gd`/`vcs-diff`, `glog`/`vcs-log`, `gcm`/`vcs-commit`, `gl`/`vcs-pull`, `gp`/`vcs-push`, `gbr`/`vcs-branch`, `gsw`/`vcs-switch`, `vcs-add`, `grev`/`vcs-revert`, `got-init` e atalhos `tog` (`tg`, `tgl`, `tgd`, `tgb`, `tgt`) operam com simetria total.

4. **Ergonomia Híbrida Lisp/Buffers & Splicing Seguro:**
    - `e <arquivo>`, `ee <arquivo>`, `d`/`dired`, `o`/`open` respeitam os paradigmas do Emacs.
    - Aliases do Eshell utilizam `$@*` (splicing) em vez de `$*`.
