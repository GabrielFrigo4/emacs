;;; test-cp-org.el --- Contest mode notebook and multi-language runner tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'org)
(require 'org-src)

(defvar cp/org-languages-alist)
(defvar cp/org--ui-overlays)
(defvar cp/org--last-status)
(defvar cp/org-ui-mode)
(defvar cp/org-ui-mode-map)
(defvar contest-mode-map)
(defvar contest-src-edit-mode)
(defvar contest-src-edit-mode-map)
(defvar contest/timeout-seconds)
(defvar contest/default-language)
(defvar contest/auto-template)
(defvar org-src-tab-acts-natively)
(defvar org-edit-src-content-indentation)
(defvar org-src-window-setup)
(defvar org-src-lang-modes)
(defvar nerd-icons-font-family)

(declare-function cp--normalize-org-lang "etc/tools/cp")
(declare-function cp--normalize-output "etc/tools/cp")
(declare-function cp--org-extract-named-block "etc/tools/cp")
(declare-function cp--org-extract-test-cases "etc/tools/cp")
(declare-function cp--org-extract-solution "etc/tools/cp")
(declare-function cp/org--icon "etc/tools/cp")
(declare-function cp/org--make-chip "etc/tools/cp")
(declare-function cp--org-solution-bounds "etc/tools/cp")
(declare-function cp--org-strip-harness "etc/tools/cp")
(declare-function contest "etc/tools/cp")
(declare-function contest-mode "etc/tools/cp")
(declare-function contest-run "etc/tools/cp")
(declare-function contest-copy "etc/tools/cp")
(declare-function contest-copy-solution "etc/tools/cp")
(declare-function contest-switch-language "etc/tools/cp")
(declare-function contest-edit-code "etc/tools/cp")
(declare-function contest-reset "etc/tools/cp")
(declare-function contest-reset-solution "etc/tools/cp")
(declare-function contest-clear-output "etc/tools/cp")
(declare-function contest-add-case "etc/tools/cp")
(declare-function contest-remove-case "etc/tools/cp")
(declare-function contest-toggle-split "etc/tools/cp")
(declare-function contest-src-run "etc/tools/cp")
(declare-function cp/org "etc/tools/cp")
(declare-function cp/org-run "etc/tools/cp")
(declare-function cp/org-ui-mode "etc/tools/cp")
(declare-function cp/resolve-templates-dirs "etc/tools/cp")
(declare-function treesit/Ensure-or-fallback "etc/editor/treesit")

(defun test-cp/assert (cond-form &optional message)
  "Signal an error when COND-FORM evaluates to nil with optional MESSAGE."
  (unless cond-form
    (error "CP assertion failed%s" (if message (format ": %s" message) ""))))

(ert-deftest test-cp-org/language-normalization ()
  "Verify alias normalization and `contest' / `cp/org' / `leetcode' aliases."
  (dolist (pair '(("py" . "python") ("python3" . "python") ("c++" . "cpp")
                  ("cc" . "cpp") ("cxx" . "cpp") ("c" . "c") ("java" . "java")
                  ("rs" . "rust") ("go" . "go") ("golang" . "go")
                  ("hs" . "haskell") ("js" . "javascript") ("ts" . "typescript")
                  ("lua" . "lua")))
    (should (string= (cp--normalize-org-lang (car pair)) (cdr pair))))
  (should-not (cp--normalize-org-lang "brainfuck"))
  (should (eq (indirect-function 'leetcode) (indirect-function 'contest)))
  (should (eq (indirect-function 'cp/org) (indirect-function 'contest)))
  (should (string= (cp--normalize-output "1 2  \r\n3\t\r\n\n") "1 2\n3")))

