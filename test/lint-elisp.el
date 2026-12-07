;;; test-lint-elisp.el --- Static Elisp linter for authorial Emacs config -*- lexical-binding: t; -*-

(require 'cl-lib)

(defconst lint-elisp/root
  (file-name-as-directory
   (expand-file-name ".." (file-name-directory (or load-file-name buffer-file-name))))
  "Root directory of `.emacs.d' repository.")

(defun lint-elisp/collect-files ()
  "Return sorted list of authorial `.el' files in the repository."
  (let ((files nil))
    (dolist (top '("early-init.el" "init.el"))
      (let ((p (expand-file-name top lint-elisp/root)))
        (when (file-exists-p p) (push p files))))
    (dolist (dir '("lib" "etc" "usr/local" "test"))
      (let ((d (expand-file-name dir lint-elisp/root)))
        (when (file-directory-p d)
          (dolist (f (directory-files-recursively d "\\.el\\'"))
            (push f files)))))
    (sort files #'string<)))

(defun lint-elisp/check-file (file)
  "Validate FILE for parens, lexical-binding header, and regression patterns.
Return a list of error strings, or nil when clean."
  (let ((rel (file-relative-name file lint-elisp/root))
        (errs nil))
    (with-temp-buffer
      (insert-file-contents file)
      (emacs-lisp-mode)
      (condition-case err
          (check-parens)
        (error (push (format "%s: unbalanced parens: %s" rel (error-message-string err)) errs)))
      (goto-char (point-min))
      (let ((head (buffer-substring-no-properties (point-min) (min (point-max) 256))))
        (unless (string-match-p "-\\*-.*lexical-binding:[ \t]*t.*-\\*-" head)
          (push (format "%s: missing lexical-binding: t header cookie" rel) errs)))
      (unless (string-prefix-p "test/" rel)
        (goto-char (point-min))
        (when (re-search-forward "\\_<interprogram-paste-before-kill\\_>" nil t)
          (push (format "%s: use `interprogram-paste-function' instead of `interprogram-paste-before-kill'" rel) errs))
        (goto-char (point-min))
        (when (re-search-forward "(\\(?:symbol\\)?'error\\s-+\"" nil t)
          (push (format "%s: quoted 'error passed as call form" rel) errs)))
      (when (string-match-p "\\`usr/local/\\(?:aweshell/aweshell-theme\\|aweww/aweww\\)\\.el\\'" rel)
        (goto-char (point-min))
        (when (re-search-forward "shell-command-to-string" nil t)
          (push (format "%s: avoid `shell-command-to-string' in theme/browser hotpaths; use `call-process'" rel) errs))))
    (nreverse errs)))

(defun lint-elisp/run ()
  "Run static Elisp checks across all tracked source directories."
  (let ((files (lint-elisp/collect-files))
        (all-errs nil))
    (dolist (f files)
      (setq all-errs (nconc all-errs (lint-elisp/check-file f))))
    (if all-errs
        (progn
          (dolist (e all-errs) (message "LINT ERROR: %s" e))
          (error "Elisp lint failed with %d error(s)" (length all-errs)))
      (message "Elisp lint passed (%d files checked)." (length files)))))

(when noninteractive
  (lint-elisp/run))

(provide 'lint-elisp)
