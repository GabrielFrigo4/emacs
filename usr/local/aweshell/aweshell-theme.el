;;; aweshell-theme.el --- Universal Shell Themes for Aweshell -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Aweshell Theme Engine (Multi, Multi-Mini, Single, Single-Mini)
;; ----------------------------------------------------------------

(require 'esh-opt)
(require 'em-dirs)
(require 'cl-lib)
(require 'subr-x)
(require 'seq)
(autoload 'vc-git-branches "vc-git")

(defgroup aweshell-theme nil
  "Universal Shell prompt themes (`multi', `multi-mini', `single', `single-mini')."
  :group 'aweshell)

(defcustom aweshell/theme-show-local-working-directory t
  "Searching Git status on remote (TRAMP) directories can be slow.
Set to t to restrict Git inspection to local directories only."
  :group 'aweshell-theme
  :type 'boolean)

(defcustom aweshell/theme-path-style 'basename
  "Prompt directory display style (`basename', `fish', `full')."
  :group 'aweshell-theme
  :type '(choice (const :tag "basename-style-dir-name" basename)
                 (const :tag "fish-style-dir-name" fish)
                 (const :tag "full-dir-name" full)))

;;; ================================
;;; FACES FOR GUI AND RAW TTY
;;; ================================

(defface aweshell/theme-delimiter-face
  '((((class color) (min-colors 256)) (:foreground "#6272a4" :weight bold))
    (t (:foreground "brightblack" :weight bold)))
  "Face for prompt structural delimiters."
  :group 'aweshell-theme)

(defface aweshell/theme-blue-face
  '((((class color) (min-colors 256)) (:foreground "#7aa2f7" :weight bold))
    (t (:foreground "blue" :weight bold)))
  "Face for blue icons and accents."
  :group 'aweshell-theme)

(defface aweshell/theme-magenta-face
  '((((class color) (min-colors 256)) (:foreground "#bb9af7" :weight bold))
    (t (:foreground "magenta" :weight bold)))
  "Face for OS, shell, host, and Git branch names."
  :group 'aweshell-theme)

(defface aweshell/theme-green-face
  '((((class color) (min-colors 256)) (:foreground "#9ece6a" :weight bold))
    (t (:foreground "green" :weight bold)))
  "Face for user name, time, and date."
  :group 'aweshell-theme)

(defface aweshell/theme-yellow-face
  '((((class color) (min-colors 256)) (:foreground "#e0af68" :weight bold))
    (t (:foreground "yellow" :weight bold)))
  "Face for directory icon, TTY directory path, and Git dirty marker."
  :group 'aweshell-theme)

(defface aweshell/theme-cyan-face
  '((((class color) (min-colors 256)) (:foreground "#7dcfff" :weight bold))
    (t (:foreground "cyan" :weight bold)))
  "Face for directory name and TTY prompt symbol."
  :group 'aweshell-theme)

(defface aweshell/theme-red-face
  '((((class color) (min-colors 256)) (:foreground "#f7768e" :weight bold))
    (t (:foreground "red" :weight bold)))
  "Face for root user and Git icon/branch in TTY."
  :group 'aweshell-theme)

;;; ================================
;;; PATH AND TRAMP HELPERS
;;; ================================

(defun aweshell/theme-colorize-with-face (str face)
  "Return STR propertized with FACE."
  (propertize (or str "") 'face face 'rear-nonsticky t))

(defun aweshell/theme-pwd ()
  "Return the current Eshell working directory."
  (abbreviate-file-name (eshell/pwd)))

(defun aweshell/theme-remote-p ()
  "Return non-nil if current directory is remote via TRAMP."
  (file-remote-p default-directory))

(defun aweshell/theme-remote-user ()
  "Return remote user name."
  (or (file-remote-p default-directory 'user) (user-login-name)))

(defun aweshell/theme-remote-host ()
  "Return remote host name without domain."
  (car (split-string
        (or (file-remote-p default-directory 'host) (system-name))
        "\\.")))

(defun aweshell/theme-fish-path (path &optional max-len)
  "Return a shortened fish-style representation of PATH."
  (let* ((components (split-string (abbreviate-file-name path) "/"))
         (len (+ (1- (length components))
                 (cl-reduce '+ components :key 'length)))
         (str ""))
    (while (and (> len (or max-len 30))
                (cdr components))
      (setq str (concat str
                        (cond ((= 0 (length (car components))) "/")
                              ((= 1 (length (car components)))
                               (concat (car components) "/"))
                              (t
                               (if (string= "." (string (elt (car components) 0)))
                                   (concat (substring (car components) 0 2) "/")
                                 (string (elt (car components) 0) ?/)))))
            len (- len (1- (length (car components))))
            components (cdr components)))
    (concat str (cl-reduce (lambda (a b) (concat a "/" b)) components))))

(defun aweshell/theme-basename-path (path)
  "Return compact basename of PATH matching Universal Shell (`~', `/', or basename)."
  (let ((clean (directory-file-name (abbreviate-file-name path))))
    (cond
     ((string= clean "~") "~")
     ((or (string= clean "") (string= clean "/")) "/")
     (t (file-name-nondirectory clean)))))

(defun aweshell/theme-format-pwd ()
  "Format current directory according to `aweshell/theme-path-style'."
  (let ((pwd (aweshell/theme-pwd)))
    (pcase aweshell/theme-path-style
      ('basename (aweshell/theme-basename-path pwd))
      ('fish     (aweshell/theme-fish-path pwd))
      ('full     pwd)
      (_         (aweshell/theme-basename-path pwd)))))

;;; ================================
;;; VCS REPOSITORY HELPERS (GIT & GOT)
;;; ================================

(defun aweshell/theme-git-root ()
  "Return Git repository root directory or nil."
  (when (and (executable-find "git")
             (or (not aweshell/theme-show-local-working-directory)
                 (not (aweshell/theme-remote-p))))
    (locate-dominating-file default-directory ".git")))

(defun aweshell/theme-git-p ()
  "Return non-nil when inside a Git repository."
  (not (null (aweshell/theme-git-root))))

(defun aweshell/theme-got-root ()
  "Return Got worktree `.got' directory path or nil."
  (when (or (not aweshell/theme-show-local-working-directory)
            (not (aweshell/theme-remote-p)))
    (let ((cur (expand-file-name default-directory)))
      (catch 'found
        (while (and cur (not (string-empty-p cur)))
          (let ((got-dir (expand-file-name ".got" cur)))
            (when (or (file-directory-p got-dir)
                      (file-exists-p (expand-file-name "base-commit" got-dir)))
              (throw 'found got-dir)))
          (let ((parent (file-name-directory (directory-file-name cur))))
            (if (or (null parent) (string-equal parent cur))
                (throw 'found nil)
              (setq cur parent))))))))

(defun aweshell/theme--run-process (program &rest args)
  "Run PROGRAM with ARGS silently via `call-process' and return trimmed stdout."
  (when (executable-find program)
    (condition-case nil
        (with-temp-buffer
          (when (zerop (apply #'call-process program nil (list (current-buffer) nil) nil args))
            (string-trim (buffer-string))))
      (error nil))))

(defun aweshell/theme-got-branch ()
  "Return current Got worktree branch or nil."
  (when-let* ((got-root (aweshell/theme-got-root)))
    (let* ((head-ref (expand-file-name "head-ref" got-root))
           (raw (when (file-readable-p head-ref)
                  (string-trim
                   (with-temp-buffer
                     (insert-file-contents head-ref)
                     (buffer-string))))))
      (cond
       ((and raw (not (string-empty-p raw)))
        (replace-regexp-in-string "\\`refs/\\(heads\\|remotes\\)/" "" raw))
       ((executable-find "got")
        (let ((info (or (aweshell/theme--run-process "got" "info") "")))
          (when (string-match "work tree branch\\(?: reference\\)?: .*?/\\([^/\n]+\\)$" info)
            (match-string 1 info))))))))

(defun aweshell/theme-got-dirty-p ()
  "Return non-nil when active Got worktree has uncommitted modifications."
  (when (and (aweshell/theme-got-root)
             (executable-find "got"))
    (let ((st (or (aweshell/theme--run-process "got" "status") "")))
      (string-match-p "^[MADRC!~]" st))))

(defun aweshell/theme-git-branch ()
  "Return current Git or Got branch (with dirty fallback)."
  (if (aweshell/theme-git-p)
      (let ((branch (car (vc-git-branches))))
        (cond
         ((null branch)
          (let ((head (or (aweshell/theme--run-process "git" "rev-parse" "--short" "HEAD") "")))
            (unless (string-empty-p head)
              (concat "HEAD@" head))))
         ((string-match "^(HEAD detached at \\(.+\\))$" branch)
          (concat "HEAD@" (match-string 1 branch)))
         (t branch)))
    (aweshell/theme-got-branch)))

(defun aweshell/theme-git-dirty-p ()
  "Return non-nil if current Git or Got working tree has uncommitted changes."
  (cond
   ((aweshell/theme-git-p)
    (let ((st (or (aweshell/theme--run-process
                   "git" "status" "--porcelain=v1" "-uno" "--ignore-submodules=dirty")
                  "")))
      (not (string-empty-p st))))
   ((aweshell/theme-got-root)
    (aweshell/theme-got-dirty-p))))

(defun aweshell/theme--tty-shell-label ()
  "Return Raw TTY prompt label incorporating active `MSYSTEM' when present."
  (let ((msys (getenv "MSYSTEM")))
    (if (and (stringp msys) (not (string-empty-p msys)))
        (format "%s/aweshell" msys)
      "aweshell")))

(defun aweshell/theme--msystem-segment ()
  "Return MSYS2 environment badge string for GUI/PTY prompts when `MSYSTEM' is active."
  (let ((msys (getenv "MSYSTEM")))
    (if (and (stringp msys) (not (string-empty-p msys)))
        (concat
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face msys 'aweshell/theme-magenta-face)
         " ")
      "")))

;;; ================================
;;; UNIVERSAL SHELL THEME ENGINE
;;; ================================

(defconst aweshell/theme-prompt-regexp
  "^\\(?:└─ \\|.*\\(?:\\|[#$]\\) \\)"
  "Regular expression matching Aweshell prompts across the 2x2 theme matrix.")

(defvar aweshell/theme--os-full
  (format "GNU Emacs %s" emacs-version)
  "Full Emacs version label for the `multi' prompt header.")

(defvar aweshell/theme--os-short
  "Emacs"
  "Compact Emacs label for `multi-mini', `single', and `single-mini' prompts.")

(defun aweshell/theme--context ()
  "Collect common prompt metadata for Universal Shell themes."
  (let* ((frame (selected-frame))
         (cells (display-color-cells frame))
         (is-raw (or (and (fboundp 'display-raw-tty-p) (display-raw-tty-p frame))
                     (and (> cells 0) (< cells 256))))
         (is-root (= (user-uid) 0))
         (user (if is-root
                   "root"
                 (if (aweshell/theme-remote-p)
                     (aweshell/theme-remote-user)
                   (user-login-name))))
         (host (if (aweshell/theme-remote-p)
                   (aweshell/theme-remote-host)
                 (car (split-string (system-name) "\\."))))
         (pwd (aweshell/theme-format-pwd))
         (branch (aweshell/theme-git-branch))
         (dirty (and branch (aweshell/theme-git-dirty-p)))
         (user-face (if is-root
                        (if is-raw 'aweshell/theme-red-face 'aweshell/theme-magenta-face)
                      'aweshell/theme-green-face))
         (user-icon-face (if is-root 'aweshell/theme-red-face 'aweshell/theme-blue-face))
         (term-face (if is-root 'aweshell/theme-red-face 'aweshell/theme-blue-face))
         (sym (if is-root "#" "$"))
         (sym-face (if is-root 'aweshell/theme-red-face 'aweshell/theme-cyan-face)))
    (list :is-raw is-raw
          :is-root is-root
          :user user
          :host host
          :pwd pwd
          :branch branch
          :dirty dirty
          :user-face user-face
          :user-icon-face user-icon-face
          :term-face term-face
          :sym sym
          :sym-face sym-face)))

(defun aweshell/theme--tty-git-str (branch dirty)
  "Format Raw TTY VCS suffix from BRANCH and DIRTY flag."
  (if branch
      (concat
       " "
       (aweshell/theme-colorize-with-face "(" 'aweshell/theme-blue-face)
       (aweshell/theme-colorize-with-face branch 'aweshell/theme-red-face)
       (if dirty (aweshell/theme-colorize-with-face "*" 'aweshell/theme-yellow-face) "")
       (aweshell/theme-colorize-with-face ")" 'aweshell/theme-blue-face))
    ""))

(defun aweshell/theme--pty-git-str (branch dirty &optional inline-p prefix)
  "Format GUI/PTY VCS segment for BRANCH and DIRTY.
When INLINE-P is non-nil, emit compact inline segment without outer capsule.
Optional PREFIX prepends a separator character before the capsule."
  (if (not branch)
      ""
    (let ((core (concat
                 (aweshell/theme-colorize-with-face "󰊢 " 'aweshell/theme-red-face)
                 (aweshell/theme-colorize-with-face branch 'aweshell/theme-magenta-face)
                 (if dirty (aweshell/theme-colorize-with-face "*" 'aweshell/theme-yellow-face) ""))))
      (if inline-p
          (concat " " core)
        (concat
         (or prefix " ")
         (aweshell/theme-colorize-with-face "" 'aweshell/theme-delimiter-face)
         core
         (aweshell/theme-colorize-with-face "" 'aweshell/theme-delimiter-face))))))

(defun aweshell/theme--render-tty-single (ctx)
  "Render the Raw TTY `single' prompt from CTX."
  (let ((user (plist-get ctx :user))
        (host (plist-get ctx :host))
        (pwd (plist-get ctx :pwd))
        (user-face (plist-get ctx :user-face))
        (sym (plist-get ctx :sym))
        (sym-face (plist-get ctx :sym-face))
        (git-str (aweshell/theme--tty-git-str
                  (plist-get ctx :branch) (plist-get ctx :dirty))))
    (concat
     (aweshell/theme-colorize-with-face user user-face)
     (aweshell/theme-colorize-with-face "@" 'aweshell/theme-blue-face)
     (aweshell/theme-colorize-with-face host 'aweshell/theme-magenta-face)
     " "
     (aweshell/theme-colorize-with-face "(" 'aweshell/theme-blue-face)
     (aweshell/theme-colorize-with-face (aweshell/theme--tty-shell-label) 'aweshell/theme-cyan-face)
     (aweshell/theme-colorize-with-face ")" 'aweshell/theme-blue-face)
     (aweshell/theme-colorize-with-face ":[" 'aweshell/theme-delimiter-face)
     (aweshell/theme-colorize-with-face pwd 'aweshell/theme-yellow-face)
     (aweshell/theme-colorize-with-face "]" 'aweshell/theme-delimiter-face)
     git-str
     " "
     (aweshell/theme-colorize-with-face sym sym-face)
     " ")))

(defun aweshell/theme--render-tty-single-mini (ctx)
  "Render the Raw TTY `single-mini' prompt from CTX."
  (let ((pwd (plist-get ctx :pwd))
        (sym (plist-get ctx :sym))
        (sym-face (plist-get ctx :sym-face))
        (git-str (aweshell/theme--tty-git-str
                  (plist-get ctx :branch) (plist-get ctx :dirty))))
    (concat
     (aweshell/theme-colorize-with-face "(" 'aweshell/theme-blue-face)
     (aweshell/theme-colorize-with-face (aweshell/theme--tty-shell-label) 'aweshell/theme-cyan-face)
     (aweshell/theme-colorize-with-face ")" 'aweshell/theme-blue-face)
     (aweshell/theme-colorize-with-face ":[" 'aweshell/theme-delimiter-face)
     (aweshell/theme-colorize-with-face pwd 'aweshell/theme-yellow-face)
     (aweshell/theme-colorize-with-face "]" 'aweshell/theme-delimiter-face)
     git-str
     " "
     (aweshell/theme-colorize-with-face sym sym-face)
     " ")))

(defun aweshell/theme-multi ()
  "Canonical Universal Shell `multi' theme.
Renders 3-line Powerline/Nerd-Font prompt in GUI/PTY and automatically
adapts to the `single' ASCII layout on Raw TTYs (< 256 colors)."
  (setq eshell-prompt-regexp aweshell/theme-prompt-regexp)
  (let ((ctx (aweshell/theme--context)))
    (if (plist-get ctx :is-raw)
        (aweshell/theme--render-tty-single ctx)
      (let* ((user (plist-get ctx :user))
             (pwd (plist-get ctx :pwd))
             (user-face (plist-get ctx :user-face))
             (user-icon-face (plist-get ctx :user-icon-face))
             (term-face (plist-get ctx :term-face))
             (time-str (format-time-string "%H:%M:%S" (current-time)))
             (date-str (format-time-string "%d/%m/%y" (current-time)))
             (delim 'aweshell/theme-delimiter-face)
             (git-str (aweshell/theme--pty-git-str
                       (plist-get ctx :branch) (plist-get ctx :dirty))))
        (concat
         "\n"
         (aweshell/theme-colorize-with-face "" delim)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face aweshell/theme--os-full 'aweshell/theme-magenta-face)
         " "
         (aweshell/theme--msystem-segment)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face "aweshell" 'aweshell/theme-magenta-face)
         (aweshell/theme-colorize-with-face "" delim)
         "\n"
         (aweshell/theme-colorize-with-face "┌──" delim)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face time-str 'aweshell/theme-green-face)
         (aweshell/theme-colorize-with-face "─" delim)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face date-str 'aweshell/theme-green-face)
         (aweshell/theme-colorize-with-face "─" delim)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-yellow-face)
         (aweshell/theme-colorize-with-face pwd 'aweshell/theme-cyan-face)
         (aweshell/theme-colorize-with-face "─ " delim)
         (aweshell/theme-colorize-with-face " " user-icon-face)
         (aweshell/theme-colorize-with-face user user-face)
         (aweshell/theme-colorize-with-face "" delim)
         git-str
         "\n"
         (aweshell/theme-colorize-with-face "└─" delim)
         (aweshell/theme-colorize-with-face "" term-face)
         " ")))))

(defun aweshell/theme-multi-mini ()
  "Canonical Universal Shell `multi-mini' theme.
Renders 2-line tree Powerline prompt in GUI/PTY and adapts to
the `single' ASCII layout on Raw TTYs (< 256 colors)."
  (setq eshell-prompt-regexp aweshell/theme-prompt-regexp)
  (let ((ctx (aweshell/theme--context)))
    (if (plist-get ctx :is-raw)
        (aweshell/theme--render-tty-single ctx)
      (let* ((is-root (plist-get ctx :is-root))
             (user (plist-get ctx :user))
             (pwd (plist-get ctx :pwd))
             (user-face (plist-get ctx :user-face))
             (user-icon-face (plist-get ctx :user-icon-face))
             (term-face (plist-get ctx :term-face))
             (delim 'aweshell/theme-delimiter-face)
             (root-str (if is-root
                           (concat
                            (aweshell/theme-colorize-with-face "─" delim)
                            (aweshell/theme-colorize-with-face " " user-icon-face)
                            (aweshell/theme-colorize-with-face user user-face)
                            (aweshell/theme-colorize-with-face "" delim))
                         ""))
             (git-str (aweshell/theme--pty-git-str
                       (plist-get ctx :branch)
                       (plist-get ctx :dirty)
                       nil
                       (aweshell/theme-colorize-with-face "─" delim))))
        (concat
         "\n"
         (aweshell/theme-colorize-with-face "┌─" delim)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face aweshell/theme--os-short 'aweshell/theme-magenta-face)
         " "
         (aweshell/theme--msystem-segment)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face "aweshell" 'aweshell/theme-magenta-face)
         (aweshell/theme-colorize-with-face "─" delim)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-yellow-face)
         (aweshell/theme-colorize-with-face pwd 'aweshell/theme-cyan-face)
         (aweshell/theme-colorize-with-face "" delim)
         root-str
         git-str
         "\n"
         (aweshell/theme-colorize-with-face "└─" delim)
         (aweshell/theme-colorize-with-face "" term-face)
         " ")))))

(defun aweshell/theme-single ()
  "Canonical Universal Shell `single' theme.
Single-line environment badge + open body in GUI/PTY and structured ASCII `single' in Raw TTY."
  (setq eshell-prompt-regexp aweshell/theme-prompt-regexp)
  (let ((ctx (aweshell/theme--context)))
    (if (plist-get ctx :is-raw)
        (aweshell/theme--render-tty-single ctx)
      (let* ((pwd (plist-get ctx :pwd))
             (term-face (plist-get ctx :term-face))
             (delim 'aweshell/theme-delimiter-face)
             (git-str (aweshell/theme--pty-git-str
                       (plist-get ctx :branch) (plist-get ctx :dirty) t)))
        (concat
         (aweshell/theme-colorize-with-face "" delim)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face aweshell/theme--os-short 'aweshell/theme-magenta-face)
         " "
         (aweshell/theme--msystem-segment)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face "aweshell" 'aweshell/theme-magenta-face)
         (aweshell/theme-colorize-with-face " " delim)
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-yellow-face)
         (aweshell/theme-colorize-with-face pwd 'aweshell/theme-cyan-face)
         git-str
         " "
         (aweshell/theme-colorize-with-face "" term-face)
         " ")))))

(defun aweshell/theme-single-mini ()
  "Canonical Universal Shell `single-mini' theme.
Capsule-free single-line prompt in GUI/PTY and compact ASCII in Raw TTY."
  (setq eshell-prompt-regexp aweshell/theme-prompt-regexp)
  (let ((ctx (aweshell/theme--context)))
    (if (plist-get ctx :is-raw)
        (aweshell/theme--render-tty-single-mini ctx)
      (let* ((pwd (plist-get ctx :pwd))
             (term-face (plist-get ctx :term-face))
             (git-str (aweshell/theme--pty-git-str
                       (plist-get ctx :branch) (plist-get ctx :dirty) t)))
        (concat
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-blue-face)
         (aweshell/theme-colorize-with-face "aweshell" 'aweshell/theme-magenta-face)
         " "
         (aweshell/theme-colorize-with-face " " 'aweshell/theme-yellow-face)
         (aweshell/theme-colorize-with-face pwd 'aweshell/theme-cyan-face)
         git-str
         " "
         (aweshell/theme-colorize-with-face "" term-face)
         " ")))))

(provide 'aweshell-theme)
;;; aweshell-theme.el ends here
