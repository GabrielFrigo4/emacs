;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Libraries Feature
;; ----------------------------------------------------------------

(defun tools/ensure-compat-31 ()
  "Ensure `compat--seconds-to-string' is available on Emacs 30 and 31+."
  (require 'time-date nil t)
  (if (< emacs-major-version 31)
      (progn
        (require 'compat-31 nil t)
        (when (and (not (fboundp 'compat--seconds-to-string))
                   (fboundp 'seconds-to-string))
          (when-let* ((c31 (locate-library "compat-31.el")))
            (ignore-errors (load c31 nil t)))
          (unless (fboundp 'compat--seconds-to-string)
            (defun compat--seconds-to-string (delay &optional _readable _abbrev _precision)
              "Fallback wrapper around `seconds-to-string' for DELAY."
              (seconds-to-string delay)))))
    (when (and (not (fboundp 'compat--seconds-to-string))
               (fboundp 'seconds-to-string))
      (defalias 'compat--seconds-to-string #'seconds-to-string))))

(use-package compat
  :ensure (:type git :host github :repo "emacsmirror/compat" :branch "master")
  :demand t
  :config
  (tools/ensure-compat-31))
(use-package transient
  :ensure (:type git :host github :repo "emacsmirror/transient" :branch "master"))
(use-package eldoc-box
  :ensure (:type git :host github :repo "emacsmirror/eldoc-box" :branch "master"))
(use-package elenv
  :ensure (:type git :host github :repo "jcs-elpa/elenv" :branch "master"))
(use-package msgu
  :ensure (:type git :host github :repo "jcs-elpa/msgu" :branch "master"))
(use-package dash
  :ensure (:type git :host github :repo "emacsmirror/dash" :branch "master")
  :config (global-dash-fontify-mode))
(use-package mixed-pitch
  :ensure (:type git :host github :repo "emacsmirror/mixed-pitch" :branch "master"))
(use-package goto-chg
  :ensure (:type git :host github :repo "emacsmirror/goto-chg" :branch "master")
  :bind ("C-." . goto-last-change))

(provide 'feature-tools)
