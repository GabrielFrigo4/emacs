# Governança de Paridade: Universal Shell e Aweshell

Diretrizes canônicas para manter simetria funcional e visual entre o `Universal Shell` (`Shell/`) e o módulo `Aweshell` (`Editor/Emacs/usr/local/aweshell/`).

## Papel do Aweshell

O `Aweshell` atua como embaixador do `Universal Shell` dentro do runtime Emacs Lisp (Eshell) em Linux, FreeBSD, OpenBSD, NetBSD, illumos, macOS e Windows.

## Invariantes de Simetria

1. **Paridade de temas de prompt (`Git` + `Got` + `MSYS2`):**
    - Implementa os 4 layouts da matriz 2×2 do shell (`aweshell/theme-multi`, `aweshell/theme-multi-mini`, `aweshell/theme-single`, `aweshell/theme-single-mini`) com fallback raw TTY (`single` / `single-mini`).
    - A detecção de VCS cobre Git (`.git`) e Game of Trees (`.got/head-ref` + `got status`), além de exibir `MSYSTEM` no Windows/MSYS2.
    - Ajustes tipográficos ou cromáticos em `Shell/theme/` devem ser refletidos em `aweshell-theme.el`.

2. **Ponte multiplataforma (`UNIX` + `Windows`):**
    - Em UNIX, funções declaradas no Eshell carregam `${SHELL_REPO_DIR}/shell.sh` (e `${VAULT_DIR}/vault.sh` quando aplicável), despachando consultas inline e fluxos interativos/`sudo`/`doas` via `eat`/`vterm`/`ansi-term`.
    - No Windows (`windows-nt`), despacha via `pwsh` carregando `target/windows/powershell/profile.ps1` (e `vault.ps1`), abrindo comandos visuais via `conhost.exe --feature pty` (`eat`).
    - Comandos cobertos: `upall`, `upstp`/`setup`/`setup-run`, `upsh`, `uprc`, `uped`, `upvt`, `upagy`, `upext`, `upmodes`, `upsys`, `cleansys`, `upgit`, `psgit`, `resh`, `bsh`, `cleancache`, `make-archive`/`mkar`/`mk*`, `extract-archive`/`extract`/`x`, `upwf`, `upnet`, `net-switch`, `pf-*`, `mount-device`/`umount-device`, `vault-*`, `runtime`/`rt`, `agy-*`, `linux-compat`, `fb`/`lx`/`ob`/`nb`/`ix`, `lt`/`lr`/`lar`/`llr`.

3. **Paridade VCS (`Git` e `Got`):**
    - `eshell-command-aliases-list` não deve sombrear dispatchers `eshell/*`.
    - `vs`/`gs`/`vcs-status`, `vd`/`gd`/`vcs-diff`, `glog`/`vcs-log`, `gcm`/`vcs-commit`, `gl`/`vcs-pull`, `gp`/`vcs-push`, `gbr`/`vcs-branch`, `gsw`/`vcs-switch`, `vcs-add`, `grev`/`vcs-revert`, `got-init` e atalhos `tog` (`tg`, `tgl`, `tgd`, `tgb`, `tgt`) operam em simetria.

4. **Paridade de distribuições (`--distro`) e catálogo de 19 SOs:**
    - `aweshell-completions.el` espelha integralmente `Shell/.scripts/gen-completions.py` (`aweshell-universal-flag-values-alist`), incluindo:
        - VMs (`linux`/`lx`, `freebsd`/`fb`, `openbsd`/`ob`, `netbsd`/`nb`, `illumos`/`ix`, `windows-vm`/`wn`, `macos-vm`/`mx`, `android`/`ad`, `virt`): `debian`, `rocky`, `alpine`, `arch` (systemd), `artix` (OpenRC, sem systemd).
        - Containers (`freebsd-container`/`fbc`, `linux-container`/`lxc`, `illumos-container`/`ixc`, `container`/`cntr`): `debian`, `rocky`, `devuan`, `alpine`, `arch` (systemd), `artix` (OpenRC, sem systemd).
    - `etc/tools/remote.el` descobre dinamicamente VMs, Jails Bastille/Linuxulator (`devuan`, `artix`, `alpine`), containers Incus, zonas illumos LX-Linux e distros WSL (`Arch`, `Artix`, `Fedora`, etc.).
    - `.scripts/_ui.py` (`OS_ICONS`) cobre todos os 19 SOs do PolyCTF e aliases associados: `fedora`, `debian`, `ubuntu`, `rocky`, `alma`/`almalinux`, `oraclelinux`/`ol`/`oracle`, `amazonlinux`/`amzn`/`amazon`, `azurelinux`/`mariner`, `flatcar`, `talos`, `alpine`, `void`, `devuan`, `arch`, `artix`, `nixos`, `gentoo`, `opensuse`/`sles`, `freebsd`.

5. **Ergonomia Lisp/buffers e splicing seguro:**
    - `e <arquivo>`, `ee <arquivo>`, `d`/`dired`, `o`/`open` seguem os paradigmas do Emacs.
    - Aliases do Eshell usam `$@*` (splicing) em vez de `$*`.
