;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Shell Feature
;; ----------------------------------------------------------------

(defvar vterm-shell)

(use-package vterm
  :when (system-is-unix-p)
  :ensure (:type git :host github :repo "emacsmirror/vterm" :branch "master")
  :defer t
  :bind ("C-c v" . vterm))

(use-package eat
  :ensure (:type git
                 :host github
                 :repo "blahgeek/emacs-eat"
                 :branch "dev"
                 :files ("*.el" "*.texi"
                         "dir"
                         "*.info"
                         "*.ti" ("e" "e/*")
                         ("term" "term/*.el")
                         ("integration" "integration/*")
                         ("terminfo" "terminfo/*/*")
                         (:exclude ".dir-locals.el" "*-tests.el")))
  :commands (eat eat-other-window eat-project)
  :hook ((eshell-load . eat-eshell-mode)
         (eshell-load . eat-eshell-visual-command-mode)
         (eshell-mode . eat-eshell-mode)
         (eshell-mode . eat-eshell-visual-command-mode))
  :bind (("C-c C-e" . eat)
         ("C-c M-e" . eat))
  :init
  (setq eat-kill-buffer-on-exit t
        eat-enable-yank-to-terminal t
        eat-enable-directory-tracking t
        eat-enable-shell-prompt-annotation nil
        eat-very-visible-cursor-type `(,(default-value 'cursor-type) nil nil)
        eat-very-visible-vertical-bar-cursor-type '(bar nil nil)
        eat-very-visible-horizontal-bar-cursor-type '(hbar nil nil))
  :config
  (setq eat-shell (if (eq system-type 'windows-nt)
                      (or (executable-find "pwsh")
                          (executable-find "nu")
                          (executable-find "cmd")
                          "cmd.exe")
                    (or (executable-find "zsh")
                        (executable-find "bash")
                        (executable-find "sh")
                        "sh")))
  (unless (and (boundp 'eat-term-terminfo-directory)
               (file-directory-p eat-term-terminfo-directory)
               (or (file-exists-p (expand-file-name "e/eat-truecolor" eat-term-terminfo-directory))
                   (file-exists-p (expand-file-name "e/eat-256color" eat-term-terminfo-directory))))
    (when (fboundp 'eat-compile-terminfo)
      (condition-case nil
          (eat-compile-terminfo)
        (error nil)))))

(defcustom shell/windows-prefer-wt t
  "When non-nil, prefer Windows Terminal (`wt.exe') for heavy TUIs on Windows."
  :type 'boolean
  :group 'shell)

(defun shell--w32-unwrap-cmd-exe (bin)
  "Resolve native GUI `.exe' when BIN points to a Windows `.cmd' or `.bat' shim."
  (if (and (eq system-type 'windows-nt)
           (stringp bin)
           (string-match-p "\\.\\(cmd\\|bat\\)\\'" (downcase bin)))
      (let* ((base (downcase (file-name-base bin)))
             (dir (directory-file-name (or (file-name-directory bin) "")))
             (parent (if (string-equal (downcase (file-name-nondirectory dir)) "bin")
                         (directory-file-name (or (file-name-directory dir) dir))
                       dir))
             (candidates
              (append
               (pcase base
                 ("antigravity-ide" '("Antigravity IDE.exe" "Antigravity.exe"))
                 ("antigravity" '("Antigravity.exe" "Antigravity IDE.exe"))
                 ("code" '("Code.exe"))
                 ("codium" '("VSCodium.exe"))
                 (_ nil))
               (list (concat (file-name-base bin) ".exe")))))
        (or (seq-some (lambda (exe)
                        (let ((full (expand-file-name exe parent)))
                          (when (file-executable-p full) full)))
                      candidates)
            bin))
    bin))

(defun shell--w32-quote-arg (arg)
  "Quote ARG cleanly for a Windows command-line parameter string."
  (let ((s (format "%s" arg)))
    (if (or (string-empty-p s) (string-match-p "[ \t\"]" s))
        (concat "\"" (replace-regexp-in-string "\"" "\\\\\"" s t t) "\"")
      s)))

(defun shell--ps-quote-arg (arg)
  "Quote ARG cleanly as a single-quoted PowerShell literal."
  (let ((s (format "%s" arg)))
    (concat "'" (replace-regexp-in-string "'" "''" s t t) "'")))

(defun shell--w32-batch-shim-p (program)
  "Return non-nil when PROGRAM is a Windows `.cmd' or `.bat' batch script."
  (and (stringp program)
       (string-match-p "\\.\\(cmd\\|bat\\)\\'" (downcase program))))

(defun shell--w32-launch (program &optional args dir)
  "Launch Windows PROGRAM with ARGS at DIR cleanly without console flash on shims."
  (let* ((resolved (shell--w32-unwrap-cmd-exe program))
         (win-prog (if (and (eq system-type 'windows-nt)
                            (fboundp 'convert-standard-filename)
                            (string-match-p "[/\\\\]" resolved))
                       (convert-standard-filename resolved)
                     resolved))
         (win-args (mapcar (lambda (a)
                             (let ((s (format "%s" a)))
                               (if (and (eq system-type 'windows-nt)
                                        (fboundp 'convert-standard-filename)
                                        (not (string-match-p "\\`[a-zA-Z]+://" s))
                                        (not (string-prefix-p "-" s))
                                        (file-exists-p s))
                                   (convert-standard-filename (expand-file-name s))
                                 s)))
                           args))
         (raw-dir (file-name-as-directory (expand-file-name (or dir default-directory))))
         (default-directory raw-dir)
         (batch-p (shell--w32-batch-shim-p win-prog))
         (arg-str (when win-args (mapconcat #'shell--w32-quote-arg win-args " "))))
    (if (and (eq system-type 'windows-nt) (fboundp 'w32-shell-execute))
        (w32-shell-execute "open" win-prog arg-str (when batch-p 0))
      (let* ((w32-start-process-show-window (not batch-p))
             (proc (apply #'start-process
                          (format "win-%s" (file-name-base win-prog))
                          nil win-prog win-args)))
        (when (processp proc)
          (set-process-query-on-exit-flag proc nil))))
    t))

(defun shell--resolve-windows-terminal ()
  "Resolve `wt.exe' via PATH or WindowsApps App Execution Alias."
  (or (executable-find "wt.exe")
      (when (eq system-type 'windows-nt)
        (when-let* ((local-app (getenv "LOCALAPPDATA")))
          (let ((wt (expand-file-name "Microsoft/WindowsApps/wt.exe" local-app)))
            (when (file-exists-p wt) wt))))))

(defun shell/open-windows-terminal (&optional dir command)
  "Open native Windows Terminal (`wt.exe') at DIR running optional COMMAND.
Falls back to visible `pwsh' or `cmd.exe' when `wt.exe' is absent."
  (interactive)
  (let* ((target-dir (expand-file-name (or dir default-directory)))
         (win-dir (if (and (eq system-type 'windows-nt)
                           (fboundp 'convert-standard-filename))
                      (convert-standard-filename target-dir)
                    target-dir))
         (wt (shell--resolve-windows-terminal))
         (pwsh (executable-find "pwsh"))
         (cmd-bin (or pwsh (executable-find "cmd") "cmd.exe"))
         (has-cmd (and (stringp command) (not (string-empty-p command)))))
    (if wt
        (let ((args (list "-d" win-dir)))
          (when has-cmd
            (let ((cmd-for-cmd (replace-regexp-in-string "\\`&[ \t]+" "" command)))
              (setq args (append args
                                 (if pwsh
                                     (list pwsh "-NoLogo" "-NoExit" "-Command" command)
                                   (list cmd-bin "/k" cmd-for-cmd))))))
          (shell--w32-launch wt args target-dir))
      (let ((args (if has-cmd
                      (if pwsh
                          (list "-NoLogo" "-NoExit" "-Command" command)
                        (list "/k" (replace-regexp-in-string "\\`&[ \t]+" "" command)))
                    (when pwsh (list "-NoLogo")))))
        (shell--w32-launch cmd-bin args target-dir)))
    t))

(defun shell/open-terminal (&optional arg)
  "Open interactive terminal (`eat' on UNIX, Windows Terminal on Windows).
With prefix ARG on Windows, launch internal `aweshell/new' instead of `wt.exe'."
  (interactive "P")
  (if (and (eq system-type 'windows-nt)
           shell/windows-prefer-wt
           (not arg))
      (shell/open-windows-terminal default-directory)
    (if (and (eq system-type 'windows-nt) arg (fboundp 'aweshell/new))
        (call-interactively #'aweshell/new)
      (call-interactively #'eat))))

(defun shell/resolve-antigravity-ide ()
  "Resolve the Antigravity IDE executable path when installed."
  (or (when (eq system-type 'windows-nt)
        (let ((local-app (getenv "LOCALAPPDATA"))
              (prog-files (or (getenv "ProgramFiles") (getenv "PROGRAMFILES"))))
          (seq-find
           #'file-exists-p
           (delq nil
                 (list (when local-app
                         (expand-file-name "Programs/Antigravity IDE/Antigravity IDE.exe" local-app))
                       (when local-app
                         (expand-file-name "Programs/Antigravity/Antigravity.exe" local-app))
                       (when local-app
                         (expand-file-name "Programs/antigravity/Antigravity.exe" local-app))
                       (when prog-files
                         (expand-file-name "Antigravity IDE/Antigravity IDE.exe" prog-files))
                       (when prog-files
                         (expand-file-name "Antigravity/Antigravity.exe" prog-files)))))))
      (when-let* ((bin (or (executable-find "antigravity-ide")
                           (executable-find "antigravity"))))
        (shell--w32-unwrap-cmd-exe bin))))

(defun shell--resolve-agy-bin ()
  "Resolve native `agy' CLI executable path across Windows and UNIX."
  (let ((found (executable-find "agy")))
    (or (when (and (eq system-type 'windows-nt)
                   found
                   (string-suffix-p ".cmd" (downcase found)))
          (let ((exe (expand-file-name "~/.gemini/bin/agy.exe")))
            (when (file-executable-p exe) exe)))
        found
        (seq-find #'file-executable-p
                  (delq nil
                        (list (when (eq system-type 'windows-nt)
                                (expand-file-name "~/.gemini/bin/agy.exe"))
                              (expand-file-name "~/.gemini/bin/agy")
                              (expand-file-name "~/.gemini/antigravity-cli/bin/agy")
                              (unless (eq system-type 'windows-nt)
                                "/usr/local/bin/agy")))))))

(defun shell/open-antigravity (&optional arg dir)
  "Open Antigravity IDE on Windows (CLI fallback) or native `agy' TUI on UNIX.
Opens directly in the current project or directory; with prefix ARG (`C-u'),
prompts for target DIR (and opens `agy' CLI in Windows Terminal on Windows)."
  (interactive
   (list current-prefix-arg
         (when current-prefix-arg
           (read-directory-name "Antigravity directory: " default-directory nil t))))
  (let* ((proj (and (fboundp 'project-current) (project-current nil)))
         (root (expand-file-name
                (or dir
                    (and proj (fboundp 'project-root) (project-root proj))
                    default-directory)))
         (default-directory (file-name-as-directory root)))
    (if (eq system-type 'windows-nt)
        (if-let* (((not arg))
                  (ide (shell/resolve-antigravity-ide)))
            (let ((win-root (if (fboundp 'convert-standard-filename)
                                (convert-standard-filename root)
                              root)))
              (shell--w32-launch ide (list win-root) root)
              'ide)
          (shell/open-windows-terminal root (shell--agy-command))
          'wt-cli)
      (when (fboundp 'agy)
        (call-interactively #'agy))
      'tui)))

(defun shell/open-wsl (&optional dir)
  "Open WSL in Windows Terminal at DIR when available."
  (interactive)
  (if-let* ((wsl (executable-find "wsl.exe")))
      (let* ((target-dir (expand-file-name (or dir default-directory)))
             (win-dir (if (and (eq system-type 'windows-nt)
                               (fboundp 'convert-standard-filename))
                          (convert-standard-filename target-dir)
                        target-dir))
             (wt (shell--resolve-windows-terminal)))
        (if wt
            (shell--w32-launch wt (list "-d" win-dir wsl) target-dir)
          (shell--w32-launch wsl nil target-dir))
        t)
    (message "WSL (wsl.exe) não encontrado no PATH.")
    nil))

(defun shell/eat-windows-conhost-command (cols rows cmd-args)
  "Build `conhost.exe' headless command for COLS, ROWS, and CMD-ARGS."
  (append (list (or (executable-find "conhost.exe") "conhost.exe")
                "--headless"
                "--width" (number-to-string (max 20 (or cols 80)))
                "--height" (number-to-string (max 6 (or rows 24))))
          cmd-args))

(defun shell/eat-windows-ps-interactive-args (shell-bin)
  "Build interactive args for SHELL-BIN disabling PSReadLine under pipe ConPTY."
  (list shell-bin "-NoLogo" "-NoExit" "-Command"
        "Remove-Module PSReadLine -ErrorAction SilentlyContinue"))

(defun shell/eat-windows-unwrap-command (cmd-list)
  "Translate Unix `eat' wrapper CMD-LIST into native Windows argv list."
  (let* ((tail (if (and (equal (car cmd-list) "/usr/bin/env")
                        (member ".." cmd-list))
                   (cdr (member ".." cmd-list))
                 cmd-list))
         (shell-bin (if (boundp 'eat-shell)
                        eat-shell
                      (or (executable-find "pwsh")
                          (executable-find "cmd")
                          "cmd.exe"))))
    (cond
     ((and (equal (nth 0 tail) "/usr/bin/env")
           (equal (nth 1 tail) "sh")
           (equal (nth 2 tail) "-c")
           (stringp (nth 3 tail)))
      (let* ((prog (string-trim (nth 3 tail)))
             (clean-prog (if (and (string-prefix-p "\"" prog)
                                  (string-suffix-p "\"" prog)
                                  (> (length prog) 1))
                             (substring prog 1 -1)
                           prog))
             (base (downcase (file-name-nondirectory shell-bin)))
             (clean-base (downcase (file-name-nondirectory clean-prog))))
        (cond
         ((or (equal clean-prog shell-bin)
              (file-executable-p clean-prog)
              (executable-find clean-prog))
          (if (string-match-p "\\`\\(pwsh\\|powershell\\)\\(\\.exe\\)?\\'" clean-base)
              (shell/eat-windows-ps-interactive-args clean-prog)
            (list clean-prog)))
         ((string-match-p "pwsh\\|powershell" base)
          (list shell-bin "-NoLogo" "-Command" prog))
         ((string-match-p "\\`nu" base)
          (list shell-bin "-c" prog))
         (t
          (list shell-bin "/c" prog)))))
     ((and (= (length tail) 1)
           (stringp (car tail))
           (string-match-p "\\`\\(pwsh\\|powershell\\)\\(\\.exe\\)?\\'"
                           (downcase (file-name-nondirectory (car tail)))))
      (shell/eat-windows-ps-interactive-args (car tail)))
     (t tail))))

(defun shell/eat-windows-exec-a (orig-fn buffer name command startfile switches)
  "Run `eat' ORIG-FN via ConPTY on Windows with BUFFER, NAME, COMMAND, etc.
STARTFILE and SWITCHES follow `eat--exec' conventions."
  (if (not (eq system-type 'windows-nt))
      (funcall orig-fn buffer name command startfile switches)
    (let* ((orig-make-process (symbol-function 'make-process))
           (process-connection-type nil)
           (process-environment
            (cons "TERM=xterm-256color"
                  (seq-remove (lambda (e)
                                (or (string-prefix-p "TERM=" e)
                                    (string-prefix-p "WT_SESSION=" e)))
                              process-environment))))
      (cl-letf (((symbol-function 'make-process)
                 (lambda (&rest plist)
                   (let* ((cmd (plist-get plist :command))
                          (size (when (and (boundp 'eat-terminal) eat-terminal
                                           (fboundp 'eat-term-size))
                                  (eat-term-size eat-terminal)))
                          (cols (or (car size) (window-max-chars-per-line) 80))
                          (rows (or (cdr size) (floor (window-screen-lines)) 24))
                          (win-cmd (shell/eat-windows-conhost-command
                                    cols rows (shell/eat-windows-unwrap-command cmd)))
                          (patched (plist-put (copy-sequence plist) :command win-cmd)))
                     (setq patched (plist-put patched :connection-type 'pipe))
                     (setq patched (plist-put patched :coding 'no-conversion))
                     (apply orig-make-process patched)))))
        (funcall orig-fn buffer name command startfile switches)))))

(defun shell/eat-windows-1-a (orig-fn program arg display-buffer-fn)
  "Invoke `eat--1' ORIG-FN directly on Windows using PROGRAM, ARG, DISPLAY-BUFFER-FN."
  (if (not (eq system-type 'windows-nt))
      (funcall orig-fn program arg display-buffer-fn)
    (let ((target-program (or program (funcall eat-default-shell-function)))
          (buffer (cond
                   ((numberp arg)
                    (get-buffer-create (format "%s<%d>" eat-buffer-name arg)))
                   (arg
                    (generate-new-buffer eat-buffer-name))
                   (t
                    (get-buffer-create eat-buffer-name)))))
      (with-current-buffer buffer
        (unless (derived-mode-p 'eat-mode)
          (eat-mode))
        (funcall display-buffer-fn buffer)
        (unless (and eat-terminal
                     (eat-term-parameter eat-terminal 'eat--process))
          (eat-exec buffer (buffer-name) target-program nil nil))
        buffer))))

(defun eat/windows-refresh ()
  "Restart current Windows `eat' buffer to match current window size."
  (interactive)
  (when (derived-mode-p 'eat-mode)
    (let ((dir default-directory)
          (kill-buffer-query-functions nil))
      (kill-buffer (current-buffer))
      (let ((default-directory dir))
        (call-interactively #'eat)))))

(with-eval-after-load 'eat
  (add-hook 'eat-mode-hook #'shell/configure-eat-mode)
  (add-hook 'eat-eshell-exec-hook #'shell/configure-eat-eshell-exec)
  (defun eat--t-line-feed ()
    "Go to the next line preserving column, scrolling if necessary."
    (eat--t-index))
  (define-advice eat--t-handle-output (:filter-args (args) preserve-crlf)
    (list (replace-regexp-in-string "\r\n" "\r\0\n" (car args) t t)))
  (when-windows
   (advice-add 'eat-exec :around #'shell/eat-windows-exec-a)
   (advice-add 'eat--1 :around #'shell/eat-windows-1-a)
   (when (boundp 'eat-mode-map)
     (define-key eat-mode-map (kbd "C-c C-r") #'eat/windows-refresh))))

(use-package aweshell
  :ensure nil
  :commands (aweshell/new aweshell/toggle aweshell/dedicated-toggle aweshell/switch-buffer aweshell/next aweshell/prev aweshell/select-theme)
  :init
  (defalias 'esh 'aweshell/new)
  (global-set-key [remap eshell] #'aweshell/new)
  (setq-default aweshell/validate-executable t)
  (setq-default aweshell/auto-suggestion-p t)
  (setq-default aweshell/banner-message "Welcome to the Awesome Emacs Shell\n")
  (if-windows
   (setq-default aweshell/validate-delay (expt 2 -1))
   (setq-default aweshell/validate-delay (expt 2 -2)))
  (add-hook 'eshell-mode-hook (lambda () (require 'aweshell)))
  :config
  (aweshell/set-theme (or (getenv "PROMPT_STYLE") 'multi)))

(when-unix
 (let ((resolved-shell (or (executable-find "zsh")
                           (executable-find "bash")
                           (executable-find "sh")
                           "sh")))
   (setq-default explicit-shell-file-name resolved-shell)
   (setq-default shell-file-name resolved-shell)
   (setq-default shell-command-switch "-c")))

(when-windows
 (setq-default w32-quote-process-args t))

;;; ================================
;;; TERMINAL FEATURE
;;; ================================

(defun shell--freebsd-script (name)
  "Locate FreeBSD target script NAME via sovereign Shell resolution cascade."
  (let* ((rel (concat "target/freebsd/" name))
         (xdg-data (or (getenv "XDG_DATA_HOME") (expand-file-name "~/.local/share")))
         (xdg-cfg (or (getenv "XDG_CONFIG_HOME") (expand-file-name "~/.config")))
         (candidates (delq nil
                           (list (when-let* ((env (getenv "SHELL_REPO_DIR")))
                                   (expand-file-name rel env))
                                 (expand-file-name rel "/usr/local/share/shell")
                                 (expand-file-name (concat "shell/" rel) xdg-data)
                                 (expand-file-name (concat "shell/" rel) xdg-cfg)
                                 (expand-file-name rel (expand-file-name "~/.shell"))))))
    (seq-find #'file-exists-p candidates)))

(defun shell--bhyve-vm-state-present-p ()
  "Return non-nil when a Linux (`lx') VM state file exists under XDG state."
  (let* ((xdg-state (or (getenv "XDG_STATE_HOME") (expand-file-name "~/.local/state")))
         (dir (expand-file-name "shell/vms" xdg-state)))
    (and (file-directory-p dir)
         (seq-some
          (lambda (f)
            (with-temp-buffer
              (ignore-errors (insert-file-contents f))
              (string-match-p "^VM_GUEST_ID=lx$" (buffer-string))))
          (directory-files dir t "\\.env\\'")))))

(defun shell--bhyve-agy-available-p ()
  "Return Bhyve helper script path on FreeBSD when Linux VM IP or state exists."
  (when (and (fboundp 'system-is-freebsd-p)
             (system-is-freebsd-p)
             (or (let ((v (getenv "BHYVE_LINUX_IP")))
                   (and v (not (string-empty-p v))))
                 (let ((v (getenv "LINUX_HOST_IP")))
                   (and v (not (string-empty-p v))))
                 (shell--bhyve-vm-state-present-p)))
    (shell--freebsd-script "bhyve.sh")))

(defun shell--compat-agy-available-p ()
  "Return FreeBSD `compat.sh' helper path when running on FreeBSD."
  (when (and (fboundp 'system-is-freebsd-p)
             (system-is-freebsd-p))
    (shell--freebsd-script "compat.sh")))

(defun shell--agy-command (&rest args)
  "Build shell command string for executing `agy' with ARGS."
  (let* ((w32-p (eq system-type 'windows-nt))
         (quote-fn (if w32-p #'shell--ps-quote-arg #'shell-quote-argument))
         (arg-str (if args (mapconcat quote-fn args " ") ""))
         (bin (shell--resolve-agy-bin))
         (wrap-script (lambda (script fn)
                        (format "sh -c %s"
                                (shell-quote-argument
                                 (format ". %s && %s%s"
                                         (shell-quote-argument script)
                                         fn
                                         (if (string-empty-p arg-str)
                                             ""
                                           (concat " " arg-str)))))))
         (raw-cmd (when bin
                    (if w32-p
                        (let ((win-bin (if (fboundp 'convert-standard-filename)
                                           (convert-standard-filename bin)
                                         bin)))
                          (if (string-empty-p arg-str)
                              (concat "& " (shell--ps-quote-arg win-bin))
                            (concat "& " (shell--ps-quote-arg win-bin) " " arg-str)))
                      (if (string-empty-p arg-str)
                          (shell-quote-argument bin)
                        (concat (shell-quote-argument bin) " " arg-str))))))
    (if (and (fboundp 'system-is-freebsd-p) (system-is-freebsd-p))
        (let ((rt (downcase (or (getenv "SHELL_RUNTIME") "auto")))
              (compat (shell--compat-agy-available-p))
              (bhyve (shell--bhyve-agy-available-p)))
          (cond
           ((and (string= rt "native") raw-cmd) raw-cmd)
           ((and (string= rt "vm") bhyve) (funcall wrap-script bhyve "agy-lx"))
           ((and (member rt '("auto" "compat")) bin compat)
            (funcall wrap-script compat "agy-compat"))
           ((and (string= rt "auto") bhyve)
            (funcall wrap-script bhyve "agy-lx"))
           (raw-cmd raw-cmd)
           (bhyve (funcall wrap-script bhyve "agy-lx"))
           (t (user-error "Antigravity CLI (`agy') não encontrado no PATH"))))
      (or raw-cmd
          (user-error "Antigravity CLI (`agy') não encontrado no PATH")))))

(defun shell--run-terminal-command (cmd-str buf-name &optional display-fn)
  "Execute CMD-STR in dedicated terminal buffer BUF-NAME.
Dispatches through `eat', `vterm', or `ansi-term' with cleanup.
Optional DISPLAY-FN overrides `pop-to-buffer-same-window'."
  (require 'aweshell nil t)
  (if (and (eq system-type 'windows-nt)
           shell/windows-prefer-wt
           (shell--resolve-windows-terminal))
      (progn
        (shell/open-windows-terminal default-directory cmd-str)
        nil)
    (let ((parent-buf (current-buffer))
          (show-fn (or display-fn #'pop-to-buffer-same-window))
          (existing (get-buffer buf-name)))
      (if (and existing
               (buffer-live-p existing)
               (let ((proc (get-buffer-process existing)))
                 (and proc (process-live-p proc))))
          (progn
            (funcall show-fn existing)
            existing)
        (when (and existing (buffer-live-p existing))
          (let ((kill-buffer-query-functions nil))
            (kill-buffer existing)))
        (cond
         ((and (require 'eat nil t) (fboundp 'eat-exec))
          (let ((buf (get-buffer-create buf-name)))
            (with-current-buffer buf
              (unless (derived-mode-p 'eat-mode)
                (eat-mode))
              (setq-local eshell-parent-buffer parent-buf)
              (funcall show-fn buf)
              (if (eq system-type 'windows-nt)
                  (let ((win-shell (or (executable-find "pwsh")
                                                    (executable-find "cmd")
                                       "cmd.exe")))
                    (if (string-match-p "pwsh\\|powershell" (downcase (file-name-nondirectory win-shell)))
                        (eat-exec buf buf-name win-shell nil (list "-NoLogo" "-Command" cmd-str))
                      (eat-exec buf buf-name win-shell nil (list "/c" cmd-str))))
                (let ((env-bin (executable-find "env")))
                  (if env-bin
                      (eat-exec buf buf-name env-bin nil (list "sh" "-c" cmd-str))
                    (eat-exec buf buf-name
                              (or (executable-find "sh") shell-file-name)
                              nil
                              (list (or (bound-and-true-p shell-command-switch) "-c") cmd-str)))))
              (when (fboundp 'aweshell/attach-visual-cleanup)
                (aweshell/attach-visual-cleanup buf parent-buf))
              (when (fboundp 'eat-semi-char-mode)
                (eat-semi-char-mode)))
            buf))
         ((and (require 'vterm nil t) (fboundp 'vterm))
          (let* ((vterm-shell cmd-str)
                 (buf (vterm buf-name)))
            (when (buffer-live-p buf)
              (with-current-buffer buf
                (setq-local eshell-parent-buffer parent-buf))
              (when (fboundp 'aweshell/attach-visual-cleanup)
                (aweshell/attach-visual-cleanup buf parent-buf)))
            buf))
         (t
          (let ((term-buf (ansi-term (or (getenv "SHELL") (executable-find "sh") "sh")
                                     (string-trim buf-name "\\*" "\\*"))))
            (when (buffer-live-p term-buf)
              (with-current-buffer term-buf
                (setq-local eshell-parent-buffer parent-buf))
              (when (fboundp 'aweshell/attach-visual-cleanup)
                (aweshell/attach-visual-cleanup term-buf parent-buf))
              (when-let* ((proc (get-buffer-process term-buf)))
                (process-send-string proc (concat cmd-str "; exit\n"))))
            term-buf)))))))

;;;###autoload
(defun agy-side (&optional arg)
  "Open Google Antigravity CLI in a side window for current project or directory.
With prefix ARG, continue the previous session (`-c')."
  (interactive "P")
  (let* ((proj (and (fboundp 'project-current) (project-current nil)))
         (root (or (and proj (fboundp 'project-root) (project-root proj))
                   default-directory))
         (default-directory root)
         (cmd (if arg (shell--agy-command "-c") (shell--agy-command)))
         (side-action (if (>= (frame-width) 120)
                          '((side . right) (window-width . 0.42))
                        '((side . bottom) (window-height . 0.40)))))
    (shell--run-terminal-command
     cmd "*agy-side*"
     (lambda (buf)
       (let ((win (display-buffer-in-side-window buf side-action)))
         (when (window-live-p win)
           (select-window win)))))))

;;;###autoload
(defun agy ()
  "Launch Google Antigravity CLI session in a dedicated terminal buffer."
  (interactive)
  (shell--run-terminal-command (shell--agy-command) "*agy*"))

;;;###autoload
(defun agyc ()
  "Continue last Google Antigravity CLI session in a dedicated buffer."
  (interactive)
  (shell--run-terminal-command (shell--agy-command "-c") "*agyc*"))

;;;###autoload
(defun agya ()
  "Launch Google Antigravity CLI session with auto-permissions."
  (interactive)
  (shell--run-terminal-command (shell--agy-command "--dangerously-skip-permissions") "*agya*"))

;;;###autoload
(defun agyca ()
  "Continue Google Antigravity CLI session with auto-permissions."
  (interactive)
  (shell--run-terminal-command (shell--agy-command "-c" "--dangerously-skip-permissions") "*agyca*"))

(with-eval-after-load 'em-term
  (require 'aweshell nil t)
  (setq-default eshell-destroy-buffer-when-process-dies t)
  (setq eshell-destroy-buffer-when-process-dies t)
  (dolist (cmd (if (boundp 'aweshell-visual-commands)
                   aweshell-visual-commands
                 '("a" "agy" "antigravity"
                   "agy-native" "agy-container" "agy-ct" "agy-bhyve" "agy-lx"
                   "agy-compat" "agy-cp" "agy-kvm" "agy-vz" "agy-wsl"
                   "pf-log"
                   "htop" "btop" "btm" "top" "nvtop" "iotop" "iftop" "nethogs" "powertop" "glances" "s-tui"
                   "vim" "nvim" "hx" "micro" "nano" "kak"
                   "less" "more" "man" "most"
                   "tmux" "zellij" "screen"
                   "lazygit" "lazydocker" "tig" "tog"
                   "yazi" "ranger" "mc" "ncdu" "gdu" "cfdisk"
                   "alsamixer" "nmtui" "pulsemixer" "cmus"
                   "neomutt" "mutt" "lynx" "w3m" "elinks"
                   "bluetoothctl" "iwctl")))
    (add-to-list 'eshell-visual-commands cmd))
  (dolist (sub (if (boundp 'aweshell-visual-subcommands)
                   aweshell-visual-subcommands
                 '(("git" "log" "diff" "show")
                   ("got" "log" "diff" "tree" "blame")
                   ("systemctl" "status" "log"))))
    (add-to-list 'eshell-visual-subcommands sub)))

(use-package eshell
  :ensure nil
  :config
  (setq-default eshell-banner-message "Welcome to the Awesome Emacs Shell\n")
  (setq-default eshell-bad-command-tolerance (expt 2 64))
  (define-advice eshell (:around (orig-fn &optional arg) aweshell-redirect)
    (if (and (called-interactively-p 'any) (null arg))
        (aweshell/new)
      (funcall orig-fn arg)))
  (defalias 'eshell/cls   'eshell/clear-scrollback)
  (defalias 'eshell/clr   'eshell/clear-scrollback)
  (defalias 'eshell/where 'eshell/which)
  (defalias 'eshell/wh    'eshell/which)
  (defalias 'eshell/close 'eshell/exit)
  (defalias 'eshell/ex    'eshell/exit)
  (defalias 'eshell/open-file 'find-file)
  (defalias 'eshell/op        'find-file)
  (defalias 'eshell/buff 'switch-to-buffer)
  (defalias 'eshell/s2b  'switch-to-buffer)
  (defalias 'eshell/sb   'switch-to-buffer)
  (defalias 'eshell/esh  'aweshell/new)
  (defalias 'eshell/aweshell 'aweshell/new))

(defun shell--filter-env-vars (env-list vars)
  "Return copy of ENV-LIST removing entries matching any variable in VARS."
  (seq-remove (lambda (entry)
                (seq-some (lambda (var)
                            (or (string= entry var)
                                (string-prefix-p (concat var "=") entry)))
                          vars))
              env-list))

(defun shell/with-frame-process-environment (orig-fun &rest args)
  "Invoke ORIG-FUN with ARGS using per-frame isolated `process-environment'."
  (let* ((frame (selected-frame))
         (raw-tty (and (fboundp 'display-raw-tty-p) (display-raw-tty-p frame)))
         (env (copy-sequence process-environment))
         (process-environment
          (if raw-tty
              (let ((unset-vars '("DISPLAY" "WAYLAND_DISPLAY" "COLORTERM"
                                  "MICRO_TRUECOLOR" "TERM_PROGRAM"
                                  "KONSOLE_VERSION" "WT_SESSION"))
                    (set-vars '("RAW_TTY" "LC_RAW_TTY"
                                "UNIVERSAL_RAW_TTY" "FORCE_RAW_TTY")))
                (append '("RAW_TTY=1"
                          "LC_RAW_TTY=1"
                          "UNIVERSAL_RAW_TTY=1"
                          "FORCE_RAW_TTY=1")
                        unset-vars
                        (shell--filter-env-vars env (append unset-vars set-vars))))
            (let* ((unset-vars '("RAW_TTY" "LC_RAW_TTY"
                                 "UNIVERSAL_RAW_TTY" "FORCE_RAW_TTY"
                                 "NVIM_NOTTYFAST"))
                   (set-vars '("COLORTERM" "MICRO_TRUECOLOR"))
                   (frame-vars '("DISPLAY" "WAYLAND_DISPLAY" "TERM_PROGRAM"
                                 "KONSOLE_VERSION" "WT_SESSION"))
                   (filtered (shell--filter-env-vars env (append unset-vars set-vars)))
                   (extra nil))
              (dolist (var frame-vars)
                (let ((val (getenv var frame)))
                  (when (and (stringp val) (not (string= val "")))
                    (setq filtered (shell--filter-env-vars filtered (list var)))
                    (push (concat var "=" val) extra))))
              (append '("COLORTERM=truecolor" "MICRO_TRUECOLOR=1")
                      (nreverse extra)
                      unset-vars
                      filtered)))))
    (apply orig-fun args)))

(defun shell/disable-line-numbers ()
  "Disable line numbers unconditionally in terminal and REPL buffers."
  (when (fboundp 'display-line-numbers-mode)
    (display-line-numbers-mode -1))
  (setq-local display-line-numbers nil))

(defun shell/configure-eat-mode ()
  "Harden `eat-mode' buffer against visual corruption in terminal TUIs."
  (when (fboundp 'display-line-numbers-mode)
    (display-line-numbers-mode -1))
  (setq-local display-line-numbers nil)
  (setq-local scroll-margin 0)
  (setq-local scroll-conservatively 101)
  (setq-local scroll-step 1)
  (setq-local auto-window-vscroll nil)
  (setq-local tab-width 8)
  (setq-local indent-tabs-mode nil)
  (setq-local truncate-lines nil)
  (setq-local word-wrap nil)
  (setq-local line-spacing nil)
  (setq-local left-margin-width 0)
  (setq-local right-margin-width 0)
  (setq-local bidi-display-reordering nil)
  (setq-local bidi-paragraph-direction 'left-to-right)
  (auto-composition-mode -1)
  (when (fboundp 'hl-line-mode)
    (hl-line-mode -1))
  (when (fboundp 'whitespace-mode)
    (whitespace-mode -1))
  (when (fboundp 'electric-indent-local-mode)
    (electric-indent-local-mode -1))
  (when (bound-and-true-p evil-mode)
    (add-hook 'evil-insert-state-entry-hook #'eat-semi-char-mode nil t)
    (add-hook 'evil-normal-state-entry-hook #'eat-emacs-mode nil t)))

(defun shell/configure-eat-eshell-exec (&optional _proc)
  "Harden in-place `eat-eshell-mode' buffer against TUI rendering corruption."
  (setq-local line-spacing nil)
  (setq-local bidi-display-reordering nil)
  (setq-local bidi-paragraph-direction 'left-to-right)
  (auto-composition-mode -1)
  (when (fboundp 'hl-line-mode)
    (hl-line-mode -1)))

(dolist (hook '(vterm-mode-hook
                eshell-mode-hook
                term-mode-hook
                shell-mode-hook
                comint-mode-hook))
  (add-hook hook #'shell/disable-line-numbers))

(dolist (fn '(eat
              eat-exec
              eat-eshell-exec
              eat--eshell-exec-visual
              vterm
              term
              ansi-term
              shell
              eshell
              eshell-gather-process-output
              eshell-exec-visual
              aweshell/new
              aweshell-exec-visual
              aweshell/exec-in-term
              shell--run-terminal-command))
  (advice-add fn :around #'shell/with-frame-process-environment))

(provide 'feature-shell)