(ert-deftest test-cp-org/block-extraction-and-harness-strip ()
  "Verify named block extraction, multi-case discovery, and harness stripping."
  (with-temp-buffer
    (insert "#+TITLE: Sample\n* Entrada\n#+NAME: input\n#+begin_example\n10 20\n#+end_example\n"
            "* Saída Esperada\n#+NAME: expected\n#+begin_example\n30\n#+end_example\n"
            "* Solução\n#+begin_src rust\nfn main() {}\n#+end_src\n")
    (should (string= (cp--org-extract-named-block "input") "10 20"))
    (should (string= (cp--org-extract-named-block "expected") "30"))
    (let ((sol (cp--org-extract-solution))
          (bounds (cp--org-solution-bounds)))
      (should (string= (car sol) "rust"))
      (should (string-match-p "fn main" (cdr sol)))
      (should (string= (plist-get bounds :lang) "rust"))))
  (let ((cpp-clean (cp--org-strip-harness
                    "cpp"
                    "#include <iostream>\nclass Solution {\npublic:\n    int add(int a, int b) { return a + b; }\n};\nint main() {\n    Solution s;\n    return 0;\n}")))
    (should (string-match-p "class Solution" cpp-clean))
    (should-not (string-match-p "int main" cpp-clean))
    (should-not (string-match-p "#include" cpp-clean)))
  (let ((py-clean (cp--org-strip-harness
                   "python"
                   "class Solution:\n    def solve(self):\n        return 1\n\nif __name__ == '__main__':\n    print(1)\n")))
    (should (string-match-p "class Solution" py-clean))
    (should-not (string-match-p "__main__" py-clean)))
  (let ((java-clean (cp--org-strip-harness
                     "java"
                     "import java.util.*;\nclass Solution {\n    public int f() { return 1; }\n}\npublic class Main {\n    public static void main(String[] args) {}\n}")))
    (should (string-match-p "class Solution" java-clean))
    (should-not (string-match-p "class Main" java-clean)))
  (let ((go-clean (cp--org-strip-harness
                   "go"
                   "package main\nfunc twoSum() {}\nfunc main() {\n    twoSum()\n}\n")))
    (should (string-match-p "func twoSum" go-clean))
    (should-not (string-match-p "package main" go-clean))
    (should-not (string-match-p "func main" go-clean))))

