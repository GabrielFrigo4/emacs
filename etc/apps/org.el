;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Org Mode Feature
;; ----------------------------------------------------------------

(defun org-align-all-tags ()
  "Align all tags in the buffer according to `org-tags-column'."
  (interactive)
  (if (derived-mode-p 'org-mode)
      (org-align-tags t)
    (message "Not in an Org buffer.")))

(defalias 'org-align-tags-all #'org-align-all-tags)

(use-package org
  :ensure nil
  :bind (("C-c L" . org-store-link)
         ("C-c a" . org-agenda)
         ("C-c c" . org-capture)
         :map org-mode-map
         ("C-c t a" . org-align-all-tags))
  :custom
  (org-support-shift-select t)
  (org-src-fontify-natively t)
  (org-src-preserve-indentation t)
  (org-hide-emphasis-markers t)
  (org-confirm-babel-evaluate nil)
  (org-auto-align-tags t)
  :config
  ;; --------------------------------
  ;; CAPTURE & PRODUCTIVITY
  ;; --------------------------------
  (setq org-directory (expand-file-name "~/org"))
  (setq org-default-notes-file (expand-file-name "notes.org" org-directory))
  (setq org-capture-templates
        '(("t" "Todo [Inbox]" entry
           (file+headline org-default-notes-file "Tasks")
           "* TODO %?\n  %i\n  %a" :prepend t)
          ("n" "Nota Rápida" entry
           (file+headline org-default-notes-file "Notes")
           "* %? :NOTE:\n  %U\n  %i" :prepend t)
          ("j" "Diário Técnico" entry
           (file+datetree (expand-file-name "journal.org" org-directory))
           "* %?\nEntrada criada em %U\n  %i")))

  ;; --------------------------------
  ;; TAG ALIGNMENT & ERGONOMICS
  ;; --------------------------------
  (add-hook 'org-mode-hook
            (lambda ()
              (add-hook 'before-save-hook #'org-align-all-tags nil t)))
  (add-hook 'org-mode-hook #'visual-line-mode)

  ;; --------------------------------
  ;; CHECKBOXES & HIGHLIGHTING
  ;; --------------------------------
  (set-face-attribute 'org-checkbox nil :weight 'bold)
  (font-lock-add-keywords 'org-mode '(("^ *[-+*] +\\[X\\] \\(.*\\)" (1 'shadow prepend))))

  ;;; --------------------------------
  ;;; SOURCE FACES
  ;;; --------------------------------
  (defun org/apply-source-faces (&optional frame)
    "Apply graphical Org source block faces to FRAME."
    (let ((target (or frame (selected-frame))))
      (when (and (frame-live-p target) (display-graphic-p target))
        (set-face-attribute 'org-block-begin-line target :underline "#646260" :foreground "#10CFFC" :background "#41403F" :extend t)
        (set-face-attribute 'org-block target :background "#3A3938" :extend t)
        (set-face-attribute 'org-block-end-line target :underline "#646260" :foreground "#10CFFC" :background "#41403F" :extend t))))

  (dolist (frame (frame-list))
    (org/apply-source-faces frame))
  (add-hook 'after-make-frame-functions #'org/apply-source-faces)

  ;; --------------------------------
  ;; LANGUAGES
  ;; --------------------------------
  (setq org-babel-C-compiler "clang")
  (setq org-babel-C++-compiler "clang++")
  (when-unix (setq-default org-babel-sh-command "zsh"))
  (when-windows
   (setq-default org-babel-sh-command
                 (or (executable-find "bash")
                     (executable-find "sh")
                     "cmdproxy.exe")))

  (setq-default org-src-lang-modes
                (append '(("c" . c-ts) ("C" . c-ts) ("cc" . c-ts) ("CC" . c++-ts)
                          ("c++" . c++-ts) ("C++" . c++-ts) ("cpp" . c++-ts)
                          ("CPP" . c++-ts) ("c-or-c++" . c-or-c++-ts) ("rust" . rust-ts)
                          ("zig" . zig-ts) ("go" . go-ts) ("haskell" . haskell-ts)
                          ("csharp" . csharp-ts) ("c#" . csharp-ts) ("C#" . csharp-ts)
                          ("java" . java-ts) ("elixir" . elixir-ts) ("php" . php-ts)
                          ("lua" . lua-ts) ("python" . python-ts) ("ruby" . ruby-ts)
                          ("common-lisp" . common-lisp-ts) ("lisp" . common-lisp-ts)
                          ("js" . js-ts) ("javascript" . js-ts) ("typescript" . typescript-ts)
                          ("tsx" . tsx-ts) ("html" . html-ts) ("css" . css-ts)
                          ("emacs-lisp" . emacs-lisp-ts) ("elisp" . emacs-lisp-ts)
                          ("bash" . bash-ts) ("cmake" . cmake-ts) ("dockerfile" . dockerfile-ts)
                          ("markdown" . markdown-ts) ("json" . json-ts) ("toml" . toml-ts)
                          ("yaml" . yaml-ts))
                        org-src-lang-modes))

  (org-babel-do-load-languages
   'org-babel-load-languages
   '((C . t) (haskell . t) (java . t) (lua . t) (python . t) (ruby . t)
     (lisp . t) (js . t) (css . t) (emacs-lisp . t) (shell . t) (eshell . t)
     (makefile . t) (org . t) (latex . t))))

(defun org/setup-modern (&optional frame)
  "Toggle `org-modern-mode' locally on Org buffers based on FRAME display."
  (let* ((target (or frame (selected-frame)))
         (raw-tty (and (frame-live-p target)
                       (fboundp 'display-raw-tty-p)
                       (display-raw-tty-p target))))
    (if (derived-mode-p 'org-mode)
        (when (require 'org-modern nil t)
          (org-modern-mode (if raw-tty -1 1)))
      (when (fboundp 'org-modern-mode)
        (dolist (win (window-list target 'no-minibuf))
          (with-current-buffer (window-buffer win)
            (when (derived-mode-p 'org-mode)
              (org-modern-mode (if raw-tty -1 1)))))))))

(use-package org-modern
  :ensure (:type git :host github :repo "emacsmirror/org-modern" :branch "master")
  :defer t
  :init
  (setq-default org-modern-fold-stars
                '(("▶" . "▼") ("▷" . "▽") ("►" . "◆") ("▻" . "◇") ("▸" . "▾") ("▹" . "▿")))
  (add-hook 'org-mode-hook #'org/setup-modern)
  (add-hook 'after-make-frame-functions #'org/setup-modern))


(use-package ob-mermaid
  :ensure (:type git :host github :repo "emacsmirror/ob-mermaid" :branch "master")
  :after org
  :config
  (setq ob-mermaid-cli-path "mmdc")
  (add-to-list 'org-babel-load-languages '(mermaid . t))
  (org-babel-do-load-languages 'org-babel-load-languages org-babel-load-languages))

(when (bound-and-true-p org-suite/enable)
  (let ((notes-dir (expand-file-name "~/org/notes")))
    (unless (file-directory-p notes-dir)
      (make-directory notes-dir t)))

  (with-eval-after-load 'org
    (setq org-agenda-files (list (expand-file-name "~/org")
                                 (expand-file-name "~/org/notes"))
          org-todo-keywords '((sequence "TODO(t)" "NEXT(n)" "PROG(p)" "WAIT(w@/!)" "|" "DONE(d!)" "CANCELLED(c@)"))
          org-log-done 'time
          org-refile-targets '((org-agenda-files :maxlevel . 3))
          org-agenda-custom-commands
          '(("d" "Painel do Dia"
             ((agenda "" ((org-agenda-span 7)))
              (todo "NEXT|PROG")
              (tags-todo "+INBOX"))))
          org-capture-templates
          '(("t" "Todo [Inbox]" entry
             (file+headline (expand-file-name "inbox.org" org-directory) "Tasks")
             "* TODO %?\n  %i\n  %a" :prepend t)
            ("n" "Nota Rápida" entry
             (file+headline org-default-notes-file "Notes")
             "* %? :NOTE:\n  %U\n  %i" :prepend t)
            ("j" "Diário Técnico" entry
             (file+datetree (expand-file-name "journal.org" org-directory))
             "* %?\nEntrada criada em %U\n  %i")
            ("c" "Snippet / Código" entry
             (file+headline org-default-notes-file "Code")
             "* %? :CODE:\n  %U\n  %a\n  #+begin_src\n  %i\n  #+end_src" :prepend t)
            ("p" "Nota de Estudo / PDF" entry
             (file+headline (expand-file-name "studies.org" org-directory) "Studies")
             "* %? :STUDY:\n  %U\n  %a\n  %i" :prepend t))))

  (use-package denote
    :ensure (:type git :host github :repo "emacsmirror/denote" :branch "master")
    :defer t
    :bind (("C-c d n" . denote)
           ("C-c d f" . denote-open-or-create)
           ("C-c d l" . denote-link))
    :custom
    (denote-directory (expand-file-name "~/org/notes")))

  (use-package org-appear
    :ensure (:type git :host github :repo "emacsmirror/org-appear" :branch "master")
    :hook (org-mode . org-appear-mode))

  (use-package org-download
    :ensure (:type git :host github :repo "emacsmirror/org-download" :branch "master")
    :defer t
    :bind ("C-c o y" . org-download-clipboard)
    :custom
    (org-download-image-dir (expand-file-name "~/org/img")))

  (use-package org-noter
    :ensure (:type git :host github :repo "emacsmirror/org-noter"
                   :branch "master"
                   :files ("*.el" "modules" (:exclude "*-test-utils.el" "*-devel.el")))
    :defer t
    :bind ("C-c o n" . org-noter)
    :custom
    (org-noter-notes-search-path (list (expand-file-name "~/org/notes"))))

  (use-package engrave-faces
    :ensure (:type git :host github :repo "emacsmirror/engrave-faces" :branch "master")
    :defer t)

  (with-eval-after-load 'ox-latex
    (setq org-latex-compiler "xelatex"
          org-latex-pdf-process '("latexmk -xelatex -quiet -shell-escape -f %f")
          org-latex-src-block-backend 'engraved))

  (use-package ox-pandoc
    :ensure (:type git :host github :repo "emacsmirror/ox-pandoc" :branch "master")
    :after org)

  (with-eval-after-load 'gptel
    (setq-default gptel-default-mode 'org-mode
                  gptel-org-branching-context t)))

;;; ================================
;;; LIGHTWEIGHT NOTES SUBSYSTEM
;;; ================================

(defun notes/resolve-dir ()
  "Resolve the active notes root directory without creating missing folders."
  (let* ((home (expand-file-name "~/"))
         (candidates
          (delq nil
                (list (getenv "EMACS_NOTES_DIR")
                      (expand-file-name "org" home)
                      (expand-file-name "Notes" home)
                      (expand-file-name "Notas" home)
                      (expand-file-name "OneDrive/Documentos" home)
                      (expand-file-name "OneDrive/Documents" home)
                      (expand-file-name "Documentos" home)
                      (expand-file-name "Documents" home)
                      home))))
    (or (seq-find #'file-directory-p candidates) home)))

(defun notes/open ()
  "Open a file inside the resolved notes root directory."
  (interactive)
  (let ((default-directory (file-name-as-directory (notes/resolve-dir))))
    (cond
     ((fboundp 'consult-fd) (consult-fd default-directory))
     ((fboundp 'project-find-file) (call-interactively #'find-file))
     (t (call-interactively #'find-file)))))

(defun notes/search ()
  "Search text inside the resolved notes root directory."
  (interactive)
  (let ((default-directory (file-name-as-directory (notes/resolve-dir))))
    (if (fboundp 'consult-ripgrep)
        (consult-ripgrep default-directory)
      (call-interactively #'rgrep))))

(defun notes/quick ()
  "Open an ephemeral scratch notes buffer with zero forced filesystem state."
  (interactive)
  (let ((buf (get-buffer-create "*notes-quick*")))
    (with-current-buffer buf
      (when (eq major-mode 'fundamental-mode)
        (cond
         ((and (bound-and-true-p org-suite/enable) (fboundp 'org-mode))
          (org-mode))
         ((fboundp 'markdown-mode)
          (markdown-mode))
         (t
          (text-mode)))))
    (switch-to-buffer buf)))

(when (bound-and-true-p notes/enable)
  (global-set-key (kbd "C-c o N") #'notes/open)
  (global-set-key (kbd "C-c o S") #'notes/search)
  (global-set-key (kbd "C-c o Q") #'notes/quick))

(provide 'feature-org)
