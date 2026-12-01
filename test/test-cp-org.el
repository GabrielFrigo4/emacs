;;; test-cp-org.el --- LeetCode Org notebook and multi-language runner tests -*- lexical-binding: t; -*-

(require 'cl-lib)

(defvar cp/org-languages-alist)

(declare-function cp--normalize-org-lang "etc/tools/cp")
(declare-function cp--normalize-output "etc/tools/cp")
(declare-function cp--org-extract-named-block "etc/tools/cp")
(declare-function cp--org-extract-solution "etc/tools/cp")
(declare-function cp/org "etc/tools/cp")
(declare-function cp/org-run "etc/tools/cp")
(declare-function cp/resolve-templates-dirs "etc/tools/cp")

(defun test-cp/assert (cond-form &optional message)
  "Signal an error when COND-FORM evaluates to nil with optional MESSAGE."
  (unless cond-form
    (error "CP assertion failed%s" (if message (format ": %s" message) ""))))

(defun test-cp/run ()
  "Run comprehensive Org LeetCode and multi-language runner tests."
  (dolist (pair '(("py" . "python") ("python3" . "python") ("c++" . "cpp")
                  ("cc" . "cpp") ("cxx" . "cpp") ("c" . "c") ("java" . "java")
                  ("rs" . "rust") ("go" . "go") ("golang" . "go")
                  ("hs" . "haskell") ("js" . "javascript") ("ts" . "typescript")
                  ("lua" . "lua")))
    (test-cp/assert (string= (cp--normalize-org-lang (car pair)) (cdr pair))
                    (format "Alias %s must normalize to %s" (car pair) (cdr pair))))
  (test-cp/assert (null (cp--normalize-org-lang "brainfuck")))
  (test-cp/assert (eq (indirect-function 'leetcode) (indirect-function 'cp/org)))
  (test-cp/assert (string= (cp--normalize-output "1 2  \r\n3\t\r\n\n") "1 2\n3"))
  (with-temp-buffer
    (insert "#+TITLE: Sample\n* Entrada\n#+NAME: input\n#+begin_example\n10 20\n#+end_example\n"
            "* Saída Esperada\n#+NAME: expected\n#+begin_example\n30\n#+end_example\n"
            "* Solução\n#+begin_src rust\nfn main() {}\n#+end_src\n")
    (test-cp/assert (string= (cp--org-extract-named-block "input") "10 20"))
    (test-cp/assert (string= (cp--org-extract-named-block "expected") "30"))
    (let ((sol (cp--org-extract-solution)))
      (test-cp/assert (string= (car sol) "rust"))
      (test-cp/assert (string-match-p "fn main" (cdr sol)))))
  (when (or (executable-find "python3") (executable-find "python"))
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
              (test-cp/assert (eq (plist-get ac :status) 'ac))
              (test-cp/assert (string= (plist-get ac :lang) "python"))
              (test-cp/assert (string-match-p "AC (Accepted)" (buffer-string))))
            (goto-char (point-min))
            (search-forward "print(a + b)")
            (replace-match "print(a - b)")
            (let ((wa (cp/org-run)))
              (test-cp/assert (eq (plist-get wa :status) 'wa))
              (test-cp/assert (string-match-p "Esperado:" (buffer-string))))
            (goto-char (point-min))
            (search-forward "print(a - b)")
            (replace-match "raise ValueError('bad')")
            (let ((re (cp/org-run)))
              (test-cp/assert (eq (plist-get re :status) 're)))))
      (when-let* ((cb (get-buffer "*cp-org*")))
        (let ((kill-buffer-query-functions nil))
          (kill-buffer cb)))))
  (when (or (executable-find "g++") (executable-find "clang++"))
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
              (test-cp/assert (eq (plist-get ac :status) 'ac)))
            (goto-char (point-min))
            (search-forward "std::cout<<(a+b)")
            (replace-match "broken_syntax(")
            (let ((ce (cp/org-run)))
              (test-cp/assert (eq (plist-get ce :status) 'ce)))))
      (when-let* ((cb (get-buffer "*cp-org*")))
        (let ((kill-buffer-query-functions nil))
          (kill-buffer cb)))))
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
          (test-cp/assert (string= (buffer-string) "EXISTING_SOLUTION")
                          "cp/org must preserve existing content when overwrite is declined")))
    (when-let* ((cb (get-buffer "*cp-org*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cb))))
  (let* ((tmp (make-temp-file "emacs-cp-dirs-" t))
         (ws-m (expand-file-name "Training/Marathon" tmp)))
    (unwind-protect
        (progn
          (make-directory ws-m t)
          (let ((process-environment (cl-list* (format "WORKSPACE_DIR=%s" tmp)
                                               "CP_TEMPLATES_DIR="
                                               process-environment)))
            (test-cp/assert (member (directory-file-name ws-m)
                                    (mapcar #'directory-file-name (cp/resolve-templates-dirs))))))
      (ignore-errors (delete-directory tmp t)))))

(test-cp/run)
(message "LeetCode/CP Org suite passed.")
