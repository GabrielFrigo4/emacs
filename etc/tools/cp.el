;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Competitive Programming Runner & LeetCode Org Notebook
;; ----------------------------------------------------------------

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
     :bins ("python3" "python")
     :mode runner
     :starter "import sys\n\ndef solve():\n    data = sys.stdin.read().strip()\n    if not data:\n        return\n\nsolve()")
    ("cpp"
     :aliases ("c++" "cc" "cxx")
     :ext ".cpp"
     :bins ("g++" "clang++")
     :mode compiled
     :flags ("-std=c++23" "-O2" "-Wall" "-Wextra")
     :unix-flags ("-fsanitize=address,undefined")
     :starter "#include <bits/stdc++.h>\nusing namespace std;\n\nint main() {\n    ios::sync_with_stdio(false);\n    cin.tie(nullptr);\n\n    return 0;\n}")
    ("c"
     :aliases ()
     :ext ".c"
     :bins ("gcc" "clang")
     :mode compiled
     :flags ("-std=c23" "-O2" "-Wall" "-Wextra")
     :unix-flags ("-fsanitize=address,undefined")
     :starter "#include <stdio.h>\n\nint main(void) {\n    return 0;\n}")
    ("java"
     :aliases ()
     :ext ".java"
     :bins ("java")
     :mode runner
     :starter "import java.util.*;\n\npublic class Solution {\n    public static void main(String[] args) {\n        Scanner sc = new Scanner(System.in);\n    }\n}")
    ("rust"
     :aliases ("rs")
     :ext ".rs"
     :bins ("rustc")
     :mode compiled
     :flags ("-O")
     :starter "use std::io::{self, Read};\n\nfn main() {\n    let mut input = String::new();\n    let _ = io::stdin().read_to_string(&mut input);\n}")
    ("go"
     :aliases ("golang")
     :ext ".go"
     :bins ("go")
     :mode runner
     :runner-args ("run")
     :starter "package main\n\nimport \"fmt\"\n\nfunc main() {\n    _ = fmt.Sprint()\n}")
    ("haskell"
     :aliases ("hs")
     :ext ".hs"
     :bins ("runghc")
     :mode runner
     :starter "main :: IO ()\nmain = do\n    contents <- getContents\n    putStr contents")
    ("javascript"
     :aliases ("js")
     :ext ".js"
     :bins ("bun" "node")
     :mode runner
     :starter "const fs = require('fs');\nconst input = fs.readFileSync(0, 'utf8').trim();")
    ("typescript"
     :aliases ("ts")
     :ext ".ts"
     :bins ("bun" "tsx")
     :mode runner
     :starter "import * as fs from 'fs';\nconst input = fs.readFileSync(0, 'utf8').trim();")
    ("lua"
     :aliases ()
     :ext ".lua"
     :bins ("luajit" "lua")
     :mode runner
     :starter "local input = io.read('*a')"))
  "Declarative specification of supported languages for `cp/org' and `cp/org-run'.")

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

