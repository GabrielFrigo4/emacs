;;; -*- lexical-binding: t -*-
(require 'cl-lib)
(require 'subr-x)
;; ----------------------------------------------------------------
;; Module: Emacs User Interface Configuration
;; ----------------------------------------------------------------

(when (fboundp 'tooltip-mode)
  (tooltip-mode -1))
(setq x-gtk-use-system-tooltips nil
      use-dialog-box nil
      use-file-dialog nil)

;;; --------------------------------
;;; ICONS
;;; --------------------------------

(defun interface/resolve-nerd-icons-font (&optional frame)
  "Resolve preferred non-monospace Nerd Font family available on FRAME."
  (or (and (fboundp 'typography/find-first-font)
           (typography/find-first-font
            '("Symbols Nerd Font"
              "JetBrainsMono Nerd Font Propo"
              "JetBrainsMono NF"
              "JetBrainsMono Nerd Font"
              "Symbols Nerd Font Mono")
            frame))
      "Symbols Nerd Font"))

(defun interface/nerd-icons-set-font-a (orig-fn &optional font-family frame)
  "Run ORIG-FN with non-mono FONT-FAMILY only when FRAME is graphical."
  (let ((target (or frame (selected-frame))))
    (when (and (frame-live-p target) (display-graphic-p target))
      (let ((resolved (or font-family (interface/resolve-nerd-icons-font target))))
        (when (boundp 'nerd-icons-font-family)
          (setq nerd-icons-font-family resolved))
        (funcall orig-fn resolved target)))))

(defun interface/normalize-nerd-icon (icon)
  "Reorder ICON face plist so `:inherit' precedes `:family' with normal weight."
  (if (and (stringp icon) (> (length icon) 0))
      (let ((props (get-text-property 0 'face icon)))
        (if (and (listp props) (keywordp (car props)))
            (let ((inh (plist-get props :inherit))
                  (fam (plist-get props :family))
                  (hgt (plist-get props :height))
                  (fg (plist-get props :foreground))
                  (bg (plist-get props :background))
                  (normalized (list :weight 'normal)))
              (when bg (setq normalized (append (list :background bg) normalized)))
              (when fg (setq normalized (append (list :foreground fg) normalized)))
              (when hgt (setq normalized (append (list :height hgt) normalized)))
              (when fam (setq normalized (append (list :family fam) normalized)))
              (setq normalized (append (list :inherit inh) normalized))
              (propertize icon 'face normalized 'font-lock-face normalized))
          icon))
    icon))

(use-package nerd-icons
  :ensure (:type git :host github :repo "emacsmirror/nerd-icons" :branch "master")
  :init
  (setq nerd-icons-font-family (interface/resolve-nerd-icons-font))
  :custom
  (nerd-icons-scale-factor 1.2)
  :config
  (setq nerd-icons-font-family (interface/resolve-nerd-icons-font))
  (when (fboundp 'nerd-icons-set-font)
    (advice-add 'nerd-icons-set-font :around #'interface/nerd-icons-set-font-a))
  (dolist (fn '(nerd-icons-ipsicon
                nerd-icons-octicon
                nerd-icons-pomicon
                nerd-icons-powerline
                nerd-icons-faicon
                nerd-icons-wicon
                nerd-icons-sucicon
                nerd-icons-devicon
                nerd-icons-codicon
                nerd-icons-flicon
                nerd-icons-mdicon))
    (when (fboundp fn)
      (advice-add fn :filter-return #'interface/normalize-nerd-icon))))

;;; --------------------------------
;;; THEMES
;;; --------------------------------

(setq frame-background-mode 'dark)

(defun interface/ensure-dark-background (&optional frame)
  "Ensure FRAME uses dark background mode for optimal contrast."
  (let ((target (or frame (selected-frame))))
    (when (frame-live-p target)
      (with-selected-frame target
        (set-frame-parameter target 'background-mode 'dark)
        (when (display-graphic-p target)
          (set-frame-parameter target 'background-color "#1e1e1e")
          (set-frame-parameter target 'foreground-color "#d4d4d4"))
        (when (fboundp 'frame-set-background-mode)
          (frame-set-background-mode target))))))

(add-hook 'tty-setup-hook #'interface/ensure-dark-background)
(add-hook 'after-make-frame-functions #'interface/ensure-dark-background)

(defun interface/menu-face-colors (&optional frame)
  "Return (BG . FG) colors for menu and tool-bar on FRAME desktop flavor."
  (let* ((target (and (frame-live-p frame) frame))
         (de (downcase (or (getenv "XDG_CURRENT_DESKTOP" target)
                           (getenv "XDG_SESSION_DESKTOP" target)
                           (getenv "DESKTOP_SESSION" target)
                           "")))
         (flv (or (seq-some (lambda (pair)
                              (and (string-match-p (car pair) de) (cdr pair)))
                            '(("kde\\|plasma" . "kde") ("gnome" . "gnome") ("mate" . "mate")
                              ("cinnamon" . "cinnamon") ("xfce" . "xfce") ("lxqt" . "lxqt")
                              ("lxde" . "lxde") ("budgie" . "budgie") ("pantheon" . "pantheon")
                              ("deepin\\|dde" . "deepin") ("cosmic" . "cosmic")))
                  (and (fboundp 'emacs/detect-desktop-environment)
                       (emacs/detect-desktop-environment))
                  "adwaita"))
         (theme (downcase (or (getenv "GTK_THEME" target) ""))))
    (cond
     ((or (string-match-p "breeze" theme) (member flv '("kde" "lxqt")))
      '("#232629" . "#eff0f1"))
     ((or (string-match-p "greybird" theme) (equal flv "xfce"))
      '("#393f3f" . "#e0e0e0"))
     ((or (string-match-p "mint" theme) (equal flv "cinnamon"))
      '("#2f2f2f" . "#f0f0f0"))
     ((or (string-match-p "mate\\|blackmate" theme) (equal flv "mate"))
      '("#2d2d2d" . "#dfdfdf"))
     ((or (string-match-p "cosmic" theme) (equal flv "cosmic"))
      '("#22242b" . "#fbfbfe"))
     ((or (string-match-p "deepin" theme) (equal flv "deepin"))
      '("#252525" . "#e8e8e8"))
     (t
      '("#1e1e1e" . "#d4d4d4")))))

(use-package doom-themes
  :ensure (:type git :host github :repo "doomemacs/themes" :branch "master")
  :init
  (setq frame-background-mode 'dark)
  (interface/ensure-dark-background)
  (with-eval-after-load 'doom-themes-base
    (when (boundp 'doom-themes-base-faces)
      (when-let* ((face-entry (assoc 'gnus-group-news-low-empty doom-themes-base-faces)))
        (setcdr face-entry '(:inherit 'gnus-group-mail-1-empty :weight 'normal)))))
  :config
  (interface/ensure-dark-background)
  (require 'doom-themes-base nil t)
  (when (facep 'gnus-group-news-low)
    (set-face-attribute 'gnus-group-news-low nil :inherit nil))
  (when (facep 'gnus-group-news-low-empty)
    (set-face-attribute 'gnus-group-news-low-empty nil :inherit nil))
  (setq doom-themes-enable-bold t
        doom-themes-enable-italic t)
  (load-theme 'doom-dark+ t)
  (let ((colors (interface/menu-face-colors)))
    (when (facep 'tool-bar)
      (set-face-attribute 'tool-bar nil :background (car colors) :foreground (cdr colors) :box nil))
    (when (facep 'menu)
      (set-face-attribute 'menu nil :background (car colors) :foreground (cdr colors)))
    (when (facep 'scroll-bar)
      (set-face-attribute 'scroll-bar nil :background "#1e1e1e" :foreground "#333333"))
    (when (and (display-graphic-p) (facep 'window-divider))
      (set-face-attribute 'window-divider nil :foreground "#2d2d30")))
  (when (fboundp 'interface/apply-tty-faces)
    (interface/apply-tty-faces))
  (add-hook 'org-mode-hook #'doom-themes-org-config))

(defun interface/apply-theme (&optional frame)
  "Apply dark theme and face attributes to FRAME."
  (let ((target (or frame (selected-frame))))
    (when (frame-live-p target)
      (with-selected-frame target
        (interface/ensure-dark-background target)
        (when (and (custom-theme-p 'doom-dark+)
                   (not (memq 'doom-dark+ custom-enabled-themes)))
          (enable-theme 'doom-dark+)
          (when (fboundp 'interface/apply-tty-faces)
            (interface/apply-tty-faces)))
        (let ((colors (interface/menu-face-colors target)))
          (when (facep 'tool-bar)
            (set-face-attribute 'tool-bar target :background (car colors) :foreground (cdr colors) :box nil))
          (when (facep 'menu)
            (set-face-attribute 'menu target :background (car colors) :foreground (cdr colors)))
          (when (facep 'scroll-bar)
            (set-face-attribute 'scroll-bar target :background "#1e1e1e" :foreground "#333333"))
          (when (and (display-graphic-p target) (facep 'window-divider))
            (set-face-attribute 'window-divider target :foreground "#2d2d30")))))))

(defun interface/doom-modeline-per-frame-icons-a (orig-fn &rest args)
  "Invoke ORIG-FN with ARGS disabling `doom-modeline-icon' on raw TTY frames."
  (let ((doom-modeline-icon
         (and doom-modeline-icon
              (not (and (fboundp 'display-raw-tty-p)
                        (display-raw-tty-p (selected-frame)))))))
    (apply orig-fn args)))

(use-package doom-modeline
  :ensure (:type git :host github :repo "emacsmirror/doom-modeline" :branch "master")
  :init (doom-modeline-mode 1)
  :custom
  (doom-modeline-icon t)
  (doom-modeline-modal-icon t)
  (doom-modeline-height 26)
  (doom-modeline-bar-width 4)
  (doom-modeline-buffer-file-name-style 'truncate-upto-project)
  (doom-modeline-project-detection 'auto)
  (doom-modeline-env-version t)
  (doom-modeline-buffer-encoding t)
  (doom-modeline-indent-info nil)
  (doom-modeline-minor-modes nil)
  :config
  (dolist (fn '(doom-modeline-icon-displayable-p
                doom-modeline-icon
                doom-modeline-icon-for-buffer))
    (when (fboundp fn)
      (advice-add fn :around #'interface/doom-modeline-per-frame-icons-a)))
  (when (boundp 'doom-modeline--modelines)
    (dolist (entry doom-modeline--modelines)
      (let ((fmt-fn (intern-soft (format "doom-modeline-format--%s" (car entry)))))
        (when (functionp fmt-fn)
          (advice-add fmt-fn :around #'interface/doom-modeline-per-frame-icons-a)))))
  (add-to-list 'doom-modeline-mode-alist '(ewm-surface-mode . special))
  (add-to-list 'doom-modeline-mode-alist '(exwm-mode . special))
  (when (member (getenv "EMACS_OS_MODE") '("x11" "wayland"))
    (setq display-time-24hr-format t
          display-time-default-load-average nil)
    (display-time-mode 1)
    (ignore-errors (display-battery-mode 1))))

(defun interface/apply-modeline (&optional frame)
  "Ensure `doom-modeline' is properly initialized on FRAME."
  (let ((target (or frame (selected-frame))))
    (when (frame-live-p target)
      (with-selected-frame target
        (when (fboundp 'doom-modeline-mode)
          (doom-modeline-mode 1))
        (when (fboundp 'force-mode-line-update)
          (force-mode-line-update t))))))

;;; --------------------------------
;;; DASHBOARD FRAME ADAPTER
;;; --------------------------------

(defvar dashboard-buffer-name "*dashboard*"
  "Name of the dashboard buffer.")
(defvar dashboard-startup-banner 'logo
  "Banner style or index displayed on dashboard startup.")
(defvar dashboard-display-icons-p t
  "Non-nil to display icons across dashboard sections.")
(defvar dashboard-icon-type 'nerd-icons
  "Icon provider backend used by the dashboard.")
(defvar dashboard-set-heading-icons t
  "Non-nil to render section heading icons on the dashboard.")
(defvar dashboard-set-file-icons t
  "Non-nil to render file icons in dashboard item lists.")
(defvar dashboard-navigator-buttons nil
  "List of navigator button rows shown on the dashboard.")

(defun interface/has-file-arg-p ()
  "Return non-nil if `command-line-args' contains a target file argument."
  (let ((args (cdr command-line-args))
        (skip-next nil)
        (found nil))
    (while (and args (not found))
      (let ((arg (car args)))
        (cond
         (skip-next
          (setq skip-next nil))
         ((member arg '("-L" "--directory" "-l" "--load" "-f" "--funcall"
                        "--eval" "--execute" "-u" "--user" "-t" "--terminal"
                        "-d" "--display" "--daemon" "--fg-daemon" "--bg-daemon"
                        "--chdir" "--title" "--name" "-xrm" "-fn" "--font"
                        "-bg" "--background-color" "-fg" "--foreground-color"))
          (setq skip-next t))
         ((string-prefix-p "-" arg) nil)
         ((member (file-name-nondirectory arg) '("emacs" "emacs.exe")) nil)
         (t (setq found t))))
      (setq args (cdr args)))
    found))

(defun interface/frame-visual-class (&optional frame)
  "Return visual class symbol (`gui', `tty', or `pty') for FRAME."
  (let ((target (or frame (selected-frame))))
    (cond
     ((not (frame-live-p target)) 'pty)
     ((display-graphic-p target) 'gui)
     ((and (fboundp 'display-raw-tty-p) (display-raw-tty-p target)) 'tty)
     (t 'pty))))

(defun interface/initial-terminal-frame-p (&optional frame)
  "Return non-nil when FRAME belongs to the daemon `initial_terminal'."
  (let* ((target (or frame (selected-frame)))
         (term (and (frame-live-p target)
                    (fboundp 'frame-terminal)
                    (frame-terminal target)))
         (term-name (and term
                         (fboundp 'terminal-name)
                         (terminal-name term))))
    (equal term-name "initial_terminal")))

(defvar-local interface/dashboard--rendered-class nil
  "Visual class symbol (`gui', `pty', or `tty') last rendered in this buffer.")

(defun interface/dashboard--other-class-showing-canonical-p (frame class)
  "Return non-nil if another live frame with class != CLASS shows `*dashboard*'.
FRAME is excluded from the scan."
  (when-let* ((canon (get-buffer "*dashboard*")))
    (seq-some
     (lambda (f)
       (and (frame-live-p f)
            (not (eq f frame))
            (not (interface/initial-terminal-frame-p f))
            (not (eq (interface/frame-visual-class f) class))
            (get-buffer-window canon f)))
     (frame-list))))

(defun interface/dashboard-buffer-name (&optional frame)
  "Return dashboard buffer name for FRAME, preferring single `*dashboard*'.
Allocates a class-scoped buffer only when another live frame of a different
visual class is simultaneously displaying `*dashboard*'."
  (let* ((target (or frame (selected-frame)))
         (class (interface/frame-visual-class target)))
    (if (interface/dashboard--other-class-showing-canonical-p target class)
        (pcase class
          ('gui "*dashboard-gui*")
          ('tty "*dashboard-tty*")
          (_ "*dashboard-pty*"))
      "*dashboard*")))

(defun interface/server-pending-file-p (&optional frame)
  "Return non-nil if `server-clients' has pending buffers for FRAME."
  (let ((target (or frame (selected-frame))))
    (and (boundp 'server-clients)
         (seq-some (lambda (proc)
                     (and (processp proc)
                          (or (null (process-get proc 'frame))
                              (eq (process-get proc 'frame) target))
                          (process-get proc 'buffers)))
                   server-clients))))

(defface interface/dashboard-button-face
  '((((class color) (min-colors 256))
     (:background "#252529"
                  :foreground "#d8dce2"
                  :box (:line-width (-1 . -1) :color "#3a3a42")
                  :weight semi-bold))
    (t (:foreground "cyan" :weight bold)))
  "Face for polished Dashboard navigator chip buttons."
  :group 'faces)

(defface interface/dashboard-button-hover-face
  '((((class color) (min-colors 256))
     (:background "#2c384a"
                  :foreground "#ffffff"
                  :box (:line-width (-1 . -1) :color "#569cd6")))
    (t (:background "blue" :foreground "white")))
  "Face for hovered Dashboard navigator chip buttons."
  :group 'faces)

(defface interface/dashboard-column-heading-face
  '((t (:inherit font-lock-comment-face :weight semi-bold :height 0.85)))
  "Face for Dashboard semantic column headings."
  :group 'faces)

(defface interface/dashboard-key-face
  '((t (:inherit (font-lock-keyword-face interface/dashboard-button-face) :weight semi-bold)))
  "Face for 1-letter quick-key badges on Dashboard buttons."
  :group 'faces)

(defconst interface/dashboard-group-headings
  '("WORK" "READ" "TOOLS" "SYSTEM")
  "Single-word column headings for Dashboard semantic button groups.")

(defun interface/dashboard-icon (fn name face raw-tty)
  "Render proportional Nerd Icon via FN for NAME and FACE unless RAW-TTY."
  (let ((icon (when (and (not raw-tty) (fboundp fn))
                (let ((nerd-icons-scale-factor 1.0))
                  (ignore-errors (funcall fn name :v-adjust -0.02))))))
    (if (and (stringp icon) (not (string-empty-p icon)))
        (let* ((icon-family (or (bound-and-true-p nerd-icons-font-family)
                                (interface/resolve-nerd-icons-font)
                                "Symbols Nerd Font"))
               (merged `(:inherit (,face interface/dashboard-button-face)
                         :family ,icon-family
                         :height 1.05
                         :weight normal)))
          (propertize icon 'face merged 'font-lock-face merged))
      "")))

(defvar-local interface/dashboard--last-tier nil
  "Last responsive width tier rendered in this Dashboard buffer.")

(defun interface/dashboard-width-tier (&optional width)
  "Return responsive Dashboard tier (`wide', `compact', or `icons') for WIDTH."
  (let ((w (or width (window-body-width))))
    (cond
     ((>= w 64) 'wide)
     ((>= w 42) 'compact)
     (t 'icons))))

(defun interface/dashboard--chip-width (btn)
  "Return rendered display width of Dashboard button tuple BTN."
  (let* ((icon (or (car btn) ""))
         (title (or (cadr btn) ""))
         (key (nth 7 btn))
         (icon-w (if (string-empty-p icon) 0 (1+ (string-width icon))))
         (title-w (string-width title))
         (key-w (if (and (stringp key) (not (string-empty-p key)))
                    (+ 3 (string-width key))
                  0)))
    (+ 2 key-w icon-w title-w)))

(defun interface/dashboard-column-count (width col-w &optional max-cols)
  "Return how many columns of width COL-W fit inside WIDTH, up to MAX-COLS."
  (let ((avail (max 1 (- (or width (window-body-width)) 4)))
        (cap (or max-cols 3))
        (step (+ (max 1 col-w) 3)))
    (cond
     ((and (>= cap 3) (>= avail (+ (* 3 col-w) 6))) 3)
     ((and (>= cap 2) (>= avail (+ (* 2 col-w) 3))) 2)
     (t (ignore step) 1))))

(defun interface/dashboard--abbr (label tier)
  "Return LABEL formatted for TIER using `emacs/ui-abbreviate'."
  (if (fboundp 'emacs/ui-abbreviate)
      (emacs/ui-abbreviate label tier)
    label))

(defun interface/dashboard--help (key title &optional detail right-click)
  "Format Dashboard tooltip with KEY, TITLE, DETAIL, and RIGHT-CLICK."
  (if (fboundp 'emacs/format-help-echo)
      (emacs/format-help-echo key title detail right-click)
    (format "[%s] %s" key title)))

(defun interface/dashboard-make-button (icon title help action face raw-tty &optional quick-key)
  "Build a clean Dashboard navigator button tuple without square brackets.
ICON, TITLE, HELP, ACTION, FACE, RAW-TTY, and QUICK-KEY set presentation."
  (let ((btn-face (if raw-tty 'dashboard-navigator face))
        (pad (if raw-tty "" (propertize " " 'face face))))
    (list (if raw-tty "" icon)
          title
          help
          action
          btn-face
          pad
          pad
          quick-key)))

(defun interface/dashboard-navigator-buttons (&optional frame tier)
  "Build per-frame navigator buttons rows for Dashboard on FRAME at TIER."
  (let* ((target (or frame (selected-frame)))
         (raw-tty (eq (interface/frame-visual-class target) 'tty))
         (cur-tier (or tier (if (or raw-tty noninteractive) 'wide (interface/dashboard-width-tier (frame-width target)))))
         (os-wm-p (member (getenv "EMACS_OS_MODE") '("x11" "wayland")))
         (_ (unless raw-tty (require 'nerd-icons nil t)))
         (core-row
          (list
           (interface/dashboard-make-button
            (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-folder_multiple_outline" 'font-lock-type-face raw-tty)
            (interface/dashboard--abbr "Projects" cur-tier)
            (interface/dashboard--help "C-x p p" "Alternar projeto" "abre seletor de projetos")
            (lambda (&rest _)
              (when (fboundp 'project-switch-project)
                (call-interactively #'project-switch-project)))
            'interface/dashboard-button-face raw-tty "p")
           (interface/dashboard-make-button
            (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-console" 'font-lock-string-face raw-tty)
            (interface/dashboard--abbr "Aweshell" cur-tier)
            (interface/dashboard--help "C-c C-a" "Abrir Aweshell" "shell integrado do Emacs")
            (lambda (&rest _)
              (require 'aweshell nil t)
              (if (fboundp 'aweshell/toggle)
                  (aweshell/toggle)
                (eshell)))
            'interface/dashboard-button-face raw-tty "a")
           (interface/dashboard-make-button
            (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-monitor" 'font-lock-keyword-face raw-tty)
            (interface/dashboard--abbr "Terminal" cur-tier)
            (interface/dashboard--help "C-c E" "Abrir terminal" "emulador de terminal")
            (lambda (&rest _)
              (cond
               ((fboundp 'shell/open-terminal) (call-interactively #'shell/open-terminal))
               ((fboundp 'eat) (call-interactively #'eat))))
            'interface/dashboard-button-face raw-tty "t")
           (interface/dashboard-make-button
            (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-robot_outline" 'font-lock-constant-face raw-tty)
            (interface/dashboard--abbr "Antigravity" cur-tier)
            (interface/dashboard--help "M-x agy" "Abrir Antigravity" "assistente de código" "escolher pasta")
            (lambda (&rest _)
              (cond
               ((fboundp 'shell/open-antigravity) (call-interactively #'shell/open-antigravity))
               ((fboundp 'agy) (call-interactively #'agy))))
            'interface/dashboard-button-face raw-tty "i")))
         (wsl-button
          (when (and (eq system-type 'windows-nt) (executable-find "wsl.exe"))
            (interface/dashboard-make-button
             (interface/dashboard-icon 'nerd-icons-flicon "nf-linux-tux" 'font-lock-constant-face raw-tty)
             (interface/dashboard--abbr "WSL" cur-tier)
             (interface/dashboard--help "M-x shell/open-wsl" "Abrir WSL" "abre no Windows Terminal")
             (lambda (&rest _)
               (when (fboundp 'shell/open-wsl)
                 (call-interactively #'shell/open-wsl)))
             'interface/dashboard-button-face raw-tty "l")))
         (apps-row
          (delq nil
                (list
                 (interface/dashboard-make-button
                  (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-earth" 'font-lock-type-face raw-tty)
                  (interface/dashboard--abbr "Aweww" cur-tier)
                  (interface/dashboard--help "M-x aweww" "Abrir navegador web" "navegador interno")
                  (lambda (&rest _)
                    (when (fboundp 'aweww)
                      (call-interactively #'aweww)))
                  'interface/dashboard-button-face raw-tty "w")
                 (when (bound-and-true-p notes/enable)
                   (interface/dashboard-make-button
                    (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-notebook_outline" 'font-lock-function-name-face raw-tty)
                    (interface/dashboard--abbr "Notes" cur-tier)
                    (interface/dashboard--help "C-c o N" "Abrir notas" "caderno rápido em Org-mode")
                    (lambda (&rest _)
                      (when (fboundp 'notes/open)
                        (call-interactively #'notes/open)))
                    'interface/dashboard-button-face raw-tty "n"))
                 (interface/dashboard-make-button
                  (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-book_open_page_variant_outline" 'font-lock-string-face raw-tty)
                  (interface/dashboard--abbr "Reader" cur-tier)
                  (interface/dashboard--help "C-c o R" "Abrir leitor" "livros em PDF, EPUB e DJVU")
                  (lambda (&rest _)
                    (when (fboundp 'apps/open-reader)
                      (call-interactively #'apps/open-reader)))
                  'interface/dashboard-button-face raw-tty "r")
                 (interface/dashboard-make-button
                  (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-book_open_outline" 'font-lock-doc-face raw-tty)
                  (interface/dashboard--abbr "Manual" cur-tier)
                  (interface/dashboard--help "C-c o M" "Abrir manual" "consulta Man, WoMan e Info")
                  (lambda (&rest _)
                    (cond
                     ((fboundp 'mandoc/open-manual) (call-interactively #'mandoc/open-manual))
                     ((fboundp 'man) (call-interactively #'man))))
                  'interface/dashboard-button-face raw-tty "m"))))
         (tools-row
          (delq nil
                (list
                 (when (bound-and-true-p cp/enable)
                   (interface/dashboard-make-button
                    (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-code_braces" 'font-lock-warning-face raw-tty)
                    (interface/dashboard--abbr "Contest" cur-tier)
                    (interface/dashboard--help "C-c C-p o" "Abrir Contest" "caderno multi-linguagem" "escolher linguagem/toolchain")
                    (lambda (&rest _)
                      (cond
                       ((fboundp 'contest)
                        (if current-prefix-arg
                            (call-interactively #'contest)
                          (contest)))
                       ((fboundp 'cp/org) (call-interactively #'cp/org))))
                    'interface/dashboard-button-face raw-tty "c"))
                 (interface/dashboard-make-button
                  (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-server_network" 'font-lock-builtin-face raw-tty)
                  (interface/dashboard--abbr "Remote" cur-tier)
                  (interface/dashboard--help "C-c o c" "Conectar remoto" "VPS, VMs e WSL via TRAMP")
                  (lambda (&rest _)
                    (when (fboundp 'remote/connect)
                      (call-interactively #'remote/connect)))
                  'interface/dashboard-button-face raw-tty "o")
                 wsl-button
                 (when (bound-and-true-p org-suite/enable)
                   (interface/dashboard-make-button
                    (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-calendar_check" 'font-lock-keyword-face raw-tty)
                    (interface/dashboard--abbr "Agenda" cur-tier)
                    (interface/dashboard--help "C-c a d" "Abrir Agenda" "painel do dia em Org-mode")
                    (lambda (&rest _)
                      (require 'org nil t)
                      (when (fboundp 'org/ensure-suite-dirs)
                        (org/ensure-suite-dirs))
                      (org-agenda nil "d"))
                    'interface/dashboard-button-face raw-tty "d")))))
         (desktop-row
          (when os-wm-p
            (list
             (interface/dashboard-make-button
              (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-view_grid_outline" 'font-lock-function-name-face raw-tty)
              (interface/dashboard--abbr "Apps" cur-tier)
              (interface/dashboard--help "Super+a" "Lançador de aplicativos" "menu do ambiente")
              (lambda (&rest _)
                (when (fboundp 'emacs/os-app-launcher)
                  (emacs/os-app-launcher)))
              'interface/dashboard-button-face raw-tty "x")
             (interface/dashboard-make-button
              (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-web" 'font-lock-builtin-face raw-tty)
              (interface/dashboard--abbr "Browser" cur-tier)
              (interface/dashboard--help "C-c o b" "Abrir navegador" "navegador web externo")
              (lambda (&rest _)
                (when (fboundp 'emacs/open-browser)
                  (emacs/open-browser)))
              'interface/dashboard-button-face raw-tty "b")
             (interface/dashboard-make-button
              (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-folder_open" 'font-lock-variable-name-face raw-tty)
              (interface/dashboard--abbr "Files" cur-tier)
              (interface/dashboard--help "C-c o d" "Gerenciador de arquivos" "abre pasta atual")
              (lambda (&rest _)
                (when (fboundp 'emacs/open-file-manager)
                  (emacs/open-file-manager)))
              'interface/dashboard-button-face raw-tty "f")))))
    (delq nil (list core-row apps-row tools-row desktop-row))))

(defun interface/dashboard--insert-chip (btn &optional col-end)
  "Insert a Dashboard widget chip for BTN aligned up to optional COL-END."
  (let* ((icon (car btn))
         (title (cadr btn))
         (help (or (caddr btn) ""))
         (action (or (nth 3 btn) #'ignore))
         (face (or (nth 4 btn) 'dashboard-navigator))
         (prefix (or (nth 5 btn) (propertize "[" 'face face)))
         (suffix (if col-end "" (or (nth 6 btn) (propertize "]" 'face face))))
         (quick-key (nth 7 btn))
         (btn-start (point)))
    (widget-create 'item
                   :tag (concat
                         (when (and (stringp quick-key) (not (string-empty-p quick-key)))
                           (concat (propertize (format "[%s]" quick-key) 'face 'interface/dashboard-key-face)
                                   (propertize " " 'face face)))
                         (when icon
                           (let* ((prop-face (get-text-property 0 'face icon))
                                  (resolved (cond
                                             ((and (listp prop-face)
                                                   (keywordp (car prop-face)))
                                              prop-face)
                                             (prop-face
                                              `(:inherit (,prop-face ,face)))
                                             (t face))))
                             (propertize icon 'face resolved 'font-lock-face resolved)))
                         (when (and icon title
                                    (not (string-equal icon ""))
                                    (not (string-equal title "")))
                           (propertize " " 'face face))
                         (when title (propertize title 'face face))
                         (when col-end
                           (propertize " " 'face face 'display `(space :align-to ,col-end))))
                   :help-echo help
                   :action action
                   :button-face 'dashboard-items-face
                   :mouse-face 'interface/dashboard-button-hover-face
                   :button-prefix prefix
                   :button-suffix suffix
                   :format "%[%t%]")
    (add-text-properties btn-start (point)
                         (list 'help-echo help
                               'pointer 'hand
                               'mouse-face 'interface/dashboard-button-hover-face))))

(defun interface/dashboard-insert-navigator-a ()
  "Insert Dashboard navigator as pixel-aligned semantic columns or classic rows."
  (when (bound-and-true-p dashboard-navigator-buttons)
    (let* ((groups dashboard-navigator-buttons)
           (has-keys (seq-some (lambda (g) (seq-some (lambda (b) (nth 7 b)) g)) groups)))
      (if (not has-keys)
          (let ((row-tail groups))
            (while row-tail
              (let ((btn-tail (car row-tail)))
                (while btn-tail
                  (interface/dashboard--insert-chip (car btn-tail))
                  (when (cdr btn-tail)
                    (insert " "))
                  (setq btn-tail (cdr btn-tail)))
                (when (fboundp 'dashboard-center-text)
                  (dashboard-center-text (line-beginning-position) (line-end-position)))
                (insert "\n")
                (when (cdr row-tail)
                  (insert (propertize "\n" 'face '(:height 0.25)))))
              (setq row-tail (cdr row-tail))))
        (let* ((all-btns (apply #'append groups))
               (min-w (apply #'max (mapcar #'string-width interface/dashboard-group-headings)))
               (col-w (+ 1 (apply #'max min-w (mapcar #'interface/dashboard--chip-width all-btns))))
               (gap 3)
               (win-w (or (when-let* ((w (get-buffer-window (current-buffer) t)))
                            (window-body-width w))
                          (frame-width (selected-frame))))
               (ncols (interface/dashboard-column-count win-w col-w (length groups)))
               (paired (cl-loop for g in groups
                                for h in interface/dashboard-group-headings
                                collect (cons h g))))
          (while paired
            (let* ((band (cl-subseq paired 0 (min ncols (length paired))))
                   (band-cols (length band))
                   (total-w (+ (* band-cols col-w) (* (max 0 (1- band-cols)) gap)))
                   (left-pad (max 0 (/ (- win-w total-w) 2)))
                   (max-rows (apply #'max (mapcar (lambda (p) (length (cdr p))) band))))
              (setq paired (nthcdr band-cols paired))
              (cl-loop for col in band
                       for idx from 0
                       for col-start = (+ left-pad (* idx (+ col-w gap)))
                       do (insert (propertize " " 'display `(space :align-to ,col-start))
                                  (propertize (car col) 'face 'interface/dashboard-column-heading-face)))
              (insert "\n" (propertize "\n" 'face '(:height 0.25)))
              (dotimes (r max-rows)
                (cl-loop for col in band
                         for idx from 0
                         for col-start = (+ left-pad (* idx (+ col-w gap)))
                         for col-end = (+ col-start col-w)
                         for btn = (nth r (cdr col))
                         when btn
                         do (progn
                              (insert (propertize " " 'display `(space :align-to ,col-start)))
                              (interface/dashboard--insert-chip btn col-end)))
                (insert "\n")
                (when (< (1+ r) max-rows)
                  (insert (propertize "\n" 'face '(:height 0.25)))))
              (when paired
                (insert (propertize "\n" 'face '(:height 0.55)))))))))))

(defvar-local interface/dashboard--pressed-widget nil
  "Dashboard widget pressed on `down-mouse-1' awaiting `mouse-1' release.")

(defun interface/dashboard-secondary-click (&optional event)
  "Invoke Dashboard widget at EVENT with prefix argument (secondary action)."
  (interactive (list last-input-event))
  (condition-case err
      (let* ((ev (or event last-input-event))
             (posn (and (listp ev) (event-start ev)))
             (win (and (posnp posn) (posn-window posn)))
             (pt (or (and (posnp posn) (posn-point posn)) (point))))
        (when (and (window-live-p win) (not (eq win (selected-window))))
          (select-window win))
        (when-let* ((widget (interface/dashboard--widget-at-point pt)))
          (let ((current-prefix-arg '(4)))
            (widget-apply-action widget ev))
          t))
    (error
     (message "Dashboard: %s" (error-message-string err))
     nil)))

(defun interface/dashboard--widget-at-point (pt)
  "Return Dashboard button or widget strictly at PT, or nil."
  (when (integerp pt)
    (or (get-char-property pt 'button)
        (widget-at pt))))

(defun interface/dashboard-safe-click (&optional event)
  "Invoke Dashboard widget at EVENT safely on single-fire release."
  (interactive (list last-input-event))
  (condition-case err
      (let* ((ev (or event last-input-event))
             (posn (and (listp ev) (event-start ev)))
             (win (and (posnp posn) (posn-window posn)))
             (pt (or (and (posnp posn) (posn-point posn)) (point)))
             (pressed interface/dashboard--pressed-widget))
        (setq interface/dashboard--pressed-widget nil
              track-mouse nil)
        (when (and (window-live-p win) (not (eq win (selected-window))))
          (select-window win))
        (when-let* ((widget (interface/dashboard--widget-at-point pt)))
          (when (or (null pressed) (eq widget pressed))
            (widget-apply-action widget ev)
            t)))
    (error
     (setq interface/dashboard--pressed-widget nil
           track-mouse nil)
     (message "Dashboard: %s" (error-message-string err))
     nil)))

(defun interface/dashboard-mouse-1-override (&optional event)
  "Invoke clicked Dashboard item for EVENT without buffer-switch errors."
  (interactive (list last-input-event))
  (interface/dashboard-safe-click (or event last-input-event)))

(defun interface/dashboard-widget-click-a (orig-fn &rest args)
  "Guard `widget-button-click' ORIG-FN with ARGS inside `dashboard-mode' buffers."
  (if (derived-mode-p 'dashboard-mode)
      (let ((ev (or (car args) last-input-event)))
        (if (memq 'down (ignore-errors (event-modifiers ev)))
            (let* ((posn (and (listp ev) (event-start ev)))
                   (win (and (posnp posn) (posn-window posn)))
                   (pt (or (and (posnp posn) (posn-point posn)) (point))))
              (when (and (window-live-p win) (not (eq win (selected-window))))
                (select-window win))
              (setq interface/dashboard--pressed-widget
                    (interface/dashboard--widget-at-point pt)
                    track-mouse nil)
              nil)
          (interface/dashboard-safe-click ev)))
    (apply orig-fn args)))

(defun interface/dashboard-adapt-to-frame (&optional frame)
  "Return per-frame dashboard config plist for FRAME without global mutation."
  (let* ((target (or frame (selected-frame)))
         (class (interface/frame-visual-class target))
         (graphic (eq class 'gui))
         (raw-tty (eq class 'tty)))
    (list :class class
          :buffer-name (interface/dashboard-buffer-name target)
          :banner (if graphic 'logo 2)
          :display-icons (not raw-tty)
          :icon-type (if raw-tty 'text 'nerd-icons)
          :heading-icons (not raw-tty)
          :file-icons (not raw-tty)
          :navigator-buttons (interface/dashboard-navigator-buttons target))))

(defun interface/dashboard-buffer-for-frame (&optional frame)
  "Return the adaptive dashboard buffer rendered for FRAME."
  (let ((target (or frame (selected-frame))))
    (if (interface/initial-terminal-frame-p target)
        (get-buffer-create "*scratch*")
      (let* ((cfg (interface/dashboard-adapt-to-frame target))
             (class (plist-get cfg :class))
             (buf-name (plist-get cfg :buffer-name))
             (dashboard-buffer-name buf-name)
             (dashboard-startup-banner (plist-get cfg :banner))
             (dashboard-display-icons-p (plist-get cfg :display-icons))
             (dashboard-icon-type (plist-get cfg :icon-type))
             (dashboard-set-heading-icons (plist-get cfg :heading-icons))
             (dashboard-set-file-icons (plist-get cfg :file-icons))
             (dashboard-navigator-buttons (plist-get cfg :navigator-buttons))
             (buf (get-buffer-create buf-name)))
        (when (and (fboundp 'dashboard-insert-startupify-lists)
                   (with-current-buffer buf
                     (or (not (derived-mode-p 'dashboard-mode))
                         (zerop (buffer-size))
                         (not (eq interface/dashboard--rendered-class class)))))
          (with-current-buffer buf
            (when (fboundp 'dashboard-mode)
              (dashboard-mode))
            (dashboard-insert-startupify-lists t)
            (setq-local interface/dashboard--rendered-class class)))
        buf))))

(defun interface/dashboard-resize-a (orig-fn &optional frame)
  "Bind per-frame dashboard settings around ORIG-FN for FRAME."
  (let* ((target (if (framep frame) frame (selected-frame)))
         (visible-buf (seq-find
                       (lambda (b)
                         (and (buffer-live-p b)
                              (with-current-buffer b
                                (derived-mode-p 'dashboard-mode))
                              (get-buffer-window b target)))
                       (buffer-list))))
    (when visible-buf
      (let* ((cfg (interface/dashboard-adapt-to-frame target))
             (dashboard-buffer-name (buffer-name visible-buf))
             (dashboard-startup-banner (plist-get cfg :banner))
             (dashboard-display-icons-p (plist-get cfg :display-icons))
             (dashboard-icon-type (plist-get cfg :icon-type))
             (dashboard-set-heading-icons (plist-get cfg :heading-icons))
             (dashboard-set-file-icons (plist-get cfg :file-icons))
             (dashboard-navigator-buttons (plist-get cfg :navigator-buttons)))
        (funcall orig-fn frame)))))

(defun interface/dashboard-initialize-a (orig-fn &rest args)
  "Bind per-frame dashboard settings around ORIG-FN with ARGS."
  (let* ((target (selected-frame))
         (cfg (interface/dashboard-adapt-to-frame target))
         (dashboard-buffer-name (plist-get cfg :buffer-name))
         (dashboard-startup-banner (plist-get cfg :banner))
         (dashboard-display-icons-p (plist-get cfg :display-icons))
         (dashboard-icon-type (plist-get cfg :icon-type))
         (dashboard-set-heading-icons (plist-get cfg :heading-icons))
         (dashboard-set-file-icons (plist-get cfg :file-icons))
         (dashboard-navigator-buttons (plist-get cfg :navigator-buttons)))
    (apply orig-fn args)))

(defun interface/cleanup-dashboard-buffers (&optional closing-frame)
  "Kill secondary `*dashboard-*' buffers not shown on any remaining live frame.
CLOSING-FRAME is excluded from the live window check."
  (let ((remaining (seq-filter (lambda (f)
                                 (and (frame-live-p f)
                                      (not (eq f closing-frame))
                                      (not (interface/initial-terminal-frame-p f))))
                               (frame-list))))
    (dolist (buf (buffer-list))
      (let ((name (buffer-name buf)))
        (when (and (string-prefix-p "*dashboard-" name)
                   (not (seq-some (lambda (f) (get-buffer-window buf f)) remaining)))
          (let ((kill-buffer-query-functions nil))
            (ignore-errors (kill-buffer buf))))))))

(defun interface/show-dashboard (&optional frame)
  "Display the adaptive dashboard buffer on FRAME when appropriate."
  (interactive)
  (let ((target (or frame (selected-frame))))
    (when (and (frame-live-p target)
               (not (interface/initial-terminal-frame-p target)))
      (with-selected-frame target
        (let* ((cur-buf (window-buffer (selected-window)))
               (cur-name (buffer-name cur-buf))
               (file-p (buffer-file-name cur-buf)))
          (when (or (called-interactively-p 'any)
                    (and (not file-p)
                         (not (interface/has-file-arg-p))
                         (not (interface/server-pending-file-p target))
                         (or (member cur-name '("*scratch*" "*Messages*" "*dashboard*"))
                             (string-prefix-p "*dashboard-" cur-name))))
            (let ((buf (interface/dashboard-buffer-for-frame target)))
              (when (and (buffer-live-p buf) (not (eq cur-buf buf)))
                (set-window-buffer (selected-window) buf))
              (interface/cleanup-dashboard-buffers))))))))

(defalias 'dashboard-open 'interface/show-dashboard)

(defun interface/dashboard-on-window-size-change (frame)
  "Refresh Dashboard buffers on FRAME when responsive width tier or column count changes."
  (when (and (frame-live-p frame)
             (not (interface/initial-terminal-frame-p frame)))
    (dolist (win (window-list frame 'no-minibuf))
      (let ((buf (window-buffer win)))
        (when (and (buffer-live-p buf)
                   (with-current-buffer buf (derived-mode-p 'dashboard-mode)))
          (let* ((win-w (window-body-width win))
                 (new-tier (interface/dashboard-width-tier win-w))
                 (groups (interface/dashboard-navigator-buttons frame new-tier))
                 (min-w (apply #'max (mapcar #'string-width interface/dashboard-group-headings)))
                 (col-w (+ 1 (apply #'max min-w (mapcar #'interface/dashboard--chip-width (apply #'append groups)))))
                 (new-cols (interface/dashboard-column-count win-w col-w (length groups)))
                 (layout-sig (cons new-tier new-cols)))
            (with-current-buffer buf
              (unless (equal layout-sig interface/dashboard--last-tier)
                (setq-local interface/dashboard--last-tier layout-sig)
                (when (fboundp 'dashboard-insert-startupify-lists)
                  (let* ((cfg (interface/dashboard-adapt-to-frame frame))
                         (dashboard-buffer-name (buffer-name buf))
                         (dashboard-startup-banner (plist-get cfg :banner))
                         (dashboard-display-icons-p (plist-get cfg :display-icons))
                         (dashboard-icon-type (plist-get cfg :icon-type))
                         (dashboard-set-heading-icons (plist-get cfg :heading-icons))
                         (dashboard-set-file-icons (plist-get cfg :file-icons))
                         (dashboard-navigator-buttons groups))
                    (dashboard-insert-startupify-lists t)))))))))))

(defun interface/dashboard-bind-quick-keys ()
  "Bind 1-letter quick keys locally for Dashboard navigator buttons.
Lowercase invokes the primary action; uppercase invokes with prefix arg."
  (dolist (group (interface/dashboard-navigator-buttons (selected-frame)))
    (dolist (btn group)
      (let ((key (nth 7 btn))
            (action (nth 3 btn)))
        (when (and (stringp key) (not (string-empty-p key)) (functionp action))
          (local-set-key (kbd key)
                         (lambda (arg)
                           (interactive "P")
                           (let ((current-prefix-arg arg))
                             (funcall action))))
          (local-set-key (kbd (upcase key))
                         (lambda ()
                           (interactive)
                           (let ((current-prefix-arg '(4)))
                             (funcall action)))))))))

(defun interface/dashboard-setup-echo-help ()
  "Enable idle minibuffer tooltip display for Dashboard widgets."
  (setq-local help-at-pt-display-when-idle t)
  (when (fboundp 'help-at-pt-set-timer)
    (help-at-pt-set-timer)))

(use-package dashboard
  :ensure (:type git :host github :repo "emacsmirror/dashboard" :branch "master")
  :demand t
  :config
  (unless (interface/has-file-arg-p)
    (setq initial-buffer-choice #'interface/dashboard-buffer-for-frame))
  (setq dashboard-center-content t
        dashboard-show-shortcuts nil
        dashboard-startupify-list '(dashboard-insert-banner
                                    dashboard-insert-newline
                                    dashboard-insert-banner-title
                                    dashboard-insert-newline
                                    dashboard-insert-navigator
                                    dashboard-insert-newline
                                    dashboard-insert-init-info
                                    dashboard-insert-items
                                    dashboard-insert-newline
                                    dashboard-insert-footer)
        dashboard-navigator-buttons (interface/dashboard-navigator-buttons)
        dashboard-items '((recents  . 5)
                          (projects . 5)))
  (when (fboundp 'dashboard-insert-navigator)
    (advice-add 'dashboard-insert-navigator :override #'interface/dashboard-insert-navigator-a))
  (when (fboundp 'dashboard-mouse-1)
    (advice-add 'dashboard-mouse-1 :override #'interface/dashboard-mouse-1-override))
  (when (fboundp 'widget-button-click)
    (advice-add 'widget-button-click :around #'interface/dashboard-widget-click-a))
  (when (fboundp 'dashboard-resize-on-hook)
    (advice-add 'dashboard-resize-on-hook :around #'interface/dashboard-resize-a))
  (when (fboundp 'dashboard-initialize)
    (advice-add 'dashboard-initialize :around #'interface/dashboard-initialize-a))
  (add-hook 'elpaca-after-init-hook
            (lambda ()
              (dolist (f (frame-list))
                (unless (interface/initial-terminal-frame-p f)
                  (interface/show-dashboard f)))))
  (add-hook 'server-after-make-frame-hook #'interface/show-dashboard)
  (add-hook 'delete-frame-functions #'interface/cleanup-dashboard-buffers)
  (add-hook 'window-size-change-functions #'interface/dashboard-on-window-size-change)
  (when (boundp 'dashboard-mode-map)
    (define-key dashboard-mode-map [down-mouse-3] #'ignore)
    (define-key dashboard-mode-map [mouse-3] #'interface/dashboard-secondary-click))
  (add-hook 'dashboard-mode-hook #'interface/dashboard-setup-echo-help)
  (add-hook 'dashboard-mode-hook #'interface/dashboard-bind-quick-keys)
  (add-hook 'dashboard-mode-hook
            (lambda ()
              (setq-local display-line-numbers nil)
              (setq-local display-line-numbers-type nil)
              (setq-local scroll-margin 0)
              (setq-local auto-window-vscroll nil)
              (display-line-numbers-mode -1)
              (when (display-graphic-p (selected-frame))
                (setq-local line-spacing 0.15)
                (face-remap-add-relative 'highlight 'interface/dashboard-button-hover-face)))))

;;; --------------------------------
;;; TTY HIGH-CONTRAST FACE ADAPTER
;;; --------------------------------

(defun interface/apply-tty-faces (&optional frame)
  "Apply high-contrast 16-color faces when FRAME is a raw TTY (< 256 colors)."
  (dolist (target (if frame (list frame) (frame-list)))
    (when (and (frame-live-p target) (display-raw-tty-p target))
      (with-selected-frame target
        (dolist (spec '((default                       :foreground "white"   :background "unspecified-bg")
                        (cursor                        :background "white"   :foreground "black")
                        (region                        :background "blue"    :foreground "white" :weight bold :extend t)
                        (highlight                     :background "blue"    :foreground "white" :weight bold)
                        (hl-line                       :background "unspecified-bg" :underline nil)
                        (fringe                        :background "unspecified-bg" :foreground "brightblack")
                        (vertical-border               :foreground "brightblack" :background "unspecified-bg")
                        (window-divider                :foreground "brightblack")
                        (window-divider-first-pixel    :foreground "brightblack")
                        (window-divider-last-pixel     :foreground "brightblack")
                        (line-number                   :foreground "brightblack" :background "unspecified-bg")
                        (line-number-current-line      :foreground "yellow"  :background "unspecified-bg" :weight bold)
                        (mode-line                     :foreground "white"   :background "black" :weight bold :box (:line-width 1 :color "brightblack"))
                        (mode-line-active              :foreground "white"   :background "black" :weight bold :box (:line-width 1 :color "brightblack"))
                        (mode-line-inactive            :foreground "brightblack" :background "black" :weight normal :box nil)
                        (doom-modeline                 :background "black"   :foreground "white")
                        (doom-modeline-panel           :background "black"   :foreground "white")
                        (doom-modeline-bar             :background "cyan")
                        (doom-modeline-inactive-bar    :background "brightblack")
                        (doom-modeline-buffer-file     :foreground "brightwhite" :weight bold)
                        (doom-modeline-buffer-path     :foreground "brightblack")
                        (doom-modeline-buffer-modified :foreground "yellow"  :weight bold)
                        (doom-modeline-buffer-major-mode :foreground "cyan"  :weight bold)
                        (doom-modeline-project-dir     :foreground "cyan"    :weight bold)
                        (minibuffer-prompt             :foreground "cyan"    :weight bold)
                        (isearch                       :foreground "black"   :background "yellow" :weight bold)
                        (lazy-highlight                :foreground "white"   :background "blue"   :weight bold)
                        (show-paren-match              :foreground "cyan"    :weight bold :underline t)
                        (error                         :foreground "red"     :weight bold)
                        (warning                       :foreground "yellow"  :weight bold)
                        (success                       :foreground "green"   :weight bold)
                        (link                          :foreground "cyan"    :weight bold :underline t)
                        (shadow                        :foreground "brightblack")
                        (font-lock-comment-face        :foreground "brightblack" :weight normal :slant normal)
                        (font-lock-comment-delimiter-face :foreground "brightblack")
                        (font-lock-doc-face            :foreground "cyan"    :weight normal)
                        (font-lock-string-face         :foreground "yellow"  :weight normal)
                        (font-lock-keyword-face        :foreground "cyan"    :weight bold)
                        (font-lock-builtin-face        :foreground "magenta" :weight bold)
                        (font-lock-function-name-face  :foreground "yellow"  :weight bold)
                        (font-lock-variable-name-face  :foreground "cyan"    :weight normal)
                        (font-lock-type-face           :foreground "green"   :weight bold)
                        (font-lock-constant-face       :foreground "magenta" :weight bold)
                        (font-lock-number-face         :foreground "green"   :weight normal)
                        (font-lock-warning-face        :foreground "red"     :weight bold)
                        (org-block                     :background "unspecified-bg" :extend t)
                        (org-block-begin-line          :foreground "cyan"    :background "unspecified-bg" :weight bold :underline t :extend t)
                        (org-block-end-line            :foreground "cyan"    :background "unspecified-bg" :weight bold :underline t :extend t)
                        (org-code                      :foreground "yellow"  :weight bold)
                        (org-verbatim                  :foreground "green"   :weight bold)
                        (org-link                      :foreground "cyan"    :weight bold :underline t)
                        (vertico-current               :background "blue"    :foreground "white"  :weight bold :extend t)
                        (company-tooltip               :background "black"   :foreground "white")
                        (company-tooltip-selection     :background "blue"    :foreground "white"  :weight bold)
                        (company-tooltip-common        :foreground "yellow"  :weight bold)
                        (ansi-color-bright-black       :foreground "white"   :background "black")
                        (term-color-bright-black       :foreground "white"   :background "black")
                        (eat-term-color-8              :foreground "white"   :background "black")
                        (vterm-color-bright-black      :foreground "white"   :background "black")))
          (let ((face (car spec))
                (attrs (cdr spec)))
            (when (facep face)
              (ignore-errors
                (apply #'set-face-attribute face target attrs)))))))))

(add-hook 'elpaca-after-init-hook #'interface/apply-tty-faces)
(add-hook 'window-setup-hook #'interface/apply-tty-faces)
(add-hook 'server-after-make-frame-hook #'interface/apply-tty-faces)
(dolist (mod '(ansi-color term eat vterm))
  (with-eval-after-load mod
    (interface/apply-tty-faces)))

;;; --------------------------------
;;; MENU & TOOL BAR & TTY MOUSE
;;; --------------------------------

(when (fboundp 'tool-bar-mode) (tool-bar-mode -1))
(when (fboundp 'horizontal-scroll-bar-mode) (horizontal-scroll-bar-mode -1))
(when (facep 'scroll-bar)
  (set-face-attribute 'scroll-bar nil :background "#1e1e1e" :foreground "#333333"))
(when (fboundp 'window-divider-mode)
  (setq window-divider-default-places t)
  (setq window-divider-default-bottom-width 4)
  (setq window-divider-default-right-width 4)
  (when (facep 'window-divider-first-pixel)
    (set-face-attribute 'window-divider-first-pixel nil :inherit 'window-divider))
  (when (facep 'window-divider-last-pixel)
    (set-face-attribute 'window-divider-last-pixel nil :inherit 'window-divider))
  (window-divider-mode 1))

(defun interface/apply-tool-bar (&optional frame)
  "Ensure tool-bar is unconditionally disabled on FRAME across GUI and TTY."
  (let ((target (or frame (selected-frame))))
    (when (frame-live-p target)
      (set-frame-parameter target 'tool-bar-lines 0))))

(defun interface/apply-menu-bar (&optional frame)
  "Apply menu-bar visibility per-frame to FRAME without global mutation."
  (let ((target (or frame (selected-frame))))
    (when (frame-live-p target)
      (interface/apply-tool-bar target)
      (set-frame-parameter target 'menu-bar-lines
                           (if (and (display-graphic-p target)
                                    (not (display-w32-p target)))
                               1
                             0)))))

(defun interface/apply-scroll-bar (&optional frame)
  "Apply scroll-bar state and colors per-frame to FRAME."
  (let ((target (or frame (selected-frame))))
    (when (frame-live-p target)
      (if (display-graphic-p target)
          (progn
            (set-frame-parameter target 'vertical-scroll-bars 'right)
            (set-frame-parameter target 'horizontal-scroll-bars nil)
            (set-frame-parameter target 'scroll-bar-background "#1e1e1e")
            (set-frame-parameter target 'scroll-bar-foreground "#333333")
            (when (facep 'scroll-bar)
              (set-face-attribute 'scroll-bar target :background "#1e1e1e" :foreground "#333333")))
        (set-frame-parameter target 'vertical-scroll-bars nil)
        (set-frame-parameter target 'horizontal-scroll-bars nil)))))

(interface/apply-tool-bar)
(interface/apply-menu-bar)
(interface/apply-scroll-bar)

(unless (display-graphic-p)
  (setq mouse-wheel-tilt-scroll nil)
  (interface/apply-tty-faces))

(defun interface/setup-frame (&optional frame)
  "Apply complete per-frame visual state to newly created FRAME."
  (let ((target (or frame (selected-frame))))
    (when (frame-live-p target)
      (with-selected-frame target
        (interface/ensure-dark-background target)
        (interface/apply-tool-bar target)
        (interface/apply-menu-bar target)
        (interface/apply-scroll-bar target)
        (when (and (bound-and-true-p scroll/enable)
                   (fboundp 'auto-scroll-bar-schedule))
          (auto-scroll-bar-schedule target))
        (if (display-graphic-p target)
            (progn
              (set-frame-parameter target 'background-color "#1e1e1e")
              (set-frame-parameter target 'foreground-color "#d4d4d4")
              (interface/apply-theme target)
              (interface/apply-modeline target))
          (interface/apply-tty-faces target))
        (when (and (not (daemonp))
                   (not (interface/has-file-arg-p))
                   (not (interface/server-pending-file-p target)))
          (interface/show-dashboard target))))))

(add-hook 'window-setup-hook #'interface/apply-tool-bar)
(add-hook 'after-make-frame-functions #'interface/setup-frame t)

;; --------------------------------
;; FRAME MANAGEMENT
;; --------------------------------

(setq frame-resize-pixelwise t
      window-resize-pixelwise t
      frame-inhibit-implied-resize t)
(dolist (param '((width . 81) (height . 27)))
  (add-to-list 'default-frame-alist param)
  (add-to-list 'initial-frame-alist param))

(defun frame/center-screen (&optional frame)
  "Center Frame (or the Current Frame) on the Screen.
Under Wayland (PGTK), positioning is managed exclusively by the compositor."
  (interactive)
  (let ((target (or frame (selected-frame))))
    (when (and (display-graphic-p target)
               (not (eq (frame-parameter target 'window-system) 'pgtk))
               (not (eq (window-system target) 'pgtk)))
      (let* ((workarea (or (and (fboundp 'frame-monitor-workarea)
                                (frame-monitor-workarea target))
                           (list 0 0 (display-pixel-width target) (display-pixel-height target))))
             (wx (nth 0 workarea))
             (wy (nth 1 workarea))
             (ww (nth 2 workarea))
             (wh (nth 3 workarea))
             (outer (and (fboundp 'frame-geometry)
                         (cdr (assq 'outer-size (frame-geometry target)))))
             (frame-width (or (and (consp outer) (car outer)) (frame-pixel-width target)))
             (frame-height (or (and (consp outer) (cdr outer)) (frame-pixel-height target)))
             (pos-x (+ wx (max 0 (/ (- ww frame-width) 2))))
             (pos-y (+ wy (max 0 (/ (- wh frame-height) 2)))))
        (set-frame-position target pos-x pos-y)))))

(defun frame/new-setup (frame)
  "Configure newly created graphical FRAME."
  (when (and (display-graphic-p frame)
             (not (member (getenv "EMACS_OS_MODE") '("x11" "wayland")))
             (not (frame-parameter frame 'fullscreen)))
    (with-selected-frame frame
      (set-frame-size frame 81 27)
      (frame/center-screen frame))))

(dolist (frame (frame-list))
  (frame/new-setup frame))

(add-hook 'after-make-frame-functions #'frame/new-setup)
(add-hook 'window-setup-hook
          (lambda ()
            (when (and (display-graphic-p)
                       (not (member (getenv "EMACS_OS_MODE") '("x11" "wayland")))
                       (not (frame-parameter (selected-frame) 'fullscreen)))
              (set-frame-size (selected-frame) 81 27)
              (frame/center-screen (selected-frame)))))

;; --------------------------------
;; BUFFER MANAGEMENT
;; --------------------------------

(setq-default standard-buffers '("*scratch*" "*Messages*" "*Warnings*"))
(setq-default pkg-buffers '("*elpaca-log*" "*elpaca-info*" "*Async-native-compile-log*" " *Async-native-compile-log*"))
(setq-default shell-buffers '("*Shell Configuration*"))
(setq-default org-buffers '())

(dolist (buf '(" ?\\*Async-native-compile-log\\*"
               "\\*Warnings\\*"
               "\\*Backtrace\\*"
               "\\*elpaca-log\\*"
               "\\*elpaca-info\\*"
               "\\*Shell Configuration\\*"
               "\\*compilation\\*"))
  (add-to-list 'display-buffer-alist
               (list buf
                     '(display-buffer-no-window)
                     '(allow-no-window . t))))

(defun eaf/buffer-p (buffer)
  "Return t if BUFFER is related to EAF (checks Major Mode or Name Prefix)."
  (let ((name (buffer-name buffer)))
    (or (with-current-buffer buffer (derived-mode-p 'eaf-mode))
        (string-prefix-p "*eaf" name))))

(defun buffer/kill-all ()
  "Kill all buffers while protecting non-EAF buffers with active processes."
  (interactive)
  (async-sleep (expt 2 -8))
  (dolist (buffer (buffer-list))
    (unless (and (get-buffer-process buffer) (not (eaf/buffer-p buffer)))
      (ignore-errors (kill-buffer buffer)))))

(defun buffer/kill-all-other ()
  "Kill other buffers while protecting non-EAF buffers with active processes."
  (interactive)
  (async-sleep (expt 2 -8))
  (dolist (buffer (delq (current-buffer) (buffer-list)))
    (unless (and (get-buffer-process buffer) (not (eaf/buffer-p buffer)))
      (ignore-errors (kill-buffer buffer)))))

(defun buffer/kill-nstd ()
  "Kill non-standard buffers without terminating active processes."
  (interactive)
  (dolist (buffer (buffer-list))
    (let ((name (buffer-name buffer)))
      (unless (or (member name standard-buffers) (get-buffer-process buffer))
        (ignore-errors (kill-buffer buffer))))))

(defun buffer/kill-nstd-other ()
  "Kill other non-standard buffers without terminating active processes."
  (interactive)
  (dolist (buffer (delq (current-buffer) (buffer-list)))
    (let ((name (buffer-name buffer)))
      (unless (or (member name standard-buffers) (get-buffer-process buffer))
        (ignore-errors (kill-buffer buffer))))))

(defun buffer/kill-eaf ()
  "Kill ALL EAF related buffers (App, EPC, Monitor, etc), regardless of process."
  (interactive)
  (async-sleep (expt 2 -8))
  (dolist (buffer (buffer-list))
    (when (eaf/buffer-p buffer)
      (ignore-errors (kill-buffer buffer)))))

(defun buffer/kill-pkg ()
  "Kill Package Manager Buffers ONLY if no process is running."
  (interactive)
  (async-sleep (expt 2 -8))
  (dolist (buf pkg-buffers)
    (let ((buffer (get-buffer buf)))
      (when (and buffer (not (get-buffer-process buffer)))
        (kill-buffer buffer)))))

(defun buffer/kill-shell ()
  "Kill Shell Configuration Buffers ONLY if no process is running."
  (interactive)
  (async-sleep (expt 2 -8))
  (dolist (buf shell-buffers)
    (let ((buffer (get-buffer buf)))
      (when (and buffer (not (get-buffer-process buffer)))
        (kill-buffer buffer)))))

(defun buffer/kill-org ()
  "Kill Org Mode Specific Buffers ONLY if no process is running."
  (interactive)
  (async-sleep (expt 2 -8))
  (dolist (buf org-buffers)
    (let ((buffer (get-buffer buf)))
      (when (and buffer (not (get-buffer-process buffer)))
        (kill-buffer buffer)))))

(defun buffer/kill-log ()
  "Kill async native-compilation log buffers if no process is running."
  (interactive)
  (dolist (name '("*Async-native-compile-log*" " *Async-native-compile-log*"))
    (let ((buffer (get-buffer name)))
      (when (and buffer (not (get-buffer-process buffer)))
        (let ((kill-buffer-query-functions nil))
          (ignore-errors (kill-buffer buffer)))))))

(defun buffer/setup-eol ()
  "Do not show ^M in files containing mixed UNIX and DOS line endings."
  (interactive)
  (unless standard-display-table
    (setq standard-display-table (make-display-table)))
  (aset standard-display-table ?\^M []))

(add-hook 'after-init-hook #'buffer/setup-eol)

(add-hook 'window-setup-hook
          (lambda ()
            (let ((delay (if (eq system-type 'windows-nt)
                             "2.4 sec"
                           "1.6 sec")))
              (run-at-time delay nil #'buffer/kill-shell)
              (run-at-time delay nil #'buffer/kill-org)
              (run-at-time delay nil #'buffer/kill-log)
              (run-at-time delay nil #'buffer/kill-eaf))))

(add-hook 'elpaca-after-init-hook #'buffer/kill-pkg)
(when (featurep 'native-compile)
  (add-hook 'native-comp-async-all-done-hook #'buffer/kill-log))

;; --------------------------------
;; SERVER CONFIGURATION
;; --------------------------------

(unless (or (boundp 'server-name) (stringp (daemonp)))
  (setq server-name "server"))
(when-windows
 (setq server-auth-dir (expand-file-name "server/auth/" var-dir)))
(when-unix
 (unless noninteractive
   (let ((auth-dir (expand-file-name "server/auth/" var-dir)))
     (unless (file-directory-p auth-dir)
       (make-directory auth-dir t)
       (set-file-modes auth-dir #o700)))))

;; --------------------------------
;; PGTK HOVER POLLING
;; --------------------------------

(setq track-mouse nil)

(when (boundp 'pgtk-wait-for-event-timeout)
  (setq pgtk-wait-for-event-timeout 0.01))

(defvar interface/pgtk--last-hover nil
  "Cached hover target from the previous polling iteration.")

(defvar interface/pgtk--hover-timer nil
  "Active PGTK hover polling timer scoped to Dashboard buffers.")

(defun interface/pgtk-poll-mouse-hover ()
  "Poll mouse position under PGTK to update button/mouse-face hover smoothly."
  (when (and (featurep 'pgtk)
             (not (active-minibuffer-window))
             (not (input-pending-p))
             (let ((mods (ignore-errors (event-modifiers last-input-event))))
               (not (or (memq 'down mods)
                        (memq 'drag mods)))))
    (let* ((mpos (mouse-pixel-position))
           (frame (and (consp mpos) (car mpos)))
           (xy (and (consp mpos) (cdr mpos)))
           (raw-x (and (consp xy) (car xy)))
           (raw-y (and (consp xy) (cdr xy)))
           (x (and (numberp raw-x) (>= raw-x 0) (truncate raw-x)))
           (y (and (numberp raw-y) (>= raw-y 0) (truncate raw-y)))
           (prev-win (and (consp interface/pgtk--last-hover)
                          (car interface/pgtk--last-hover)))
           (win nil)
           (target nil))
      (when (and (frame-live-p frame)
                 (display-graphic-p frame)
                 (natnump x)
                 (natnump y)
                 (< x (frame-pixel-width frame))
                 (< y (frame-pixel-height frame)))
        (let ((posn (condition-case nil
                        (posn-at-x-y x y frame)
                      (error nil))))
          (setq win (and posn (posn-window posn)))
          (when (and (window-live-p win) (frame-live-p (window-frame win)))
            (let ((point (posn-point posn))
                  (obj (posn-object posn)))
              (cond
               ((and (consp obj) (stringp (car obj)) (natnump (cdr obj))
                     (< (cdr obj) (length (car obj))))
                (let* ((str (car obj))
                       (idx (cdr obj))
                       (face (get-text-property idx 'mouse-face str))
                       (btn (get-text-property idx 'button str)))
                  (when (or face btn)
                    (setq target (list win str idx face btn)))))
               ((and (integerp point) (buffer-live-p (window-buffer win)))
                (with-current-buffer (window-buffer win)
                  (let* ((pt (max (point-min) (min (point-max) point)))
                         (face-ov (get-char-property-and-overlay pt 'mouse-face))
                         (face (car face-ov))
                         (btn-ov (get-char-property-and-overlay pt 'button))
                         (btn (car btn-ov)))
                    (when (or face btn)
                      (let* ((start (or (and (cdr face-ov) (overlay-start (cdr face-ov)))
                                        (and (cdr btn-ov) (overlay-start (cdr btn-ov)))
                                        (previous-single-char-property-change
                                         (min (point-max) (1+ pt)) 'mouse-face)
                                        (previous-single-char-property-change
                                         (min (point-max) (1+ pt)) 'button)
                                        pt))
                             (end (or (and (cdr face-ov) (overlay-end (cdr face-ov)))
                                      (and (cdr btn-ov) (overlay-end (cdr btn-ov)))
                                      (next-single-char-property-change pt 'mouse-face)
                                      (next-single-char-property-change pt 'button)
                                      pt)))
                        (setq target (list win start end face btn))))))))))))
      (unless (equal target interface/pgtk--last-hover)
        (setq interface/pgtk--last-hover target)
        (when (window-live-p prev-win)
          (force-window-update prev-win))
        (when (and (window-live-p win) (not (eq win prev-win)))
          (force-window-update win))
        (unless noninteractive
          (redisplay t)))
      nil)))

(defun interface/pgtk--dashboard-hover-tick ()
  "Run PGTK hover polling only when a `dashboard-mode' window is visible."
  (when (and (not (active-minibuffer-window))
             (seq-some (lambda (w)
                         (with-current-buffer (window-buffer w)
                           (derived-mode-p 'dashboard-mode)))
                       (window-list nil 'no-minibuf)))
    (interface/pgtk-poll-mouse-hover)))

(when (and (featurep 'pgtk) (not noninteractive))
  (setq interface/pgtk--hover-timer
        (run-with-timer 0.12 0.12 #'interface/pgtk--dashboard-hover-tick)))

;;; --------------------------------
;;; VISUAL & NAVIGATION POLISH
;;; --------------------------------

(defun interface/enable-dired-icons ()
  "Enable `nerd-icons-dired-mode' in Dired unless on a raw TTY frame."
  (unless (and (fboundp 'display-raw-tty-p)
               (display-raw-tty-p (selected-frame)))
    (when (fboundp 'nerd-icons-dired-mode)
      (nerd-icons-dired-mode 1))))

(use-package nerd-icons-dired
  :ensure (:type git :host github :repo "emacsmirror/nerd-icons-dired" :branch "main")
  :hook (dired-mode . interface/enable-dired-icons))

(defun interface/sync-diff-hl-margin (&optional frame)
  "Toggle `diff-hl-margin-mode' based on graphical capability of FRAME."
  (let ((target (or frame (selected-frame))))
    (when (and (frame-live-p target) (fboundp 'diff-hl-margin-mode))
      (diff-hl-margin-mode (if (display-graphic-p target) -1 1)))))

(use-package diff-hl
  :ensure (:type git :host github :repo "emacsmirror/diff-hl" :branch "master")
  :config
  (setq-default diff-hl-disable-on-remote t)
  (global-diff-hl-mode 1)
  (diff-hl-flydiff-mode 1)
  (add-hook 'magit-post-refresh-hook #'diff-hl-magit-post-refresh)
  (add-hook 'after-make-frame-functions #'interface/sync-diff-hl-margin)
  (add-hook 'server-after-make-frame-hook #'interface/sync-diff-hl-margin)
  (interface/sync-diff-hl-margin))

(use-package helpful
  :ensure (:type git :host github :repo "emacsmirror/helpful" :branch "master")
  :defer t
  :bind
  (("C-h f" . helpful-callable)
   ("C-h v" . helpful-variable)
   ("C-h k" . helpful-key)
   ("C-h x" . helpful-command)))

(use-package olivetti
  :ensure (:type git :host github :repo "emacsmirror/olivetti" :branch "master")
  :commands (olivetti-mode)
  :custom
  (olivetti-body-width 84)
  (olivetti-minimum-body-width 72))

(defun interface/enable-colorful-mode ()
  "Enable `colorful-mode' only on graphical frames."
  (when (and (display-graphic-p (selected-frame))
             (fboundp 'colorful-mode))
    (colorful-mode 1)))

(use-package colorful-mode
  :ensure (:type git :host github :repo "emacsmirror/colorful-mode" :branch "main")
  :commands (colorful-mode)
  :custom (colorful-use-prefix t)
  :hook ((prog-mode css-mode css-ts-mode) . interface/enable-colorful-mode))

(provide 'init-interface)
