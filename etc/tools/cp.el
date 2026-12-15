;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Competitive Programming Runner & Contest Mode
;; ----------------------------------------------------------------

(require 'cl-lib)
(require 'subr-x)

(autoload 'org-edit-special "org-src" nil t)
(autoload 'org-edit-src-save "org-src" nil t)
(autoload 'org-edit-src-exit "org-src" nil t)
(autoload 'dape "dape" nil t)
(autoload 'gdb "gdb-mi" nil t)
(autoload 'pdb "gud" nil t)
(autoload 'jdb "gud" nil t)
(autoload 'realgud:gdb "realgud" nil t)
(autoload 'realgud:pdb "realgud" nil t)
(autoload 'realgud:node-inspect "realgud" nil t)
(autoload 'realgud--lldb "realgud-lldb" nil t)
(autoload 'make-comint-in-buffer "comint")
(declare-function org-src-source-buffer "org-src" ())
(declare-function org-link-set-parameters "ol" (type &rest parameters))
(declare-function face-remap-add-relative "face-remap" (face &rest specs))
(declare-function face-remap-remove-relative "face-remap" (cookie))
(defvar vertico-sort-function)
(defvar vertico-preselect)

(defcustom contest/timeout-seconds 3.0
  "Maximum execution time in seconds per test case before TLE."
  :type 'number
  :group 'tools)

(defcustom contest/memory-limit-mb 256
  "Maximum resident memory in MiB per test case before MLE (nil disables)."
  :type '(choice (const :tag "Unlimited" nil) integer)
  :group 'tools)

(defcustom contest/stack-size-mb 256
  "Stack size in MiB requested for compiled C/C++ binaries."
  :type 'integer
  :group 'tools)

(defcustom contest/default-language "python"
  "Default language used when scaffolding an empty `contest-mode' file."
  :type 'string
  :group 'tools)

(defcustom contest/auto-template t
  "When non-nil, auto-populate empty newly visited `contest-mode' files."
  :type 'boolean
  :group 'tools)

(defcustom contest/debug-backend 'auto
  "Preferred runtime debugger backend (`auto', `dape', `realgud', `gud', `terminal')."
  :type '(choice (const :tag "Auto-detect cascade" auto)
                 (const :tag "Dape (DAP)" dape)
                 (const :tag "Realgud" realgud)
                 (const :tag "Emacs GUD" gud)
                 (const :tag "Terminal REPL" terminal))
  :group 'tools)

(defvaralias 'cp/timeout-seconds 'contest/timeout-seconds)

(defcustom cp/cpp-compiler nil
  "Preferred C++ compiler executable for `cp/compile-and-run'."
  :type '(choice (const :tag "Auto-detect" nil) string)
  :group 'tools)

(defcustom cp/c-compiler nil
  "Preferred C compiler executable for `cp/compile-and-run'."
  :type '(choice (const :tag "Auto-detect" nil) string)
  :group 'tools)

(defvar cp/org-languages-alist
  '(("python"
     :aliases ("py" "python3")
     :ext ".py"
     :bins ("python3" "python" "pypy3" "pypy")
     :mode runner
     :dbg-call-re "\\bdbg[ \t]*("
     :dbg-def-re "^[ \t]*def[ \t]+dbg\\b"
     :dbg-noop-run "def dbg(*_):\n    pass"
     :dbg-noop-copy "def dbg(*_):\n    pass"
     :debug-starter "import os, sys\n\ndef dbg(*args):\n    if os.getenv('LOCAL'):\n        print('[dbg]', *args, file=sys.stderr)"
     :starter "import sys\n\nsys.setrecursionlimit(10**6)\n\ndef solve():\n    tokens = sys.stdin.buffer.read().split()\n    if not tokens:\n        return\n    it = iter(tokens)\n    out = []\n    _ = it\n    if out:\n        sys.stdout.write('\\n'.join(map(str, out)) + '\\n')\n\nif __name__ == '__main__':\n    solve()")
    ("cpp"
     :aliases ("c++" "cc" "cxx")
     :ext ".cpp"
     :bins ("g++" "clang++" "c++" "CC")
     :mode compiled
     :flags ("-std=c++23" "-O2" "-Wall" "-Wextra" "-DLOCAL")
     :debug-flags ("-std=c++23" "-g" "-O0" "-Wall" "-Wextra" "-DLOCAL")
     :unix-flags ("-fsanitize=address,undefined")
     :dbg-call-re "\\bdbg[ \t]*("
     :dbg-def-re "#[ \t]*define[ \t]+dbg\\b"
     :dbg-noop-run "#ifndef dbg\n#define dbg(...) ((void)0)\n#endif"
     :dbg-noop-copy "#ifndef LOCAL\n#define dbg(...) ((void)0)\n#endif"
     :debug-starter "#include <iostream>\n#include <string_view>\n#include <type_traits>\n#include <utility>\n#ifdef LOCAL\ntemplate <typename T>\nconcept DbgIterable = requires(const T& v) { v.begin(); v.end(); } && !std::is_convertible_v<T, std::string_view>;\ninline void _dbg_val(const auto& v);\ntemplate <typename A, typename B>\ninline void _dbg_val(const std::pair<A, B>& p) { std::cerr << '('; _dbg_val(p.first); std::cerr << \", \"; _dbg_val(p.second); std::cerr << ')'; }\ninline void _dbg_val(const auto& v) {\n    if constexpr (DbgIterable<std::decay_t<decltype(v)>>) {\n        std::cerr << '['; bool f = true;\n        for (const auto& x : v) { if (!f) std::cerr << \", \"; f = false; _dbg_val(x); }\n        std::cerr << ']';\n    } else { std::cerr << v; }\n}\ninline void _dbg_out(const char*) {}\ntemplate <typename H, typename... T>\ninline void _dbg_out(const char* n, const H& h, const T&... t) {\n    while (*n == ' ') ++n;\n    if constexpr (sizeof...(t) == 0) {\n        std::cerr << \"[dbg] \" << n << \" = \"; _dbg_val(h); std::cerr << '\\n';\n    } else {\n        const char* c = n; int d = 0;\n        while (*c && (*c != ',' || d > 0)) { d += (*c == '(' || *c == '[' || *c == '{') - (*c == ')' || *c == ']' || *c == '}'); ++c; }\n        std::cerr << \"[dbg] \"; std::cerr.write(n, c - n) << \" = \"; _dbg_val(h); std::cerr << \" | \";\n        _dbg_out(c + 1, t...);\n    }\n}\n#define dbg(...) _dbg_out(#__VA_ARGS__, __VA_ARGS__)\n#else\n#define dbg(...) ((void)0)\n#endif"
     :starter "#include <bits/stdc++.h>\nusing namespace std;\nusing ll = long long;\n\nstatic void solve() {\n}\n\nint main() {\n    ios::sync_with_stdio(false);\n    cin.tie(nullptr);\n    solve();\n    return 0;\n}")
    ("c"
     :aliases ()
     :ext ".c"
     :bins ("gcc" "clang" "cc")
     :mode compiled
     :flags ("-std=c23" "-O2" "-Wall" "-Wextra" "-DLOCAL")
     :debug-flags ("-std=c23" "-g" "-O0" "-Wall" "-Wextra" "-DLOCAL")
     :unix-flags ("-fsanitize=address,undefined")
     :dbg-call-re "\\bdbg_int[ \t]*("
     :dbg-def-re "#[ \t]*define[ \t]+dbg_int\\b"
     :dbg-noop-run "#ifndef dbg_int\n#define dbg_int(...) ((void)0)\n#endif"
     :dbg-noop-copy "#ifndef LOCAL\n#define dbg_int(...) ((void)0)\n#endif"
     :debug-starter "#include <stdio.h>\n#ifdef LOCAL\n#define dbg_int(x) fprintf(stderr, \"[dbg] %s = %d\\n\", #x, (int)(x))\n#else\n#define dbg_int(...)\n#endif"
     :starter "#include <stdint.h>\n#include <stdio.h>\n#include <stdlib.h>\n\ntypedef long long ll;\n\nint main(void) {\n    return 0;\n}")
    ("java"
     :aliases ()
     :ext ".java"
     :bins ("java")
     :mode runner
     :dbg-call-re "\\bDbg\\.log[ \t]*("
     :dbg-def-re "\\bclass[ \t]+Dbg\\b"
     :dbg-noop-run "final class Dbg { static void log(Object x) {} }"
     :dbg-noop-copy "final class Dbg { static void log(Object x) {} }"
     :debug-starter "final class Dbg { static void log(Object x) { if (System.getenv(\"LOCAL\") != null) System.err.println(\"[dbg] \" + x); } }"
     :starter "import java.io.*;\nimport java.util.*;\n\npublic class Main {\n    public static void main(String[] args) throws Exception {\n        BufferedReader br = new BufferedReader(new InputStreamReader(System.in));\n        StringBuilder out = new StringBuilder();\n        String line = br.readLine();\n        if (line != null && out.length() > 0) System.out.print(out);\n    }\n}")
    ("rust"
     :aliases ("rs")
     :ext ".rs"
     :bins ("rustc")
     :mode compiled
     :flags ("-O" "--cfg" "local")
     :debug-flags ("-g" "--cfg" "local")
     :dbg-call-re "\\bldbg![ \t]*("
     :dbg-def-re "macro_rules![ \t]+ldbg\\b"
     :dbg-noop-run "macro_rules! ldbg { ($($t:tt)*) => {}; }"
     :dbg-noop-copy "#[cfg(not(local))]\nmacro_rules! ldbg { ($($t:tt)*) => {}; }"
     :debug-starter "#[cfg(local)]\nmacro_rules! ldbg { ($($val:expr),+ $(,)?) => { $(eprintln!(\"[dbg] {} = {:?}\", stringify!($val), &$val));+ }; }\n#[cfg(not(local))]\nmacro_rules! ldbg { ($($t:tt)*) => {}; }"
     :starter "use std::io::{self, BufWriter, Read, Write};\n\nfn main() {\n    let mut input = String::new();\n    let _ = io::stdin().read_to_string(&mut input);\n    let mut it = input.split_whitespace();\n    let _ = it.next();\n    let stdout = io::stdout();\n    let mut out = BufWriter::new(stdout.lock());\n    let _ = out.flush();\n}")
    ("go"
     :aliases ("golang")
     :ext ".go"
     :bins ("go")
     :mode compiled
     :dbg-call-re "\\bdbg[ \t]*("
     :dbg-def-re "^[ \t]*func[ \t]+dbg\\b"
     :dbg-noop-run "func dbg(_ ...any) {}"
     :dbg-noop-copy "func dbg(_ ...any) {}"
     :debug-starter "import (\n    \"fmt\"\n    \"os\"\n)\n\nfunc dbg(args ...any) {\n    if os.Getenv(\"LOCAL\") != \"\" {\n        fmt.Fprintln(os.Stderr, append([]any{\"[dbg]\"}, args...)...)\n    }\n}"
     :starter "package main\n\nimport (\n    \"bufio\"\n    \"os\"\n)\n\nfunc main() {\n    in := bufio.NewReaderSize(os.Stdin, 1<<20)\n    out := bufio.NewWriterSize(os.Stdout, 1<<20)\n    defer out.Flush()\n    _ = in\n}")
    ("haskell"
     :aliases ("hs")
     :ext ".hs"
     :bins ("runghc" "runhaskell" "ghc")
     :mode runner
     :debug-starter "import Debug.Trace (trace)"
     :starter "main :: IO ()\nmain = do\n    contents <- getContents\n    let _tokens = words contents\n    pure ()")
    ("javascript"
     :aliases ("js")
     :ext ".js"
     :bins ("bun" "deno" "node")
     :mode runner
     :dbg-call-re "\\bdbg[ \t]*("
     :dbg-def-re "\\b\\(?:const\\|let\\|var\\|function\\)[ \t]+dbg\\b"
     :dbg-noop-run "const dbg = () => {};"
     :dbg-noop-copy "const dbg = () => {};"
     :debug-starter "const dbg = (...args) => { if (process.env.LOCAL) console.error('[dbg]', ...args); };"
     :starter "'use strict';\nconst fs = require('fs');\nconst tokens = fs.readFileSync(0, 'utf8').trim().split(/\\s+/);\nconst out = [];\nif (out.length) process.stdout.write(out.join('\\n') + '\\n');")
    ("typescript"
     :aliases ("ts")
     :ext ".ts"
     :bins ("bun" "deno" "tsx" "ts-node" "node")
     :mode runner
     :dbg-call-re "\\bdbg[ \t]*("
     :dbg-def-re "\\b\\(?:const\\|let\\|var\\|function\\)[ \t]+dbg\\b"
     :dbg-noop-run "const dbg = (..._args: unknown[]): void => {};"
     :dbg-noop-copy "const dbg = (..._args: unknown[]): void => {};"
     :debug-starter "const dbg = (...args: unknown[]) => { if (process.env.LOCAL) console.error('[dbg]', ...args); };"
     :starter "import * as fs from 'fs';\nconst tokens: string[] = fs.readFileSync(0, 'utf8').trim().split(/\\s+/);\nconst out: string[] = [];\nif (out.length) process.stdout.write(out.join('\\n') + '\\n');")
    ("lua"
     :aliases ()
     :ext ".lua"
     :bins ("luajit" "lua")
     :mode runner
     :dbg-call-re "\\bdbg[ \t]*("
     :dbg-def-re "\\bfunction[ \t]+dbg\\b"
     :dbg-noop-run "local function dbg() end"
     :dbg-noop-copy "local function dbg() end"
     :debug-starter "local function dbg(...) if os.getenv('LOCAL') then io.stderr:write('[dbg] ', table.concat({...}, ' '), '\\n') end end"
     :starter "local raw = io.read('*a') or ''\nlocal tokens = {}\nfor w in raw:gmatch('%S+') do tokens[#tokens + 1] = w end\nlocal out = {}\nif #out > 0 then io.write(table.concat(out, '\\n'), '\\n') end"))
  "Declarative specification of supported languages for `contest' and `contest-run'.")

(defvaralias 'contest-languages-alist 'cp/org-languages-alist)

(defun cp--normalize-org-lang (raw)
  "Normalize Org src language RAW to a canonical key in `cp/org-languages-alist'."
  (let ((key (downcase (string-trim (or raw "")))))
    (catch 'found
      (dolist (entry cp/org-languages-alist)
        (when (or (string= key (car entry))
                  (member key (plist-get (cdr entry) :aliases)))
          (throw 'found (car entry))))
      nil)))

(defvar cp--sanitizer-cache nil
  "Cached alist mapping compiler paths to non-nil when ASan/UBSan links.")

(defun cp--sanitizer-supported-p (compiler lang)
  "Return non-nil when COMPILER can link `-fsanitize=address,undefined' for LANG."
  (if (eq system-type 'windows-nt)
      nil
    (let* ((key (cons compiler lang))
           (cached (assoc key cp--sanitizer-cache)))
      (if cached
          (cdr cached)
        (let* ((ext (if (string= lang "c") ".c" ".cpp"))
               (src (make-temp-file "cp-san-" nil ext))
               (exe (make-temp-file "cp-san-bin-" nil ".out"))
               (xflag (if (string= lang "c") "-std=c23" "-std=c++23"))
               (ok nil))
          (unwind-protect
              (progn
                (with-temp-file src
                  (insert "int main(void) { return 0; }\n"))
                (setq ok (and (zerop (call-process compiler nil nil nil
                                                   xflag "-fsanitize=address,undefined"
                                                   src "-o" exe))
                              (zerop (call-process exe nil nil nil)))))
            (ignore-errors (when (file-exists-p src) (delete-file src)))
            (ignore-errors (when (file-exists-p exe) (delete-file exe))))
          (push (cons key ok) cp--sanitizer-cache)
          ok)))))

(defvar-local contest--toolchain-overrides nil
  "Buffer-local alist mapping canonical language name to explicit binary path.")

(defvar contest--language-history nil
  "Minibuffer history for Contest unified language and toolchain selector.")

(defun contest--candidate-bins (lang-spec)
  "Return platform-safe binary candidate list for LANG-SPEC."
  (let ((bins (plist-get (cdr lang-spec) :bins)))
    (if (eq system-type 'windows-nt)
        (seq-remove (lambda (b) (string= b "CC")) bins)
      bins)))

(defun cp--resolve-language-binary (lang-spec)
  "Resolve active compiler or interpreter binary for LANG-SPEC."
  (let* ((canon (car lang-spec))
         (buf-override (cdr (assoc canon contest--toolchain-overrides)))
         (override (cond ((string= canon "cpp") cp/cpp-compiler)
                         ((string= canon "c") cp/c-compiler)
                         (t nil))))
    (or (and buf-override (or (executable-find buf-override)
                              (and (file-executable-p buf-override) buf-override)))
        override
        (seq-some #'executable-find (contest--candidate-bins lang-spec)))))

(defun contest--active-toolchain-label (lang)
  "Return short lowercase binary name for active toolchain of LANG, or nil."
  (when-let* ((entry (assoc lang cp/org-languages-alist))
              (bin (cp--resolve-language-binary entry)))
    (contest--bin-basename bin)))

(defun contest--resolve-all-binaries (lang-spec)
  "Return deduplicated list of `(NAME . PATH)' for all installed bins of LANG-SPEC."
  (let ((seen nil)
        (found nil))
    (dolist (cand (contest--candidate-bins lang-spec))
      (when-let* ((path (executable-find cand)))
        (let ((real (or (ignore-errors (file-truename path)) path)))
          (unless (member real seen)
            (push real seen)
            (push (cons cand path) found)))))
    (nreverse found)))

(defun contest--language-toolchain-candidates ()
  "Build ordered alist of `(LABEL . (LANG . BIN))' for unified F8 selector.
Installed toolchains appear first, sorted lexicographically by language and
by canonical `:bins' priority within each language; uninstalled languages
appear at the bottom."
  (let ((sorted-entries (sort (copy-sequence cp/org-languages-alist)
                              (lambda (a b) (string< (car a) (car b)))))
        (installed nil)
        (missing nil))
    (dolist (entry sorted-entries)
      (let* ((lang (car entry))
             (bins (contest--resolve-all-binaries entry)))
        (if bins
            (dolist (pair bins)
              (push (cons (format "%s (%s)" lang (car pair))
                          (cons lang (cdr pair)))
                    installed))
          (push (cons (format "%s (não encontrado)" lang)
                      (cons lang nil))
                missing))))
    (append (nreverse installed) (nreverse missing))))

(defun contest--read-language-and-toolchain (prompt &optional default-lang)
  "Prompt with PROMPT for a unified `lang (toolchain)' pair, returning `(LANG . BIN)'."
  (let* ((cands (contest--language-toolchain-candidates))
         (labels (mapcar #'car cands))
         (table (lambda (str pred action)
                  (if (eq action 'metadata)
                      '(metadata (display-sort-function . identity)
                                 (cycle-sort-function . identity))
                    (complete-with-action action labels str pred))))
         (def-label (when default-lang
                      (let ((tc (contest--active-toolchain-label default-lang)))
                        (or (and tc (seq-find (lambda (l)
                                                (string= l (format "%s (%s)" default-lang tc)))
                                              labels))
                            (seq-find (lambda (l)
                                        (string-prefix-p (concat default-lang " ") l))
                                      labels)))))
         (prompt-str (if (fboundp 'emacs/format-prompt)
                         (emacs/format-prompt prompt def-label)
                       (format-prompt (string-trim-right prompt ":?[ \t]*") def-label)))
         (raw-choice (let ((vertico-sort-function nil)
                           (vertico-preselect 'prompt)
                           (history-add-new-input nil))
                       (completing-read prompt-str table nil nil nil
                                        'contest--language-history nil)))
         (choice (if (string-empty-p (string-trim raw-choice))
                     def-label
                   raw-choice))
         (hit (cdr (assoc choice cands))))
    (unless hit
      (user-error "Opção de linguagem/toolchain inválida: %s" choice))
    hit))

(defun contest--c-family-stack-flags (lang)
  "Return platform linker flags reserving `contest/stack-size-mb' for C/C++ LANG."
  (when (and (member lang '("c" "cpp"))
             (integerp contest/stack-size-mb)
             (> contest/stack-size-mb 0))
    (let ((bytes (* contest/stack-size-mb 1024 1024)))
      (cond
       ((eq system-type 'windows-nt)
        (list (format "-Wl,--stack,%d" bytes)))
       ((eq system-type 'darwin)
        (list (format "-Wl,-stack_size,0x%x" bytes)))
       (t nil)))))

(defun contest--bin-basename (bin)
  "Return lowercase executable base name without extension for BIN."
  (if (and (stringp bin) (not (string-empty-p bin)))
      (downcase (file-name-base bin))
    ""))

(defun contest--effective-mode (lang spec bin)
  "Return effective execution mode (`compiled' or `runner') for LANG, SPEC, BIN."
  (cond
   ((and (string= lang "haskell")
         (string= (contest--bin-basename bin) "ghc"))
    'compiled)
   (t (plist-get spec :mode))))

(defvar contest--cpp-bits-cache nil
  "Cached alist mapping C++ compiler paths to non-nil when `<bits/stdc++.h>' exists.")

(defun contest--cpp-bits-fallback-content ()
  "Return exact GCC `bits/stdc++.h' and Clang `libc++' C++23 header intersection."
  (concat
   "#pragma once\n"
   "#include <algorithm>\n#include <any>\n#include <array>\n#include <atomic>\n"
   "#include <barrier>\n#include <bit>\n#include <bitset>\n#include <cassert>\n"
   "#include <cctype>\n#include <cerrno>\n#include <cfenv>\n#include <cfloat>\n"
   "#include <charconv>\n#include <chrono>\n#include <cinttypes>\n#include <climits>\n"
   "#include <clocale>\n#include <cmath>\n#include <compare>\n#include <complex>\n"
   "#include <concepts>\n#include <condition_variable>\n#include <csetjmp>\n#include <csignal>\n"
   "#include <cstdarg>\n#include <cstddef>\n#include <cstdint>\n#include <cstdio>\n"
   "#include <cstdlib>\n#include <cstring>\n#include <ctime>\n#include <cwchar>\n"
   "#include <cwctype>\n#include <deque>\n#include <exception>\n#include <expected>\n"
   "#include <filesystem>\n#include <forward_list>\n#include <fstream>\n"
   "#include <functional>\n#include <future>\n#include <initializer_list>\n#include <iomanip>\n"
   "#include <ios>\n#include <iosfwd>\n#include <iostream>\n#include <istream>\n"
   "#include <iterator>\n#include <latch>\n#include <limits>\n#include <list>\n"
   "#include <locale>\n#include <map>\n#include <memory>\n#include <mutex>\n"
   "#include <new>\n#include <numbers>\n#include <numeric>\n#include <optional>\n"
   "#include <ostream>\n#include <queue>\n#include <random>\n#include <ranges>\n"
   "#include <ratio>\n#include <regex>\n#include <scoped_allocator>\n#include <semaphore>\n"
   "#include <set>\n#include <shared_mutex>\n#include <source_location>\n#include <span>\n"
   "#include <sstream>\n#include <stack>\n#include <stdexcept>\n#include <stop_token>\n"
   "#include <streambuf>\n#include <string>\n#include <string_view>\n#include <syncstream>\n"
   "#include <system_error>\n#include <thread>\n#include <tuple>\n#include <type_traits>\n"
   "#include <typeindex>\n#include <typeinfo>\n#include <unordered_map>\n#include <unordered_set>\n"
   "#include <utility>\n#include <valarray>\n#include <variant>\n#include <vector>\n"
   "#include <version>\n"))

(defun contest--cpp-has-bits-p (compiler)
  "Return non-nil when COMPILER natively provides `<bits/stdc++.h>'."
  (let ((cached (assoc compiler contest--cpp-bits-cache)))
    (if cached
        (cdr cached)
      (let ((src (make-temp-file "cp-bits-" nil ".cpp"))
            (ok nil))
        (unwind-protect
            (progn
              (with-temp-file src (insert "#include <bits/stdc++.h>\nint main(){return 0;}\n"))
              (setq ok (zerop (call-process compiler nil nil nil "-fsyntax-only" src))))
          (ignore-errors (when (file-exists-p src) (delete-file src))))
        (push (cons compiler ok) contest--cpp-bits-cache)
        ok))))

(defun contest--cpp-bits-include-flags (lang bin)
  "Return `-I' fallback include flags when C++ LANG compiler BIN lacks `<bits/stdc++.h>'."
  (when (and (string= lang "cpp")
             bin
             (not (contest--cpp-has-bits-p bin)))
    (let* ((inc-dir (expand-file-name "contest-cpp-include" temporary-file-directory))
           (bits-dir (expand-file-name "bits" inc-dir))
           (header (expand-file-name "stdc++.h" bits-dir)))
      (unless (file-directory-p bits-dir)
        (make-directory bits-dir t))
      (unless (file-exists-p header)
        (let ((coding-system-for-write 'utf-8-unix))
          (with-temp-file header
            (insert (contest--cpp-bits-fallback-content)))))
      (list (concat "-I" inc-dir)))))

(defun contest--build-compile-args (lang spec bin src exe)
  "Return compiler argument list for LANG using SPEC, BIN, SRC, and EXE."
  (cond
   ((string= lang "go")
    (list "build" "-o" exe src))
   ((and (string= lang "haskell")
         (string= (contest--bin-basename bin) "ghc"))
    (list "-O2" "-o" exe src))
   (t
    (append (plist-get spec :flags)
            (contest--cpp-bits-include-flags lang bin)
            (contest--c-family-stack-flags lang)
            (when (cp--sanitizer-supported-p bin lang)
              (plist-get spec :unix-flags))
            (list src "-o" exe)))))

(defun contest--build-runner-args (lang spec bin src)
  "Return interpreter argument list for LANG using SPEC, BIN, and SRC."
  (let ((base (contest--bin-basename bin)))
    (cond
     ((string= base "deno")
      (list "run" "--allow-all" src))
     ((and (string= lang "typescript")
           (string= base "node"))
      (list "--no-warnings" "--experimental-strip-types" src))
     (t
      (append (plist-get spec :runner-args) (list src))))))

(defun contest--process-rss-kb (pid)
  "Return resident set size in KiB for PID, or nil when unavailable."
  (when (and (integerp pid) (> pid 0))
    (let ((proc-status (format "/proc/%d/status" pid)))
      (cond
       ((file-readable-p proc-status)
        (ignore-errors
          (with-temp-buffer
            (insert-file-contents proc-status)
            (when (re-search-forward "^VmRSS:[ \t]+\\([0-9]+\\)[ \t]+kB" nil t)
              (string-to-number (match-string 1))))))
       ((and (not (eq system-type 'windows-nt))
             (executable-find "ps"))
        (ignore-errors
          (with-temp-buffer
            (when (zerop (call-process "ps" nil t nil "-o" "rss=" "-p" (number-to-string pid)))
              (let ((s (string-trim (buffer-string))))
                (when (string-match-p "\\`[0-9]+\\'" s)
                  (string-to-number s)))))))
       (t nil)))))

(defun contest--stderr-oom-p (stderr-str)
  "Return non-nil when STDERR-STR indicates an out-of-memory failure."
  (and (stringp stderr-str)
       (let ((case-fold-search t))
         (string-match-p
          "std::bad_alloc\\|MemoryError\\|OutOfMemoryError\\|cannot allocate memory\\|out of memory\\|allocation of .* failed"
          stderr-str))))

(defun cp--run-process-with-timeout (cmd args input-data &optional timeout-seconds memory-limit-mb)
  "Execute CMD with ARGS feeding INPUT-DATA under TIMEOUT-SECONDS and MEMORY-LIMIT-MB."
  (let* ((timeout (or timeout-seconds contest/timeout-seconds 3.0))
         (mem-mb (if (numberp memory-limit-mb) memory-limit-mb contest/memory-limit-mb))
         (mem-limit-kb (when (and (numberp mem-mb) (> mem-mb 0))
                         (* mem-mb 1024)))
         (coding-system-for-read 'utf-8)
         (coding-system-for-write 'utf-8-unix)
         (process-environment (append '("PYTHONUTF8=1"
                                        "PYTHONIOENCODING=utf-8"
                                        "LOCAL=1"
                                        "CONTEST_LOCAL=1")
                                      process-environment))
         (payload (if (and input-data (not (string-suffix-p "\n" input-data)))
                      (concat input-data "\n")
                    (or input-data "")))
         (out-buf (generate-new-buffer " *contest-runner-out*"))
         (err-buf (generate-new-buffer " *contest-runner-err*"))
         (t0 (float-time))
         (timed-out nil)
         (memory-exceeded nil)
         (peak-rss-kb 0)
         (exit-code 0)
         (elapsed-ms 0.0)
         (err-proc nil)
         (proc nil))
    (unwind-protect
        (progn
          (setq err-proc (make-pipe-process :name "contest-runner-stderr"
                                            :buffer err-buf
                                            :coding 'utf-8
                                            :sentinel #'ignore
                                            :noquery t))
          (setq proc (make-process :name "contest-runner"
                                   :buffer out-buf
                                   :stderr err-proc
                                   :command (cons cmd args)
                                   :connection-type 'pipe
                                   :coding 'utf-8
                                   :sentinel #'ignore
                                   :noquery t))
          (when (and proc (process-live-p proc))
            (ignore-errors
              (unless (string-empty-p payload)
                (process-send-string proc payload))
              (process-send-eof proc)))
          (while (and proc
                      (process-live-p proc)
                      (not memory-exceeded)
                      (< (- (float-time) t0) timeout))
            (accept-process-output proc 0.02)
            (when (and err-proc (process-live-p err-proc))
              (accept-process-output err-proc 0.005))
            (when (and mem-limit-kb (process-live-p proc))
              (when-let* ((rss (contest--process-rss-kb (process-id proc))))
                (when (> rss peak-rss-kb)
                  (setq peak-rss-kb rss))
                (when (> rss mem-limit-kb)
                  (setq memory-exceeded t)
                  (ignore-errors (delete-process proc))
                  (accept-process-output nil 0.02)))))
          (setq elapsed-ms (* 1000.0 (- (float-time) t0)))
          (when (and proc (not memory-exceeded) (process-live-p proc))
            (setq timed-out t)
            (ignore-errors (delete-process proc))
            (accept-process-output nil 0.02))
          (when (and proc (not timed-out) (not memory-exceeded))
            (accept-process-output proc 0.005)
            (setq exit-code (process-exit-status proc))
            (let ((err-deadline (+ (float-time) 0.05)))
              (while (and err-proc
                          (process-live-p err-proc)
                          (< (float-time) err-deadline))
                (accept-process-output err-proc 0.005))))
          (let ((stderr-str (with-current-buffer err-buf (buffer-string))))
            (when (and (not timed-out)
                       (not memory-exceeded)
                       (not (zerop exit-code))
                       (contest--stderr-oom-p stderr-str))
              (setq memory-exceeded t))
            (list :timed-out timed-out
                  :memory-exceeded memory-exceeded
                  :peak-rss-kb peak-rss-kb
                  :exit-code (if (or timed-out memory-exceeded) -1 exit-code)
                  :elapsed-ms elapsed-ms
                  :output (with-current-buffer out-buf (buffer-string))
                  :stderr stderr-str)))
      (when (and proc (process-live-p proc))
        (ignore-errors (delete-process proc)))
      (when (and err-proc (process-live-p err-proc))
        (ignore-errors (delete-process err-proc)))
      (when (buffer-live-p out-buf)
        (kill-buffer out-buf))
      (when (buffer-live-p err-buf)
        (kill-buffer err-buf)))))

(defun cp--run-command-with-input (cmd args input-file output-buf)
  "Execute CMD with ARGS feeding INPUT-FILE into OUTPUT-BUF and return elapsed ms."
  (let ((start (float-time))
        (exit-code nil)
        (coding-system-for-read 'utf-8)
        (coding-system-for-write 'utf-8-unix))
    (with-current-buffer output-buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "$ %s%s%s\n\n"
                        cmd
                        (if args (concat " " (mapconcat #'identity args " ")) "")
                        (if input-file (format " < %s" (file-name-nondirectory input-file)) "")))
        (setq exit-code
              (apply #'call-process cmd input-file output-buf nil args))
        (let ((elapsed-ms (* 1000.0 (- (float-time) start))))
          (goto-char (point-max))
          (insert (format "\n\n[exit: %s | %.2f ms]\n" exit-code elapsed-ms)))))
    exit-code))

(defun cp--normalize-output (str)
  "Normalize line endings and trailing whitespace in STR for AC/WA check."
  (let* ((unix-str (replace-regexp-in-string "\r\n?" "\n" (or str "") t t))
         (lines (split-string unix-str "\n"))
         (trimmed (mapcar (lambda (l) (replace-regexp-in-string "[ \t]+\\'" "" l))
                          lines)))
    (while (and trimmed (string-empty-p (car (last trimmed))))
      (setq trimmed (butlast trimmed)))
    (mapconcat #'identity trimmed "\n")))

(defface cp/org-button-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#252529"
               :foreground "#d8dce2"
               :box (:line-width (-1 . -1) :color "#3a3a42")
               :weight semi-bold))
    (t (:foreground "cyan" :weight bold)))
  "Face for interactive Contest toolbar chips."
  :group 'tools)

(defface cp/org-button-run-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#1c3024"
               :foreground "#8fd19e"
               :box (:line-width (-1 . -1) :color "#2f5a3e")
               :weight bold))
    (t (:foreground "green" :weight bold)))
  "Face for the Run action chip in Org CP buffers."
  :group 'tools)

(defface cp/org-button-dbg-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#302718"
               :foreground "#e5c07b"
               :box (:line-width (-1 . -1) :color "#665128")
               :weight bold))
    (t (:foreground "yellow" :weight bold)))
  "Face for the Trace (stderr dbg) execution chip in Contest buffers."
  :group 'tools)

(defface cp/org-button-debug-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#282236"
               :foreground "#c5a3ff"
               :box (:line-width (-1 . -1) :color "#4f3f70")
               :weight bold))
    (t (:foreground "magenta" :weight bold)))
  "Face for the interactive runtime Debug chip in Contest buffers."
  :group 'tools)

(defface cp/org-button-copy-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#1c2b3d"
               :foreground "#72b6f5"
               :box (:line-width (-1 . -1) :color "#325278")
               :weight bold))
    (t (:foreground "blue" :weight bold)))
  "Face for the Copy action chip in Org CP buffers."
  :group 'tools)

(defface cp/org-button-hover-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#2c384a"
               :foreground "#ffffff"
               :box (:line-width (-1 . -1) :color "#569cd6")))
    (t (:background "blue" :foreground "white")))
  "Hover face for interactive Contest toolbar chips."
  :group 'tools)

(defface cp/org-status-ac-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#193022"
               :foreground "#7ec699"
               :box (:line-width (-1 . -1) :color "#2d6a4f")
               :weight bold))
    (t (:foreground "green" :weight bold)))
  "Face for Accepted status badge in Org CP buffers."
  :group 'tools)

(defface cp/org-status-warn-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#362a16"
               :foreground "#e5c07b"
               :box (:line-width (-1 . -1) :color "#7d6229")
               :weight bold))
    (t (:foreground "yellow" :weight bold)))
  "Face for TLE status badge in Contest buffers."
  :group 'tools)

(defface cp/org-status-err-face
  '((((class color) (min-colors 256))
     (:inherit default
               :background "#3b1d22"
               :foreground "#f2777a"
               :box (:line-width (-1 . -1) :color "#7a2e38")
               :weight bold))
    (t (:foreground "red" :weight bold)))
  "Face for WA/CE/RTE status badge in Contest buffers."
  :group 'tools)

(defface cp/org-divider-face
  '((((class color) (min-colors 256))
     (:foreground "#5a5a5a"))
    (t (:foreground "brightblack")))
  "Subtle vertical divider face for Contest toolbar groups."
  :group 'tools)

(defvar-local cp/org--last-status nil
  "Plist storing the latest `cp/org-run' result for the current buffer.")

(defvar contest--run-seq 0
  "Monotonic sequence counter identifying active async Contest runs.")

(defvar-local contest--active-run nil
  "Active asynchronous Contest execution state plist, or nil.")

(defvar contest/sync-execution nil
  "When non-nil, wait for asynchronous Contest runs before returning.")

(defvar-local cp/org--ui-overlays nil
  "List of virtual toolbar overlays active in the current Org CP buffer.")

(defvar-local cp/org--saved-header-line nil
  "Previous `header-line-format' saved before enabling `cp/org-ui-mode'.")

(defvar-local cp/org--saved-header-line-p nil
  "Non-nil when `cp/org--saved-header-line' captured a buffer-local value.")

(defconst contest--output-heading-re
  "^\\*[ \t]+Sa[ií]da\\(?:[ \t]+Obtida\\)?[ \t]*$"
  "Regexp matching the Contest output heading without matching `* Saída Esperada'.")

(defconst contest--cases-heading-re
  "^\\*[ \t]+Casos\\(?:[ \t]+de[ \t]+Teste\\)?\\b"
  "Regexp matching the Contest test cases heading.")

(defconst contest--worst-case-status
  '(:status ac :elapsed-ms 99.9)
  "Reference status plist for single-case responsive toolbar breakpoints.")

(defconst contest--worst-case-multi-status
  '(:status ac :elapsed-ms 99.9 :passed 9 :total 9)
  "Reference status plist for multi-case responsive toolbar breakpoints.")

(defvar-local contest--ui-revision 0
  "Monotonic revision counter invalidating responsive header-line cache.")

(defvar-local contest--toolbar-cache nil
  "Cons of ((TIER RAW-TTY REVISION) . STRING) caching header-line render.")

(defvar-local contest--header-face-cookie nil
  "Buffer-local `face-remap-add-relative' cookie for Contest `header-line'.")

(defvar-local contest-src--header-face-cookie nil
  "Buffer-local `face-remap-add-relative' cookie for `contest-src-edit-mode'.")

(defvar-local contest-src--toolbar-cache nil
  "Cons of ((TIER RAW-TTY STATUS) . STRING) caching src edit header-line.")

(defvar-local contest--debug-inject-enabled t
  "When non-nil, inject optional `* Debug' helper code on local runs.")

(defvar-local contest--timer-elapsed 0.0
  "Accumulated Contest timer seconds while paused.")

(defvar-local contest--timer-started-at nil
  "Float timestamp when active Contest timer interval started.")

(defvar-local contest--timer-running nil
  "Non-nil while the buffer Contest timer is running.")

(defvar-local contest--timer-obj nil
  "Active Emacs timer object updating the Contest timer display.")

(defvar cp/org-ui-mode nil
  "Buffer-local minor mode enabling virtual Run/Copy toolbars in Org CP buffers.")

(defun cp--org-extract-named-block (name)
  "Extract content of #+NAME: NAME example or src block in current Org buffer."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t)
          (name-re (format "^[ \t]*#\\+NAME:[ \t]*%s[ \t]*$" (regexp-quote name))))
      (when (re-search-forward name-re nil t)
        (forward-line 1)
        (when (looking-at "^[ \t]*#\\+begin_\\(example\\|src\\)\\(?:[ \t].*\\)?$")
          (let ((end-re (format "^[ \t]*#\\+end_%s[ \t]*$" (regexp-quote (match-string 1))))
                (beg (progn (forward-line 1) (point))))
            (when (re-search-forward end-re nil t)
              (string-trim-right
               (buffer-substring-no-properties beg (match-beginning 0))
               "\n"))))))))

(defun contest--extract-subtree-cases ()
  "Extract `** Caso N' subtrees under `* Casos' using positional example blocks."
  (save-excursion
    (let ((case-fold-search t)
          (cases nil))
      (goto-char (point-min))
      (when (re-search-forward contest--cases-heading-re nil t)
        (let ((sec-beg (min (point-max) (1+ (line-end-position))))
              (sec-end (if (re-search-forward "^\\*[ \t]+" nil t)
                           (match-beginning 0)
                         (point-max))))
          (goto-char sec-beg)
          (while (re-search-forward "^\\*\\*+[ \t]+Caso[ \t]+\\([A-Za-z0-9]+\\)\\b.*$" sec-end t)
            (let* ((heading-pos (match-beginning 0))
                   (case-id (match-string 1))
                   (sub-beg (min sec-end (1+ (line-end-position))))
                   (sub-end (save-excursion
                              (goto-char sub-beg)
                              (if (re-search-forward "^\\*\\{1,2\\}[ \t]+" sec-end t)
                                  (match-beginning 0)
                                sec-end)))
                   (blocks nil))
              (save-excursion
                (goto-char sub-beg)
                (while (re-search-forward "^[ \t]*#\\+begin_\\(example\\|src\\)\\(?:[ \t].*\\)?$" sub-end t)
                  (let* ((block-type (match-string 1))
                         (end-re (format "^[ \t]*#\\+end_%s[ \t]*$" (regexp-quote block-type)))
                         (body-beg (progn (forward-line 1) (point))))
                    (when (re-search-forward end-re sub-end t)
                      (push (string-trim-right
                             (buffer-substring-no-properties body-beg (match-beginning 0))
                             "\n")
                            blocks)))))
              (setq blocks (nreverse blocks))
              (when blocks
                (push (list :id case-id
                            :name (concat "case-" case-id "-in")
                            :pos heading-pos
                            :heading-pos heading-pos
                            :input (nth 0 blocks)
                            :expected (nth 1 blocks))
                      cases))
              (goto-char sub-end)))))
      (nreverse cases))))

(defun cp--org-extract-test-cases ()
  "Extract `** Caso N' subtrees or legacy `case-N-in/out' and `input*/expected*' blocks."
  (or (contest--extract-subtree-cases)
      (save-excursion
        (goto-char (point-min))
        (let ((case-fold-search t)
              (name-re "^[ \t]*#\\+NAME:[ \t]*\\(?:case[-_]?\\([A-Za-z0-9]+\\)[-_]in\\|input\\([-_]?[A-Za-z0-9]+\\)?\\)[ \t]*$")
              (cases nil))
          (while (re-search-forward name-re nil t)
            (let* ((name-pos (match-beginning 0))
                   (paired-id (match-string 1))
                   (suffix (or (match-string 2) ""))
                   (raw-id (or paired-id
                               (replace-regexp-in-string "\\`[-_]+" "" suffix)))
                   (clean-id (if (string-empty-p raw-id) "1" raw-id))
                   (heading-pos
                    (save-excursion
                      (goto-char name-pos)
                      (let ((bound (save-excursion (forward-line -2) (line-beginning-position))))
                        (when (re-search-backward
                               (format "^\\*+[ \t]+Caso[ \t]+%s\\b.*$" (regexp-quote clean-id))
                               bound t)
                          (match-beginning 0))))))
              (forward-line 1)
              (when (looking-at "^[ \t]*#\\+begin_\\(example\\|src\\)\\(?:[ \t].*\\)?$")
                (let ((end-re (format "^[ \t]*#\\+end_%s[ \t]*$" (regexp-quote (match-string 1))))
                      (beg (progn (forward-line 1) (point))))
                  (when (re-search-forward end-re nil t)
                    (let* ((input-str (string-trim-right
                                       (buffer-substring-no-properties beg (match-beginning 0))
                                       "\n"))
                           (exp-str
                            (cond
                             (paired-id
                              (or (cp--org-extract-named-block (concat "case-" clean-id "-out"))
                                  (cp--org-extract-named-block (concat "case_" clean-id "_out"))
                                  (cp--org-extract-named-block (concat "expected-" clean-id))
                                  (cp--org-extract-named-block (concat "expected_" clean-id))))
                             ((string-empty-p suffix)
                              (or (cp--org-extract-named-block "expected")
                                  (cp--org-extract-named-block "expected-1")
                                  (cp--org-extract-named-block "expected_1")))
                             (t
                              (or (cp--org-extract-named-block (concat "expected" suffix))
                                  (cp--org-extract-named-block (concat "expected-" clean-id))
                                  (cp--org-extract-named-block (concat "expected_" clean-id))
                                  (cp--org-extract-named-block (concat "expected" clean-id)))))))
                      (push (list :id (if (string-empty-p clean-id) "default" clean-id)
                                  :name (if paired-id
                                            (concat "case-" clean-id "-in")
                                          (concat "input" suffix))
                                  :pos name-pos
                                  :heading-pos (or heading-pos name-pos)
                                  :input input-str
                                  :expected exp-str)
                            cases)))))))
          (nreverse cases)))))

(defun cp--org-extract-solutions ()
  "Extract ordered list of solution `#+begin_src' blocks in current buffer."
  (save-excursion
    (let ((case-fold-search t)
          (block-re "^[ \t]*#\\+begin_src[ \t]+\\([^ \t\n]+\\).*$")
          (sec-beg (point-min))
          (sec-end (point-max))
          (sols nil)
          (idx 0))
      (goto-char (point-min))
      (when (re-search-forward "^\\*+[ \t]+Solu[cç][aã]o\\b.*$" nil t)
        (setq sec-beg (min (point-max) (1+ (line-end-position))))
        (setq sec-end (if (re-search-forward "^\\*[ \t]+" nil t)
                          (match-beginning 0)
                        (point-max))))
      (goto-char sec-beg)
      (while (re-search-forward block-re sec-end t)
        (let* ((begin-pos (match-beginning 0))
               (raw-lang (match-string 1))
               (canon (or (cp--normalize-org-lang raw-lang)
                          (downcase raw-lang)))
               (name nil)
               (name-pos nil)
               (heading-pos nil)
               (heading-id nil)
               (code-beg (progn (forward-line 1) (point))))
          (save-excursion
            (goto-char begin-pos)
            (when (zerop (forward-line -1))
              (when (looking-at "^[ \t]*#\\+NAME:[ \t]*\\([^ \t\n]+\\)[ \t]*$")
                (setq name (match-string 1)
                      name-pos (match-beginning 0))))
            (goto-char (or name-pos begin-pos))
            (skip-chars-backward " \t\n")
            (beginning-of-line)
            (when (and (>= (point) sec-beg)
                       (looking-at "^\\*\\*+[ \t]+Solu[cç][aã]o[ \t]+\\([A-Za-z0-9]+\\)\\b.*$"))
              (setq heading-pos (match-beginning 0)
                    heading-id (match-string 1))))
          (when (re-search-forward "^[ \t]*#\\+end_src[ \t]*$" sec-end t)
            (setq idx (1+ idx))
            (let* ((end-pos (match-end 0))
                   (code-end (match-beginning 0))
                   (raw-id (or heading-id
                               (when name
                                 (replace-regexp-in-string "\\`sol[-_]?" "" name t))))
                   (id (if (and raw-id (not (string-empty-p raw-id)))
                           raw-id
                         (number-to-string idx))))
              (push (list :id id
                          :index idx
                          :lang canon
                          :raw-lang raw-lang
                          :name name
                          :name-pos name-pos
                          :heading-pos heading-pos
                          :begin-pos begin-pos
                          :code-beg code-beg
                          :code-end code-end
                          :end-pos end-pos
                          :code (buffer-substring-no-properties code-beg code-end))
                    sols)))))
      (nreverse sols))))

(defun cp--org-solution-bounds (&optional sol-id)
  "Return solution plist for SOL-ID, solution at point, or the first solution."
  (let ((sols (cp--org-extract-solutions))
        (pt (point)))
    (cond
     (sol-id
      (seq-find (lambda (s)
                  (or (string= (plist-get s :id) sol-id)
                      (equal (plist-get s :name) sol-id)))
                sols))
     ((seq-find (lambda (s)
                  (let ((lo (or (plist-get s :name-pos) (plist-get s :begin-pos)))
                        (hi (plist-get s :end-pos)))
                    (and (>= pt lo) (<= pt hi))))
                sols))
     (t (car sols)))))

(defun cp--org-extract-solution (&optional sol-id)
  "Return (LANG . CODE) for SOL-ID, solution at point, or first solution."
  (when-let* ((bounds (cp--org-solution-bounds sol-id)))
    (cons (plist-get bounds :lang)
          (plist-get bounds :code))))

(defun cp--org-extract-debug-block (&optional target-lang)
  "Extract optional `* Debug' `#+begin_src' block matching TARGET-LANG."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t)
          (block-re "^[ \t]*#\\+begin_src\\(?:[ \t]+\\([^ \t\n]+\\)\\)?.*$"))
      (when (re-search-forward "^\\*+[ \t]+Debug\\b.*$" nil t)
        (let ((sec-end (save-excursion
                         (if (re-search-forward "^\\*[ \t]+" nil t)
                             (match-beginning 0)
                           (point-max)))))
          (forward-line 1)
          (when (re-search-forward block-re sec-end t)
            (let* ((raw-lang (match-string 1))
                   (canon (when raw-lang
                            (or (cp--normalize-org-lang raw-lang)
                                (downcase raw-lang))))
                   (code-beg (progn (forward-line 1) (point))))
              (when (and (or (null canon)
                             (null target-lang)
                             (string= canon target-lang))
                         (re-search-forward "^[ \t]*#\\+end_src[ \t]*$" sec-end t))
                (string-trim-right
                 (buffer-substring-no-properties code-beg (match-beginning 0))
                 "\n")))))))))

(defun cp--org-combine-with-debug (lang code debug-code)
  "Combine CODE for LANG with optional DEBUG-CODE for local execution only."
  (if (or (null debug-code) (string-empty-p (string-trim debug-code)))
      code
    (cond
     ((string= lang "java")
      (concat code "\n\n" debug-code))
     ((and (string= lang "go")
           (string-match "\\`\\(?:[ \t]*\n\\)*[ \t]*package[ \t]+[^\n]+\n?" code))
      (let ((pkg-end (match-end 0)))
        (concat (substring code 0 pkg-end)
                "\n"
                debug-code
                "\n\n"
                (substring code pkg-end))))
     (t
      (concat debug-code "\n\n" code)))))

(defun contest--ensure-dbg-noop (lang code mode)
  "Guarantee compile-time/no-op `dbg' stub for LANG CODE in MODE (`run' or `copy').
Returns (RESULT-CODE . INJECTED-P)."
  (let* ((spec (cdr (assoc lang cp/org-languages-alist)))
         (call-re (plist-get spec :dbg-call-re))
         (def-re (plist-get spec :dbg-def-re))
         (noop (plist-get spec (if (eq mode 'copy) :dbg-noop-copy :dbg-noop-run))))
    (if (and call-re noop
             (string-match-p call-re code)
             (or (null def-re) (not (string-match-p def-re code))))
        (cons (cp--org-combine-with-debug lang code noop) t)
      (cons code nil))))

(defun cp--org-strip-balanced-block (code header-re)
  "Remove block starting with HEADER-RE and balanced braces from CODE."
  (with-temp-buffer
    (insert code)
    (goto-char (point-min))
    (when (re-search-forward header-re nil t)
      (let ((start (match-beginning 0)))
        (goto-char start)
        (when (search-forward "{" nil t)
          (let ((depth 1))
            (while (and (> depth 0) (not (eobp)))
              (let ((ch (char-after)))
                (cond
                 ((eq ch ?{) (setq depth (1+ depth)))
                 ((eq ch ?}) (setq depth (1- depth)))))
              (forward-char 1))
            (when (zerop depth)
              (delete-region start (point)))))))
    (string-trim (buffer-string))))

(defun cp--org-strip-harness (lang code)
  "Strip local driver harness from CODE for LANG when `Solution' or `twoSum' exists."
  (let ((src (or code "")))
    (if (not (string-match-p "\\b\\(class\\|impl\\|func\\)[ \t]+\\(Solution\\|[a-zA-Z0-9_]+\\)\\b" src))
        src
      (pcase lang
        ("python"
         (string-trim
          (replace-regexp-in-string
           "\n*if[ \t]+__name__[ \t]*==[ \t]*['\"]__main__['\"][ \t]*:\\(?:.\\|\n\\)*\\'"
           ""
           src)))
        ((or "cpp" "c")
         (let ((clean (cp--org-strip-balanced-block
                       src "^[ \t]*int[ \t]+main[ \t]*([^)]*)[ \t\n]*{")))
           (setq clean (replace-regexp-in-string "^[ \t]*#[ \t]*include[ \t]+[^\n]*\n?" "" clean))
           (setq clean (replace-regexp-in-string "^[ \t]*using[ \t]+namespace[ \t]+std;[ \t]*\n?" "" clean))
           (string-trim clean)))
        ("rust"
         (cp--org-strip-balanced-block
          src "^[ \t]*fn[ \t]+main[ \t]*([^)]*)[ \t\n]*{"))
        ("go"
         (let ((clean (cp--org-strip-balanced-block
                       src "^[ \t]*func[ \t]+main[ \t]*([^)]*)[ \t\n]*{")))
           (setq clean (replace-regexp-in-string "^[ \t]*package[ \t]+main[ \t]*\n?" "" clean))
           (string-trim clean)))
        ("java"
         (let ((clean (cp--org-strip-balanced-block
                       src "^[ \t]*public[ \t]+class[ \t]+Main[ \t\n]*{")))
           (cp--org-strip-balanced-block
            clean "^[ \t]*public[ \t]+static[ \t]+void[ \t]+main[ \t]*([^)]*)[ \t\n]*{")))
        (_ src)))))

(defun cp--org-wa-diff-summary (actual expected)
  "Return 1-line summary of the first mismatch between ACTUAL and EXPECTED."
  (let* ((a-lines (split-string (cp--normalize-output actual) "\n"))
         (e-lines (split-string (cp--normalize-output expected) "\n"))
         (n (max (length a-lines) (length e-lines)))
         (i 0)
         (diff nil))
    (while (and (< i n) (not diff))
      (let ((al (or (nth i a-lines) "<EOF>"))
            (el (or (nth i e-lines) "<EOF>")))
        (unless (string= al el)
          (setq diff (format "Linha %d: obtido %S vs esperado %S" (1+ i) al el))))
      (setq i (1+ i)))
    diff))

(defun cp--org-update-output-section (status elapsed-ms actual expected &optional body-override stderr-str)
  "Update or insert `* Saída' in current Contest buffer cleanly.
Records judge STATUS, ELAPSED-MS duration, ACTUAL output, EXPECTED diff,
BODY-OVERRIDE, or STDERR-STR debug stream."
  (let* ((label (pcase status
                  ('ac "AC (Accepted)")
                  ('wa "WA (Wrong Answer)")
                  ('ce "CE (Compile Error)")
                  ('rte "RTE (Runtime Error)")
                  ('tle "TLE (Time Limit Exceeded)")
                  ('mle "MLE (Memory Limit Exceeded)")
                  (_ "OK (Executed)")))
         (trimmed-err (string-trim-right (or stderr-str "") "\n"))
         (wa-diff (when (eq status 'wa)
                    (cp--org-wa-diff-summary actual expected)))
         (body (or body-override
                   (concat
                    (format "* Saída\nStatus: %s | Tempo: %.2f ms\n\n" label elapsed-ms)
                    "#+begin_example\n"
                    (string-trim-right (or actual "") "\n")
                    "\n#+end_example\n"
                    (if (eq status 'wa)
                        (concat "\nEsperado:\n#+begin_example\n"
                                (string-trim-right (or expected "") "\n")
                                "\n#+end_example\n"
                                (if wa-diff (concat "\nDiff: " wa-diff "\n") ""))
                      "")
                    (if (not (string-empty-p trimmed-err))
                        (concat "\nDebug (stderr):\n#+begin_example\n"
                                trimmed-err
                                "\n#+end_example\n")
                      "")))))
    (save-excursion
      (goto-char (point-min))
      (if (let ((case-fold-search t))
            (re-search-forward contest--output-heading-re nil t))
          (let ((start (match-beginning 0))
                (end (if (re-search-forward "^\\*[ \t]+" nil t)
                         (match-beginning 0)
                       (point-max))))
            (delete-region start end)
            (goto-char start)
            (insert body))
        (goto-char (point-max))
        (unless (bolp) (insert "\n"))
        (unless (or (bobp) (eq (char-before (1- (point))) ?\n))
          (insert "\n"))
        (insert body))))
  (let ((buf (current-buffer)))
    (dolist (win (get-buffer-window-list buf nil t))
      (unless (eq win (selected-window))
        (with-selected-window win
          (goto-char (point-min))
          (when (let ((case-fold-search t))
                  (re-search-forward contest--output-heading-re nil t))
            (beginning-of-line)
            (recenter 0)))))))

(defun cp--org-format-multi-case-body (status passed total total-ms results &optional sol-label)
  "Format `* Saída' body for multi-case run with RESULTS and optional SOL-LABEL."
  (let* ((head-label (pcase status
                       ('ac (format "AC (Accepted %d/%d)" passed total))
                       ('wa (format "WA (Wrong Answer %d/%d)" passed total))
                       ('ce "CE (Compile Error)")
                       ('rte (format "RTE (Runtime Error %d/%d)" passed total))
                       ('tle (format "TLE (Time Limit Exceeded %d/%d)" passed total))
                       ('mle (format "MLE (Memory Limit Exceeded %d/%d)" passed total))
                       (_ (format "OK (%d/%d)" passed total))))
         (header (format "* Saída\n%sStatus: %s | Tempo: %.2f ms\n\n"
                         (if sol-label (concat sol-label " | ") "")
                         head-label total-ms))
         (case-blocks nil))
    (dolist (res results)
      (let* ((id (plist-get res :id))
             (st (plist-get res :status))
             (ms (plist-get res :elapsed-ms))
             (act (string-trim-right (or (plist-get res :actual) "") "\n"))
             (err-s (string-trim-right (or (plist-get res :stderr) "") "\n"))
             (exp (plist-get res :expected))
             (wa-diff (when (and (eq st 'wa) exp)
                        (cp--org-wa-diff-summary act exp))))
        (push (concat
               (format "** Caso %s: %s (%.2f ms)\n#+begin_example\n%s\n#+end_example\n"
                       id (upcase (symbol-name st)) ms act)
               (if (and (eq st 'wa) exp)
                   (concat (format "\nEsperado:\n#+begin_example\n%s\n#+end_example\n"
                                   (string-trim-right exp "\n"))
                           (if wa-diff (format "\nDiff: %s\n" wa-diff) ""))
                 "")
               (if (not (string-empty-p err-s))
                   (format "\nDebug (stderr):\n#+begin_example\n%s\n#+end_example\n" err-s)
                 ""))
              case-blocks)))
    (concat header (mapconcat #'identity (nreverse case-blocks) "\n"))))

(defun cp/org-ui-clear-overlays ()
  "Remove all virtual toolbar overlays from current buffer."
  (when (boundp 'cp/org--ui-overlays)
    (dolist (ov cp/org--ui-overlays)
      (when (overlayp ov)
        (delete-overlay ov)))
    (setq cp/org--ui-overlays nil)))

(defun cp/org--raw-tty-p ()
  "Return non-nil when selected frame is a raw kernel console TTY."
  (and (fboundp 'display-raw-tty-p)
       (display-raw-tty-p (selected-frame))))

(defun cp/org--icon (fn name face raw-tty fallback)
  "Render Nerd Icon via FN for NAME and FACE unless RAW-TTY; else FALLBACK."
  (let ((glyph (when (and (not raw-tty) (display-graphic-p) (fboundp fn))
                 (let ((nerd-icons-scale-factor 1.0))
                   (ignore-errors (funcall fn name :v-adjust -0.02))))))
    (if (and (stringp glyph) (not (string-empty-p glyph)))
        (let* ((icon-family (or (bound-and-true-p nerd-icons-font-family)
                                (and (fboundp 'interface/resolve-nerd-icons-font)
                                     (interface/resolve-nerd-icons-font))
                                "Symbols Nerd Font"))
               (merged (list :inherit face
                             :family icon-family
                             :height 1.05
                             :weight 'normal)))
          (propertize glyph 'face merged 'font-lock-face merged))
      (propertize fallback 'face face))))

(defun cp/org--make-chip (icon text help action &optional face secondary-action)
  "Build clickable propertized toolbar chip ICON + TEXT with HELP, ACTION, and FACE.
When SECONDARY-ACTION is non-nil, bind right-click (`mouse-3') to invoke it."
  (let* ((chip-face (or face 'cp/org-button-face))
         (map (make-sparse-keymap))
         (has-icon (and (stringp icon) (not (string-empty-p icon))))
         (has-text (and (stringp text) (not (string-empty-p text))))
         (invoke-target (lambda (target prefix)
                          (let ((current-prefix-arg prefix))
                            (if (commandp target)
                                (call-interactively target)
                              (funcall target)))))
         (down-invoker (lambda (_event)
                         (interactive "e")
                         (setq prefix-arg current-prefix-arg)))
         (mouse-invoker (lambda (event)
                          (interactive "e")
                          (let ((prefix current-prefix-arg))
                            (when-let* ((win (posn-window (event-start event))))
                              (when (window-live-p win)
                                (select-window win)))
                            (funcall invoke-target action prefix))))
         (right-invoker (when secondary-action
                          (lambda (event)
                            (interactive "e")
                            (when-let* ((win (posn-window (event-start event))))
                              (when (window-live-p win)
                                (select-window win)))
                            (funcall invoke-target
                                     secondary-action
                                     (when (eq secondary-action action) '(4))))))
         (kbd-invoker (lambda ()
                        (interactive)
                        (funcall invoke-target action current-prefix-arg)))
         (chip (concat
                (propertize " " 'face chip-face)
                (if has-icon icon "")
                (if (and has-icon has-text)
                    (propertize " " 'face chip-face)
                  "")
                (if has-text
                    (propertize (concat text " ") 'face chip-face)
                  (propertize " " 'face chip-face)))))
    (define-key map [down-mouse-1] down-invoker)
    (define-key map [header-line down-mouse-1] down-invoker)
    (define-key map [mouse-1] mouse-invoker)
    (define-key map [header-line mouse-1] mouse-invoker)
    (when right-invoker
      (define-key map [down-mouse-3] #'ignore)
      (define-key map [header-line down-mouse-3] #'ignore)
      (define-key map [mouse-3] right-invoker)
      (define-key map [header-line mouse-3] right-invoker))
    (define-key map (kbd "RET") kbd-invoker)
    (define-key map (kbd "<return>") kbd-invoker)
    (add-text-properties 0 (length chip)
                         (list 'mouse-face 'cp/org-button-hover-face
                               'pointer 'hand
                               'help-echo help
                               'local-map map
                               'keymap map)
                         chip)
    chip))

(defun cp/org--status-chip (raw-tty &optional tier)
  "Build status badge chip from `cp/org--last-status' for RAW-TTY and TIER."
  (let* ((st (plist-get cp/org--last-status :status))
         (ms (or (plist-get cp/org--last-status :elapsed-ms) 0.0))
         (passed (plist-get cp/org--last-status :passed))
         (total (plist-get cp/org--last-status :total))
         (compact-p (memq tier '(compact icons)))
         (count-str (if (and total (> total 1) passed)
                        (format " %d/%d" passed total)
                      ""))
         (badge (lambda (face icon-fn icon-name fb text help)
                  (cp/org--make-chip
                   (cp/org--icon icon-fn icon-name face raw-tty fb)
                   text
                   help
                   #'contest-run
                   face
                   #'contest-toggle-split))))
    (cond
     ((eq st 'running)
      (cp/org--make-chip
       (cp/org--icon #'nerd-icons-codicon "nf-cod-sync" 'cp/org-status-warn-face raw-tty "...")
       (if compact-p "..." "Running...")
       (if (fboundp 'emacs/format-help-echo)
           (emacs/format-help-echo "C-c C-p x" "Executando em segundo plano" "clique para cancelar" "dividir saída")
         "[C-c C-p x] Executando em segundo plano")
       #'contest-cancel-run
       'cp/org-status-warn-face
       #'contest-toggle-split))
     ((null st)
      (funcall badge 'cp/org-button-face #'nerd-icons-codicon "nf-cod-circle" "*"
               "--"
               (if (fboundp 'emacs/format-help-echo)
                   (emacs/format-help-echo "F2" "Status" "nenhuma execução registrada" "dividir saída")
                 "[F2] Status")))
     ((memq st '(ac ok))
      (funcall badge 'cp/org-status-ac-face #'nerd-icons-codicon "nf-cod-pass_filled" "OK"
               (if compact-p
                   (upcase (symbol-name st))
                 (format "%s%s %.1fms" (upcase (symbol-name st)) count-str ms))
               (if (fboundp 'emacs/format-help-echo)
                   (emacs/format-help-echo "F2" (format "Última execução: %s%s" (upcase (symbol-name st)) count-str) (format "%.1fms · clique para reexecutar" ms) "dividir saída")
                 (format "[F2] Última execução: %s" (upcase (symbol-name st))))))
     ((eq st 'tle)
      (funcall badge 'cp/org-status-warn-face #'nerd-icons-codicon "nf-cod-watch" "TLE"
               (if compact-p
                   "TLE"
                 (format "TLE%s %.1fms" count-str ms))
               (if (fboundp 'emacs/format-help-echo)
                   (emacs/format-help-echo "F2" (format "Tempo limite excedido%s" count-str) (format "%.1fms · clique para reexecutar" ms) "dividir saída")
                 "[F2] TLE")))
     ((eq st 'mle)
      (funcall badge 'cp/org-status-warn-face #'nerd-icons-codicon "nf-cod-warning" "MLE"
               (if compact-p
                   "MLE"
                 (format "MLE%s %.1fms" count-str ms))
               (if (fboundp 'emacs/format-help-echo)
                   (emacs/format-help-echo "F2" (format "Limite de memória excedido%s" count-str) (format "%s MiB · clique para reexecutar" (or contest/memory-limit-mb "?")) "dividir saída")
                 "[F2] MLE")))
     (t
      (funcall badge 'cp/org-status-err-face #'nerd-icons-codicon "nf-cod-error" "ERR"
               (if compact-p
                   (upcase (symbol-name st))
                 (format "%s%s %.1fms" (upcase (symbol-name st)) count-str ms))
               (if (fboundp 'emacs/format-help-echo)
                   (emacs/format-help-echo "F2" (format "Última execução: %s%s" (upcase (symbol-name st)) count-str) (format "%.1fms · clique para reexecutar" ms) "dividir saída")
                 (format "[F2] Última execução: %s" (upcase (symbol-name st)))))))))

(defun contest--timer-current-seconds ()
  "Return current elapsed seconds for the buffer Contest timer."
  (+ (or contest--timer-elapsed 0.0)
     (if (and contest--timer-running contest--timer-started-at)
         (max 0.0 (- (float-time) contest--timer-started-at))
       0.0)))

(defun contest--timer-formatted ()
  "Return human-readable `MM:SS' or `H:MM:SS' Contest timer string."
  (let* ((secs (floor (contest--timer-current-seconds)))
         (hrs (/ secs 3600))
         (mins (/ (mod secs 3600) 60))
         (rem (mod secs 60)))
    (if (> hrs 0)
        (format "%d:%02d:%02d" hrs mins rem)
      (format "%02d:%02d" mins rem))))

(defun contest--timer-stop-object ()
  "Cancel live Contest timer object in current buffer without losing elapsed time."
  (when (timerp contest--timer-obj)
    (cancel-timer contest--timer-obj))
  (setq contest--timer-obj nil))

(defun contest--timer-tick (buf)
  "Refresh Contest header-line timer readout in live BUF."
  (if (not (buffer-live-p buf))
      nil
    (with-current-buffer buf
      (when (and contest--timer-running
                 (or (derived-mode-p 'contest-mode)
                     (bound-and-true-p cp/org-ui-mode)))
        (cl-incf contest--ui-revision)
        (setq contest--toolbar-cache nil)
        (force-mode-line-update)))))

(defun contest-timer-reset ()
  "Stop Contest timer and reset elapsed time to zero."
  (interactive)
  (contest--timer-stop-object)
  (setq contest--timer-running nil
        contest--timer-started-at nil
        contest--timer-elapsed 0.0)
  (contest-ui-refresh)
  (message "Contest: cronômetro zerado"))

(defun contest-timer-toggle (&optional reset)
  "Toggle Contest timer play/pause; reset to 00:00 when RESET is non-nil."
  (interactive "P")
  (if reset
      (contest-timer-reset)
    (if contest--timer-running
        (progn
          (setq contest--timer-elapsed (contest--timer-current-seconds)
                contest--timer-started-at nil
                contest--timer-running nil)
          (contest--timer-stop-object)
          (contest-ui-refresh)
          (message "Contest: cronômetro pausado (%s)" (contest--timer-formatted)))
      (contest--timer-stop-object)
      (setq contest--timer-started-at (float-time)
            contest--timer-running t
            contest--timer-obj (run-with-timer 1.0 1.0 #'contest--timer-tick (current-buffer)))
      (contest-ui-refresh)
      (message "Contest: cronômetro iniciado"))))

(defun contest--short-lang (lang)
  "Return compact display tag for Contest language LANG."
  (pcase lang
    ("python" "py")
    ("cpp" "c++")
    ("javascript" "js")
    ("typescript" "ts")
    ("haskell" "hs")
    ("rust" "rs")
    (_ lang)))

(defun contest--buffer-title ()
  "Return Org `#+TITLE:' of current Contest buffer, or nil when generic."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t))
      (when (re-search-forward "^#\\+TITLE:[ \t]*\\(.+\\)$" (min (point-max) 512) t)
        (let ((title (string-trim (match-string-no-properties 1))))
          (unless (or (string-empty-p title) (string= title "Problema"))
            title))))))

(defun contest--center-context-meta (&optional raw-tty)
  "Return subtle metadata string (title, iconized case/solution counts) for ultra center zone."
  (let* ((title (contest--buffer-title))
         (case-count (length (cp--org-extract-test-cases)))
         (sol-count (length (cp--org-extract-solutions)))
         (case-icon (cp/org--icon #'nerd-icons-codicon "nf-cod-beaker" 'cp/org-divider-face raw-tty "C:"))
         (sol-icon (cp/org--icon #'nerd-icons-codicon "nf-cod-code" 'cp/org-divider-face raw-tty "S:"))
         (sep (propertize " · " 'face 'cp/org-divider-face))
         (parts nil))
    (when title
      (push (propertize (if (> (length title) 22)
                            (concat (substring title 0 21) "…")
                          title)
                        'face 'cp/org-divider-face)
            parts))
    (when (> case-count 0)
      (push (concat case-icon
                    (propertize (format " %d %s" case-count (if (= case-count 1) "caso" "casos"))
                                'face 'cp/org-divider-face))
            parts))
    (when (> sol-count 0)
      (push (concat sol-icon
                    (propertize (format " %d %s" sol-count (if (= sol-count 1) "sol" "sols"))
                                'face 'cp/org-divider-face))
            parts))
    (when parts
      (concat (propertize "  ·  " 'face 'cp/org-divider-face)
              (mapconcat #'identity (nreverse parts) sep)))))

(defun contest--center-compact-counts (&optional raw-tty)
  "Return compact iconized case/solution counters for non-ultra tiers when space allows."
  (let* ((case-count (length (cp--org-extract-test-cases)))
         (sol-count (length (cp--org-extract-solutions)))
         (case-icon (cp/org--icon #'nerd-icons-codicon "nf-cod-beaker" 'cp/org-divider-face raw-tty "C"))
         (sol-icon (cp/org--icon #'nerd-icons-codicon "nf-cod-code" 'cp/org-divider-face raw-tty "S"))
         (parts nil))
    (when (> case-count 0)
      (push (concat case-icon (propertize (format " %d" case-count) 'face 'cp/org-divider-face))
            parts))
    (when (> sol-count 0)
      (push (concat sol-icon (propertize (format " %d" sol-count) 'face 'cp/org-divider-face))
            parts))
    (when parts
      (concat (propertize "  " 'face 'cp/org-divider-face)
              (mapconcat #'identity (nreverse parts)
                         (propertize "  " 'face 'cp/org-divider-face))))))

(defun contest--toolbar-zones (&optional tier)
  "Return plist (:left :center :right :sep) for Contest toolbar at TIER."
  (let* ((tier (pcase tier ('ultra 'ultra) ('compact 'compact) ('icons 'icons) (_ 'wide)))
         (wide-p (memq tier '(ultra wide)))
         (ultra-p (eq tier 'ultra))
         (narrow-p (eq tier 'icons))
         (raw-tty (cp/org--raw-tty-p))
         (sol (cp--org-extract-solution))
         (lang (or (car sol) "none"))
         (tc-label (contest--active-toolchain-label lang))
         (lang-label (cond
                      ((and ultra-p tc-label (not (string= tc-label lang)))
                       (format "%s (%s)" lang tc-label))
                      (wide-p lang)
                      (t (contest--short-lang lang))))
         (sp " ")
         (sep (cond (raw-tty " | ")
                    (wide-p (concat "  " (propertize "│" 'face 'cp/org-divider-face) "  "))
                    (t (concat " " (propertize "│" 'face 'cp/org-divider-face) " "))))
         (icon (lambda (fn name face fb) (cp/org--icon fn name face raw-tty fb)))
         (timer-chip
          (cp/org--make-chip
           (funcall icon #'nerd-icons-codicon
                    (if contest--timer-running "nf-cod-debug_pause" "nf-cod-watch")
                    (if contest--timer-running 'cp/org-button-run-face 'cp/org-button-face)
                    "T")
           (unless narrow-p (contest--timer-formatted))
           "[C-c C-p t] Cronômetro — pausar/retomar (clique direito: zerar)"
           #'contest-timer-toggle
           (if contest--timer-running 'cp/org-button-run-face 'cp/org-button-face)
           #'contest-timer-reset))
         (run-group
          (concat
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-play" 'cp/org-button-run-face ">")
            (unless narrow-p "Run")
            "[F2] Executar solução — modo limpo (clique direito: todas as soluções)"
            #'contest-run
            'cp/org-button-run-face
            #'contest-run-all)
           sp
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-beaker" 'cp/org-button-dbg-face "T")
            (unless narrow-p "Trace")
            "[F3] Executar Trace (dbg) — injeta * Debug (clique direito: todas as soluções)"
            #'contest-run-debug
            'cp/org-button-dbg-face
            #'contest-run-debug-all)
           sp
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-debug" 'cp/org-button-debug-face "D")
            (unless narrow-p "Debug")
            "[F4] Debugger interativo — pausa na entrada (clique direito: escolher motor)"
            #'contest-debug
            'cp/org-button-debug-face
            #'contest-debug)))
         (copy-group
          (concat
           (cp/org--make-chip
            (funcall icon #'nerd-icons-mdicon "nf-md-content_copy" 'cp/org-button-copy-face "#")
            (unless narrow-p "Copy")
            "[F5] Copiar código completo — Codeforces / AtCoder (clique direito: todas em Markdown)"
            #'contest-copy
            'cp/org-button-copy-face
            #'contest-copy-all)
           sp
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-code" 'cp/org-button-copy-face "{}")
            (unless narrow-p "Solution")
            "[F6] Copiar apenas Solution — LeetCode sem main (clique direito: todas em Markdown)"
            #'contest-copy-solution
            'cp/org-button-copy-face
            #'contest-copy-all-solutions)))
         (lang-chip
          (cp/org--make-chip
           (funcall icon #'nerd-icons-mdicon "nf-md-swap_horizontal" 'cp/org-button-face "<>")
           lang-label
           (if tc-label
               (format "[F8] Trocar linguagem / toolchain (%s) — altera * Solução (clique direito: adicionar solução)"
                       tc-label)
             "[F8] Trocar linguagem / toolchain — altera * Solução (clique direito: adicionar solução)")
           #'contest-switch-language
           nil
           #'contest-add-solution))
         (center-group
          (if ultra-p
              (concat lang-chip (or (contest--center-context-meta raw-tty) ""))
            lang-chip))
         (center-extra
          (unless ultra-p
            (contest--center-compact-counts raw-tty)))
         (state-group
          (concat timer-chip sp (cp/org--status-chip raw-tty tier))))
    (list :left (concat run-group sep copy-group)
          :center center-group
          :center-extra center-extra
          :right state-group
          :sep sep)))

(defun cp/org--toolbar-string (&optional tier)
  "Render responsive Contest top header-line toolbar for TIER."
  (let ((zones (contest--toolbar-zones tier)))
    (mapconcat #'identity
               (list (plist-get zones :left)
                     (plist-get zones :center)
                     (plist-get zones :right))
               (plist-get zones :sep))))

(defun contest--rendered-columns (str)
  "Return display column width of rendered toolbar string STR."
  (string-width str))

(defun contest--tier-min-columns (tier)
  "Return minimum display columns required for 3-zone layout at TIER."
  (let* ((zones (contest--toolbar-zones tier))
         (lw (contest--rendered-columns (plist-get zones :left)))
         (cw (contest--rendered-columns (plist-get zones :center)))
         (rw (contest--rendered-columns (plist-get zones :right))))
    (+ 1 lw 2 cw 2 rw 1)))

(defun contest--choose-toolbar-tier (avail render-fn &optional tiers)
  "Choose stable responsive toolbar tier for AVAIL columns using RENDER-FN.
Evaluates TIERS (default `(ultra wide compact icons)') against
`contest--worst-case-status' and a fixed timer so clicking the status badge
or running code never shifts toolbar tiers."
  (let ((chosen 'icons)
        (found nil)
        (cp/org--last-status (if (> (length (cp--org-extract-test-cases)) 1)
                                 contest--worst-case-multi-status
                               contest--worst-case-status))
        (contest--timer-elapsed 0.0)
        (contest--timer-running nil)
        (contest--timer-started-at nil))
    (dolist (tier (or tiers '(ultra wide compact icons)))
      (unless found
        (let ((needed (if (eq render-fn #'contest--tier-min-columns)
                          (contest--tier-min-columns tier)
                        (contest--rendered-columns (concat " " (funcall render-fn tier))))))
          (when (or (eq tier 'icons)
                    (<= needed avail))
            (setq chosen tier
                  found t)))))
    chosen))

(defun contest--3zone-pads (avail left center right lw cw rw)
  "Return `(PAD-CENTER . PAD-RIGHT)' display strings for 3-zone header layout.
Uses exact pixel geometry anchored at `left-fringe' (window x=0) on GUI
frames (Emacs 29+) so alignment is immune to `display-line-numbers-mode'
and both outer margins and inner gaps around CENTER are pixel-symmetric;
falls back to column geometry on TTY or older Emacs."
  (if (and (display-graphic-p) (fboundp 'string-pixel-width) (> (frame-char-width) 1))
      (let* ((char-px (max 1 (frame-char-width)))
             (div-px (or (ignore-errors (window-right-divider-width)) 0))
             (bar-px (- (window-pixel-width) div-px))
             (left-end-px (+ char-px (string-pixel-width left)))
             (right-px (string-pixel-width right))
             (center-px (string-pixel-width center))
             (right-start-px (- bar-px char-px right-px))
             (free-gap-px (- right-start-px left-end-px)))
        (when (>= free-gap-px (+ center-px (* 2 char-px)))
          (let ((center-x-px (+ left-end-px (/ (- free-gap-px center-px) 2))))
            (cons (propertize " " 'display `(space :align-to (+ left-fringe (,center-x-px))))
                  (propertize " " 'display `(space :align-to (+ left-fringe (,right-start-px))))))))
    (let* ((left-end (+ 1 lw))
           (right-start (- avail rw 1))
           (free-gap (- right-start left-end)))
      (when (>= free-gap (+ cw 2))
        (let ((center-col (+ left-end (/ (- free-gap cw) 2))))
          (cons (propertize " " 'display `(space :align-to ,center-col))
                (propertize " " 'display `(space :align-to (- right ,(+ rw 1))))))))))

(defun contest--header-lead-space ()
  "Return leading outer-margin spacer matching right-edge `char-px' gap."
  (if (and (display-graphic-p) (fboundp 'string-pixel-width) (> (frame-char-width) 1))
      (let ((char-px (max 1 (frame-char-width))))
        (propertize " " 'display `(space :align-to (+ left-fringe (,char-px)))))
    " "))

(defun contest--format-3zone-header (avail tier)
  "Format Contest header-line for AVAIL columns at TIER with 3-zone alignment.
Applies left / center / right layout across ALL tiers (`ultra', `wide',
`compact', and `icons'), centering the middle zone inside the free gap
between the end of the left zone and the start of the right zone."
  (let* ((zones (contest--toolbar-zones tier))
         (left (plist-get zones :left))
         (base-center (plist-get zones :center))
         (center-extra (plist-get zones :center-extra))
         (right (plist-get zones :right))
         (lw (contest--rendered-columns left))
         (rw (contest--rendered-columns right))
         (left-end (+ 1 lw))
         (right-start (- avail rw 1))
         (free-gap (- right-start left-end))
         (center-with-extra (if center-extra (concat base-center center-extra) base-center))
         (cw-extra (contest--rendered-columns center-with-extra))
         (center (if (and center-extra (>= free-gap (+ cw-extra 2)))
                     center-with-extra
                   base-center))
         (cw (contest--rendered-columns center))
         (pads (contest--3zone-pads avail left center right lw cw rw)))
    (if pads
        (concat (contest--header-lead-space) left (car pads) center (cdr pads) right)
      (concat " " left " " center " " right))))

(defun contest--header-line-eval ()
  "Return cached width-adaptive header-line string for the current window."
  (let* ((avail (max 20 (or (ignore-errors (window-width)) 120)))
         (raw-tty (cp/org--raw-tty-p))
         (gui-p (display-graphic-p))
         (win-px (when gui-p (ignore-errors (window-pixel-width))))
         (sb-on (when gui-p (nth 1 (ignore-errors (window-scroll-bars)))))
         (key (list avail win-px sb-on raw-tty gui-p contest--ui-revision)))
    (if (equal key (car contest--toolbar-cache))
        (cdr contest--toolbar-cache)
      (let* ((tier (contest--choose-toolbar-tier avail #'contest--tier-min-columns))
             (chosen (contest--format-3zone-header avail tier)))
        (setq contest--toolbar-cache (cons key chosen))
        chosen))))

(defun contest--make-heading-overlay (pos chips raw-tty)
  "Attach contextual CHIPS via `after-string' overlay at POS honoring RAW-TTY."
  (when (and pos (integerp pos) (<= pos (point-max)))
    (let* ((sep (if raw-tty " " " "))
           (body (mapconcat #'identity (delq nil chips) sep))
           (ov (make-overlay pos pos nil t nil)))
      (overlay-put ov 'cp-org-ui t)
      (overlay-put ov 'after-string (concat (if raw-tty "  " "   ") body))
      (push ov cp/org--ui-overlays)
      ov)))

(defun contest--apply-block-overlays ()
  "Display semantic labels (`input', `expected', `output', `stderr') on example blocks."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t)
          (section 'none))
      (while (not (eobp))
        (cond
         ((looking-at "^\\*[ \t]+")
          (setq section
                (cond
                 ((looking-at contest--cases-heading-re) 'cases)
                 ((looking-at "^\\*[ \t]+Entrada\\b") 'input)
                 ((looking-at "^\\*[ \t]+Sa[ií]da[ \t]+Esperada\\b") 'expected)
                 ((looking-at contest--output-heading-re) 'output)
                 (t 'other))))
         ((and (memq section '(cases input expected output))
               (looking-at "^[ \t]*#\\+begin_example[ \t]*$"))
          (let* ((beg-bol (line-beginning-position))
                 (beg-eol (line-end-position))
                 (prev-line (save-excursion
                              (forward-line -1)
                              (while (and (not (bobp))
                                          (looking-at "^[ \t]*\\(?:#\\+NAME:.*\\)?$"))
                                (forward-line -1))
                              (string-trim (buffer-substring-no-properties
                                            (line-beginning-position)
                                            (line-end-position)))))
                 (label (cond
                         ((string-match-p "\\`Entrada:?\\'" prev-line) "input")
                         ((string-match-p "\\`Esperado:?\\'" prev-line) "expected")
                         ((string-match-p "\\`Debug (stderr):?\\'" prev-line) "stderr")
                         ((eq section 'input) "input")
                         ((eq section 'expected) "expected")
                         ((eq section 'output) "output")
                         (t "input")))
                 (ov-beg (make-overlay beg-bol beg-eol)))
            (overlay-put ov-beg 'cp-org-block-ui t)
            (overlay-put ov-beg 'priority 100)
            (overlay-put ov-beg 'display (propertize label 'face 'cp/org-divider-face))
            (push ov-beg cp/org--ui-overlays)
            (when (re-search-forward "^[ \t]*#\\+end_example[ \t]*$" nil t)
              (let ((ov-end (make-overlay (match-beginning 0) (match-end 0))))
                (overlay-put ov-end 'cp-org-block-ui t)
                (overlay-put ov-end 'priority 100)
                (overlay-put ov-end 'display (propertize "───" 'face 'cp/org-divider-face))
                (push ov-end cp/org--ui-overlays))))))
        (forward-line 1)))))

(defun contest--highlight-output-verdicts ()
  "Apply subtle semantic color overlays to verdicts inside `* Saída'."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t))
      (when (re-search-forward contest--output-heading-re nil t)
        (let ((sec-end (save-excursion
                         (if (re-search-forward "^\\*[ \t]+" nil t)
                             (match-beginning 0)
                           (point-max))))
              (case-fold-search nil))
          (while (re-search-forward
                  "\\(?:Status: \\|Caso [A-Za-z0-9]+: \\|Solu[cç][aã]o [A-Za-z0-9]+ ([^)]+): \\)\\(\\(?:AC\\|OK\\|WA\\|CE\\|RTE\\|TLE\\|MLE\\)\\(?: ([^)]+)\\)?\\)"
                  sec-end t)
            (let* ((verdict (match-string-no-properties 1))
                   (face (cond
                          ((or (string-prefix-p "AC" verdict)
                               (string-prefix-p "OK" verdict))
                           'cp/org-status-ac-face)
                          ((or (string-prefix-p "TLE" verdict)
                               (string-prefix-p "MLE" verdict))
                           'cp/org-status-warn-face)
                          (t 'cp/org-status-err-face)))
                   (ov (make-overlay (match-beginning 1) (match-end 1))))
              (overlay-put ov 'cp-org-ui t)
              (overlay-put ov 'face face)
              (push ov cp/org--ui-overlays))))))))

(defun contest-ui-refresh ()
  "Refresh responsive header-line toolbar and contextual heading overlays."
  (when (or (derived-mode-p 'contest-mode)
            (bound-and-true-p cp/org-ui-mode))
    (cp/org-ui-clear-overlays)
    (cl-incf contest--ui-revision)
    (setq contest--toolbar-cache nil)
    (when (and (display-graphic-p)
               (null contest--header-face-cookie)
               (require 'face-remap nil t)
               (fboundp 'face-remap-add-relative))
      (setq contest--header-face-cookie
            (face-remap-add-relative
             'header-line
             :background "#1b1b1c"
             :box '(:line-width (-1 . 4) :color "#1b1b1c"))))
    (setq header-line-format '(:eval (contest--header-line-eval)))
    (let ((raw-tty (cp/org--raw-tty-p))
          (sols (cp--org-extract-solutions))
          (cases (cp--org-extract-test-cases))
          (case-fold-search t))
      (save-excursion
        (goto-char (point-min))
        (when (re-search-forward "^\\*[ \t]+\\(?:Casos\\(?:[ \t]+de[ \t]+Teste\\)?\\|Entrada\\)\\b.*$" nil t)
          (contest--make-heading-overlay
           (line-end-position)
           (list
            (cp/org--make-chip
             (cp/org--icon #'nerd-icons-codicon "nf-cod-add" 'cp/org-button-face raw-tty "+")
             (if raw-tty "+Case" "Case")
             "[F9] Adicionar caso — insere par entrada/esperado (C-c C-p +)"
             #'contest-add-case)
            (when (>= (length cases) 2)
              (cp/org--make-chip
               (cp/org--icon #'nerd-icons-codicon "nf-cod-remove" 'cp/org-button-face raw-tty "-")
               (if raw-tty "-Case" "Case")
               "[C-c C-p -] Remover caso — remove o último caso de teste"
               #'contest-remove-case)))
           raw-tty))
        (goto-char (point-min))
        (when (re-search-forward "^\\*[ \t]+Solu[cç][aã]o\\b.*$" nil t)
          (contest--make-heading-overlay
           (line-end-position)
           (list
            (cp/org--make-chip
             (cp/org--icon #'nerd-icons-codicon "nf-cod-edit" 'cp/org-button-face raw-tty "E")
             "Code"
             "[F7] Editar código — abre buffer nativo com LSP/Tree-sitter (C-c ')"
             #'contest-edit-code)
            (cp/org--make-chip
             (cp/org--icon #'nerd-icons-codicon "nf-cod-add" 'cp/org-button-face raw-tty "+")
             "Sol"
             "[C-c C-p s] Adicionar solução — cria alternativa neste caderno"
             #'contest-add-solution)
            (when (>= (length sols) 2)
              (cp/org--make-chip
               (cp/org--icon #'nerd-icons-codicon "nf-cod-remove" 'cp/org-button-face raw-tty "-")
               "Sol"
               "[C-c C-p S] Remover solução — remove a última alternativa"
               #'contest-remove-solution))
            (cp/org--make-chip
             (cp/org--icon #'nerd-icons-codicon "nf-cod-discard" 'cp/org-button-face raw-tty "!")
             "Reset"
             "[F11] Reiniciar caderno — recria template (clique direito: só código)"
             #'contest-reset
             nil
             #'contest-reset-solution))
           raw-tty))
        (goto-char (point-min))
        (when (re-search-forward "^\\*[ \t]+Debug\\b.*$" nil t)
          (contest--make-heading-overlay
           (line-end-position)
           (list
            (cp/org--make-chip
             (cp/org--icon #'nerd-icons-codicon "nf-cod-beaker" 'cp/org-button-dbg-face raw-tty "T")
             "Trace"
             "[F3] Executar Trace (dbg) — injeta este bloco e exibe stderr"
             #'contest-run-debug
             'cp/org-button-dbg-face))
           raw-tty))
        (goto-char (point-min))
        (when (re-search-forward contest--output-heading-re nil t)
          (contest--make-heading-overlay
           (line-end-position)
           (list
            (cp/org--make-chip
             (cp/org--icon #'nerd-icons-codicon "nf-cod-clear_all" 'cp/org-button-face raw-tty "~")
             "Clear"
             "[F10] Limpar saída — esvazia seção de resultados (C-c C-p k)"
             #'contest-clear-output)
            (cp/org--make-chip
             (cp/org--icon #'nerd-icons-codicon "nf-cod-split_horizontal" 'cp/org-button-face raw-tty "|")
             "Split"
             "[F12] Dividir saída — alterna janela dedicada"
             #'contest-toggle-split))
           raw-tty)))
      (when (> (length cases) 1)
        (dolist (c cases)
          (let* ((id (plist-get c :id))
                 (pos (or (plist-get c :heading-pos) (plist-get c :pos)))
                 (eol (save-excursion (goto-char pos) (line-end-position)))
                 (cid id))
            (contest--make-heading-overlay
             eol
             (list
              (cp/org--make-chip
               (cp/org--icon #'nerd-icons-codicon "nf-cod-play" 'cp/org-button-run-face raw-tty ">")
               (format "Run #%s" id)
               (format "[Mouse-1] Executar caso %s — modo limpo" id)
               (lambda () (contest-run cid))
               'cp/org-button-run-face)
              (cp/org--make-chip
               (cp/org--icon #'nerd-icons-codicon "nf-cod-beaker" 'cp/org-button-dbg-face raw-tty "T")
               (format "Trace #%s" id)
               (format "[Mouse-1] Executar caso %s com Trace (dbg) — saída em stderr" id)
               (lambda () (contest-run-debug cid))
               'cp/org-button-dbg-face))
             raw-tty))))
      (when (> (length sols) 1)
        (dolist (s sols)
          (let* ((sid (plist-get s :id))
                 (bpos (or (plist-get s :heading-pos) (plist-get s :begin-pos)))
                 (eol (save-excursion (goto-char bpos) (line-end-position)))
                 (target-id sid))
            (contest--make-heading-overlay
             eol
             (list
              (cp/org--make-chip
               (cp/org--icon #'nerd-icons-codicon "nf-cod-play" 'cp/org-button-run-face raw-tty ">")
               (format "Run #%s" sid)
               (format "[Mouse-1] Executar solução %s — modo limpo" sid)
               (lambda () (contest-run nil target-id))
               'cp/org-button-run-face)
              (cp/org--make-chip
               (cp/org--icon #'nerd-icons-codicon "nf-cod-beaker" 'cp/org-button-dbg-face raw-tty "T")
               (format "Trace #%s" sid)
               (format "[Mouse-1] Executar solução %s com Trace (dbg) — saída em stderr" sid)
               (lambda () (contest-run-debug nil target-id))
               'cp/org-button-dbg-face)
              (cp/org--make-chip
               (cp/org--icon #'nerd-icons-codicon "nf-cod-debug" 'cp/org-button-debug-face raw-tty "D")
               (format "Debug #%s" sid)
               (if (fboundp 'emacs/format-help-echo)
                   (emacs/format-help-echo "Mouse-1" (format "Depurar solução %s" sid) "debugger interativo" "escolher motor")
                 (format "[Mouse-1] Depurar solução %s" sid))
               (lambda () (contest-debug nil target-id))
               'cp/org-button-debug-face
               (lambda ()
                 (let ((backend (intern (completing-read
                                         (if (fboundp 'emacs/format-prompt)
                                             (emacs/format-prompt "Debugger backend" "auto")
                                           "Debugger backend [auto]: ")
                                         '("auto" "dape" "gud" "realgud" "terminal")
                                         nil t nil nil "auto"))))
                   (contest-debug nil target-id backend)))))
             raw-tty))))
      (contest--apply-block-overlays)
  (contest--highlight-output-verdicts))))

(defalias 'cp/org-ui-refresh #'contest-ui-refresh)

(defun cp/org-copy (&optional solution-only)
  "Copy solution source code to clipboard; strip driver when SOLUTION-ONLY."
  (interactive "P")
  (let ((sol (cp--org-extract-solution)))
    (unless sol
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução"))
    (let* ((lang (car sol))
           (raw (string-trim-right (cdr sol) "\n"))
           (stripped (if solution-only (cp--org-strip-harness lang raw) raw))
           (guarded (contest--ensure-dbg-noop lang stripped 'copy))
           (text (car guarded))
           (stub-note (if (cdr guarded) " (stub dbg no-op incluído)" "")))
      (kill-new text)
      (when (and (display-graphic-p) (fboundp 'gui-set-selection))
        (ignore-errors (gui-set-selection 'CLIPBOARD text)))
      (message "%s"
               (cond
                ((and solution-only (string= stripped raw))
                 (format "CP Org: código completo copiado%s (sem harness/Solution para filtrar, %d linhas)"
                         stub-note
                         (length (split-string text "\n"))))
                (solution-only
                 (format "CP Org: Solution copiado sem harness%s (%d linhas, %d chars)"
                         stub-note
                         (length (split-string text "\n"))
                         (length text)))
                (t
                 (format "CP Org: código completo copiado%s (%d linhas, %d chars)"
                         stub-note
                         (length (split-string text "\n"))
                         (length text)))))
      text)))

(defun cp/org-copy-solution ()
  "Copy only the solution class/function without local harness to clipboard."
  (interactive)
  (cp/org-copy t))

(defun contest-copy-all (&optional solution-only)
  "Copy all solution blocks formatted as clean Markdown to clipboard.
When SOLUTION-ONLY is non-nil, strip local harness from each solution."
  (interactive "P")
  (let ((sols (cp--org-extract-solutions)))
    (unless sols
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução"))
    (let* ((title (contest--buffer-title))
           (fence (make-string 3 ?`))
           (sections
            (mapcar
             (lambda (s)
               (let* ((sid (plist-get s :id))
                      (lang (plist-get s :lang))
                      (raw (string-trim-right (plist-get s :code) "\n"))
                      (stripped (if solution-only (cp--org-strip-harness lang raw) raw))
                      (text (car (contest--ensure-dbg-noop lang stripped 'copy))))
                 (format "## Solução %s (%s)\n\n%s%s\n%s\n%s"
                         sid lang fence lang text fence)))
             sols))
           (md (concat (if title (format "# %s\n\n" title) "")
                       (mapconcat #'identity sections "\n\n")
                       "\n")))
      (kill-new md)
      (when (and (display-graphic-p) (fboundp 'gui-set-selection))
        (ignore-errors (gui-set-selection 'CLIPBOARD md)))
      (message "Contest: %d %s em Markdown (%d chars)"
               (length sols)
               (if (= (length sols) 1) "solução copiada" "soluções copiadas")
               (length md))
      md)))

(defun contest-copy-all-solutions ()
  "Copy all stripped `Solution' blocks formatted as Markdown to clipboard."
  (interactive)
  (contest-copy-all t))

(defun contest--title-from-filename (file)
  "Derive clean problem title from FILE name, falling back to \"Problema\"."
  (if (and file (not (string-empty-p file)))
      (let* ((base (file-name-nondirectory file))
             (clean (replace-regexp-in-string
                     "\\.\\(?:contest\\|cp\\)\\(?:\\.org\\)?\\'"
                     "" base t)))
        (if (string-empty-p clean)
            "Problema"
          (if (string= clean base)
              (let ((stem (file-name-sans-extension base)))
                (if (string-empty-p stem) "Problema" stem))
            clean)))
    "Problema"))

(defun cp--org-template-string (lang &optional title)
  "Return canonical Contest notebook text for LANG with optional TITLE."
  (let* ((target-lang (or (cp--normalize-org-lang (or lang "python"))
                          "python"))
         (spec (cdr (assoc target-lang cp/org-languages-alist)))
         (starter (or (plist-get spec :starter) ""))
         (clean-title (if (and title (not (string-empty-p title)))
                          title
                        "Problema")))
    (format
     (concat "#+TITLE: %s\n"
             "#+CONTEST: t\n\n"
             "* Enunciado\n\n"
             "* Casos\n\n"
             "** Caso 1\n\n"
             "Entrada:\n#+begin_example\n\n#+end_example\n\n"
             "Esperado:\n#+begin_example\n\n#+end_example\n\n"
             "* Solução\n\n"
             "** Solução 1\n\n"
             "#+begin_src %s\n%s\n#+end_src\n\n"
             "* Saída\n")
     clean-title
     target-lang
     starter)))

(defun cp--org-insert-section-in-order (heading-line block-text &optional following-res)
  "Insert HEADING-LINE + BLOCK-TEXT before the earliest heading in FOLLOWING-RES."
  (let ((case-fold-search t)
        (earliest-pos nil))
    (dolist (re following-res)
      (goto-char (point-min))
      (when (re-search-forward re nil t)
        (let ((pos (match-beginning 0)))
          (when (or (null earliest-pos) (< pos earliest-pos))
            (setq earliest-pos pos)))))
    (if earliest-pos
        (progn
          (goto-char earliest-pos)
          (skip-chars-backward " \t\n")
          (let ((content-end (point)))
            (delete-region content-end earliest-pos)
            (goto-char content-end)
            (unless (bobp) (insert "\n\n"))
            (let ((sec-start (point)))
              (insert heading-line "\n" block-text "\n\n")
              sec-start)))
      (goto-char (point-max))
      (skip-chars-backward " \t\n")
      (delete-region (point) (point-max))
      (unless (bobp) (insert "\n\n"))
      (let ((sec-start (point)))
        (insert heading-line "\n" block-text "\n")
        sec-start))))

(defun cp/org-switch-language (&optional lang bin)
  "Switch `* Solução' to LANG and optional BIN toolchain, preserving code on toolchain-only change."
  (interactive
   (let ((pair (contest--read-language-and-toolchain
                "Linguagem / toolchain: "
                (or (car (cp--org-extract-solution)) contest/default-language "python"))))
     (list (car pair) (cdr pair))))
  (let* ((target-lang (or (cp--normalize-org-lang (or lang "python"))
                          "python"))
         (spec (cdr (assoc target-lang cp/org-languages-alist)))
         (_ (unless spec
              (user-error "Linguagem '%s' não registrada em cp/org-languages-alist" lang)))
         (starter (or (plist-get spec :starter) ""))
         (bounds (cp--org-solution-bounds))
         (same-lang-p (and bounds (string= (plist-get bounds :lang) target-lang))))
    (when bin
      (setf (alist-get target-lang contest--toolchain-overrides nil nil #'string=) bin))
    (cond
     ((and same-lang-p bin)
      nil)
     (bounds
      (save-excursion
        (goto-char (plist-get bounds :begin-pos))
        (delete-region (plist-get bounds :begin-pos) (plist-get bounds :end-pos))
        (insert (format "#+begin_src %s\n%s\n#+end_src" target-lang starter))))
     ((string-empty-p (string-trim (buffer-string)))
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (cp--org-template-string target-lang
                                         (contest--title-from-filename buffer-file-name))))
      (goto-char (point-min))
      (when (re-search-forward "^#\\+begin_src " nil t)
        (forward-line 1)))
     (t
      (save-excursion
        (cp--org-insert-section-in-order
         "* Solução"
         (format "\n** Solução 1\n\n#+begin_src %s\n%s\n#+end_src" target-lang starter)
         (list "^\\*[ \t]+Debug\\b" contest--output-heading-re)))))
    (setq cp/org--last-status nil)
    (contest-ui-refresh)
    (let ((tc (contest--active-toolchain-label target-lang)))
      (if (and same-lang-p tc)
          (message "Contest: toolchain de %s alterado para %s" target-lang tc)
        (if (and tc (not (string= tc target-lang)))
            (message "Contest: linguagem alterada para %s (%s)" target-lang tc)
          (message "Contest: linguagem alterada para %s" target-lang))))
    target-lang))

(defun contest-add-solution (&optional lang bin)
  "Append an alternative `sol-N' solution block in `* Solução' for LANG and optional BIN."
  (interactive
   (let ((pair (contest--read-language-and-toolchain
                "Linguagem / toolchain da solução extra: "
                (or (car (cp--org-extract-solution))
                    contest/default-language
                    "python"))))
     (list (car pair) (cdr pair))))
  (let* ((fallback-lang (or (car (cp--org-extract-solution))
                            contest/default-language
                            "python"))
         (target-lang (or (cp--normalize-org-lang (or lang fallback-lang))
                          "python"))
         (spec (cdr (assoc target-lang cp/org-languages-alist)))
         (_ (unless spec
              (user-error "Linguagem '%s' não registrada em cp/org-languages-alist" lang)))
         (starter (or (plist-get spec :starter) ""))
         (_ (when bin
              (setf (alist-get target-lang contest--toolchain-overrides nil nil #'string=) bin)))
         (sols (cp--org-extract-solutions))
         (max-idx (max 1 (length sols))))
    (dolist (s sols)
      (let ((id (plist-get s :id)))
        (when (string-match "\\`[0-9]+\\'" id)
          (setq max-idx (max max-idx (string-to-number id))))))
    (let* ((next-idx (if (null sols) 1 (1+ max-idx)))
           (sol-name (format "sol-%d" next-idx))
           (block (format "** Solução %d\n\n#+begin_src %s\n%s\n#+end_src"
                          next-idx target-lang starter))
           (cursor-pos nil))
      (save-excursion
        (goto-char (point-min))
        (if (let ((case-fold-search t))
              (re-search-forward "^\\*[ \t]+Solu[cç][aã]o\\b.*$" nil t))
            (let* ((head-end (line-end-position))
                   (next-head (let ((case-fold-search t))
                                (if (re-search-forward "^\\*[ \t]+" nil t)
                                    (match-beginning 0)
                                  (point-max))))
                   (at-eof (= next-head (point-max))))
              (goto-char next-head)
              (skip-chars-backward " \t\n")
              (let ((content-end (max head-end (point))))
                (delete-region content-end next-head)
                (goto-char content-end)
                (insert (if (= content-end head-end) "\n" "\n\n")
                        block
                        (if at-eof "\n" "\n\n"))
                (when (search-backward "#+begin_src" content-end t)
                  (forward-line 1)
                  (setq cursor-pos (point)))))
          (let ((sec-start (cp--org-insert-section-in-order
                            "* Solução" block
                            (list "^\\*[ \t]+Debug\\b" contest--output-heading-re))))
            (goto-char sec-start)
            (when (search-forward "#+begin_src" nil t)
              (forward-line 1)
              (setq cursor-pos (point))))))
      (when (and (called-interactively-p 'any) cursor-pos)
        (goto-char cursor-pos))
      (setq cp/org--last-status nil)
      (contest-ui-refresh)
      (message "Contest: Solução %d (%s) adicionada" next-idx target-lang)
      sol-name)))

(defun contest-remove-solution ()
  "Remove the last solution block when 2 or more solutions exist."
  (interactive)
  (let ((sols (cp--org-extract-solutions)))
    (when (<= (length sols) 1)
      (user-error "Mantendo pelo menos 1 solução no notebook"))
    (let* ((last-sol (car (last sols)))
           (last-id (plist-get last-sol :id))
           (beg (or (plist-get last-sol :heading-pos)
                    (plist-get last-sol :name-pos)
                    (plist-get last-sol :begin-pos)))
           (end (min (point-max) (1+ (plist-get last-sol :end-pos)))))
      (save-excursion
        (delete-region beg end)
        (goto-char beg)
        (skip-chars-backward " \t\n")
        (let ((ws-start (point)))
          (skip-chars-forward " \t\n")
          (delete-region ws-start (point))
          (unless (or (eobp) (= ws-start (point-min)))
            (insert (if (looking-at "[ \t]*#\\+NAME:\\|[ \t]*#\\+begin_src\\|\\*[ \t]+")
                        "\n\n"
                      "\n")))))
      (setq cp/org--last-status nil)
      (contest-ui-refresh)
      (message "Contest: solução #%s removida" last-id)
      last-id)))

(defun contest--ensure-debug-section ()
  "Create `* Debug' with starter snippet when missing; return t if created."
  (let ((has-debug
         (save-excursion
           (goto-char (point-min))
           (let ((case-fold-search t))
             (re-search-forward "^\\*+[ \t]+Debug\\b" nil t)))))
    (if has-debug
        nil
      (let* ((lang (or (car (cp--org-extract-solution))
                       contest/default-language
                       "python"))
             (spec (cdr (assoc lang cp/org-languages-alist)))
             (dbg-starter (or (plist-get spec :debug-starter) ""))
             (block (format "#+begin_src %s\n%s\n#+end_src" lang dbg-starter))
             (pos nil))
        (save-excursion
          (setq pos (cp--org-insert-section-in-order
                     "* Debug" block (list contest--output-heading-re))))
        pos))))

(defun contest-toggle-debug-inject ()
  "Create or toggle the optional `* Debug' code injection section."
  (interactive)
  (let ((created-pos (contest--ensure-debug-section)))
    (if created-pos
        (let ((lang (or (car (cp--org-extract-solution))
                        contest/default-language
                        "python")))
          (setq contest--debug-inject-enabled t)
          (when (called-interactively-p 'any)
            (goto-char created-pos)
            (when (search-forward "#+begin_src" nil t)
              (forward-line 1)))
          (contest-ui-refresh)
          (message "Contest: seção * Debug criada (%s)" lang))
      (setq contest--debug-inject-enabled (not contest--debug-inject-enabled))
      (contest-ui-refresh)
      (message "Contest: bloco * Debug %s"
               (if contest--debug-inject-enabled "ativado (On)" "desativado (Off)")))
    contest--debug-inject-enabled))

(defun cp/org-reset (&optional code-only)
  "Reset entire Contest notebook cleanly, preserving language and title.
When CODE-ONLY is non-nil (prefix argument), reset only the `* Solução' block."
  (interactive "P")
  (if code-only
      (call-interactively #'cp/org-reset-solution)
    (let* ((sol (cp--org-extract-solution))
           (lang (or (car sol) contest/default-language "python")))
      (when (or (not (called-interactively-p 'any))
                (y-or-n-p (format "Reiniciar notebook inteiro (%s)? " lang)))
        (let ((inhibit-read-only t))
          (erase-buffer)
          (insert (cp--org-template-string lang
                                           (contest--title-from-filename buffer-file-name))))
        (setq cp/org--last-status nil)
        (goto-char (point-min))
        (when (re-search-forward "^#\\+begin_src " nil t)
          (forward-line 1))
        (contest-ui-refresh)
        (message "CP Org: notebook reiniciado (%s)" lang)
        lang))))

(defun cp/org-reset-solution ()
  "Reset `* Solução' block to the starter template of its current language."
  (interactive)
  (let* ((bounds (cp--org-solution-bounds))
         (_ (unless bounds
              (user-error "Nenhum bloco #+begin_src encontrado em * Solução")))
         (lang (plist-get bounds :lang))
         (spec (cdr (assoc lang cp/org-languages-alist)))
         (starter (or (plist-get spec :starter) "")))
    (when (or (not (called-interactively-p 'any))
              (y-or-n-p (format "Restaurar template inicial de %s? " lang)))
      (save-excursion
        (goto-char (plist-get bounds :code-beg))
        (delete-region (plist-get bounds :code-beg) (plist-get bounds :code-end))
        (insert starter "\n"))
      (setq cp/org--last-status nil)
      (contest-ui-refresh)
      (message "CP Org: solução %s restaurada" lang)
      lang)))

(defun cp/org-clear-output ()
  "Clear `* Saída' contents when present and reset cached judge badge."
  (interactive)
  (let ((has-output-section
         (save-excursion
           (goto-char (point-min))
           (let ((case-fold-search t))
             (re-search-forward contest--output-heading-re nil t)))))
    (if has-output-section
        (progn
          (cp--org-update-output-section 'ok 0.0 "" nil "* Saída\n")
          (setq cp/org--last-status nil)
          (contest-ui-refresh)
          (message "CP Org: saída limpa"))
      (setq cp/org--last-status nil)
      (contest-ui-refresh)
      (message "Contest: nenhuma seção * Saída para limpar"))))

(defun cp--org-append-block-in-section (heading-re block-text fallback-heading &optional following-res)
  "Append BLOCK-TEXT cleanly under HEADING-RE section with normalized spacing.
Inserts FALLBACK-HEADING before FOLLOWING-RES in canonical order when missing.
Returns example body position."
  (let ((case-fold-search t)
        (body-pos nil))
    (goto-char (point-min))
    (if (re-search-forward heading-re nil t)
        (let* ((head-end (line-end-position))
               (next-head (if (re-search-forward "^\\*[ \t]+" nil t)
                              (match-beginning 0)
                            (point-max)))
               (at-eof (= next-head (point-max))))
          (goto-char next-head)
          (skip-chars-backward " \t\n")
          (let* ((content-end (max head-end (point)))
                 (ins-start content-end))
            (delete-region content-end next-head)
            (goto-char content-end)
            (insert (if (= content-end head-end) "\n" "\n\n")
                    block-text
                    (if at-eof "\n" "\n\n"))
            (save-excursion
              (when (search-backward "#+begin_example" ins-start t)
                (forward-line 1)
                (setq body-pos (point))))))
      (let ((sec-start (cp--org-insert-section-in-order
                        fallback-heading block-text following-res)))
        (save-excursion
          (goto-char sec-start)
          (when (search-forward "#+begin_example" nil t)
            (forward-line 1)
            (setq body-pos (point))))))
    body-pos))

(defun cp--org-delete-named-block (names)
  "Delete first block whose `#+NAME:' matches any string in NAMES."
  (save-excursion
    (let ((case-fold-search t)
          (deleted nil))
      (dolist (name names)
        (unless deleted
          (goto-char (point-min))
          (when (re-search-forward
                 (format "^[ \t]*#\\+NAME:[ \t]*%s[ \t]*$" (regexp-quote name))
                 nil t)
            (let ((beg (match-beginning 0)))
              (forward-line 1)
              (when (looking-at "^[ \t]*#\\+begin_\\(example\\|src\\)\\(?:[ \t].*\\)?$")
                (let ((end-re (format "^[ \t]*#\\+end_%s[ \t]*$" (regexp-quote (match-string 1)))))
                  (forward-line 1)
                  (when (re-search-forward end-re nil t)
                    (let ((end (min (point-max) (1+ (match-end 0)))))
                      (delete-region beg end)
                      (goto-char beg)
                      (skip-chars-backward " \t\n")
                      (let ((ws-start (point)))
                        (skip-chars-forward " \t\n")
                        (delete-region ws-start (point))
                        (unless (or (eobp) (= ws-start (point-min)))
                          (insert (if (looking-at "[ \t]*#\\+NAME:\\|\\*[ \t]+")
                                      "\n\n"
                                    "\n"))))
                      (setq deleted t)))))))))
      deleted)))

(defun contest--delete-case-subtree (id)
  "Delete `** Caso ID' subtree under `* Casos' cleanly; return non-nil if found."
  (save-excursion
    (let ((case-fold-search t))
      (goto-char (point-min))
      (when (re-search-forward
             (format "^\\*\\*+[ \t]+Caso[ \t]+%s\\b.*$" (regexp-quote id))
             nil t)
        (let* ((beg (match-beginning 0))
               (end (if (re-search-forward "^\\*\\{1,2\\}[ \t]+" nil t)
                        (match-beginning 0)
                      (point-max))))
          (delete-region beg end)
          (goto-char beg)
          (skip-chars-backward " \t\n")
          (let ((ws-start (point)))
            (skip-chars-forward " \t\n")
            (delete-region ws-start (point))
            (unless (or (eobp) (= ws-start (point-min)))
              (insert "\n\n")))
          t)))))

(defun cp/org-add-case ()
  "Append paired `** Caso N' (`case-N-in/out') or legacy `input-N/expected-N'."
  (interactive)
  (let* ((cases (cp--org-extract-test-cases))
         (max-idx 1)
         (legacy-p (save-excursion
                     (let ((case-fold-search t))
                       (and (progn (goto-char (point-min))
                                   (re-search-forward "^\\*[ \t]+Entrada\\b" nil t))
                            (not (progn (goto-char (point-min))
                                        (re-search-forward contest--cases-heading-re nil t))))))))
    (dolist (c cases)
      (let ((id (plist-get c :id)))
        (when (string-match "\\`[0-9]+\\'" id)
          (setq max-idx (max max-idx (string-to-number id))))))
    (let ((next-idx (if (null cases) 1 (max 2 (1+ max-idx)))))
      (if legacy-p
          (let* ((in-name (format "input-%d" next-idx))
                 (exp-name (format "expected-%d" next-idx))
                 (in-block (format "#+NAME: %s\n#+begin_example\n\n#+end_example" in-name))
                 (exp-block (format "#+NAME: %s\n#+begin_example\n\n#+end_example" exp-name))
                 (cursor-pos nil))
            (save-excursion
              (setq cursor-pos
                    (cp--org-append-block-in-section
                     "^\\*[ \t]+Entrada\\b.*$" in-block "* Entrada"
                     (list "^\\*[ \t]+Sa[ií]da Esperada\\b"
                           "^\\*[ \t]+Solu[cç][aã]o\\b"
                           "^\\*[ \t]+Debug\\b"
                           contest--output-heading-re)))
              (cp--org-append-block-in-section
               "^\\*[ \t]+Sa[ií]da Esperada\\b.*$" exp-block "* Saída Esperada"
               (list "^\\*[ \t]+Solu[cç][aã]o\\b"
                     "^\\*[ \t]+Debug\\b"
                     contest--output-heading-re)))
            (when (and (called-interactively-p 'any) cursor-pos)
              (goto-char cursor-pos))
            (cp/org-ui-refresh)
            (message "CP Org: caso %d adicionado (%s / %s)" next-idx in-name exp-name)
            (cons in-name exp-name))
        (let* ((in-name (format "case-%d-in" next-idx))
               (out-name (format "case-%d-out" next-idx))
               (pair-block (format "** Caso %d\n\nEntrada:\n#+begin_example\n\n#+end_example\n\nEsperado:\n#+begin_example\n\n#+end_example"
                                   next-idx))
               (cursor-pos nil))
          (save-excursion
            (setq cursor-pos
                  (cp--org-append-block-in-section
                   (concat contest--cases-heading-re ".*$") pair-block "* Casos"
                   (list "^\\*[ \t]+Solu[cç][aã]o\\b"
                         "^\\*[ \t]+Debug\\b"
                         contest--output-heading-re))))
          (when (and (called-interactively-p 'any) cursor-pos)
            (goto-char cursor-pos))
          (cp/org-ui-refresh)
          (message "Contest: Caso %d adicionado" next-idx)
          (cons in-name out-name))))))

(defun cp/org-remove-case ()
  "Remove the last test case pair when more than one case exists."
  (interactive)
  (let ((cases (cp--org-extract-test-cases)))
    (when (<= (length cases) 1)
      (user-error "Mantendo pelo menos 1 caso de teste no notebook"))
    (let* ((last-id (plist-get (car (last cases)) :id))
           (in-names (list (concat "case-" last-id "-in")
                           (concat "case_" last-id "_in")
                           (concat "input-" last-id)
                           (concat "input_" last-id)))
           (exp-names (list (concat "case-" last-id "-out")
                            (concat "case_" last-id "_out")
                            (concat "expected-" last-id)
                            (concat "expected_" last-id))))
      (unless (contest--delete-case-subtree last-id)
        (cp--org-delete-named-block in-names)
        (cp--org-delete-named-block exp-names))
      (setq cp/org--last-status nil)
      (cp/org-ui-refresh)
      (message "Contest: caso %s removido" last-id)
      last-id)))

(defun cp/org-toggle-split ()
  "Toggle split window focused on `* Saída' for the current Org buffer."
  (interactive)
  (let* ((buf (current-buffer))
         (wins (get-buffer-window-list buf nil t)))
    (if (> (length wins) 1)
        (let ((other (car (delq (selected-window) wins))))
          (when (window-live-p other)
            (delete-window other)))
      (let* ((h (window-height))
             (out-win (if (>= h 14)
                          (split-window-below (floor (* 0.68 h)))
                        (split-window-below))))
        (with-selected-window out-win
          (goto-char (point-min))
          (when (let ((case-fold-search t))
                  (re-search-forward contest--output-heading-re nil t))
            (beginning-of-line)
            (recenter 0)))))))

(defun cp/org--follow-link (path)
  "Dispatch custom `cp:' Org link PATH actions."
  (cond
   ((string= path "run") (contest-run))
   ((string-prefix-p "run:" path) (contest-run (substring path 4)))
   ((string= path "debug") (contest-debug))
   ((string-prefix-p "debug:" path) (contest-debug (substring path 6)))
   ((string= path "copy") (contest-copy nil))
   ((string= path "copy-solution") (contest-copy t))
   ((string= path "lang") (call-interactively #'contest-switch-language))
   ((string= path "edit") (contest-edit-code))
   ((string= path "add-case") (contest-add-case))
   ((string= path "remove-case") (contest-remove-case))
   ((string= path "add-sol") (call-interactively #'contest-add-solution))
   ((string= path "remove-sol") (contest-remove-solution))
   ((string= path "toggle-debug") (contest-toggle-debug-inject))
   ((string= path "timer") (contest-timer-toggle))
   ((string= path "reset") (call-interactively #'contest-reset))
   ((string= path "clear") (contest-clear-output))
   ((string= path "split") (contest-toggle-split))
   (t (user-error "Ação cp: desconhecida: %s" path))))

(defun cp/org--link-help (_window _object pos)
  "Return dynamic tooltip help for `cp:' Org link at POS."
  (when-let* ((link (get-text-property pos 'htmlize-link)))
    (format "Ação Contest: %s" (plist-get link :uri))))

(with-eval-after-load 'org
  (org-link-set-parameters
   "cp"
   :follow #'cp/org--follow-link
   :face #'cp/org-button-face
   :mouse-face 'cp/org-button-hover-face
   :help-echo #'cp/org--link-help
   :export (lambda (_path _desc _backend) "")))

(defun contest-edit-code ()
  "Open active `* Solução' block in its native language mode (LSP/Tree-sitter)."
  (interactive)
  (let ((bounds (cp--org-solution-bounds)))
    (unless bounds
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução"))
    (unless (and (>= (point) (plist-get bounds :begin-pos))
                 (<= (point) (plist-get bounds :end-pos)))
      (goto-char (plist-get bounds :code-beg)))
    (call-interactively #'org-edit-special)))

(defalias 'contest-copy #'cp/org-copy)
(defalias 'contest-copy-solution #'cp/org-copy-solution)
(defalias 'contest-switch-language #'cp/org-switch-language)
(defalias 'contest-add-case #'cp/org-add-case)
(defalias 'contest-remove-case #'cp/org-remove-case)
(defalias 'contest-clear-output #'cp/org-clear-output)
(defalias 'contest-reset #'cp/org-reset)
(defalias 'contest-reset-solution #'cp/org-reset-solution)
(defalias 'contest-toggle-split #'cp/org-toggle-split)

(defun contest--apply-keybindings (map)
  "Populate Contest notebook keybindings in keymap MAP."
  (define-key map (kbd "<f2>")  #'contest-run)
  (define-key map (kbd "<f3>")  #'contest-run-debug)
  (define-key map (kbd "<f4>")  #'contest-debug)
  (define-key map (kbd "<f5>")  #'contest-copy)
  (define-key map (kbd "<f6>")  #'contest-copy-solution)
  (define-key map (kbd "<f7>")  #'contest-edit-code)
  (define-key map (kbd "<f8>")  #'contest-switch-language)
  (define-key map (kbd "<f9>")  #'contest-add-case)
  (define-key map (kbd "<f10>") #'contest-clear-output)
  (define-key map (kbd "<f11>") #'contest-reset)
  (define-key map (kbd "<f12>") #'contest-toggle-split)
  (define-key map (kbd "C-c C-p r") #'contest-run)
  (define-key map (kbd "C-c C-p g") #'contest-run-debug)
  (define-key map (kbd "C-c C-p d") #'contest-debug)
  (define-key map (kbd "C-c C-p D") #'contest-toggle-debug-inject)
  (define-key map (kbd "C-c C-p y") #'contest-copy)
  (define-key map (kbd "C-c C-p Y") #'contest-copy-solution)
  (define-key map (kbd "C-c C-p l") #'contest-switch-language)
  (define-key map (kbd "C-c C-p e") #'contest-edit-code)
  (define-key map (kbd "C-c C-p +") #'contest-add-case)
  (define-key map (kbd "C-c C-p -") #'contest-remove-case)
  (define-key map (kbd "C-c C-p s") #'contest-add-solution)
  (define-key map (kbd "C-c C-p S") #'contest-remove-solution)
  (define-key map (kbd "C-c C-p k") #'contest-clear-output)
  (define-key map (kbd "C-c C-p x") #'contest-cancel-run)
  (define-key map (kbd "C-c C-p t") #'contest-timer-toggle)
  (define-key map (kbd "C-c C-p T") #'contest-timer-reset)
  map)

(defvar contest-mode-map
  (contest--apply-keybindings (make-sparse-keymap))
  "Keymap active in `contest-mode' buffers.")

(defvar cp/org-ui-mode-map
  (contest--apply-keybindings (make-sparse-keymap))
  "Keymap active when `cp/org-ui-mode' is enabled.")

(defun contest--cleanup-ui ()
  "Clear Contest toolbar overlays, stop timers, and restore `header-line-format'."
  (contest--cancel-active-run t)
  (contest--timer-stop-object)
  (setq contest--timer-running nil
        contest--toolbar-cache nil)
  (cp/org-ui-clear-overlays)
  (when (and contest--header-face-cookie
             (fboundp 'face-remap-remove-relative))
    (ignore-errors (face-remap-remove-relative contest--header-face-cookie))
    (setq contest--header-face-cookie nil))
  (if cp/org--saved-header-line-p
      (setq header-line-format cp/org--saved-header-line)
    (kill-local-variable 'header-line-format))
  (setq cp/org--saved-header-line-p nil
        cp/org--saved-header-line nil))

(define-derived-mode contest-mode org-mode "Contest"
  "Major mode derived from `org-mode' for programming contest notebooks."
  :keymap contest-mode-map
  (setq-local indent-tabs-mode nil)
  (setq-local tab-width 4)
  (setq-local org-src-tab-acts-natively t)
  (setq-local org-src-preserve-indentation t)
  (setq-local org-edit-src-content-indentation 0)
  (setq-local org-src-window-setup 'split-window-below)
  (setq-local cp/org--saved-header-line-p (local-variable-p 'header-line-format))
  (setq-local cp/org--saved-header-line header-line-format)
  (add-hook 'change-major-mode-hook #'contest--cleanup-ui nil t)
  (add-hook 'kill-buffer-hook #'contest--cleanup-ui nil t)
  (when (and contest/auto-template
             buffer-file-name
             (zerop (buffer-size))
             (not buffer-read-only))
    (insert (cp--org-template-string contest/default-language
                                     (contest--title-from-filename buffer-file-name)))
    (set-buffer-modified-p nil)
    (goto-char (point-min))
    (when (re-search-forward "^#\\+begin_src " nil t)
      (forward-line 1)))
  (contest-ui-refresh))

(dolist (pattern '("\\.contest\\.org\\'" "\\.cp\\.org\\'" "\\.contest\\'" "\\.cp\\'"))
  (add-to-list 'auto-mode-alist (cons pattern #'contest-mode)))

(defun contest--magic-buffer-p ()
  "Return non-nil when current buffer header declares `#+CONTEST: t'."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t)
          (limit (save-excursion (forward-line 8) (point))))
      (re-search-forward "^[ \t]*#\\+\\(?:CONTEST\\|CP_MODE\\):[ \t]*t\\b" limit t))))

(add-to-list 'magic-mode-alist '(contest--magic-buffer-p . contest-mode))

(defun contest-src--parent-buffer ()
  "Return live parent Contest buffer for the active `org-src' edit buffer."
  (when-let* ((parent (and (fboundp 'org-src-source-buffer)
                           (ignore-errors (org-src-source-buffer)))))
    (when (and (buffer-live-p parent)
               (with-current-buffer parent
                 (or (derived-mode-p 'contest-mode)
                     (bound-and-true-p cp/org-ui-mode))))
      parent)))

(defun contest-src--toolbar-zones (&optional tier status-override)
  "Return plist (:left :center :right :sep) for `org-src' edit toolbar at TIER.
When STATUS-OVERRIDE is non-nil, render the status badge using it."
  (let* ((tier (pcase tier ('compact 'compact) ('icons 'icons) (_ 'wide)))
         (wide-p (eq tier 'wide))
         (narrow-p (eq tier 'icons))
         (parent (contest-src--parent-buffer))
         (raw-tty (cp/org--raw-tty-p))
         (sp " ")
         (sep (cond (raw-tty " | ")
                    (wide-p (concat "  " (propertize "│" 'face 'cp/org-divider-face) "  "))
                    (t (concat " " (propertize "│" 'face 'cp/org-divider-face) " "))))
         (status (or status-override
                     (when (buffer-live-p parent)
                       (buffer-local-value 'cp/org--last-status parent))))
         (icon (lambda (fn name face fb)
                 (cp/org--icon fn name face raw-tty fb)))
         (run-group
          (concat
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-play" 'cp/org-button-run-face ">")
            (unless narrow-p "Run")
            "[F2] Salvar e executar — modo limpo (clique direito: todas as soluções)"
            #'contest-src-run
            'cp/org-button-run-face
            #'contest-src-run-all)
           sp
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-beaker" 'cp/org-button-dbg-face "T")
            (unless narrow-p "Trace")
            "[F3] Salvar e executar Trace (dbg) — injeta * Debug (clique direito: todas as soluções)"
            #'contest-src-run-debug
            'cp/org-button-dbg-face
            #'contest-src-run-debug-all)
           sp
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-debug" 'cp/org-button-debug-face "D")
            (unless narrow-p "Debug")
            "[F4] Salvar e depurar — pausa na entrada (clique direito: escolher motor)"
            #'contest-src-debug
            'cp/org-button-debug-face
            #'contest-src-debug)))
         (copy-group
          (concat
           (cp/org--make-chip
            (funcall icon #'nerd-icons-mdicon "nf-md-content_copy" 'cp/org-button-copy-face "#")
            (unless narrow-p "Copy")
            "[F5] Salvar e copiar código completo — Codeforces / AtCoder (clique direito: todas em Markdown)"
            #'contest-src-copy
            'cp/org-button-copy-face
            #'contest-src-copy-all)
           sp
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-code" 'cp/org-button-copy-face "{}")
            (unless narrow-p "Solution")
            "[F6] Salvar e copiar Solution — LeetCode sem main (clique direito: todas em Markdown)"
            #'contest-src-copy-solution
            'cp/org-button-copy-face
            #'contest-src-copy-all-solutions)))
         (center-group
          (cp/org--make-chip
           (funcall icon #'nerd-icons-codicon "nf-cod-check" 'cp/org-button-face "v")
           (unless narrow-p "Done")
           "[F7] Concluir edição — volta ao caderno Contest (C-c ')"
           #'org-edit-src-exit))
         (right-group
          (let ((cp/org--last-status status))
            (cp/org--status-chip raw-tty tier))))
    (list :left (concat run-group sep copy-group)
          :center center-group
          :right right-group
          :sep sep)))

(defun contest-src--toolbar-string (&optional tier status-override)
  "Render responsive Contest toolbar string for `org-src' edit buffer at TIER.
When STATUS-OVERRIDE is non-nil, render the status badge using it instead of
reading the parent buffer status."
  (let ((zones (contest-src--toolbar-zones tier status-override)))
    (mapconcat #'identity
               (list (plist-get zones :left)
                     (plist-get zones :center)
                     (plist-get zones :right))
               (plist-get zones :sep))))

(defun contest-src--format-3zone-header (avail tier)
  "Format `org-src' header-line for AVAIL columns at TIER in 3 aligned zones."
  (let* ((zones (contest-src--toolbar-zones tier))
         (left (plist-get zones :left))
         (center (plist-get zones :center))
         (right (plist-get zones :right))
         (lw (contest--rendered-columns left))
         (cw (contest--rendered-columns center))
         (rw (contest--rendered-columns right))
         (pads (contest--3zone-pads avail left center right lw cw rw)))
    (if pads
        (concat (contest--header-lead-space) left (car pads) center (cdr pads) right)
      (concat " " left " " center " " right))))

(defun contest-src--header-line-eval ()
  "Return cached width-adaptive header-line string for `contest-src-edit-mode'."
  (when (bound-and-true-p contest-src-edit-mode)
    (let* ((avail (max 20 (or (ignore-errors (window-width)) 100)))
           (raw-tty (cp/org--raw-tty-p))
           (gui-p (display-graphic-p))
           (win-px (when gui-p (ignore-errors (window-pixel-width))))
           (sb-on (when gui-p (nth 1 (ignore-errors (window-scroll-bars)))))
           (parent (contest-src--parent-buffer))
           (status (when (buffer-live-p parent)
                     (buffer-local-value 'cp/org--last-status parent)))
           (key (list avail win-px sb-on raw-tty gui-p status)))
      (if (equal key (car contest-src--toolbar-cache))
          (cdr contest-src--toolbar-cache)
        (let* ((tier (contest--choose-toolbar-tier
                      avail
                      (lambda (candidate-tier)
                        (let* ((z (contest-src--toolbar-zones candidate-tier contest--worst-case-status))
                               (lw (contest--rendered-columns (plist-get z :left)))
                               (cw (contest--rendered-columns (plist-get z :center)))
                               (rw (contest--rendered-columns (plist-get z :right))))
                          (make-string (+ 1 lw 2 cw 2 rw) ?x)))
                      '(wide compact icons)))
               (chosen (contest-src--format-3zone-header avail tier)))
          (setq contest-src--toolbar-cache (cons key chosen))
          chosen)))))

(defun contest-src--refresh-header ()
  "Render responsive Contest toolbar in the active `org-src' edit buffer."
  (when (bound-and-true-p contest-src-edit-mode)
    (setq contest-src--toolbar-cache nil)
    (when (and (display-graphic-p)
               (null contest-src--header-face-cookie)
               (require 'face-remap nil t)
               (fboundp 'face-remap-add-relative))
      (setq contest-src--header-face-cookie
            (face-remap-add-relative
             'header-line
             :background "#1b1b1c"
             :box '(:line-width (-1 . 4) :color "#1b1b1c"))))
    (setq header-line-format '(:eval (contest-src--header-line-eval)))))

(defun contest-src--sync-to-parent (parent)
  "Sync current `org-src' buffer back to PARENT without prompting if unvisited."
  (if (buffer-file-name parent)
      (org-edit-src-save)
    (cl-letf (((symbol-function 'save-buffer) #'ignore))
      (org-edit-src-save))))

(defun contest-src-run (&optional case-id)
  "Sync current edit buffer to parent Contest notebook and run CASE-ID cleanly."
  (interactive)
  (let ((parent (contest-src--parent-buffer))
        (src-buf (current-buffer)))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (prog1 (with-current-buffer parent
             (contest-run case-id nil nil src-buf))
      (contest-src--refresh-header))))

(defun contest-src-run-debug (&optional case-id)
  "Sync edit buffer and run CASE-ID with `* Debug' injected."
  (interactive)
  (let ((parent (contest-src--parent-buffer))
        (src-buf (current-buffer)))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (prog1 (with-current-buffer parent
             (contest-run-debug case-id nil src-buf))
      (contest-src--refresh-header))))

(defun contest-src-debug (&optional case-id)
  "Sync current edit buffer to parent Contest notebook and launch debugger for CASE-ID."
  (interactive)
  (let ((parent (contest-src--parent-buffer))
        (prefix current-prefix-arg))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (with-current-buffer parent
      (if prefix
          (let ((current-prefix-arg prefix))
            (call-interactively #'contest-debug))
        (contest-debug case-id)))))

(defun contest-src-copy (&optional solution-only)
  "Sync edit buffer to parent Contest notebook and copy code to clipboard."
  (interactive "P")
  (let ((parent (contest-src--parent-buffer)))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (with-current-buffer parent
      (contest-copy solution-only))))

(defun contest-src-run-all ()
  "Sync edit buffer to parent Contest notebook and run all solutions."
  (interactive)
  (let ((parent (contest-src--parent-buffer))
        (src-buf (current-buffer)))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (prog1 (with-current-buffer parent (contest-run-all nil src-buf))
      (contest-src--refresh-header))))

(defun contest-src-run-debug-all ()
  "Sync edit buffer to parent Contest notebook and run all solutions with Trace."
  (interactive)
  (let ((parent (contest-src--parent-buffer))
        (src-buf (current-buffer)))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (prog1 (with-current-buffer parent (contest-run-debug-all src-buf))
      (contest-src--refresh-header))))

(defun contest-src-copy-solution ()
  "Sync edit buffer and copy only class/function Solution to clipboard."
  (interactive)
  (contest-src-copy t))

(defun contest-src-copy-all (&optional solution-only)
  "Sync edit buffer to parent Contest notebook and copy all solutions as Markdown.
When SOLUTION-ONLY is non-nil, strip local harness from each solution."
  (interactive "P")
  (let ((parent (contest-src--parent-buffer)))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (with-current-buffer parent
      (contest-copy-all solution-only))))

(defun contest-src-copy-all-solutions ()
  "Sync edit buffer to parent Contest notebook and copy all stripped solutions."
  (interactive)
  (contest-src-copy-all t))

(defvar contest-src-edit-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "<f2>") #'contest-src-run)
    (define-key map (kbd "<f3>") #'contest-src-run-debug)
    (define-key map (kbd "<f4>") #'contest-src-debug)
    (define-key map (kbd "<f5>") #'contest-src-copy)
    (define-key map (kbd "<f6>") #'contest-src-copy-solution)
    (define-key map (kbd "<f7>") #'org-edit-src-exit)
    (define-key map (kbd "C-c C-p r") #'contest-src-run)
    (define-key map (kbd "C-c C-p g") #'contest-src-run-debug)
    (define-key map (kbd "C-c C-p d") #'contest-src-debug)
    map)
  "Keymap active in `contest-src-edit-mode' native solution edit buffers.")

(defvar-local contest-src--saved-header-line nil
  "Previous `header-line-format' saved before `contest-src-edit-mode'.")

(defvar-local contest-src--saved-header-line-p nil
  "Non-nil when `contest-src--saved-header-line' captured a local value.")

(define-minor-mode contest-src-edit-mode
  "Minor mode bridging native `org-src' code buffers with their Contest notebook."
  :lighter " Contest-Src"
  :keymap contest-src-edit-mode-map
  (if contest-src-edit-mode
      (progn
        (setq-local contest-src--saved-header-line-p (local-variable-p 'header-line-format)
                    contest-src--saved-header-line header-line-format)
        (contest-src--refresh-header))
    (setq contest-src--toolbar-cache nil)
    (when (and contest-src--header-face-cookie
               (fboundp 'face-remap-remove-relative))
      (ignore-errors (face-remap-remove-relative contest-src--header-face-cookie))
      (setq contest-src--header-face-cookie nil))
    (if contest-src--saved-header-line-p
        (setq header-line-format contest-src--saved-header-line)
      (kill-local-variable 'header-line-format))
    (setq contest-src--saved-header-line-p nil
          contest-src--saved-header-line nil)))

(defun contest--maybe-enable-src-edit-mode ()
  "Enable `contest-src-edit-mode' when editing a `contest-mode' solution block."
  (when (contest-src--parent-buffer)
    (contest-src-edit-mode 1)))

(add-hook 'org-src-mode-hook #'contest--maybe-enable-src-edit-mode)

(define-minor-mode cp/org-ui-mode
  "Minor mode providing clickable Contest toolbars in plain `org-mode' buffers."
  :lighter " Contest-UI"
  :keymap cp/org-ui-mode-map
  (if cp/org-ui-mode
      (progn
        (setq-local indent-tabs-mode nil)
        (setq-local tab-width 4)
        (setq-local org-src-tab-acts-natively t)
        (setq-local org-src-preserve-indentation t)
        (setq-local org-edit-src-content-indentation 0)
        (setq cp/org--saved-header-line-p (local-variable-p 'header-line-format)
              cp/org--saved-header-line header-line-format)
        (contest-ui-refresh))
    (contest--cleanup-ui)))

(defun contest (&optional lang bin)
  "Open multi-language Contest notebook prompting for LANG and optional BIN."
  (interactive
   (let ((pair (contest--read-language-and-toolchain "Linguagem / toolchain (Contest): " "python")))
     (list (car pair) (cdr pair))))
  (let* ((target-lang (or (cp--normalize-org-lang (or lang "python"))
                          "python"))
         (buf (get-buffer-create "*contest*")))
    (with-current-buffer buf
      (unless (derived-mode-p 'contest-mode)
        (contest-mode))
      (when bin
        (setf (alist-get target-lang contest--toolchain-overrides nil nil #'string=) bin))
      (when (or (zerop (buffer-size))
                (and lang
                     (called-interactively-p 'any)
                     (y-or-n-p "Buffer *contest* já possui conteúdo. Substituir template? ")))
        (erase-buffer)
        (insert (cp--org-template-string target-lang))
        (setq cp/org--last-status nil)
        (contest-ui-refresh))
      (goto-char (point-min))
      (when (re-search-forward "^#\\+begin_src " nil t)
        (forward-line 1)))
    (switch-to-buffer buf)
    (when (fboundp 'auto-scroll-bar-schedule)
      (auto-scroll-bar-schedule (selected-frame)))
    buf))

(defalias 'cp/org #'contest)
(defalias 'leetcode #'contest)

(defun contest--classify-case-verdict (expected-raw actual exit-code timed-out memory-exceeded)
  "Classify single test case verdict from execution results."
  (cond
   (memory-exceeded 'mle)
   (timed-out 'tle)
   ((not (zerop exit-code)) 'rte)
   ((and expected-raw
         (not (string-empty-p (cp--normalize-output expected-raw))))
    (if (string= (cp--normalize-output actual)
                 (cp--normalize-output expected-raw))
        'ac
      'wa))
   (t 'ok)))

(defun contest--aggregate-status (items &optional compile-failed)
  "Aggregate worst verdict across ITEMS plists honoring COMPILE-FAILED."
  (cond
   (compile-failed 'ce)
   ((seq-some (lambda (r) (eq (plist-get r :status) 'ce)) items) 'ce)
   ((seq-some (lambda (r) (eq (plist-get r :status) 'mle)) items) 'mle)
   ((seq-some (lambda (r) (eq (plist-get r :status) 'tle)) items) 'tle)
   ((seq-some (lambda (r) (eq (plist-get r :status) 'rte)) items) 'rte)
   ((seq-some (lambda (r) (eq (plist-get r :status) 'wa)) items) 'wa)
   ((and items (seq-every-p (lambda (r) (eq (plist-get r :status) 'ac)) items)) 'ac)
   (t 'ok)))

(defun cp--org-run-single-case (case-spec spec bin src _in-file exe &optional lang)
  "Execute one CASE-SPEC using SPEC, BIN, SRC, and optional EXE for LANG."
  (let* ((id (plist-get case-spec :id))
         (input-data (or (plist-get case-spec :input) ""))
         (expected-raw (plist-get case-spec :expected))
         (eff-mode (contest--effective-mode (or lang "") spec bin))
         (runner-cmd (if (eq eff-mode 'runner) bin exe))
         (rargs (when (eq eff-mode 'runner)
                  (contest--build-runner-args (or lang "") spec bin src)))
         (run-res (cp--run-process-with-timeout
                   runner-cmd rargs input-data contest/timeout-seconds))
         (timed-out (plist-get run-res :timed-out))
         (memory-exceeded (plist-get run-res :memory-exceeded))
         (peak-rss-kb (or (plist-get run-res :peak-rss-kb) 0))
         (exit-code (plist-get run-res :exit-code))
         (elapsed-ms (plist-get run-res :elapsed-ms))
         (actual (or (plist-get run-res :output) ""))
         (stderr-out (or (plist-get run-res :stderr) ""))
         (status (contest--classify-case-verdict
                  expected-raw actual exit-code timed-out memory-exceeded)))
    (list :id id :status status :elapsed-ms elapsed-ms :exit-code exit-code
          :peak-rss-kb peak-rss-kb :actual actual :stderr stderr-out :expected expected-raw)))

(defun contest--async-cleanup-step (state)
  "Stop timers, kill subprocesses, and discard temp buffers for active step in STATE."
  (when-let* ((tm (plist-get state :timeout-timer)))
    (when (timerp tm) (cancel-timer tm))
    (plist-put state :timeout-timer nil))
  (when-let* ((rm (plist-get state :rss-timer)))
    (when (timerp rm) (cancel-timer rm))
    (plist-put state :rss-timer nil))
  (when-let* ((p (plist-get state :proc)))
    (plist-put state :proc nil)
    (when (process-live-p p)
      (ignore-errors (delete-process p))))
  (when-let* ((ep (plist-get state :err-proc)))
    (plist-put state :err-proc nil)
    (when (process-live-p ep)
      (ignore-errors (delete-process ep))))
  (when-let* ((ob (plist-get state :out-buf)))
    (plist-put state :out-buf nil)
    (when (buffer-live-p ob) (kill-buffer ob)))
  (when-let* ((eb (plist-get state :err-buf)))
    (plist-put state :err-buf nil)
    (when (buffer-live-p eb) (kill-buffer eb))))

(defun contest--async-cleanup-solution-files (sol-state)
  "Delete temporary source and binary files tracked in SOL-STATE."
  (when sol-state
    (when-let* ((src (plist-get sol-state :src)))
      (ignore-errors (when (file-exists-p src) (delete-file src)))
      (plist-put sol-state :src nil))
    (when-let* ((exe (plist-get sol-state :exe)))
      (ignore-errors (when (file-exists-p exe) (delete-file exe)))
      (plist-put sol-state :exe nil))))

(defun contest--async-state-valid-p (state)
  "Return non-nil when async run STATE is still the active run for its buffer."
  (let ((buf (plist-get state :buffer)))
    (and (not (plist-get state :cancelled))
         (buffer-live-p buf)
         (with-current-buffer buf
           (and contest--active-run
                (eql (plist-get contest--active-run :id)
                     (plist-get state :id)))))))

(defun contest--async-refresh-src-buffer (state)
  "Refresh linked `org-src' header-line for STATE when live."
  (when-let* ((sb (plist-get state :src-buffer)))
    (when (buffer-live-p sb)
      (with-current-buffer sb
        (contest-src--refresh-header)))))

(defun contest--cancel-active-run (&optional silent)
  "Cancel active asynchronous Contest run in current buffer.
When SILENT is non-nil, suppress minibuffer notification and UI refresh."
  (when contest--active-run
    (let ((state contest--active-run))
      (plist-put state :cancelled t)
      (plist-put state :done t)
      (setq contest--active-run nil)
      (contest--async-cleanup-step state)
      (contest--async-cleanup-solution-files (plist-get state :current-sol))
      (unless silent
        (when (eq (plist-get cp/org--last-status :status) 'running)
          (setq cp/org--last-status (plist-get state :prev-status)))
        (contest-ui-refresh)
        (contest--async-refresh-src-buffer state)
        (message "Contest: execução cancelada")))))

(defun contest-cancel-run ()
  "Cancel the currently running asynchronous Contest execution."
  (interactive)
  (if contest--active-run
      (contest--cancel-active-run nil)
    (message "Contest: nenhuma execução ativa")))

(defun contest--async-summarize-solution (sol-state compile-failed compile-out compile-exit)
  "Build finished solution result plist from SOL-STATE."
  (let* ((results (nreverse (plist-get sol-state :case-results)))
         (total (plist-get sol-state :total-cases))
         (overall-status (contest--aggregate-status results compile-failed))
         (passed (if compile-failed
                     0
                   (cl-count-if (lambda (r) (memq (plist-get r :status) '(ac ok))) results)))
         (total-ms (if compile-failed
                       0.0
                     (cl-reduce #'+ results
                                :key (lambda (r) (plist-get r :elapsed-ms))
                                :initial-value 0.0)))
         (first-res (car results))
         (actual (if compile-failed compile-out (plist-get first-res :actual)))
         (first-stderr (unless compile-failed (plist-get first-res :stderr)))
         (expected-raw (when first-res (plist-get first-res :expected)))
         (exit-code (if compile-failed compile-exit (plist-get first-res :exit-code))))
    (list :status overall-status
          :lang (plist-get sol-state :lang)
          :sol-id (plist-get sol-state :sol-id)
          :compile-failed compile-failed
          :compile-out compile-out
          :elapsed-ms total-ms
          :exit-code exit-code
          :passed passed
          :total total
          :actual actual
          :stderr first-stderr
          :expected expected-raw
          :cases results)))

(defun contest--async-on-timeout (state)
  "Handle TLE timer expiration for active async case in STATE."
  (when (contest--async-state-valid-p state)
    (when-let* ((proc (plist-get state :proc)))
      (when (process-live-p proc)
        (plist-put state :timed-out t)
        (ignore-errors (delete-process proc))))))

(defun contest--async-on-rss-tick (state)
  "Sample RSS memory for active async case in STATE and enforce MLE."
  (when (contest--async-state-valid-p state)
    (let ((mem-limit-kb (plist-get state :mem-limit-kb))
          (proc (plist-get state :proc)))
      (when (and mem-limit-kb proc (process-live-p proc))
        (when-let* ((rss (contest--process-rss-kb (process-id proc))))
          (when (> rss (or (plist-get state :peak-rss-kb) 0))
            (plist-put state :peak-rss-kb rss))
          (when (> rss mem-limit-kb)
            (plist-put state :memory-exceeded t)
            (ignore-errors (delete-process proc))))))))

(defun contest--async-case-done (state proc _event)
  "Sentinel callback completing one async test case PROC in STATE."
  (when (and (not (process-live-p proc))
             (contest--async-state-valid-p state)
             (eq proc (plist-get state :proc)))
    (let* ((t0 (plist-get state :t0))
           (elapsed-ms (* 1000.0 (- (float-time) t0)))
           (timed-out (plist-get state :timed-out))
           (memory-exceeded (plist-get state :memory-exceeded))
           (peak-rss-kb (or (plist-get state :peak-rss-kb) 0))
           (exit-code (if (or timed-out memory-exceeded) -1 (process-exit-status proc)))
           (out-buf (plist-get state :out-buf))
           (err-buf (plist-get state :err-buf))
           (err-proc (plist-get state :err-proc))
           (case-spec (plist-get state :current-case))
           (sol-state (plist-get state :current-sol)))
      (when (and err-proc (process-live-p err-proc))
        (ignore-errors (accept-process-output err-proc 0.01)))
      (let* ((actual (if (buffer-live-p out-buf)
                         (with-current-buffer out-buf (buffer-string))
                       ""))
             (stderr-str (if (buffer-live-p err-buf)
                             (with-current-buffer err-buf (buffer-string))
                           ""))
             (oom-p (and (not timed-out)
                         (not memory-exceeded)
                         (not (zerop exit-code))
                         (contest--stderr-oom-p stderr-str)))
             (final-mle (or memory-exceeded oom-p))
             (final-exit (if (or timed-out final-mle) -1 exit-code))
             (expected-raw (plist-get case-spec :expected))
             (status (contest--classify-case-verdict
                      expected-raw actual final-exit timed-out final-mle)))
        (contest--async-cleanup-step state)
        (plist-put sol-state :case-results
                   (cons (list :id (plist-get case-spec :id)
                               :status status
                               :elapsed-ms elapsed-ms
                               :exit-code final-exit
                               :peak-rss-kb peak-rss-kb
                               :actual actual
                               :stderr stderr-str
                               :expected expected-raw)
                         (plist-get sol-state :case-results)))
        (contest--async-next-case state)))))

(defun contest--async-next-case (state)
  "Launch next pending test case for current solution in STATE."
  (when (contest--async-state-valid-p state)
    (let* ((sol-state (plist-get state :current-sol))
           (pending (plist-get sol-state :pending-cases)))
      (if (null pending)
          (let ((summary (contest--async-summarize-solution sol-state nil "" 0)))
            (contest--async-cleanup-solution-files sol-state)
            (plist-put state :current-sol nil)
            (plist-put state :completed-runs
                       (cons summary (plist-get state :completed-runs)))
            (contest--async-next-solution state))
        (let* ((case-spec (car pending))
               (lang (plist-get sol-state :lang))
               (spec (plist-get sol-state :spec))
               (bin (plist-get sol-state :bin))
               (src (plist-get sol-state :src))
               (exe (plist-get sol-state :exe))
               (eff-mode (plist-get sol-state :effective-mode))
               (cmd (if (eq eff-mode 'runner) bin exe))
               (args (when (eq eff-mode 'runner)
                       (contest--build-runner-args lang spec bin src)))
               (input-data (or (plist-get case-spec :input) ""))
               (payload (if (and input-data (not (string-suffix-p "\n" input-data)))
                            (concat input-data "\n")
                          (or input-data "")))
               (timeout (or contest/timeout-seconds 3.0))
               (mem-mb contest/memory-limit-mb)
               (mem-limit-kb (when (and (numberp mem-mb) (> mem-mb 0)) (* mem-mb 1024)))
               (coding-system-for-read 'utf-8)
               (coding-system-for-write 'utf-8-unix)
               (process-environment (append '("PYTHONUTF8=1"
                                              "PYTHONIOENCODING=utf-8"
                                              "LOCAL=1"
                                              "CONTEST_LOCAL=1")
                                            process-environment))
               (out-buf (generate-new-buffer " *contest-runner-out*"))
               (err-buf (generate-new-buffer " *contest-runner-err*"))
               (err-proc (make-pipe-process :name "contest-runner-stderr"
                                            :buffer err-buf
                                            :coding 'utf-8
                                            :sentinel #'ignore
                                            :noquery t))
               (proc nil))
          (plist-put sol-state :pending-cases (cdr pending))
          (plist-put state :current-case case-spec)
          (plist-put state :out-buf out-buf)
          (plist-put state :err-buf err-buf)
          (plist-put state :err-proc err-proc)
          (plist-put state :timed-out nil)
          (plist-put state :memory-exceeded nil)
          (plist-put state :peak-rss-kb 0)
          (plist-put state :mem-limit-kb mem-limit-kb)
          (plist-put state :t0 (float-time))
          (setq proc (make-process :name "contest-runner"
                                   :buffer out-buf
                                   :stderr err-proc
                                   :command (cons cmd args)
                                   :connection-type 'pipe
                                   :coding 'utf-8
                                   :sentinel (lambda (p ev)
                                               (contest--async-case-done state p ev))
                                   :noquery t))
          (plist-put state :proc proc)
          (plist-put state :timeout-timer
                     (run-at-time timeout nil #'contest--async-on-timeout state))
          (when (and mem-limit-kb (not (eq system-type 'windows-nt)))
            (plist-put state :rss-timer
                       (run-at-time 0.05 0.05 #'contest--async-on-rss-tick state)))
          (when (process-live-p proc)
            (ignore-errors
              (unless (string-empty-p payload)
                (process-send-string proc payload))
              (process-send-eof proc))))))))

(defun contest--async-compile-done (state proc _event)
  "Sentinel callback completing async compilation PROC in STATE."
  (when (and (not (process-live-p proc))
             (contest--async-state-valid-p state)
             (eq proc (plist-get state :proc)))
    (let* ((exit-code (process-exit-status proc))
           (out-buf (plist-get state :out-buf))
           (compile-out (if (buffer-live-p out-buf)
                            (with-current-buffer out-buf (buffer-string))
                          ""))
           (sol-state (plist-get state :current-sol)))
      (contest--async-cleanup-step state)
      (if (zerop exit-code)
          (contest--async-next-case state)
        (let ((summary (contest--async-summarize-solution sol-state t compile-out exit-code)))
          (contest--async-cleanup-solution-files sol-state)
          (plist-put state :current-sol nil)
          (plist-put state :completed-runs
                     (cons summary (plist-get state :completed-runs)))
          (contest--async-next-solution state))))))

(defun contest--async-next-solution (state)
  "Prepare, compile (if needed), and execute next solution in STATE."
  (when (contest--async-state-valid-p state)
    (let ((pending-sols (plist-get state :pending-sols)))
      (if (null pending-sols)
          (contest--async-finish state)
        (let* ((prepared (car pending-sols))
               (lang (plist-get prepared :lang))
               (sol-id (plist-get prepared :sol-id))
               (spec (plist-get prepared :spec))
               (bin (plist-get prepared :bin))
               (code (plist-get prepared :code))
               (eff-mode (plist-get prepared :effective-mode))
               (cases (plist-get state :cases))
               (src (make-temp-file "cp-org-" nil (plist-get spec :ext)))
               (exe (when (eq eff-mode 'compiled)
                      (make-temp-file "cp-org-bin-" nil
                                      (if (eq system-type 'windows-nt) ".exe" ".out"))))
               (sol-state (list :lang lang :sol-id sol-id :spec spec :bin bin
                                :src src :exe exe :effective-mode eff-mode
                                :total-cases (length cases)
                                :pending-cases cases
                                :case-results nil)))
          (plist-put state :pending-sols (cdr pending-sols))
          (plist-put state :current-sol sol-state)
          (let ((coding-system-for-write 'utf-8-unix))
            (with-temp-file src (insert code)))
          (if (eq eff-mode 'compiled)
              (let* ((coding-system-for-read 'utf-8)
                     (out-buf (generate-new-buffer " *contest-compile*"))
                     (flags (contest--build-compile-args lang spec bin src exe))
                     (proc (make-process :name "contest-compiler"
                                         :buffer out-buf
                                         :command (cons bin flags)
                                         :connection-type 'pipe
                                         :coding 'utf-8
                                         :sentinel (lambda (p ev)
                                                     (contest--async-compile-done state p ev))
                                         :noquery t)))
                (plist-put state :out-buf out-buf)
                (plist-put state :proc proc))
            (contest--async-next-case state)))))))

(defun contest--async-finish (state)
  "Finalize async Contest execution STATE and update `* Saída' and UI."
  (when (contest--async-state-valid-p state)
    (let* ((buf (plist-get state :buffer))
           (mode (plist-get state :mode))
           (runs (nreverse (plist-get state :completed-runs)))
           (cases (plist-get state :cases))
           (all-sols-count (plist-get state :all-sols-count)))
      (with-current-buffer buf
        (setq contest--active-run nil)
        (if (eq mode 'all)
            (let* ((overall-status (contest--aggregate-status runs))
                   (passed-cases (cl-reduce #'+ runs
                                            :key (lambda (r) (or (plist-get r :passed) 0))
                                            :initial-value 0))
                   (total-cases (cl-reduce #'+ runs
                                           :key (lambda (r) (or (plist-get r :total) 0))
                                           :initial-value 0))
                   (sum-ms (cl-reduce #'+ runs
                                      :key (lambda (r) (plist-get r :elapsed-ms))
                                      :initial-value 0.0)))
              (cp--org-update-output-section
               overall-status sum-ms "" nil
               (contest--format-all-solutions-body runs (length cases)))
              (setq cp/org--last-status (list :status overall-status
                                              :elapsed-ms sum-ms
                                              :passed passed-cases
                                              :total total-cases))
              (contest-ui-refresh)
              (contest--async-refresh-src-buffer state)
              (message "Contest (todas): %s %d/%d casos em %d soluções (%.2f ms)"
                       (upcase (symbol-name overall-status))
                       passed-cases total-cases (length runs) sum-ms)
              (plist-put state :result runs))
          (let* ((run (car runs))
                 (overall-status (plist-get run :status))
                 (lang (plist-get run :lang))
                 (sid (plist-get run :sol-id))
                 (total (plist-get run :total))
                 (passed (plist-get run :passed))
                 (total-ms (plist-get run :elapsed-ms))
                 (compile-failed (plist-get run :compile-failed))
                 (actual (plist-get run :actual))
                 (first-stderr (plist-get run :stderr))
                 (expected-raw (plist-get run :expected))
                 (results (plist-get run :cases))
                 (sol-label (when (> all-sols-count 1)
                              (format "Solução %s (%s)" sid lang))))
            (if (and (= total 1) (not compile-failed) (not sol-label))
                (cp--org-update-output-section
                 overall-status total-ms actual expected-raw nil first-stderr)
              (if compile-failed
                  (cp--org-update-output-section 'ce 0.0 (plist-get run :compile-out) nil)
                (cp--org-update-output-section
                 overall-status total-ms actual expected-raw
                 (cp--org-format-multi-case-body overall-status passed total total-ms results sol-label))))
            (setq cp/org--last-status (list :status overall-status
                                            :elapsed-ms total-ms
                                            :passed passed
                                            :total total))
            (contest-ui-refresh)
            (contest--async-refresh-src-buffer state)
            (message "Contest (%s): %s (%.2f ms)" lang (upcase (symbol-name overall-status)) total-ms)
            (plist-put state :result run)))
        (plist-put state :done t)))))

(defun contest--prepare-solution-spec (bounds with-debug)
  "Validate toolchain and prepare runnable plist from solution BOUNDS and WITH-DEBUG."
  (let* ((lang (plist-get bounds :lang))
         (sol-id (plist-get bounds :id))
         (entry (assoc lang cp/org-languages-alist))
         (spec (cdr entry)))
    (unless entry
      (user-error "Linguagem '%s' não registrada em cp/org-languages-alist" lang))
    (let ((bin (cp--resolve-language-binary entry)))
      (unless bin
        (user-error "Toolchain de '%s' não encontrado no PATH" lang))
      (let* ((raw-code (plist-get bounds :code))
             (dbg-code (when with-debug (cp--org-extract-debug-block lang)))
             (code (if with-debug
                       (cp--org-combine-with-debug lang raw-code dbg-code)
                     (car (contest--ensure-dbg-noop lang raw-code 'run))))
             (eff-mode (contest--effective-mode lang spec bin)))
        (list :lang lang :sol-id sol-id :spec spec :bin bin
              :code code :effective-mode eff-mode)))))

(defun contest--start-async-run (mode sols cases with-debug all-sols-count &optional src-buf)
  "Start asynchronous Contest execution for SOLS against CASES in MODE (`single' or `all')."
  (let ((prepared-sols (mapcar (lambda (s) (contest--prepare-solution-spec s with-debug))
                               sols))
        (prev-status cp/org--last-status))
    (contest--cancel-active-run t)
    (let ((state (list :id (cl-incf contest--run-seq)
                       :buffer (current-buffer)
                       :src-buffer src-buf
                       :mode mode
                       :with-debug with-debug
                       :cases cases
                       :all-sols-count all-sols-count
                       :pending-sols prepared-sols
                       :completed-runs nil
                       :prev-status prev-status
                       :done nil
                       :cancelled nil
                       :result nil)))
      (setq contest--active-run state
            cp/org--last-status (list :status 'running :elapsed-ms 0.0))
      (contest-ui-refresh)
      (contest--async-refresh-src-buffer state)
      (contest--async-next-solution state)
      (if (or noninteractive contest/sync-execution)
          (progn
            (while (and (not (plist-get state :done))
                        (not (plist-get state :cancelled)))
              (accept-process-output nil 0.02))
            (plist-get state :result))
        state))))

(defun contest--format-all-solutions-body (sol-runs total-cases)
  "Format `* Saída' comparative body across SOL-RUNS for TOTAL-CASES."
  (let* ((total-sols (length sol-runs))
         (sum-ms (cl-reduce #'+ sol-runs :key (lambda (r) (plist-get r :elapsed-ms)) :initial-value 0.0))
         (header (format "* Saída\nResumo: %d %s | %d %s | Tempo total: %.2f ms\n\n"
                         total-sols (if (= total-sols 1) "solução" "soluções")
                         total-cases (if (= total-cases 1) "caso" "casos")
                         sum-ms))
         (blocks nil))
    (dolist (run sol-runs)
      (let* ((sid (plist-get run :sol-id))
             (lang (plist-get run :lang))
             (st (plist-get run :status))
             (passed (plist-get run :passed))
             (total (plist-get run :total))
             (ms (plist-get run :elapsed-ms))
             (compile-failed (plist-get run :compile-failed))
             (sol-head (format "** Solução %s (%s): %s (%d/%d) — %.2f ms\n"
                               sid lang (upcase (symbol-name st)) passed total ms)))
        (if compile-failed
            (push (concat sol-head
                          "\n#+begin_example\n"
                          (string-trim-right (or (plist-get run :compile-out) "") "\n")
                          "\n#+end_example\n")
                  blocks)
          (let ((case-chunks nil))
            (dolist (res (plist-get run :cases))
              (let* ((cid (plist-get res :id))
                     (cst (plist-get res :status))
                     (cms (plist-get res :elapsed-ms))
                     (act (string-trim-right (or (plist-get res :actual) "") "\n"))
                     (err-s (string-trim-right (or (plist-get res :stderr) "") "\n"))
                     (exp (plist-get res :expected))
                     (wa-diff (when (and (eq cst 'wa) exp)
                                (cp--org-wa-diff-summary act exp))))
                (push (concat
                       (format "*** Caso %s: %s (%.2f ms)\n#+begin_example\n%s\n#+end_example\n"
                               cid (upcase (symbol-name cst)) cms act)
                       (if (and (eq cst 'wa) exp)
                           (concat (format "\nEsperado:\n#+begin_example\n%s\n#+end_example\n"
                                           (string-trim-right exp "\n"))
                                   (if wa-diff (format "\nDiff: %s\n" wa-diff) ""))
                         "")
                       (if (not (string-empty-p err-s))
                           (format "\nDebug (stderr):\n#+begin_example\n%s\n#+end_example\n" err-s)
                         ""))
                      case-chunks)))
            (push (concat sol-head "\n" (mapconcat #'identity (nreverse case-chunks) "\n"))
                  blocks)))))
    (concat header (mapconcat #'identity (nreverse blocks) "\n"))))

(defun contest-run (&optional case-id sol-id with-debug src-buf)
  "Execute active solution block asynchronously for CASE-ID (all when nil) and SOL-ID.
When WITH-DEBUG is non-nil (interactive prefix argument), inject `* Debug'.
Optional SRC-BUF refreshes a linked `org-src' header-line on completion."
  (interactive (list nil nil current-prefix-arg))
  (let ((bounds (cp--org-solution-bounds sol-id)))
    (unless bounds
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução (use <f8> ou <f11>)"))
    (let* ((all-sols (cp--org-extract-solutions))
           (all-cases (or (cp--org-extract-test-cases)
                          (list (list :id "default" :input "" :expected nil))))
           (cases (if case-id
                      (or (seq-filter (lambda (c) (string= (plist-get c :id) case-id))
                                      all-cases)
                          (user-error "Caso de teste '%s' não encontrado" case-id))
                    all-cases)))
      (contest--start-async-run 'single (list bounds) cases with-debug (length all-sols) src-buf))))

(defun contest-run-all (&optional with-debug src-buf)
  "Execute all solution blocks asynchronously against all test cases in `* Saída'.
When WITH-DEBUG is non-nil, inject `* Debug' into each solution.
Optional SRC-BUF refreshes a linked `org-src' header-line on completion."
  (interactive)
  (let ((sols (cp--org-extract-solutions)))
    (unless sols
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução (use <f8> ou <f11>)"))
    (if (= (length sols) 1)
        (contest-run nil (plist-get (car sols) :id) with-debug src-buf)
      (let ((cases (or (cp--org-extract-test-cases)
                       (list (list :id "default" :input "" :expected nil)))))
        (contest--start-async-run 'all sols cases with-debug (length sols) src-buf)))))

(defun contest-run-debug (&optional case-id sol-id src-buf)
  "Ensure `* Debug' exists and execute CASE-ID / SOL-ID asynchronously with `dbg()'."
  (interactive)
  (let ((created (contest--ensure-debug-section)))
    (setq contest--debug-inject-enabled t)
    (when created
      (contest-ui-refresh))
    (contest-run case-id sol-id t src-buf)))

(defun contest-run-debug-all (&optional src-buf)
  "Ensure `* Debug' exists and run all solutions asynchronously with `dbg()'."
  (interactive)
  (let ((created (contest--ensure-debug-section)))
    (setq contest--debug-inject-enabled t)
    (when created
      (contest-ui-refresh))
    (contest-run-all t src-buf)))

(defalias 'cp/org-run #'contest-run)

(defvar contest--debugpy-cache nil
  "Cached alist mapping Python binaries to non-nil when `debugpy' is installed.")

(defun cp/warm-probes-async (&optional callback)
  "Asynchronously probe `debugpy' availability and invoke CALLBACK when done."
  (let ((py (or (executable-find "python3") (executable-find "python"))))
    (if (not py)
        (when callback (funcall callback nil))
      (make-process
       :name "cp-debugpy-probe"
       :command (list py "-c" "import debugpy")
       :noquery t
       :sentinel
       (lambda (proc _ev)
         (when (memq (process-status proc) '(exit signal))
           (let ((ok (zerop (process-exit-status proc))))
             (setq contest--debugpy-cache
                   (cons (cons py ok) (assoc-delete-all py contest--debugpy-cache)))
             (when callback (funcall callback ok)))))))))

(unless noninteractive
  (run-with-idle-timer 3.0 nil #'cp/warm-probes-async))

(defun contest--python-has-debugpy-p (bin)
  "Return non-nil when Python binary BIN can import `debugpy'."
  (let ((cached (assoc bin contest--debugpy-cache)))
    (if cached
        (cdr cached)
      (let ((ok (and bin
                     (zerop (call-process bin nil nil nil "-c" "import debugpy")))))
        (push (cons bin ok) contest--debugpy-cache)
        ok))))

(defun contest--lua-stepper-script ()
  "Return compact pure-Lua interactive stepper script compatible with 5.1/5.4/LuaJIT."
  (concat
   "local script = arg[1]\n"
   "local infile = arg[2]\n"
   "if infile and infile ~= '' then io.input(infile) end\n"
   "local bps = {}\n"
   "local mode = 'step'\n"
   "local function show_locals(lvl)\n"
   "  local i = 1\n"
   "  while true do\n"
   "    local k, v = debug.getlocal(lvl, i)\n"
   "    if not k then break end\n"
   "    if k:sub(1, 1) ~= '(' then io.stderr:write(string.format('  %s = %s\\n', k, tostring(v))) end\n"
   "    i = i + 1\n"
   "  end\n"
   "end\n"
   "local function hook(event, line)\n"
   "  local info = debug.getinfo(2, 'S')\n"
   "  if not info or not info.short_src or not info.short_src:find('solution.lua', 1, true) then return end\n"
   "  if mode == 'continue' and not bps[line] then return end\n"
   "  io.stderr:write(string.format('lua-dbg:%d> ', line))\n"
   "  io.stderr:flush()\n"
   "  while true do\n"
   "    local cmd = io.read('*l')\n"
   "    if not cmd or cmd == 'n' or cmd == 's' or cmd == '' then mode = 'step'; return end\n"
   "    if cmd == 'c' then mode = 'continue'; return end\n"
   "    if cmd == 'q' then os.exit(0) end\n"
   "    if cmd == 'bt' then io.stderr:write(debug.traceback('', 2) .. '\\n') end\n"
   "    local bnum = cmd:match('^b%s+(%d+)')\n"
   "    if bnum then bps[tonumber(bnum)] = true; io.stderr:write('bp line ' .. bnum .. '\\n') end\n"
   "    if cmd == 'p' then show_locals(3) end\n"
   "    io.stderr:write(string.format('lua-dbg:%d> ', line))\n"
   "    io.stderr:flush()\n"
   "  end\n"
   "end\n"
   "local fn, err = loadfile(script)\n"
   "if not fn then io.stderr:write(tostring(err) .. '\\n'); os.exit(1) end\n"
   "debug.sethook(hook, 'l')\n"
   "fn()\n"))

(defun contest--resolve-debugger (lang &optional preferred)
  "Resolve debugger engine, tool, and binary for LANG with optional PREFERRED backend."
  (let* ((pref (or preferred contest/debug-backend 'auto))
         (try-engines (if (eq pref 'auto) '(dape realgud gud terminal) (list pref)))
         (entry (assoc lang cp/org-languages-alist))
         (bin (when entry (cp--resolve-language-binary entry))))
    (catch 'resolved
      (dolist (eng try-engines)
        (pcase lang
          ((or "c" "cpp" "rust")
           (let* ((lldb-dap (executable-find "lldb-dap"))
                  (lldb (executable-find "lldb"))
                  (gdb (executable-find "gdb"))
                  (prefer-gdb (member (contest--bin-basename bin) '("gcc" "g++"))))
             (cond
              ((and (eq eng 'dape) (fboundp 'dape) prefer-gdb gdb)
               (throw 'resolved (list :engine 'dape :tool "gdb" :bin gdb)))
              ((and (eq eng 'dape) (fboundp 'dape) lldb-dap)
               (throw 'resolved (list :engine 'dape :tool "lldb-dap" :bin lldb-dap)))
              ((and (eq eng 'dape) (fboundp 'dape) gdb)
               (throw 'resolved (list :engine 'dape :tool "gdb" :bin gdb)))
              ((and (eq eng 'realgud) prefer-gdb (fboundp 'realgud:gdb) gdb)
               (throw 'resolved (list :engine 'realgud :tool "gdb" :bin gdb)))
              ((and (eq eng 'realgud) (fboundp 'realgud--lldb) lldb)
               (throw 'resolved (list :engine 'realgud :tool "lldb" :bin lldb)))
              ((and (eq eng 'realgud) (fboundp 'realgud:gdb) gdb)
               (throw 'resolved (list :engine 'realgud :tool "gdb" :bin gdb)))
              ((and (eq eng 'gud) gdb)
               (throw 'resolved (list :engine 'gud :tool "gdb" :bin gdb)))
              ((and (eq eng 'terminal) (or lldb gdb))
               (let ((pick-gdb (and prefer-gdb gdb)))
                 (throw 'resolved (list :engine 'terminal
                                        :tool (if pick-gdb "gdb" (if lldb "lldb" "gdb"))
                                        :bin (or pick-gdb lldb gdb))))))))
          ("python"
           (when bin
             (cond
              ((and (eq eng 'dape) (fboundp 'dape) (contest--python-has-debugpy-p bin))
               (throw 'resolved (list :engine 'dape :tool "debugpy" :bin bin)))
              ((and (eq eng 'realgud) (fboundp 'realgud:pdb))
               (throw 'resolved (list :engine 'realgud :tool "pdb" :bin bin)))
              ((memq eng '(gud terminal))
               (throw 'resolved (list :engine 'gud :tool "pdb" :bin bin))))))
          ("go"
           (let ((dlv (executable-find "dlv")))
             (cond
              ((and (eq eng 'dape) (fboundp 'dape) dlv)
               (throw 'resolved (list :engine 'dape :tool "dlv" :bin dlv)))
              ((and (memq eng '(terminal realgud gud)) dlv)
               (throw 'resolved (list :engine 'terminal :tool "dlv" :bin dlv))))))
          ("java"
           (let ((jdb-bin (executable-find "jdb")))
             (when (and jdb-bin (memq eng '(gud terminal)))
               (throw 'resolved (list :engine 'gud :tool "jdb" :bin jdb-bin)))))
          ((or "javascript" "typescript")
           (let ((node (or (executable-find "node") bin)))
             (cond
              ((and (eq eng 'realgud) (fboundp 'realgud:node-inspect) node)
               (throw 'resolved (list :engine 'realgud :tool "node-inspect" :bin node)))
              ((and (eq eng 'terminal) node)
               (throw 'resolved (list :engine 'terminal :tool "node-inspect" :bin node))))))
          ("haskell"
           (let ((ghci (executable-find "ghci")))
             (when (and ghci (eq eng 'terminal))
               (throw 'resolved (list :engine 'terminal :tool "ghci" :bin ghci)))))
          ("lua"
           (when (and bin (eq eng 'terminal))
             (throw 'resolved (list :engine 'terminal :tool "lua-stepper" :bin bin))))))
      nil)))

(defun contest--debug-prepare-artifacts (&optional case-id sol-id)
  "Write solution, optional `* Debug', `in.txt', and debug binary under temp dir."
  (let ((bounds (cp--org-solution-bounds sol-id)))
    (unless bounds
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução"))
    (let* ((lang (plist-get bounds :lang))
           (entry (assoc lang cp/org-languages-alist))
           (spec (cdr entry))
           (_ (unless entry
                (user-error "Linguagem '%s' não registrada em cp/org-languages-alist" lang)))
           (bin (cp--resolve-language-binary entry))
           (_ (unless bin
                (user-error "Toolchain de '%s' não encontrado no PATH" lang)))
           (dir (file-name-as-directory
                 (expand-file-name "contest-debug" temporary-file-directory)))
           (ext (plist-get spec :ext))
           (src (expand-file-name (concat (if (string= lang "java") "Solution" "solution") ext) dir))
           (in-file (expand-file-name "in.txt" dir))
           (eff-mode (contest--effective-mode lang spec bin))
           (needs-exe (and (eq eff-mode 'compiled) (not (string= lang "go"))))
           (exe (when needs-exe
                  (expand-file-name (if (eq system-type 'windows-nt) "solution.exe" "solution.out") dir)))
           (lua-stepper (when (string= lang "lua")
                          (expand-file-name "contest-lua-dbg.lua" dir)))
           (raw-code (plist-get bounds :code))
           (dbg-code (when contest--debug-inject-enabled
                       (cp--org-extract-debug-block lang)))
           (code (cp--org-combine-with-debug lang raw-code dbg-code))
           (cases (or (cp--org-extract-test-cases)
                      (list (list :id "1" :input "" :expected nil))))
           (case-spec (or (and case-id
                               (seq-find (lambda (c) (string= (plist-get c :id) case-id)) cases))
                          (car cases)))
           (input-data (or (plist-get case-spec :input) "")))
      (unless (file-directory-p dir)
        (make-directory dir t))
      (let ((coding-system-for-write 'utf-8-unix))
        (with-temp-file src (insert code))
        (with-temp-file in-file
          (insert input-data)
          (unless (string-suffix-p "\n" input-data)
            (insert "\n")))
        (when lua-stepper
          (with-temp-file lua-stepper (insert (contest--lua-stepper-script)))))
      (when needs-exe
        (with-temp-buffer
          (let* ((coding-system-for-read 'utf-8)
                 (flags (if (and (string= lang "haskell")
                                 (string= (contest--bin-basename bin) "ghc"))
                            (list "-g" "-o" exe src)
                          (append (or (plist-get spec :debug-flags)
                                      (plist-get spec :flags))
                                  (contest--cpp-bits-include-flags lang bin)
                                  (list src "-o" exe))))
                 (exit (apply #'call-process bin nil (current-buffer) nil flags)))
            (unless (zerop exit)
              (user-error "Erro ao compilar para debug:\n%s" (buffer-string))))))
      (when (string= lang "java")
        (when-let* ((javac (executable-find "javac")))
          (with-temp-buffer
            (let ((exit (call-process javac nil (current-buffer) nil "-g" src)))
              (unless (zerop exit)
                (user-error "Erro ao compilar Java para debug:\n%s" (buffer-string)))))))
      (list :dir dir :lang lang :bin bin :src src :exe exe
            :input-file in-file :lua-stepper lua-stepper))))

(defun contest-debug (&optional case-id sol-id backend)
  "Launch runtime debugger for active solution with CASE-ID input.
With interactive prefix argument, choose BACKEND explicitly."
  (interactive
   (list nil nil
         (when current-prefix-arg
           (intern (completing-read
                    (if (fboundp 'emacs/format-prompt)
                        (emacs/format-prompt "Debugger backend" "auto")
                      "Debugger backend [auto]: ")
                    '("auto" "dape" "realgud" "gud" "terminal")
                    nil t nil nil "auto")))))
  (let* ((arts (contest--debug-prepare-artifacts case-id sol-id))
         (lang (plist-get arts :lang))
         (dir (plist-get arts :dir))
         (src (plist-get arts :src))
         (exe (plist-get arts :exe))
         (in-file (plist-get arts :input-file))
         (lua-stepper (plist-get arts :lua-stepper))
         (resolved (contest--resolve-debugger lang backend)))
    (unless resolved
      (user-error "Nenhum debugger disponível no PATH para %s" lang))
    (let ((engine (plist-get resolved :engine))
          (tool (plist-get resolved :tool))
          (bin (plist-get resolved :bin))
          (default-directory dir)
          (process-environment (append '("LOCAL=1" "CONTEST_LOCAL=1") process-environment)))
      (find-file-other-window src)
      (pcase engine
        ('dape
         (pcase lang
           ((or "c" "cpp" "rust")
            (if (string= tool "lldb-dap")
                (dape (list 'command bin
                            'command-cwd dir
                            :type "lldb-dap"
                            :request "launch"
                            :program exe
                            :cwd dir
                            :args '[]
                            :stopOnEntry t
                            :stdio (vector in-file nil nil)))
              (dape (list 'command bin
                          'command-args '("--interpreter=dap")
                          'command-cwd dir
                          :request "launch"
                          :program exe
                          :cwd dir
                          :args '[]
                          :stopAtBeginningOfMainSubprogram t))))
           ("python"
            (dape (list 'command bin
                        'command-args '("-m" "debugpy.adapter" "--host" "0.0.0.0" "--port" :autoport)
                        'port :autoport
                        :type "python"
                        :request "launch"
                        :program src
                        :cwd dir
                        :args '[]
                        :justMyCode nil
                        :console "integratedTerminal"
                        :showReturnValue t
                        :stopOnEntry t)))
           ("go"
            (dape (list 'command bin
                        'command-args '("dap" "--listen" "127.0.0.1::autoport")
                        'command-cwd dir
                        'command-insert-stderr t
                        'port :autoport
                        :type "go"
                        :request "launch"
                        :program src
                        :cwd dir
                        :stopOnEntry t)))))
        ('realgud
         (cond
          ((string= tool "lldb") (realgud--lldb (format "%s %s" bin exe)))
          ((string= tool "gdb") (realgud:gdb (format "%s -i=mi %s" bin exe)))
          ((string= tool "pdb") (realgud:pdb (format "%s -m pdb %s" bin src)))
          ((string= tool "node-inspect") (realgud:node-inspect (format "%s inspect %s" bin src)))))
        ('gud
         (cond
          ((string= tool "gdb") (gdb (format "%s -i=mi %s" bin exe)))
          ((string= tool "pdb") (pdb (format "%s -m pdb %s" bin src)))
          ((string= tool "jdb") (jdb (format "%s -classpath %s Solution" bin dir)))))
        ('terminal
         (let ((buf (pcase tool
                      ("lua-stepper"
                       (make-comint-in-buffer "contest-debug" nil bin nil lua-stepper src in-file))
                      ("ghci"
                       (make-comint-in-buffer "contest-debug" nil bin nil src))
                      ("dlv"
                       (make-comint-in-buffer "contest-debug" nil bin nil "debug" src))
                      ("lldb"
                       (make-comint-in-buffer "contest-debug" nil bin nil exe))
                      ("gdb"
                       (make-comint-in-buffer "contest-debug" nil bin nil exe))
                      (_
                       (make-comint-in-buffer "contest-debug" nil bin nil "inspect" src)))))
           (pop-to-buffer buf))))
      (message "Contest Debug (%s via %s/%s) — pausado na entrada (stdin: %s)"
               lang engine tool (file-name-nondirectory in-file))
      resolved)))

(defun cp/compile-and-run ()
  "Run Contest notebook, active `org-src' edit buffer, or standalone source file."
  (interactive)
  (cond
   ((bound-and-true-p contest-src-edit-mode)
    (contest-src-run))
   ((derived-mode-p 'org-mode)
    (contest-run))
   (t
    (unless buffer-file-name
      (user-error "Buffer has no associated file"))
    (save-buffer)
    (let* ((src (expand-file-name buffer-file-name))
           (dir (file-name-directory src))
           (ext (downcase (or (file-name-extension src) "")))
           (canon (cp--normalize-org-lang ext))
           (entry (and canon (assoc canon cp/org-languages-alist)))
           (spec (cdr entry))
           (bin (and entry (cp--resolve-language-binary entry)))
           (exe (expand-file-name
                 (concat (file-name-base src)
                         (if (eq system-type 'windows-nt) ".exe" ".out"))
                 temporary-file-directory))
           (in-path (expand-file-name "in.txt" dir))
           (input-file (when (file-exists-p in-path) in-path))
           (out-buf (get-buffer-create "*cp-output*"))
           (default-directory dir))
      (unless entry
        (user-error "Unsupported competitive programming extension: .%s" ext))
      (unless bin
        (user-error "Toolchain for %s not found in PATH" canon))
      (if (eq (plist-get spec :mode) 'runner)
          (cp--run-command-with-input
           bin (append (plist-get spec :runner-args) (list src)) input-file out-buf)
        (let* ((flags (append (plist-get spec :flags)
                              (when (cp--sanitizer-supported-p bin canon)
                                (plist-get spec :unix-flags))
                              (list src "-o" exe)))
               (compile-exit (with-current-buffer out-buf
                               (let ((inhibit-read-only t))
                                 (erase-buffer)
                                 (apply #'call-process bin nil out-buf nil flags)))))
          (if (zerop compile-exit)
              (cp--run-command-with-input exe nil input-file out-buf)
            (with-current-buffer out-buf
              (goto-char (point-max))
              (insert (format "\n[compile failed with exit %s]\n" compile-exit))))))
      (display-buffer out-buf '((display-buffer-reuse-window display-buffer-below-selected)
                                (window-height . 0.3)))))))

(defalias 'cp/run #'cp/compile-and-run)

(defun cp/workspace ()
  "Open 3-pane competitive programming layout for source, `in.txt', and output."
  (interactive)
  (let* ((src-win (selected-window))
         (dir (if buffer-file-name (file-name-directory buffer-file-name) default-directory))
         (in-file (expand-file-name "in.txt" dir))
         (out-buf (get-buffer-create "*cp-output*")))
    (delete-other-windows src-win)
    (let* ((right-win (split-window-right))
           (bottom-win (with-selected-window right-win
                         (split-window-below))))
      (with-selected-window right-win
        (find-file in-file))
      (set-window-buffer bottom-win out-buf)
      (select-window src-win))))

(defun cp/resolve-templates-dirs ()
  "Discover external competitive programming repositories without bundling bloat."
  (let* ((home (expand-file-name "~/"))
         (ws-root (or (getenv "WORKSPACE_DIR")
                      (expand-file-name "Workspace" home)))
         (candidates
          (delq nil
                (list (getenv "CP_TEMPLATES_DIR")
                      (expand-file-name "Training/Algorithms" ws-root)
                      (expand-file-name "Training/Marathon" ws-root)
                      (expand-file-name "Workspace/Training/Algorithms" home)
                      (expand-file-name "Workspace/Training/Marathon" home)))))
    (delete-dups (seq-filter #'file-directory-p candidates))))

(defun cp/new-problem (name &optional lang)
  "Create problem source NAME in LANG (`cpp' or `py') and open `cp/workspace'."
  (interactive
   (list (read-string "Problema (ex: a, solve): " "a")
         (when current-prefix-arg
           (completing-read
            (if (fboundp 'emacs/format-prompt)
                (emacs/format-prompt "Linguagem" "cpp")
              "Linguagem [cpp]: ")
            '("cpp" "py") nil t nil nil "cpp"))))
  (let* ((ext (or lang "cpp"))
         (clean-name (if (string-match-p "\\." name) name (format "%s.%s" name ext)))
         (target (expand-file-name clean-name default-directory)))
    (find-file target)
    (when (and (zerop (buffer-size))
               (member (downcase (or (file-name-extension target) "")) '("cpp" "cc" "cxx")))
      (insert "#include <bits/stdc++.h>\nusing namespace std;\n\nint main() {\n    ios::sync_with_stdio(false);\n    cin.tie(nullptr);\n\n    return 0;\n}\n"))
    (cp/workspace)))

(defun cp/insert-snippet ()
  "Insert a snippet dynamically discovered from external training repositories."
  (interactive)
  (let* ((dirs (cp/resolve-templates-dirs))
         (files (apply #'append
                       (mapcar (lambda (d)
                                 (directory-files-recursively d "\\.\\(cpp\\|hpp\\|h\\)\\'"))
                               dirs))))
    (if (null files)
        (message "Nenhum repositório externo de treino encontrado em $CP_TEMPLATES_DIR ou ~/Workspace/Training/.")
      (let* ((pairs (mapcar (lambda (f) (cons (file-name-nondirectory f) f)) files))
             (choice (completing-read
                      (if (fboundp 'emacs/format-prompt)
                          (emacs/format-prompt "Inserir snippet CP")
                        "Inserir snippet CP: ")
                      (mapcar #'car pairs) nil t))
             (path (cdr (assoc choice pairs))))
        (when (and path (file-readable-p path))
          (insert-file-contents path))))))

(when (bound-and-true-p cp/enable)
  (global-set-key (kbd "<f9>") #'cp/compile-and-run)
  (global-set-key (kbd "C-c C-p o") #'contest)
  (global-set-key (kbd "C-c C-p r") #'cp/compile-and-run)
  (global-set-key (kbd "C-c C-p d") #'contest-debug)
  (global-set-key (kbd "C-c C-p D") #'contest-toggle-debug-inject)
  (global-set-key (kbd "C-c C-p y") #'contest-copy)
  (global-set-key (kbd "C-c C-p l") #'contest-switch-language)
  (global-set-key (kbd "C-c C-p e") #'contest-edit-code)
  (global-set-key (kbd "C-c C-p +") #'contest-add-case)
  (global-set-key (kbd "C-c C-p -") #'contest-remove-case)
  (global-set-key (kbd "C-c C-p s") #'contest-add-solution)
  (global-set-key (kbd "C-c C-p S") #'contest-remove-solution)
  (global-set-key (kbd "C-c C-p k") #'contest-clear-output)
  (global-set-key (kbd "C-c C-p t") #'contest-timer-toggle)
  (global-set-key (kbd "C-c C-p T") #'contest-timer-reset)
  (global-set-key (kbd "C-c C-p w") #'cp/workspace)
  (global-set-key (kbd "C-c C-p n") #'cp/new-problem)
  (global-set-key (kbd "C-c C-p i") #'cp/insert-snippet))

(provide 'feature-cp)
