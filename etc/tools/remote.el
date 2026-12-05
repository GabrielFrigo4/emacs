;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: TRAMP Remote Hosts (Vault SSH, FreeBSD Bhyve LX, Windows WSL)
;; ----------------------------------------------------------------

(defvar tramp-methods)
(defvar tramp-default-method)
(defvar tramp-verbose)
(defvar tramp-use-connection-share)
(defvar tramp-copy-size-limit)
(defvar tramp-histfile-override)
(defvar tramp-completion-reread-directory-timeout)
(defvar tramp-file-name-regexp)
(defvar remote-file-name-inhibit-locks)
(defvar remote-file-name-inhibit-cache)
(defvar remote-file-name-inhibit-auto-save-visited)
(defvar vc-ignore-dir-regexp)
(defvar recentf-exclude)

(declare-function shell--run-terminal-command "etc/tools/shell")
(declare-function shell/open-windows-terminal "etc/tools/shell")
(declare-function shell/open-wsl "etc/tools/shell")
(declare-function tramp-file-name-p "tramp")
(declare-function tramp-file-name-method "tramp")

(defvar tramp-ssh-controlmaster-options)
(defvar tramp-connection-timeout)
(defvar tramp-remote-path)
(defvar tramp-auto-save-directory)
(defvar tramp-use-scp-direct-remote-copying)
(defvar tramp-chunksize)
(defvar tramp-direct-async-process)
(defvar doom-modeline-env-version)