(defun cp--resolve-language-binary (lang-spec)
  "Resolve first installed compiler or interpreter binary for LANG-SPEC."
  (let* ((canon (car lang-spec))
         (override (cond ((string= canon "cpp") cp/cpp-compiler)
                         ((string= canon "c") cp/c-compiler)
                         (t nil))))
    (or override
        (seq-some #'executable-find (plist-get (cdr lang-spec) :bins)))))

(defun cp--run-command-with-input (cmd args input-file output-buf)
  "Execute CMD with ARGS feeding INPUT-FILE into OUTPUT-BUF and return elapsed ms."
  (let ((start (float-time))
        (exit-code nil))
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

(defun cp--org-extract-solution ()
  "Return (LANG . CODE) from the solution src block in current Org buffer."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t)
          (block-re "^[ \t]*#\\+begin_src[ \t]+\\([^ \t\n]+\\).*$"))
      (when (re-search-forward "^\\*+[ \t]+Solu[cç][aã]o\\b" nil t)
        (forward-line 1))
      (unless (re-search-forward block-re nil t)
        (goto-char (point-min))
        (re-search-forward block-re nil t))
      (when (match-string 1)
        (let* ((raw-lang (match-string 1))
               (canon (or (cp--normalize-org-lang raw-lang)
                          (downcase raw-lang)))
               (beg (progn (forward-line 1) (point))))
          (when (re-search-forward "^[ \t]*#\\+end_src[ \t]*$" nil t)
            (cons canon
                  (buffer-substring-no-properties beg (match-beginning 0)))))))))

(defun cp--org-update-output-section (status elapsed-ms actual expected)
  "Update or insert `* Saída Obtida' in current Org buffer cleanly.
Records judge STATUS, ELAPSED-MS duration, ACTUAL output, and EXPECTED diff."
  (let* ((label (pcase status
                  ('ac "AC (Accepted)")
                  ('wa "WA (Wrong Answer)")
                  ('ce "CE (Compile Error)")
                  ('re "RE (Runtime Error)")
                  (_ "OK (Executed)")))
         (body (concat
                (format "* Saída Obtida\nStatus: %s | Tempo: %.2f ms\n\n" label elapsed-ms)
                "#+begin_example\n"
                (string-trim-right (or actual "") "\n")
                "\n#+end_example\n"
                (if (eq status 'wa)
                    (concat "\nEsperado:\n#+begin_example\n"
                            (string-trim-right (or expected "") "\n")
                            "\n#+end_example\n")
                  ""))))
    (save-excursion
      (goto-char (point-min))
      (if (re-search-forward "^\\*[ \t]+Sa[ií]da Obtida\\b.*$" nil t)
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
        (insert body)))))

(defun cp/org (&optional lang)
  "Open universal LeetCode/CP Org notebook prompting for LANG interactively."
  (interactive
   (list (completing-read "Linguagem (Lit Code / Org): "
                          (mapcar #'car cp/org-languages-alist)
                          nil t nil nil "python")))
  (let* ((target-lang (or (cp--normalize-org-lang (or lang "python"))
                          "python"))
         (spec (cdr (assoc target-lang cp/org-languages-alist)))
         (starter (or (plist-get spec :starter) ""))
         (buf (get-buffer-create "*cp-org*")))
    (with-current-buffer buf
      (when (and (not (derived-mode-p 'org-mode))
                 (fboundp 'org-mode))
        (org-mode))
      (when (or (zerop (buffer-size))
                (and lang
                     (called-interactively-p 'any)
                     (y-or-n-p "Buffer *cp-org* já possui conteúdo. Substituir template? ")))
        (erase-buffer)
        (insert
         (format
          (concat "#+TITLE: Problema\n\n"
                  "* Enunciado\n\n"
                  "* Entrada\n#+NAME: input\n#+begin_example\n\n#+end_example\n\n"
                  "* Saída Esperada\n#+NAME: expected\n#+begin_example\n\n#+end_example\n\n"
                  "* Solução\n#+begin_src %s\n%s\n#+end_src\n\n"
                  "* Saída Obtida\n")
          target-lang
          starter)))
      (goto-char (point-min))
      (when (re-search-forward "^#\\+begin_src " nil t)
        (forward-line 1)))
    (switch-to-buffer buf)
    buf))

(defalias 'leetcode #'cp/org)

(defun cp/org-run ()
  "Execute the solution src block inside current Org buffer and compare."
  (interactive)
  (let ((sol (cp--org-extract-solution)))
    (unless sol
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução"))
    (let* ((lang (car sol))
           (entry (assoc lang cp/org-languages-alist))
           (spec (cdr entry))
           (_ (unless entry
                (user-error "Linguagem '%s' não registrada em cp/org-languages-alist" lang)))
           (bin (cp--resolve-language-binary entry))
           (_ (unless bin
                (user-error "Toolchain de '%s' não encontrado no PATH" lang)))
           (code (cdr sol))
           (input-data (or (cp--org-extract-named-block "input") ""))
           (expected-raw (cp--org-extract-named-block "expected"))
           (src (make-temp-file "cp-org-" nil (plist-get spec :ext)))
           (in-file (make-temp-file "cp-org-in-" nil ".txt"))
           (exe (when (eq (plist-get spec :mode) 'compiled)
                  (make-temp-file "cp-org-bin-" nil
                                  (if (eq system-type 'windows-nt) ".exe" ".out"))))
           (status 'ok)
           (elapsed-ms 0.0)
           (exit-code 0)
           (actual ""))
      (unwind-protect
          (with-temp-buffer
            (let ((out-buf (current-buffer)))
              (with-temp-file src (insert code))
              (with-temp-file in-file
                (insert input-data)
                (unless (string-suffix-p "\n" input-data)
                  (insert "\n")))
              (if (eq (plist-get spec :mode) 'runner)
                  (let* ((rargs (append (plist-get spec :runner-args) (list src)))
                         (t0 (float-time)))
                    (setq exit-code (apply #'call-process bin in-file out-buf nil rargs)
                          elapsed-ms (* 1000.0 (- (float-time) t0))
                          actual (buffer-string)))
                (let* ((flags (append (plist-get spec :flags)
                                      (when (cp--sanitizer-supported-p bin lang)
                                        (plist-get spec :unix-flags))
                                      (list src "-o" exe)))
                       (c-exit (apply #'call-process bin nil out-buf nil flags)))
                  (if (not (zerop c-exit))
                      (setq exit-code c-exit
                            status 'ce
                            actual (buffer-string))
                    (erase-buffer)
                    (let ((t0 (float-time)))
                      (setq exit-code (apply #'call-process exe in-file out-buf nil nil)
                            elapsed-ms (* 1000.0 (- (float-time) t0))
                            actual (buffer-string))))))))
        (ignore-errors (when (file-exists-p src) (delete-file src)))
        (ignore-errors (when (file-exists-p in-file) (delete-file in-file)))
        (ignore-errors (when (and exe (file-exists-p exe)) (delete-file exe))))
      (when (eq status 'ok)
        (if (not (zerop exit-code))
            (setq status 're)
          (when (and expected-raw
                     (not (string-empty-p (cp--normalize-output expected-raw))))
            (setq status
                  (if (string= (cp--normalize-output actual)
                               (cp--normalize-output expected-raw))
                      'ac
                    'wa)))))
      (cp--org-update-output-section status elapsed-ms actual expected-raw)
      (message "CP Org (%s): %s (%.2f ms)" lang (upcase (symbol-name status)) elapsed-ms)
      (list :status status :lang lang :elapsed-ms elapsed-ms :exit-code exit-code
            :actual actual :expected expected-raw))))

(defun cp/compile-and-run ()
  "Run Org CP buffer in-place or compile/execute source file with `in.txt'."
  (interactive)
  (if (derived-mode-p 'org-mode)
      (cp/org-run)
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
                                (window-height . 0.3))))))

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
           (completing-read "Linguagem: " '("cpp" "py") nil t nil nil "cpp"))))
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
             (choice (completing-read "Inserir snippet CP: " (mapcar #'car pairs) nil t))
             (path (cdr (assoc choice pairs))))
        (when (and path (file-readable-p path))
          (insert-file-contents path))))))

(when (bound-and-true-p cp/enable)
  (global-set-key (kbd "<f9>") #'cp/compile-and-run)
  (global-set-key (kbd "C-c C-p o") #'cp/org)
  (global-set-key (kbd "C-c C-p r") #'cp/compile-and-run)
  (global-set-key (kbd "C-c C-p w") #'cp/workspace)
  (global-set-key (kbd "C-c C-p n") #'cp/new-problem)
  (global-set-key (kbd "C-c C-p i") #'cp/insert-snippet))

(provide 'feature-cp)
