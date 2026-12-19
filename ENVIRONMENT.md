# 🏛️ O Quarteto de Produtividade (Universal Environment Architecture)

> Manifesto unificado de arquitetura, governança e contratos de responsabilidade do ecossistema de produtividade pessoal de Gabriel Frigo.

---

## 🧭 Visão Geral & Filosofia

O ecossistema foi concebido para resolver de forma definitiva o atrito entre sistemas operacionais heterogêneos (**Linux**, **FreeBSD**, **OpenBSD**, **NetBSD**, **macOS**, **Windows**), garantindo que qualquer estação de trabalho possa ser provisionada, personalizada e operada em minutos com **simetria perfeita**, **desempenho instantâneo** e **segurança rigorosa**.

Em vez de um monólito caótico de dotfiles e scripts soltos, o ambiente é estruturado como uma federação de **4 repositórios complementares e desacoplados** — **O Quarteto de Produtividade** — acompanhados de uma **Suíte de Editores** autônomos:

```mermaid
flowchart TD
    subgraph QUARTET ["🏛️ O Quarteto de Infraestrutura"]
        SETUP["📦 1. Setup (Público)<br/>• Provisionamento Ativo de SO<br/>• Pacotes de Sistema, Drivers, Kernel<br/>• Jails, Containers (Incus/Podman)<br/>• Clone Soberano + bootstrap.sh (1 linha)"]
        SHELL["🐚 2. Shell (Público)<br/>• Motor Interativo de Terminal<br/>• Prompts Ultra-rápidos (&lt; 64ms)<br/>• Aliases e Funções de Linha de Comando<br/>• Targets de SO e Contextos"]
        VAULT["🔐 3. Vault (Privado)<br/>• Chaves SSH / PuTTY PPK<br/>• Segredos e Variáveis .env<br/>• Senhas Wi-Fi e Mapeamento de Hosts<br/>• Loaders Multi-Shell (sh, ps1, cmd, nu)"]
        PROFILE["🎨 4. Profile (Público)<br/>• Dotfiles Declarativos de Usuário<br/>• IDEs Modernas & Perfis de Terminal<br/>• Linters, Formatadores e Skills de IA"]
    end

    subgraph EDITORS ["📝 A Suíte de Editores (Autônomos & Reentrantes)"]
        EMACS["🔮 Emacs (emacs)<br/>• Elisp, Org-mode, Elpaca<br/>• EAF, IA e Autodetecção Oportunística"]
        HELIX["🧬 Helix (helix)<br/>• Rust, Modal Pós-Moderno<br/>• Tree-sitter & LSP Nativo"]
        NVIM["⚡ NeoVim (neovim)<br/>• Lua, Lazy, Mason, LSP<br/>• Kanagawa & FHS Modular"]
        VIM["📜 Vim (vim)<br/>• Vimscript, Vim-Plug<br/>• CodeDark & Onipresença UNIX"]
    end

    subgraph HOST ["💻 Sistema Operacional Host (Clean Host)"]
        KERN["⚙️ Kernel, Drivers & Rede"]
        GUI["🖥️ Desktop Wayland (GNOME / KDE)"]
        CLI["📟 Sessão Interativa de Terminal"]
        APPS["📝 IDEs, Editores & Ferramentas"]
    end

    SETUP -->|1. provisiona com privilégios| KERN
    SETUP -->|1. instala pacotes e base| GUI
    SHELL -->|2. energiza a sessão do terminal| CLI
    VAULT -->|3. injeta credenciais em silêncio| SHELL
    VAULT -->|3. provê chaves para ssh-agent| APPS
    VAULT -.->|tokens e chaves de IA| EMACS
    PROFILE -->|4. sincroniza dotfiles ($HOME)| APPS
    PROFILE -->|4. provê inteligência e skills| CLI
    EDITORS -->|editores residentes autônomos| APPS
```

---

## 🏛️ O Paradigma da Autonomia Reentrante & Sinergia Oportunística

O ecossistema adota dois axiomas fundamentais que governam a engenharia de todos os repositórios: **autonomia reentrante** e **precedência local sobre global**.

### 1. Dois Modos de Uso como Cidadãos de Primeira Classe

