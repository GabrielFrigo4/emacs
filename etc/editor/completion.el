;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Completion Feature
;; ----------------------------------------------------------------

(use-package vertico
  :ensure (:type git :host github :repo "emacsmirror/vertico" :branch "master")
  :custom
  (vertico-cycle t)
  (read-buffer-completion-ignore-case t)
  (read-file-name-completion-ignore-case t)
  :config
  (vertico-mode)
  (require 'vertico-multiform nil t)
  (when (fboundp 'vertico-multiform-mode)
    (setq vertico-multiform-commands
          '((evil-ex (vertico-preselect . prompt))))
    (vertico-multiform-mode 1)))

(use-package orderless
  :ensure (:type git :host github :repo "emacsmirror/orderless" :branch "master")
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides '((file (styles basic partial-completion)))))

(use-package marginalia
  :ensure (:type git :host github :repo "emacsmirror/marginalia" :branch "master")
  :after compat
  :config
  (when (fboundp 'tools/ensure-compat-31)
    (tools/ensure-compat-31))
  (marginalia-mode 1))

(defun completion/nerd-icons-completion-guard-a (orig-fn &rest args)
  "Skip completion icons from ORIG-FN with ARGS on raw TTY frames."
  (if (and (fboundp 'display-raw-tty-p)
           (display-raw-tty-p (selected-frame)))
      ""
    (apply orig-fn args)))

(use-package nerd-icons-completion
  :ensure (:type git :host github :repo "emacsmirror/nerd-icons-completion" :branch "main")
  :after marginalia
  :config
  (when (fboundp 'nerd-icons-completion-get-icon)
    (advice-add 'nerd-icons-completion-get-icon :around
                #'completion/nerd-icons-completion-guard-a))
  (nerd-icons-completion-mode 1)
  (add-hook 'marginalia-mode-hook #'nerd-icons-completion-marginalia-setup))

(use-package company
  :ensure (:type git :host github :repo "emacsmirror/company" :branch "master")
  :hook (elpaca-after-init . global-company-mode)
  :config
  (global-company-mode 1)
  (setq-default company-minimum-prefix-length 2)
  (setq-default company-dabbrev-downcase 0)
  (setq-default company-idle-delay 0.2)
  (setq-default company-async-timeout 5
                company-async-wait 0.03
                company-tooltip-limit 12
                company-dabbrev-time-limit 0.05)
  (setq-default company-selection-default nil)
  (setq-default company-require-match nil)
  (setq completion-auto-help nil)
  (setq-default text-mode-ispell-word-completion nil
                ispell-look-p nil)
  (setq completion-at-point-functions
        (delq 'ispell-completion-at-point completion-at-point-functions))
  (add-hook 'text-mode-hook
            (lambda ()
              (setq-local text-mode-ispell-word-completion nil)
              (setq-local completion-at-point-functions
                          (delq 'ispell-completion-at-point completion-at-point-functions))))
  (with-eval-after-load 'ispell
    (when (executable-find "hunspell")
      (setenv "DICPATH" "/usr/share/hunspell:/usr/share/myspell:/usr/local/share/hunspell")
      (setq ispell-program-name "hunspell")
      (when (and (or (file-exists-p "/usr/share/hunspell/en_US.aff")
                     (file-exists-p "/usr/share/myspell/en_US.aff"))
                 (or (file-exists-p "/usr/share/hunspell/pt_BR.aff")
                     (file-exists-p "/usr/share/myspell/pt_BR.aff")))
        (setq ispell-dictionary "en_US,pt_BR"
              ispell-default-dictionary "en_US,pt_BR")
        (ispell-set-spellchecker-params)
        (ispell-hunspell-add-multi-dic "en_US,pt_BR"))))
  (with-eval-after-load 'company
    (define-key company-active-map (kbd "RET") nil)
    (define-key company-active-map (kbd "<return>") nil)
    (define-key company-active-map (kbd "<right>") #'company-complete-selection)
    (define-key company-active-map [right] #'company-complete-selection)
    (define-key company-active-map (kbd "C-f") #'company-complete-selection)
    (define-key company-active-map (kbd "TAB") #'company-complete-common-or-cycle)
    (define-key company-active-map (kbd "<tab>") #'company-complete-common-or-cycle)
    (define-key company-active-map (kbd "C-i") #'company-complete-common-or-cycle)
    (define-key company-active-map (kbd "<up>") #'company-select-previous)
    (define-key company-active-map [up] #'company-select-previous)
    (define-key company-active-map (kbd "<down>") #'company-select-next)
    (define-key company-active-map [down] #'company-select-next)
    (define-key company-active-map (kbd "C-p") #'company-select-previous)
    (define-key company-active-map (kbd "C-n") #'company-select-next)
    (define-key company-active-map (kbd "C-y") #'company-complete-selection)))

(with-eval-after-load 'evil
  (define-key evil-ex-completion-map (kbd "RET") #'exit-minibuffer)
  (define-key evil-ex-completion-map (kbd "<return>") #'exit-minibuffer))

(use-package consult
  :ensure (:type git :host github :repo "emacsmirror/consult" :branch "master")
  :defer t
  :bind
  (("C-c f" . consult-fd)
   ("C-c h" . (lambda () (interactive) (consult-fd default-directory)))
   ("C-x b" . consult-buffer)
   ("M-s l" . consult-line)
   ("C-c r" . consult-ripgrep)
   ("M-s i" . consult-imenu)
   ("M-y" . consult-yank-pop))
  :config
  (dolist (rx '("\\`\\*tramp/.*\\*\\'"
                "\\` ?\\*Async-native-compile-log\\*\\'"
                "\\`\\*elpaca-log\\*\\'"
                "\\`\\*elpaca-info\\*\\'"))
    (add-to-list 'consult-buffer-filter rx)))

(provide 'feature-completion)
