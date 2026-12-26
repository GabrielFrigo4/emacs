;;; test-remote-tramp.el --- TRAMP Remote Vault, Bhyve LX and WSL tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'tramp)

(declare-function remote--parse-env-file "etc/tools/remote")
(declare-function remote--resolve-ssh-key "etc/tools/remote")
(declare-function remote--register-tramp-key-method "etc/tools/remote")
(declare-function remote--tramp-path "etc/tools/remote")
(declare-function remote/targets "etc/tools/remote")
(declare-function remote--controlmaster-options "etc/tools/remote")
(declare-function remote/jupyter-tramp-fast-reject-a "etc/tools/remote")
(declare-function remote--container-tramp-path "etc/tools/remote")
(declare-function remote--register-container-tramp-methods "etc/tools/remote")
(declare-function remote--open-container "etc/tools/remote")

(defun test-remote/assert (cond-form &optional message)
  "Signal an error when COND-FORM evaluates to nil with optional MESSAGE."
  (unless cond-form
    (error "Remote assertion failed%s" (if message (format ": %s" message) ""))))

(defun test-remote/run ()
  "Run comprehensive TRAMP Remote Vault, key 0600, and WSL target tests."
  (let* ((tmp-root (make-temp-file "emacs-remote-test-" t))
         (vault-root (expand-file-name "vault" tmp-root))
         (srv-dir (expand-file-name "servers" vault-root))
         (ssh-dir (expand-file-name "keys/ssh" vault-root))
         (hosts-file (expand-file-name "hosts.env" srv-dir))
         (key-file (expand-file-name "personal-server.key" ssh-dir))
         (vkey-file (expand-file-name "venture-server.key" ssh-dir)))
    (unwind-protect
        (progn
          (make-directory srv-dir t)
          (make-directory ssh-dir t)
          (with-temp-file hosts-file
            (insert "# Remote hosts\n"
                    "export PERSONAL_SERVER_IP='192.0.2.10'\n"
                    "PERSONAL_SERVER_USER=\"op\"\n"
                    "PERSONAL_SERVER_KEY=\"${VAULT_DIR:-~/.local/share/vault}/keys/ssh/personal-server.key\"\n"
                    "VENTURE_SERVER_IP=\"192.0.2.11\"\n"
                    "VENTURE_SERVER_USER=\"deploy\"\n"
                    "BHYVE_LINUX_IP=\"192.0.2.20\"\n"
                    "BHYVE_LINUX_USER=\"debian\"\n"
                    "BHYVE_LINUX_WORKDIR=\"/srv/work\"\n"))
          (with-temp-file key-file (insert "TESTKEY\n"))
          (with-temp-file vkey-file (insert "VKEY\n"))
          (set-file-modes key-file #o644)
          (let ((process-environment (cl-list* (format "VAULT_DIR=%s" vault-root)
                                               "PERSONAL_SERVER_IP="
                                               "PERSONAL_SERVER_USER="
                                               "PERSONAL_SERVER_KEY="
                                               "VENTURE_SERVER_IP="
                                               "VENTURE_SERVER_USER="
                                               "VENTURE_SERVER_KEY="
                                               "BHYVE_LINUX_IP="
                                               "BHYVE_LINUX_USER="
                                               "BHYVE_LINUX_WORKDIR="
                                               "LINUX_HOST_IP="
                                               "LINUX_HOST_USER="
                                               process-environment)))
            (let ((parsed (remote--parse-env-file hosts-file vault-root)))
              (test-remote/assert (string= (cdr (assoc "PERSONAL_SERVER_IP" parsed)) "192.0.2.10"))
              (test-remote/assert (string= (cdr (assoc "PERSONAL_SERVER_KEY" parsed)) key-file)))
            (let ((resolved (remote--resolve-ssh-key nil "personal-server.key")))
              (test-remote/assert (string= resolved key-file))
              (unless (eq system-type 'windows-nt)
                (test-remote/assert (= (logand (file-modes key-file) #o777) #o600))))
            (let* ((targets (let ((system-type 'berkeley-unix)
                                  (system-configuration "x86_64-unknown-freebsd15.0"))
                              (remote/targets)))
                   (p-spec (cdr (assoc "[VPS] Personal (op@192.0.2.10)" targets)))
                   (v-spec (cdr (assoc "[VPS] Venture (deploy@192.0.2.11)" targets)))
                   (b-spec (cdr (assoc "[Bhyve] Linux (debian@192.0.2.20)" targets))))
              (test-remote/assert p-spec "Personal VPS target missing")
              (test-remote/assert v-spec "Venture VPS target missing")
              (test-remote/assert b-spec "Bhyve Linux target missing on FreeBSD")
              (test-remote/assert (string= (plist-get p-spec :slug) "personal"))
              (test-remote/assert (string= (plist-get v-spec :slug) "venture"))
              (test-remote/assert (string= (plist-get b-spec :slug) "linux"))
              (test-remote/assert (string= (plist-get b-spec :workdir) "/srv/work"))
              (let ((linux-targets (let ((system-type 'gnu/linux))
                                     (remote/targets))))
                (test-remote/assert (not (assoc "[Bhyve] Linux (debian@192.0.2.20)" linux-targets))
                                    "Bhyve target must not appear on gnu/linux"))
              (let* ((tramp-methods (copy-tree tramp-methods))
                     (m (let ((system-type 'gnu/linux))
                          (remote--register-tramp-key-method (plist-get p-spec :slug) key-file)))
                     (ml (let ((system-type 'berkeley-unix)
                               (system-configuration "x86_64-unknown-freebsd15.0"))
                           (remote--register-tramp-key-method (plist-get b-spec :slug) nil)))
                     (mw (let ((system-type 'windows-nt))
                           (remote--register-tramp-key-method "hyperv" key-file)))
                     (path (remote--tramp-path m "op" "192.0.2.10" ""))
                     (bpath (remote--tramp-path ml "debian" "192.0.2.20" "/srv/work"))
                     (tpath (remote--tramp-path "ssh" "op" "192.0.2.10" "~" "2222")))
                (test-remote/assert (string= m "personal"))
                (test-remote/assert (string= ml "linux"))
                (test-remote/assert (string= mw "hyperv"))
                (test-remote/assert (string= path "/personal:op@192.0.2.10:"))
                (test-remote/assert (string= bpath "/linux:debian@192.0.2.20:/srv/work"))
                (test-remote/assert (string= tpath "/ssh:op@192.0.2.10#2222:"))
                (test-remote/assert (tramp-tramp-file-p path)
                                    "TRAMP method must not use illegal hyphens")
                (test-remote/assert (tramp-tramp-file-p bpath))
                (let ((vec (tramp-dissect-file-name path))
                      (args (cadr (assoc 'tramp-login-args (assoc "personal" tramp-methods))))
                      (wargs (cadr (assoc 'tramp-login-args (assoc "hyperv" tramp-methods)))))
                  (test-remote/assert (string= (tramp-file-name-method vec) "personal"))
                  (test-remote/assert (string= (tramp-file-name-host vec) "192.0.2.10"))
                  (test-remote/assert (member (list "-i" key-file) args))
                  (test-remote/assert (member '("-o" "IdentitiesOnly=yes") args))
                  (test-remote/assert (member '("-o" "Compression=yes") args))
                  (test-remote/assert (not (member '("-o" "ControlMaster=no") args)))
                  (test-remote/assert (member '("-o" "ControlMaster=no") wargs))
                  (let ((opts (let ((system-type 'gnu/linux))
                                (remote--controlmaster-options))))
                    (test-remote/assert (string-match-p "ControlPath=.*/%%C\\b" opts))
                    (test-remote/assert (string-match-p "ControlPath=.*/%C\\b" (format opts))))
                  (let ((orig-called 0))
                    (test-remote/assert
                     (null (remote/jupyter-tramp-fast-reject-a
                            (lambda (_) (setq orig-called (1+ orig-called)) t)
                            "/linux:gabriel@192.168.8.2:")))
                    (test-remote/assert
                     (null (remote/jupyter-tramp-fast-reject-a
                            (lambda (_) (setq orig-called (1+ orig-called)) t)
                            vec)))
                    (test-remote/assert (= orig-called 0))
                    (test-remote/assert
                     (eq (remote/jupyter-tramp-fast-reject-a
                          (lambda (_) (setq orig-called (1+ orig-called)) t)
                          "/jpy:localhost:")
                         t))
                    (test-remote/assert (= orig-called 1)))))))
          (cl-letf (((symbol-function 'remote--wsl-distros) (lambda () '("Arch" "Artix" "Fedora")))
                    ((symbol-function 'remote--host-env-alist) (lambda () nil)))
            (let ((process-environment (cl-list* "PERSONAL_SERVER_IP="
                                                 "VENTURE_SERVER_IP="
                                                 "BHYVE_LINUX_IP="
                                                 "LINUX_HOST_IP="
                                                 process-environment)))
              (let ((targets (let ((system-type 'windows-nt))
                               (remote/targets))))
                (test-remote/assert (assoc "[WSL] Arch" targets))
                (test-remote/assert (assoc "[WSL] Artix" targets))
                (test-remote/assert (assoc "[WSL] Fedora" targets))))))
      (ignore-errors (delete-directory tmp-root t)))))

(ert-deftest test-remote-tramp/suite ()
  "Verify Vault env parsing, SSH 0600 permissions, TRAMP registration, and WSL targets."
  (test-remote/run))

(ert-deftest test-remote-tramp/dynamic-vms-and-jails ()
  "Verify dynamic `~/.local/state/shell/vms/*.env' and FreeBSD Jail discovery."
  (let* ((tmp-root (make-temp-file "emacs-remote-dyn-" t))
         (state-root (expand-file-name "state" tmp-root))
         (vms-dir (expand-file-name "shell/vms" state-root))
         (bastille-dir (expand-file-name "bastille" tmp-root))
         (lx-jails-dir (expand-file-name "linux-jails" tmp-root)))
    (unwind-protect
        (progn
          (make-directory vms-dir t)
          (make-directory (expand-file-name "freebsd/root" bastille-dir) t)
          (make-directory (expand-file-name "devuan/root" lx-jails-dir) t)
          (make-directory (expand-file-name "artix/root" lx-jails-dir) t)
          (make-directory (expand-file-name "alpine/etc" lx-jails-dir) t)
          (make-directory (expand-file-name "debian/root" lx-jails-dir) t)
          (with-temp-file (expand-file-name "devuan/.lxc-ip" lx-jails-dir)
            (insert "192.168.10.11\n"))
          (with-temp-file (expand-file-name "artix/.lxc-ip" lx-jails-dir)
            (insert "192.168.10.12\n"))
          (with-temp-file (expand-file-name "OpenBSD.env" vms-dir)
            (insert "VM_NAME=OpenBSD
VM_GUEST_ID=ob
VM_USER=gabrielf
VM_IP=192.168.8.4
VM_SSH_PORT=22
VM_BACKEND=bhyve
"))
          (with-temp-file (expand-file-name "lab.env" vms-dir)
            (insert "VM_NAME=lab
VM_GUEST_ID=lx
VM_USER=gabrielf
VM_IP=192.168.8.10
VM_SSH_PORT=2222
VM_BACKEND=kvm
"))
          (with-temp-file (expand-file-name "arch.env" vms-dir)
            (insert "VM_NAME=arch
VM_GUEST_ID=lx
VM_USER=arch
VM_IP=192.168.8.11
VM_SSH_PORT=22
VM_BACKEND=kvm
"))
          (with-temp-file (expand-file-name "artix.env" vms-dir)
            (insert "VM_NAME=artix
VM_GUEST_ID=lx
VM_USER=artix
VM_IP=192.168.8.12
VM_SSH_PORT=22
VM_BACKEND=bhyve
"))
          (cl-letf (((symbol-function 'remote--freebsd-jls-entries) (lambda () nil))
                    ((symbol-function 'remote--freebsd-zfs-bastille-entries) (lambda () nil)))
          (let ((process-environment (cl-list* (format "XDG_STATE_HOME=%s" state-root)
                                               "VAULT_DIR=/nonexistent-vault"
                                               "PERSONAL_SERVER_IP="
                                               "VENTURE_SERVER_IP="
                                               "BHYVE_LINUX_IP="
                                               "LINUX_HOST_IP="
                                               "FREEBSD_HOST_IP="
                                               "OPENBSD_HOST_IP="
                                               "NETBSD_HOST_IP="
                                               "ILLUMOS_HOST_IP="
                                               process-environment))
                (remote-bastille-jails-dir bastille-dir)
                (remote-linuxulator-jails-dir lx-jails-dir)
                (system-type 'berkeley-unix)
                (system-configuration "x86_64-unknown-freebsd15.1"))
            (let* ((targets (remote/targets))
                   (ob-spec (cdr (assoc "[Bhyve] OpenBSD (gabrielf@192.168.8.4)" targets)))
                   (lab-spec (cdr (assoc "[KVM] lab (Linux) (gabrielf@192.168.8.10)" targets)))
                   (arch-spec (cdr (assoc "[KVM] arch (Linux) (arch@192.168.8.11)" targets)))
                   (artix-vm-spec (cdr (assoc "[Bhyve] artix (Linux) (artix@192.168.8.12)" targets)))
                   (fbc-spec (cdr (assoc "[Jail/FreeBSD] freebsd (root)" targets)))
                   (lxc-spec (cdr (assoc "[Jail/Linuxulator] devuan (root@192.168.10.11)" targets)))
                   (artix-jail-spec (cdr (assoc "[Jail/Linuxulator] artix (root@192.168.10.12)" targets)))
                   (alpine-spec (cdr (assoc "[Jail/Linuxulator] alpine (root)" targets))))
              (test-remote/assert ob-spec "Dynamic OpenBSD VM state target missing")
              (test-remote/assert lab-spec "Dynamic custom KVM VM state target missing")
              (test-remote/assert arch-spec "Dynamic Arch (systemd) VM state target missing")
              (test-remote/assert artix-vm-spec "Dynamic Artix (OpenRC) VM state target missing")
              (test-remote/assert (string= (plist-get lab-spec :port) "2222"))
              (test-remote/assert (string= (plist-get arch-spec :slug) "vmarch"))
              (test-remote/assert (string= (plist-get artix-vm-spec :slug) "vmartix"))
              (test-remote/assert fbc-spec "Bastille FreeBSD jail target missing")
              (test-remote/assert lxc-spec "Linuxulator jail target missing")
              (test-remote/assert artix-jail-spec "Linuxulator Artix (OpenRC) jail target missing")
              (test-remote/assert alpine-spec "Linuxulator rootfs without .lxc-ip must still be listed")
              (test-remote/assert (not (assoc "[Jail/Linuxulator] debian (root)" targets)) "Empty phantom Linux jail without .lxc-ip or etc must be ignored")
              (remote--register-container-tramp-methods)
              (let* ((fbc-path (remote--container-tramp-path fbc-spec))
                     (lxc-path (remote--container-tramp-path lxc-spec))
                     (artix-path (remote--container-tramp-path artix-jail-spec))
                     (zone-path (remote--container-tramp-path '(:kind container :engine zone :name "omnios" :root "/zones/omnios/root")))
                     (fbc-vec (tramp-dissect-file-name fbc-path))
                     (lxc-vec (tramp-dissect-file-name lxc-path))
                     (artix-vec (tramp-dissect-file-name artix-path))
                     (zone-vec (tramp-dissect-file-name zone-path)))
                (test-remote/assert (string-match-p "\\`/\\(?:doas\\|sudo\\):root@localhost|jexec:freebsd:/root/\\'" fbc-path))
                (test-remote/assert (string-match-p "\\`/\\(?:doas\\|sudo\\):root@localhost|jexec:devuan:/root/\\'" lxc-path))
                (test-remote/assert (string-match-p "\\`/\\(?:doas\\|sudo\\):root@localhost|jexec:artix:/root/\\'" artix-path))
                (test-remote/assert (string-match-p "\\`/\\(?:doas\\|sudo\\):root@localhost|zlogin:omnios:/root/\\'" zone-path))
                (test-remote/assert (string= (tramp-file-name-method fbc-vec) "jexec"))
                (test-remote/assert (string= (tramp-file-name-host fbc-vec) "freebsd"))
                (test-remote/assert (string= (tramp-file-name-localname fbc-vec) "/root/"))
                (test-remote/assert (string= (tramp-file-name-method lxc-vec) "jexec"))
                (test-remote/assert (string= (tramp-file-name-host lxc-vec) "devuan"))
                (test-remote/assert (string= (tramp-file-name-method artix-vec) "jexec"))
                (test-remote/assert (string= (tramp-file-name-host artix-vec) "artix"))
                (test-remote/assert (string= (tramp-file-name-method zone-vec) "zlogin"))
                (test-remote/assert (string= (tramp-file-name-host zone-vec) "omnios"))
                (test-remote/assert (assoc "incus" tramp-methods)))
              (cl-letf (((symbol-function 'remote--freebsd-jail-running-p) (lambda (_) nil)))
                (should-error (remote--open-container fbc-spec nil) :type 'user-error))))))
      (ignore-errors (delete-directory tmp-root t)))))


(ert-deftest test-remote-tramp/bastille-jls-and-zfs-without-root ()
  "Verify Bastille jails are discovered via `jls'/`zfs' even when jail dir is 0700."
  (cl-letf (((symbol-function 'remote--freebsd-jls-entries)
             (lambda ()
               '(("freebsd" "192.168.10.10" "/usr/local/bastille/jails/freebsd/root")
                 ("devuan" "192.168.10.11" "/compat/linux-jails/devuan")
                 ("artix" "192.168.10.12" "/compat/linux-jails/artix"))))
            ((symbol-function 'remote--freebsd-zfs-bastille-entries)
             (lambda ()
               '(("freebsd" . "/usr/local/bastille/jails/freebsd")
                 ("web01" . "/usr/local/bastille/jails/web01"))))
            ((symbol-function 'remote--host-env-alist) (lambda () nil)))
    (let ((process-environment (cl-list* "XDG_STATE_HOME=/nonexistent-state"
                                         "VAULT_DIR=/nonexistent-vault"
                                         "PERSONAL_SERVER_IP="
                                         "VENTURE_SERVER_IP="
                                         "BHYVE_LINUX_IP="
                                         "LINUX_HOST_IP="
                                         "FREEBSD_HOST_IP="
                                         "OPENBSD_HOST_IP="
                                         "NETBSD_HOST_IP="
                                         "ILLUMOS_HOST_IP="
                                         process-environment))
          (remote-bastille-jails-dir "/nonexistent-bastille")
          (remote-linuxulator-jails-dir "/compat/linux-jails")
          (system-type 'berkeley-unix)
          (system-configuration "x86_64-unknown-freebsd15.1"))
      (let ((targets (remote/targets)))
        (test-remote/assert (assoc "[Jail/FreeBSD] freebsd (root@192.168.10.10)" targets))
        (test-remote/assert (assoc "[Jail/FreeBSD] web01 (root)" targets))
        (test-remote/assert (assoc "[Jail/Linuxulator] devuan (root@192.168.10.11)" targets))
        (test-remote/assert (assoc "[Jail/Linuxulator] artix (root@192.168.10.12)" targets))))))

(ert-deftest test-remote-tramp/illumos-zone-brands ()
  "Verify illumos native zones, LX-Linux zones, and bhyve VM zones are labeled distinctly."
  (cl-letf (((symbol-function 'system-is-illumos-p) (lambda () t))
            ((symbol-function 'executable-find) (lambda (bin) (when (string= bin "zoneadm") "/usr/sbin/zoneadm")))
            ((symbol-function 'call-process)
             (lambda (prog _in dest _disp &rest _args)
               (when (and (string= prog "zoneadm") dest)
                 (insert "0:global:running:/:uuid0:ipkg:shared\n"
                         "1:ix-dev:running:/zones/ix-dev:uuid1:lipkg:excl\n"
                         "2:lx-alpine:installed:/zones/lx-alpine:uuid2:lx:excl\n"
                         "3:lx-artix:running:/zones/lx-artix:uuid3:lx:excl\n"
                         "4:om-vm:running:/zones/om-vm:uuid4:bhyve:excl\n"))
               0)))
    (let ((targets (remote--illumos-zone-targets)))
      (test-remote/assert (assoc "[Zone/illumos] ix-dev (running)" targets))
      (test-remote/assert (assoc "[Zone/LX-Linux] lx-alpine (installed)" targets))
      (test-remote/assert (assoc "[Zone/LX-Linux] lx-artix (running)" targets))
      (test-remote/assert (assoc "[VM/bhyve] om-vm (running)" targets))
      (test-remote/assert (not (cl-some (lambda (x) (string-match-p "global" (car x))) targets))))))

(when (and noninteractive (not (bound-and-true-p test-runner/active)))
  (ert-run-tests-batch-and-exit "^test-remote-tramp/"))
