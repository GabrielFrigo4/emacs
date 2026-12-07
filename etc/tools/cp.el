;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Competitive Programming Runner & Contest Mode
;; ----------------------------------------------------------------

(autoload 'org-edit-special "org-src" nil t)
(autoload 'org-edit-src-save "org-src" nil t)
(autoload 'org-edit-src-exit "org-src" nil t)
(declare-function org-src-source-buffer "org-src" ())
(declare-function org-link-set-parameters "ol" (type &rest parameters))

(defcustom contest/timeout-seconds 3.0
  "Maximum execution time in seconds per test case before TLE."
  :type 'number
  :group 'tools)

(defcustom contest/default-language "python"
  "Default language used when scaffolding an empty `contest-mode' file."
  :type 'string
  :group 'tools)

(defcustom contest/auto-template t
  "When non-nil, auto-populate empty newly visited `contest-mode' files."
  :type 'boolean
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
     :bins ("python3" "python")
     :mode runner
     :starter "import sys\n\ndef solve():\n    data = sys.stdin.read().strip()\n    if not data:\n        return\n\nsolve()")
    ("cpp"
     :aliases ("c++" "cc" "cxx")
     :ext ".cpp"
     :bins ("g++" "clang++")
     :mode compiled
     :flags ("-std=c++23" "-O2" "-Wall" "-Wextra" "-DLOCAL")
     :unix-flags ("-fsanitize=address,undefined")
     :starter "#include <bits/stdc++.h>\nusing namespace std;\n\nint main() {\n    ios::sync_with_stdio(false);\n    cin.tie(nullptr);\n\n    return 0;\n}")
    ("c"
     :aliases ()
     :ext ".c"
     :bins ("gcc" "clang")
     :mode compiled
     :flags ("-std=c23" "-O2" "-Wall" "-Wextra" "-DLOCAL")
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

(defun cp--resolve-language-binary (lang-spec)
  "Resolve first installed compiler or interpreter binary for LANG-SPEC."
  (let* ((canon (car lang-spec))
         (override (cond ((string= canon "cpp") cp/cpp-compiler)
                         ((string= canon "c") cp/c-compiler)
                         (t nil))))
    (or override
        (seq-some #'executable-find (plist-get (cdr lang-spec) :bins)))))

(defun cp--run-process-with-timeout (cmd args input-data &optional timeout-seconds)
  "Execute CMD with ARGS feeding INPUT-DATA under TIMEOUT-SECONDS limit."
  (let* ((timeout (or timeout-seconds contest/timeout-seconds 3.0))
         (coding-system-for-read 'utf-8)
         (coding-system-for-write 'utf-8-unix)
         (process-environment (append '("PYTHONUTF8=1" "PYTHONIOENCODING=utf-8")
                                      process-environment))
         (payload (if (and input-data (not (string-suffix-p "\n" input-data)))
                      (concat input-data "\n")
                    (or input-data "")))
         (out-buf (generate-new-buffer " *contest-runner-out*"))
         (err-buf (generate-new-buffer " *contest-runner-err*"))
         (t0 (float-time))
         (timed-out nil)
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
                      (< (- (float-time) t0) timeout))
            (accept-process-output proc 0.02)
            (when (and err-proc (process-live-p err-proc))
              (accept-process-output err-proc 0.005)))
          (setq elapsed-ms (* 1000.0 (- (float-time) t0)))
          (when (and proc (process-live-p proc))
            (setq timed-out t)
            (ignore-errors (delete-process proc))
            (accept-process-output nil 0.02))
          (when (and proc (not timed-out))
            (accept-process-output proc 0.005)
            (setq exit-code (process-exit-status proc))
            (let ((err-deadline (+ (float-time) 0.05)))
              (while (and err-proc
                          (process-live-p err-proc)
                          (< (float-time) err-deadline))
                (accept-process-output err-proc 0.005))))
          (list :timed-out timed-out
                :exit-code (if timed-out -1 exit-code)
                :elapsed-ms elapsed-ms
                :output (with-current-buffer out-buf (buffer-string))
                :stderr (with-current-buffer err-buf (buffer-string))))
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
     (:background "#252526"
                  :foreground "#d4d4d4"
                  :box (:line-width (-1 . -1) :color "#3c3c3c")
                  :weight semi-bold))
    (t (:foreground "cyan" :weight bold)))
  "Face for interactive Contest toolbar chips."
  :group 'tools)

(defface cp/org-button-run-face
  '((((class color) (min-colors 256))
     (:background "#1f3524"
                  :foreground "#98c379"
                  :box (:line-width (-1 . -1) :color "#3f6b47")
                  :weight bold))
    (t (:foreground "green" :weight bold)))
  "Face for the Run action chip in Org CP buffers."
  :group 'tools)

(defface cp/org-button-copy-face
  '((((class color) (min-colors 256))
     (:background "#1e2f42"
                  :foreground "#61afef"
                  :box (:line-width (-1 . -1) :color "#3b5f85")
                  :weight bold))
    (t (:foreground "blue" :weight bold)))
  "Face for the Copy action chip in Org CP buffers."
  :group 'tools)

(defface cp/org-button-hover-face
  '((((class color) (min-colors 256))
     (:background "#2d3b55"
                  :foreground "#ffffff"
                  :box (:line-width (-1 . -1) :color "#569cd6")
                  :weight bold))
    (t (:background "blue" :foreground "white" :weight bold)))
  "Hover face for interactive Contest toolbar chips."
  :group 'tools)

(defface cp/org-status-ac-face
  '((((class color) (min-colors 256))
     (:background "#193022"
                  :foreground "#7ec699"
                  :box (:line-width (-1 . -1) :color "#2d6a4f")
                  :weight bold))
    (t (:foreground "green" :weight bold)))
  "Face for Accepted status badge in Org CP buffers."
  :group 'tools)

(defface cp/org-status-err-face
  '((((class color) (min-colors 256))
     (:background "#3b1d22"
                  :foreground "#f2777a"
                  :box (:line-width (-1 . -1) :color "#7a2e38")
                  :weight bold))
    (t (:foreground "red" :weight bold)))
  "Face for WA/CE/RE/TLE status badge in Contest buffers."
  :group 'tools)

(defvar-local cp/org--last-status nil
  "Plist storing the latest `cp/org-run' result for the current buffer.")

(defvar-local cp/org--ui-overlays nil
  "List of virtual toolbar overlays active in the current Org CP buffer.")

(defvar-local cp/org--saved-header-line nil
  "Previous `header-line-format' saved before enabling `cp/org-ui-mode'.")

(defvar-local cp/org--saved-header-line-p nil
  "Non-nil when `cp/org--saved-header-line' captured a buffer-local value.")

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

(defun cp--org-extract-test-cases ()
  "Extract all paired `input*' and `expected*' blocks from current Org buffer."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t)
          (cases nil))
      (while (re-search-forward "^[ \t]*#\\+NAME:[ \t]*input\\([-_]?[A-Za-z0-9]+\\)?[ \t]*$" nil t)
        (let* ((name-pos (match-beginning 0))
               (suffix (or (match-string 1) ""))
               (raw-id (replace-regexp-in-string "\\`[-_]+" "" suffix))
               (clean-id (if (string-empty-p raw-id) "1" raw-id)))
          (forward-line 1)
          (when (looking-at "^[ \t]*#\\+begin_\\(example\\|src\\)\\(?:[ \t].*\\)?$")
            (let ((end-re (format "^[ \t]*#\\+end_%s[ \t]*$" (regexp-quote (match-string 1))))
                  (beg (progn (forward-line 1) (point))))
              (when (re-search-forward end-re nil t)
                (let* ((input-str (string-trim-right
                                   (buffer-substring-no-properties beg (match-beginning 0))
                                   "\n"))
                       (exp-str
                        (if (string-empty-p suffix)
                            (or (cp--org-extract-named-block "expected")
                                (cp--org-extract-named-block "expected-1")
                                (cp--org-extract-named-block "expected_1"))
                          (or (cp--org-extract-named-block (concat "expected" suffix))
                              (cp--org-extract-named-block (concat "expected-" clean-id))
                              (cp--org-extract-named-block (concat "expected_" clean-id))
                              (cp--org-extract-named-block (concat "expected" clean-id))))))
                  (push (list :id (if (string-empty-p clean-id) "default" clean-id)
                              :name (concat "input" suffix)
                              :pos name-pos
                              :input input-str
                              :expected exp-str)
                        cases)))))))
      (nreverse cases))))

(defun cp--org-solution-bounds ()
  "Return plist with solution block metadata and buffer positions, or nil."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search t)
          (block-re "^[ \t]*#\\+begin_src[ \t]+\\([^ \t\n]+\\).*$"))
      (when (re-search-forward "^\\*+[ \t]+Solu[cç][aã]o\\b" nil t)
        (forward-line 1))
      (when (or (re-search-forward block-re nil t)
                (progn
                  (goto-char (point-min))
                  (re-search-forward block-re nil t)))
        (let* ((begin-pos (match-beginning 0))
               (raw-lang (match-string 1))
               (canon (or (cp--normalize-org-lang raw-lang)
                          (downcase raw-lang)))
               (code-beg (progn (forward-line 1) (point))))
          (when (re-search-forward "^[ \t]*#\\+end_src[ \t]*$" nil t)
            (list :lang canon
                  :raw-lang raw-lang
                  :begin-pos begin-pos
                  :code-beg code-beg
                  :code-end (match-beginning 0)
                  :end-pos (match-end 0)
                  :code (buffer-substring-no-properties code-beg (match-beginning 0)))))))))