(defun remote--base-ssh-method ()
  "Return default TRAMP SSH method for the current operating system."
  (if (eq system-type 'windows-nt) "sshx" "ssh"))

(defun remote--controlmaster-options ()
  "Return OpenSSH ControlMaster option string for fast TRAMP multiplexing."
  (if (eq system-type 'windows-nt)
      "-o ControlMaster=no -o ConnectTimeout=10"
    (let ((cm-dir (expand-file-name
                   (format "tramp-%d" (user-uid))
                   (if (file-directory-p "/tmp") "/tmp" temporary-file-directory))))
      (unless (file-directory-p cm-dir)
        (make-directory cm-dir t)
        (ignore-errors (set-file-modes cm-dir #o700)))
      (format "-o ControlMaster=auto -o ControlPath=%s/%%%%C -o ControlPersist=10m -o ConnectTimeout=10"
              cm-dir))))

(defun remote/jupyter-tramp-fast-reject-a (orig-fn vec-or-filename)
  "Short-circuit `jupyter-tramp-file-name-p' ORIG-FN for non-Jupyter VEC-OR-FILENAME."
  (cond
   ((and (stringp vec-or-filename)
         (not (string-match-p "/jpys?:" vec-or-filename)))
    nil)
   ((and (fboundp 'tramp-file-name-p)
         (tramp-file-name-p vec-or-filename)
         (not (string-match-p "\\`jpys?\\'"
                              (or (tramp-file-name-method vec-or-filename) ""))))
    nil)
   (t (funcall orig-fn vec-or-filename))))

(defun remote--install-jupyter-tramp-guard ()
  "Attach fast-reject advice to `jupyter-tramp-file-name-p' when present."
  (when (and (fboundp 'jupyter-tramp-file-name-p)
             (not (advice-member-p #'remote/jupyter-tramp-fast-reject-a
                                   'jupyter-tramp-file-name-p)))
    (advice-add 'jupyter-tramp-file-name-p :around
                #'remote/jupyter-tramp-fast-reject-a)))

(with-eval-after-load 'tramp
  (let* ((base-var (if (boundp 'var-dir) var-dir (expand-file-name "var/" user-emacs-directory)))
         (tramp-autosave-dir (expand-file-name "cache/tramp-auto-save/" base-var)))
    (unless (file-directory-p tramp-autosave-dir)
      (ignore-errors (make-directory tramp-autosave-dir t)))
    (setq tramp-default-method (remote--base-ssh-method)
          tramp-verbose 1
          tramp-connection-timeout 15
          tramp-use-connection-share (not (eq system-type 'windows-nt))
          tramp-ssh-controlmaster-options (remote--controlmaster-options)
          tramp-copy-size-limit (* 1024 1024)
          tramp-use-scp-direct-remote-copying t
          tramp-histfile-override t
          tramp-completion-reread-directory-timeout 60
          tramp-auto-save-directory tramp-autosave-dir
          remote-file-name-inhibit-locks t
          remote-file-name-inhibit-cache 60
          remote-file-name-inhibit-auto-save-visited t)
    (when (eq system-type 'windows-nt)
      (setq tramp-chunksize 500))
    (when (boundp 'tramp-remote-path)
      (add-to-list 'tramp-remote-path 'tramp-own-remote-path))
    (when (and (not (eq system-type 'windows-nt))
               (fboundp 'connection-local-set-profile-variables)
               (fboundp 'connection-local-set-profiles))
      (connection-local-set-profile-variables
       'remote-direct-async-process
       '((tramp-direct-async-process . t)))
      (connection-local-set-profiles
       '(:application tramp :protocol "ssh")
       'remote-direct-async-process)))
  (remote--install-jupyter-tramp-guard)
  (when (and (boundp 'vc-ignore-dir-regexp)
             (stringp vc-ignore-dir-regexp)
             (boundp 'tramp-file-name-regexp)
             (stringp tramp-file-name-regexp)
             (not (string-match-p (regexp-quote tramp-file-name-regexp)
                                  vc-ignore-dir-regexp)))
    (setq vc-ignore-dir-regexp
          (format "\\(%s\\)\\|\\(%s\\)" vc-ignore-dir-regexp tramp-file-name-regexp)))
  (with-eval-after-load 'recentf
    (when (and (boundp 'recentf-exclude)
               (boundp 'tramp-file-name-regexp)
               (stringp tramp-file-name-regexp))
      (add-to-list 'recentf-exclude tramp-file-name-regexp))))

(add-hook 'elpaca-after-init-hook #'remote--install-jupyter-tramp-guard)

(defun remote--vault-dir ()
  "Resolve sovereign Vault directory from XDG/Unix/MSYS2 cascade or nil."
  (let* ((home (expand-file-name "~/"))
         (xdg-data (or (getenv "XDG_DATA_HOME") (expand-file-name "~/.local/share")))
         (xdg-cfg (or (getenv "XDG_CONFIG_HOME") (expand-file-name "~/.config")))
         (msys-root (or (getenv "MSYS2_ROOT") "C:/msys64"))
         (msys-home (expand-file-name (format "home/%s/.local/share/vault" (user-login-name)) msys-root))
         (candidates
          (delq nil
                (list (let ((v (getenv "VAULT_DIR")))
                        (and v (not (string-empty-p v)) (expand-file-name v)))
                      (expand-file-name "vault" xdg-data)
                      (expand-file-name "vault" xdg-cfg)
                      (expand-file-name ".vault" home)
                      (when (eq system-type 'windows-nt) msys-home)))))
    (seq-find #'file-directory-p candidates)))

(defun remote--expand-env-value (raw vault-dir)
  "Expand `${VAULT_DIR}' using VAULT-DIR and `${HOME}' tokens inside RAW."
  (let* ((home (directory-file-name (expand-file-name "~/")))
         (vdir (directory-file-name (or vault-dir (expand-file-name "~/.local/share/vault"))))
         (val (replace-regexp-in-string
               "\\${VAULT_DIR:-[^}]*}" vdir raw t t)))
    (setq val (replace-regexp-in-string "\\${VAULT_DIR}" vdir val t t))
    (setq val (replace-regexp-in-string "\\$VAULT_DIR\\b" vdir val t t))
    (setq val (replace-regexp-in-string "\\${HOME}" home val t t))
    (setq val (replace-regexp-in-string "\\$HOME\\b" home val t t))
    val))

(defun remote--parse-env-file (file &optional vault-dir)
  "Parse KEY=VALUE pairs from FILE using VAULT-DIR without executing shell."
  (when (and file (file-readable-p file))
    (let ((pairs nil))
      (with-temp-buffer
        (insert-file-contents file)
        (goto-char (point-min))
        (while (not (eobp))
          (let ((line (string-trim (buffer-substring-no-properties
                                    (line-beginning-position)
                                    (line-end-position)))))
            (when (and (not (string-empty-p line))
                       (not (string-prefix-p "#" line))
                       (string-match "\\`\\(?:export[ \t]+\\)?\\([A-Za-z_][A-Za-z0-9_]*\\)=\\(.*\\)\\'" line))
              (let* ((key (match-string 1 line))
                     (raw (string-trim (match-string 2 line)))
                     (unquoted (if (and (>= (length raw) 2)
                                        (or (and (string-prefix-p "\"" raw) (string-suffix-p "\"" raw))
                                            (and (string-prefix-p "'" raw) (string-suffix-p "'" raw))))
                                   (substring raw 1 -1)
                                 raw)))
                (push (cons key (remote--expand-env-value unquoted vault-dir)) pairs))))
          (forward-line 1)))
      (nreverse pairs))))

(defun remote--host-env-alist ()
  "Merge process environment hints and Vault `servers/hosts.env' entries."
  (let* ((vdir (remote--vault-dir))
         (hosts-file (when vdir (expand-file-name "servers/hosts.env" vdir))))
    (remote--parse-env-file hosts-file vdir)))

(defun remote--env-or-vault (name vault-alist &optional default)
  "Return env var NAME or fallback value from VAULT-ALIST or DEFAULT."
  (let ((env-val (getenv name)))
    (or (and env-val (not (string-empty-p env-val)) env-val)
        (let ((vault-val (cdr (assoc name vault-alist))))
          (and vault-val (not (string-empty-p vault-val)) vault-val))
        default)))

(defun remote--resolve-ssh-key (explicit-path key-name)
  "Locate EXPLICIT-PATH or Vault SSH key KEY-NAME and enforce 0600 on UNIX."
  (let* ((home (expand-file-name "~/"))
         (vdir (remote--vault-dir))
         (xdg-data (or (getenv "XDG_DATA_HOME") (expand-file-name "~/.local/share")))
         (xdg-cfg (or (getenv "XDG_CONFIG_HOME") (expand-file-name "~/.config")))
         (candidates
          (delq nil
                (list (and explicit-path (not (string-empty-p explicit-path))
                           (expand-file-name explicit-path))
                      (when vdir (expand-file-name (concat "keys/ssh/" key-name) vdir))
                      (when vdir (expand-file-name (concat "keys/" key-name) vdir))
                      (expand-file-name (concat "vault/keys/ssh/" key-name) xdg-data)
                      (expand-file-name (concat "vault/keys/ssh/" key-name) xdg-cfg)
                      (expand-file-name (concat ".vault/keys/ssh/" key-name) home))))
         (found (seq-find (lambda (p) (and (file-exists-p p) (file-regular-p p)))
                          candidates)))
    (when (and found (not (eq system-type 'windows-nt)))
      (let ((mode (file-modes found)))
        (when (and mode (/= (logand mode #o077) 0))
          (ignore-errors (set-file-modes found #o600)))))
    found))

(defun remote--wsl-distros ()
  "Return installed WSL distribution names on Windows, or nil."
  (when (and (eq system-type 'windows-nt)
             (executable-find "wsl.exe"))
    (with-temp-buffer
      (when (zerop (call-process "wsl.exe" nil t nil "-l" "-q"))
        (let* ((raw (replace-regexp-in-string "\0" "" (buffer-string)))
               (lines (split-string raw "[\r\n]+" t)))
          (delq nil
                (mapcar (lambda (s)
                          (let ((trimmed (string-trim s)))
                            (unless (string-empty-p trimmed) trimmed)))
                        lines)))))))

(defun remote--make-ssh-target (label slug host user &optional port workdir key-path key-name)
  "Build TRAMP entry with LABEL, SLUG, HOST, USER, PORT, WORKDIR, KEY-PATH, KEY-NAME."
  (cons (format "%s (%s@%s)" label user host)
        (list :kind 'ssh
              :slug slug
              :host host
              :user user
              :port (when (and (stringp port) (not (string-empty-p port))) port)
              :workdir (or workdir "")
              :key (remote--resolve-ssh-key key-path key-name))))

(defun remote/targets ()
  "Discover Vault cloud VPS, OS-specific local VMs, and Windows WSL targets."
  (let* ((vault-alist (remote--host-env-alist))
         (targets nil))
    (when-let* ((ip (remote--env-or-vault "PERSONAL_SERVER_IP" vault-alist))
                (user (remote--env-or-vault "PERSONAL_SERVER_USER" vault-alist "ubuntu")))
      (push (remote--make-ssh-target
             "[VPS] Personal" "personal" ip user
             (remote--env-or-vault "PERSONAL_SERVER_PORT" vault-alist)
             nil
             (remote--env-or-vault "PERSONAL_SERVER_KEY" vault-alist)
             "personal-server.key")
            targets))
    (when-let* ((ip (remote--env-or-vault "VENTURE_SERVER_IP" vault-alist))
                (user (remote--env-or-vault "VENTURE_SERVER_USER" vault-alist "ubuntu")))
      (push (remote--make-ssh-target
             "[VPS] Venture" "venture" ip user
             (remote--env-or-vault "VENTURE_SERVER_PORT" vault-alist)
             nil
             (remote--env-or-vault "VENTURE_SERVER_KEY" vault-alist)
             "venture-server.key")
            targets))
    (cond
     ((and (fboundp 'system-is-freebsd-p) (system-is-freebsd-p))
      (when-let* ((ip (or (remote--env-or-vault "BHYVE_VM_HOST" vault-alist)
                          (remote--env-or-vault "BHYVE_VM_IP" vault-alist)
                          (remote--env-or-vault "BHYVE_LINUX_IP" vault-alist)
                          (remote--env-or-vault "LINUX_HOST_IP" vault-alist)))
                  (user (or (remote--env-or-vault "BHYVE_VM_USER" vault-alist)
                            (remote--env-or-vault "BHYVE_LINUX_USER" vault-alist)
                            (remote--env-or-vault "LINUX_HOST_USER" vault-alist)
                            (user-login-name)))
                  (label (or (remote--env-or-vault "BHYVE_VM_LABEL" vault-alist)
                             "Linux")))
        (push (remote--make-ssh-target
               (if (string-prefix-p "[Bhyve]" label) label (format "[Bhyve] %s" label))
               "linux" ip user
               (or (remote--env-or-vault "BHYVE_VM_PORT" vault-alist)
                   (remote--env-or-vault "BHYVE_LINUX_PORT" vault-alist))
               (or (remote--env-or-vault "BHYVE_VM_WORKDIR" vault-alist)
                   (remote--env-or-vault "BHYVE_LINUX_WORKDIR" vault-alist))
               (or (remote--env-or-vault "BHYVE_VM_KEY" vault-alist)
                   (remote--env-or-vault "BHYVE_LINUX_KEY" vault-alist))
               "bhyve-linux.key")
              targets))
      (when-let* ((ip (remote--env-or-vault "FREEBSD_HOST_IP" vault-alist))
                  (user (remote--env-or-vault "FREEBSD_HOST_USER" vault-alist (user-login-name))))
        (push (remote--make-ssh-target
               "[Bhyve] FreeBSD" "freebsd" ip user
               (remote--env-or-vault "FREEBSD_HOST_PORT" vault-alist)
               (remote--env-or-vault "FREEBSD_HOST_WORKDIR" vault-alist)
               (remote--env-or-vault "FREEBSD_HOST_KEY" vault-alist)
               "freebsd-host.key")
              targets)))
     ((and (fboundp 'system-is-openbsd-p) (system-is-openbsd-p))
      (when-let* ((ip (or (remote--env-or-vault "VM_HOST_IP" vault-alist)
                          (remote--env-or-vault "LINUX_HOST_IP" vault-alist)))
                  (user (or (remote--env-or-vault "LINUX_HOST_USER" vault-alist)
                            (user-login-name))))
        (push (remote--make-ssh-target "[VMM] Linux" "linux" ip user nil nil nil "vmm-linux.key") targets)))
     ((and (fboundp 'system-is-netbsd-p) (system-is-netbsd-p))
      (when-let* ((ip (or (remote--env-or-vault "VM_HOST_IP" vault-alist)
                          (remote--env-or-vault "LINUX_HOST_IP" vault-alist)))
                  (user (or (remote--env-or-vault "LINUX_HOST_USER" vault-alist)
                            (user-login-name))))
        (push (remote--make-ssh-target "[NVMM] Linux" "linux" ip user nil nil nil "nvmm-linux.key") targets)))
     ((eq system-type 'gnu/linux)
      (when-let* ((ip (or (remote--env-or-vault "KVM_VM_HOST" vault-alist)
                          (remote--env-or-vault "KVM_VM_IP" vault-alist)
                          (remote--env-or-vault "LINUX_VM_IP" vault-alist)))
                  (user (or (remote--env-or-vault "KVM_VM_USER" vault-alist)
                            (remote--env-or-vault "LINUX_VM_USER" vault-alist)
                            (user-login-name)))
                  (label (or (remote--env-or-vault "KVM_VM_LABEL" vault-alist)
                             "Linux")))
        (push (remote--make-ssh-target
               (if (string-prefix-p "[VM]" label) label (format "[VM] %s" label))
               "linux" ip user
               (or (remote--env-or-vault "KVM_VM_PORT" vault-alist)
                   (remote--env-or-vault "LINUX_VM_PORT" vault-alist))
               (remote--env-or-vault "KVM_VM_WORKDIR" vault-alist)
               (remote--env-or-vault "KVM_VM_KEY" vault-alist)
               "kvm-vm.key")
              targets)))
     ((eq system-type 'windows-nt)
      (when-let* ((ip (remote--env-or-vault "HYPERV_HOST_IP" vault-alist))
                  (user (remote--env-or-vault "HYPERV_HOST_USER" vault-alist (user-login-name)))
                  (label (or (remote--env-or-vault "HYPERV_HOST_LABEL" vault-alist)
                             "VM")))
        (push (remote--make-ssh-target
               (if (string-prefix-p "[Hyper-V]" label) label (format "[Hyper-V] %s" label))
               "hyperv" ip user
               (remote--env-or-vault "HYPERV_HOST_PORT" vault-alist)
               (remote--env-or-vault "HYPERV_HOST_WORKDIR" vault-alist)
               (remote--env-or-vault "HYPERV_HOST_KEY" vault-alist)
               "hyperv-host.key")
              targets))
      (dolist (distro (remote--wsl-distros))
        (push (cons (format "[WSL] %s" distro)
                    (list :kind 'wsl :distro distro))
              targets))))
    (push (cons "Custom SSH..." (list :kind 'custom)) targets)
    (nreverse targets)))

(defun remote--register-tramp-key-method (slug &optional key)
  "Register alphanumeric TRAMP SSH method SLUG binding optional identity KEY."
  (let ((safe-slug (replace-regexp-in-string "[^A-Za-z0-9]" "" (or slug "")))
        (base-method (remote--base-ssh-method)))
    (require 'tramp)
    (if (string-empty-p safe-slug)
        base-method
      (let* ((base (copy-tree (or (assoc base-method tramp-methods)
                                  (assoc "ssh" tramp-methods))))
             (args (cadr (assoc 'tramp-login-args base)))
             (key-args (when (and key (file-exists-p key))
                         (list (list "-i" key)
                               '("-o" "IdentitiesOnly=yes"))))
             (perf-args (append (when (eq system-type 'windows-nt)
                                  '(("-o" "ControlMaster=no")))
                                '(("-o" "Compression=yes")
                                  ("-o" "ServerAliveInterval=30")
                                  ("-o" "ServerAliveCountMax=3")
                                  ("-o" "ConnectTimeout=10"))))
             (patched-args (append key-args perf-args args))
             (copy-entry (assoc 'tramp-copy-args base)))
        (setcar base safe-slug)
        (setf (cadr (assoc 'tramp-login-args base)) patched-args)
        (when copy-entry
          (let ((copy-prefix (append key-args
                                     (when (eq system-type 'windows-nt)
                                       '(("-o" "ControlMaster=no"))))))
            (when copy-prefix
              (setf (cadr copy-entry) (append copy-prefix (cadr copy-entry))))))
        (setq tramp-methods (cons base (assoc-delete-all safe-slug tramp-methods #'equal)))
        safe-slug))))

(defun remote/configure-remote-buffer ()
  "Optimize scrolling and modeline overhead in remote TRAMP buffers."
  (when (and default-directory (file-remote-p default-directory))
    (setq-local doom-modeline-env-version nil
                auto-window-vscroll nil
                scroll-margin 0)))

(add-hook 'find-file-hook #'remote/configure-remote-buffer)
(add-hook 'dired-mode-hook #'remote/configure-remote-buffer)

(defun remote--tramp-path (method user host &optional workdir port)
  "Build canonical TRAMP file name from METHOD, USER, HOST, WORKDIR, and PORT."
  (let ((local (if (or (null workdir) (string-empty-p workdir) (string= workdir "~"))
                   ""
                 workdir))
        (port-part (if (and (stringp port) (not (string-empty-p port)))
                       (concat "#" port)
                     "")))
    (format "/%s:%s@%s%s:%s" method user host port-part local)))

(defun remote--open-ssh (spec terminal-p)
  "Open TRAMP path (or SSH terminal when TERMINAL-P is non-nil) for SPEC."
  (let* ((host (plist-get spec :host))
         (user (plist-get spec :user))
         (port (plist-get spec :port))
         (key (plist-get spec :key))
         (slug (or (plist-get spec :slug) "remote"))
         (workdir (plist-get spec :workdir)))
    (if terminal-p
        (let* ((port-flag (if (and (stringp port) (not (string-empty-p port)))
                              (format " -p %s" (shell-quote-argument port))
                            ""))
               (cmd (if (and key (file-exists-p key))
                        (format "ssh%s -i %s %s@%s"
                                port-flag
                                (shell-quote-argument key)
                                (shell-quote-argument user)
                                (shell-quote-argument host))
                      (format "ssh%s %s@%s"
                              port-flag
                              (shell-quote-argument user)
                              (shell-quote-argument host)))))
          (if (fboundp 'shell--run-terminal-command)
              (shell--run-terminal-command cmd (format "*ssh-%s*" host))
            (async-shell-command cmd)))
      (let* ((method (remote--register-tramp-key-method slug key))
             (tramp-path (remote--tramp-path method user host workdir port)))
        (find-file tramp-path)))))

(defun remote--open-wsl (spec terminal-p)
  "Open WSL distro from SPEC via TRAMP or terminal when TERMINAL-P is non-nil."
  (let ((distro (plist-get spec :distro)))
    (if terminal-p
        (let ((wsl (executable-find "wsl.exe")))
          (if-let* ((wt (executable-find "wt.exe")))
              (start-process "wt-wsl" nil wt wsl "-d" distro)
            (when (fboundp 'shell/open-wsl)
              (shell/open-wsl))))
      (let* ((unc-modern (format "//wsl.localhost/%s/" distro))
             (unc-legacy (format "//wsl$/%s/" distro))
             (target (if (file-directory-p unc-modern) unc-modern unc-legacy)))
        (find-file target)))))

;;;###autoload
(defun remote/connect (&optional arg)
  "Connect to configured Vault VPS, OS-specific local VMs, or Windows WSL.
By default opens remote files via TRAMP (`dired'/`find-file').
With prefix ARG, opens an interactive terminal session instead."
  (interactive "P")
  (let* ((targets (remote/targets))
         (choice (completing-read "Remote (TRAMP): " (mapcar #'car targets) nil t))
         (spec (cdr (assoc choice targets))))
    (pcase (plist-get spec :kind)
      ('ssh (remote--open-ssh spec arg))
      ('wsl (remote--open-wsl spec arg))
      ('custom
       (let ((target (read-string "SSH (user@host): ")))
         (when (not (string-empty-p target))
           (if arg
               (if (fboundp 'shell--run-terminal-command)
                   (shell--run-terminal-command
                    (format "ssh %s" (shell-quote-argument target))
                    (format "*ssh-%s*" target))
                 (async-shell-command (format "ssh %s" target)))
             (find-file (format "/%s:%s:" (remote--base-ssh-method) target)))))))))

(provide 'feature-remote)