1. **A Realidade Descentralizada de Produção (Zero-Coupling / Standalone First):**
    - Em máquinas de produção, servidores remotos, contêineres e estações finais, **o repositório Environment NÃO é utilizado diretamente como runtime**.
    - Cada ferramenta vive e opera diretamente em seu caminho canônico XDG/Unix no sistema operacional:
        - **Shell:** `/usr/local/share/shell` (padrão de sistema) ou `~/.local/share/shell` / `~/.config/shell` (recomendado rootless)
        - **Profile:** `~/.config/profile` ou `~/.local/share/profile`
        - **Vault:** `~/.local/share/vault`, `~/.config/vault` ou `~/.vault` (ou `%USERPROFILE%\.vault`)
        - **GNU Emacs:** `~/.emacs.d`
        - **Helix:** `~/.config/helix`
        - **NeoVim:** `~/.config/nvim`
        - **Vim:** `~/.vim` (ou `~/vimfiles` no Windows)
    - **Zero Dependências Obrigatórias:** Nenhum repositório exige que outro esteja presente para funcionar com perfeição.
    - **Zero Ruído:** Não há mensagens de erro, alertas de "módulo ausente" ou avisos se os outros repositórios não existirem. A experiência isolada é cidadã de primeira classe.
2. **O Papel do Environment (Bancada de Desenvolvimento & Hub do Arquiteto):**
    - O **Environment** (`$WORKSPACE_DIR/Environment`, detectado dinamicamente a partir do hub de desenvolvimento ativo — sem caminho fixo) é **estritamente uma bancada de desenvolvimento e orquestração**. Ele **NÃO** deve ser referenciado diretamente por inicializadores de shell (`.bashrc`, `.zshrc`) ou dotfiles.
    - Ele centraliza os submódulos para que o desenvolvedor/arquiteto possa inspecionar e evoluir todo o ecossistema de forma unificada.
    - Serve para executar suítes globais de testes (`make test`), auditorias estáticas cruzadas (`make audit`), validação de formatação (`make lint-format`), normalização de banners (`make fix-banners`) e propagação da documentação canônica (`make sync-docs`).
    - O comando `make install` (ou `./environment.sh install`) é o ponto de entrada canônico para provisionar a máquina: ele clona cada repositório em suas localizações canônicas de sistema e dispara a sincronização a partir do clone soberano do Profile (`~/.local/share/profile/profile.sh sync`), garantindo zero acoplamento com a pasta de desenvolvimento.

### 2. O Axioma da Precedência Local sobre Global (Local > Global)

Inspirado no princípio UNIX da localidade e na 18ª Regra da Soberania do Usuário, **o escopo mais específico, intencional e local sempre tem precedência absoluta sobre o escopo mais genérico e global**:

```mermaid
flowchart TD
    CLI["1. Linha de Comando (Flags Explícitas: --context, --yes)"]
    ENV["2. Variáveis de Ambiente Explícitas ($SHELL_REPO_DIR, $PROFILE_DIR, $VAULT_DIR)"]
    PROJ["3. Contexto Local do Projeto (./.agents/skills, ./.git, ./Makefile)"]
    USER["4. Escopo do Usuário ($HOME / XDG: ~/.local/share, ~/.config, ~/.vault)"]
    SYS["5. Escopo Global do Sistema (/usr/local/share/shell, /etc)"]

    CLI -->|sobrepõe| ENV
    ENV -->|sobrepõe| PROJ
    PROJ -->|sobrepõe| USER
    USER -->|sobrepõe| SYS
```

- **Resolução em Scripts e Loaders:**
    1. Variável explícita de ambiente (`$SHELL_REPO_DIR`, `$PROFILE_DIR`, `$VAULT_DIR`).
    2. **Universal Shell:** `/usr/local/share/shell` (padrão de sistema) $\rightarrow$ `~/.local/share/shell` (recomendado rootless) $\rightarrow$ `~/.config/shell` $\rightarrow$ `~/.shell`.
    3. **Universal Profile:** `~/.local/share/profile` (XDG Data) $\rightarrow$ `~/.config/profile` (XDG Config) $\rightarrow$ `~/.profile` $\rightarrow$ `/usr/local/share/profile`.
    4. **Universal Vault:** `~/.local/share/vault` (XDG Data) $\rightarrow$ `~/.config/vault` (XDG Config) $\rightarrow$ `~/.vault` (caminhos globais `/usr/local/share/vault` são proibidos por segurança).
- **Resolução em Portable AI Skills & Agentes:**
    1. **Projeto Local (`<repo>/.agents/skills/`):** Máxima prioridade. Permite que um projeto defina runbooks e regras específicas que sobrescrevem qualquer padrão global sem poluir a máquina do usuário.
    2. **Usuário Global (`~/.gemini/config/skills/` via `Profile/agents/skills/`):** Habilidades perenes da estação de trabalho, compartilhadas entre projetos.
    3. **Built-in da IDE (`builtin/skills`):** Habilidades nativas de fábrica como fallback de último nível.

