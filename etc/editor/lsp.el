;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Lsp Feature
;; ----------------------------------------------------------------

(use-package yasnippet
  :ensure (:type git :host github :repo "emacsmirror/yasnippet" :branch "master")
  :custom
  (yas-verbosity 0)
  (yas-snippet-dirs (list (expand-file-name "snippets" usr-dir)))
  :config
  (let ((snip-dir (expand-file-name "snippets" usr-dir)))
    (unless (file-directory-p snip-dir)
      (make-directory snip-dir t)))
  (when lsp/enable
    (yas-global-mode 1)))

(defun lsp/go-install-save-hooks ()
  "Install buffer-local `before-save-hook' actions for Go via LSP.
Configures formatting and import organization before saving."
  (setq-local apheleia-inhibit t)
  (add-hook 'before-save-hook #'lsp-organize-imports nil t)
  (add-hook 'before-save-hook #'lsp-format-buffer nil t))

(use-package lsp-mode
  :ensure (:type git :host github :repo "emacsmirror/lsp-mode" :branch "master")
  :hook ((lsp-mode . lsp-enable-which-key-integration))
  :commands (lsp lsp-deferred)
  :custom
  (lsp-keymap-prefix "C-c l")
  (lsp-use-plists t)
  (lsp-log-io nil)
  (lsp-idle-delay 0.35)
  (lsp-enable-file-watchers nil)
  (lsp-enable-folding nil)
  (lsp-enable-on-type-formatting nil)
  (lsp-headerline-breadcrumb-enable nil)
  (lsp-lens-enable nil)
  (lsp-modeline-code-actions-enable nil)
  (lsp-eldoc-render-all nil)
  (lsp-diagnostics-provider :flymake)
  (lsp-clients-clangd-args '("-j=4" "--background-index" "--clang-tidy" "--pch-storage=memory"))
  :init
  (when lsp/enable
    (dolist (mode '(c-mode c++-mode c-or-c++-mode go-mode))
      (add-hook (intern (concat (symbol-name mode) "-hook")) #'lsp-deferred)
      (let ((ts-mode (treesit/get-mode mode)))
        (unless (eq ts-mode mode)
          (add-hook (intern (concat (symbol-name ts-mode) "-hook")) #'lsp-deferred))))

    (add-hook 'go-mode-hook #'lsp/go-install-save-hooks)
    (add-hook (intern (concat (symbol-name (treesit/get-mode 'go-mode)) "-hook")) #'lsp/go-install-save-hooks)

    (dolist (spec '((rust-mode   . ("rust-analyzer"))
                    (lua-mode    . ("lua-language-server"))
                    (zig-mode    . ("zls"))
                    (python-mode . ("pyright-langserver" "basedpyright-langserver" "pylsp"))))
      (let ((mode (car spec))
            (bins (cdr spec)))
        (when (seq-some #'executable-find bins)
          (add-hook (intern (concat (symbol-name mode) "-hook")) #'lsp-deferred)
          (let ((ts-mode (treesit/get-mode mode)))
            (unless (eq ts-mode mode)
              (add-hook (intern (concat (symbol-name ts-mode) "-hook")) #'lsp-deferred)))))))
  :config
  (add-to-list 'lsp-disabled-clients 'semgrep-ls)
  (with-eval-after-load 'flymake
    (remove-hook 'flymake-diagnostic-functions 'flymake-proc-legacy-flymake)))

(use-package dape
  :ensure (:type git :host github :repo "emacsmirror/dape" :branch "master")
  :defer t
  :commands (dape dape-breakpoint-toggle))

(use-package realgud
  :ensure (:type git :host github :repo "emacsmirror/realgud" :branch "master")
  :defer t
  :commands (realgud:gdb realgud:pdb realgud:trepan realgud:node-inspect))

(use-package realgud-lldb
  :ensure (:type git :host github :repo "realgud/realgud-lldb" :branch "main")
  :after realgud
  :defer t
  :commands (realgud--lldb))

(use-package lsp-ui
  :ensure (:type git :host github :repo "emacsmirror/lsp-ui" :branch "master")
  :custom
  (lsp-ui-doc-delay 0.5)
  (lsp-ui-sideline-delay 0.4)
  :commands lsp-ui-mode)

(use-package lsp-treemacs
  :ensure (:type git :host github :repo "emacsmirror/lsp-treemacs" :branch "master")
  :after lsp-mode
  :commands lsp-treemacs-sync-mode)

(provide 'feature-lsp)
