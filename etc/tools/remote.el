;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: TRAMP Remote Hosts (Vault SSH, Multi-OS VMs, Jails/Containers, WSL)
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
(declare-function tramp-tramp-file-p "tramp")
(declare-function tramp-dissect-file-name "tramp")
(declare-function tramp-get-connection-property "tramp-cache")
(declare-function tramp-set-connection-property "tramp-cache")
(declare-function tramp-send-command-and-check "tramp-sh")
(defvar dired-actual-switches)
(defvar dired-use-ls-dired)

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
      (dolist (dir '("/opt/homebrew/bin" "/usr/pkg/bin" "/usr/local/bin"))
        (add-to-list 'tramp-remote-path dir))
      (add-to-list 'tramp-remote-path 'tramp-own-remote-path))
    (when (and (not (eq system-type 'windows-nt))
               (fboundp 'connection-local-set-profile-variables)
               (fboundp 'connection-local-set-profiles))
      (connection-local-set-profile-variables
       'remote-direct-async-process
       '((tramp-direct-async-process . t)))
      (connection-local-set-profiles
       '(:application tramp :protocol "ssh")
       'remote-direct-async-process)
      (connection-local-set-profile-variables
       'remote-portable-dired
       '((dired-listing-switches . "-alh")
         (dired-use-ls-dired . nil)))
      (connection-local-set-profiles
       '(:application tramp)
       'remote-portable-dired)))
  (remote--register-container-tramp-methods)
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

(defun remote/dired-sync-remote-switches ()
  "Use `--group-directories-first' on remote GNU `ls', falling back to `-alh' on BSD/BusyBox."
  (when (and (file-remote-p default-directory)
             (fboundp 'tramp-tramp-file-p)
             (tramp-tramp-file-p default-directory)
             (fboundp 'tramp-dissect-file-name)
             (fboundp 'tramp-get-connection-property)
             (fboundp 'tramp-set-connection-property)
             (fboundp 'tramp-send-command-and-check))
    (let* ((vec (tramp-dissect-file-name default-directory))
           (cached (tramp-get-connection-property vec "remote-gnu-ls-group-dirs" 'unset))
           (gnu-ls-p (if (eq cached 'unset)
                         (let ((ok (ignore-errors
                                     (tramp-send-command-and-check
                                      vec "ls --group-directories-first -d ."))))
                           (tramp-set-connection-property
                            vec "remote-gnu-ls-group-dirs" (if ok t nil))
                           ok)
                       cached)))
      (setq-local dired-use-ls-dired (if gnu-ls-p t nil))
      (setq-local dired-actual-switches
                  (if gnu-ls-p "-alh --group-directories-first" "-alh")))))

(with-eval-after-load 'dired
  (add-hook 'dired-before-readin-hook #'remote/dired-sync-remote-switches))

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

(defvar remote-bastille-jails-dir "/usr/local/bastille/jails"
  "Directory containing FreeBSD BastilleBSD jail instances.")

(defvar remote-linuxulator-jails-dir "/compat/linux-jails"
  "Directory containing FreeBSD Linuxulator (Devuan/Artix OpenRC, Alpine) jail instances.")

(defun remote--vm-state-dir ()
  "Return directory storing per-instance VM state files (`*.env')."
  (let ((xdg-state (or (getenv "XDG_STATE_HOME")
                       (expand-file-name "~/.local/state"))))
    (expand-file-name "shell/vms" xdg-state)))

(defun remote--host-hypervisor-tag ()
  "Return human-readable local hypervisor tag for the current host OS."
  (cond
   ((and (fboundp 'system-is-freebsd-p) (system-is-freebsd-p)) "Bhyve")
   ((and (fboundp 'system-is-openbsd-p) (system-is-openbsd-p)) "VMM")
   ((and (fboundp 'system-is-netbsd-p) (system-is-netbsd-p)) "NVMM")
   ((and (fboundp 'system-is-illumos-p) (system-is-illumos-p)) "Bhyve")
   ((eq system-type 'gnu/linux) "KVM")
   ((eq system-type 'darwin) "QEMU")
   ((eq system-type 'windows-nt) "Hyper-V")
   (t "VM")))

(defun remote--backend-tag (backend)
  "Format VM BACKEND identifier into a display tag."
  (pcase (downcase (or backend ""))
    ("bhyve" "Bhyve")
    ("kvm" "KVM")
    ("libvirt" "KVM")
    ("vmm" "VMM")
    ("nvmm" "NVMM")
    ("qemu" "QEMU")
    ("hyperv" "Hyper-V")
    ("" (remote--host-hypervisor-tag))
    (_ (capitalize backend))))

(defun remote--guest-os-label (guest-id)
  "Map short GUEST-ID (`lx', `fb', `ob', `nb', `il') to a readable OS name."
  (pcase (downcase (or guest-id ""))
    ("lx" "Linux")
    ("fb" "FreeBSD")
    ("ob" "OpenBSD")
    ("nb" "NetBSD")
    ("il" "illumos")
    (_ "")))

(defun remote--elevate-tramp-method ()
  "Return preferred local privilege-escalation TRAMP method (`doas' or `sudo')."
  (if (executable-find "doas") "doas" "sudo"))

(defun remote--read-first-line (file)
  "Return trimmed first line of FILE, or nil if unreadable/empty."
  (when (and file (file-readable-p file))
    (with-temp-buffer
      (insert-file-contents file)
      (let ((line (string-trim (buffer-substring-no-properties
                                (point-min)
                                (save-excursion (goto-char (point-min))
                                                (line-end-position))))))
        (unless (string-empty-p line) line)))))

(defun remote--state-vm-targets ()
  "Discover dynamic local VMs registered in `~/.local/state/shell/vms/*.env'."
  (let ((dir (remote--vm-state-dir))
        (found nil))
    (when (file-directory-p dir)
      (dolist (file (sort (directory-files dir t "\\.env\\'") #'string<))
        (let* ((alist (remote--parse-env-file file))
               (ip (cdr (assoc "VM_IP" alist)))
               (user (or (cdr (assoc "VM_USER" alist)) (user-login-name)))
               (name (or (cdr (assoc "VM_NAME" alist))
                         (file-name-sans-extension (file-name-nondirectory file))))
               (guest (cdr (assoc "VM_GUEST_ID" alist)))
               (port (cdr (assoc "VM_SSH_PORT" alist)))
               (backend (remote--backend-tag (cdr (assoc "VM_BACKEND" alist))))
               (guest-label (remote--guest-os-label guest))
               (title (if (and (not (string-empty-p guest-label))
                               (not (string= (downcase name) (downcase guest-label))))
                          (format "[%s] %s (%s)" backend name guest-label)
                        (format "[%s] %s" backend (if (string-empty-p name) guest-label name))))
               (slug (format "vm%s" (replace-regexp-in-string "[^A-Za-z0-9]" "" (downcase name)))))
          (when (and ip (not (string-empty-p ip)))
            (push (remote--make-ssh-target
                   title slug ip user
                   (unless (or (null port) (string= port "22")) port)
                   nil nil (format "%s.key" (downcase name)))
                  found)))))
    (nreverse found)))

(defun remote--freebsd-jls-entries ()
  "Return running FreeBSD jails as `(NAME IP PATH)' triples via `jls'."
  (when (executable-find "jls")
    (with-temp-buffer
      (when (zerop (call-process "jls" nil t nil "name" "ip4.addr" "path"))
        (let ((entries nil))
          (dolist (line (split-string (buffer-string) "[\r\n]+" t))
            (let* ((parts (split-string (string-trim line) "[ \t]+" t))
                   (name (nth 0 parts))
                   (ip (nth 1 parts))
                   (jpath (nth 2 parts)))
              (when (and name jpath (not (string= name "name")))
                (push (list name
                            (unless (or (null ip) (string= ip "-") (string-empty-p ip)) ip)
                            jpath)
                      entries))))
          (nreverse entries))))))

(defun remote--freebsd-zfs-bastille-entries ()
  "Return Bastille jails `(NAME . MOUNTPOINT)' from `zfs list' (works without root)."
  (when (executable-find "zfs")
    (with-temp-buffer
      (when (zerop (call-process "zfs" nil t nil "list" "-H" "-o" "name,mountpoint"))
        (let ((entries nil))
          (dolist (line (split-string (buffer-string) "[\r\n]+" t))
            (let* ((parts (split-string line "\t"))
                   (ds (nth 0 parts))
                   (mp (nth 1 parts)))
              (when (and ds mp
                         (string-match "/bastille/jails/\\([^/]+\\)\\'" ds))
                (push (cons (match-string 1 ds) mp) entries))))
          (nreverse entries))))))

(defun remote--bastille-jail-ip (jail-dir)
  "Extract `ip4.addr' from Bastille `jail.conf' inside JAIL-DIR when readable."
  (let ((conf (expand-file-name "jail.conf" jail-dir)))
    (when (file-readable-p conf)
      (with-temp-buffer
        (insert-file-contents conf)
        (goto-char (point-min))
        (when (re-search-forward "ip4\\.addr[ \t]*=[ \t]*\\([0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+\\)" nil t)
          (match-string 1))))))

(defun remote--freebsd-jail-targets ()
  "Discover FreeBSD Bastille (`fbc') and Linuxulator (`lxc') jails without root."
  (let ((bastille-map (make-hash-table :test 'equal))
        (linux-map (make-hash-table :test 'equal))
        (found nil))
    (dolist (entry (remote--freebsd-jls-entries))
      (let* ((name (nth 0 entry))
             (ip (nth 1 entry))
             (jpath (nth 2 entry)))
        (cond
         ((and (stringp remote-linuxulator-jails-dir)
               (string-prefix-p (file-name-as-directory remote-linuxulator-jails-dir) jpath))
          (puthash name (list :ip ip :root jpath) linux-map))
         ((or (and (stringp remote-bastille-jails-dir)
                   (string-prefix-p (file-name-as-directory remote-bastille-jails-dir) jpath))
              (string-match-p "/bastille/jails/" jpath))
          (puthash name (list :ip ip :root jpath) bastille-map)))))
    (dolist (pair (remote--freebsd-zfs-bastille-entries))
      (let* ((name (car pair))
             (mp (cdr pair))
             (root-dir (expand-file-name "root" mp)))
        (unless (gethash name bastille-map)
          (puthash name (list :ip (remote--bastille-jail-ip mp) :root root-dir) bastille-map))))
    (when (and (stringp remote-bastille-jails-dir)
               (file-directory-p remote-bastille-jails-dir)
               (file-readable-p remote-bastille-jails-dir))
      (dolist (name (ignore-errors (directory-files remote-bastille-jails-dir nil "\\`[^.]")))
        (let* ((jdir (expand-file-name name remote-bastille-jails-dir))
               (root-dir (expand-file-name "root" jdir)))
          (when (and (file-directory-p jdir) (not (gethash name bastille-map)))
            (puthash name (list :ip (remote--bastille-jail-ip jdir) :root root-dir) bastille-map)))))
    (when (and (stringp remote-linuxulator-jails-dir)
               (file-directory-p remote-linuxulator-jails-dir)
               (file-readable-p remote-linuxulator-jails-dir))
      (dolist (name (ignore-errors (directory-files remote-linuxulator-jails-dir nil "\\`[^.]")))
        (let* ((jdir (expand-file-name name remote-linuxulator-jails-dir))
               (root-dir (if (file-directory-p (expand-file-name "root" jdir))
                             (expand-file-name "root" jdir)
                           jdir))
               (ip (remote--read-first-line (expand-file-name ".lxc-ip" jdir))))
          (when (and (file-directory-p jdir)
                     (or ip
                         (file-directory-p (expand-file-name "etc" jdir))
                         (file-directory-p (expand-file-name "etc" root-dir))
                         (gethash name linux-map)))
            (let ((existing (gethash name linux-map)))
              (puthash name (list :ip (or (plist-get existing :ip) ip)
                                  :root (or (plist-get existing :root) root-dir))
                       linux-map))))))
    (let ((bnames nil)
          (lnames nil))
      (maphash (lambda (k _v) (push k bnames)) bastille-map)
      (maphash (lambda (k _v) (push k lnames)) linux-map)
      (dolist (name (sort bnames #'string<))
        (let* ((info (gethash name bastille-map))
               (ip (plist-get info :ip))
               (root-dir (plist-get info :root)))
          (push (cons (if ip
                          (format "[Jail/FreeBSD] %s (root@%s)" name ip)
                        (format "[Jail/FreeBSD] %s (root)" name))
                      (list :kind 'container
                            :engine 'bastille
                            :name name
                            :ip ip
                            :root root-dir
                            :cmd (format "fbc -n %s" (shell-quote-argument name))))
                found)))
      (dolist (name (sort lnames #'string<))
        (let* ((info (gethash name linux-map))
               (ip (plist-get info :ip))
               (root-dir (plist-get info :root)))
          (push (cons (if ip
                          (format "[Jail/Linuxulator] %s (root@%s)" name ip)
                        (format "[Jail/Linuxulator] %s (root)" name))
                      (list :kind 'container
                            :engine 'linuxulator
                            :name name
                            :ip ip
                            :root root-dir
                            :cmd (format "lxc -n %s" (shell-quote-argument name))))
                found))))
    (nreverse found)))

(defun remote--incus-targets ()
  "Discover Linux Incus containers (`lxc') when `incus' is installed."
  (when (and (eq system-type 'gnu/linux)
             (executable-find "incus"))
    (with-temp-buffer
      (when (zerop (call-process "incus" nil t nil "list" "--format" "csv" "-c" "ns"))
        (let ((found nil))
          (dolist (line (split-string (buffer-string) "[
]+" t))
            (let* ((parts (split-string line ","))
                   (name (string-trim (or (car parts) "")))
                   (state (string-trim (or (cadr parts) ""))))
              (unless (string-empty-p name)
                (push (cons (if (string-empty-p state)
                                (format "[Incus] %s" name)
                              (format "[Incus] %s (%s)" name state))
                            (list :kind 'incus
                                  :name name
                                  :cmd (format "incus exec %s -- sh -l" (shell-quote-argument name))))
                      found))))
          (nreverse found))))))

(defun remote--illumos-zone-targets ()
  "Discover non-global illumos zones (`ixc' / `lxc') when `zoneadm' is present."
  (when (and (fboundp 'system-is-illumos-p)
             (system-is-illumos-p)
             (executable-find "zoneadm"))
    (with-temp-buffer
      (when (zerop (call-process "zoneadm" nil t nil "list" "-cp"))
        (let ((found nil))
          (dolist (line (split-string (buffer-string) "[
]+" t))
            (let* ((parts (split-string line ":"))
                   (name (nth 1 parts))
                   (state (nth 2 parts))
                   (zpath (nth 3 parts))
                   (brand (or (nth 5 parts) "zone"))
                   (vm-p (member brand '("bhyve" "kvm")))
                   (tag (cond
                         ((string= brand "lx") "Zone/LX-Linux")
                         (vm-p (format "VM/%s" brand))
                         (t "Zone/illumos"))))
              (when (and name (not (string= name "global")) (not (string-empty-p name)))
                (push (cons (format "[%s] %s (%s)" tag name (or state "unknown"))
                            (list :kind (if vm-p 'vm 'container)
                                  :engine 'zone
                                  :brand brand
                                  :name name
                                  :root (when (and zpath (not (string-empty-p zpath)))
                                          (expand-file-name "root" zpath))
                                  :cmd (format "%s zlogin %s"
                                               (remote--elevate-tramp-method)
                                               (shell-quote-argument name))))
                      found))))
          (nreverse found))))))

(defun remote--wsl-distros ()
  "Return installed WSL distribution names on Windows, or nil."
  (when (and (eq system-type 'windows-nt)
             (executable-find "wsl.exe"))
    (with-temp-buffer
      (when (zerop (call-process "wsl.exe" nil t nil "-l" "-q"))
        (let* ((raw (replace-regexp-in-string "\0" "" (buffer-string)))
               (lines (split-string raw "[
]+" t)))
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

(defun remote--ssh-endpoint-key (entry)
  "Return deduplication key `(HOST USER PORT)' for an SSH target ENTRY, or nil."
  (let ((spec (cdr entry)))
    (when (eq (plist-get spec :kind) 'ssh)
      (list (plist-get spec :host)
            (plist-get spec :user)
            (or (plist-get spec :port) "22")))))

(defun remote--append-unique (targets entries seen)
  "Append ENTRIES to TARGETS skipping SSH endpoints already present in SEEN."
  (dolist (entry entries)
    (let ((ep (remote--ssh-endpoint-key entry)))
      (unless (and ep (gethash ep seen))
        (when ep (puthash ep t seen))
        (push entry targets))))
  targets)

(defun remote/targets ()
  "Discover Vault VPS, dynamic multi-OS VMs, local Jails/Containers, and WSL."
  (let* ((vault-alist (remote--host-env-alist))
         (hv-tag (remote--host-hypervisor-tag))
         (seen (make-hash-table :test 'equal))
         (targets nil))
    (when-let* ((ip (remote--env-or-vault "PERSONAL_SERVER_IP" vault-alist))
                (user (remote--env-or-vault "PERSONAL_SERVER_USER" vault-alist "ubuntu")))
      (setq targets
            (remote--append-unique
             targets
             (list (remote--make-ssh-target
                    "[VPS] Personal" "personal" ip user
                    (remote--env-or-vault "PERSONAL_SERVER_PORT" vault-alist)
                    nil
                    (remote--env-or-vault "PERSONAL_SERVER_KEY" vault-alist)
                    "personal-server.key"))
             seen)))
    (when-let* ((ip (remote--env-or-vault "VENTURE_SERVER_IP" vault-alist))
                (user (remote--env-or-vault "VENTURE_SERVER_USER" vault-alist "ubuntu")))
      (setq targets
            (remote--append-unique
             targets
             (list (remote--make-ssh-target
                    "[VPS] Venture" "venture" ip user
                    (remote--env-or-vault "VENTURE_SERVER_PORT" vault-alist)
                    nil
                    (remote--env-or-vault "VENTURE_SERVER_KEY" vault-alist)
                    "venture-server.key"))
             seen)))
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
        (setq targets
              (remote--append-unique
               targets
               (list (remote--make-ssh-target
                      (if (string-prefix-p "[Bhyve]" label) label (format "[Bhyve] %s" label))
                      "linux" ip user
                      (or (remote--env-or-vault "BHYVE_VM_PORT" vault-alist)
                          (remote--env-or-vault "BHYVE_LINUX_PORT" vault-alist))
                      (or (remote--env-or-vault "BHYVE_VM_WORKDIR" vault-alist)
                          (remote--env-or-vault "BHYVE_LINUX_WORKDIR" vault-alist))
                      (or (remote--env-or-vault "BHYVE_VM_KEY" vault-alist)
                          (remote--env-or-vault "BHYVE_LINUX_KEY" vault-alist))
                      "bhyve-linux.key"))
               seen))))
     ((and (fboundp 'system-is-openbsd-p) (system-is-openbsd-p))
      (when-let* ((ip (or (remote--env-or-vault "VM_HOST_IP" vault-alist)
                          (remote--env-or-vault "LINUX_HOST_IP" vault-alist)))
                  (user (or (remote--env-or-vault "LINUX_HOST_USER" vault-alist)
                            (user-login-name))))
        (setq targets
              (remote--append-unique
               targets
               (list (remote--make-ssh-target "[VMM] Linux" "linux" ip user nil nil nil "vmm-linux.key"))
               seen))))
     ((and (fboundp 'system-is-netbsd-p) (system-is-netbsd-p))
      (when-let* ((ip (or (remote--env-or-vault "VM_HOST_IP" vault-alist)
                          (remote--env-or-vault "LINUX_HOST_IP" vault-alist)))
                  (user (or (remote--env-or-vault "LINUX_HOST_USER" vault-alist)
                            (user-login-name))))
        (setq targets
              (remote--append-unique
               targets
               (list (remote--make-ssh-target "[NVMM] Linux" "linux" ip user nil nil nil "nvmm-linux.key"))
               seen))))
     ((eq system-type 'gnu/linux)
      (when-let* ((ip (or (remote--env-or-vault "KVM_VM_HOST" vault-alist)
                          (remote--env-or-vault "KVM_VM_IP" vault-alist)
                          (remote--env-or-vault "LINUX_VM_IP" vault-alist)))
                  (user (or (remote--env-or-vault "KVM_VM_USER" vault-alist)
                            (remote--env-or-vault "LINUX_VM_USER" vault-alist)
                            (user-login-name)))
                  (label (or (remote--env-or-vault "KVM_VM_LABEL" vault-alist)
                             "Linux")))
        (setq targets
              (remote--append-unique
               targets
               (list (remote--make-ssh-target
                      (if (string-prefix-p "[VM]" label) label (format "[VM] %s" label))
                      "linux" ip user
                      (or (remote--env-or-vault "KVM_VM_PORT" vault-alist)
                          (remote--env-or-vault "LINUX_VM_PORT" vault-alist))
                      (remote--env-or-vault "KVM_VM_WORKDIR" vault-alist)
                      (remote--env-or-vault "KVM_VM_KEY" vault-alist)
                      "kvm-vm.key"))
               seen))))
     ((eq system-type 'windows-nt)
      (when-let* ((ip (remote--env-or-vault "HYPERV_HOST_IP" vault-alist))
                  (user (remote--env-or-vault "HYPERV_HOST_USER" vault-alist (user-login-name)))
                  (label (or (remote--env-or-vault "HYPERV_HOST_LABEL" vault-alist)
                             "VM")))
        (setq targets
              (remote--append-unique
               targets
               (list (remote--make-ssh-target
                      (if (string-prefix-p "[Hyper-V]" label) label (format "[Hyper-V] %s" label))
                      "hyperv" ip user
                      (remote--env-or-vault "HYPERV_HOST_PORT" vault-alist)
                      (remote--env-or-vault "HYPERV_HOST_WORKDIR" vault-alist)
                      (remote--env-or-vault "HYPERV_HOST_KEY" vault-alist)
                      "hyperv-host.key"))
               seen)))))
    (dolist (spec '(("FREEBSD_HOST_IP" "FREEBSD_HOST_USER" "FREEBSD_HOST_PORT" "FREEBSD_HOST_WORKDIR" "FREEBSD_HOST_KEY" "FreeBSD" "freebsd" "freebsd-host.key")
                    ("OPENBSD_HOST_IP" "OPENBSD_HOST_USER" "OPENBSD_HOST_PORT" "OPENBSD_HOST_WORKDIR" "OPENBSD_HOST_KEY" "OpenBSD" "openbsd" "openbsd-host.key")
                    ("NETBSD_HOST_IP"  "NETBSD_HOST_USER"  "NETBSD_HOST_PORT"  "NETBSD_HOST_WORKDIR"  "NETBSD_HOST_KEY"  "NetBSD"  "netbsd"  "netbsd-host.key")
                    ("ILLUMOS_HOST_IP" "ILLUMOS_HOST_USER" "ILLUMOS_HOST_PORT" "ILLUMOS_HOST_WORKDIR" "ILLUMOS_HOST_KEY" "illumos" "illumos" "illumos-host.key")))
      (when-let* ((ip (remote--env-or-vault (nth 0 spec) vault-alist))
                  (user (remote--env-or-vault (nth 1 spec) vault-alist (user-login-name))))
        (setq targets
              (remote--append-unique
               targets
               (list (remote--make-ssh-target
                      (format "[%s] %s" hv-tag (nth 5 spec))
                      (nth 6 spec) ip user
                      (remote--env-or-vault (nth 2 spec) vault-alist)
                      (remote--env-or-vault (nth 3 spec) vault-alist)
                      (remote--env-or-vault (nth 4 spec) vault-alist)
                      (nth 7 spec)))
               seen))))
    (setq targets (remote--append-unique targets (remote--state-vm-targets) seen))
    (cond
     ((and (fboundp 'system-is-freebsd-p) (system-is-freebsd-p))
      (setq targets (remote--append-unique targets (remote--freebsd-jail-targets) seen)))
     ((eq system-type 'gnu/linux)
      (setq targets (remote--append-unique targets (remote--incus-targets) seen)))
     ((and (fboundp 'system-is-illumos-p) (system-is-illumos-p))
      (setq targets (remote--append-unique targets (remote--illumos-zone-targets) seen)))
     ((eq system-type 'windows-nt)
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

(defun remote--register-container-tramp-methods ()
  "Register in-namespace TRAMP methods (`jexec', `zlogin', `incus') when absent."
  (require 'tramp)
  (ignore-errors (require 'tramp-container))
  (dolist (entry
           '(("jexec"
              (tramp-login-program "jexec")
              (tramp-login-args (("%h") ("/bin/sh")))
              (tramp-remote-shell "/bin/sh")
              (tramp-remote-shell-args ("-c")))
             ("zlogin"
              (tramp-login-program "zlogin")
              (tramp-login-args (("%h") ("/bin/sh")))
              (tramp-remote-shell "/bin/sh")
              (tramp-remote-shell-args ("-c")))
             ("incus"
              (tramp-login-program "incus")
              (tramp-login-args (("exec") ("%h") ("--") ("/bin/sh")))
              (tramp-remote-shell "/bin/sh")
              (tramp-remote-shell-args ("-c")))))
    (unless (assoc (car entry) tramp-methods)
      (push entry tramp-methods))))

(defun remote--freebsd-jail-running-p (name)
  "Return non-nil when FreeBSD jail NAME is currently active in `jls'."
  (and (executable-find "jls")
       (zerop (call-process "jls" nil nil nil "-j" name))))

(defun remote--container-tramp-path (spec)
  "Build in-namespace TRAMP path for local jail/zone SPEC."
  (let ((engine (plist-get spec :engine))
        (name (plist-get spec :name))
        (root (plist-get spec :root))
        (elev (remote--elevate-tramp-method)))
    (cond
     ((and (memq engine '(bastille linuxulator))
           (stringp name) (not (string-empty-p name)))
      (format "/%s:root@localhost|jexec:%s:/root/" elev name))
     ((and (eq engine 'zone)
           (stringp name) (not (string-empty-p name)))
      (format "/%s:root@localhost|zlogin:%s:/root/" elev name))
     ((and (stringp root) (not (string-empty-p root)))
      (format "/%s::%s/" elev (directory-file-name root))))))

(defun remote--open-container (spec terminal-p)
  "Open local Jail/Zone from SPEC via in-namespace TRAMP or interactive shell."
  (let ((engine (plist-get spec :engine))
        (name (plist-get spec :name))
        (cmd (plist-get spec :cmd)))
    (if terminal-p
        (if (fboundp 'shell--run-terminal-command)
            (shell--run-terminal-command cmd (format "*ct-%s*" name))
          (async-shell-command cmd))
      (remote--register-container-tramp-methods)
      (when (and (memq engine '(bastille linuxulator))
                 (not (remote--freebsd-jail-running-p name)))
        (user-error "Jail '%s' is stopped. Start it with '%s --start' or use C-u C-c o c"
                    name (if (eq engine 'bastille)
                             (format "fbc -n %s" name)
                           (format "lxc -n %s" name))))
      (if-let* ((tpath (remote--container-tramp-path spec)))
          (find-file tpath)
        (if (fboundp 'shell--run-terminal-command)
            (shell--run-terminal-command cmd (format "*ct-%s*" name))
          (async-shell-command cmd))))))

(defun remote--open-incus (spec terminal-p)
  "Open Linux Incus container from SPEC via TRAMP or interactive shell."
  (let ((name (plist-get spec :name))
        (cmd (plist-get spec :cmd)))
    (if terminal-p
        (if (fboundp 'shell--run-terminal-command)
            (shell--run-terminal-command cmd (format "*incus-%s*" name))
          (async-shell-command cmd))
      (remote--register-container-tramp-methods)
      (if (assoc "incus" tramp-methods)
          (find-file (format "/incus:%s:/root/" name))
        (if (fboundp 'shell--run-terminal-command)
            (shell--run-terminal-command cmd (format "*incus-%s*" name))
          (async-shell-command cmd))))))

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

(defvar remote--async-cache nil
  "Cached list of discovered remote targets from `remote/refresh-async'.")

(defun remote/refresh-async (&optional callback)
  "Probe local virtualization/container backends asynchronously and run CALLBACK."
  (let* ((cmds (delq nil
                     (list (when (executable-find "jls") (list "jls" "name" "ip4.addr" "path"))
                           (when (executable-find "incus") (list "incus" "list" "--format" "csv" "-c" "ns"))
                           (when (executable-find "zoneadm") (list "zoneadm" "list" "-cp"))
                           (when (executable-find "wsl.exe") (list "wsl.exe" "-l" "-q")))))
         (pending (length cmds))
         (results nil))
    (if (zerop pending)
        (progn
          (setq remote--async-cache (remote/targets))
          (when callback (funcall callback remote--async-cache)))
      (dolist (cmd cmds)
        (let ((buf (generate-new-buffer (format " *remote-probe-%s*" (car cmd)))))
          (make-process
           :name (format "remote-probe-%s" (car cmd))
           :buffer buf
           :command cmd
           :noquery t
           :sentinel
           (lambda (proc _ev)
             (when (memq (process-status proc) '(exit signal))
               (when (buffer-live-p buf) (kill-buffer buf))
               (setq pending (1- pending))
               (when (zerop pending)
                 (setq remote--async-cache (remote/targets))
                 (when callback (funcall callback remote--async-cache)))))))))))

(unless noninteractive
  (run-with-idle-timer 2.0 nil #'remote/refresh-async))

;;;###autoload
(defun remote/connect (&optional arg)
  "Connect to Vault VPS, multi-OS VMs, local Jails/Containers, or Windows WSL.
By default opens remote files via TRAMP (`dired'/`find-file').
With prefix ARG, opens an interactive terminal session instead."
  (interactive "P")
  (remote/refresh-async)
  (let* ((targets (or remote--async-cache (remote/targets)))
         (candidates (mapcar #'car targets))
         (table (lambda (string pred action)
                  (if (eq action 'metadata)
                      '(metadata (display-sort-function . identity)
                                 (cycle-sort-function . identity))
                    (complete-with-action action candidates string pred))))
         (prompt-str (if (fboundp 'emacs/format-prompt)
                         (emacs/format-prompt "Remote" "TRAMP")
                       "Remote [TRAMP]: "))
         (choice (completing-read prompt-str table nil t))
         (spec (cdr (assoc choice targets))))
    (pcase (plist-get spec :kind)
      ('ssh (remote--open-ssh spec arg))
      ('container (remote--open-container spec arg))
      ('incus (remote--open-incus spec arg))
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