### 3. Sinergia Oportunística e Degradação Graciosa

Quando os repositórios coexistem no mesmo sistema, eles **detectam-se automaticamente e ativam capacidades adicionais em silêncio absoluto**:

- **Emacs ↔ Vault / IA:** Se o Emacs detectar o Vault em `~/.local/share/vault`, `~/.config/vault` ou `~/.vault` (ou credenciais em variáveis de ambiente), ativa automaticamente seus módulos de IA (`gptel`, `ellama`, `minuet`, `org-ai`). Se ausente, inicializa instantaneamente em modo limpo (< 50ms) sem erros.
- **Emacs ↔ EAF:** Se o Emacs estiver em modo gráfico com a pasta do EAF e `python3` disponíveis, ativa a integração. Caso contrário, opera normalmente em modo texto ou terminal sem falhas de D-Bus.
- **Shell ↔ Vault:** O Shell detecta silenciosamente o cofre e injeta chaves SSH (`vault-keys`/`vault-ssh-config`, deduplicadas por fingerprint com invalidação reativa via `ssh_keys_sig`) e variáveis. Se o cofre não for encontrado, roda normalmente em modo anônimo.
- **Profile ↔ Skills de IA:** O Profile cria um link simbólico unificado de diretório (`~/.gemini/config/skills -> Profile/agents/skills`). Qualquer nova skill adicionada ao repositório fica imediatamente disponível no IDE após um `git pull`, sem necessidade de novos links manuais.
- **Profile ↔ Editores de Texto:** O Profile **NÃO** gerencia nem cria links para editores de texto modais (`~/.emacs.d`, `~/.config/nvim`, etc.). Esses editores gerenciam-se a si mesmos em seus diretórios canônicos.
- **Shells Nativos Windows ↔ Auto-Cura de Perfis:** Quando o usuário executa `upsh` ou `resh` em qualquer dos shells nativos no Windows (PowerShell, NuShell, CMD), o atualizador detecta os diretórios de configuração dos demais e propaga atomicamente os perfis físicos em disco (`Documents\PowerShell`, `%APPDATA%\nushell`, `%LOCALAPPDATA%\clink`), garantindo auto-cura reentrante sem qualquer intervenção manual de cópia.
- **NuShell ↔ GitHub CLI & SSH:** O NuShell detecta dinamicamente o binário `gh.exe` (helper HTTPS) ao sincronizar repositórios privados como o Vault e também aciona a sincronização deduplicada de chaves SSH (`vault-keys` / `vault-ssh-config`) para operações diretas via SSH com `git` e `got`.

---

## 📋 Matriz de Papéis e Responsabilidades

### 🏛️ O Quarteto de Infraestrutura (Core)

