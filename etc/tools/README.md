# Contest Mode (`etc/tools/cp.el`)

Ambiente integrado de programação competitiva e resolução de problemas (**Codeforces, AtCoder, CSES, LeetCode, Advent of Code, Beecrowd, Judge0, ICPC/OBI/SBC, USACO, Kattis, SPOJ**) no GNU Emacs, construído sobre `org-mode` com execução assíncrona, _timeout_ TLE/MLE, isolamento de `stderr`, múltiplos casos de teste pareados e _debugging_ em runtime.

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

* Casos

** Caso 1

Entrada:
#+begin_example
2 3
#+end_example

Esperado:
#+begin_example
5
#+end_example

* Solução

** Solução 1

#+begin_src python
...
#+end_src

* Saída
```

- **Casos pareados:** `** Caso N` agrupa os blocos `Entrada:` e `Esperado:` sem `#+NAME:`, permitindo recolher/expandir cada caso com `TAB`; no `contest-mode`, os blocos verbatim `#+begin_example` são exibidos visualmente como `input`, `expected`, `output` e `stderr`.
- **Retrocompatibilidade:** cadernos antigos com `* Casos de Teste`, `* Saída Obtida`, `case-N-in`/`case-N-out`, `* Entrada` (`input-N`) e `* Saída Esperada` (`expected-N`) continuam funcionando normalmente.
- **Múltiplas soluções:** `C-c C-p s` adiciona subseções simétricas (`** Solução 2`, `** Solução 3`, …) em `* Solução`, cada uma recolhível com `TAB` e com chips próprios `Run #N`, `Trace #N` e `Debug #N` no heading.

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

- **`Run` (`<f2>`):** execução **limpa** (idêntica ao juiz online). Se houver chamadas `dbg(...)` no código, um _stub_ no-op (`((void)0)` em C/C++, `macro_rules! ldbg!` vazia em Rust, `def dbg(*_): pass` em Python, etc.) é injetado automaticamente — zero erro de compilação/execução e zero _overhead_.
- **`Trace` (`<f3>`):** cria automaticamente a seção `* Debug` (se ainda não existir), compila com `-DLOCAL` / `--cfg local` e `LOCAL=1`, e captura toda a saída de `dbg(...)` em `Debug (stderr):` sem sujar o `AC`/`WA`.
- **`Copy` (`<f5>`) e `Solution` (`<f6>`):** copiam para o clipboard com o mesmo guard no-op (apenas quando `dbg` aparece sem definição local), avisando no minibuffer quando o _stub_ foi incluído.

---

## Atalhos de Teclado

| Tecla   | `C-c C-p`         | Ação                                                                                    | Disponível no `F7` |
| :------ | :---------------- | :-------------------------------------------------------------------------------------- | :----------------: |
| `<f2>`  | `C-c C-p r`       | **`Run`** — executar modo limpo (clique direito: todas as soluções)                     |        Sim         |
| `<f3>`  | `C-c C-p g`       | **`Trace`** — executar com `* Debug` (clique direito: todas as soluções)                |        Sim         |
| `<f4>`  | `C-c C-p d`       | **`Debug`** — debugger interativo (clique direito ou `C-u`: escolher motor)             |        Sim         |
| `<f5>`  | `C-c C-p y`       | **`Copy`** — copiar código completo (clique direito: todas em Markdown)                 |        Sim         |
| `<f6>`  | `C-c C-p Y`       | **`Solution`** — copiar apenas `Solution` (clique direito: todas em Markdown)           |        Sim         |
| `<f7>`  | `C-c C-p e`       | **`Code` / `Done`** — editar no modo nativo (LSP/Tree-sitter)                           |       Volta        |
| `<f8>`  | `C-c C-p l`       | Trocar linguagem / toolchain (`linguagem (binário)`, clique direito: adicionar solução) |         —          |
| `<f9>`  | `C-c C-p +`       | Adicionar `** Caso N`                                                                   |         —          |
| `<f10>` | `C-c C-p k`       | Limpar `* Saída`                                                                        |         —          |
| —       | `C-c C-p x`       | Cancelar execução assíncrona ativa (ou clicar em `Running...`)                          |         —          |
| `<f11>` | `C-c C-p` —       | Reiniciar caderno (clique direito ou `C-u`: só código)                                  |         —          |
| `<f12>` | —                 | Dividir janela em `* Saída`                                                             |         —          |
| —       | `C-c C-p -`       | Remover último caso de teste                                                            |         —          |
| —       | `C-c C-p s` / `S` | Adicionar / remover solução alternativa                                                 |         —          |
| —       | `C-c C-p t` / `T` | Iniciar/pausar cronômetro (clique direito: zerar)                                       |         —          |

