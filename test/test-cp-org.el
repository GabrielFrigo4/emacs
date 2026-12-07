;;; test-cp-org.el --- LeetCode Org notebook and multi-language runner tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'org)

(defvar cp/org-languages-alist)
(defvar cp/org--ui-overlays)
(defvar cp/org--last-status)
(defvar cp/org-ui-mode)
(defvar cp/org-ui-mode-map)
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
(declare-function cp/org "etc/tools/cp")
(declare-function cp/org-run "etc/tools/cp")
(declare-function cp/org-copy "etc/tools/cp")
(declare-function cp/org-copy-solution "etc/tools/cp")
(declare-function cp/org-switch-language "etc/tools/cp")
(declare-function cp/org-reset "etc/tools/cp")
(declare-function cp/org-reset-solution "etc/tools/cp")
(declare-function cp/org-clear-output "etc/tools/cp")
(declare-function cp/org-add-case "etc/tools/cp")
(declare-function cp/org-remove-case "etc/tools/cp")
(declare-function cp/org-toggle-split "etc/tools/cp")
(declare-function cp/org-ui-mode "etc/tools/cp")
(declare-function cp/resolve-templates-dirs "etc/tools/cp")

(defun test-cp/assert (cond-form &optional message)
  "Signal an error when COND-FORM evaluates to nil with optional MESSAGE."
  (unless cond-form
    (error "CP assertion failed%s" (if message (format ": %s" message) ""))))