| Repositório                                             | Visibilidade | Papel Central                                                                                                               | Escopo & Privilégios                                                 | Modelo de Instalação                                                                                 | Local Canônico                                                                          |
| :------------------------------------------------------ | :----------- | :-------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------- | :--------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------- |
| **[Setup](https://github.com/GabrielFrigo4/setup)**     | Público      | **1. O "COMO" (Sistema)**: Provisionamento de pacotes, drivers, containers, hypervisors e serviços base.                    | Nível SO / Privilegiado (`root` / `sudo` / `ELEVATE` / Admin)        | **Clone Soberano (`bootstrap.sh`)**: Bootstrap em 1 linha (`curl \| sh`) clona e dispara `setup.sh`. | `/usr/local/share/setup` (rootless: `~/.local/share/setup`) ou `/usr/local/share/setup` |
| **[Shell](https://github.com/GabrielFrigo4/shell)**     | Público      | **2. A "INTERAÇÃO" (Linha de Comando)**: Prompts instantâneos, aliases, cascading de editores e funções POSIX.              | Nível Shell / Sessão (disponível para todos os usuários e `root`)    | **Residente do Sistema**: Clonado e atualizado via `git pull` contínuo.                              | `/usr/local/share/shell` ou `~/.local/share/shell`                                      |
| **[Vault](https://github.com/GabrielFrigo4/vault)**     | **Privado**  | **3. O "SEGREDO" (Cofre Criptográfico)**: Chaves SSH/PuTTY, tokens de API, credenciais Wi-Fi e endpoints de hosts.          | Usuário Restrito (Permissões estritas `0700` e `0600`, zero-leakage) | **Residente Privado**: Clonado exclusivamente em máquinas autorizadas.                               | `~/.local/share/vault` ou `~/.vault`                                                    |
| **[Profile](https://github.com/GabrielFrigo4/profile)** | Público      | **4. O "O QUÊ" (Identidade)**: Dotfiles declarativos, editores, terminais, linters, links de sync e skills portáteis de IA. | Nível Usuário (`$HOME`, zero privilégios administrativos)            | **Residente Sincronizado**: Cloned no `$HOME`, sincronizado via links simbólicos (`ln -sf`).         | `~/.local/share/profile` ou `~/.profile`                                                |

### 📝 A Suíte de Editores (Tools)

| Repositório                                           | Visibilidade | Papel Central                                                                                                  | Linguagem & Motor       | Modelo de Operação / Instalação                          | Local Canônico                                     |
| :---------------------------------------------------- | :----------- | :------------------------------------------------------------------------------------------------------------- | :---------------------- | :------------------------------------------------------- | :------------------------------------------------- |
| **[Emacs](https://github.com/GabrielFrigo4/emacs)**   | Público      | **Ambiente Extensível Lisp**: Org-mode, Elpaca package manager, EAF, árvore sintática e IA.                    | Emacs Lisp (Elisp)      | Autônomo reentrante com autodetecção de EAF e Vault      | `~/.emacs.d`                                       |
| **[Helix](https://github.com/GabrielFrigo4/helix)**   | Público      | **Editor Modal Pós-Moderno**: Mapeamentos ergonômicos, seleção múltipla nativa, Tree-sitter e zero-plugin LSP. | TOML declarativo / Rust | Autônomo reentrante puro e zero-dependência              | `~/.config/helix`                                  |
| **[NeoVim](https://github.com/GabrielFrigo4/neovim)** | Público      | **Editor Modal Moderno**: Arquitetura modular FHS em Lua, Lazy.nvim, Mason LSP, Telescope e tema Kanagawa.     | Lua / Neovim runtime    | Autônomo reentrante com autoinstalação Lazy.nvim         | `~/.config/nvim`                                   |
| **[Vim](https://github.com/GabrielFrigo4/vim)**       | Público      | **Editor Clássico Resiliente**: Onipresença UNIX, Vim-Plug, syntax highlighting, CodeDark e fallback seguro.   | Vimscript puro          | Autônomo reentrante com fallback nativo sem dependências | `~/.vim` / `~/.vimrc` (ou `~/vimfiles` no Windows) |

---

## 🔄 Fluxo Canônico de Boot da Máquina (5 Etapas)

Ao inicializar uma nova máquina física, máquina virtual ou ambiente limpo, o ciclo de vida segue uma sequência estrita:

```mermaid
sequenceDiagram
    autonumber
    actor Dev as Desenvolvedor / Admin
    participant S as 📦 1. Setup (SO / Root)
    participant Sh as 🐚 2. Shell (Terminal)
    participant V as 🔐 3. Vault (Segredos)
    participant P as 🎨 4. Profile (Dotfiles / $HOME)
    participant Ed as 📝 5. Editores (Ferramentas)

    Dev->>S: 1. Executa bootstrap do Setup (curl | sh -> ~/.local/share/setup/setup.sh)
    Note over S: Instala pacotes, drivers, ZFS, Wayland e base de containers.
    Dev->>Sh: 2. Clona Shell em /usr/local/share/shell e instala (.zshrc / .bashrc)
    Note over Sh: Configura prompts, bibliotecas POSIX, aliases e detecção de SO.
    Dev->>V: 3. Clona Vault em ~/.local/share/vault (se ambiente autorizado)
    Note over V: Aplica vault-perms (0700/0600) e disponibiliza loaders.
    Dev->>P: 4. Clona Profile e executa sincronizador de dotfiles
    Note over P: Cria symlinks para formatadores, IDEs (Zed, VSCode), terminais e link unificado de skills de IA.
    Dev->>Ed: 5. Clona editores necessários (~/.emacs.d, ~/.config/nvim, etc.)
    Note over Ed: Editores operam de imediato e detectam Vault/EAF silenciosamente.
    Dev->>Sh: 6. Abre nova aba de terminal interativo
    Sh->>V: Detecta ~/.local/share/vault/vault.sh silenciosamente
    V-->>Sh: Injeta variáveis de ambiente e chaves SSH (ssh-agent) em silêncio absoluto
    Note over Sh: Prompt renderizado em menos de 64ms pronto para produção!
```

---

## ⚡ Comandos Canônicos de Ciclo de Vida & Atualização

Cada módulo possui seu próprio utilitário de atualização individual, garantindo total desacoplamento:

| Comando   | Alias                | Repositório Alvo          | Escopo & Comportamento                                                                                                                        |
| :-------- | :------------------- | :------------------------ | :-------------------------------------------------------------------------------------------------------------------------------------------- |
| `upstp`   | `update-setup`       | **Setup**                 | Atualiza o clone local do Setup (`$SETUP_DIR`, `/usr/local/share/setup` (rootless: `~/.local/share/setup`)) com auto-cura sem rodar receitas. |
| `setup`   | `setup-run`          | **Setup**                 | Executa o orquestrador `~/.local/share/setup/setup.sh` a partir de qualquer diretório (auto-clona se ausente).                                |
| `upsh`    | `update-shell`       | **Shell**                 | Atualiza o repositório ativo (`$SHELL_REPO_DIR`, `~/.shell` local ou `/usr/local/share/shell` global) e recarrega.                            |
| `upvt`    | `update-vault`       | **Vault**                 | Atualiza o cofre (`$VAULT_DIR`, `~/.local/share/vault`, `~/.config/vault` ou `~/.vault`) e recarrega chaves SSH.                              |
| `uped`    | `update-editors`     | **Editores**              | Inspeciona e atualiza individualmente `~/.emacs.d`, `~/.config/nvim`, `~/.config/helix`, `~/.vim` / `~/vimfiles`.                             |
| `upmodes` | `update-emacs-modes` | **Modos Elisp**           | Sincroniza diretamente os submódulos Elisp locais (`~/.emacs.d/usr/local/*`) com os branches upstream remotos.                                |
| `uprc`    | `update-profile`     | **Profile**               | Atualiza `~/.local/share/profile` e reaplica links de dotfiles e skills de IA.                                                                |
| `upgit`   | `update-git`         | **Todos Git**             | Busca e atualiza recursivamente todos os repositórios Git no diretório corrente.                                                              |
| `upall`   | `update-all`         | **Sistema + Ecossistema** | Atualiza pacotes do SO (`dnf`, `apt`, `pkg`, `aur`) e, oportunisticamente, os módulos instalados.                                             |

---

## 🏛️ Invariantes & Padrões Universais de Engenharia

Todos os repositórios do ecossistema aderem rigorosamente aos mesmos padrões arquiteturais de Clean Code e governança:

### 1. Os 22 Princípios de Engenharia

Baseados nos 17 Princípios UNIX (_The Art of UNIX Programming_, Eric S. Raymond, 2003) somados aos 5 Princípios fundamentais do ecossistema:

- **18. A Regra da Soberania do Usuário (_Rule of User Sovereignty_):** Nenhuma automação, script ou loader deve sobrescrever variáveis ou configurações pré-existentes do usuário sem consentimento explícito. Ferramentas intencionais do usuário (`doas`, `paru`, `hx`, `eza`, `rg`, `bat`) têm prioridade sobre utilitários genéricos.
- **19. A Regra da Autonomia Reentrante (_Rule of Reentrant Autonomy & Opportunistic Synergy_):** Todo repositório deve operar com total independência, sem dependências obrigatórias e sem ruído de erro quando isolado. Quando outros componentes são detectados, sinergias são ativadas em silêncio e de forma imediata.
- **20. A Regra do Hermetismo de Produção & Autonomia Soberana (_Rule of Production Hermeticity_):** O ecossistema é 100% autônomo e independente de IA (`rm -rf .agents`). Nenhum código de produção deve depender de ferramentas ou skills de IA.
- **21. A Regra do Desacoplamento Dev-Hub vs. Runtime de Produção (_Rule of Production Sovereign Isolation_):** O Environment é exclusivamente bancada de desenvolvimento. Em produção, cada repositório opera soberanamente em sua localização canônica (`~/.config/profile`, `~/.vault`, `/usr/local/share/shell`, etc.). O ciclo de atualização obedece ao pipeline obrigatório: edição estrita na bancada $\rightarrow$ `git push` $\rightarrow$ `git pull` soberano nos clones de produção, evitando `cp` avulso que deixe working trees sujas.
- **22. A Regra da Antifragilidade & Resiliência Ativa (_Rule of Antifragility & Active Self-Healing_):** Auto-cura de permissões em tempo de voo, resolução dinâmica em cascata (XDG/FHS) e zero suposições cegas de arquivos estáticos.

### 2. Arquitetura de Comentários em Três Camadas (Regra do Não-Vazamento)

- **Zero Comentários Narrativos:** Comentários explicativos inline ("faz isso", "verifica aquilo") são proibidos em código, scripts, templates e exemplos de documentação. O código expressa sua intenção por meio de nomes semânticos e separação por linhas em branco.
- **Camada 1 — Header Banner (64 `-`):** Exclusivo para o topo do arquivo (linhas 2 a 4), delimitando a identidade do script:
    ```sh
    # ----------------------------------------------------------------
    # Recipe: [Nome do Software / Funcionalidade]
    # ----------------------------------------------------------------
    ```
- **Camada 2 — Delimitadores de Corpo (32 caracteres):**
    - **Seções Principais (32 `=`):**
        ```sh
        ### ================================
        ### NOME DA SECAO PRINCIPAL
        ### ================================
        ```
    - **Subseções (32 `-`):**
        ```sh
        ### --------------------------------
        ### Nome da Subsecao
        ### --------------------------------
        ```
    - **Regra do Não-Vazamento:** O texto do título DEVE ter no máximo 32 caracteres (total de 36 colunas com `### `) e JAMAIS vazar além da régua divisora. Títulos concisos, sem parênteses e sem numerações redundantes.

### 3. Padrão Universal de Documentação (README Templates)

- **README Raiz:** Portal institucional com título e emoji, blockquote de missão, badges do Quarteto de Produtividade, tecnologias suportadas, catálogo de primeiro nível e comandos de auditoria/CI.
- **README de Subpastas:** Catálogo tabular padronizado (`| Arquivo / Receita | Descrição | Plataforma |`) e bloco de execução limpo sem comentários inline.

### 4. Taxonomia Estrita de Nomenclatura

- **`kebab-case` público:** Comandos, aliases e funções destinados à invocação interativa (`vault-keys`, `vault-perms`, `update-all`, `open-helix`).
- **`_snake_case` privado:** Funções internas de infraestrutura, bootstrapping e variáveis locais temporárias (`_as_root`, `_detect_os`, `_vault_dir`).
- **`SNAKE_CASE` maiúsculo:** Variáveis globais de ambiente e constantes (`PATH`, `SHELL_REPO_DIR`, `VAULT_DIR`).

### 5. Permissões Canônicas em 4 Dígitos Octais

- `chmod 0755`: Diretórios e scripts executáveis públicos (`Setup`, `Profile`, `Shell`, `Editor/*`).
- `chmod 0644`: Dotfiles estáticos, documentações e arquivos de configuração públicos.
- `chmod 0700`: Diretórios privados e scripts executáveis com dados sensíveis (`Vault`).
- `chmod 0600`: Chaves privadas SSH, PuTTY PPK, tokens e arquivos `.env` (`Vault`).
- `chmod 0440`: Arquivos de autorização do sistema operacional (`/etc/sudoers.d/*`, `doas.conf`).

### 6. Governança Autônoma com IA e Quality Gates

- Todo repositório do ecossistema possui:
    - `.githooks/pre-commit` executável e atômico para validar integridade, sintaxe e formatação antes do commit.
    - **Template Estático Federado (`make sync-template` + `template:sync` / `template:sync:local`):** O alvo `make sync-template` do `Environment` (`.scripts/sync-template.py`) varre propositalmente o diretório raiz de trabalho (`$WORKSPACE_ROOT` / `..`) porque os arquivos estáticos de governança (`PRINCIPLES.md`, `CONTRIBUTING.md`, `LICENSE`, `.editorconfig`, `.gitattributes`, `.gitignore` opt-in, `.prettierrc`, `.githooks/*`, `.github/workflows/ci.yml`, `.scripts/audit/*` e `AGENTS.md` padrão) pertencem a uma **Fonte Única da Verdade** em `Template/`. Isso **não** é acoplamento indevido: alterações estruturais desses artefatos são feitas em `Template/` e propagadas atomicamente a todos os repositórios do ecossistema, desde que o arquivo de destino contenha o marcador explícito **`template:sync`** no cabeçalho (`<!-- template:sync -->` em Markdown; `# template:sync` nas primeiras linhas de código/config). Blocos locais delimitados (`template:sync:local:start`..`template:sync:local:end` ou `template:sync:local` até EOF) são preservados durante a atualização híbrida; arquivos sem o marcador de cabeçalho permanecem congelados (_opt-out_).
    - `.agents/rules/principles.md` com diretrizes de engenharia específicas do seu domínio.
    - `.agents/skills/` com runbooks cognitivos padronizados (`universal-*`, `agentic-repo-governance`, `primary-source-research`).

### 7. Virtualização Sob Demanda no FreeBSD (Bhyve Linux Runtime)

No FreeBSD, o shell, editores e agentes de IA (`agy`) operam **nativamente no sistema operacional hospedeiro** por padrão. Para cargas de trabalho opcionais que demandam kernel Linux nativo (containers Linux, toolchains específicas ou execução isolada opcional), o ecossistema oferece suporte sob demanda via Bhyve e Linuxulator:

- **Host Soberano (FreeBSD):** Workstation desktop (KDE/Wayland), runtime principal de ferramentas e agentes, storage primário em ZFS (`zroot`), firewall PF com NAT e exportação opcional NFSv3 de `${HOME}` (`-mapall=<user>`).
- **VMs Multi-SO 100% Oficiais Upstream (`lx`, `fb`, `ob`, `nb`, `ix`):** Orquestradas sob demanda no Bhyve/KVM/QEMU/vmm/Hyper-V com resolução dinâmica da versão mais recente direto dos mirrors oficiais (Debian/Rocky Linux, FreeBSD, OpenBSD via `autoinstall(8)`, NetBSD via injeção UFS offline e OmniOS via `cidata.iso` NoCloud).
- **Camada de Integração do Shell & `SHELL_RUNTIME`:** Motor universal zero-fork `core/runtime.sh` provendo o 3º eixo ortogonal `--runtime` / `SHELL_RUNTIME` (estritamente `auto`, `native`, `compat`, `container`, `vm`, resolvido via cascatas nativas por SO: `linuxulator`, `bastille>jexec>podman`, `bhyve`, `incus>podman>docker`, `kvm`, `rosetta`, `vz`, `msys2`, `wsl>hyperv`, `vmm`, `nvmm`, `zone`) e executor `runtime-exec` (`rt`), integrado à biblioteca modular `library/hypervisor/` (`fb`, `lx`, `ob`, `nb`, `ix`) e no FreeBSD via `target/freebsd/{bhyve,compat}.sh` com `linux-host` (`linux`, `lx`, `debian`, `deb`), `linux-compat` (`compat-run`), despacho universal `agy()` (`agy-compat`/`agy-cp`, `agy-bhyve`/`agy-lx`, `agy-container`/`agy-ct`, `agy-native`, `agy-kvm`, `agy-vz`, `agy-wsl`) e rotina `update-linux` (`uplx`, `updeb`), garantindo navegação com paridade de diretórios e fallback silencioso para a home.
- **Documentação Canônica:** Série modular de runbooks documentada no Environment em [`docs/virtualization/bhyve/`](https://github.com/GabrielFrigo4/environment/tree/main/docs/virtualization/bhyve).

### 8. Arquitetura Tri-Modal de Terminal & Suíte de Editores (GUI, PTY 24-Bit e Console Kernel TTY 16-Color)

O ecossistema padroniza a experiência visual, tipográfica e ergonômica entre o **Shell** e toda a **Suíte de Editores** (**Emacs**, **NeoVim**, **Vim** e **Helix**) através de três camadas de renderização mutuamente isoladas:

1. **Demarcação Estrita de `COLORTERM` (PTY vs Raw TTY):**
    - Em emuladores gráficos de terminal (**PTY**: KDE Konsole, Alacritty, Kitty, Foot, WezTerm, Ghostty), `core/environment.sh` exporta `COLORTERM="truecolor"` e `MICRO_TRUECOLOR=1`, habilitando paletas RGB de 24 bits (`16.777.216` cores) e ícones Nerd Fonts.
    - Em consoles puros de kernel (**Raw TTY**: `_is_raw_tty`, `TERM=linux`, `TERM=cons25` ou FreeBSD `vt(4)` sem servidor gráfico), `COLORTERM` e `MICRO_TRUECOLOR` são explicitamente removidos (`unset`), exportando `RAW_TTY=1`. Isso impede que editores como GNU Emacs 30+, NeoVim e Helix emitam sequências RGB de 24 bits (`\e[38;2;R;G;Bm`) incompatíveis com framebuffers de 16 cores.
2. **Calibração da Paleta Hardware VGA DAC no Linux TTY (`fbcon`):**
    - Diferente do FreeBSD `vt(4)` (que possui paleta moderna legível de fábrica), a tabela CGA/VGA legada do kernel Linux (`fbcon`) utiliza azul escuro (`#0000aa`, contraste 1.3:1 sobre preto `#000000`) e cinza opaco (`#555555`), prejudicando a leitura em listagens (`ls --color`), prompts e editores.
    - O **Setup** (`Setup/linux/common/system/console.sh` via `/sys/module/vt/parameters/default_{red,grn,blu}` e `/etc/issue`) e o **Shell** (`Shell/core/environment.sh` via sequências OSC `\e]P0...` a `\e]PF...`) reprogramam a tabela DAC de 16 cores do `fbcon` com uma paleta calibrada de alto contraste inspirada no Dark+/TokyoNight (azul celeste `#569cd6`, azul brilhante `#7dcfff`, cinza legível `#858585`, verde `#73c991`/`#9ece6a`, amarelo ouro `#e5c07b`/`#e0af68`, magenta `#c586c0`/`#bb9af7`), mantendo o fundo `#000000` puro e preservando inalterados os temas do FreeBSD e dos PTYs gráficos.
3. **Simetria Visual e Ergonômica nos 4 Editores (Emacs, NeoVim, Vim e Helix):**
    - **Em GUI e PTY 24-Bit:** Mantêm seus temas originais completos com fundo próprio e tipografia rica (`doom-dark+` no Emacs, `kanagawa-wave` no NeoVim, `codedark` no Vim e `dark_plus` no Helix). No Emacs em modo terminal (`-nw`), o Dashboard comuta automaticamente do banner gráfico/Braille para o banner ASCII limpo (`2`), suprimindo mensagens de inicialização e barras gráficas.
    - **Em Raw TTY (16 Cores):** Comutam automaticamente para esquemas de alto contraste de 16 cores sem `cursorcolumn`, sem sublinhado em `CursorLine` e sem índices de 256 cores (`ctermbg=238`) que falham em terminais de 16 cores. A seleção visual (`Visual` / `region`) e a barra de status (`StatusLine` / `mode-line`) utilizam branco brilhante sobre azul (`ctermfg=15 ctermbg=4`), comentários utilizam cinza calibrado (`ctermfg=8` / `black` bold) e identificadores/keywords utilizam ciano, amarelo e azul brilhantes.
    - **Navegação Unificada Entre os 4 Editores:** Atalhos padronizados para alternar janelas (`M-]`), abrir árvore de arquivos (`C-\` e `M-[`), buscar arquivos (`C-p` e `C-f`), listar buffers (`C-b`) e busca textual ripgrep (`C-g`).

---

## 🌐 Matriz de Plataformas, Shells & Governança de `TODO.md`

- **7 SOs Cidadãos de Primeira Classe (Out-of-the-Box):** `Linux`, `FreeBSD`, `Windows`, `macOS`, `OpenBSD`, `NetBSD` e `illumos`. Todo componente do `Environment` (e projetos inicializados a partir de `Template/`) nasce multi-SO por padrão.
- **2 Classes de Shells no `Universal Shell`:**
    - **Classe Ouro (POSIX/BSD Nativos):** `zsh`, `bash`, FreeBSD `sh` e OpenBSD `ksh` — 100% suportados em todos os `.sh`, com uso normal de `local` dentro de funções e zero vazamento de escopo (`dash`, `ksh93` do illumos e NetBSD `sh` ficam fora de escopo).
    - **Classe Alternativa (Paridade Funcional):** `fish`, `nushell`, `pwsh` (PowerShell 7+) e `cmd` + Clink, além do `aweshell` sincronizado.
- **Resolução Agnóstica de Bancada:** O diretório de desenvolvimento é detectado dinamicamente via `$WORKSPACE_DIR` ou raiz Git/hub ativa, sem hardcodar `Documents`, `Documentos` ou um nome de pasta fixo.
- **2 Estados Canônicos de `TODO.md`:**
    - **Sem pendências (3 linhas):** `# 🗺️ Roadmap & Status — <Projeto>` + `> **Status:** 🟢 **Concluído — Sem pendências abertas**`.
    - **Com pendências:** `# 🗺️ Roadmap & Status — <Projeto>` + `> **Status:** 🟡 **Em Evolução — <N> pendência(s) aberta(s)**` + `## 📌 Pendências` com `- [ ]`.
    - **Exceções protegidas (não sobrescrever):** `Foundation/Library`, `Foundation/Raw Text`, `Research/Network Flow` e `Research/Template`.

---

## 🔗 Links dos Repositórios Federados

### 🏛️ O Quarteto de Infraestrutura

- 📦 **[Setup (Provisionamento de Sistema)](https://github.com/GabrielFrigo4/setup)**
- 🐚 **[Shell (Motor Interativo de Terminal)](https://github.com/GabrielFrigo4/shell)**
- 🔐 **[Vault (Cofre Criptográfico & Segredos)](https://github.com/GabrielFrigo4/vault)**
- 🎨 **[Profile (Dotfiles, Editores & IA)](https://github.com/GabrielFrigo4/profile)**

### 📝 A Suíte de Editores

- 🔮 **[Emacs (emacs)](https://github.com/GabrielFrigo4/emacs)**
- 🧬 **[Helix (helix)](https://github.com/GabrielFrigo4/helix)**
- ⚡ **[NeoVim (neovim)](https://github.com/GabrielFrigo4/neovim)**
- 📜 **[Vim (vim)](https://github.com/GabrielFrigo4/vim)**
