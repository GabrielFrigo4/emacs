;;; run-all.el --- Offline ERT test suite runner for GNU Emacs -*- lexical-binding: t; -*-

(require 'ert)

(defvar test-runner/active t
  "Non-nil while `run-all.el' orchestrates ERT execution across suites.")

(let* ((test-dir (file-name-directory (or load-file-name buffer-file-name)))
       (repo-root (file-name-as-directory (expand-file-name ".." test-dir))))
  (setenv "EMACS_OFFLINE_TEST" (or (getenv "EMACS_OFFLINE_TEST") "1"))
  (unless (featurep 'init)
    (load (expand-file-name "early-init.el" repo-root) nil t)
    (load (expand-file-name "init.el" repo-root) nil t))
  (when (and (boundp 'emacs/init-has-errors) emacs/init-has-errors)
    (error "Emacs init completed with `emacs/init-has-errors' = t"))
  (let ((noninteractive nil))
    (load (expand-file-name "lint-elisp.el" test-dir) nil t))
  (ert-deftest test-lint-elisp/static-checks ()
    "Verify repository Elisp static lint across all tracked files."
    (should (string-match-p "passed" (or (lint-elisp/run) ""))))
  (dolist (file (sort (directory-files test-dir t "\\`test-.*\\.el\\'") #'string<))
    (load file nil t))
  (ert-run-tests-batch-and-exit))
