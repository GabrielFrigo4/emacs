# Contest Mode (`etc/tools/cp.el`)

Ambiente integrado de programação competitiva (Codeforces, AtCoder, LeetCode) no GNU Emacs, construído sobre `org-mode` com execução assíncrona, *timeout* TLE, isolamento de `stderr`, múltiplos casos de teste pareados e *debugging* em runtime.

---

## Ativação

- **Comando rápido:** `M-x contest` (ou botão **Contest** no Dashboard) para abrir o caderno temporário `*contest*`.
- **Por extensão de arquivo:** `.contest.org`, `.cp.org`, `.contest`, `.cp` (arquivos vazios são preenchidos com o template inicial sem marcar o buffer como modificado).
- **Por cabeçalho Org:** adicione `#+CONTEST: t` nas primeiras 8 linhas de qualquer arquivo `.org`.

---

## Estrutura do Caderno

```org
#+TITLE: Problema
#+CONTEST: t

* Enunciado

* Casos de Teste
** Caso 1
#+NAME: case-1-in
#+begin_example
2 3
#+end_example
#+NAME: case-1-out
#+begin_example
5
#+end_example

* Solução
#+begin_src python
...
#+end_src

* Saída Obtida
```

- **Casos pareados:** `** Caso N` agrupa `case-N-in` e `case-N-out` juntos, permitindo recolher/expandir cada caso com `TAB`.
- **Retrocompatibilidade:** cadernos antigos com `* Entrada` (`input-N`) e `* Saída Esperada` (`expected-N`) continuam funcionando normalmente.
- **Múltiplas soluções:** `C-c C-p s` adiciona alternativas (`sol-2`, `sol-3`, …) em `* Solução`, cada uma com chips próprios `Run #N`, `Trace #N` e `Debug #N`.

---

## Fluxo de Execução e `dbg()` à Prova de Balas

O sistema garante **paridade total entre `Run` (`<f2>`) e `Copy` (`<f5>` / `<f6>`)**:

```mermaid
flowchart LR
    Code["* Solução (com ou sem dbg)"] -->|"F2 Run"| RunNoop["Compile/Run com no-op dbg()"]
    Code -->|"F3 Trace"| TraceLocal["Injeta * Debug + -DLOCAL / LOCAL=1"]
    Code -->|"F4 Debug"| StepDbg["dape -> realgud -> gud -> terminal"]
    Code -->|"F5 Copy / F6 Solution"| SubNoop["Clipboard com stub no-op dbg()"]
    RunNoop -->|"Mesmo código submetido"| SubNoop
```

- **`Run` (`<f2>`):** execução **limpa** (idêntica ao juiz online). Se houver chamadas `dbg(...)` no código, um *stub* no-op (`((void)0)` em C/C++, `macro_rules! ldbg!` vazia em Rust, `def dbg(*_): pass` em Python, etc.) é injetado automaticamente — zero erro de compilação/execução e zero *overhead*.
- **`Trace` (`<f3>`):** cria automaticamente a seção `* Debug` (se ainda não existir), compila com `-DLOCAL` / `--cfg local` e `LOCAL=1`, e captura toda a saída de `dbg(...)` em `Debug (stderr):` sem sujar o `AC`/`WA`.
- **`Copy` (`<f5>`) e `Solution` (`<f6>`):** copiam para o clipboard com o mesmo guard no-op (apenas quando `dbg` aparece sem definição local), avisando no minibuffer quando o *stub* foi incluído.

---

## Atalhos de Teclado

| Tecla | `C-c C-p` | Ação | Disponível no `F7` |
| :--- | :--- | :--- | :---: |
| `<f2>` | `C-c C-p r` | **`Run`** — executar modo limpo (juiz) | Sim |
| `<f3>` | `C-c C-p g` | **`Trace`** — executar com `* Debug` (`stderr`) | Sim |
| `<f4>` | `C-c C-p d` | **`Debug`** — debugger interativo (`C-u`: escolher motor) | Sim |
| `<f5>` | `C-c C-p y` | **`Copy`** — copiar código completo | Sim |
| `<f6>` | `C-c C-p Y` | **`Solution`** — copiar apenas `Solution` (LeetCode) | Sim |
| `<f7>` | `C-c C-p e` | **`Code` / `Done`** — editar no modo nativo (LSP/Tree-sitter) | Volta |
| `<f8>` | `C-c C-p l` | Trocar linguagem do caderno | — |
| `<f9>` | `C-c C-p +` | Adicionar `** Caso N` | — |
| `<f10>` | `C-c C-p k` | Limpar `* Saída Obtida` | — |
| `<f11>` | `C-c C-p` — | Reiniciar caderno (`C-u`: só código) | — |
| `<f12>` | — | Dividir janela em `* Saída Obtida` | — |
| — | `C-c C-p -` | Remover último caso de teste | — |
| — | `C-c C-p s` / `S` | Adicionar / remover solução alternativa | — |
| — | `C-c C-p t` / `T` | Iniciar/pausar ou zerar cronômetro | — |

---

## Linguagens e Cascata de Debuggers

Suporta **10 linguagens** com templates *Fast I/O* prontos em `cp/org-languages-alist`:
- **Compiladas:** `cpp` (`-std=c++23 -O2 -Wall -Wextra`, `dbg(...)` variádico para `vector`, `pair`, `map`, `set`), `c` (`-std=c23`), `rust` (`-O --cfg local`, `ldbg!` variádico).
- **Interpretadas / VM:** `python` (`sys.stdin.buffer.read().split()`), `java` (`BufferedReader` + `StringBuilder`), `go` (`bufio.NewReaderSize`/`WriterSize`), `javascript`, `typescript`, `lua`, `haskell`.

Cascata de *debugging* interativo (`contest-debug`, `<f4>`):
1. `dape` (`lldb-dap`, `gdb -i=dap`, `debugpy`, `dlv`) — pausa automática na entrada (`stopOnEntry` / `stopAtBeginningOfMainSubprogram`).
2. `realgud` (`realgud--lldb`, `realgud:gdb`, `realgud:pdb`, `realgud:node-inspect`).
3. `gud` (`gdb`, `pdb`, `jdb`).
4. `terminal` (inclui `contest--lua-stepper-script` puro em Lua).

---

## Barra Superior Responsiva

O `header-line-format` mede dinamicamente `(window-width)` e escolhe o maior nível que cabe sem truncar:
1. **`wide`:** rótulos completos + linguagem completa + `00:00` + `AC 42.0ms`.
2. **`compact`:** mesmos rótulos fixos (`Run`, `Trace`, `Debug`, `Copy`, `Solution`) + divisores estreitos + linguagem curta (`py`, `c++`, `rs`) + status curto (`AC`, `WA`, `TLE`).
3. **`icons`:** apenas ícones + linguagem curta + status curto (com tooltips completos no minibuffer).