(ert-deftest test-cp-org/python-run-ac-wa-re ()
  "Verify Python AC, WA, and RE verdicts in `*contest*'."
  (skip-unless (or (executable-find "python3") (executable-find "python")))
  (unwind-protect
      (progn
        (cl-letf ((global-display-line-numbers-mode nil))
          (contest "python"))
        (with-current-buffer "*contest*"
          (should (derived-mode-p 'contest-mode))
          (should (derived-mode-p 'org-mode))
          (erase-buffer)
          (insert "#+TITLE: Sum\n* Entrada\n#+NAME: input\n#+begin_example\n7 8\n#+end_example\n"
                  "* Saída Esperada\n#+NAME: expected\n#+begin_example\n15\n#+end_example\n"
                  "* Solução\n#+begin_src python\nimport sys\na, b = map(int, sys.stdin.read().split())\nprint(a + b)\n#+end_src\n")
          (let ((ac (contest-run)))
            (should (eq (plist-get ac :status) 'ac))
            (should (string= (plist-get ac :lang) "python"))
            (should (string-match-p "AC (Accepted)" (buffer-string))))
          (goto-char (point-min))
          (search-forward "print(a + b)")
          (replace-match "print(a - b)")
          (let ((wa (contest-run)))
            (should (eq (plist-get wa :status) 'wa))
            (should (string-match-p "Esperado:" (buffer-string))))
          (goto-char (point-min))
          (search-forward "print(a - b)")
          (replace-match "raise ValueError('bad')")
          (let ((re (contest-run)))
            (should (eq (plist-get re :status) 're)))))
    (when-let* ((cb (get-buffer "*contest*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb)))))

(ert-deftest test-cp-org/cpp-run-ac-ce ()
  "Verify C++ AC and CE verdicts in `*contest*'."
  (skip-unless (or (executable-find "g++") (executable-find "clang++")))
  (unwind-protect
      (progn
        (cl-letf ((global-display-line-numbers-mode nil))
          (contest "cpp"))
        (with-current-buffer "*contest*"
          (erase-buffer)
          (insert "#+TITLE: Cpp\n* Entrada\n#+NAME: input\n#+begin_example\n4 9\n#+end_example\n"
                  "* Saída Esperada\n#+NAME: expected\n#+begin_example\n13\n#+end_example\n"
                  "* Solução\n#+begin_src cpp\n#include <iostream>\nint main(){int a,b;if(std::cin>>a>>b)std::cout<<(a+b)<<\"\\n\";}\n#+end_src\n")
          (let ((ac (contest-run)))
            (should (eq (plist-get ac :status) 'ac)))
          (goto-char (point-min))
          (search-forward "std::cout<<(a+b)")
          (replace-match "broken_syntax(")
          (let ((ce (contest-run)))
            (should (eq (plist-get ce :status) 'ce)))))
    (when-let* ((cb (get-buffer "*contest*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb)))))

(ert-deftest test-cp-org/ui-mode-and-actions ()
  "Verify `contest-mode', keybindings, toolbar chips, spacing, and actions."
  (skip-unless (or (executable-find "python3") (executable-find "python")))
  (unwind-protect
      (progn
        (cl-letf ((global-display-line-numbers-mode nil)
                  ((symbol-function 'switch-to-buffer) #'ignore))
          (contest "python"))
        (with-current-buffer "*contest*"
          (should (derived-mode-p 'contest-mode))
          (should (derived-mode-p 'org-mode))
          (should-not cp/org-ui-mode)
          (should-not indent-tabs-mode)
          (should org-src-tab-acts-natively)
          (should (zerop org-edit-src-content-indentation))
          (should header-line-format)
          (should (cl-some (lambda (ov) (overlay-get ov 'cp-org-ui))
                           (overlays-in (point-min) (point-max))))
          (should (org-link-get-parameter "cp" :follow))
          (should (eq (lookup-key contest-mode-map (kbd "<f2>")) #'contest-run))
          (should (eq (lookup-key contest-mode-map (kbd "<f3>")) #'contest-copy))
          (should (eq (lookup-key contest-mode-map (kbd "<f4>")) #'contest-copy-solution))
          (should (eq (lookup-key contest-mode-map (kbd "<f5>")) #'contest-switch-language))
          (should (eq (lookup-key contest-mode-map (kbd "<f6>")) #'contest-edit-code))
          (should (eq (lookup-key contest-mode-map (kbd "<f7>")) #'contest-add-case))
          (should (eq (lookup-key contest-mode-map (kbd "<f8>")) #'contest-remove-case))
          (should (eq (lookup-key contest-mode-map (kbd "<f9>")) #'contest-clear-output))
          (should (eq (lookup-key contest-mode-map (kbd "<f10>")) #'contest-reset))
          (should (eq (lookup-key contest-mode-map (kbd "<f11>")) #'contest-toggle-split))
          (should (string-match-p "Run" header-line-format))
          (should (string-match-p "Copy" header-line-format))
          (should (string-match-p "Solution" header-line-format))
          (should (string-match-p "python" header-line-format))
          (should (string-match-p "Code" header-line-format))
          (should (string-match-p "Case" header-line-format))
          (should (string-match-p "Clear" header-line-format))
          (should (string-match-p "Reset" header-line-format))
          (should (string-match-p "Split" header-line-format))
          (should-not (string-match-p "\\[F[0-9]+\\]" header-line-format))
          (let ((run-idx (string-match "Run" header-line-format)))
            (should run-idx)
            (should (string-match-p "\\[F2\\]" (get-text-property run-idx 'help-echo header-line-format))))
          (should-not (string-match-p "[⎘⇄↺⌫◫]" header-line-format))
          (cl-letf (((symbol-function 'display-graphic-p) (lambda (&optional _f) t))
                    ((symbol-function 'nerd-icons-codicon) (lambda (&rest _) "X")))
            (let* ((nerd-icons-font-family "Test Nerd Font")
                   (ic (cp/org--icon #'nerd-icons-codicon "nf-cod-play" 'cp/org-button-run-face nil ">"))
                   (chip (cp/org--make-chip ic "Run" "help" #'ignore 'cp/org-button-run-face))
                   (idx (string-match "X" chip)))
              (should idx)
              (should (equal (plist-get (get-text-property idx 'face chip) :family)
                             "Test Nerd Font"))))
          (let ((interprogram-cut-function #'ignore)
                (interprogram-paste-function nil)
                (kill-ring nil))
            (erase-buffer)
            (insert "#+TITLE: Multi\n* Entrada\n#+NAME: input-1\n#+begin_example\n2 3\n#+end_example\n\n"
                    "* Saída Esperada\n#+NAME: expected-1\n#+begin_example\n5\n#+end_example\n\n"
                    "* Solução\n#+begin_src python\nimport sys\na, b = map(int, sys.stdin.read().split())\nprint(a + b)\n#+end_src\n\n"
                    "* Saída Obtida\n")
            (contest-add-case)
            (should (= (length (cp--org-extract-test-cases)) 2))
            (contest-remove-case)
            (should (= (length (cp--org-extract-test-cases)) 1))
            (should (string-match-p "#\\+end_example\n\n\\* Saída Esperada" (buffer-string)))
            (should (string-match-p "#\\+end_example\n\n\\* Solução" (buffer-string)))
            (should-not (string-match-p "#\\+end_example\n\\*" (buffer-string)))
            (should-not (string-match-p "\n\n\n" (buffer-string)))
            (contest-add-case)
            (goto-char (point-min))
            (search-forward "#+NAME: input-2\n#+begin_example\n")
            (insert "10 20")
            (goto-char (point-min))
            (search-forward "#+NAME: expected-2\n#+begin_example\n")
            (insert "30")
            (let ((res-all (contest-run)))
              (should (eq (plist-get res-all :status) 'ac))
              (should (= (plist-get res-all :passed) 2))
              (should (= (plist-get res-all :total) 2)))
            (goto-char (point-min))
            (search-forward "print(a + b)")
            (replace-match "print(a * b)")
            (let ((res-wa (contest-run)))
              (should (eq (plist-get res-wa :status) 'wa)))
            (let ((copied (contest-copy nil)))
              (should (string-match-p "print" copied))
              (should (string= (current-kill 0) copied)))
            (let ((stripped (cp--org-strip-harness
                             "python"
                             "class Solution:\n    def x(self): return 1\nif __name__ == '__main__':\n    pass\n")))
              (should (string-match-p "class Solution" stripped))
              (should-not (string-match-p "__main__" stripped)))
            (contest-clear-output)
            (should (string-match-p "\\* Saída Obtida" (buffer-string)))
            (contest-switch-language "cpp")
            (should (string= (car (cp--org-extract-solution)) "cpp"))
            (goto-char (plist-get (cp--org-solution-bounds) :code-beg))
            (insert "// modified\n")
            (contest-reset-solution)
            (should-not (string-match-p "// modified" (cdr (cp--org-extract-solution))))
            (dotimes (_ 3) (contest-add-case))
            (should (= (length (cp--org-extract-test-cases)) 5))
            (should-not (string-match-p "\n\n\n" (buffer-string)))
            (contest-remove-case)
            (should (= (length (cp--org-extract-test-cases)) 4))
            (should-not (string-match-p "\n\n\n" (buffer-string)))
            (contest-reset)
            (should (= (length (cp--org-extract-test-cases)) 1))
            (should (string= (car (cp--org-extract-solution)) "cpp"))
            (should-not (string-match-p "#\\+NAME: input-2" (buffer-string)))
            (should-not (string-match-p "Status:" (buffer-string)))
            (erase-buffer)
            (insert "#+TITLE: Legacy\n* Entrada\n#+NAME: input\n#+begin_example\n1\n#+end_example\n"
                    "* Saída Esperada\n#+NAME: expected\n#+begin_example\n1\n#+end_example\n"
                    "* Solução\n#+begin_src python\nprint(1)\n#+end_src\n")
            (should (string= (plist-get (car (cp--org-extract-test-cases)) :id) "1"))
            (with-temp-buffer
              (org-mode)
              (insert "#+TITLE: MinorLegacy\n#+CP_MODE: t\n* Solução\n#+begin_src python\nprint(1)\n#+end_src\n")
              (cp/org-ui-mode 1)
              (should cp/org-ui-mode)
              (should header-line-format)
              (cp/org-ui-mode -1)
              (should-not cp/org-ui-mode)
              (should-not header-line-format)
              (should-not (cl-some (lambda (ov) (overlay-get ov 'cp-org-ui))
                                   (overlays-in (point-min) (point-max))))))))
    (when-let* ((cb (get-buffer "*contest*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb)))))

(ert-deftest test-cp-org/python-tle-and-utf8 ()
  "Verify UTF-8 stdin/stdout preservation and async TLE termination."
  (skip-unless (or (executable-find "python3") (executable-find "python")))
  (unwind-protect
      (progn
        (cl-letf ((global-display-line-numbers-mode nil)
                  ((symbol-function 'switch-to-buffer) #'ignore))
          (contest "python"))
        (with-current-buffer "*contest*"
          (erase-buffer)
          (insert "#+TITLE: UTF8\n* Entrada\n#+NAME: input-1\n#+begin_example\nolá café\n#+end_example\n\n"
                  "* Saída Esperada\n#+NAME: expected-1\n#+begin_example\nolá café\n#+end_example\n\n"
                  "* Solução\n#+begin_src python\nimport sys\nprint(sys.stdin.read().strip())\n#+end_src\n\n"
                  "* Saída Obtida\n")
          (let ((utf-res (contest-run)))
            (should (eq (plist-get utf-res :status) 'ac))
            (should (string= (cp--normalize-output (plist-get utf-res :actual)) "olá café")))
          (erase-buffer)
          (insert "#+TITLE: TLE\n* Entrada\n#+NAME: input-1\n#+begin_example\n1\n#+end_example\n\n"
                  "* Saída Esperada\n#+NAME: expected-1\n#+begin_example\n1\n#+end_example\n\n"
                  "* Solução\n#+begin_src python\nimport time\ntime.sleep(5)\nprint(1)\n#+end_src\n\n"
                  "* Saída Obtida\n")
          (let* ((t0 (float-time))
                 (contest/timeout-seconds 0.35)
                 (tle-res (contest-run))
                 (elapsed (- (float-time) t0)))
            (should (eq (plist-get tle-res :status) 'tle))
            (should (< elapsed 2.0))
            (should (string-match-p "TLE (Time Limit Exceeded)" (buffer-string))))))
    (when-let* ((cb (get-buffer "*contest*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb)))))

(ert-deftest test-cp-org/edit-code-sync ()
  "Verify `contest-edit-code' opens `contest-src-edit-mode' and syncs on run."
  (skip-unless (or (executable-find "python3") (executable-find "python")))
  (let ((edit-buf nil)
        (org-src-window-setup 'current-window))
    (unwind-protect
        (progn
          (cl-letf ((global-display-line-numbers-mode nil))
            (contest "python"))
          (with-current-buffer "*contest*"
            (erase-buffer)
            (insert "#+TITLE: Edit\n* Entrada\n#+NAME: input-1\n#+begin_example\n2 5\n#+end_example\n\n"
                    "* Saída Esperada\n#+NAME: expected-1\n#+begin_example\n7\n#+end_example\n\n"
                    "* Solução\n#+begin_src python\nimport sys\na, b = map(int, sys.stdin.read().split())\nprint(a + b)\n#+end_src\n\n"
                    "* Saída Obtida\n")
            (goto-char (point-min)))
          (set-window-buffer (selected-window) "*contest*")
          (contest-edit-code)
          (setq edit-buf (current-buffer))
          (should (bound-and-true-p org-src-mode))
          (should (bound-and-true-p contest-src-edit-mode))
          (should (eq (lookup-key contest-src-edit-mode-map (kbd "<f2>")) #'contest-src-run))
          (let ((res (contest-src-run)))
            (should (eq (plist-get res :status) 'ac)))
          (org-edit-src-exit)
          (should (eq (current-buffer) (get-buffer "*contest*")))
          (should (string-match-p "AC (Accepted)" (buffer-string))))
      (when (and edit-buf (buffer-live-p edit-buf))
        (let ((kill-buffer-query-functions nil))
          (kill-buffer edit-buf)))
      (when-let* ((cb (get-buffer "*contest*")))
        (let ((kill-buffer-query-functions nil))
          (kill-buffer cb))))))

(ert-deftest test-cp-org/config-robustness-guards ()
  "Verify Org lang routing, hidden-buffer TS guard, and space indentation."
  (should (eq (cdr (assoc "cc" org-src-lang-modes)) 'c++))
  (should (eq (cdr (assoc "python" org-src-lang-modes)) 'python))
  (let ((prompted nil)
        (hidden-buf (generate-new-buffer " *org-src-fontification:python-mode*")))
    (unwind-protect
        (with-current-buffer hidden-buf
          (cl-letf (((symbol-function 'y-or-n-p)
                     (lambda (&rest _) (setq prompted t) nil))
                    ((symbol-function 'treesit-language-available-p)
                     (lambda (&rest _) nil)))
            (treesit/Ensure-or-fallback 'python 'fundamental-mode 'python-ts-mode)
            (should-not prompted)
            (should (eq major-mode 'fundamental-mode))))
      (when (buffer-live-p hidden-buf)
        (kill-buffer hidden-buf))))
  (with-temp-buffer
    (python-mode)
    (should-not indent-tabs-mode)))

(ert-deftest test-cp-org/preserve-existing-and-negative ()
  "Verify overwrite decline preservation and missing block error handling."
  (unwind-protect
      (progn
        (with-current-buffer (get-buffer-create "*contest*")
          (erase-buffer)
          (insert "EXISTING_SOLUTION"))
        (cl-letf (((symbol-function 'called-interactively-p) (lambda (&rest _) t))
                  ((symbol-function 'y-or-n-p) (lambda (&rest _) nil))
                  ((symbol-function 'switch-to-buffer) #'ignore)
                  (global-display-line-numbers-mode nil))
          (contest "python"))
        (with-current-buffer "*contest*"
          (should (string= (buffer-string) "EXISTING_SOLUTION"))))
    (when-let* ((cb (get-buffer "*contest*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb))))
  (with-temp-buffer
    (insert "#+TITLE: Empty\n* Entrada\n")
    (should-error (contest-run))
    (should-error (contest-copy))))

(ert-deftest test-cp-org/templates-dir-resolution ()
  "Verify CP template directory discovery via WORKSPACE_DIR."
  (let* ((tmp (make-temp-file "emacs-cp-dirs-" t))
         (ws-m (expand-file-name "Training/Marathon" tmp)))
    (unwind-protect
        (progn
          (make-directory ws-m t)
          (let ((process-environment (cl-list* (format "WORKSPACE_DIR=%s" tmp)
                                               "CP_TEMPLATES_DIR="
                                               process-environment)))
            (should (member (directory-file-name ws-m)
                            (mapcar #'directory-file-name (cp/resolve-templates-dirs))))))
      (ignore-errors (delete-directory tmp t)))))

(ert-deftest test-cp-org/file-activation-and-auto-template ()
  "Verify short extensions, `#+CONTEST: t', empty file scaffold, and no heuristic."
  (dolist (sample '("a.contest.org" "a.cp.org" "a.contest" "a.cp"))
    (let ((matched nil))
      (dolist (pair auto-mode-alist)
        (when (and (null matched)
                   (stringp (car pair))
                   (string-match-p (car pair) sample))
          (setq matched (cdr pair))))
      (should (eq matched 'contest-mode))))
  (let* ((tmp-dir (make-temp-file "emacs-contest-files-" t))
         (cp-file (expand-file-name "two-sum.cp" tmp-dir))
         (org-contest (expand-file-name "explicit.org" tmp-dir))
         (org-plain (expand-file-name "regular-notes.org" tmp-dir))
         (cp-buf nil)
         (org-c-buf nil)
         (org-p-buf nil))
    (unwind-protect
        (cl-letf ((global-display-line-numbers-mode nil))
          (setq cp-buf (find-file-noselect cp-file))
          (with-current-buffer cp-buf
            (should (derived-mode-p 'contest-mode))
            (should-not (buffer-modified-p))
            (should (string-match-p "^#\\+TITLE: two-sum$" (buffer-string)))
            (should (string-match-p "^#\\+CONTEST: t$" (buffer-string)))
            (should (string= (car (cp--org-extract-solution)) "python")))
          (with-temp-file org-contest
            (insert "#+TITLE: CF 1920A\n#+CONTEST: t\n\n* Solução\n#+begin_src python\nprint(1)\n#+end_src\n"))
          (setq org-c-buf (find-file-noselect org-contest))
          (with-current-buffer org-c-buf
            (should (derived-mode-p 'contest-mode)))
          (with-temp-file org-plain
            (insert "#+TITLE: Notas\n* Solução\n#+NAME: input-1\n#+begin_example\n1\n#+end_example\n"))
          (setq org-p-buf (find-file-noselect org-plain))
          (with-current-buffer org-p-buf
            (should (derived-mode-p 'org-mode))
            (should-not (derived-mode-p 'contest-mode))
            (should-not cp/org-ui-mode)))
      (dolist (b (list cp-buf org-c-buf org-p-buf))
        (when (and b (buffer-live-p b))
          (let ((kill-buffer-query-functions nil))
            (kill-buffer b))))
      (ignore-errors (delete-directory tmp-dir t)))))

(ert-deftest test-cp-org/edge-cases-and-canonical-order ()
  "Verify empty-buffer safety and canonical section order on auto-heal."
  (with-temp-buffer
    (contest-mode)
    (should (zerop (buffer-size)))
    (contest-clear-output)
    (should (zerop (buffer-size)))
    (contest-switch-language "python")
    (should (string= (car (cp--org-extract-solution)) "python"))
    (should (string-match-p "^#\\+CONTEST: t$" (buffer-string))))
  (with-temp-buffer
    (contest-mode)
    (insert "* Enunciado\n\n* Saída Obtida\n")
    (contest-add-case)
    (contest-switch-language "cpp")
    (let ((text (buffer-string))
          (p-enun nil)
          (p-ent nil)
          (p-exp nil)
          (p-sol nil)
          (p-out nil))
      (setq p-enun (string-match "^\\* Enunciado$" text)
            p-ent  (string-match "^\\* Entrada$" text)
            p-exp  (string-match "^\\* Saída Esperada$" text)
            p-sol  (string-match "^\\* Solução$" text)
            p-out  (string-match "^\\* Saída Obtida$" text))
      (should (and p-enun p-ent p-exp p-sol p-out))
      (should (< p-enun p-ent p-exp p-sol p-out))
      (should-not (string-match-p "\n\n\n" text)))))

(ert-deftest test-cp-org/stderr-debug-isolation ()
  "Verify stderr debug output never pollutes AC/WA judge and `-DLOCAL' works."
  (skip-unless (or (executable-find "python3") (executable-find "python")))
  (unwind-protect
      (progn
        (cl-letf ((global-display-line-numbers-mode nil))
          (contest "python"))
        (with-current-buffer "*contest*"
          (erase-buffer)
          (insert "#+TITLE: Stderr\n#+CONTEST: t\n* Entrada\n#+NAME: input-1\n#+begin_example\n42\n#+end_example\n\n"
                  "* Saída Esperada\n#+NAME: expected-1\n#+begin_example\n42\n#+end_example\n\n"
                  "* Solução\n#+begin_src python\nimport sys\nv = sys.stdin.read().strip()\nprint(f'dbg: x={v}', file=sys.stderr)\nprint(v)\n#+end_src\n\n"
                  "* Saída Obtida\n")
          (let ((res (contest-run)))
            (should (eq (plist-get res :status) 'ac))
            (should (string-match-p "dbg: x=42" (plist-get res :stderr)))
            (should (string-match-p "Debug (stderr):" (buffer-string)))))
        (when (or (executable-find "g++") (executable-find "clang++"))
          (with-current-buffer "*contest*"
            (erase-buffer)
            (insert "#+TITLE: CppDbg\n#+CONTEST: t\n* Entrada\n#+NAME: input-1\n#+begin_example\n1\n#+end_example\n\n"
                    "* Saída Esperada\n#+NAME: expected-1\n#+begin_example\n99\n#+end_example\n\n"
                    "* Solução\n#+begin_src cpp\n#include <iostream>\nint main(){\n#ifdef LOCAL\n    std::cerr << \"dbg_cpp\\n\";\n#endif\n    std::cout << 99 << \"\\n\";\n}\n#+end_src\n\n"
                    "* Saída Obtida\n")
            (let ((res (contest-run)))
              (should (eq (plist-get res :status) 'ac))
              (should (string-match-p "dbg_cpp" (plist-get res :stderr)))
              (should (string-match-p "Debug (stderr):" (buffer-string)))))))
    (when-let* ((cb (get-buffer "*contest*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb)))))

(defun test-cp/run ()
  "Legacy entry point delegating to ERT suite for `cp-org'."
  (ert-run-tests-batch "^test-cp-org/"))

(when (and noninteractive (not (bound-and-true-p test-runner/active)))
  (ert-run-tests-batch-and-exit "^test-cp-org/"))