---

## Linguagens e Cascata de Debuggers

Suporta **10 linguagens** com templates _Fast I/O_ prontos em `cp/org-languages-alist`:

- **Compiladas:** `cpp` (`g++` → `clang++` → `c++` → `CC` em UNIX, `-std=c++23 -O2`, template enxuto com `#include <bits/stdc++.h>` e fallback automático via `-I` para Clang/libc++ com a **intersecção exata C++23 entre GCC `bits/stdc++.h` e LLVM `libc++`** — 92 headers padrão, incluindo `<regex>`, `<thread>`, `<atomic>`, `<filesystem>`, `<bit>`, `<ranges>`, `<expected>`, `<random>` e `<complex>`), `c` (`gcc` → `clang` → `cc`, `-std=c23`), `rust` (`rustc -O --cfg local`), `go` (`go build -o`, compilação fora do TLE).
- **Interpretadas / VM:** `python` (`python3` → `python` → `pypy3` → `pypy`), `java` (`java`), `javascript` (`bun` → `deno` → `node`), `typescript` (`bun` → `deno` → `tsx` → `ts-node` → `node --experimental-strip-types`), `lua` (`luajit` → `lua`), `haskell` (`runghc` → `runhaskell` → `ghc`).

Cascata de _debugging_ interativo (`contest-debug`, `<f4>`):

1. `dape` (`lldb-dap`, `gdb -i=dap`, `debugpy`, `dlv`) — pausa automática na entrada (`stopOnEntry` / `stopAtBeginningOfMainSubprogram`).
2. `realgud` (`realgud--lldb`, `realgud:gdb`, `realgud:pdb`, `realgud:node-inspect`).
3. `gud` (`gdb`, `pdb`, `jdb`).
4. `terminal` (inclui `contest--lua-stepper-script` puro em Lua).

---

## Barra Superior Responsiva (3 Zonas)

Tanto o caderno `*contest*` quanto o buffer de edição (`<f7>`) organizam o `header-line-format` em **3 zonas** (ações à esquerda, contexto centralizado no vão livre e estado ancorado à direita) em todos os níveis:

1. **`ultra`:** rótulos completos + linguagem com toolchain (`cpp (g++)`, `python (pypy3)`) + contexto com ícones (`título · [ícone] N casos · [ícone] M sols`) + `00:00` + `AC 42.0ms`.
2. **`wide`:** rótulos completos + linguagem completa (+ contadores com ícones quando há espaço) + `00:00` + `AC 42.0ms`.
3. **`compact`:** mesmos rótulos fixos (`Run`, `Trace`, `Debug`, `Copy`, `Solution`) + divisores estreitos + linguagem curta (`py`, `c++`, `rs`) + contadores com ícones quando couber + status curto (`AC`, `WA`, `RTE`, `TLE`, `MLE`).
4. **`icons`:** apenas ícones + linguagem curta (+ contadores com ícones no vão livre) + status curto (com tooltips completos no minibuffer).

## Execução Assíncrona, Limites e Vereditos

- **Assíncrono sem travamento:** compilação e casos rodam em segundo plano via `:sentinel` + timers (`Running...` na barra; clique no badge ou `C-c C-p x` para cancelar).
- **Vereditos:** **`AC`**, **`OK`**, **`WA`**, **`CE`**, **`RTE`** (Runtime Error), **`TLE`** e **`MLE`** — no modo comparativo (`Run All`), o badge exibe o total acumulado de casos×soluções (ex.: `4/4`) com o pior veredito (`CE > MLE > TLE > RTE > WA > AC > OK`).
- **Tempo (`contest/timeout-seconds`, padrão `3.0`s):** encerra processos travados e reporta **`TLE`**.
- **Memória (`contest/memory-limit-mb`, padrão `256` MiB):** monitora o RSS em tempo real (`/proc` no Linux, `ps` em BSD/macOS) e detecta falhas de alocação em `stderr` (`std::bad_alloc`, `MemoryError`, `OutOfMemoryError`), reportando **`MLE`**.
- **Stack C/C++ (`contest/stack-size-mb`, padrão `256` MiB):** injeta automaticamente `-Wl,--stack,268435456` no Windows e `-Wl,-stack_size,0x10000000` no macOS.