(defun cp--org-extract-solution ()
  "Return (LANG . CODE) from the solution src block in current Org buffer."
  (when-let* ((bounds (cp--org-solution-bounds)))
    (cons (plist-get bounds :lang)
          (plist-get bounds :code))))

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

(defun cp--org-update-output-section (status elapsed-ms actual expected &optional body-override stderr-str)
  "Update or insert `* Saída Obtida' in current Contest buffer cleanly.
Records judge STATUS, ELAPSED-MS duration, ACTUAL output, EXPECTED diff,
BODY-OVERRIDE, or STDERR-STR debug stream."
  (let* ((label (pcase status
                  ('ac "AC (Accepted)")
                  ('wa "WA (Wrong Answer)")
                  ('ce "CE (Compile Error)")
                  ('re "RE (Runtime Error)")
                  ('tle "TLE (Time Limit Exceeded)")
                  (_ "OK (Executed)")))
         (trimmed-err (string-trim-right (or stderr-str "") "\n"))
         (body (or body-override
                   (concat
                    (format "* Saída Obtida\nStatus: %s | Tempo: %.2f ms\n\n" label elapsed-ms)
                    "#+begin_example\n"
                    (string-trim-right (or actual "") "\n")
                    "\n#+end_example\n"
                    (if (eq status 'wa)
                        (concat "\nEsperado:\n#+begin_example\n"
                                (string-trim-right (or expected "") "\n")
                                "\n#+end_example\n")
                      "")
                    (if (not (string-empty-p trimmed-err))
                        (concat "\nDebug (stderr):\n#+begin_example\n"
                                trimmed-err
                                "\n#+end_example\n")
                      "")))))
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
        (insert body))))
  (let ((buf (current-buffer)))
    (dolist (win (get-buffer-window-list buf nil t))
      (unless (eq win (selected-window))
        (with-selected-window win
          (goto-char (point-min))
          (when (let ((case-fold-search t))
                  (re-search-forward "^\\*[ \t]+Sa[ií]da Obtida\\b" nil t))
            (beginning-of-line)
            (recenter 0)))))))

(defun cp--org-format-multi-case-body (status passed total total-ms results)
  "Format `* Saída Obtida' body for multi-case run with RESULTS."
  (let* ((head-label (pcase status
                       ('ac (format "AC (Accepted %d/%d)" passed total))
                       ('wa (format "WA (Wrong Answer %d/%d)" passed total))
                       ('ce "CE (Compile Error)")
                       ('re (format "RE (Runtime Error %d/%d)" passed total))
                       ('tle (format "TLE (Time Limit Exceeded %d/%d)" passed total))
                       (_ (format "OK (%d/%d)" passed total))))
         (chunks (list (format "* Saída Obtida\nStatus: %s | Tempo: %.2f ms\n\n"
                               head-label total-ms))))
    (dolist (res results)
      (let ((id (plist-get res :id))
            (st (plist-get res :status))
            (ms (plist-get res :elapsed-ms))
            (act (string-trim-right (or (plist-get res :actual) "") "\n"))
            (err-s (string-trim-right (or (plist-get res :stderr) "") "\n"))
            (exp (plist-get res :expected)))
        (push (format "** Caso %s: %s (%.2f ms)\n#+begin_example\n%s\n#+end_example\n"
                      id (upcase (symbol-name st)) ms act)
              chunks)
        (when (and (eq st 'wa) exp)
          (push (format "Esperado:\n#+begin_example\n%s\n#+end_example\n"
                        (string-trim-right exp "\n"))
                chunks))
        (unless (string-empty-p err-s)
          (push (format "Debug (stderr):\n#+begin_example\n%s\n#+end_example\n" err-s)
                chunks))))
    (apply #'concat (nreverse chunks))))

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
  (if (and (not raw-tty) (display-graphic-p) (fboundp fn))
      (let* ((nerd-icons-scale-factor 1.0)
             (glyph (funcall fn name :v-adjust 0.0))
             (icon-family (or (bound-and-true-p nerd-icons-font-family)
                              (and (fboundp 'interface/resolve-nerd-icons-font)
                                   (interface/resolve-nerd-icons-font))
                              "Symbols Nerd Font"))
             (merged (list :family icon-family :inherit face)))
        (propertize glyph 'face merged 'font-lock-face merged))
    (propertize fallback 'face face)))

(defun cp/org--make-chip (icon text help action &optional face)
  "Build clickable propertized toolbar chip ICON + TEXT with HELP, ACTION, and FACE."
  (let* ((chip-face (or face 'cp/org-button-face))
         (map (make-sparse-keymap))
         (invoke (lambda ()
                   (if (commandp action)
                       (call-interactively action)
                     (funcall action))))
         (mouse-invoker (lambda (event)
                          (interactive "e")
                          (when-let* ((win (posn-window (event-start event))))
                            (when (window-live-p win)
                              (select-window win)))
                          (funcall invoke)))
         (kbd-invoker (lambda ()
                        (interactive)
                        (funcall invoke)))
         (chip (concat
                (propertize " " 'face chip-face)
                (if (and icon (not (string-empty-p icon)))
                    (concat icon (propertize " " 'face chip-face))
                  "")
                (propertize (concat text " ") 'face chip-face))))
    (define-key map [mouse-1] mouse-invoker)
    (define-key map [header-line mouse-1] mouse-invoker)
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

(defun cp/org--status-chip (raw-tty)
  "Build status badge chip from `cp/org--last-status' honoring RAW-TTY."
  (let* ((st (plist-get cp/org--last-status :status))
         (ms (or (plist-get cp/org--last-status :elapsed-ms) 0.0))
         (passed (plist-get cp/org--last-status :passed))
         (total (plist-get cp/org--last-status :total))
         (count-str (if (and total (> total 1) passed)
                        (format " %d/%d" passed total)
                      ""))
         (badge (lambda (face icon-fn icon-name fb text)
                  (let ((ic (cp/org--icon icon-fn icon-name face raw-tty fb)))
                    (concat
                     (propertize " " 'face face)
                     (if (and ic (not (string-empty-p ic)))
                         (concat ic (propertize " " 'face face))
                       "")
                     (propertize (concat text " ") 'face face))))))
    (cond
     ((null st)
      (funcall badge 'cp/org-button-face #'nerd-icons-codicon "nf-cod-circle" "*" "Idle"))
     ((memq st '(ac ok))
      (funcall badge 'cp/org-status-ac-face #'nerd-icons-codicon "nf-cod-pass_filled" "OK"
               (format "%s%s %.1fms" (upcase (symbol-name st)) count-str ms)))
     (t
      (funcall badge 'cp/org-status-err-face #'nerd-icons-codicon "nf-cod-error" "ERR"
               (format "%s%s %.1fms" (upcase (symbol-name st)) count-str ms))))))

(defun cp/org--toolbar-string (&optional mode)
  "Render clickable Contest toolbar string according to MODE (`full' or `inline')."
  (let* ((full-p (or (eq mode t) (eq mode 'full)))
         (raw-tty (cp/org--raw-tty-p))
         (sol (cp--org-extract-solution))
         (lang (or (car sol) "none"))
         (sep (if raw-tty " " "  "))
         (icon (lambda (fn name face fb) (cp/org--icon fn name face raw-tty fb)))
         (core-chips
          (list
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-play" 'cp/org-button-run-face ">")
            "Run"
            "[F2] Executar casos de teste (C-c C-p r)"
            #'contest-run
            'cp/org-button-run-face)
           (cp/org--make-chip
            (funcall icon #'nerd-icons-mdicon "nf-md-content_copy" 'cp/org-button-copy-face "#")
            "Copy"
            "[F3] Copiar código completo com imports/main (Codeforces/AtCoder)"
            #'contest-copy
            'cp/org-button-copy-face)
           (cp/org--make-chip
            (funcall icon #'nerd-icons-codicon "nf-cod-code" 'cp/org-button-copy-face "{}")
            "Solution"
            "[F4] Copiar apenas class/func Solution sem main() (LeetCode)"
            #'contest-copy-solution
            'cp/org-button-copy-face)))
         (extra-chips
          (when full-p
            (delq nil
                  (list
                   (cp/org--make-chip
                    (funcall icon #'nerd-icons-mdicon "nf-md-swap_horizontal" 'cp/org-button-face "<>")
                    lang
                    "[F5] Trocar linguagem da solução (C-c C-p l)"
                    #'contest-switch-language)
                   (cp/org--make-chip
                    (funcall icon #'nerd-icons-codicon "nf-cod-edit" 'cp/org-button-face "E")
                    "Code"
                    "[F6] Editar solução no modo nativo (LSP/Tree-sitter; C-c ')"
                    #'contest-edit-code)
                   (cp/org--make-chip
                    (funcall icon #'nerd-icons-codicon "nf-cod-add" 'cp/org-button-face "+")
                    (if raw-tty "+Case" "Case")
                    "[F7] Adicionar caso de teste (C-c C-p +)"
                    #'contest-add-case)
                   (cp/org--make-chip
                    (funcall icon #'nerd-icons-codicon "nf-cod-remove" 'cp/org-button-face "-")
                    (if raw-tty "-Case" "Case")
                    "[F8] Remover último caso de teste (C-c C-p -)"
                    #'contest-remove-case)
                   (cp/org--make-chip
                    (funcall icon #'nerd-icons-codicon "nf-cod-clear_all" 'cp/org-button-face "~")
                    "Clear"
                    "[F9] Limpar seção de saída obtida (C-c C-p k)"
                    #'contest-clear-output)
                   (cp/org--make-chip
                    (funcall icon #'nerd-icons-codicon "nf-cod-discard" 'cp/org-button-face "!")
                    "Reset"
                    "[F10] Reiniciar notebook completo | Só código (C-u <f10>)"
                    #'contest-reset)
                   (cp/org--make-chip
                    (funcall icon #'nerd-icons-codicon "nf-cod-split_horizontal" 'cp/org-button-face "|")
                    "Split"
                    "[F11] Alternar janela dividida para Saída Obtida"
                    #'contest-toggle-split)
                   (cp/org--status-chip raw-tty)))))
         (chips (append core-chips extra-chips)))
    (mapconcat #'identity chips sep)))

(defun contest-ui-refresh ()
  "Refresh virtual toolbar overlays and pinned header-line in Contest buffer."
  (when (or (derived-mode-p 'contest-mode)
            (bound-and-true-p cp/org-ui-mode))
    (cp/org-ui-clear-overlays)
    (setq header-line-format (concat " " (cp/org--toolbar-string 'full)))
    (when-let* ((bounds (cp--org-solution-bounds))
                (pos (plist-get bounds :begin-pos)))
      (let ((ov (make-overlay pos pos nil t nil)))
        (overlay-put ov 'cp-org-ui t)
        (overlay-put ov 'before-string (concat (cp/org--toolbar-string 'inline) "\n"))
        (push ov cp/org--ui-overlays)))
    (let ((cases (cp--org-extract-test-cases)))
      (when (> (length cases) 1)
        (let ((raw-tty (cp/org--raw-tty-p)))
          (dolist (c cases)
            (let* ((id (plist-get c :id))
                   (pos (plist-get c :pos))
                   (ov (make-overlay pos pos nil t nil))
                   (chip (cp/org--make-chip
                          (cp/org--icon #'nerd-icons-codicon "nf-cod-play"
                                        'cp/org-button-run-face raw-tty ">")
                          (format "Run #%s" id)
                          (format "Executar apenas caso %s" id)
                          (let ((cid id))
                            (lambda () (contest-run cid)))
                          'cp/org-button-run-face)))
              (overlay-put ov 'cp-org-ui t)
              (overlay-put ov 'before-string (concat chip " "))
              (push ov cp/org--ui-overlays))))))))

(defalias 'cp/org-ui-refresh #'contest-ui-refresh)

(defun cp/org-copy (&optional solution-only)
  "Copy solution source code to clipboard; strip driver when SOLUTION-ONLY."
  (interactive "P")
  (let ((sol (cp--org-extract-solution)))
    (unless sol
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução"))
    (let* ((lang (car sol))
           (raw (string-trim-right (cdr sol) "\n"))
           (text (if solution-only (cp--org-strip-harness lang raw) raw)))
      (kill-new text)
      (when (and (display-graphic-p) (fboundp 'gui-set-selection))
        (ignore-errors (gui-set-selection 'CLIPBOARD text)))
      (message "%s"
               (cond
                ((and solution-only (string= text raw))
                 (format "CP Org: código completo copiado (sem harness/Solution para filtrar, %d linhas)"
                         (length (split-string text "\n"))))
                (solution-only
                 (format "CP Org: Solution copiado sem harness (%d linhas, %d chars)"
                         (length (split-string text "\n"))
                         (length text)))
                (t
                 (format "CP Org: código completo copiado (%d linhas, %d chars)"
                         (length (split-string text "\n"))
                         (length text)))))
      text)))

(defun cp/org-copy-solution ()
  "Copy only the solution class/function without local harness to clipboard."
  (interactive)
  (cp/org-copy t))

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
             "* Entrada\n#+NAME: input-1\n#+begin_example\n\n#+end_example\n\n"
             "* Saída Esperada\n#+NAME: expected-1\n#+begin_example\n\n#+end_example\n\n"
             "* Solução\n#+begin_src %s\n%s\n#+end_src\n\n"
             "* Saída Obtida\n")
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

(defun cp/org-switch-language (&optional lang)
  "Switch the `* Solução' source block to LANG, auto-healing missing sections."
  (interactive
   (list (completing-read "Trocar linguagem: "
                          (mapcar #'car cp/org-languages-alist)
                          nil t nil nil "python")))
  (let* ((target-lang (or (cp--normalize-org-lang (or lang "python"))
                          "python"))
         (spec (cdr (assoc target-lang cp/org-languages-alist)))
         (_ (unless spec
              (user-error "Linguagem '%s' não registrada em cp/org-languages-alist" lang)))
         (starter (or (plist-get spec :starter) ""))
         (bounds (cp--org-solution-bounds)))
    (cond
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
         (format "#+begin_src %s\n%s\n#+end_src" target-lang starter)
         '("^\\*[ \t]+Sa[ií]da Obtida\\b")))))
    (setq cp/org--last-status nil)
    (contest-ui-refresh)
    (message "Contest: linguagem alterada para %s" target-lang)
    target-lang))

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
  "Clear `* Saída Obtida' contents when present and reset cached judge badge."
  (interactive)
  (let ((has-output-section
         (save-excursion
           (goto-char (point-min))
           (let ((case-fold-search t))
             (re-search-forward "^\\*[ \t]+Sa[ií]da Obtida\\b" nil t)))))
    (if has-output-section
        (progn
          (cp--org-update-output-section 'ok 0.0 "" nil "* Saída Obtida\n")
          (setq cp/org--last-status nil)
          (contest-ui-refresh)
          (message "CP Org: saída limpa"))
      (setq cp/org--last-status nil)
      (contest-ui-refresh)
      (message "Contest: nenhuma seção * Saída Obtida para limpar"))))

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

(defun cp/org-add-case ()
  "Append a paired `input-N' and `expected-N' test case in current Org buffer."
  (interactive)
  (let* ((cases (cp--org-extract-test-cases))
         (max-idx 1))
    (dolist (c cases)
      (let ((id (plist-get c :id)))
        (when (string-match "\\`[0-9]+\\'" id)
          (setq max-idx (max max-idx (string-to-number id))))))
    (let* ((next-idx (if (null cases) 1 (max 2 (1+ max-idx))))
           (in-name (format "input-%d" next-idx))
           (exp-name (format "expected-%d" next-idx))
           (in-block (format "#+NAME: %s\n#+begin_example\n\n#+end_example" in-name))
           (exp-block (format "#+NAME: %s\n#+begin_example\n\n#+end_example" exp-name))
           (cursor-pos nil))
      (save-excursion
        (setq cursor-pos
              (cp--org-append-block-in-section
               "^\\*[ \t]+Entrada\\b.*$" in-block "* Entrada"
               '("^\\*[ \t]+Sa[ií]da Esperada\\b"
                 "^\\*[ \t]+Solu[cç][aã]o\\b"
                 "^\\*[ \t]+Sa[ií]da Obtida\\b")))
        (cp--org-append-block-in-section
         "^\\*[ \t]+Sa[ií]da Esperada\\b.*$" exp-block "* Saída Esperada"
         '("^\\*[ \t]+Solu[cç][aã]o\\b"
           "^\\*[ \t]+Sa[ií]da Obtida\\b")))
      (when (and (called-interactively-p 'any) cursor-pos)
        (goto-char cursor-pos))
      (cp/org-ui-refresh)
      (message "CP Org: caso %d adicionado (%s / %s)" next-idx in-name exp-name)
      (cons in-name exp-name))))

(defun cp/org-remove-case ()
  "Remove the last test case pair when more than one case exists."
  (interactive)
  (let ((cases (cp--org-extract-test-cases)))
    (when (<= (length cases) 1)
      (user-error "Mantendo pelo menos 1 caso de teste no notebook"))
    (let* ((last-id (plist-get (car (last cases)) :id))
           (in-names (list (concat "input-" last-id) (concat "input_" last-id)))
           (exp-names (list (concat "expected-" last-id) (concat "expected_" last-id))))
      (cp--org-delete-named-block in-names)
      (cp--org-delete-named-block exp-names)
      (setq cp/org--last-status nil)
      (cp/org-ui-refresh)
      (message "CP Org: caso %s removido" last-id)
      last-id)))

(defun cp/org-toggle-split ()
  "Toggle split window focused on `* Saída Obtida' for the current Org buffer."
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
                  (re-search-forward "^\\*[ \t]+Sa[ií]da Obtida\\b" nil t))
            (beginning-of-line)
            (recenter 0)))))))

(defun cp/org--follow-link (path)
  "Dispatch custom `cp:' Org link PATH actions."
  (cond
   ((string= path "run") (contest-run))
   ((string-prefix-p "run:" path) (contest-run (substring path 4)))
   ((string= path "copy") (contest-copy nil))
   ((string= path "copy-solution") (contest-copy t))
   ((string= path "lang") (call-interactively #'contest-switch-language))
   ((string= path "edit") (contest-edit-code))
   ((string= path "add-case") (contest-add-case))
   ((string= path "remove-case") (contest-remove-case))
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
  "Open `* Solução' block in its native language major mode (LSP/Tree-sitter)."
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
  (define-key map (kbd "<f3>")  #'contest-copy)
  (define-key map (kbd "<f4>")  #'contest-copy-solution)
  (define-key map (kbd "<f5>")  #'contest-switch-language)
  (define-key map (kbd "<f6>")  #'contest-edit-code)
  (define-key map (kbd "<f7>")  #'contest-add-case)
  (define-key map (kbd "<f8>")  #'contest-remove-case)
  (define-key map (kbd "<f9>")  #'contest-clear-output)
  (define-key map (kbd "<f10>") #'contest-reset)
  (define-key map (kbd "<f11>") #'contest-toggle-split)
  (define-key map (kbd "C-c C-p r") #'contest-run)
  (define-key map (kbd "C-c C-p y") #'contest-copy)
  (define-key map (kbd "C-c C-p Y") #'contest-copy-solution)
  (define-key map (kbd "C-c C-p l") #'contest-switch-language)
  (define-key map (kbd "C-c C-p e") #'contest-edit-code)
  (define-key map (kbd "C-c C-p +") #'contest-add-case)
  (define-key map (kbd "C-c C-p -") #'contest-remove-case)
  (define-key map (kbd "C-c C-p k") #'contest-clear-output)
  map)

(defvar contest-mode-map
  (contest--apply-keybindings (make-sparse-keymap))
  "Keymap active in `contest-mode' buffers.")

(defvar cp/org-ui-mode-map
  (contest--apply-keybindings (make-sparse-keymap))
  "Keymap active when `cp/org-ui-mode' is enabled.")

(defun contest--cleanup-ui ()
  "Clear Contest toolbar overlays and restore previous `header-line-format'."
  (cp/org-ui-clear-overlays)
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

(defun contest-src--refresh-header ()
  "Render compact Contest toolbar in the active `org-src' edit buffer."
  (when (bound-and-true-p contest-src-edit-mode)
    (let* ((parent (contest-src--parent-buffer))
           (raw-tty (cp/org--raw-tty-p))
           (sep (if raw-tty " " "  "))
           (status (when (buffer-live-p parent)
                     (buffer-local-value 'cp/org--last-status parent)))
           (icon (lambda (fn name face fb)
                   (cp/org--icon fn name face raw-tty fb)))
           (chips
            (list
             (cp/org--make-chip
              (funcall icon #'nerd-icons-codicon "nf-cod-play" 'cp/org-button-run-face ">")
              "Run"
              "[F2] Salvar e executar casos de teste"
              #'contest-src-run
              'cp/org-button-run-face)
             (cp/org--make-chip
              (funcall icon #'nerd-icons-mdicon "nf-md-content_copy" 'cp/org-button-copy-face "#")
              "Copy"
              "[F3] Salvar e copiar código completo"
              #'contest-src-copy
              'cp/org-button-copy-face)
             (cp/org--make-chip
              (funcall icon #'nerd-icons-codicon "nf-cod-code" 'cp/org-button-copy-face "{}")
              "Solution"
              "[F4] Salvar e copiar apenas Solution"
              #'contest-src-copy-solution
              'cp/org-button-copy-face)
             (cp/org--make-chip
              (funcall icon #'nerd-icons-codicon "nf-cod-check" 'cp/org-button-face "v")
              "Done"
              "[F6] Salvar e voltar ao caderno Contest (C-c ')"
              #'org-edit-src-exit)
             (let ((cp/org--last-status status))
               (cp/org--status-chip raw-tty)))))
      (setq header-line-format (concat " " (mapconcat #'identity chips sep))))))

(defun contest-src--sync-to-parent (parent)
  "Sync current `org-src' buffer back to PARENT without prompting if unvisited."
  (if (buffer-file-name parent)
      (org-edit-src-save)
    (cl-letf (((symbol-function 'save-buffer) #'ignore))
      (org-edit-src-save))))

(defun contest-src-run (&optional case-id)
  "Sync current edit buffer to parent Contest notebook and run CASE-ID."
  (interactive)
  (let ((parent (contest-src--parent-buffer)))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (prog1 (with-current-buffer parent
             (contest-run case-id))
      (contest-src--refresh-header))))

(defun contest-src-copy (&optional solution-only)
  "Sync edit buffer to parent Contest notebook and copy code to clipboard."
  (interactive "P")
  (let ((parent (contest-src--parent-buffer)))
    (unless parent
      (user-error "Buffer atual não está associado a um caderno Contest"))
    (contest-src--sync-to-parent parent)
    (with-current-buffer parent
      (contest-copy solution-only))))

(defun contest-src-copy-solution ()
  "Sync edit buffer and copy only class/function Solution to clipboard."
  (interactive)
  (contest-src-copy t))

(defvar contest-src-edit-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "<f2>") #'contest-src-run)
    (define-key map (kbd "<f3>") #'contest-src-copy)
    (define-key map (kbd "<f4>") #'contest-src-copy-solution)
    (define-key map (kbd "<f6>") #'org-edit-src-exit)
    (define-key map (kbd "C-c C-p r") #'contest-src-run)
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

(defun contest (&optional lang)
  "Open multi-language Contest notebook prompting for LANG interactively."
  (interactive
   (list (completing-read "Linguagem (Contest): "
                          (mapcar #'car cp/org-languages-alist)
                          nil t nil nil "python")))
  (let* ((target-lang (or (cp--normalize-org-lang (or lang "python"))
                          "python"))
         (buf (get-buffer-create "*contest*")))
    (with-current-buffer buf
      (unless (derived-mode-p 'contest-mode)
        (contest-mode))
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
    buf))

(defalias 'cp/org #'contest)
(defalias 'leetcode #'contest)

(defun cp--org-run-single-case (case-spec spec bin src _in-file exe)
  "Execute one CASE-SPEC using SPEC, BIN, SRC, and optional EXE."
  (let* ((id (plist-get case-spec :id))
         (input-data (or (plist-get case-spec :input) ""))
         (expected-raw (plist-get case-spec :expected))
         (runner-cmd (if (eq (plist-get spec :mode) 'runner) bin exe))
         (rargs (when (eq (plist-get spec :mode) 'runner)
                  (append (plist-get spec :runner-args) (list src))))
         (run-res (cp--run-process-with-timeout
                   runner-cmd rargs input-data contest/timeout-seconds))
         (timed-out (plist-get run-res :timed-out))
         (exit-code (plist-get run-res :exit-code))
         (elapsed-ms (plist-get run-res :elapsed-ms))
         (actual (or (plist-get run-res :output) ""))
         (stderr-out (or (plist-get run-res :stderr) ""))
         (status 'ok))
    (cond
     (timed-out (setq status 'tle))
     ((not (zerop exit-code)) (setq status 're))
     ((and expected-raw
           (not (string-empty-p (cp--normalize-output expected-raw))))
      (setq status
            (if (string= (cp--normalize-output actual)
                         (cp--normalize-output expected-raw))
                'ac
              'wa))))
    (list :id id :status status :elapsed-ms elapsed-ms :exit-code exit-code
          :actual actual :stderr stderr-out :expected expected-raw)))

(defun contest-run (&optional case-id)
  "Execute solution src block in current Contest buffer for CASE-ID or all cases."
  (interactive)
  (let ((sol (cp--org-extract-solution)))
    (unless sol
      (user-error "Nenhum bloco #+begin_src encontrado em * Solução (use <f5> ou <f10>)"))
    (let* ((lang (car sol))
           (entry (assoc lang cp/org-languages-alist))
           (spec (cdr entry))
           (_ (unless entry
                (user-error "Linguagem '%s' não registrada em cp/org-languages-alist" lang)))
           (bin (cp--resolve-language-binary entry))
           (_ (unless bin
                (user-error "Toolchain de '%s' não encontrado no PATH" lang)))
           (code (cdr sol))
           (all-cases (or (cp--org-extract-test-cases)
                          (list (list :id "default" :input "" :expected nil))))
           (cases (if case-id
                      (or (seq-filter (lambda (c) (string= (plist-get c :id) case-id))
                                      all-cases)
                          (user-error "Caso de teste '%s' não encontrado" case-id))
                    all-cases))
           (src (make-temp-file "cp-org-" nil (plist-get spec :ext)))
           (exe (when (eq (plist-get spec :mode) 'compiled)
                  (make-temp-file "cp-org-bin-" nil
                                  (if (eq system-type 'windows-nt) ".exe" ".out"))))
           (compile-failed nil)
           (compile-out "")
           (compile-exit 0)
           (results nil))
      (unwind-protect
          (progn
            (let ((coding-system-for-write 'utf-8-unix))
              (with-temp-file src (insert code)))
            (when (eq (plist-get spec :mode) 'compiled)
              (with-temp-buffer
                (let* ((coding-system-for-read 'utf-8)
                       (flags (append (plist-get spec :flags)
                                      (when (cp--sanitizer-supported-p bin lang)
                                        (plist-get spec :unix-flags))
                                      (list src "-o" exe)))
                       (c-exit (apply #'call-process bin nil (current-buffer) nil flags)))
                  (unless (zerop c-exit)
                    (setq compile-failed t
                          compile-exit c-exit
                          compile-out (buffer-string))))))
            (unless compile-failed
              (dolist (c cases)
                (push (cp--org-run-single-case c spec bin src nil exe) results))
              (setq results (nreverse results))))
        (ignore-errors (when (file-exists-p src) (delete-file src)))
        (ignore-errors (when (and exe (file-exists-p exe)) (delete-file exe))))
      (let* ((total (length cases))
             (overall-status
              (cond
               (compile-failed 'ce)
               ((seq-some (lambda (r) (eq (plist-get r :status) 'tle)) results) 'tle)
               ((seq-some (lambda (r) (eq (plist-get r :status) 're)) results) 're)
               ((seq-some (lambda (r) (eq (plist-get r :status) 'wa)) results) 'wa)
               ((seq-every-p (lambda (r) (eq (plist-get r :status) 'ac)) results) 'ac)
               (t 'ok)))
             (passed (cl-count-if (lambda (r) (memq (plist-get r :status) '(ac ok))) results))
             (total-ms (if compile-failed
                           0.0
                         (cl-reduce #'+ results :key (lambda (r) (plist-get r :elapsed-ms)) :initial-value 0.0)))
             (first-res (car results))
             (actual (if compile-failed compile-out (plist-get first-res :actual)))
             (first-stderr (unless compile-failed (plist-get first-res :stderr)))
             (expected-raw (when first-res (plist-get first-res :expected)))
             (exit-code (if compile-failed compile-exit (plist-get first-res :exit-code))))
        (if (and (= total 1) (not compile-failed))
            (cp--org-update-output-section
             overall-status total-ms actual expected-raw nil first-stderr)
          (if compile-failed
              (cp--org-update-output-section 'ce 0.0 compile-out nil)
            (cp--org-update-output-section
             overall-status total-ms actual expected-raw
             (cp--org-format-multi-case-body overall-status passed total total-ms results))))
        (setq cp/org--last-status (list :status overall-status
                                        :elapsed-ms total-ms
                                        :passed passed
                                        :total total))
        (contest-ui-refresh)
        (message "Contest (%s): %s (%.2f ms)" lang (upcase (symbol-name overall-status)) total-ms)
        (list :status overall-status :lang lang :elapsed-ms total-ms :exit-code exit-code
              :passed passed :total total
              :actual actual :stderr first-stderr :expected expected-raw :cases results)))))

(defalias 'cp/org-run #'contest-run)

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
  (global-set-key (kbd "C-c C-p o") #'contest)
  (global-set-key (kbd "C-c C-p r") #'cp/compile-and-run)
  (global-set-key (kbd "C-c C-p y") #'contest-copy)
  (global-set-key (kbd "C-c C-p l") #'contest-switch-language)
  (global-set-key (kbd "C-c C-p e") #'contest-edit-code)
  (global-set-key (kbd "C-c C-p +") #'contest-add-case)
  (global-set-key (kbd "C-c C-p -") #'contest-remove-case)
  (global-set-key (kbd "C-c C-p k") #'contest-clear-output)
  (global-set-key (kbd "C-c C-p w") #'cp/workspace)
  (global-set-key (kbd "C-c C-p n") #'cp/new-problem)
  (global-set-key (kbd "C-c C-p i") #'cp/insert-snippet))

(provide 'feature-cp)