(ert-deftest test-cp-org/language-normalization ()
  "Verify alias normalization and `leetcode' alias binding."
  (dolist (pair '(("py" . "python") ("python3" . "python") ("c++" . "cpp")
                  ("cc" . "cpp") ("cxx" . "cpp") ("c" . "c") ("java" . "java")
                  ("rs" . "rust") ("go" . "go") ("golang" . "go")
                  ("hs" . "haskell") ("js" . "javascript") ("ts" . "typescript")
                  ("lua" . "lua")))
    (should (string= (cp--normalize-org-lang (car pair)) (cdr pair))))
  (should-not (cp--normalize-org-lang "brainfuck"))
  (should (eq (indirect-function 'leetcode) (indirect-function 'cp/org)))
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
  "Verify Python AC, WA, and RE verdicts in `*cp-org*'."
  (skip-unless (or (executable-find "python3") (executable-find "python")))
  (unwind-protect
      (progn
        (cl-letf ((global-display-line-numbers-mode nil))
          (cp/org "python"))
        (with-current-buffer "*cp-org*"
          (erase-buffer)
          (insert "#+TITLE: Sum\n* Entrada\n#+NAME: input\n#+begin_example\n7 8\n#+end_example\n"
                  "* Saída Esperada\n#+NAME: expected\n#+begin_example\n15\n#+end_example\n"
                  "* Solução\n#+begin_src python\nimport sys\na, b = map(int, sys.stdin.read().split())\nprint(a + b)\n#+end_src\n")
          (let ((ac (cp/org-run)))
            (should (eq (plist-get ac :status) 'ac))
            (should (string= (plist-get ac :lang) "python"))
            (should (string-match-p "AC (Accepted)" (buffer-string))))
          (goto-char (point-min))
          (search-forward "print(a + b)")
          (replace-match "print(a - b)")
          (let ((wa (cp/org-run)))
            (should (eq (plist-get wa :status) 'wa))
            (should (string-match-p "Esperado:" (buffer-string))))
          (goto-char (point-min))
          (search-forward "print(a - b)")
          (replace-match "raise ValueError('bad')")
          (let ((re (cp/org-run)))
            (should (eq (plist-get re :status) 're)))))
    (when-let* ((cb (get-buffer "*cp-org*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb)))))

(ert-deftest test-cp-org/cpp-run-ac-ce ()
  "Verify C++ AC and CE verdicts in `*cp-org*'."
  (skip-unless (or (executable-find "g++") (executable-find "clang++")))
  (unwind-protect
      (progn
        (cl-letf ((global-display-line-numbers-mode nil))
          (cp/org "cpp"))
        (with-current-buffer "*cp-org*"
          (erase-buffer)
          (insert "#+TITLE: Cpp\n* Entrada\n#+NAME: input\n#+begin_example\n4 9\n#+end_example\n"
                  "* Saída Esperada\n#+NAME: expected\n#+begin_example\n13\n#+end_example\n"
                  "* Solução\n#+begin_src cpp\n#include <iostream>\nint main(){int a,b;if(std::cin>>a>>b)std::cout<<(a+b)<<\"\\n\";}\n#+end_src\n")
          (let ((ac (cp/org-run)))
            (should (eq (plist-get ac :status) 'ac)))
          (goto-char (point-min))
          (search-forward "std::cout<<(a+b)")
          (replace-match "broken_syntax(")
          (let ((ce (cp/org-run)))
            (should (eq (plist-get ce :status) 'ce)))))
    (when-let* ((cb (get-buffer "*cp-org*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb)))))

(ert-deftest test-cp-org/ui-mode-and-actions ()
  "Verify virtual overlay toolbar, `header-line-format', copy, add-case, lang, reset, clear, and `cp:' links."
  (skip-unless (or (executable-find "python3") (executable-find "python")))
  (unwind-protect
      (progn
        (cl-letf ((global-display-line-numbers-mode nil)
                  ((symbol-function 'switch-to-buffer) #'ignore))
          (cp/org "python"))
        (with-current-buffer "*cp-org*"
          (should cp/org-ui-mode)
          (should header-line-format)
          (should (cl-some (lambda (ov) (overlay-get ov 'cp-org-ui))
                           (overlays-in (point-min) (point-max))))
          (should (org-link-get-parameter "cp" :follow))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f2>")) #'cp/org-run))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f3>")) #'cp/org-copy))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f4>")) #'cp/org-copy-solution))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f5>")) #'cp/org-switch-language))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f6>")) #'cp/org-add-case))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f7>")) #'cp/org-remove-case))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f8>")) #'cp/org-clear-output))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f9>")) #'cp/org-reset))
          (should (eq (lookup-key cp/org-ui-mode-map (kbd "<f10>")) #'cp/org-toggle-split))
          (should (string-match-p "Run" header-line-format))
          (should (string-match-p "Copy" header-line-format))
          (should (string-match-p "Solution" header-line-format))
          (should (string-match-p "python" header-line-format))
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
            (insert "#+TITLE: Multi\n* Entrada\n#+NAME: input-1\n#+begin_example\n2 3\n#+end_example\n"
                    "* Saída Esperada\n#+NAME: expected-1\n#+begin_example\n5\n#+end_example\n"
                    "* Solução\n#+begin_src python\nimport sys\na, b = map(int, sys.stdin.read().split())\nprint(a + b)\n#+end_src\n"
                    "* Saída Obtida\n")
            (cp/org-add-case)
            (should (= (length (cp--org-extract-test-cases)) 2))
            (goto-char (point-min))
            (search-forward "#+NAME: input-2\n#+begin_example\n")
            (insert "10 20")
            (goto-char (point-min))
            (search-forward "#+NAME: expected-2\n#+begin_example\n")
            (insert "30")
            (let ((res-all (cp/org-run)))
              (should (eq (plist-get res-all :status) 'ac))
              (should (= (plist-get res-all :passed) 2))
              (should (= (plist-get res-all :total) 2)))
            (goto-char (point-min))
            (search-forward "print(a + b)")
            (replace-match "print(a * b)")
            (let ((res-wa (cp/org-run)))
              (should (eq (plist-get res-wa :status) 'wa)))
            (let ((copied (cp/org-copy nil)))
              (should (string-match-p "print" copied))
              (should (string= (current-kill 0) copied)))
            (let ((stripped (cp--org-strip-harness
                             "python"
                             "class Solution:\n    def x(self): return 1\nif __name__ == '__main__':\n    pass\n")))
              (should (string-match-p "class Solution" stripped))
              (should-not (string-match-p "__main__" stripped)))
            (cp/org-clear-output)
            (should (string-match-p "\\* Saída Obtida" (buffer-string)))
            (cp/org-switch-language "cpp")
            (should (string= (car (cp--org-extract-solution)) "cpp"))
            (goto-char (plist-get (cp--org-solution-bounds) :code-beg))
            (insert "// modified\n")
            (cp/org-reset-solution)
            (should-not (string-match-p "// modified" (cdr (cp--org-extract-solution))))
            (dotimes (_ 3) (cp/org-add-case))
            (should (= (length (cp--org-extract-test-cases)) 5))
            (should-not (string-match-p "\n\n\n" (buffer-string)))
            (cp/org-remove-case)
            (should (= (length (cp--org-extract-test-cases)) 4))
            (should-not (string-match-p "\n\n\n" (buffer-string)))
            (cp/org-reset)
            (should (= (length (cp--org-extract-test-cases)) 1))
            (should (string= (car (cp--org-extract-solution)) "cpp"))
            (should-not (string-match-p "#\\+NAME: input-2" (buffer-string)))
            (should-not (string-match-p "Status:" (buffer-string)))
            (erase-buffer)
            (insert "#+TITLE: Legacy\n* Entrada\n#+NAME: input\n#+begin_example\n1\n#+end_example\n"
                    "* Saída Esperada\n#+NAME: expected\n#+begin_example\n1\n#+end_example\n"
                    "* Solução\n#+begin_src python\nprint(1)\n#+end_src\n")
            (should (string= (plist-get (car (cp--org-extract-test-cases)) :id) "1"))
            (cp/org-ui-mode -1)
            (should-not cp/org-ui-mode)
            (should-not header-line-format)
            (should-not (cl-some (lambda (ov) (overlay-get ov 'cp-org-ui))
                                 (overlays-in (point-min) (point-max)))))))
    (when-let* ((cb (get-buffer "*cp-org*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb)))))

(ert-deftest test-cp-org/preserve-existing-and-negative ()
  "Verify overwrite decline preservation and missing block error handling."
  (unwind-protect
      (progn
        (with-current-buffer (get-buffer-create "*cp-org*")
          (erase-buffer)
          (insert "EXISTING_SOLUTION"))
        (cl-letf (((symbol-function 'called-interactively-p) (lambda (&rest _) t))
                  ((symbol-function 'y-or-n-p) (lambda (&rest _) nil))
                  ((symbol-function 'switch-to-buffer) #'ignore)
                  (global-display-line-numbers-mode nil))
          (cp/org "python"))
        (with-current-buffer "*cp-org*"
          (should (string= (buffer-string) "EXISTING_SOLUTION"))))
    (when-let* ((cb (get-buffer "*cp-org*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb))))
  (with-temp-buffer
    (insert "#+TITLE: Empty\n* Entrada\n")
    (should-error (cp/org-run))
    (should-error (cp/org-copy))))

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

(defun test-cp/run ()
  "Legacy entry point delegating to ERT suite for `cp-org'."
  (ert-run-tests-batch "^test-cp-org/"))

(when (and noninteractive (not (bound-and-true-p test-runner/active)))
  (ert-run-tests-batch-and-exit "^test-cp-org/"))
