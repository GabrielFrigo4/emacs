;;; test-runtime-guards.el --- Runtime guard and socket regression tests -*- lexical-binding: t; -*-

(require 'cl-lib)

(defvar interface/pgtk--last-hover)
(defvar doom-modeline-icon)
(defvar nerd-icons-font-family)
(defvar dashboard-display-icons-p)
(defvar dashboard-icon-type)
(defvar eshell-destroy-buffer-when-process-dies)
(defvar eshell-visual-commands)
(defvar eshell-visual-subcommands)
(defvar aweshell-visual-commands)
(defvar aweshell-visual-subcommands)
(defvar org-mode-map)
(defvar eat-semi-char-mode-map)
(defvar eat-eshell-semi-char-mode-map)
(defvar aweshell--external-history-cache)
(defvar aweshell--combined-history-tick)
(defvar aweshell--zsh-history-mtime)

(declare-function display-raw-tty-p "lib/core")
(declare-function display-tty-p "lib/core")
(declare-function display-pgtk-p "lib/core")
(declare-function display-w32-p "lib/core")
(declare-function system-is-unix-p "lib/core")
(declare-function typography/setup-tty "etc/init/typography")
(declare-function typography/setup-w32-directwrite "etc/init/typography")
(declare-function shell/with-frame-process-environment "etc/tools/shell")
(declare-function emacs/legacy-gtk-theme-p "early-init")
(declare-function emacs/gtk-theme-exists-p "early-init")
(declare-function emacs/gtk-settings-theme "early-init")
(declare-function emacs/resolve-gtk-theme "early-init")
(declare-function interface/menu-face-colors "etc/init/interface")
(declare-function interface/apply-menu-bar "etc/init/interface")
(declare-function buffer/setup-eol "etc/init/interface")
(declare-function interface/pgtk-poll-mouse-hover "etc/init/interface")
(declare-function shell/eat-windows-conhost-command "etc/tools/shell")
(declare-function agy-inline "etc/tools/shell")
(declare-function cp/run "etc/tools/cp")
(declare-function cp/workspace "etc/tools/cp")
(declare-function emacs/server-run-dir "init")
(declare-function emacs/server-socket-name "init")
(declare-function emacs/clean-stale-server-sockets "init")
(declare-function emacs/sync-server-sockets "init")
(declare-function aweshell/attach-visual-cleanup "usr/local/aweshell/aweshell")
(declare-function aweshell/invalidate-history-cache "usr/local/aweshell/aweshell")
(declare-function aweshell/setup-aliases "usr/local/aweshell/aweshell")
(declare-function aweshell--build-unix-shell-cmd "usr/local/aweshell/aweshell")
(declare-function aweshell--build-windows-ps-cmd "usr/local/aweshell/aweshell")
(declare-function aweshell--got-worktree-p "usr/local/aweshell/aweshell")
(declare-function aweshell/theme-got-branch "usr/local/aweshell/aweshell-theme")
(declare-function interface/dashboard-navigator-buttons "etc/init/interface")
(declare-function interface/dashboard-safe-click "etc/init/interface")
(declare-function interface/dashboard-mouse-1-override "etc/init/interface")
(declare-function emacs/subsystems-status "init")
(declare-function emacs/subsystem-enabled-p "init")
(declare-function notes/resolve-dir "etc/apps/org")
(declare-function cp/new-problem "etc/tools/cp")
(declare-function cp/resolve-templates-dirs "etc/tools/cp")
(declare-function shell/open-terminal "etc/tools/shell")
(declare-function shell/eat-windows-unwrap-command "etc/tools/shell")
(declare-function shell--run-terminal-command "etc/tools/shell")
(declare-function eat--eshell-exec-visual "eat")

(defmacro test-guards/assert (cond-form &optional message)
  "Signal an error when COND-FORM evaluates to nil with optional MESSAGE."
  `(unless ,cond-form
     (error "Assertion failed: %S%s"
            ',cond-form
            (if ,message (format " (%s)" ,message) ""))))

;;; ================================
;;; GTK THEME SANITIZATION TESTS
;;; ================================

(defun test-guards/run-gtk-tests ()
  "Verify legacy dark GTK theme rejection and desktop theme resolution."
  (test-guards/assert (emacs/legacy-gtk-theme-p "Emacs-Doom-Dark"))
  (test-guards/assert (emacs/legacy-gtk-theme-p "emacs-doom-dark:dark"))
  (test-guards/assert (emacs/legacy-gtk-theme-p "Emacs-Kanagawa-Dark"))
  (test-guards/assert (emacs/legacy-gtk-theme-p "doom-dark"))
  (test-guards/assert (not (emacs/legacy-gtk-theme-p "adw-gtk3-dark")))
  (test-guards/assert (not (emacs/legacy-gtk-theme-p "Breeze-Dark")))
  (test-guards/assert (not (emacs/gtk-theme-exists-p "Emacs-Doom-Dark")))
  (test-guards/assert (emacs/gtk-theme-exists-p "Adwaita:dark"))
  (let* ((fake-home (make-temp-file "emacs-gtk-test-" t))
         (gtk-dir (expand-file-name ".config/gtk-3.0" fake-home))
         (ini-file (expand-file-name "settings.ini" gtk-dir)))
    (unwind-protect
        (progn
          (make-directory gtk-dir t)
          (with-temp-file ini-file
            (insert "[Settings]\ngtk-theme-name=Emacs-Doom-Dark\n"))
          (let ((process-environment (cons (format "HOME=%s" fake-home)
                                           process-environment)))
            (test-guards/assert (null (emacs/gtk-settings-theme))
                                "Legacy theme in settings.ini must be ignored")
            (test-guards/assert (not (emacs/legacy-gtk-theme-p
                                      (emacs/resolve-gtk-theme "gnome"))))
            (test-guards/assert (not (emacs/legacy-gtk-theme-p
                                      (emacs/resolve-gtk-theme "kde")))))
          (let ((process-environment (cl-list* "GTK_THEME=Emacs-Doom-Dark"
                                               "XDG_CURRENT_DESKTOP=KDE"
                                               process-environment)))
            (test-guards/assert
             (equal (interface/menu-face-colors) '("#232629" . "#eff0f1"))
             "KDE menu colors must not be shadowed by legacy theme name")))
      (ignore-errors (delete-directory fake-home t)))))

;;; ================================
;;; PGTK HOVER POLLING TESTS
;;; ================================

(defun test-guards/run-hover-tests ()
  "Verify negative, float, and out-of-bounds mouse coordinates are guarded."
  (let ((orig-featurep (symbol-function 'featurep))
        (last-input-event nil)
        (frame (selected-frame))
        (mock-mpos nil)
        (mock-posn nil))
    (cl-letf (((symbol-function 'featurep)
               (lambda (feat &optional subfeature)
                 (or (eq feat 'pgtk)
                     (funcall orig-featurep feat subfeature))))
              ((symbol-function 'display-graphic-p) (lambda (&optional _f) t))
              ((symbol-function 'frame-live-p) (lambda (f) (eq f frame)))
              ((symbol-function 'frame-pixel-width) (lambda (&optional _f) 800))
              ((symbol-function 'frame-pixel-height) (lambda (&optional _f) 600))
              ((symbol-function 'input-pending-p) (lambda (&rest _) nil))
              ((symbol-function 'mouse-pixel-position) (lambda () mock-mpos))
              ((symbol-function 'posn-at-x-y)
               (lambda (x y &optional _f _w)
                 (unless (and (natnump x) (natnump y) (< x 800) (< y 600))
                   (error "Invalid coordinates passed to posn-at-x-y: %S %S" x y))
                 (if (functionp mock-posn)
                     (funcall mock-posn x y)
                   mock-posn))))
      (with-temp-buffer
        (insert (propertize "HoverButton" 'mouse-face 'highlight))
        (set-window-buffer (selected-window) (current-buffer))
        (setq interface/pgtk--last-hover (list (selected-window) 1 5 'highlight nil)
              mock-mpos (cons frame (cons -10 -73)))
        (interface/pgtk-poll-mouse-hover)
        (test-guards/assert (null interface/pgtk--last-hover)
                            "Negative coords must clear stale hover without error")
        (dolist (coords '((-2 . 15) (10 . -1) (-0.5 . 10.5) (800 . 100)
                          (100 . 600) (9999 . 9999) (nil . 10) (10 . nil)))
          (setq mock-mpos (cons frame coords))
          (interface/pgtk-poll-mouse-hover)
          (test-guards/assert (null interface/pgtk--last-hover)))
        (let ((captured nil))
          (setq mock-mpos (cons frame (cons 10.7 20.3))
                mock-posn (lambda (x y)
                            (setq captured (list x y))
                            (list (selected-window) 0 (cons x y) 0 nil 2)))
          (interface/pgtk-poll-mouse-hover)
          (test-guards/assert (equal captured '(10 20))
                              "Float coords must truncate cleanly to natnum")
          (test-guards/assert (consp interface/pgtk--last-hover)
                              "Valid hover target must populate cache"))
        (setq mock-posn (lambda (_x _y)
                          (signal 'wrong-type-argument '(wholenump -10)))
              mock-mpos (cons frame (cons 25 25)))
        (interface/pgtk-poll-mouse-hover)
        (test-guards/assert (null interface/pgtk--last-hover)
                            "posn-at-x-y errors must be caught and clear hover")))))

;;; ================================
;;; DAEMON SOCKET CONSISTENCY TESTS
;;; ================================

(defun test-guards/run-socket-tests ()
  "Verify server runtime dir resolution, stale cleanup, and socket sync."
  (test-guards/assert (null (bound-and-true-p server-process))
                      "Batch mode must not start a live Emacs server")
  (let ((process-environment
         (cl-list* "XDG_RUNTIME_DIR=/tmp/xdg-runtime-test"
                   "TMPDIR=/tmp/custom-tmpdir"
                   process-environment)))
    (cl-letf (((symbol-function 'daemonp) (lambda () nil)))
      (test-guards/assert (equal (emacs/server-run-dir)
                                 (expand-file-name "/tmp/xdg-runtime-test/emacs")))
      (test-guards/assert (equal (emacs/server-socket-name) "server"))))
  (let ((process-environment
         (cl-list* "XDG_RUNTIME_DIR="
                   "TMPDIR=/tmp/custom-tmpdir"
                   process-environment)))
    (cl-letf (((symbol-function 'daemonp) (lambda () nil)))
      (test-guards/assert
       (equal (emacs/server-run-dir)
              (expand-file-name (format "/tmp/custom-tmpdir/emacs%d" (user-uid))))
       "Fallback socket dir must honor TMPDIR, not temporary-file-directory")))
  (cl-letf (((symbol-function 'daemonp) (lambda () "/run/custom/work")))
    (test-guards/assert (equal (emacs/server-run-dir) "/run/custom"))
    (test-guards/assert (equal (emacs/server-socket-name) "work")))
  (when (system-is-unix-p)
    (let* ((root (make-temp-file "emacs-sock-test-" t))
           (rdir (expand-file-name "run" root))
           (adir (expand-file-name "auth" root))
           (std-sock (expand-file-name "server" rdir))
           (auth-sock (expand-file-name "server" adir))
           (srv-proc nil))
      (unwind-protect
          (progn
            (make-directory rdir t)
            (make-directory adir t)
            (make-symbolic-link "/nonexistent/dead/socket" std-sock t)
            (with-temp-file auth-sock (insert "stale"))
            (emacs/clean-stale-server-sockets rdir adir "server")
            (test-guards/assert (not (file-symlink-p std-sock))
                                "Dangling symlink must be removed")
            (test-guards/assert (not (file-exists-p auth-sock))
                                "Stale non-socket file must be removed")
            (setq srv-proc (make-network-process :name "test-unix-srv"
                                                 :server t
                                                 :family 'local
                                                 :service std-sock
                                                 :noquery t))
            (with-temp-file auth-sock (insert "stale"))
            (emacs/sync-server-sockets rdir adir "server")
            (test-guards/assert (= (logand (file-modes rdir) #o777) #o700))
            (test-guards/assert (= (logand (file-modes adir) #o777) #o700))
            (test-guards/assert (not (file-symlink-p std-sock)))
            (test-guards/assert (file-symlink-p auth-sock))
            (test-guards/assert (string= (file-truename auth-sock)
                                         (file-truename std-sock)))
            (delete-process srv-proc)
            (setq srv-proc nil)
            (emacs/clean-stale-server-sockets rdir adir "server")
            (test-guards/assert (not (file-exists-p std-sock)))
            (test-guards/assert (not (file-symlink-p auth-sock)))
            (setq srv-proc (make-network-process :name "test-unix-srv-auth"
                                                 :server t
                                                 :family 'local
                                                 :service auth-sock
                                                 :noquery t))
            (make-symbolic-link "/nonexistent/dangling" std-sock t)
            (emacs/sync-server-sockets rdir adir "server")
            (test-guards/assert (not (file-symlink-p auth-sock)))
            (test-guards/assert (file-symlink-p std-sock))
            (test-guards/assert (string= (file-truename std-sock)
                                         (file-truename auth-sock))))
        (when (process-live-p srv-proc)
          (delete-process srv-proc))
        (ignore-errors (delete-directory root t))))))

;;; ================================
;;; PER-FRAME ISOLATION TESTS
;;; ================================

(defun test-guards/run-per-frame-tests ()
  "Verify per-frame raw TTY detection, non-destructive typography, and env isolation."
  (let* ((frame (selected-frame))
         (orig-env (frame-parameter frame 'environment))
         (orig-is-raw (frame-parameter frame 'is-raw-tty)))
    (unwind-protect
        (progn
          (let ((process-environment (cl-list* "DISPLAY=:0"
                                               "WAYLAND_DISPLAY=wayland-0"
                                               process-environment)))
            (set-frame-parameter frame 'environment '("RAW_TTY=1" "TERM=linux"))
            (test-guards/assert (display-raw-tty-p frame)
                                "Frame with RAW_TTY=1 must evaluate raw TTY despite global DISPLAY"))
          (let ((process-environment (cl-list* "RAW_TTY=1"
                                               "FORCE_RAW_TTY=1"
                                               process-environment)))
            (set-frame-parameter frame 'environment '("DISPLAY=:0" "TERM=xterm-256color"))
            (test-guards/assert (not (display-raw-tty-p frame))
                                "Frame with DISPLAY=:0 must not evaluate raw TTY despite global RAW_TTY"))
          (set-frame-parameter frame 'environment '("FORCE_RAW_TTY=1" "TERM_PROGRAM=kitty"))
          (test-guards/assert (display-raw-tty-p frame)
                              "FORCE_RAW_TTY=1 on frame must override TERM_PROGRAM")
          (let ((orig-frame-live (symbol-function 'frame-live-p))
                (orig-graphic (symbol-function 'display-graphic-p))
                (orig-getenv (symbol-function 'getenv))
                (orig-frame-term (symbol-function 'frame-terminal))
                (orig-term-name (symbol-function 'terminal-name))
                (orig-tty-type (symbol-function 'tty-type))
                (orig-cells (symbol-function 'display-color-cells)))
            (cl-letf (((symbol-function 'frame-live-p)
                       (lambda (f) (or (memq f '(raw-frame gui-frame)) (funcall orig-frame-live f))))
                      ((symbol-function 'display-graphic-p)
                       (lambda (&optional f)
                         (cond
                          ((eq f 'gui-frame) t)
                          ((eq f 'raw-frame) nil)
                          (t (funcall orig-graphic f)))))
                      ((symbol-function 'frame-terminal)
                       (lambda (&optional f)
                         (cond
                          ((eq f 'raw-frame) 'raw-term)
                          ((eq f 'gui-frame) 'gui-term)
                          (t (funcall orig-frame-term f)))))
                      ((symbol-function 'terminal-name)
                       (lambda (&optional term)
                         (cond
                          ((eq term 'raw-term) "/dev/pts/1")
                          ((eq term 'gui-term) nil)
                          ((eq (selected-frame) frame) "/dev/ttyv0")
                          (t (funcall orig-term-name term)))))
                      ((symbol-function 'tty-type)
                       (lambda (&optional f)
                         (cond
                          ((eq f 'raw-frame) "xterm-256color")
                          ((eq f 'gui-frame) nil)
                          (t (funcall orig-tty-type f)))))
                      ((symbol-function 'display-color-cells)
                       (lambda (&optional f)
                         (cond
                          ((eq f 'raw-frame) 256)
                          ((eq f 'gui-frame) 16777216)
                          (t (funcall orig-cells f)))))
                      ((symbol-function 'getenv)
                       (lambda (var &optional f)
                         (cond
                          ((eq f 'raw-frame) (cdr (assoc var '(("RAW_TTY" . "1")))))
                          ((eq f 'gui-frame) (cdr (assoc var '(("DISPLAY" . ":0") ("RAW_TTY" . "1")))))
                          (t (funcall orig-getenv var f))))))
              (set-frame-parameter frame 'environment '("TERM=xterm"))
              (test-guards/assert (display-raw-tty-p frame)
                                  "FreeBSD /dev/ttyv0 terminal-name must detect raw TTY")
              (test-guards/assert (display-raw-tty-p 'raw-frame)
                                  "Isolated raw-frame must evaluate raw TTY")
              (test-guards/assert (not (display-raw-tty-p 'gui-frame))
                                  "Graphical frame must never evaluate raw TTY")))
          (let ((had-dm (boundp 'doom-modeline-icon))
                (orig-dm (when (boundp 'doom-modeline-icon) (default-value 'doom-modeline-icon)))
                (had-ni (boundp 'nerd-icons-font-family))
                (orig-ni (when (boundp 'nerd-icons-font-family) (default-value 'nerd-icons-font-family)))
                (orig-dash-icons (default-value 'dashboard-display-icons-p))
                (orig-dash-type (default-value 'dashboard-icon-type)))
            (unwind-protect
                (progn
                  (set-default 'doom-modeline-icon t)
                  (set-default 'nerd-icons-font-family "Symbols Nerd Font Mono")
                  (set-default 'dashboard-display-icons-p t)
                  (set-default 'dashboard-icon-type 'nerd-icons)
                  (set-frame-parameter frame 'environment '("RAW_TTY=1" "FORCE_RAW_TTY=1"))
                  (typography/setup-tty frame)
                  (test-guards/assert (eq (frame-parameter frame 'is-raw-tty) t)
                                      "typography/setup-tty must mark frame parameter is-raw-tty")
                  (test-guards/assert (eq (default-value 'doom-modeline-icon) t)
                                      "typography/setup-tty must preserve global doom-modeline-icon")
                  (test-guards/assert (equal (default-value 'nerd-icons-font-family) "Symbols Nerd Font Mono")
                                      "typography/setup-tty must preserve global nerd-icons-font-family")
                  (test-guards/assert (eq (default-value 'dashboard-display-icons-p) t)
                                      "typography/setup-tty must preserve global dashboard-display-icons-p")
                  (test-guards/assert (eq (default-value 'dashboard-icon-type) 'nerd-icons)
                                      "typography/setup-tty must preserve global dashboard-icon-type"))
              (if had-dm
                  (set-default 'doom-modeline-icon orig-dm)
                (makunbound 'doom-modeline-icon))
              (if had-ni
                  (set-default 'nerd-icons-font-family orig-ni)
                (makunbound 'nerd-icons-font-family))
              (set-default 'dashboard-display-icons-p orig-dash-icons)
              (set-default 'dashboard-icon-type orig-dash-type)))
          (let* ((base-env (cl-list* "DISPLAY=:99"
                                     "WAYLAND_DISPLAY=wayland-9"
                                     "COLORTERM=truecolor"
                                     "MICRO_TRUECOLOR=1"
                                     "TERM_PROGRAM=kitty"
                                     "KONSOLE_VERSION=2402"
                                     "WT_SESSION=wt-1"
                                     "RAW_TTY=1"
                                     "LC_RAW_TTY=1"
                                     "UNIVERSAL_RAW_TTY=1"
                                     "FORCE_RAW_TTY=1"
                                     "NVIM_NOTTYFAST=1"
                                     "PER_FRAME_SENTINEL=keep"
                                     (copy-sequence process-environment)))
                 (process-environment (copy-sequence base-env))
                 (raw-captured nil)
                 (gui-captured nil))
            (set-frame-parameter frame 'environment '("RAW_TTY=1" "FORCE_RAW_TTY=1"))
            (shell/with-frame-process-environment
             (lambda ()
               (setq raw-captured
                     (list :raw (getenv "RAW_TTY")
                           :lc (getenv "LC_RAW_TTY")
                           :univ (getenv "UNIVERSAL_RAW_TTY")
                           :force (getenv "FORCE_RAW_TTY")
                           :display (getenv "DISPLAY")
                           :wayland (getenv "WAYLAND_DISPLAY")
                           :colorterm (getenv "COLORTERM")
                           :micro (getenv "MICRO_TRUECOLOR")
                           :term-prog (getenv "TERM_PROGRAM")
                           :konsole (getenv "KONSOLE_VERSION")
                           :wt (getenv "WT_SESSION")
                           :sentinel (getenv "PER_FRAME_SENTINEL")))))
            (test-guards/assert (equal (plist-get raw-captured :raw) "1"))
            (test-guards/assert (equal (plist-get raw-captured :lc) "1"))
            (test-guards/assert (equal (plist-get raw-captured :univ) "1"))
            (test-guards/assert (equal (plist-get raw-captured :force) "1"))
            (test-guards/assert (null (plist-get raw-captured :display)))
            (test-guards/assert (null (plist-get raw-captured :wayland)))
            (test-guards/assert (null (plist-get raw-captured :colorterm)))
            (test-guards/assert (null (plist-get raw-captured :micro)))
            (test-guards/assert (null (plist-get raw-captured :term-prog)))
            (test-guards/assert (null (plist-get raw-captured :konsole)))
            (test-guards/assert (null (plist-get raw-captured :wt)))
            (test-guards/assert (equal (plist-get raw-captured :sentinel) "keep"))
            (test-guards/assert (equal process-environment base-env)
                                "Raw TTY wrapper must not mutate global process-environment")
            (set-frame-parameter frame 'environment '("DISPLAY=:0" "WAYLAND_DISPLAY=wayland-1"))
            (shell/with-frame-process-environment
             (lambda ()
               (setq gui-captured
                     (list :raw (getenv "RAW_TTY")
                           :lc (getenv "LC_RAW_TTY")
                           :univ (getenv "UNIVERSAL_RAW_TTY")
                           :force (getenv "FORCE_RAW_TTY")
                           :nvim (getenv "NVIM_NOTTYFAST")
                           :colorterm (getenv "COLORTERM")
                           :micro (getenv "MICRO_TRUECOLOR")
                           :display (getenv "DISPLAY")
                           :wayland (getenv "WAYLAND_DISPLAY")))))
            (test-guards/assert (null (plist-get gui-captured :raw)))
            (test-guards/assert (null (plist-get gui-captured :lc)))
            (test-guards/assert (null (plist-get gui-captured :univ)))
            (test-guards/assert (null (plist-get gui-captured :force)))
            (test-guards/assert (null (plist-get gui-captured :nvim)))
            (test-guards/assert (equal (plist-get gui-captured :colorterm) "truecolor"))
            (test-guards/assert (equal (plist-get gui-captured :micro) "1"))
            (test-guards/assert (equal (plist-get gui-captured :display) ":0"))
            (test-guards/assert (equal (plist-get gui-captured :wayland) "wayland-1"))
            (test-guards/assert (equal process-environment base-env)
                                "GUI/PTY wrapper must not mutate global process-environment")))
      (set-frame-parameter frame 'environment orig-env)
      (set-frame-parameter frame 'is-raw-tty orig-is-raw))))

;;; ================================
;;; KEYBINDING REGRESSION TESTS
;;; ================================

(defun test-guards/run-keybinding-tests ()
  "Verify global and Lisp mode `C-c C-e' bindings resolve to `eat'."
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c C-e")) 'eat)
                      "Global keymap must bind C-c C-e to eat")
  (with-temp-buffer
    (emacs-lisp-mode)
    (test-guards/assert (eq (key-binding (kbd "C-c C-e")) 'eat)
                        "C-c C-e must resolve to eat in emacs-lisp-mode"))
  (with-temp-buffer
    (lisp-interaction-mode)
    (test-guards/assert (eq (key-binding (kbd "C-c C-e")) 'eat)
                        "C-c C-e must resolve to eat in lisp-interaction-mode"))
  (require 'org)
  (test-guards/assert (eq (lookup-key org-mode-map (kbd "C-c C-e"))
                          'org-export-dispatch)
                      "org-mode-map must preserve C-c C-e for org-export-dispatch"))

;;; ================================
;;; TUI LIFECYCLE TESTS
;;; ================================

(defun test-guards/assert-tui-cleanup (tui-buf proc parent-buf label)
  "Wait for PROC in TUI-BUF and verify cleanup returns to PARENT-BUF for LABEL."
  (let ((deadline (+ (float-time) 5.0)))
    (while (and proc
                (process-live-p proc)
                (< (float-time) deadline))
      (accept-process-output nil 0.02)))
  (accept-process-output nil 0.05)
  (test-guards/assert (not (buffer-live-p tui-buf))
                      (format "TUI buffer must be killed after %s" label))
  (test-guards/assert (eq (window-buffer (selected-window)) parent-buf)
                      (format "Selected window must return to parent after %s" label))
  (test-guards/assert (eq (current-buffer) parent-buf)
                      (format "Current buffer must return to parent after %s" label)))

(defun test-guards/run-tui-lifecycle-tests ()
  "Verify TUI visual cleanup, exit recovery, and expanded command catalog."
  (test-guards/assert (require 'aweshell nil t)
                      "aweshell must be loadable")
  (let ((aweshell--external-history-cache '("clear" "git status"))
        (aweshell--zsh-history-mtime '(1 2 3 4))
        (aweshell--combined-history-tick '(1 "clear" nil)))
    (aweshell/invalidate-history-cache)
    (test-guards/assert (equal aweshell--external-history-cache '("clear" "git status"))
                        "Input invalidation must preserve external history cache")
    (test-guards/assert (equal aweshell--zsh-history-mtime '(1 2 3 4))
                        "Input invalidation must preserve external history mtime")
    (test-guards/assert (null aweshell--combined-history-tick)
                        "Input invalidation must reset combined Eshell history tick"))
  (require 'em-term)
  (test-guards/assert (eq eshell-destroy-buffer-when-process-dies t)
                      "eshell-destroy-buffer-when-process-dies must be t")
  (dolist (cmd '("tog" "micro" "nano" "zellij" "nvtop" "lazygit" "btop" "agy"))
    (test-guards/assert (member cmd aweshell-visual-commands)
                        (format "%s must be in aweshell-visual-commands" cmd))
    (test-guards/assert (member cmd eshell-visual-commands)
                        (format "%s must be in eshell-visual-commands" cmd)))
  (test-guards/assert (member '("got" "log" "diff" "tree" "blame")
                              aweshell-visual-subcommands)
                      "got visual subcommands must be in aweshell-visual-subcommands")
  (test-guards/assert (member '("got" "log" "diff" "tree" "blame")
                              eshell-visual-subcommands)
                      "got visual subcommands must be in eshell-visual-subcommands")
  (let ((parent-buf (generate-new-buffer "*test-aweshell-parent*"))
        (orig-buf (current-buffer))
        (orig-win-buf (window-buffer (selected-window))))
    (unwind-protect
        (progn
          (with-current-buffer parent-buf
            (eshell-mode))
          (switch-to-buffer parent-buf)
          (dolist (cmd '("exit 0" "exit 130" "kill -INT $$"))
            (let ((tui-buf (generate-new-buffer "*test-tui*"))
                  (proc nil))
              (unwind-protect
                  (progn
                    (switch-to-buffer tui-buf)
                    (setq proc (make-process
                                :name "test-tui"
                                :buffer tui-buf
                                :command (list "sh" "-c" cmd)
                                :noquery t
                                :sentinel #'ignore))
                    (aweshell/attach-visual-cleanup tui-buf parent-buf)
                    (test-guards/assert-tui-cleanup tui-buf proc parent-buf cmd))
                (when (process-live-p proc)
                  (delete-process proc))
                (when (buffer-live-p tui-buf)
                  (let ((kill-buffer-query-functions nil))
                    (kill-buffer tui-buf))))))
          (dolist (pkg '("eat" "compat"))
            (dolist (base (list (expand-file-name ".emacs.d/var/lib/elpaca/builds"
                                                  (or (getenv "HOME") "~"))
                                (expand-file-name "var/lib/elpaca/builds" user-emacs-directory)))
              (let ((dir (expand-file-name pkg base)))
                (when (file-directory-p dir)
                  (add-to-list 'load-path dir)))))
          (when (require 'eat nil t)
            (test-guards/assert (eq (lookup-key eat-semi-char-mode-map (kbd "C-c C-e"))
                                    'eat-emacs-mode)
                                "eat-semi-char-mode-map must preserve C-c C-e")
            (test-guards/assert (eq (lookup-key eat-eshell-semi-char-mode-map (kbd "C-c C-e"))
                                    'eat-eshell-emacs-mode)
                                "eat-eshell-semi-char-mode-map must preserve C-c C-e")
            (when (system-is-unix-p)
              (switch-to-buffer parent-buf)
              (eat--eshell-exec-visual "sh" "-c" "sleep 0.05; exit 130")
              (let* ((eat-buf (window-buffer (selected-window)))
                     (eat-proc (and (buffer-live-p eat-buf)
                                    (not (eq eat-buf parent-buf))
                                    (get-buffer-process eat-buf))))
                (unwind-protect
                    (progn
                      (test-guards/assert (and (buffer-live-p eat-buf)
                                               (not (eq eat-buf parent-buf)))
                                          "eat--eshell-exec-visual must open visual buffer")
                      (test-guards/assert-tui-cleanup eat-buf eat-proc parent-buf "eat visual exit 130"))
                  (when (and eat-proc (process-live-p eat-proc))
                    (delete-process eat-proc))
                  (when (and (buffer-live-p eat-buf) (not (eq eat-buf parent-buf)))
                    (let ((kill-buffer-query-functions nil))
                      (kill-buffer eat-buf)))))
              (switch-to-buffer parent-buf)
              (let* ((cmd-buf (shell--run-terminal-command "sleep 0.05; exit 1" "*test-shell-run*"))
                     (cmd-proc (and (buffer-live-p cmd-buf)
                                    (get-buffer-process cmd-buf))))
                (unwind-protect
                    (progn
                      (test-guards/assert (and (buffer-live-p cmd-buf)
                                               (not (eq cmd-buf parent-buf)))
                                          "shell--run-terminal-command must open terminal buffer")
                      (test-guards/assert-tui-cleanup cmd-buf cmd-proc parent-buf "shell--run-terminal-command exit 1"))
                  (when (and cmd-proc (process-live-p cmd-proc))
                    (delete-process cmd-proc))
                  (when (and (buffer-live-p cmd-buf) (not (eq cmd-buf parent-buf)))
                    (let ((kill-buffer-query-functions nil))
                      (kill-buffer cmd-buf))))))))
      (when (buffer-live-p orig-win-buf)
        (set-window-buffer (selected-window) orig-win-buf))
      (when (buffer-live-p orig-buf)
        (set-buffer orig-buf))
      (when (buffer-live-p parent-buf)
        (let ((kill-buffer-query-functions nil))
          (kill-buffer parent-buf))))))

;;; ================================
;;; W32 VISUAL GUARD TESTS
;;; ================================

(defun test-guards/run-w32-visual-tests ()
  "Verify Windows w32 HarfBuzz backend, caret, menu-bar, and global EOL table."
  (let* ((params (make-hash-table :test #'eq))
         (default-frame-alist (copy-tree default-frame-alist))
         (had-caret (default-boundp 'w32-use-visible-system-caret))
         (orig-caret (when had-caret
                       (default-value 'w32-use-visible-system-caret)))
         (had-inhibit-dw (default-boundp 'w32-inhibit-dwrite))
         (orig-inhibit-dw (when had-inhibit-dw
                            (default-value 'w32-inhibit-dwrite)))
         (orig-display-table standard-display-table))
    (unwind-protect
        (progn
          (cl-letf (((symbol-function 'frame-live-p)
                     (lambda (f) (memq f '(w32-frame unix-frame))))
                    ((symbol-function 'display-w32-p)
                     (lambda (&optional f) (eq f 'w32-frame)))
                    ((symbol-function 'display-graphic-p)
                     (lambda (&optional f) (memq f '(w32-frame unix-frame))))
                    ((symbol-function 'frame-parameter)
                     (lambda (f param)
                       (alist-get param (gethash f params))))
                    ((symbol-function 'set-frame-parameter)
                     (lambda (f param val)
                       (let ((alist (gethash f params)))
                         (setf (alist-get param alist) val)
                         (puthash f alist params)
                         val))))
            (typography/setup-w32-directwrite 'w32-frame)
            (let ((backend (alist-get 'font-backend (gethash 'w32-frame params)))
                  (alist-backend (cdr (assq 'font-backend default-frame-alist))))
              (test-guards/assert (equal backend '(harfbuzz uniscribe gdi))
                                  "W32 frame font-backend must use harfbuzz uniscribe gdi")
              (test-guards/assert (not (memq 'directwrite backend))
                                  "Invalid directwrite font-backend symbol must not be used")
              (test-guards/assert (equal alist-backend '(harfbuzz uniscribe gdi))
                                  "default-frame-alist font-backend must use harfbuzz uniscribe gdi"))
            (test-guards/assert (null (default-value 'w32-use-visible-system-caret))
                                "w32-use-visible-system-caret must remain nil")
            (interface/apply-menu-bar 'w32-frame)
            (test-guards/assert (eq (alist-get 'menu-bar-lines (gethash 'w32-frame params)) 0)
                                "W32 frames must hide white native menu-bar")
            (interface/apply-menu-bar 'unix-frame)
            (test-guards/assert (eq (alist-get 'menu-bar-lines (gethash 'unix-frame params)) 1)
                                "Non-W32 graphical frames must preserve menu-bar-lines 1"))
          (setq standard-display-table nil)
          (buffer/setup-eol)
          (test-guards/assert (char-table-p standard-display-table)
                              "buffer/setup-eol must initialize standard-display-table")
          (test-guards/assert (equal (aref standard-display-table ?\^M) [])
                              "standard-display-table must hide ^M globally"))
      (if had-caret
          (set-default 'w32-use-visible-system-caret orig-caret)
        (makunbound 'w32-use-visible-system-caret))
      (if had-inhibit-dw
          (set-default 'w32-inhibit-dwrite orig-inhibit-dw)
        (makunbound 'w32-inhibit-dwrite))
      (setq standard-display-table orig-display-table))))

;;; ================================
;;; ERGONOMICS, EVIL & CP GUARD TESTS
;;; ================================

(defun test-guards/run-ergonomics-tests ()
  "Verify `org-suite/enable', absolute Evil Emacs state, Windows `eat', and CP helpers."
  (test-guards/assert (null (bound-and-true-p org-suite/enable))
                      "org-suite/enable must default to nil")
  (test-guards/assert (fboundp 'agy-inline)
                      "agy-inline must be defined")
  (test-guards/assert (fboundp 'cp/run)
                      "cp/run must be defined")
  (test-guards/assert (fboundp 'cp/workspace)
                      "cp/workspace must be defined")
  (let ((cmd (shell/eat-windows-conhost-command 100 30 '("pwsh.exe" "-NoLogo"))))
    (test-guards/assert (string-match-p "conhost\\.exe\\'" (downcase (car cmd)))
                        "conhost command must invoke conhost.exe")
    (test-guards/assert (equal (cdr cmd)
                               '("--headless" "--width" "100" "--height" "30" "--feature" "pty" "pwsh.exe" "-NoLogo"))
                        "conhost command flags must match expected ConPTY arguments"))
  (when (require 'evil nil t)
    (dolist (mode '(dired-mode prog-mode help-mode special-mode text-mode))
      (test-guards/assert (eq (evil-initial-state mode) 'emacs)
                          (format "evil-initial-state for %S must always be emacs" mode)))
    (evil-set-initial-state 'dired-mode 'normal)
    (test-guards/assert (eq (evil-initial-state 'dired-mode) 'emacs)
                        "evil-set-initial-state must coerce non-nil state to emacs")
    (with-temp-buffer
      (test-guards/assert (eq (evil-initial-state-for-buffer) 'emacs)
                          "evil-initial-state-for-buffer must always return emacs"))))

;;; ================================
;;; AWESHELL PARITY & GOT TESTS
;;; ================================

(defun test-guards/run-aweshell-parity-tests ()
  "Verify cross-platform Aweshell builtins, alias non-shadowing, and Got support."
  (require 'aweshell)
  (require 'aweshell-theme)
  (dolist (fn '(eshell/upall eshell/upagy eshell/upstp eshell/setup
                eshell/upsh eshell/uprc eshell/uped eshell/upvt
                eshell/upext eshell/upgit eshell/psgit eshell/upsys
                eshell/cleansys eshell/resh eshell/bsh eshell/cleancache
                eshell/vault-keys eshell/vault-ssh-config eshell/vault-status
                eshell/vault-audit eshell/vault-perms eshell/runtime
                eshell/runtime-exec eshell/rt eshell/agy-container
                eshell/agy-ct eshell/agy-native eshell/agy-compat
                eshell/agy-cp eshell/agy-bhyve eshell/agy-lx eshell/agy-wsl
                eshell/vcs-status eshell/gs eshell/vcs-diff eshell/gd
                eshell/vcs-log eshell/glog eshell/vcs-commit eshell/gcm
                eshell/vcs-pull eshell/gl eshell/vcs-push eshell/gp
                eshell/vcs-branch eshell/gbr eshell/vcs-switch eshell/gsw
                eshell/vcs-add eshell/vcs-revert eshell/grev eshell/got-init))
    (test-guards/assert (fboundp fn) (format "Aweshell builtin %S must exist" fn)))
  (let ((fake-root (make-temp-file "aweshell-parity-" t)))
    (unwind-protect
        (let* ((shell-dir (expand-file-name "shell" fake-root))
               (ps-dir (expand-file-name "target/windows/powershell" shell-dir))
               (got-wt (expand-file-name "got-repo" fake-root))
               (got-meta (expand-file-name ".got" got-wt))
               (eshell-aliases-file (expand-file-name "eshell-aliases" fake-root))
               (eshell-command-aliases-list '(("gs" "git status $*")
                                              ("upall" "update-all $*"))))
          (make-directory ps-dir t)
          (make-directory got-meta t)
          (with-temp-file (expand-file-name "shell.sh" shell-dir)
            (insert "#!/usr/bin/env sh\n"))
          (with-temp-file (expand-file-name "profile.ps1" ps-dir)
            (insert "function Update-All {}\n"))
          (with-temp-file (expand-file-name "head-ref" got-meta)
            (insert "refs/heads/main\n"))
          (with-temp-file (expand-file-name "base-commit" got-meta)
            (insert "000000\n"))
          (aweshell/setup-aliases)
          (dolist (shadowed '("gs" "gd" "gl" "gp" "glog" "upall"))
            (test-guards/assert (null (assoc shadowed eshell-command-aliases-list))
                                (format "Alias %s must not shadow eshell/* builtin" shadowed)))
          (let ((process-environment (cons (format "SHELL_REPO_DIR=%s" shell-dir)
                                           process-environment)))
            (let ((unix-cmd (aweshell--build-unix-shell-cmd "update-setup" '("--status")))
                  (ps-cmd (aweshell--build-windows-ps-cmd "Update-Setup" '("--status") nil t)))
              (test-guards/assert (string-match-p "update-setup --status" unix-cmd))
              (test-guards/assert (string-match-p "profile\\.ps1" ps-cmd))
              (test-guards/assert (string-match-p "& Update-Setup -Status" ps-cmd))))
          (let ((default-directory (file-name-as-directory got-wt)))
            (test-guards/assert (string-equal (directory-file-name (aweshell--got-worktree-p))
                                              got-wt))
            (test-guards/assert (string-equal (aweshell/theme-got-branch) "main"))))
      (ignore-errors (delete-directory fake-root t)))))

;;; ================================
;;; KEYBINDING COLLISION TESTS
;;; ================================

(defun test-guards/run-keybinding-collision-tests ()
  "Verify `rust-mode' does not collide with global `C-c r' and `C-c E' maps cleanly."
  (let ((global-r (lookup-key (current-global-map) (kbd "C-c r"))))
    (when global-r
      (test-guards/assert (eq global-r 'consult-ripgrep)
                          "Global C-c r must remain consult-ripgrep")))
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c E"))
                          'shell/open-terminal)
                      "Global C-c E must dispatch shell/open-terminal")
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c o Q"))
                          'notes/quick)
                      "Global C-c o Q must bind notes/quick")
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c o R"))
                          'apps/open-reader)
                      "Global C-c o R must bind apps/open-reader")
  (when (require 'rust-mode nil t)
    (test-guards/assert (eq (lookup-key rust-mode-map (kbd "C-c C-f"))
                            'rust-format-buffer)
                        "rust-mode-map must bind C-c C-f cleanly")))

;;; ================================
;;; DASHBOARD & BUTTON POLISH TESTS
;;; ================================

(defun test-guards/run-dashboard-tests ()
  "Verify 2-row OS-aware Dashboard chip buttons, Reader discovery, and safe click."
  (cl-letf (((symbol-function 'executable-find) #'ignore))
    (let ((rows nil)
          (core-titles nil)
          (apps-titles nil))
      (let ((system-type 'gnu/linux))
        (setq rows (interface/dashboard-navigator-buttons (selected-frame))))
      (setq core-titles (mapcar (lambda (b) (string-trim (cadr b))) (nth 0 rows)))
      (setq apps-titles (mapcar (lambda (b) (string-trim (cadr b))) (nth 1 rows)))
      (test-guards/assert (= (length rows) 2)
                          "Without EMACS_OS_MODE, Dashboard shows 2 compact navigator rows")
      (test-guards/assert (equal core-titles '("Projects" "Aweshell" "Terminal" "Antigravity")))
      (test-guards/assert (member "Aweww" apps-titles))
      (test-guards/assert (member "Notes" apps-titles))
      (test-guards/assert (member "Reader" apps-titles))
      (test-guards/assert (member "Man" apps-titles))
      (dolist (row rows)
        (dolist (btn row)
          (test-guards/assert (string-empty-p (nth 5 btn))
                              "Navigator button prefix must be empty (no '[' bracket)")
          (test-guards/assert (string-empty-p (nth 6 btn))
                              "Navigator button suffix must be empty (no ']' bracket)")))))
  (cl-letf (((symbol-function 'executable-find)
             (lambda (bin) (when (string= bin "wsl.exe") "C:/Windows/System32/wsl.exe"))))
    (let ((win-rows nil))
      (let ((system-type 'windows-nt))
        (setq win-rows (interface/dashboard-navigator-buttons (selected-frame))))
      (test-guards/assert (member "WSL" (mapcar (lambda (b) (string-trim (cadr b))) (nth 1 win-rows)))
                          "Windows with wsl.exe adds WSL button to row 2")))
  (cl-letf (((symbol-function 'executable-find) #'ignore))
    (let ((mac-rows nil))
      (let ((system-type 'darwin))
        (setq mac-rows (interface/dashboard-navigator-buttons (selected-frame))))
      (test-guards/assert (member "Finder" (mapcar (lambda (b) (string-trim (cadr b))) (nth 1 mac-rows)))
                          "macOS adds Finder button to row 2")))
  (let* ((spec (get 'interface/dashboard-button-face 'face-defface-spec))
         (gui-attrs (cadr (assoc '((class color) (min-colors 256)) spec)))
         (box (plist-get gui-attrs :box)))
    (test-guards/assert (equal (plist-get box :line-width) '(-1 . -1))
                        "Dashboard button face must use uniform thin 1px border"))
  (let ((process-environment (cons "EMACS_OS_MODE=wayland" process-environment)))
    (test-guards/assert (= (length (interface/dashboard-navigator-buttons (selected-frame))) 3)
                        "EMACS_OS_MODE adds third row with desktop Apps/Browser/Files"))
  (let* ((tmp-root (make-temp-file "emacs-reader-test-" t))
         (books-dir (expand-file-name "Books" tmp-root))
         (git-dir (expand-file-name ".git" books-dir))
         (pdf-file (expand-file-name "guide.pdf" books-dir))
         (epub-file (expand-file-name "novel.epub" books-dir))
         (ignored-pdf (expand-file-name "internal.pdf" git-dir)))
    (unwind-protect
        (progn
          (make-directory git-dir t)
          (with-temp-file pdf-file (insert "pdf"))
          (with-temp-file epub-file (insert "epub"))
          (with-temp-file ignored-pdf (insert "ignored"))
          (let ((process-environment (cl-list* (format "HOME=%s" tmp-root)
                                               "EMACS_BOOKS_DIR="
                                               process-environment)))
            (let ((dirs (apps/resolve-reader-dirs))
                  (found (apps--collect-reader-files books-dir)))
              (test-guards/assert (member (directory-file-name books-dir)
                                          (mapcar #'directory-file-name dirs)))
              (test-guards/assert (not (file-exists-p (expand-file-name "Livros" tmp-root)))
                                  "apps/resolve-reader-dirs must never create missing directories")
              (test-guards/assert (member pdf-file found))
              (test-guards/assert (member epub-file found))
              (test-guards/assert (not (member ignored-pdf found))))))
      (ignore-errors (delete-directory tmp-root t))))
  (with-temp-buffer
    (test-guards/assert (null (interface/dashboard-mouse-1-override))
                        "dashboard-mouse-1 outside a widget must return nil without error"))
  (when (require 'wid-edit nil t)
    (with-temp-buffer
      (let ((clicked nil))
        (widget-create 'item
                       :tag "Antigravity"
                       :action (lambda (&rest _) (setq clicked t))
                       :format "%[%t%]")
        (goto-char (point-min))
        (test-guards/assert (eq (interface/dashboard-mouse-1-override) t))
        (test-guards/assert clicked
                            "dashboard-mouse-1 on a Dashboard widget must invoke its action")))))

;;; ================================
;;; SUBSYSTEM ISOLATION TESTS
;;; ================================

(defun test-guards/run-subsystem-isolation-tests ()
  "Verify `emacs/subsystems-registry', Notes read-only cascade, and CP starter."
  (test-guards/assert (assq 'org-suite emacs/subsystems-registry))
  (test-guards/assert (assq 'notes emacs/subsystems-registry))
  (test-guards/assert (assq 'cp emacs/subsystems-registry))
  (test-guards/assert (not (emacs/subsystem-enabled-p 'org-suite))
                      "org-suite must stay opt-in by default")
  (test-guards/assert (emacs/subsystem-enabled-p 'notes)
                      "notes lightweight layer must be active by default")
  (unwind-protect
      (progn
        (cl-letf (((symbol-function 'pop-to-buffer) #'ignore))
          (emacs/subsystems-status))
        (let ((sbuf (get-buffer "*Subsystems*")))
          (test-guards/assert (buffer-live-p sbuf)
                              "emacs/subsystems-status must create *Subsystems* buffer")
          (with-current-buffer sbuf
            (test-guards/assert (string-match-p "org-suite" (buffer-string))))))
    (when-let* ((sbuf (get-buffer "*Subsystems*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer sbuf))))
  (let* ((tmp-root (make-temp-file "emacs-subsys-test-" t))
         (fake-home (expand-file-name "home" tmp-root))
         (cp-dir (expand-file-name "cp" tmp-root)))
    (unwind-protect
        (progn
          (make-directory fake-home t)
          (make-directory cp-dir t)
          (let ((process-environment (cl-list* (format "HOME=%s" fake-home)
                                               "EMACS_NOTES_DIR="
                                               process-environment)))
            (test-guards/assert (string-equal
                                 (directory-file-name (notes/resolve-dir))
                                 fake-home))
            (test-guards/assert (not (file-exists-p (expand-file-name "org" fake-home)))
                                "notes/resolve-dir must never force-create ~/org"))
          (let ((default-directory (file-name-as-directory cp-dir))
                (src (expand-file-name "solve.cpp" cp-dir)))
            (cl-letf (((symbol-function 'cp/workspace) #'ignore)
                      (global-display-line-numbers-mode nil))
              (cp/new-problem "solve" "cpp"))
            (unwind-protect
                (with-current-buffer (get-file-buffer src)
                  (test-guards/assert (string-match-p "ios::sync_with_stdio" (buffer-string))
                                      "cp/new-problem must seed minimal C++23 skeleton"))
              (when-let* ((b (get-file-buffer src)))
                (let ((kill-buffer-query-functions nil))
                  (kill-buffer b))))))
      (ignore-errors (delete-directory tmp-root t)))))

;;; ================================
;;; WINDOWS TERMINAL HYBRID TESTS
;;; ================================

(defun test-guards/run-windows-terminal-tests ()
  "Verify Windows Terminal dispatch and PSReadLine suppression for ConPTY `eat'."
  (let ((eat-called nil)
        (wt-called nil)
        (shell/windows-prefer-wt t))
    (cl-letf (((symbol-function 'executable-find)
               (lambda (bin) (when (string= bin "wt.exe") "C:/wt.exe")))
              ((symbol-function 'shell/open-windows-terminal)
               (lambda (&rest _) (setq wt-called t)))
              ((symbol-function 'eat)
               (lambda () (interactive) (setq eat-called t))))
      (let ((system-type 'windows-nt))
        (shell/open-terminal))
      (test-guards/assert wt-called
                          "On windows-nt with wt.exe, shell/open-terminal dispatches to Windows Terminal")
      (test-guards/assert (not eat-called))))
  (let ((eat-called nil))
    (cl-letf (((symbol-function 'eat)
               (lambda () (interactive) (setq eat-called t))))
      (let ((system-type 'gnu/linux))
        (shell/open-terminal))
      (test-guards/assert eat-called
                          "On UNIX, shell/open-terminal dispatches to native eat")))
  (let ((unwrapped (shell/eat-windows-unwrap-command '("pwsh.exe"))))
    (test-guards/assert (member "Remove-Module PSReadLine -ErrorAction SilentlyContinue" unwrapped)
                        "Windows eat pwsh wrapper must disable PSReadLine cleanly"))
  (let ((proc-calls nil)
        (wt-cmd nil)
        (inline-called nil))
    (cl-letf (((symbol-function 'shell/resolve-antigravity-ide)
               (lambda () "C:/Apps/Antigravity.exe"))
              ((symbol-function 'start-process)
               (lambda (&rest args) (push args proc-calls) 'mock-proc))
              ((symbol-function 'shell/open-windows-terminal)
               (lambda (_dir cmd) (setq wt-cmd cmd)))
              ((symbol-function 'agy-inline)
               (lambda () (interactive) (setq inline-called t))))
      (let ((system-type 'windows-nt))
        (test-guards/assert (eq (shell/open-antigravity) 'ide)
                            "Windows with IDE installed must launch Antigravity IDE"))
      (test-guards/assert (= (length proc-calls) 1))
      (test-guards/assert (null wt-cmd))
      (test-guards/assert (null inline-called))))
  (let ((wt-cmd nil))
    (cl-letf (((symbol-function 'shell/resolve-antigravity-ide) (lambda () nil))
              ((symbol-function 'shell/open-windows-terminal)
               (lambda (_dir cmd) (setq wt-cmd cmd))))
      (let ((system-type 'windows-nt))
        (test-guards/assert (eq (shell/open-antigravity) 'wt-cli)
                            "Windows without IDE must fallback to agy in Windows Terminal"))
      (test-guards/assert (string= wt-cmd "agy"))))
  (let ((agy-called nil)
        (agyc-called nil))
    (cl-letf (((symbol-function 'agy)
               (lambda () (interactive) (setq agy-called t)))
              ((symbol-function 'agyc)
               (lambda () (interactive) (setq agyc-called t))))
      (let ((system-type 'gnu/linux))
        (test-guards/assert (eq (shell/open-antigravity) 'tui))
        (test-guards/assert (eq (shell/open-antigravity '(4)) 'tui)))
      (test-guards/assert agy-called
                          "UNIX shell/open-antigravity must dispatch to interactive agy")
      (test-guards/assert agyc-called
                          "UNIX shell/open-antigravity with prefix must dispatch to agyc")))
  (let ((wt-cmds nil))
    (cl-letf (((symbol-function 'executable-find)
               (lambda (bin) (when (string= bin "wt.exe") "C:/wt.exe")))
              ((symbol-function 'shell/open-windows-terminal)
               (lambda (_dir cmd) (push cmd wt-cmds))))
      (let ((system-type 'windows-nt)
            (shell/windows-prefer-wt t))
        (test-guards/assert (aweshell--windows-wt-visual-p '("a")))
        (test-guards/assert (aweshell--windows-wt-visual-p '("agy" "-c")))
        (test-guards/assert (aweshell--windows-wt-visual-p '("nvim" "init.lua")))
        (test-guards/assert (aweshell--windows-wt-visual-p '("btop")))
        (test-guards/assert (aweshell--windows-wt-visual-p
                             '("antigravity" "--dangerously-skip-permissions")))
        (test-guards/assert (not (aweshell--windows-wt-visual-p '("agy" "-p" "hello"))))
        (test-guards/assert (not (aweshell--windows-wt-visual-p '("agy" "--version"))))
        (test-guards/assert (not (aweshell--windows-wt-visual-p '("nvim" "--version"))))
        (aweshell/dispatch-visual #'ignore "a" "-c")
        (test-guards/assert (string= (car wt-cmds) "agy -c")
                            "Aweshell `a -c' on Windows must dispatch `agy -c' to wt.exe")
        (aweshell/dispatch-visual #'ignore "nvim" "init.lua")
        (test-guards/assert (string= (car wt-cmds) "nvim init.lua")
                            "Aweshell visual TUI on Windows must dispatch to wt.exe")
        (aweshell/eat-eshell-exec-visual-a #'ignore "btop")
        (test-guards/assert (string= (car wt-cmds) "btop")
                            "eat-eshell-exec-visual-a on Windows must dispatch TUI to wt.exe"))))
  (let ((wsl-args nil))
    (cl-letf (((symbol-function 'executable-find)
               (lambda (bin)
                 (cond
                  ((string= bin "wsl.exe") "C:/Windows/System32/wsl.exe")
                  ((string= bin "wt.exe") "C:/wt.exe"))))
              ((symbol-function 'start-process)
               (lambda (&rest args) (setq wsl-args args) 'mock-wsl)))
      (test-guards/assert (eq (shell/open-wsl "/tmp") t))
      (test-guards/assert (member "C:/Windows/System32/wsl.exe" wsl-args)
                          "shell/open-wsl must dispatch wsl.exe inside wt.exe"))))

;;; ================================
;;; 3-TIER AI BACKEND TESTS
;;; ================================

(defun test-guards/run-ai-backends-tests ()
  "Verify 3-tier AI architecture: CLI backend (`agy-inline'), keys, and ACP."
  (test-guards/assert (assq 'acp emacs/subsystems-registry)
                      "acp opt-in subsystem must be registered")
  (test-guards/assert (not (emacs/subsystem-enabled-p 'acp))
                      "acp subsystem must default to disabled")
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c o I")) 'agy-inline))
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c I i")) 'agy-inline))
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c I r")) 'ai/cli-rewrite))
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c I b")) 'ai/cli-select-backend))
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c I g")) 'ai/select-gptel-backend))
  (test-guards/assert (eq (lookup-key (current-global-map) (kbd "C-c I a")) 'ai/acp-start))
  (cl-letf (((symbol-function 'executable-find)
             (lambda (bin)
               (pcase bin
                 ("agy" "/usr/local/bin/agy")
                 ("claude" "/usr/local/bin/claude")))))
    (test-guards/assert (equal (car (ai/cli-resolve-command 'agy)) "/usr/local/bin/agy"))
    (test-guards/assert (member "-p" (ai/cli-resolve-command 'agy)))
    (test-guards/assert (null (assq 'gemini ai/cli-backends-alist))
                        "Unused gemini CLI backend must not be registered")
    (test-guards/assert (equal (car (ai/cli-resolve-command 'claude)) "/usr/local/bin/claude")))
  (test-guards/assert (string= (ai/cli--strip-code-fences "```elisp\n(message \"hi\")\n```")
                               "(message \"hi\")")
                      "ai/cli--strip-code-fences must strip outer Markdown code fences")
  (with-temp-buffer
    (insert "hello world")
    (let ((s (copy-marker 7))
          (e (copy-marker 12 t)))
      (ai/cli--apply-in-buffer (current-buffer) s e "emacs")
      (test-guards/assert (string= (buffer-string) "hello emacs")
                          "ai/cli--apply-in-buffer must replace target region cleanly")))
  (unwind-protect
      (cl-letf (((symbol-function 'display-buffer-in-side-window) #'ignore))
        (let ((buf (ai/cli--display-response 'agy "teste" "resposta OK")))
          (test-guards/assert (buffer-live-p buf))
          (with-current-buffer buf
            (test-guards/assert (string-match-p "resposta OK" (buffer-string))))))
    (when-let* ((cbuf (get-buffer "*ai-cli*")))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer cbuf))))

  )

(test-guards/run-gtk-tests)
(test-guards/run-hover-tests)
(test-guards/run-socket-tests)
(test-guards/run-per-frame-tests)
(test-guards/run-keybinding-tests)
(test-guards/run-tui-lifecycle-tests)
(test-guards/run-w32-visual-tests)
(test-guards/run-ergonomics-tests)
(test-guards/run-aweshell-parity-tests)
(test-guards/run-keybinding-collision-tests)
(test-guards/run-dashboard-tests)
(test-guards/run-subsystem-isolation-tests)
(test-guards/run-windows-terminal-tests)
(test-guards/run-ai-backends-tests)
(message "Runtime guard regression tests passed.")
