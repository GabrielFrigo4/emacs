;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs System Macros
;; ----------------------------------------------------------------

(defun system-is-unix-p ()
  "Return true if the system is generic Unix-like (Linux, BSD, illumos, macOS)."
  (memq system-type '(gnu gnu/linux gnu/kfreebsd berkeley-unix usg-unix-v darwin android)))

(defun system-is-bsd-p ()
  "Return true if the system is any BSD variant."
  (memq system-type '(berkeley-unix gnu/kfreebsd)))

(defun system-is-openbsd-p ()
  "Return true if the system is OpenBSD."
  (and (eq system-type 'berkeley-unix)
       (boundp 'system-configuration)
       (string-match-p "openbsd" system-configuration)))

(defun system-is-netbsd-p ()
  "Return true if the system is NetBSD."
  (and (eq system-type 'berkeley-unix)
       (boundp 'system-configuration)
       (string-match-p "netbsd" system-configuration)))

(defun system-is-illumos-p ()
  "Return true if the system is illumos/Solaris (SunOS)."
  (or (eq system-type 'usg-unix-v)
      (and (boundp 'system-configuration)
           (string-match-p "solaris\\|illumos\\|sunos" system-configuration))))

(defun system-is-freebsd-p ()
  "Return true if the system is FreeBSD."
  (or (eq system-type 'gnu/kfreebsd)
      (and (eq system-type 'berkeley-unix)
           (not (system-is-openbsd-p))
           (not (system-is-netbsd-p))
           (not (system-is-illumos-p)))))

(defmacro when-system (type &rest body)
  "Execute BODY when `system-type' equals TYPE."
  (declare (indent defun))
  `(when (eq system-type ',type) ,@body))

(defmacro when-gnu (&rest body)
  "Execute BODY when running under GNU/Hurd."
  `(when-system gnu ,@body))

(defmacro when-linux (&rest body)
  "Execute BODY when running under GNU/Linux."
  `(when-system gnu/linux ,@body))

(defmacro when-kfreebsd (&rest body)
  "Execute BODY when running under GNU/kFreeBSD."
  `(when-system gnu/kfreebsd ,@body))

(defmacro when-darwin (&rest body)
  "Execute BODY when running under macOS (Darwin)."
  `(when-system darwin ,@body))

(defmacro when-bsd (&rest body)
  "Execute BODY when running under BSD (Berkeley Unix)."
  `(when-system berkeley-unix ,@body))

(defmacro when-freebsd (&rest body)
  "Execute BODY when running under FreeBSD."
  `(when (system-is-freebsd-p) ,@body))

(defmacro when-openbsd (&rest body)
  "Execute BODY when running under OpenBSD."
  `(when (system-is-openbsd-p) ,@body))

(defmacro when-netbsd (&rest body)
  "Execute BODY when running under NetBSD."
  `(when (system-is-netbsd-p) ,@body))

(defmacro when-unix (&rest body)
  "Execute BODY when running under a Unix-like system."
  `(when (system-is-unix-p) ,@body))

(defmacro when-msdos (&rest body)
  "Execute BODY when running under MS-DOS."
  `(when-system ms-dos ,@body))

(defmacro when-windows (&rest body)
  "Execute BODY when running under Windows (windows-nt)."
  `(when-system windows-nt ,@body))

(defmacro when-cygwin (&rest body)
  "Execute BODY when running under Cygwin."
  `(when-system cygwin ,@body))

(defmacro when-haiku (&rest body)
  "Execute BODY when running under Haiku OS."
  `(when-system haiku ,@body))

(defmacro when-android (&rest body)
  "Execute BODY when running under Android."
  `(when-system android ,@body))

(defmacro if-system (type &rest body)
  "Evaluate first of BODY if `system-type' equals TYPE, otherwise rest."
  (declare (indent defun))
  `(if (eq system-type ',type) ,@body))

(defmacro if-gnu (&rest body)
  "Conditional execution based on GNU/Hurd runtime for BODY."
  `(if-system gnu ,@body))

(defmacro if-linux (&rest body)
  "Conditional execution based on GNU/Linux runtime for BODY."
  `(if-system gnu/linux ,@body))

(defmacro if-kfreebsd (&rest body)
  "Conditional execution based on GNU/kFreeBSD runtime for BODY."
  `(if-system gnu/kfreebsd ,@body))

(defmacro if-darwin (&rest body)
  "Conditional execution based on macOS (Darwin) runtime for BODY."
  `(if-system darwin ,@body))

(defmacro if-bsd (&rest body)
  "Conditional execution based on BSD runtime for BODY."
  `(if-system berkeley-unix ,@body))

(defmacro if-freebsd (&rest body)
  "Conditional execution based on FreeBSD runtime for BODY."
  `(if (system-is-freebsd-p) ,@body))

(defmacro if-openbsd (&rest body)
  "Conditional execution based on OpenBSD runtime for BODY."
  `(if (system-is-openbsd-p) ,@body))

(defmacro if-netbsd (&rest body)
  "Conditional execution based on NetBSD runtime for BODY."
  `(if (system-is-netbsd-p) ,@body))

(defmacro if-unix (&rest body)
  "Conditional execution based on Unix-like runtime for BODY."
  `(if (system-is-unix-p) ,@body))

(defmacro if-msdos (&rest body)
  "Conditional execution based on MS-DOS runtime for BODY."
  `(if-system ms-dos ,@body))

(defmacro if-windows (&rest body)
  "Conditional execution based on Windows NT runtime for BODY."
  `(if-system windows-nt ,@body))

(defmacro if-cygwin (&rest body)
  "Conditional execution based on Cygwin runtime for BODY."
  `(if-system cygwin ,@body))

(defmacro if-haiku (&rest body)
  "Conditional execution based on Haiku OS runtime for BODY."
  `(if-system haiku ,@body))

(defmacro if-android (&rest body)
  "Conditional execution based on Android runtime for BODY."
  `(if-system android ,@body))

;;; ================================
;;; HARDWARE & DISPLAY DETECTION
;;; ================================

(defun display-pgtk-p (&optional frame)
  "Return non-nil if FRAME is running Pure GTK (PGTK) under Wayland."
  (let ((target (or frame (selected-frame))))
    (and (frame-live-p target)
         (eq (framep target) 'pgtk))))

(defun display-x11-p (&optional frame)
  "Return non-nil if FRAME is running under the X11 window system."
  (let ((target (or frame (selected-frame))))
    (and (frame-live-p target)
         (eq (framep target) 'x))))

(defun display-w32-p (&optional frame)
  "Return non-nil if FRAME is running under Windows native GUI (w32)."
  (let ((target (or frame (selected-frame))))
    (and (frame-live-p target)
         (eq (framep target) 'w32))))

(defun display-tty-p (&optional frame)
  "Return non-nil if FRAME is running in a text terminal (TTY, no window system)."
  (let ((target (or frame (selected-frame))))
    (and (frame-live-p target)
         (not (display-graphic-p target)))))

(defun display-raw-tty-p (&optional frame)
  "Return non-nil if FRAME is running in a raw kernel console TTY."
  (let ((target (or frame (selected-frame))))
    (when (and (frame-live-p target)
               (not (display-graphic-p target)))
      (let* ((env-truthy-p
              (lambda (var)
                (let ((val (getenv var target)))
                  (and (stringp val)
                       (member (downcase val) '("1" "true" "yes"))))))
             (env-nonempty-p
              (lambda (var)
                (let ((val (getenv var target)))
                  (and (stringp val)
                       (not (string= val ""))))))
             (raw-env-p (or (funcall env-truthy-p "RAW_TTY")
                            (funcall env-truthy-p "LC_RAW_TTY")
                            (funcall env-truthy-p "UNIVERSAL_RAW_TTY")))
             (gui-env-p (or (funcall env-nonempty-p "DISPLAY")
                            (funcall env-nonempty-p "WAYLAND_DISPLAY")
                            (funcall env-nonempty-p "TERM_PROGRAM")
                            (funcall env-nonempty-p "KONSOLE_VERSION")
                            (funcall env-nonempty-p "WT_SESSION")))
             (tty-dev (and (fboundp 'frame-terminal)
                           (fboundp 'terminal-name)
                           (terminal-name (frame-terminal target))))
             (term (or (and (fboundp 'tty-type) (tty-type target))
                       (getenv "TERM" target)
                       ""))
             (cells (display-color-cells target)))
        (cond
         ((funcall env-truthy-p "FORCE_RAW_TTY") t)
         ((and gui-env-p (not raw-env-p)) nil)
         (raw-env-p t)
         ((and (stringp tty-dev)
               (string-match-p "^/dev/\\(?:ttyv\\|tty[0-9]\\|console\\)" tty-dev))
          t)
         ((and (> cells 0) (< cells 256)) t)
         ((member term '("linux" "cons25" "vt100" "vt220" "wsvt25" "wsvt25m")) t)
         (t nil))))))

(defun display-graphic-p* (&optional frame)
  "Return non-nil if FRAME is running in any graphical window system."
  (let ((target (or frame (selected-frame))))
    (and (frame-live-p target)
         (display-graphic-p target)
         t)))

(defun native-compile-p ()
  "Return non-nil if native compilation (libgccjit) is available."
  (featurep 'native-compile))

(defmacro when-pgtk           (&rest body) "Execute BODY under Pure GTK (PGTK) Wayland build." `(when (display-pgtk-p) ,@body))
(defmacro when-x11            (&rest body) "Execute BODY under X11 window system." `(when (display-x11-p) ,@body))
(defmacro when-w32            (&rest body) "Execute BODY under Windows GUI." `(when (display-w32-p) ,@body))
(defmacro when-tty            (&rest body) "Execute BODY in a text terminal." `(when (display-tty-p) ,@body))
(defmacro when-native-compile (&rest body) "Execute BODY when native compilation is available." `(when (native-compile-p) ,@body))

(defmacro if-pgtk           (&rest body) "Conditional execution under PGTK Wayland for BODY." `(if (display-pgtk-p) ,@body))
(defmacro if-x11            (&rest body) "Conditional execution under X11 for BODY." `(if (display-x11-p) ,@body))
(defmacro if-w32            (&rest body) "Conditional execution under Windows GUI for BODY." `(if (display-w32-p) ,@body))
(defmacro if-tty            (&rest body) "Conditional execution in a terminal for BODY." `(if (display-tty-p) ,@body))
(defmacro if-native-compile (&rest body) "Conditional execution when native compilation is present for BODY." `(if (native-compile-p) ,@body))

;;; ================================
;;; NETWORK & LOCAL AI PROBES
;;; ================================

(defun ollama-detect-p ()
  "Detect if Ollama daemon is active on localhost:11434 via TCP probe."
  (condition-case nil
      (let ((proc (make-network-process
                   :name "ollama-probe"
                   :host "127.0.0.1"
                   :service 11434
                   :nowait nil)))
        (delete-process proc)
        t)
    (error nil)))

;;; ================================
;;; UTILITY FUNCTIONS
;;; ================================

(defun async-sleep (seconds)
  "Sleep for SECONDS without freezing Emacs."
  (interactive)
  (let ((end-time (+ (float-time) seconds)))
    (while (< (float-time) end-time)
      (accept-process-output nil (expt 10 -3)))))

(defun treesit/get-mode (mode)
  "Return the tree-sitter equivalent of MODE if `treesit/enable' is non-nil.
Otherwise return MODE."
  (if (and (bound-and-true-p treesit/enable)
           (symbolp mode))
      (let* ((mode-name (symbol-name mode))
             (exception (cdr (assoc mode '((js2-mode . js-ts-mode)
                                           (javascript-mode . js-ts-mode)
                                           (sh-mode . bash-ts-mode)
                                           (conf-toml-mode . toml-ts-mode))))))
        (or exception
            (and (string-match "-mode$" mode-name)
                 (intern (replace-regexp-in-string "-mode$" "-ts-mode" mode-name)))
            mode))
    mode))

;;; ================================
;;; UI FORMATTING & ABBREVIATIONS
;;; ================================

(defconst emacs/ui-abbreviations
  '(("Projects"    . "Proj")
    ("Aweshell"    . "Shell")
    ("Terminal"    . "Term")
    ("Antigravity" . "Agy")
    ("Contest"     . "CP")
    ("Remote"      . "SSH")
    ("Agenda"      . "Agd")
    ("Notes"       . "Note")
    ("Reader"      . "Read")
    ("Manual"      . "Man")
    ("Aweww"       . "Web")
    ("Apps"        . "App")
    ("Browser"     . "Nav")
    ("Files"       . "Dir")
    ("WSL"         . "WSL")
    ("Run"         . "Run")
    ("Debug"       . "Dbg")
    ("Tests"       . "Tst")
    ("Split"       . "Spl")
    ("Timer"       . "Tmr")
    ("Template"    . "Tpl")
    ("Reset"       . "Rst"))
  "Canonical compact abbreviations shared by Dashboard and Contest UIs.")

(defun emacs/ui-abbreviate (label &optional tier)
  "Return LABEL formatted for responsive display TIER (`wide', `compact', `icons')."
  (pcase tier
    ('icons "")
    ('compact (or (cdr (assoc label emacs/ui-abbreviations)) label))
    (_ label)))

(defun emacs/format-help-echo (key title &optional detail right-click)
  "Format tooltip string with KEY, TITLE, optional DETAIL, and RIGHT-CLICK action."
  (let* ((head (if (and (stringp key) (not (string-empty-p key)))
                   (format "[%s] %s" key title)
                 title))
         (body (if (and (stringp detail) (not (string-empty-p detail)))
                   (format "%s — %s" head detail)
                 head)))
    (if (and (stringp right-click) (not (string-empty-p right-click)))
        (format "%s · Clique direito: %s" body right-click)
      body)))

(defun emacs/format-prompt (label &optional default)
  "Format minibuffer prompt from LABEL and optional DEFAULT without nested parens."
  (let* ((clean-label (replace-regexp-in-string "[ \t:]+\\'" "" (or label "")))
         (clean-def (when (and (stringp default) (not (string-empty-p (string-trim default))))
                      (let ((s (string-trim default)))
                        (setq s (replace-regexp-in-string "[ \t]*(\\([^()]*\\))[ \t]*" " · \\1" s))
                        (replace-regexp-in-string "[ \t]+\\'" "" s)))))
    (if clean-def
        (format "%s [%s]: " clean-label clean-def)
      (format "%s: " clean-label))))

(defun indent/all-config-files ()
  "Auto-indent all tracked .el files in Emacs directory asynchronously."
  (interactive)
  (let* ((config-dir (file-name-as-directory user-emacs-directory))
         (default-directory config-dir)
         (git-bin (executable-find "git"))
         (indent-fn
          (lambda (files)
            (if (not files)
                (message "Error: No tracked .el files found.")
              (dolist (file files)
                (let ((full-path (expand-file-name file config-dir)))
                  (when (file-readable-p full-path)
                    (with-current-buffer (find-file-noselect full-path)
                      (let ((inhibit-read-only t))
                        (emacs-lisp-mode)
                        (setq-local tab-width 2)
                        (setq-local indent-tabs-mode nil)
                        (indent-region (point-min) (point-max))
                        (save-buffer)
                        (kill-buffer))))))
              (message "All configuration files auto-indented successfully!")))))
    (if git-bin
        (let ((buf (generate-new-buffer " *git-ls-el*")))
          (make-process
           :name "git-ls-el"
           :buffer buf
           :command (list git-bin "ls-files" "*.el")
           :noquery t
           :sentinel
           (lambda (proc _ev)
             (when (memq (process-status proc) '(exit signal))
               (let ((files (when (and (zerop (process-exit-status proc))
                                       (buffer-live-p buf))
                              (with-current-buffer buf
                                (split-string (buffer-string) "\n" t)))))
                 (when (buffer-live-p buf) (kill-buffer buf))
                 (funcall indent-fn files))))))
      (funcall indent-fn
               (mapcar (lambda (f) (file-relative-name f config-dir))
                       (directory-files-recursively config-dir "\\.el\\'"))))))

(provide 'core)
