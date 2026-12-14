;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: GNU Emacs Core Initialization
;; ----------------------------------------------------------------

;; ================================
;; GARBAGE COLLECTION
;; ================================
(defvar gc-cons-threshold-default (* 64 1024 1024)
  "Default runtime garbage collection threshold in bytes.")
(setq gc-cons-threshold most-positive-fixnum)
(setq read-process-output-max (* 4 1024 1024)
      process-adaptive-read-buffering nil)

;; ================================
;; DIRECTORY PATH
;; ================================
(let ((file (or load-file-name (buffer-file-name))))
  (when file
    (setq user-emacs-directory (file-name-as-directory (file-truename (file-name-directory file))))))

(setq home-dir  (expand-file-name "~/")
      emacs-dir (expand-file-name user-emacs-directory)
      etc-dir   (expand-file-name "etc/" emacs-dir)
      opt-dir   (expand-file-name "opt/" emacs-dir)
      lib-dir   (expand-file-name "lib/" emacs-dir)
      usr-dir   (expand-file-name "usr/" emacs-dir))

(unless (boundp 'emacs/workbench-p)
  (defvar emacs/workbench-p
    (or noninteractive
        (and (getenv "EMACS_TEST_DIR") t)
        (string-match-p "/\\(Workspace\\|Documents\\|Documentos\\)/Environment/Editor/Emacs" emacs-dir))
    "Non-nil when running in test, batch, or development workbench mode."))

(unless (boundp 'emacs/temp-storage-dir)
  (defvar emacs/temp-storage-dir
    (when emacs/workbench-p
      (let* ((base (or (getenv "EMACS_TEST_DIR")
                       (if noninteractive
                           (make-temp-file (format "emacs-batch-%d-" (emacs-pid)) t)
                         (expand-file-name (format "emacs-workbench-%s" (user-uid))
                                           temporary-file-directory))))
             (dir (file-name-as-directory base)))
        (unless (file-directory-p dir)
          (make-directory dir t))
        (when (and noninteractive (not (getenv "EMACS_TEST_DIR")))
          (add-hook 'kill-emacs-hook
                    (lambda () (ignore-errors (delete-directory base t)))))
        dir))
    "Temporary storage directory used in workbench and batch modes."))

(let ((storage (or emacs/temp-storage-dir emacs-dir)))
  (setq var-dir (expand-file-name "var/" storage)
        tmp-dir (expand-file-name "tmp/" storage)
        temporary-file-directory tmp-dir))

(defvar emacs/init-has-errors nil
  "Non-nil if any module failed to load.")

(add-to-list 'load-path lib-dir)
(condition-case err
    (require 'core)
  (error
   (setq emacs/init-has-errors t)
   (message "[ERRO] Falha ao carregar core: %s" (error-message-string err))))

(setq eshell-directory-name (expand-file-name "eshell/" var-dir))
(setq eshell-aliases-file (expand-file-name "eshell/alias" usr-dir))

(setq package-user-dir (expand-file-name "lib/elpa" var-dir)
      package-gnupghome-dir (expand-file-name "lib/elpa/gnupg" var-dir)
      url-configuration-directory (expand-file-name "cache/url/" var-dir))
(setq download-directory (expand-file-name "Downloads" home-dir))

(setq vault-dir (or (getenv "VAULT_DIR")
                    (let ((v-xdg-data (expand-file-name ".local/share/vault" home-dir))
                          (v-xdg-cfg  (expand-file-name ".config/vault" home-dir))
                          (v-local    (expand-file-name ".vault" home-dir)))
                      (cond ((file-directory-p v-xdg-data) v-xdg-data)
                            ((file-directory-p v-xdg-cfg)  v-xdg-cfg)
                            ((file-directory-p v-local)    v-local)
                            (t v-xdg-data)))))

(setq auth-sources
      (delete-dups
       (delq nil
             (list (expand-file-name ".authinfo" home-dir)
                   (expand-file-name ".authinfo.gpg" home-dir)
                   (expand-file-name "tokens/authinfo" vault-dir)
                   (expand-file-name "tokens/authinfo.gpg" vault-dir)
                   (expand-file-name "tokens/.authinfo" vault-dir)
                   (expand-file-name ".netrc" home-dir)))))

(setq backup-dir (expand-file-name "cache/backup/" var-dir)
      cache-dir  (expand-file-name "cache/" var-dir)
      lock-dir   (expand-file-name "run/lock/" var-dir))

(dolist (dir (list var-dir cache-dir backup-dir lock-dir tmp-dir usr-dir
                   (file-name-directory eshell-aliases-file)))
  (unless (file-exists-p dir) (make-directory dir t)))

(when (file-directory-p tmp-dir)
  (dolist (file (directory-files tmp-dir t "^[^.]"))
    (ignore-errors
      (if (file-directory-p file) (delete-directory file t) (delete-file file)))))

(setq treesit-extra-load-path (list (expand-file-name "lib/tree-sitter/" var-dir)))

;; ================================
;; CACHE FILES
;; ================================
(setq ido-save-directory-list-file (expand-file-name "ido.last" cache-dir)
      tramp-persistency-file-name  (expand-file-name "tramp" cache-dir)
      recentf-save-file            (expand-file-name "recentf" cache-dir)
      savehist-file                (expand-file-name "savehist" cache-dir)
      save-place-file              (expand-file-name "places" cache-dir)
      nov-save-place-file          (expand-file-name "nov-places" cache-dir)
      project-list-file            (expand-file-name "projects" cache-dir)
      mc/list-file                 (expand-file-name "mc-lists.el" cache-dir))

;; ================================
;; FEATURE TOGGLES & AUTO-DETECTION
;; ================================
(defun getenv-bool (var default-val)
  "Return non-nil if VAR is truthy string, nil if falsy, else evaluate DEFAULT-VAL."
  (let ((val (getenv var)))
    (cond
     ((null val)
      (if (functionp default-val) (funcall default-val) default-val))
     ((member (downcase val) '("1" "true" "yes" "t")) t)
     ((member (downcase val) '("0" "false" "no" "nil")) nil)
     (t (if (functionp default-val) (funcall default-val) default-val)))))

(defun eaf-detect-p ()
  "Auto-detect if Emacs Application Framework prerequisites are available."
  (and (or (daemonp) (display-graphic-p))
       (or (file-directory-p (expand-file-name "eaf/emacs-application-framework" opt-dir))
           (file-directory-p (expand-file-name "opt/eaf/emacs-application-framework" emacs-dir)))
       (executable-find "python3")
       t))

(defun ai-detect-p ()
  "Auto-detect if AI credentials, CLI backends or local Ollama daemon are present."
  (and (or (getenv "GEMINI_API_KEY")
           (getenv "OPENAI_API_KEY")
           (getenv "DEEPSEEK_API_KEY")
           (getenv "ANTHROPIC_API_KEY")
           (file-exists-p (expand-file-name ".authinfo.gpg" home-dir))
           (file-exists-p (expand-file-name "tokens/authinfo" vault-dir))
           (file-exists-p (expand-file-name "tokens/authinfo.gpg" vault-dir))
           (executable-find "agy")
           (file-exists-p (expand-file-name ".gemini/bin/agy" home-dir))
           (file-exists-p (expand-file-name ".gemini/antigravity-cli/bin/agy" home-dir))
           (executable-find "claude")
           (and (fboundp 'ollama-detect-p) (ollama-detect-p)))
       t))

(defun minuet-detect-p ()
  "Auto-detect if Minuet code completion should be active."
  (and (or (getenv "GEMINI_API_KEY")
           (file-exists-p (expand-file-name ".authinfo.gpg" home-dir))
           (file-exists-p (expand-file-name "tokens/authinfo" vault-dir))
           (file-exists-p (expand-file-name "tokens/authinfo.gpg" vault-dir)))
       t))

(defun treesit-detect-p ()
  "Auto-detect if Tree-sitter is compiled and available in Emacs."
  (and (fboundp 'treesit-available-p) (treesit-available-p)))

(defun latex-detect-p ()
  "Auto-detect if LuaLaTeX or LaTeX compiler is present in system."
  (and (or (executable-find "lualatex") (executable-find "latex")) t))

(setq scroll/enable    (getenv-bool "EMACS_SCROLL" t)
      treesit/enable   (getenv-bool "EMACS_TREESIT" #'treesit-detect-p)
      minuet/enable    (getenv-bool "EMACS_MINUET" #'minuet-detect-p)
      ia/enable        (getenv-bool "EMACS_AI" #'ai-detect-p)
      acp/enable       (getenv-bool "EMACS_ACP" nil)
      eaf/enable       (getenv-bool "EMACS_EAF" #'eaf-detect-p)
      lsp/enable       (getenv-bool "EMACS_LSP" t)
      latex/enable     (getenv-bool "EMACS_LATEX" #'latex-detect-p)
      org-suite/enable (getenv-bool "EMACS_ORG_SUITE" t)
      notes/enable     (getenv-bool "EMACS_NOTES" t)
      cp/enable        (getenv-bool "EMACS_CP" t))

(defvar emacs/subsystems-registry
  '((scroll    :branch "editor" :env "EMACS_SCROLL"    :var scroll/enable
               :description "Scroll suave adaptativo (ultra-scroll / pixel-scroll)")
    (treesit   :branch "editor" :env "EMACS_TREESIT"   :var treesit/enable
               :description "Gramaticas Tree-sitter nativas (ABI >= 14)")
    (lsp       :branch "editor" :env "EMACS_LSP"       :var lsp/enable
               :description "LSP (lsp-mode) + Yasnippet + diagnosticos")
    (minuet    :branch "apps"   :env "EMACS_MINUET"    :var minuet/enable
               :description "Autocompletar inline por IA (requer chave API)")
    (ai        :branch "apps"   :env "EMACS_AI"        :var ia/enable
               :description "3 camadas de IA: Ollama local, APIs (Gemini/OpenAI/Claude/DeepSeek) e CLI (agy/claude)")
    (acp       :branch "apps"   :env "EMACS_ACP"       :var acp/enable
               :description "Sessoes estruturadas ACP (agy acp / agent-shell)")
    (eaf       :branch "apps"   :env "EMACS_EAF"       :var eaf/enable
               :description "Emacs Application Framework (GUI + Python opt/eaf)")
    (latex     :branch "lang"   :env "EMACS_LATEX"     :var latex/enable
               :description "AUCTeX + previews + compilacao PDF LuaLaTeX")
    (org-suite :branch "apps"   :env "EMACS_ORG_SUITE" :var org-suite/enable
               :description "Suite estendida Org (~/.local/share/org, Denote, org-noter, ox-pandoc)")
    (notes     :branch "apps"   :env "EMACS_NOTES"     :var notes/enable
               :description "To-do e notas locais Org (~/.local/share/org e *notes-quick*)")
    (cp        :branch "tools"  :env "EMACS_CP"        :var cp/enable
               :description "Runner de Contest multi-linguagem em contest-mode (M-x contest + <f2> AC/WA/TLE)"))
  "Declarative registry of toggleable modular subsystems.")

(defun emacs/subsystem-enabled-p (name)
  "Return non-nil when registered subsystem NAME is currently active."
  (when-let* ((spec (cdr (assq name emacs/subsystems-registry)))
              (sym (plist-get spec :var)))
    (and (boundp sym) (symbol-value sym) t)))

(defun emacs/subsystems-status ()
  "Display a read-only overview of all registered modular subsystems."
  (interactive)
  (let ((buf (get-buffer-create "*Subsystems*")))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert "SUBSISTEMAS MODULARES DO EMACS\n")
        (insert (make-string 72 ?=) "\n\n")
        (dolist (entry emacs/subsystems-registry)
          (let* ((name (car entry))
                 (spec (cdr entry))
                 (active (emacs/subsystem-enabled-p name)))
            (insert (format "%-11s | %-6s | %-15s | %-7s | %s\n"
                            name
                            (plist-get spec :branch)
                            (plist-get spec :env)
                            (if active "ATIVO" "OFF")
                            (plist-get spec :description)))))
        (goto-char (point-min)))
      (special-mode))
    (pop-to-buffer buf)))

;; ================================
;; LOCAL PACKAGES
;; ================================
(let ((local-pkgs-dir (expand-file-name "local" usr-dir)))
  (when (file-directory-p local-pkgs-dir)
    (dolist (pkg (directory-files local-pkgs-dir t "^[^.]"))
      (when (file-directory-p pkg)
        (add-to-list 'load-path pkg)))))

;; ================================
;; WARNINGS CONFIGURATION
;; ================================
(setq warning-minimum-level :warning)

;; ================================
;; STARTUP SETTINGS
;; ================================
(setq initial-major-mode 'fundamental-mode)
(setq initial-scratch-message nil)

(setq ido-enable-flex-matching nil
      ido-everywhere nil)

(when (fboundp 'which-key-mode)
  (which-key-mode 1))

(require 'uniquify)

(setq evil-undo-system 'undo-redo)

;; ================================
;; LOAD ELISP FILES
;; ================================
(setq custom-file (expand-file-name "custom.el" etc-dir))
(add-hook 'elpaca-after-init-hook (lambda () (load custom-file t t)))

;; ================================
;; MODULAR CONFIGURATION
;; ================================
(defun load-directory-recursive (directory)
  "Load all .el files in DIRECTORY and its sub-directories safely."
  (when (file-directory-p directory)
    (let ((files (directory-files-recursively directory "\\.el$")))
      (dolist (file files)
        (condition-case err
            (load file nil t)
          (error
           (setq emacs/init-has-errors t)
           (message "[ERRO] Falha ao carregar modulo %s: %s"
                    (file-name-nondirectory file)
                    (error-message-string err))))))))

;; --------------------------------
;; Core Initialization
;; --------------------------------
(dolist (module '("packages" "interface" "typography" "settings" "keybindings"))
  (let ((file (expand-file-name (format "init/%s.el" module) etc-dir)))
    (condition-case err
        (when (file-exists-p file)
          (load file nil t))
      (error
       (setq emacs/init-has-errors t)
       (message "[ERRO] Falha ao carregar modulo init/%s: %s"
                module
                (error-message-string err))))))

;; --------------------------------
;; Feature Modules
;; --------------------------------
(dolist (feature '("tools" "editor" "lang" "apps"))
  (load-directory-recursive (expand-file-name feature etc-dir)))

;; --------------------------------
;; User Configuration
;; --------------------------------
(let ((user-init   (expand-file-name "init.el" usr-dir))
      (user-config (expand-file-name "config.el" usr-dir)))
  (cond
   ((file-exists-p user-init)
    (condition-case err
        (load user-init nil t)
      (error
       (setq emacs/init-has-errors t)
       (message "[ERRO] Falha ao carregar user init.el: %s" (error-message-string err)))))
   ((file-exists-p user-config)
    (condition-case err
        (load user-config nil t)
      (error
       (setq emacs/init-has-errors t)
       (message "[ERRO] Falha ao carregar user config.el: %s" (error-message-string err)))))
   (t
    (dolist (file (directory-files usr-dir t "^[^.].*\\.el$"))
      (unless (file-directory-p file)
        (condition-case err
            (load file nil t)
          (error
           (setq emacs/init-has-errors t)
           (message "[ERRO] Falha ao carregar %s: %s"
                    (file-name-nondirectory file)
                    (error-message-string err)))))))))

;; ================================
;; EMACS SERVER & SOCKET INTEGRATION
;; ================================
(require 'server)

(defun emacs/server-socket-name ()
  "Return active Emacs server socket filename."
  (let ((d (daemonp)))
    (cond
     ((and (stringp d) (not (string-empty-p d)))
      (file-name-nondirectory d))
     ((and (boundp 'server-name) (stringp server-name)
           (not (string-empty-p server-name)))
      server-name)
     (t "server"))))

(defun emacs/server-run-dir ()
  "Return canonical per-user runtime directory for Emacs server sockets."
  (let ((d (daemonp)))
    (or (when (and (stringp d) (file-name-directory d))
          (directory-file-name (file-name-directory d)))
        (when-let* ((xdg-run (getenv "XDG_RUNTIME_DIR")))
          (unless (string-empty-p xdg-run)
            (expand-file-name "emacs" xdg-run)))
        (let ((tmp (or (getenv "TMPDIR") "/tmp")))
          (expand-file-name (format "emacs%d" (user-uid))
                            (if (string-empty-p tmp) "/tmp" tmp))))))

(defun emacs/server-socket-alive-p (path)
  "Return non-nil if Unix socket at PATH accepts local connections."
  (when (and (stringp path) (file-exists-p path) (not (file-directory-p path)))
    (let ((proc nil))
      (unwind-protect
          (condition-case nil
              (progn
                (setq proc (make-network-process
                            :name "emacs-socket-probe"
                            :family 'local
                            :service path
                            :noquery t))
                t)
            (error nil))
        (when (process-live-p proc)
          (delete-process proc))))))

(defun emacs/server-tcp-auth-alive-p (path)
  "Return non-nil if TCP server auth file at PATH accepts connections."
  (when (and (stringp path) (file-readable-p path) (not (file-directory-p path)))
    (let ((line (with-temp-buffer
                  (insert-file-contents path nil 0 256)
                  (buffer-substring-no-properties
                   (point-min) (line-end-position)))))
      (when (string-match "\\`\\([^: \t\r\n]+\\):\\([0-9]+\\)" line)
        (let ((host (match-string 1 line))
              (port (string-to-number (match-string 2 line)))
              (proc nil))
          (when (> port 0)
            (unwind-protect
                (condition-case nil
                    (progn
                      (setq proc (make-network-process
                                  :name "emacs-tcp-auth-probe"
                                  :host host
                                  :service port
                                  :noquery t))
                      t)
                  (error nil))
              (when (process-live-p proc)
                (delete-process proc)))))))))

(defun emacs/clean-stale-server-sockets (&optional run-dir auth-dir sock-name)
  "Remove dangling symlinks and dead sockets in RUN-DIR and AUTH-DIR.
SOCK-NAME overrides the default server socket filename."
  (when-unix
   (let* ((sname (or sock-name (emacs/server-socket-name)))
          (rdir (or run-dir (emacs/server-run-dir)))
          (adir (or auth-dir (expand-file-name "server/auth" var-dir)))
          (std-sock (expand-file-name sname rdir))
          (auth-sock (expand-file-name sname adir)))
     (dolist (path (list std-sock auth-sock))
       (ignore-errors
         (cond
          ((file-symlink-p path)
           (when (or (not (file-exists-p path))
                     (and (not (file-directory-p path))
                          (not (emacs/server-socket-alive-p path))))
             (delete-file path)))
          ((and (file-attributes path)
                (not (file-directory-p path))
                (not (emacs/server-socket-alive-p path)))
           (delete-file path)))))))
  (when-windows
   (let* ((sname (or sock-name (emacs/server-socket-name)))
          (adir (or auth-dir (expand-file-name "server/auth" var-dir)))
          (auth-sock (expand-file-name sname adir)))
     (ignore-errors
       (when (and (file-exists-p auth-sock)
                  (not (file-directory-p auth-sock))
                  (not (emacs/server-tcp-auth-alive-p auth-sock)))
         (delete-file auth-sock))))))

(defun emacs/sync-server-sockets (&optional run-dir auth-dir sock-name)
  "Synchronize Emacs server sockets between RUN-DIR and AUTH-DIR.
SOCK-NAME overrides the default server socket filename."
  (when-unix
   (let* ((sname (or sock-name (emacs/server-socket-name)))
          (adir (or auth-dir (expand-file-name "server/auth" var-dir)))
          (rdir (or run-dir (emacs/server-run-dir)))
          (auth-sock (expand-file-name sname adir))
          (std-sock (expand-file-name sname rdir)))
     (ignore-errors
       (unless (file-directory-p adir)
         (make-directory adir t))
       (set-file-modes adir #o700)
       (unless (file-directory-p rdir)
         (make-directory rdir t))
       (set-file-modes rdir #o700)
       (emacs/clean-stale-server-sockets rdir adir sname)
       (unless (string= (file-truename std-sock) (file-truename auth-sock))
         (cond
          ((and (file-exists-p std-sock)
                (not (file-symlink-p std-sock))
                (not (file-directory-p std-sock))
                (emacs/server-socket-alive-p std-sock))
           (unless (and (file-symlink-p auth-sock)
                        (string= (file-truename auth-sock)
                                 (file-truename std-sock)))
             (when (or (file-symlink-p auth-sock) (file-exists-p auth-sock))
               (delete-file auth-sock))
             (make-symbolic-link std-sock auth-sock t)))
          ((and (file-exists-p auth-sock)
                (not (file-symlink-p auth-sock))
                (not (file-directory-p auth-sock))
                (emacs/server-socket-alive-p auth-sock))
           (unless (and (file-symlink-p std-sock)
                        (string= (file-truename std-sock)
                                 (file-truename auth-sock)))
             (when (or (file-symlink-p std-sock) (file-exists-p std-sock))
               (delete-file std-sock))
             (make-symbolic-link auth-sock std-sock t)))))))))

(defun emacs/on-server-start (&rest _)
  "Synchronize server sockets immediately after server startup."
  (unless noninteractive
    (emacs/sync-server-sockets)))

(unless noninteractive
  (emacs/clean-stale-server-sockets)
  (advice-add 'server-start :after #'emacs/on-server-start)
  (when (and (not (daemonp)) (display-graphic-p))
    (unless (server-running-p)
      (server-start))
    (emacs/sync-server-sockets))
  (add-hook 'server-after-make-frame-hook #'emacs/on-server-start))

;; ================================
;; RESTORE GC DEFAULTS
;; ================================
(defun emacs/restore-gc-defaults ()
  "Restore normal garbage collection thresholds after startup."
  (setq gc-cons-threshold gc-cons-threshold-default
        gc-cons-percentage 0.2))

(defun emacs/gc-minibuffer-enter ()
  "Raise GC threshold while minibuffer is active to avoid completion stalls."
  (setq gc-cons-threshold most-positive-fixnum))

(defun emacs/gc-minibuffer-exit ()
  "Defer restoring GC threshold after exiting minibuffer."
  (run-with-idle-timer 1 nil #'emacs/restore-gc-defaults))

(defun emacs/gc-idle-collect ()
  "Run silent garbage collection during idle periods."
  (let ((inhibit-message t))
    (garbage-collect)))

(defun emacs/gc-on-focus-change ()
  "Collect garbage when no Emacs frame has input focus."
  (unless (seq-some #'frame-focus-state (frame-list))
    (emacs/gc-idle-collect)))

(add-hook 'elpaca-after-init-hook #'emacs/restore-gc-defaults)
(add-hook 'emacs-startup-hook #'emacs/restore-gc-defaults)
(add-hook 'minibuffer-setup-hook #'emacs/gc-minibuffer-enter)
(add-hook 'minibuffer-exit-hook #'emacs/gc-minibuffer-exit)
(unless noninteractive
  (run-with-idle-timer 15 t #'emacs/gc-idle-collect)
  (add-function :after after-focus-change-function #'emacs/gc-on-focus-change))

;; ================================
;; SHIELD DEFAULT DIRECTORY
;; ================================
(defun emacs/sanitize-default-directory ()
  "Shield default-directory to home directory if unassigned or inside emacs dir."
  (let* ((home (expand-file-name "~/"))
         (emacs-root (expand-file-name user-emacs-directory))
         (args (cdr command-line-args))
         (has-file-arg
          (catch 'found
            (while args
              (let ((arg (car args)))
                (cond
                 ((member arg '("-l" "--load" "-f" "--funcall" "-u" "--user"
                                "--eval" "--execute" "-e" "-d" "--display"
                                "--name" "--title"))
                  (setq args (cddr args)))
                 ((string-prefix-p "-" arg)
                  (setq args (cdr args)))
                 ((file-exists-p arg)
                  (throw 'found t))
                 (t
                  (setq args (cdr args))))))
            nil)))
    (when (or (not has-file-arg)
              (string-prefix-p emacs-root (expand-file-name default-directory)))
      (setq default-directory home)
      (dolist (buf-name '("*scratch*" "*Messages*"))
        (let ((buf (get-buffer buf-name)))
          (when buf
            (with-current-buffer buf
              (setq default-directory home))))))))

(add-hook 'elpaca-after-init-hook #'emacs/sanitize-default-directory)
(add-hook 'emacs-startup-hook #'emacs/sanitize-default-directory)
