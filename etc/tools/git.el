;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Git Feature
;; ----------------------------------------------------------------

(setq vc-handled-backends '(Git))

(use-package magit
  :ensure (:type git :host github :repo "emacsmirror/magit" :branch "master")
  :defer t
  :bind (("C-x g" . magit-status)
         ("C-c g" . magit-status))
  :config
  (setq-default magit-git-executable "git"
                magit-debug-git-executable "git"
                magit-refresh-status-buffer nil
                magit-diff-refine-hunk nil))

(provide 'feature-git)
