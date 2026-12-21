;;; aweshell.el --- Awesome Emacs Shell -*- lexical-binding: t; -*-
;; ----------------------------------------------------------------
;; Module: Aweshell — Universal Emacs Shell
;; ----------------------------------------------------------------

;;; ================================
;;; REQUIRE & DECLARATIONS
;;; ================================

(require 'eshell)
(require 'cl-lib)
(require 'subr-x)
(require 'seq)

(require 'aweshell-theme)
(require 'aweshell-history)
(require 'aweshell-did-you-mean)
(require 'aweshell-up)
(require 'aweshell-exec-path)
(require 'aweshell-completions nil t)

(defvar eshell-prompt-regexp)
(defvar eshell-prompt-function)
(defvar eshell-command-aliases-list)
(defvar eshell-last-command-name)
(defvar eshell-foreground-command)
(defvar eshell-current-command)
(defvar eshell-banner-message)
(defvar eshell-destroy-buffer-when-process-dies)
(defvar eshell-visual-commands)
(defvar eshell-visual-subcommands)
(defvar eshell-parent-buffer)
(defvar eat-kill-buffer-on-exit)
(defvar eat-exec-hook)
(defvar eat-exit-hook)
(defvar vterm-kill-buffer-on-exit)
(defvar vterm-exit-functions)
(defvar vterm-shell)

(declare-function eshell/clear-scrollback "em-basic" ())
(declare-function eshell/cd "em-dirs" (&rest args))
(declare-function eshell-get-history "em-hist" (n))
(declare-function eshell-write-aliases-list "em-alias" ())
(declare-function eshell-alias-completions "em-alias" (name))
(declare-function company-begin-backend "company" (backend))
(declare-function pcmpl-git-commands "pcmpl-git" ())
(declare-function pcmpl-git-remotes "pcmpl-git" ())
(declare-function pcmpl-git-get-refs "pcmpl-git" (&optional type))
(declare-function aweshell/suggest-update "aweshell" ())
(declare-function aweshell/suggest-clear "aweshell" ())
(declare-function aweshell/suggest-accept "aweshell" ())
(declare-function aweshell/accept-suggestion "aweshell" ())
(declare-function aweshell/tab-complete "aweshell" ())
(declare-function aweshell/company-backend "aweshell" (command &optional arg &rest ignored))
(declare-function company-select-next "company" ())
(declare-function company-select-previous "company" ())
(declare-function company-complete-common-or-cycle "company" ())
(declare-function company-manual-begin "company" ())
(declare-function eat-mode "eat" ())
(declare-function eat-exec "eat" (buffer name command startfile switches))
(declare-function eat-semi-char-mode "eat" ())
(declare-function eat--kill-buffer "eat" (process))
(declare-function eat--eshell-exec-visual "eat" (&rest args))
(declare-function vterm "vterm" (&optional arg))
(declare-function evil-insert-state "evil-states" (&optional arg))

(defsubst aweshell--bol ()
  "Move to beginning of line safely across GNU Emacs versions."
  (if (fboundp 'eshell-bol)
      (with-no-warnings (eshell-bol))
    (beginning-of-line)))

;;; ================================
;;; OS CONFIGURATION
;;; ================================

(defvar aweshell/use-aweshell/exec-path t)

(when (and aweshell/use-aweshell/exec-path
           (featurep 'cocoa))
  (require 'aweshell-exec-path)
  (aweshell/exec-path-initialize))

;;; ================================
;;; CUSTOMIZATION
;;; ================================

(defgroup aweshell nil
  "Multi eshell manager."
  :group 'aweshell)

(defcustom aweshell/banner-message "Welcome to the Awesome Emacs Shell\n"
  "Banner message displayed when opening an Aweshell buffer.
Defaults to single newline to keep clean spacing before the prompt."
  :type '(choice (string :tag "String")
                 (function :tag "Function")
                 (const :tag "None" nil))
  :group 'aweshell)

(defcustom aweshell/complete-selection-key "M-h"
  "The keystroke for complete history auto-suggestions."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/suggest-accept-key "<right>"
  "The keystroke for accepting the full autosuggestion."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/suggest-accept-word-key "M-f"
  "The keystroke for accepting the next word of the autosuggestion."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/clear-buffer-key "C-l"
  "The keystroke for clear buffer."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/sudo-toggle-key "C-S-l"
  "The keystroke for toggle sudo"
  :type 'string
  :group 'aweshell)

(defcustom aweshell/search-history-key "M-'"
  "The keystroke for search history"
  :type 'string
  :group 'aweshell)

(defcustom aweshell/possible-command-color "#e0af68"
  "The color of possible command by `aweshell/validate-command'."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/valid-command-color "#9ece6a"
  "The color of valid command by `aweshell/validate-command'."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/neutral-command-color "#c0caf5"
  "The color of neutral command by `aweshell/validate-command'."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/invalid-command-color "#f7768e"
  "The color of invalid command by `aweshell/validate-command'."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/valid-separator-color "#7dcfff"
  "The color of valid separator by `aweshell/validate-string'."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/valid-constant-color "#bb9af7"
  "The color of valid constant by `aweshell/validate-string'."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/valid-string-color "#e0af68"
  "The color of valid string by `aweshell/validate-string'."
  :type 'string
  :group 'aweshell)

(defcustom aweshell/valid-scape-color "#ff9e64"
  "The color of valid scape by `aweshell/validate-string'."
  :type 'string
  :group 'aweshell)

(defface aweshell/alert-buffer-face
  '((t (:foreground "#ff2d55" :bold t)))
  "Alert buffer face."
  :group 'aweshell)

(defface aweshell/alert-command-face
  '((t (:foreground "#ff9500" :bold t)))
  "Alert command face."
  :group 'aweshell)

(defface aweshell/autosuggest-face
  '((t (:inherit shadow :slant italic)))
  "Face for Aweshell inline ghost-text autosuggestion."
  :group 'aweshell)

(defcustom aweshell/dedicated-window-height 14
  "The height of `aweshell' dedicated window."
  :type 'integer
  :group 'aweshell)

(defcustom aweshell/auto-suggestion-p t
  "Whether auto suggestion like fish.
Default is enable, but sometimes, this feature will insert random indent char.

If this function affects you, disable this option."
  :type 'boolean
  :group 'aweshell)

(defcustom aweshell/search-history-completing-read-fn 'ido-completing-read
  "Function to be used for `completing-read' on search history."
  :type 'function
  :group 'aweshell)

(defcustom aweshell/lock-output nil
  "When non-nil, the output of commands in Eshell automatically becomes read-only."
  :type 'boolean
  :group 'aweshell)

;;; ================================
;;; BUFFER VARIABLES
;;; ================================

(defvar aweshell/buffer-list nil
  "The list of non-dedicated eshell buffers.")

;;; ================================
;;; GLOBAL HOOKS
;;; ================================

(add-hook 'kill-buffer-hook 'aweshell/kill-buffer-hook)

;;; ================================
;;; CUSTOM FUNCTIONS
;;; ================================

(defvar-local aweshell--last-color-context nil
  "Cached frame display context used for local Aweshell highlight colors.")

(defun aweshell--resolve-colors (&optional frame)
  "Resolve syntax highlight color plist for FRAME."
  (let* ((target (or frame (selected-frame)))
         (cells (if (frame-live-p target) (display-color-cells target) 0))
         (raw-p (or (and (fboundp 'display-raw-tty-p) (display-raw-tty-p target))
                    (and (> cells 0) (< cells 256)))))
    (if raw-p
        (list :possible "yellow"
              :valid    "green"
              :neutral  "white"
              :invalid  "red"
              :sep      "cyan"
              :const    "magenta"
              :string   "yellow"
              :scape    "cyan"
              :mode     'raw)
      (let ((get-color (lambda (face fallback)
                         (let ((color (face-foreground face target t)))
                           (if (or (null color)
                                   (not (stringp color))
                                   (string= color "unspecified-fg")
                                   (string= color "unspecified-bg"))
                               fallback
                             color)))))
        (list :possible (funcall get-color 'warning "#e0af68")
              :valid    (funcall get-color 'success "#9ece6a")
              :neutral  (funcall get-color 'default "#c0caf5")
              :invalid  (funcall get-color 'error "#f7768e")
              :sep      (funcall get-color 'font-lock-constant-face "#7dcfff")
              :const    (funcall get-color 'font-lock-constant-face "#bb9af7")
              :string   (funcall get-color 'font-lock-string-face "#e0af68")
              :scape    (funcall get-color 'font-lock-escape-face "#ff9e64")
              :mode     'rich)))))

(defun aweshell/update-custom-color (&optional frame)
  "Update custom colors with theme colors safely for FRAME."
  (interactive)
  (let* ((target (or frame (selected-frame)))
         (palette (aweshell--resolve-colors target))
         (mode (plist-get palette :mode)))
    (if (derived-mode-p 'eshell-mode)
        (progn
          (setq-local aweshell/possible-command-color (plist-get palette :possible))
          (setq-local aweshell/valid-command-color    (plist-get palette :valid))
          (setq-local aweshell/neutral-command-color  (plist-get palette :neutral))
          (setq-local aweshell/invalid-command-color  (plist-get palette :invalid))
          (setq-local aweshell/valid-separator-color  (plist-get palette :sep))
          (setq-local aweshell/valid-constant-color   (plist-get palette :const))
          (setq-local aweshell/valid-string-color     (plist-get palette :string))
          (setq-local aweshell/valid-scape-color      (plist-get palette :scape))
          (setq-local aweshell--last-color-context mode))
      (when (and (frame-live-p target)
                 (not (eq mode 'raw)))
        (setq-default aweshell/possible-command-color (plist-get palette :possible)
                      aweshell/valid-command-color    (plist-get palette :valid)
                      aweshell/neutral-command-color  (plist-get palette :neutral)
                      aweshell/invalid-command-color  (plist-get palette :invalid)
                      aweshell/valid-separator-color  (plist-get palette :sep)
                      aweshell/valid-constant-color   (plist-get palette :const)
                      aweshell/valid-string-color     (plist-get palette :string)
                      aweshell/valid-scape-color      (plist-get palette :scape))))))

(aweshell/update-custom-color)
(advice-add 'load-theme :after (lambda (&rest _)
                                 (run-at-time (expt 2 -1) nil #'aweshell/update-custom-color)))

(defun aweshell/update-custom-color-on-frame (frame)
  "Update custom colors with theme colors when FRAME is created."
  (when (frame-live-p frame)
    (with-selected-frame frame
      (aweshell/update-custom-color frame)
      (dolist (win (window-list frame 'no-minibuf))
        (with-current-buffer (window-buffer win)
          (when (derived-mode-p 'eshell-mode)
            (aweshell/update-custom-color frame)))))))
(add-hook 'after-make-frame-functions #'aweshell/update-custom-color-on-frame)
(add-hook 'eshell-mode-hook #'aweshell/update-custom-color)

;;; ================================
;;; UTILITY FUNCTIONS
;;; ================================

(defun aweshell/kill-buffer-hook ()
  "Function that hook `kill-buffer-hook'."
  (when (eq major-mode 'eshell-mode)
    (let ((killed-buffer (current-buffer)))
      (setq aweshell/buffer-list
            (delq killed-buffer aweshell/buffer-list)))))

(defun aweshell/get-buffer-index ()
  "Get next available buffer index for a new aweshell buffer."
  (let ((indices (aweshell/get-buffer-index-list))
        (counter 1))
    (while (member counter indices)
      (setq counter (1+ counter)))
    counter))

(defun aweshell/get-buffer-names ()
  "Return a deduplicated list of all live `eshell-mode' buffer names across frames."
  (let (eshell-buffer-names)
    (dolist (frame (frame-list))
      (dolist (buffer (buffer-list frame))
        (with-current-buffer buffer
          (when (eq major-mode 'eshell-mode)
            (cl-pushnew (buffer-name buffer) eshell-buffer-names :test #'equal)))))
    eshell-buffer-names))

(defun aweshell/get-buffer-index-list ()
  "Return a sorted list of numeric indices extracted from existing Eshell buffers."
  (let ((eshell-buffer-names (aweshell/get-buffer-names)))
    (if eshell-buffer-names
        (let* ((eshell-buffer-index-strings
                (seq-filter (function
                             (lambda (buffer-index)
                               (and (stringp buffer-index)
                                    (not (equal 0 (string-to-number buffer-index))))))
                            (mapcar (function
                                     (lambda (buffer-name)
                                       (if (integerp (string-match "\\*eshell\\*\\<\\([0-9]+\\)\\>" buffer-name))
                                           (cl-subseq buffer-name (match-beginning 1) (match-end 1))
                                         nil)))
                                    eshell-buffer-names)))
               (eshell-buffer-index-list (sort (seq-map 'string-to-number eshell-buffer-index-strings) '<)))
          eshell-buffer-index-list)
      nil)))

;;; ================================
;;; INTERACTIVE COMMANDS
;;; ================================

(defun aweshell/toggle (&optional arg)
  "Toggle Aweshell buffer.
If ARG is prefix, open in current dir. Reuse existing buffer or create new."
  (interactive "p")
  (if (equal major-mode 'eshell-mode)
      (while (equal major-mode 'eshell-mode)
        (switch-to-prev-buffer))
    (if (eq arg 4)
        (let* ((dir default-directory)
               (existing-buffer
                (catch 'found
                  (dolist (aweshell/buffer aweshell/buffer-list)
                    (with-current-buffer aweshell/buffer
                      (when (equal dir default-directory)
                        (throw 'found aweshell/buffer)))))))
          (if existing-buffer
              (switch-to-buffer existing-buffer)
            (message "No Aweshell buffer with current dir found, creating a new one.")
            (switch-to-buffer (aweshell/new))
            (eshell/cd dir)))
      (aweshell/next))))

(defun aweshell/new ()
  "Create new eshell buffer with customized banner."
  (interactive)
  (let* ((idx (aweshell/get-buffer-index))
         (banner (or (bound-and-true-p aweshell/banner-message)
                     (and (boundp 'eshell-banner-message) eshell-banner-message)))
         (buf (let ((eshell-banner-message banner))
                (eshell idx))))
    (with-current-buffer buf
      (when (boundp 'aweshell/banner-message)
        (setq-local eshell-banner-message aweshell/banner-message)))
    (unless (memq buf aweshell/buffer-list)
      (setq aweshell/buffer-list (nconc aweshell/buffer-list (list buf))))
    buf))

(defun aweshell/next ()
  "Select next eshell buffer.
Create new one if no eshell buffer exists."
  (interactive)
  (if (or (not aweshell/buffer-list) (equal (length aweshell/buffer-list) 0))
      (aweshell/new)
    (let* ((current-buffer-index (cl-position (current-buffer) aweshell/buffer-list))
           (switch-index (if current-buffer-index
                             (if (>= current-buffer-index (- (length aweshell/buffer-list) 1))
                                 0
                               (+ 1 current-buffer-index))
                           0)))
      (switch-to-buffer (nth switch-index aweshell/buffer-list)))))

(defun aweshell/prev ()
  "Select previous eshell buffer.
Create new one if no eshell buffer exists."
  (interactive)
  (if (or (not aweshell/buffer-list) (equal (length aweshell/buffer-list) 0))
      (aweshell/new)
    (let* ((current-buffer-index (cl-position (current-buffer) aweshell/buffer-list))
           (switch-index (if current-buffer-index
                             (if (<= current-buffer-index 0)
                                 (- (length aweshell/buffer-list) 1)
                               (- current-buffer-index 1))
                           (- (length aweshell/buffer-list) 1))))
      (switch-to-buffer (nth switch-index aweshell/buffer-list)))))

(defun aweshell/clear-buffer ()
  "Clear eshell buffer."
  (interactive)
  (when (fboundp 'aweshell/suggest-clear)
    (aweshell/suggest-clear))
  (let ((inhibit-read-only t))
    (eshell/clear-scrollback)))

(defun aweshell/sudo-toggle ()
  "Toggle sudo with current command."
  (interactive)
  (save-excursion
    (let ((commands (buffer-substring-no-properties
                     (progn (aweshell--bol) (point)) (point-max))))
      (if (string-match-p "^sudo " commands)
          (progn
            (aweshell--bol)
            (while (re-search-forward "sudo " nil t)
              (replace-match "" t nil)))
        (progn
          (aweshell--bol)
          (insert "sudo "))))))

(defun aweshell/search-history ()
  "Interactive search eshell history."
  (interactive)
  (save-excursion
    (let ((all-shell-history (aweshell/parse-shell-history)))
      (let ((command (funcall aweshell/search-history-completing-read-fn
                              "Search history: " all-shell-history)))
        (eshell-kill-input)
        (insert command))))
  (end-of-line))

(defun aweshell/switch-buffer ()
  "Switch to another aweshell buffer."
  (interactive)
  (let ((live-aweshell/buffer-list (cl-remove-if-not #'buffer-live-p aweshell/buffer-list)))
    (cond ((= 0 (length live-aweshell/buffer-list))
           (aweshell/new)
           (message "No Aweshell buffer yet, create a new one."))
          ((= 1 (length live-aweshell/buffer-list))
           (switch-to-buffer (nth 0 live-aweshell/buffer-list)))
          (t
           (let* ((completion-extra-properties '(:annotation-function aweshell/switch-buffer--annotate))
                  (buffer-alist (mapcar (lambda (buffer) `(,(buffer-name buffer) . ,buffer))
                                        live-aweshell/buffer-list))
                  (pwd default-directory)
                  (preselect))
             (dolist (buffer live-aweshell/buffer-list)
               (with-current-buffer buffer
                 (when (and
                        (or (not preselect) (< (length preselect) (length default-directory)))
                        (file-in-directory-p pwd default-directory))
                   (setq preselect (propertize default-directory :buffer-name (buffer-name buffer))))))
             (let ((result-buffer (completing-read "Switch to Aweshell buffer: " buffer-alist nil t nil nil
                                                   (get-text-property 0 :buffer-name (or preselect "")))))
               (switch-to-buffer (alist-get result-buffer buffer-alist nil nil #'equal))))))))

(defun aweshell/switch-buffer--annotate (candidate)
  "Return completion annotation string for Aweshell buffer CANDIDATE."
  (let* ((buffer-alist
          (mapcar (lambda (buffer) `(,(buffer-name buffer) . ,buffer)) aweshell/buffer-list))
         (candidate-buffer (alist-get candidate buffer-alist nil nil #'equal)))
    (with-current-buffer candidate-buffer
      (let ((hist (if (fboundp 'eshell-get-history) (eshell-get-history 0) ""))
            (running (or (bound-and-true-p eshell-foreground-command)
                         (bound-and-true-p eshell-current-command))))
        (format "  <%s> %s" (or hist "") (if running "(Running)" ""))))))

;;; ================================
;;; DEDICATED WINDOW
;;; ================================

(defvar aweshell/dedicated-window nil
  "The dedicated `aweshell' window.")

(defvar aweshell/dedicated-buffer nil
  "The dedicated `aweshell' buffer.")

(defun aweshell/current-window-take-height (&optional window)
  "Return the height the `window' takes up.
Not the value of `window-height', it returns usable rows available for WINDOW.
If `window' is nil, get current window."
  (let ((edges (window-edges window)))
    (- (nth 3 edges) (nth 1 edges))))

(defun aweshell/dedicated-exist-p ()
  "Return non-nil if the dedicated Aweshell buffer and window are live.
Checks `aweshell/dedicated-buffer' and `aweshell/dedicated-window'."
  (and (aweshell/buffer-exist-p aweshell/dedicated-buffer)
       (aweshell/window-exist-p aweshell/dedicated-window)))

(defun aweshell/window-exist-p (window)
  "Return `non-nil' if WINDOW exist.
Otherwise return nil."
  (and window (window-live-p window)))

(defun aweshell/buffer-exist-p (buffer)
  "Return `non-nil' if `BUFFER' exist.
Otherwise return nil."
  (and buffer (buffer-live-p buffer)))

(defun aweshell/dedicated-open ()
  "Open dedicated `aweshell' window."
  (interactive)
  (if (aweshell/buffer-exist-p aweshell/dedicated-buffer)
      (if (aweshell/window-exist-p aweshell/dedicated-window)
          (aweshell/dedicated-select-window)
        (aweshell/dedicated-pop-window))
    (aweshell/dedicated-create-window)))

(defun aweshell/dedicated-close ()
  "Close dedicated `aweshell' window."
  (interactive)
  (if (aweshell/dedicated-exist-p)
      (let ((current-window (selected-window)))
        (aweshell/dedicated-select-window)
        (delete-window aweshell/dedicated-window)
        (if (aweshell/window-exist-p current-window)
            (select-window current-window)))
    (message "`AWESHELL DEDICATED' window is not exist.")))

(defun aweshell/dedicated-toggle ()
  "Toggle dedicated `aweshell' window."
  (interactive)
  (if (aweshell/dedicated-exist-p)
      (aweshell/dedicated-close)
    (aweshell/dedicated-open)))

(defun aweshell/dedicated-select-window ()
  "Select aweshell dedicated window."
  (select-window aweshell/dedicated-window)
  (set-window-dedicated-p (selected-window) t))

(defun aweshell/dedicated-pop-window ()
  "Pop aweshell dedicated window if it exists."
  (setq aweshell/dedicated-window (display-buffer (car (aweshell/get-buffer-names)) `(display-buffer-in-side-window (side . bottom) (window-height . ,aweshell/dedicated-window-height))))
  (select-window aweshell/dedicated-window)
  (set-window-buffer aweshell/dedicated-window aweshell/dedicated-buffer)
  (set-window-dedicated-p (selected-window) t))

(defun aweshell/dedicated-create-window ()
  "Create aweshell dedicated window if it not existing."
  (eshell)
  (setq aweshell/dedicated-buffer (current-buffer))
  (previous-buffer)
  (aweshell/dedicated-pop-window))

(defun aweshell/dedicated-split-window ()
  "Split dedicated window at bottom of frame."
  (ignore-errors
    (dotimes (_ 50)
      (windmove-down)))
  (split-window (selected-window) (- (aweshell/current-window-take-height) aweshell/dedicated-window-height))
  (other-window 1)
  (setq aweshell/dedicated-window (selected-window)))

(defun aweshell/dedicated-create-buffer ()
  "Create aweshell dedicated buffer."
  (eshell)
  (setq header-line-format nil)
  (setq aweshell/dedicated-buffer (current-buffer)))

(defun aweshell/delete-other-window-advice (orig-fun &rest args)
  "Advice to prevent dedicated window deletion by `delete-other-windows'."
  (unless (eq (selected-window) aweshell/dedicated-window)
    (let ((aweshell/dedicated-active-p (aweshell/window-exist-p aweshell/dedicated-window)))
      (if aweshell/dedicated-active-p
          (let ((current-window (selected-window)))
            (cl-dolist (win (window-list))
              (when (and (window-live-p win)
                         (not (eq current-window win))
                         (not (window-dedicated-p win)))
                (delete-window win))))
        (apply orig-fun args)))))

(advice-add 'delete-other-windows :around #'aweshell/delete-other-window-advice)

(defun aweshell/dedicated-other-window-advice (orig-fun &rest args)
  "Advice to make `other-window' skip aweshell dedicated window."
  (apply orig-fun args)
  (let ((count (or (nth 0 args) 1)))
    (when (and (aweshell/window-exist-p aweshell/dedicated-window)
               (eq aweshell/dedicated-window (selected-window)))
      (other-window count))))

(advice-add 'other-window :around #'aweshell/dedicated-other-window-advice)

(add-hook 'eshell-mode-hook
          (lambda ()
            (face-remap-add-relative 'hl-line :background (face-background 'default))))

;;; ================================
;;; KEYMAP BINDINGS
;;; ================================

(add-hook 'eshell-mode-hook
          (lambda ()
            (define-key eshell-mode-map (kbd aweshell/clear-buffer-key) 'aweshell/clear-buffer)
            (define-key eshell-mode-map (kbd aweshell/sudo-toggle-key) 'aweshell/sudo-toggle)
            (define-key eshell-mode-map (kbd aweshell/search-history-key) 'aweshell/search-history)
            (define-key eshell-mode-map (kbd "<up>") #'eshell-previous-matching-input-from-input)
            (define-key eshell-mode-map [up] #'eshell-previous-matching-input-from-input)
            (define-key eshell-mode-map (kbd "<down>") #'eshell-next-matching-input-from-input)
            (define-key eshell-mode-map [down] #'eshell-next-matching-input-from-input)
            (define-key eshell-mode-map (kbd "<tab>") #'aweshell/tab-complete)
            (define-key eshell-mode-map (kbd "TAB") #'aweshell/tab-complete)
            (define-key eshell-mode-map (kbd "C-i") #'aweshell/tab-complete)
            (define-key eshell-mode-map (kbd aweshell/complete-selection-key) #'aweshell/accept-suggestion)
            (define-key eshell-mode-map (kbd aweshell/suggest-accept-key) #'aweshell/accept-suggestion)
            (define-key eshell-mode-map [right] #'aweshell/accept-suggestion)
            (define-key eshell-mode-map (kbd "C-f") #'aweshell/accept-suggestion)
            (define-key eshell-mode-map (kbd aweshell/suggest-accept-word-key) #'aweshell/suggest-accept-word)
            (define-key eshell-mode-map (kbd "C-<right>") #'aweshell/suggest-accept-word)
            (define-key eshell-mode-map (kbd "C-e") #'aweshell/suggest-accept-end)
            (define-key eshell-mode-map (kbd "<end>") #'aweshell/suggest-accept-end)
            (define-key eshell-mode-map [end] #'aweshell/suggest-accept-end)
            (define-key eshell-mode-map (kbd "C-c C-c") #'aweshell/cancel-heredoc)))

;;; ================================
;;; COMMAND HIGHLIGHTING
;;; ================================

(defvar aweshell/validate-executable t
  "Search executable in `exec-path` for validating eshell command.")

(defvar aweshell/executable-cache (make-hash-table :test #'equal)
  "In-memory hash table caching executable-find lookups for zero-latency highlighting.")

(defun aweshell/executable-find-cached (command)
  "Return non-nil if COMMAND exists in `exec-path', using `aweshell/executable-cache'."
  (when (and (stringp command) (not (string-empty-p command)))
    (let ((cached (gethash command aweshell/executable-cache 'miss)))
      (if (not (eq cached 'miss))
          cached
        (let ((found (and (ignore-errors (executable-find command)) t)))
          (puthash command found aweshell/executable-cache)
          found)))))

(defun aweshell/command-valid-p (command)
  "Return non-nil if COMMAND is a valid Eshell alias, Elisp function, builtin, path, or executable."
  (and (stringp command)
       (not (string-empty-p command))
       (or (member command '(".." "..." "...." "." "/" "~" "exit" "cd" "export" "unset" "sudo" "doas" "time" "env" "clear" "cls" "clr"))
           (and (boundp 'eshell-command-aliases-list)
                (assoc command eshell-command-aliases-list))
           (functionp (intern-soft command))
           (functionp (intern-soft (concat "eshell/" command)))
           (and aweshell/validate-executable
                (aweshell/executable-find-cached command))
           (and (string-match-p "[/.]" command)
                (ignore-errors (file-exists-p command))))))

(defun aweshell/history-command-valid-p (entry)
  "Return non-nil if the leading command token of history ENTRY is valid."
  (when (and (stringp entry) (not (string-empty-p entry)))
    (let ((tokens (split-string (string-trim-left entry) "[ \t\n]+" t))
          (cmd nil))
      (while (and tokens (null cmd))
        (let ((tok (car tokens)))
          (setq tokens (cdr tokens))
          (unless (or (string-match-p "\\`[A-Za-z_][A-Za-z0-9_]*=" tok)
                      (member tok '("sudo" "doas" "env" "time" "command" "nohup")))
            (setq cmd tok))))
      (and cmd (aweshell/command-valid-p cmd)))))

(defun aweshell/history-input-filter (str)
  "Filter predicate for `eshell-input-filter' excluding blank, space-prefixed, or invalid commands."
  (and (stringp str)
       (not (string-blank-p str))
       (not (string-prefix-p " " str))
       (aweshell/history-command-valid-p str)))

(defun aweshell/on-input-line-p ()
  "Return non-nil if the current line is the active eshell input line."
  (and (derived-mode-p 'eshell-mode)
       (not (bound-and-true-p eat-terminal))
       (boundp 'eshell-last-output-end)
       (markerp eshell-last-output-end)
       (marker-position eshell-last-output-end)
       (>= (line-end-position) (marker-position eshell-last-output-end))
       (not (< (line-beginning-position)
               (save-excursion
                 (goto-char eshell-last-output-end)
                 (line-beginning-position))))))

(defun aweshell/input-bounds ()
  "Return (BEG . END) of the active user command input on the current line, or nil."
  (condition-case nil
      (when (aweshell/on-input-line-p)
        (save-excursion
          (let ((bol (line-beginning-position))
                (eol (line-end-position))
                (out-end (and (boundp 'eshell-last-output-end)
                              (markerp eshell-last-output-end)
                              (marker-position eshell-last-output-end))))
            (goto-char bol)
            (let ((beg (cond
                        ((and out-end (>= out-end bol) (<= out-end eol))
                         out-end)
                        ((and (stringp (bound-and-true-p eshell-prompt-regexp))
                              (not (string-empty-p eshell-prompt-regexp))
                              (looking-at eshell-prompt-regexp))
                         (match-end 0))
                        (t bol))))
              (when (< beg eol)
                (cons beg eol))))))
    (error nil)))

(defun aweshell/validate-command ()
  "Validate and highlight all commands in eshell input line."
  (aweshell/highlight-input-line))

(defalias 'aweshell-validate-command #'aweshell/validate-command)

(defvar aweshell/validate-timer nil
  "Idle timer for validating eshell command.")
(make-variable-buffer-local 'aweshell/validate-timer)

(defvar aweshell/validate-delay (expt 2 -2)
  "Idle timer delay for validating eshell command.")

(defun aweshell/start-validation-timer ()
  "Start idle timer for command validation in eshell."
  (unless (timerp aweshell/validate-timer)
    (setq aweshell/validate-timer
          (run-with-idle-timer aweshell/validate-delay nil
                               (lambda ()
                                 (when (and aweshell/validate-executable
                                            (derived-mode-p 'eshell-mode))
                                   (aweshell/highlight-input-line)))))))

(defun aweshell/stop-validation-timer ()
  "Stop the idle timer used for command validation."
  (when (timerp aweshell/validate-timer)
    (cancel-timer aweshell/validate-timer)
    (setq aweshell/validate-timer nil)))

(defun aweshell/maybe-toggle-validation-timer ()
  "Start or stop the Eshell validation timer based on current buffer."
  (if (derived-mode-p 'eshell-mode)
      (unless aweshell/validate-timer
        (aweshell/start-validation-timer))
    (when aweshell/validate-timer
      (aweshell/stop-validation-timer))))

(add-hook 'eshell-mode-hook #'aweshell/start-validation-timer)
(add-hook 'eshell-exit-hook #'aweshell/stop-validation-timer)

(defun aweshell/highlight-prompt ()
  "Reset input line base face to `aweshell/neutral-command-color`."
  (when-let* ((bounds (aweshell/input-bounds)))
    (let ((inhibit-read-only t)
          (beg (car bounds))
          (end (cdr bounds)))
      (put-text-property beg end 'face `(:foreground ,aweshell/neutral-command-color))
      (put-text-property beg end 'rear-nonsticky t))))

(defun aweshell/highlight-command ()
  "Highlight commands and flags in eshell input line."
  (when-let* ((bounds (aweshell/input-bounds)))
    (let ((inhibit-read-only t)
          (input-beg (car bounds))
          (input-end (cdr bounds)))
      (save-excursion
        (goto-char input-beg)
        (let ((expect-cmd t))
          (while (< (point) input-end)
            (skip-chars-forward " \t" input-end)
            (when (< (point) input-end)
              (cond
               ((looking-at "\\([|&;]+\\|\\(?:[12&]\\)?>>?\\|<+\\)")
                (let ((sep-str (match-string-no-properties 0)))
                  (goto-char (match-end 0))
                  (when (string-match-p "[|&;]" sep-str)
                    (setq expect-cmd t))))
               ((looking-at "\\(?:\"\\(?:\\\\.\\|[^\"\\]\\)*\"\\|'[^']*'\\|[^ \t|&;><]+\\)")
                (let ((tok-beg (match-beginning 0))
                      (tok-end (match-end 0))
                      (tok (match-string-no-properties 0)))
                  (goto-char tok-end)
                  (cond
                   ((and expect-cmd (string-match-p "^[A-Za-z_][A-Za-z0-9_]*=" tok))
                    (put-text-property tok-beg tok-end 'face `(:foreground ,aweshell/valid-constant-color)))
                   (expect-cmd
                    (setq expect-cmd (member tok '("sudo" "doas" "env" "time" "command" "nohup")))
                    (let ((valid (aweshell/command-valid-p tok)))
                      (put-text-property
                       tok-beg tok-end
                       'face `(:foreground ,(if valid
                                                aweshell/valid-command-color
                                              (if aweshell/validate-executable
                                                  aweshell/invalid-command-color
                                                aweshell/possible-command-color))
                                           :weight ,(if valid 'bold 'normal)))))
                   ((string-prefix-p "-" tok)
                    (put-text-property tok-beg tok-end 'face `(:foreground ,aweshell/possible-command-color))))
                  (put-text-property tok-beg tok-end 'rear-nonsticky t)))
               (t
                (forward-char 1))))))))))

(defun aweshell/highlight-separator ()
  "Highlight command separators ; | & in eshell input line."
  (when-let* ((bounds (aweshell/input-bounds)))
    (let ((inhibit-read-only t)
          (input-beg (car bounds))
          (input-end (cdr bounds)))
      (save-excursion
        (goto-char input-beg)
        (let ((case-fold-search nil))
          (while (re-search-forward
                  "\\([;|&]+\\|\\(?:[12&]\\)?>>?\\|<+\\|\\$(\\|\\${\\|[(){}]\\)"
                  input-end t)
            (put-text-property (match-beginning 0) (match-end 0)
                               'face `(:foreground ,aweshell/valid-separator-color :weight bold))
            (put-text-property (match-beginning 0) (match-end 0)
                               'rear-nonsticky t)))))))

(defun aweshell/highlight-string ()
  "Highlight quoted strings in eshell input line."
  (when-let* ((bounds (aweshell/input-bounds)))
    (let ((inhibit-read-only t)
          (input-beg (car bounds))
          (input-end (cdr bounds)))
      (save-excursion
        (goto-char input-beg)
        (let ((case-fold-search nil))
          (while (re-search-forward
                  "\\(\"\\(?:\\\\.\\|[^\"\\]\\)*\"\\|'\\([^']*\\)'\\)"
                  input-end t)
            (put-text-property (match-beginning 0) (match-end 0)
                               'face `(:foreground ,aweshell/valid-string-color))
            (put-text-property (match-beginning 0) (match-end 0)
                               'rear-nonsticky t)))))))

(defun aweshell/highlight-number ()
  "Highlight numbers in eshell input line."
  (when-let* ((bounds (aweshell/input-bounds)))
    (let ((inhibit-read-only t)
          (input-beg (car bounds))
          (input-end (cdr bounds)))
      (save-excursion
        (goto-char input-beg)
        (let ((case-fold-search nil))
          (while (re-search-forward
                  "\\<\\([0-9]+\\(?:\\.[0-9]+\\)?\\)\\>"
                  input-end t)
            (put-text-property (match-beginning 0) (match-end 0)
                               'face `(:foreground ,aweshell/valid-constant-color))
            (put-text-property (match-beginning 0) (match-end 0)
                               'rear-nonsticky t)))))))

(defun aweshell/highlight-input-line (&rest _)
  "Run full syntax highlighting pass on the active Eshell input line."
  (when (and (derived-mode-p 'eshell-mode)
             (aweshell/on-input-line-p))
    (let ((inhibit-modification-hooks t)
          (inhibit-read-only t))
      (let* ((frame (selected-frame))
             (cells (display-color-cells frame))
             (cur-mode (if (or (and (fboundp 'display-raw-tty-p) (display-raw-tty-p frame))
                               (and (> cells 0) (< cells 256)))
                           'raw
                         'rich)))
        (unless (and aweshell/valid-command-color
                     (eq aweshell--last-color-context cur-mode))
          (aweshell/update-custom-color frame)))
      (aweshell/highlight-prompt)
      (aweshell/highlight-command)
      (aweshell/highlight-separator)
      (aweshell/highlight-number)
      (aweshell/highlight-string))))

(defvar aweshell/highlight-timer nil
  "Idle timer for highlight eshell command.")
(make-variable-buffer-local 'aweshell/highlight-timer)

(defvar aweshell/highlight-delay (expt 2 -6)
  "Idle timer delay for highlight eshell command.")

(defun aweshell/start-highlight-timer ()
  "Start change hook for command highlight in eshell."
  (add-hook 'after-change-functions #'aweshell/highlight-input-line nil t))

(defun aweshell/stop-highlight-timer ()
  "Stop change hook for command highlight."
  (remove-hook 'after-change-functions #'aweshell/highlight-input-line t)
  (when (timerp aweshell/highlight-timer)
    (cancel-timer aweshell/highlight-timer)
    (setq aweshell/highlight-timer nil)))

(defun aweshell/maybe-toggle-highlight-timer ()
  "Start or stop the Eshell highlight change hook based on current buffer."
  (if (derived-mode-p 'eshell-mode)
      (aweshell/start-highlight-timer)
    (aweshell/stop-highlight-timer)))

(add-hook 'eshell-mode-hook #'aweshell/start-highlight-timer)
(add-hook 'eshell-exit-hook #'aweshell/stop-highlight-timer)
(add-hook 'buffer-list-update-hook #'aweshell/maybe-toggle-highlight-timer)

;;; ================================
;;; ESHELL EXTENSIONS
;;; ================================

(defalias 'eshell/up 'aweshell/up)
(defalias 'eshell/up-peek 'aweshell/up-peek)

(defcustom aweshell/theme 'aweshell/theme-multi
  "The Eshell prompt theme to use.
Available Universal Shell themes:
  `aweshell/theme-multi'       - 3-line Powerline header (auto-adapts to `single' on TTY)
  `aweshell/theme-multi-mini'  - 2-line tree Powerline header (`single' on TTY)
  `aweshell/theme-single'      - 1-line full capsule (GUI/PTY & Raw TTY)
  `aweshell/theme-single-mini' - 1-line compact capsule without shell/user (GUI/PTY & TTY)"
  :type 'function
  :group 'aweshell)

(defvar aweshell/themes-list
  '(aweshell/theme-multi
    aweshell/theme-multi-mini
    aweshell/theme-single
    aweshell/theme-single-mini)
  "List of canonical Universal Shell themes for Aweshell.")

(defun aweshell/set-theme (style)
  "Set Aweshell prompt theme to STYLE (`multi', `multi-mini', `single', `single-mini')."
  (let* ((name (if (symbolp style) (symbol-name style) (format "%s" style)))
         (clean (string-remove-prefix "aweshell/theme-" (downcase (string-trim name))))
         (fn (pcase clean
               ("multi"       #'aweshell/theme-multi)
               ("multi-mini"  #'aweshell/theme-multi-mini)
               ("single"      #'aweshell/theme-single)
               ("single-mini" #'aweshell/theme-single-mini)
               (_             (let ((sym (intern name)))
                                (if (fboundp sym) sym #'aweshell/theme-multi))))))
    (setq-default aweshell/theme fn)
    (setq-default eshell-prompt-function fn)
    (setq-default eshell-prompt-regexp aweshell/theme-prompt-regexp)
    (dolist (buf (buffer-list))
      (with-current-buffer buf
        (when (derived-mode-p 'eshell-mode)
          (setq-local aweshell/theme fn)
          (setq-local eshell-prompt-function fn)
          (setq-local eshell-prompt-regexp aweshell/theme-prompt-regexp))))
    fn))

(defun aweshell/select-theme ()
  "Interactively select a Universal Shell theme (`multi', `multi-mini', `single', `single-mini')."
  (interactive)
  (let ((selected (completing-read
                   "Aweshell theme (multi/multi-mini/single/single-mini): "
                   '("multi" "multi-mini" "single" "single-mini") nil t nil nil "multi")))
    (unless (string-empty-p selected)
      (let ((fn (aweshell/set-theme selected)))
        (message "Aweshell theme set to: %s" fn)))))

(defun eshell/theme (&optional style)
  "View or switch Aweshell prompt theme from inside Eshell.
Available styles: `multi', `multi-mini', `single', `single-mini'."
  (if (or (null style) (string-empty-p (format "%s" style)))
      (format "Current Aweshell theme: %s (available: multi, multi-mini, single, single-mini)" aweshell/theme)
    (let ((fn (aweshell/set-theme style)))
      (format "Aweshell theme switched to %s" fn))))

(defalias 'eshell/prompt-style 'eshell/theme)

(setq-default eshell-highlight-prompt t)
(setq-default eshell-prompt-regexp aweshell/theme-prompt-regexp)
(setq-default eshell-prompt-function aweshell/theme)
(add-hook 'eshell-mode-hook
          (lambda ()
            (setq-local eshell-highlight-prompt t)
            (setq-local eshell-prompt-regexp aweshell/theme-prompt-regexp)
            (setq-local eshell-prompt-function aweshell/theme)))

(defun aweshell/lock-output-filter ()
  "Apply read-only protection to output if `aweshell/lock-output' is non-nil."
  (when aweshell/lock-output
    (let ((inhibit-read-only t)
          (start eshell-last-output-start)
          (end eshell-last-output-end))
      (save-excursion
        (goto-char start)
        (when (re-search-forward eshell-prompt-regexp end t)
          (setq end (match-beginning 0))))
      (when (< start end)
        (add-text-properties start end
                             '(read-only t
                                         front-sticky (read-only)
                                         rear-nonsticky (read-only)))))))

(add-hook 'eshell-output-filter-functions #'aweshell/lock-output-filter)

;;; ================================
;;; SEMANTIC UI EMISSION
;;; ================================

(defconst aweshell--ui-sep (make-string 64 ?=))

(defun aweshell--ui-color-p ()
  "Return non-nil if current frame or terminal supports color."
  (let ((no-color (getenv "NO_COLOR"))
        (clicolor (getenv "CLICOLOR"))
        (term (or (getenv "TERM") ""))
        (graphic-p (and (fboundp 'display-graphic-p) (display-graphic-p (selected-frame)))))
    (and (or (null no-color) (string= no-color ""))
         (not (equal clicolor "0"))
         (or graphic-p (not (string= term "dumb")))
         (fboundp 'display-color-p)
         (display-color-p (selected-frame)))))

(defun aweshell--ui-icons-p ()
  "Return non-nil if vector glyphs are permitted for UI output."
  (let ((no-icons (getenv "NO_ICONS"))
        (force-raw (or (getenv "FORCE_RAW_TTY") ""))
        (flags (list (or (getenv "RAW_TTY") "")
                     (or (getenv "LC_RAW_TTY") "")
                     (or (getenv "UNIVERSAL_RAW_TTY") "")))
        (term (or (getenv "TERM") ""))
        (graphic-p (and (fboundp 'display-graphic-p) (display-graphic-p (selected-frame)))))
    (and (aweshell--ui-color-p)
         (or (null no-icons) (string= no-icons ""))
         (not (member force-raw '("1" "true" "yes")))
         (or (member "0" flags) (member "false" flags) (member "no" flags)
             (and (not (or (member "1" flags) (member "true" flags) (member "yes" flags)))
                  (or graphic-p
                      (and (not (string= term "linux"))
                           (not (string-match-p "\\`\\(cons25\\|wvt25\\|wsvt\\|vt[0-9]\\)" term)))))))))

(defun aweshell--ui-emit (face glyph plain args &optional stderr)
  "Emit semantic UI line using FACE, GLYPH, PLAIN, ARGS, and optional STDERR."
  (let* ((msg (string-join (mapcar (lambda (x) (format "%s" x)) args) " "))
         (line (cond
                ((aweshell--ui-icons-p) (format "%s %s" (propertize glyph 'face face) msg))
                ((aweshell--ui-color-p) (format "%s %s" (propertize plain 'face face) msg))
                (t (format "%s %s" plain msg)))))
    (if stderr (eshell-errorn line) (eshell-printn line))))

(defun eshell/_ui_step (&rest args)
  "Emit step UI message with ARGS."
  (aweshell--ui-emit '(:foreground "cyan" :weight bold) "==>" "==>" args))

(defun eshell/_ui_sub (&rest args)
  "Emit sub-step UI message with ARGS."
  (aweshell--ui-emit '(:foreground "deep sky blue" :weight bold) "  ↳" "  ->" args))

(defun eshell/_ui_ok (&rest args)
  "Emit success UI message with ARGS."
  (aweshell--ui-emit '(:foreground "green" :weight bold) "  ✔" "  OK" args))

(defun eshell/_ui_warn (&rest args)
  "Emit warning UI message with ARGS."
  (aweshell--ui-emit '(:foreground "yellow" :weight bold) "  " "  WARN" args t))

(defun eshell/_ui_err (&rest args)
  "Emit error UI message with ARGS."
  (aweshell--ui-emit '(:foreground "red" :weight bold) "  ✘" "  FAIL" args t))

(defun eshell/_ui_info (&rest args)
  "Emit info UI message with ARGS."
  (aweshell--ui-emit '(:foreground "magenta" :weight bold) "  " "  INFO" args))

(defun eshell/_ui_banner (&rest args)
  "Emit banner UI delimiter."
  (let ((title (string-join (mapcar (lambda (x) (format "%s" x)) args) " ")))
    (eshell-printn "")
    (if (aweshell--ui-color-p)
        (progn
          (eshell-printn (propertize aweshell--ui-sep 'face '(:foreground "cyan" :weight bold)))
          (eshell-printn (format "  %s" (propertize title 'face '(:weight bold))))
          (eshell-printn (propertize aweshell--ui-sep 'face '(:foreground "cyan" :weight bold))))
      (eshell-printn aweshell--ui-sep)
      (eshell-printn (format "  %s" title))
      (eshell-printn aweshell--ui-sep))
    (eshell-printn "")))

;;; ================================
;;; UNIX ALIASES
;;; ================================

(defun aweshell/setup-aliases ()
  "Setup Unix-like aliases for a familiar shell experience.
Updates alias definitions in memory and writes to disk only when changed,
suppressing minibuffer write messages."
  (require 'em-alias)
  (let ((shadowed '("gs" "gd" "gp" "gl" "glog" "gcm" "gbr" "gsw" "grev"
                    "vs" "vd" "vcs-status" "vcs-diff" "vcs-log" "vcs-commit"
                    "vcs-pull" "vcs-push" "vcs-branch" "vcs-switch" "vcs-add"
                    "vcs-revert" "got-init"
                    "u" "upall" "update-all" "upstp" "upsetup" "update-setup"
                    "setup" "setup-run" "upsh" "update-shell"
                    "uprc" "update-profile" "upprofile" "sync-profile"
                    "uped" "update-editors" "upvt" "update-vault"
                    "upagy" "update-agy" "upext" "update-extensions" "sync-extensions"
                    "upmodes" "update-emacs-modes" "upsys" "update-system"
                    "cleansys" "clean-system" "clearsys" "sysclean" "syscls" "clear-system"
                    "resh" "reinstall-shell" "bsh" "bench-shell" "shell-bench"
                    "cleancache" "ccache" "clean-cache"
                    "take" "take-dir" "mkcd" "cg" "cd-git-root" "cdb" "lt"
                    "extract" "extract-archive" "x" "make-archive" "mkar"
                    "mkzip" "mktar" "mktgz" "mktxz" "mktbz2" "mktzst"
                    "mktlz4" "mktbr" "mktlz" "mktlzma" "mktlzo" "mktZ" "mktz"
                    "upgit" "plgit" "pull-git" "update-git" "psgit" "push-git"
                    "vault-keys" "vault-ssh-config" "vault-status" "vault-audit"
                    "vault-perms" "vault-backup"
                    "runtime" "runtime-exec" "rt"
                    "agy-ct" "agy-container" "agy-native" "agy-compat" "agy-cp"
                    "agy-bhyve" "agy-lx" "agy-kvm" "agy-vz" "agy-wsl"
                    "linux-compat" "compat-run" "linux-host"
                    "userland" "gnu" "bsd" "default"
                    "upwf" "update-wifi" "upnet" "update-network"
                    "net-switch" "net-use" "nsw"
                    "pf-status" "pf-open" "pf-close" "pf-log" "pf-unban"
                    "uplx" "updeb" "update-linux" "upfb" "update-freebsd"
                    "upob" "update-openbsd" "upnb" "update-netbsd"
                    "upp" "upport" "update-ports" "upman" "update-pacman"
                    "upapt" "update-apt" "updnf" "update-dnf" "uptdnf" "update-tdnf"
                    "upzyp" "update-zypper" "upxbps" "update-xbps" "upapk" "update-apk"
                    "uppkg" "update-pkg" "upadd" "uppkgadd" "update-pkg-add"
                    "upin" "uppkgin" "update-pkgin" "upips" "update-ips"
                    "upbrew" "update-brew" "upmas" "update-mas"
                    "upaur" "upyay" "upparu" "update-aur"
                    "upflat" "update-flatpak" "upsnap" "update-snap"
                    "upemerge" "update-emerge" "upnix" "update-nix"
                    "upeopkg" "update-eopkg" "upslack" "update-slackpkg"
                    "upguix" "update-guix" "upopkg" "update-opkg"
                    "fb" "freebsd" "lx" "linux" "vm" "ob" "openbsd" "nb" "netbsd" "il" "illumos" "virt"
                    "fbc" "lxc" "ilc" "cntr" "container" "rp" "restore-point" "checkpoint" "be-save" "zfs-checkpoint"
                    "mount-device" "mntdev" "mdev"
                    "umount-device" "umntdev" "umdev" "udev"
                    "e" "open" "o"
                    "gui" "wgui" "xgui" "wm" "wwm" "xwm" "ewm" "exwm"
                    "upwsl" "update-wsl" "upget" "upscp" "upcho" "upwin"
                    "vault-lock" "vault-unlock" "hist" "hg"))
        (aliases `(("clear" "clear-scrollback")
                   ("cls" "clear-scrollback")
                   ("clr" "clear-scrollback")
                   ("ll" "ls -la $@*")
                   ("la" "ls -a $@*")
                   ("l"  "ls -l $@*")
                   ("lr" "ls -R $@*")
                   ("lar" "ls -aR $@*")
                   ("llr" "ls -laR $@*")
                   (".." "cd ..")
                   ("..." "cd ../..")
                   ("...." "cd ../../..")
                   ("mkdirp" "mkdir -p $@*")
                   ("df" "df -h $@*")
                   ("du" "du -h $@*")
                   ("free" "free -h $@*")
                   ("rm" "rm -i $@*")
                   ("cp" "cp -i $@*")
                   ("mv" "mv -i $@*")
                   ("ga" "git add $@*")
                   ("gc" "git commit $@*")
                   ("tg" "tog $@*")
                   ("tgl" "tog log $@*")
                   ("tgd" "tog diff $@*")
                   ("tgb" "tog blame $@*")
                   ("tgt" "tog tree $@*")
                   ("a" "agy $@*")
                   ("aa" "agy --dangerously-skip-permissions $@*")
                   ("ad" "agy --dangerously-skip-permissions $@*")
                   ("agyc" "agy -c $@*")
                   ("agyr" "agy -c $@*")
                   ("agy-continue" "agy -c $@*")
                   ("agy-return" "agy -c $@*")
                   ("agya" "agy --dangerously-skip-permissions $@*")
                   ("agyd" "agy --dangerously-skip-permissions $@*")
                   ("agy-auto" "agy --dangerously-skip-permissions $@*")
                   ("agy-danger" "agy --dangerously-skip-permissions $@*")
                   ("agyca" "agy -c --dangerously-skip-permissions $@*")
                   ("agycd" "agy -c --dangerously-skip-permissions $@*")
                   ("agyra" "agy -c --dangerously-skip-permissions $@*")
                   ("agyrd" "agy -c --dangerously-skip-permissions $@*")
                   ("agy-continue-auto" "agy -c --dangerously-skip-permissions $@*")
                   ("agy-continue-danger" "agy -c --dangerously-skip-permissions $@*")
                   ("agy-return-auto" "agy -c --dangerously-skip-permissions $@*")
                   ("agy-return-danger" "agy -c --dangerously-skip-permissions $@*")
                   ("antigravity" "agy $@*")
                   ("wewm" "ewm $@*")
                   ("xewm" "exwm $@*")
                   ("ee" "find-file-other-window $1")
                   ("d" "dired $1")
                   ("dired" "dired $1")
                   ("gcc" "gcc -fdiagnostics-color=always $@*")
                   ("g++" "g++ -fdiagnostics-color=always $@*")
                   ("clang" ,(if (eq system-type 'windows-nt)
                                 "clang -fcolor-diagnostics -fansi-escape-codes $@*"
                               "clang -fcolor-diagnostics $@*"))
                   ("clang++" ,(if (eq system-type 'windows-nt)
                                   "clang++ -fcolor-diagnostics -fansi-escape-codes $@*"
                                 "clang++ -fcolor-diagnostics $@*"))
                   ("cc" "cc -fdiagnostics-color=always $@*")
                   ("CC" "CC -fdiagnostics-color=always $@*")
                   ("c++" "c++ -fdiagnostics-color=always $@*")))
        (changed nil))
    (dolist (stale shadowed)
      (when (assoc stale eshell-command-aliases-list)
        (setq eshell-command-aliases-list
              (cl-remove stale eshell-command-aliases-list :key #'car :test #'string=))
        (setq changed t)))
    (dolist (alias-def aliases)
      (let* ((alias (car alias-def))
             (def (cadr alias-def))
             (existing (assoc alias eshell-command-aliases-list)))
        (if existing
            (unless (equal (cadr existing) def)
              (setcdr existing (list def))
              (setq changed t))
          (push (list alias def) eshell-command-aliases-list)
          (setq changed t))))
    (when changed
      (let ((inhibit-message t))
        (eshell-write-aliases-list)))))

(add-hook 'eshell-mode-hook #'aweshell/setup-aliases)

(defun aweshell/invalidate-history-cache (&rest _)
  "Invalidate only the in-memory combined history cache on new Eshell input."
  (if (fboundp 'aweshell/invalidate-eshell-history-cache)
      (aweshell/invalidate-eshell-history-cache)
    (aweshell/reload-shell-history)))

(defun aweshell/warmup-history-cache ()
  "Warm up external shell history cache asynchronously after Eshell opens."
  (when (and (not noninteractive)
             (boundp 'aweshell--external-history-cache)
             (null aweshell--external-history-cache)
             (fboundp 'aweshell/parse-external-history))
    (run-with-idle-timer 0.2 nil #'aweshell/parse-external-history)))

(add-hook 'eshell-mode-hook #'aweshell/warmup-history-cache)
(add-hook 'eshell-input-filter-functions #'aweshell/invalidate-history-cache)

(defun aweshell--eshell-process-env-a (orig-fun &rest args)
  "Invoke ORIG-FUN with ARGS binding Aweshell pager and color env per frame."
  (let* ((frame (selected-frame))
         (raw-tty (and (fboundp 'display-raw-tty-p) (display-raw-tty-p frame)))
         (vars '("FORCE_COLOR" "CLICOLOR_FORCE"
                 "PAGER" "GIT_PAGER" "SYSTEMD_PAGER" "MANPAGER"))
         (env (seq-remove
               (lambda (entry)
                 (seq-some (lambda (var)
                             (or (string= entry var)
                                 (string-prefix-p (concat var "=") entry)))
                           vars))
               (copy-sequence process-environment)))
         (process-environment
          (append '("PAGER=cat"
                    "GIT_PAGER=cat"
                    "SYSTEMD_PAGER=cat"
                    "MANPAGER=cat")
                  (if raw-tty
                      '("FORCE_COLOR" "CLICOLOR_FORCE")
                    '("FORCE_COLOR=1" "CLICOLOR_FORCE=1"))
                  env)))
    (apply orig-fun args)))

(defun aweshell/setup-environment ()
  "Configure buffer-local terminal naming for Aweshell on active frame."
  (let ((frame (selected-frame)))
    (if (and (fboundp 'display-raw-tty-p) (display-raw-tty-p frame))
        (setq-local eshell-term-name
                    (or (and (fboundp 'tty-type) (tty-type frame))
                        (getenv "TERM" frame)
                        "linux"))
      (setq-local eshell-term-name "xterm-256color"))))

(add-hook 'eshell-mode-hook #'aweshell/setup-environment)
(dolist (fn '(eshell-gather-process-output
              eshell-exec-visual
              aweshell-exec-visual
              aweshell/exec-in-term))
  (advice-add fn :around #'aweshell--eshell-process-env-a))

(defun aweshell/set-userland (mode)
  "Switch userland mode to gnu, bsd, or default."
  (let ((m (or mode "status")))
    (cond
     ((member m '("gnu" "GNU"))
      (setenv "SHELL_USERLAND" "gnu")
      (dolist (dir '("/usr/local/libexec/gnubin"
                     "/opt/homebrew/opt/coreutils/libexec/gnubin"
                     "/usr/local/opt/coreutils/libexec/gnubin"))
       (when (file-directory-p dir)
         (setenv "PATH" (concat dir path-separator (getenv "PATH")))
         (add-to-list 'exec-path dir)))
      (message "Aweshell: Userland alternado para GNU."))
     ((member m '("bsd" "BSD"))
      (setenv "SHELL_USERLAND" "bsd")
      (let* ((paths (split-string (or (getenv "PATH") "") path-separator t))
             (clean-paths (seq-remove (lambda (p) (string-suffix-p "/gnubin" p)) paths)))
        (setenv "PATH" (string-join clean-paths path-separator))
        (setq exec-path (seq-remove (lambda (p) (string-suffix-p "/gnubin" p)) exec-path)))
      (message "Aweshell: Userland alternado para BSD."))
     ((member m '("default" "DEFAULT" "native"))
      (setenv "SHELL_USERLAND" "default")
      (let* ((paths (split-string (or (getenv "PATH") "") path-separator t))
             (clean-paths (seq-remove (lambda (p) (string-suffix-p "/gnubin" p)) paths)))
        (setenv "PATH" (string-join clean-paths path-separator))
        (setq exec-path (seq-remove (lambda (p) (string-suffix-p "/gnubin" p)) exec-path)))
      (message "Aweshell: Userland restaurado para o padrão do SO hospedeiro."))
     ((string= m "status")
      (message "Aweshell: Userland ativo: %s" (or (getenv "SHELL_USERLAND") "default")))
     (t
      (message "Uso: userland [gnu|bsd|default|status]")))))

(defun eshell/userland (&optional mode)
  "Switch or show userland mode in Aweshell."
  (aweshell/set-userland (if mode (format "%s" mode) "status")))

(defun eshell/gnu (&rest _)
  "Switch userland to GNU."
  (aweshell/set-userland "gnu"))

(defun eshell/bsd (&rest _)
  "Switch userland to BSD."
  (aweshell/set-userland "bsd"))

(defun eshell/default (&rest _)
  "Switch userland to default."
  (aweshell/set-userland "default"))

;;; --------------------------------
;;; CROSS-PLATFORM SHELL & VAULT BRIDGE
;;; --------------------------------

(defun aweshell--msys-user-homes ()
  "Return candidate MSYS2 user home directories on Windows."
  (when (eq system-type 'windows-nt)
    (let* ((root (or (getenv "MSYS2_ROOT") "C:/msys64"))
           (raw-home (getenv "MSYS2_HOME"))
           (user (or (getenv "MSYS2_USER") (getenv "USERNAME") (user-login-name))))
      (delq nil
            (list (when (and raw-home (not (string-empty-p raw-home)))
                    (if (or (file-directory-p (expand-file-name ".local" raw-home))
                            (file-directory-p (expand-file-name ".emacs.d" raw-home)))
                        raw-home
                      (expand-file-name user raw-home)))
                  (when user (expand-file-name (format "home/%s" user) root))
                  (when user (expand-file-name (format "home/%s" (downcase user)) root)))))))

(defun aweshell--resolve-shell-repo ()
  "Locate the sovereign Universal Shell repository across UNIX and Windows."
  (let* ((xdg-data (or (getenv "XDG_DATA_HOME") (expand-file-name "~/.local/share")))
         (xdg-cfg (or (getenv "XDG_CONFIG_HOME") (expand-file-name "~/.config")))
         (local-app (getenv "LOCALAPPDATA"))
         (win-prof (getenv "USERPROFILE"))
         (msys-homes (aweshell--msys-user-homes))
         (candidates
          (delq nil
                (append
                 (list (getenv "SHELL_REPO_DIR")
                       (expand-file-name "shell" "/usr/local/share")
                       (expand-file-name "shell" xdg-data)
                       (expand-file-name "~/.local/share/shell")
                       (expand-file-name "shell" xdg-cfg)
                       (expand-file-name "~/.shell")
                       (when local-app (expand-file-name "shell" local-app))
                       (when win-prof (expand-file-name ".local/share/shell" win-prof))
                       (when (eq system-type 'windows-nt) "C:/Program Files/Shell"))
                 (mapcar (lambda (h) (expand-file-name ".local/share/shell" h)) msys-homes)))))
    (seq-find (lambda (dir)
                (and (stringp dir)
                     (not (string-empty-p dir))
                     (or (file-exists-p (expand-file-name "shell.sh" dir))
                         (file-exists-p (expand-file-name "target/windows/powershell/profile.ps1" dir)))))
              candidates)))

(defun aweshell--resolve-vault-repo ()
  "Locate the sovereign Universal Vault repository across UNIX and Windows."
  (let* ((xdg-data (or (getenv "XDG_DATA_HOME") (expand-file-name "~/.local/share")))
         (xdg-cfg (or (getenv "XDG_CONFIG_HOME") (expand-file-name "~/.config")))
         (win-prof (getenv "USERPROFILE"))
         (msys-homes (aweshell--msys-user-homes))
         (candidates
          (delq nil
                (append
                 (list (getenv "VAULT_DIR")
                       (expand-file-name "vault" xdg-data)
                       (expand-file-name "~/.local/share/vault")
                       (expand-file-name "vault" xdg-cfg)
                       (expand-file-name "~/.vault")
                       (when win-prof (expand-file-name ".local/share/vault" win-prof))
                       (when win-prof (expand-file-name ".vault" win-prof)))
                 (mapcar (lambda (h) (expand-file-name ".local/share/vault" h)) msys-homes)))))
    (seq-find (lambda (dir)
                (and (stringp dir)
                     (not (string-empty-p dir))
                     (or (file-exists-p (expand-file-name "vault.sh" dir))
                         (file-exists-p (expand-file-name "vault.ps1" dir))
                         (file-exists-p (expand-file-name ".git" dir)))))
              candidates)))

(defun aweshell--windows-pwsh ()
  "Return PowerShell executable path (`pwsh')."
  (executable-find "pwsh"))

(defun aweshell--ps-quote (arg)
  "Quote ARG cleanly inside PowerShell single quotes."
  (concat "'" (replace-regexp-in-string "'" "''" (format "%s" arg) t t) "'"))

(defun aweshell--ps-map-flag (arg)
  "Translate common POSIX flags in ARG to PowerShell switch syntax when applicable."
  (let ((s (format "%s" arg)))
    (pcase s
      ((or "-s" "--status") "-Status")
      ((or "-n" "--dry-run") "-DryRun")
      ((or "-h" "--help") "-Help")
      ((or "-d" "--doctor") "-Doctor")
      ((or "-f" "--force") "-Force")
      ((or "-q" "--quiet") "-Quiet")
      ("--no-config" "-NoConfig")
      ("--install" "-Install")
      ("--backup" "-Backup")
      ("--extensions" "-Extensions")
      ("--pull" "-Pull")
      ("--keys" "-Keys")
      ("--perms" "-Perms")
      ("--export" "-Export")
      (_ s))))

(defun aweshell--noninteractive-flag-p (args)
  "Return non-nil when ARGS request a read-only or help action."
  (cl-some (lambda (a)
             (member (downcase (format "%s" a))
                     '("-s" "--status" "-n" "--dry-run" "-h" "--help"
                       "-d" "--doctor" "-k" "--keys" "-p" "--perms"
                       "-status" "-dryrun" "-help" "-doctor" "status" "help")))
           args))

(defun aweshell--unix-shell-bin ()
  "Return preferred POSIX-compatible shell binary for UNIX bridge execution."
  (or (executable-find "zsh")
      (executable-find "bash")
      (executable-find "sh")
      "sh"))

(defun aweshell--build-unix-shell-cmd (fn-name args &optional include-vault)
  "Build UNIX shell command loading Universal Shell runtime and invoking FN-NAME with ARGS.
When INCLUDE-VAULT is non-nil, export resolved `VAULT_DIR' before sourcing `shell.sh'."
  (let* ((repo (aweshell--resolve-shell-repo))
         (vault (and include-vault (aweshell--resolve-vault-repo)))
         (flat (mapcar (lambda (x) (shell-quote-argument (format "%s" x) t))
                       (flatten-tree args)))
         (arg-str (mapconcat #'identity flat " "))
         (call-str (if (string-empty-p arg-str) fn-name (concat fn-name " " arg-str))))
    (unless repo
      (error "Universal Shell não encontrado no sistema"))
    (concat
     "export SHELL_REPO_DIR=" (shell-quote-argument repo t) "; "
     (if vault (concat "export VAULT_DIR=" (shell-quote-argument vault t) "; ") "")
     ". " (shell-quote-argument (expand-file-name "shell.sh" repo) t) "; "
     call-str)))

(defun aweshell--build-windows-ps-cmd (ps-fn args &optional include-vault ps-map-flags-p)
  "Build PowerShell command loading Universal Shell profile and invoking PS-FN with ARGS.
When INCLUDE-VAULT is non-nil, dot-source `vault.ps1' when present.
When PS-MAP-FLAGS-P is non-nil, map GNU `--flag' forms to PowerShell switches."
  (let* ((repo (aweshell--resolve-shell-repo))
         (vault (and include-vault (aweshell--resolve-vault-repo)))
         (archive-lib (and repo (expand-file-name "target/windows/powershell/lib/archive.ps1" repo)))
         (update-lib (and repo (expand-file-name "target/windows/powershell/lib/update.ps1" repo)))
         (profile (cond
                   ((and (member ps-fn '("Invoke-MakeArchive" "Invoke-ExtractArchive"))
                         archive-lib (file-exists-p archive-lib))
                    archive-lib)
                   ((and (string-match-p "\\`\\(Update-\\|Invoke-Setup\\|Invoke-Profile\\|Invoke-Vault\\)" ps-fn)
                         update-lib (file-exists-p update-lib))
                    update-lib)
                   (t (and repo (expand-file-name "target/windows/powershell/profile.ps1" repo)))))
         (vault-ps (and vault (expand-file-name "vault.ps1" vault)))
         (flat (mapcar (lambda (x)
                         (let ((s (format "%s" x)))
                           (if ps-map-flags-p (aweshell--ps-map-flag s) s)))
                       (flatten-tree args)))
         (arg-str (mapconcat (lambda (s)
                               (if (and ps-map-flags-p (string-prefix-p "-" s))
                                   s
                                 (aweshell--ps-quote s)))
                             flat " ")))
    (concat
     (when (and profile (file-exists-p profile))
       (concat ". " (aweshell--ps-quote (replace-regexp-in-string "/" "\\\\" profile t t)) "; "))
     (when (and vault-ps (file-exists-p vault-ps))
       (concat ". " (aweshell--ps-quote (replace-regexp-in-string "/" "\\\\" vault-ps t t)) "; "))
     "& " ps-fn
     (if (string-empty-p arg-str) "" (concat " " arg-str)))))

(defun aweshell--run-shell-fn (unix-fn ps-fn args &optional visual-p include-vault ps-map-flags-p)
  "Execute UNIX-FN (UNIX) or PS-FN (Windows) with ARGS via inline Eshell or visual TUI."
  (let ((use-visual (and visual-p (not (aweshell--noninteractive-flag-p args)))))
    (if (eq system-type 'windows-nt)
        (let ((pwsh (aweshell--windows-pwsh)))
          (if (not pwsh)
              (message "PowerShell (`pwsh`) não encontrado no PATH.")
            (let* ((ps-cmd (aweshell--build-windows-ps-cmd ps-fn args include-vault ps-map-flags-p))
                   (ps-args (list "-NoLogo" "-NoProfile" "-ExecutionPolicy" "Bypass" "-Command" ps-cmd)))
              (if use-visual
                  (apply #'aweshell-exec-visual pwsh ps-args)
                (apply #'eshell-named-command pwsh ps-args)))))
      (condition-case err
          (let ((sh-bin (aweshell--unix-shell-bin))
                (cmd (aweshell--build-unix-shell-cmd unix-fn args include-vault)))
            (if use-visual
                (aweshell/exec-in-term cmd (format "*aweshell: %s*" unix-fn))
              (eshell-named-command sh-bin (list "-c" cmd))))
        (error
         (message "%s" (error-message-string err)))))))

(defun aweshell--got-worktree-p (&optional dir)
  "Return Got worktree root directory when DIR is inside a Got worktree, or nil."
  (let ((cur (expand-file-name (or dir default-directory))))
    (catch 'found
      (while (and cur (not (string-empty-p cur)))
        (let ((got-dir (expand-file-name ".got" cur)))
          (when (or (file-directory-p got-dir)
                    (file-exists-p (expand-file-name "base-commit" got-dir)))
            (throw 'found cur)))
        (let ((parent (file-name-directory (directory-file-name cur))))
          (if (or (null parent) (string-equal parent cur))
              (throw 'found nil)
            (setq cur parent)))))))

(defun aweshell--vcs-dispatch (got-args git-args)
  "Run `got' with GOT-ARGS inside a Got worktree, else `git' with GIT-ARGS."
  (cond
   ((aweshell--got-worktree-p)
    (apply #'eshell-named-command "got" got-args))
   ((or (file-directory-p ".git")
        (file-regular-p ".git")
        (locate-dominating-file default-directory ".git"))
    (apply #'eshell-named-command "git" git-args))
   (t
    (message "Não é um repositório Git ou Work Tree Got."))))

(defun eshell/ec (&rest args)
  "Open ARGS directly in Emacs buffers without spawning emacsclient."
  (if (null args)
      (switch-to-buffer (current-buffer))
    (dolist (f (flatten-tree args))
      (find-file (expand-file-name (format "%s" f))))))
(defalias 'eshell/emacs-client #'eshell/ec)

(defun eshell/oe (&rest args)
  "Open ARGS in a new Emacs frame directly in Elisp."
  (if (null args)
      (make-frame)
    (dolist (f (flatten-tree args))
      (find-file-other-frame (expand-file-name (format "%s" f))))))
(defalias 'eshell/open-emacs #'eshell/oe)
(defalias 'eshell/emacs-open #'eshell/oe)

(defun eshell/ek (&rest _args)
  "Quit Emacs cleanly via `save-buffers-kill-emacs'."
  (save-buffers-kill-emacs))
(defalias 'eshell/emacs-kill #'eshell/ek)

(defun eshell/er (&rest _args)
  "Restart Emacs natively via `restart-emacs'."
  (if (fboundp 'restart-emacs)
      (restart-emacs)
    (save-buffers-kill-emacs)))
(defalias 'eshell/emacs-restart #'eshell/er)

(defun eshell/es (&rest _args)
  "Ensure Emacs server is running natively."
  (require 'server)
  (unless (server-running-p)
    (server-start))
  "Emacs server ativo.")
(defalias 'eshell/emacs-start #'eshell/es)

(defun eshell/take (&rest args)
  "Create directory and navigate into it."
  (if (null args)
      (message "Uso: take <diretorio>")
    (let ((dir (format "%s" (car args))))
      (make-directory dir t)
      (eshell/cd dir))))

(defalias 'eshell/take-dir 'eshell/take)
(defalias 'eshell/mkcd 'eshell/take)

(defun eshell/cg (&rest _)
  "Change directory to Git or Got repository root."
  (let ((root (or (aweshell--got-worktree-p)
                  (locate-dominating-file default-directory ".git"))))
    (if root
        (eshell/cd root)
      (message "Não está dentro de um repositório Git ou Got."))))

(defalias 'eshell/cd-git-root 'eshell/cg)
(defalias 'eshell/cdb 'eshell/cg)

(defun eshell/cleancache (&rest args)
  "Clean Universal Shell cache with ARGS."
  (aweshell--run-shell-fn "clean-cache" "Clean-Cache" args nil nil t))

(defalias 'eshell/ccache 'eshell/cleancache)
(defalias 'eshell/clean-cache 'eshell/cleancache)

(defun eshell/upgit (&rest args)
  "Update Git and Got repositories recursively."
  (aweshell--run-shell-fn "update-git" "Update-Git" args nil nil t))

(defalias 'eshell/plgit 'eshell/upgit)
(defalias 'eshell/pull-git 'eshell/upgit)
(defalias 'eshell/update-git 'eshell/upgit)

(defun eshell/psgit (&rest args)
  "Push Git and Got repositories recursively."
  (aweshell--run-shell-fn "push-git" "Push-Git" args nil nil t))

(defalias 'eshell/push-git 'eshell/psgit)

(defun eshell/vs (&rest args)
  "VCS status for Got or Git."
  (aweshell--vcs-dispatch (cons "status" args) (append '("status" "--short") args)))

(defalias 'eshell/vcs-status 'eshell/vs)
(defalias 'eshell/gs 'eshell/vs)

(defun eshell/vd (&rest args)
  "VCS diff for Got or Git."
  (aweshell--vcs-dispatch (cons "diff" args) (cons "diff" args)))

(defalias 'eshell/vcs-diff 'eshell/vd)
(defalias 'eshell/gd 'eshell/vd)

(defun eshell/glog (&rest args)
  "VCS compact log for Got or Git."
  (aweshell--vcs-dispatch (append '("log" "-l" "20") args)
                          (append '("log" "--oneline" "--decorate" "--graph" "-n" "20") args)))

(defalias 'eshell/vcs-log 'eshell/glog)

(defun eshell/vcs-commit (&rest args)
  "VCS commit for Got or Git."
  (aweshell--vcs-dispatch (cons "commit" args) (cons "commit" args)))

(defun eshell/gcm (&rest args)
  "VCS commit with message for Got or Git."
  (aweshell--vcs-dispatch (append '("commit" "-m") args) (append '("commit" "-m") args)))

(defun eshell/gl (&rest args)
  "VCS pull (Got fetch + update, or Git pull)."
  (if (aweshell--got-worktree-p)
      (aweshell--run-shell-fn "vcs-pull" "git pull" args nil nil nil)
    (apply #'eshell-named-command "git" (cons "pull" args))))

(defalias 'eshell/vcs-pull 'eshell/gl)

(defun eshell/gp (&rest args)
  "VCS push (Got send or Git push)."
  (aweshell--vcs-dispatch (cons "send" args) (cons "push" args)))

(defalias 'eshell/vcs-push 'eshell/gp)

(defun eshell/gbr (&rest args)
  "VCS branch list/create for Got or Git."
  (aweshell--vcs-dispatch (cons "branch" args) (cons "branch" args)))

(defalias 'eshell/vcs-branch 'eshell/gbr)

(defun eshell/gsw (&rest args)
  "VCS switch branch for Got or Git."
  (aweshell--vcs-dispatch (append '("update" "-b") args) (cons "switch" args)))

(defalias 'eshell/vcs-switch 'eshell/gsw)

(defun eshell/vcs-add (&rest args)
  "VCS stage/track files for Got or Git."
  (aweshell--vcs-dispatch (cons "add" args) (cons "add" args)))

(defun eshell/grev (&rest args)
  "VCS revert/restore files for Got or Git."
  (aweshell--vcs-dispatch (cons "revert" args) (cons "restore" args)))

(defalias 'eshell/vcs-revert 'eshell/grev)

(defun eshell/got-init (&rest args)
  "Clone bare Git repo and initialize Got worktree via Universal Shell."
  (aweshell--run-shell-fn "got-init" "git" args nil nil nil))

(defun eshell/gst (&rest args)
  "Run git status."
  (apply #'eshell-named-command "git" "status" args))

(defun eshell/gco (&rest args)
  "Run git checkout."
  (apply #'eshell-named-command "git" "checkout" args))

(defun eshell/gcb (&rest args)
  "Run git checkout -b."
  (apply #'eshell-named-command "git" "checkout" "-b" args))

(defun eshell/gswc (&rest args)
  "Run git switch -c."
  (apply #'eshell-named-command "git" "switch" "-c" args))

(defun eshell/gaa (&rest args)
  "Run git add --all."
  (apply #'eshell-named-command "git" "add" "--all" args))

(defun eshell/lt (&rest args)
  "List directory tree with ARGS via `eza', `tree', or `ls'."
  (let ((flat (mapcar (lambda (x) (format "%s" x)) (flatten-tree args))))
    (cond
     ((executable-find "eza")
      (apply #'eshell-named-command "eza" (append '("--tree" "--group-directories-first") flat)))
     ((executable-find "tree")
      (apply #'eshell-named-command "tree" flat))
     (t
      (apply #'eshell-named-command "ls" (cons "-R" flat))))))

(defun aweshell--make-archive-interactive-p (args)
  "Return non-nil when `make-archive' ARGS require an interactive format menu."
  (let ((flat (mapcar (lambda (x) (format "%s" x)) (flatten-tree args))))
    (not (seq-some (lambda (a)
                     (or (member a '("-f" "--format" "-h" "--help" "-n" "--dry-run"))
                         (string-prefix-p "--format=" a)))
                   flat))))

(defun eshell/make-archive (&rest args)
  "Create clean archive from directory or repository with ARGS."
  (aweshell--run-shell-fn
   "make-archive" "Invoke-MakeArchive" args
   (aweshell--make-archive-interactive-p args) nil nil))

(defalias 'eshell/mkar 'eshell/make-archive)

(dolist (spec '(("mkzip" . "zip") ("mktar" . "tar") ("mktgz" . "tgz")
                ("mktxz" . "txz") ("mktbz2" . "tbz2") ("mktzst" . "tzst")
                ("mktlz4" . "tlz4") ("mktbr" . "tbr") ("mktlz" . "tlz")
                ("mktlzma" . "tlzma") ("mktlzo" . "tlzo")
                ("mktZ" . "tZ") ("mktz" . "tZ")))
  (let ((fn (intern (concat "eshell/" (car spec))))
        (fmt (cdr spec)))
    (fset fn (lambda (&rest args)
               (apply #'eshell/make-archive "-f" fmt args)))
    (put fn 'function-documentation
         (format "Create a clean `%s' archive with ARGS via `eshell/make-archive'." fmt))))

(defun eshell/extract-archive (&rest args)
  "Extract compressed archives with ARGS via Universal Shell or native tools."
  (if (aweshell--resolve-shell-repo)
      (aweshell--run-shell-fn "extract-archive" "Invoke-ExtractArchive" args nil nil nil)
    (let ((file (format "%s" (car args))))
      (if (or (null args) (not (file-exists-p file)))
          (message "Arquivo '%s' não encontrado." (or file ""))
        (cond
         ((string-match-p "\\.\\(tar\\.bz2\\|tbz2\\)\\'" file)
          (eshell-named-command "tar" (list "-xjvf" file)))
         ((string-match-p "\\.\\(tar\\.gz\\|tgz\\)\\'" file)
          (eshell-named-command "tar" (list "-xzvf" file)))
         ((string-match-p "\\.\\(tar\\.xz\\|txz\\)\\'" file)
          (eshell-named-command "tar" (list "-xJvf" file)))
         ((string-match-p "\\.tar\\.zst\\'" file)
          (eshell-named-command "tar" (list "--zstd" "-xvf" file)))
         ((string-match-p "\\.tar\\'" file)
          (eshell-named-command "tar" (list "-xvf" file)))
         ((string-match-p "\\.gz\\'" file)
          (eshell-named-command "gunzip" (list file)))
         ((string-match-p "\\.bz2\\'" file)
          (eshell-named-command "bunzip2" (list file)))
         ((string-match-p "\\.xz\\'" file)
          (eshell-named-command "unxz" (list file)))
         ((string-match-p "\\.zip\\'" file)
          (eshell-named-command "unzip" (list file)))
         ((string-match-p "\\.7z\\'" file)
          (eshell-named-command "7z" (list "x" file)))
         ((string-match-p "\\.rar\\'" file)
          (eshell-named-command "unrar" (list "x" file)))
         ((string-match-p "\\.Z\\'" file)
          (eshell-named-command "uncompress" (list file)))
         (t
          (message "Formato não suportado para extração: '%s'" file)))))))

(defalias 'eshell/extract 'eshell/extract-archive)
(defalias 'eshell/x 'eshell/extract-archive)

(defun eshell/upall (&rest args)
  "Orchestrate full cross-platform ecosystem and OS update."
  (aweshell--run-shell-fn "update-all" "Update-All" args t t t))

(defalias 'eshell/update-all 'eshell/upall)
(defalias 'eshell/u 'eshell/upall)

(defun eshell/upstp (&rest args)
  "Audit, clone, doctor, or update local Universal Setup without running recipes."
  (aweshell--run-shell-fn "update-setup" "Update-Setup" args nil nil t))

(defalias 'eshell/upsetup 'eshell/upstp)
(defalias 'eshell/update-setup 'eshell/upstp)

(defun eshell/setup (&rest args)
  "Execute Universal Setup orchestrator (`setup.sh') with ARGS."
  (aweshell--run-shell-fn "setup-run" "Invoke-Setup" args t nil nil))

(defalias 'eshell/setup-run 'eshell/setup)

(defun eshell/upsh (&rest args)
  "Update Universal Shell repository."
  (aweshell--run-shell-fn "update-shell" "Update-Shell" args nil nil t))

(defalias 'eshell/update-shell 'eshell/upsh)

(defun eshell/uprc (&rest args)
  "Update Universal Profile repository and sync dotfiles."
  (aweshell--run-shell-fn "update-profile" "Update-Profile" args nil nil t))

(defalias 'eshell/update-profile 'eshell/uprc)
(defalias 'eshell/upprofile 'eshell/uprc)
(defalias 'eshell/sync-profile 'eshell/uprc)

(defun eshell/uped (&rest args)
  "Update text editor configurations."
  (aweshell--run-shell-fn "update-editors" "Update-Editors" args nil nil t))

(defalias 'eshell/update-editors 'eshell/uped)

(defun eshell/upmodes (&rest args)
  "Update Emacs submodules and local packages."
  (aweshell--run-shell-fn "update-emacs-modes" "Update-EmacsModes" args nil nil t))

(defalias 'eshell/update-emacs-modes 'eshell/upmodes)

(defun eshell/upvt (&rest args)
  "Update cryptographic Vault repository and refresh SSH keys."
  (aweshell--run-shell-fn "update-vault" "Update-Vault" args nil t t))

(defalias 'eshell/update-vault 'eshell/upvt)

(defun eshell/upagy (&rest args)
  "Audit or update Antigravity CLI (`agy update')."
  (aweshell--run-shell-fn "update-agy" "Update-Agy" args t nil t))

(defalias 'eshell/update-agy 'eshell/upagy)

(defun eshell/upext (&rest args)
  "Sync declarative IDE extensions (VS Code, VSCodium, Antigravity)."
  (aweshell--run-shell-fn "sync-extensions" "Sync-Extensions" args nil nil t))

(defalias 'eshell/update-extensions 'eshell/upext)
(defalias 'eshell/sync-extensions 'eshell/upext)

(defun eshell/upsys (&rest args)
  "Update OS package managers cleanly across Linux, BSD, and Windows."
  (aweshell--run-shell-fn "update-system" "Update-System" args t nil t))

(defalias 'eshell/update-system 'eshell/upsys)

(defun eshell/cleansys (&rest args)
  "Clean orphan packages and OS package caches."
  (aweshell--run-shell-fn "clean-system" "Clean-System" args t nil t))

(defalias 'eshell/clean-system 'eshell/cleansys)
(defalias 'eshell/clearsys 'eshell/cleansys)
(defalias 'eshell/sysclean 'eshell/cleansys)
(defalias 'eshell/syscls 'eshell/cleansys)
(defalias 'eshell/clear-system 'eshell/cleansys)

(defun eshell/vault-keys (&rest args)
  "Sync SSH keys from Vault into active ssh-agent."
  (aweshell--run-shell-fn "vault-keys" "vault-keys" args nil t t))

(defun eshell/vault-ssh-config (&rest args)
  "Generate or reconcile SSH config Match blocks from Vault keys."
  (aweshell--run-shell-fn "vault-ssh-config" "vault-ssh-config" args nil t t))

(defun eshell/vault-status (&rest args)
  "Inspect cryptographic Vault status."
  (aweshell--run-shell-fn "vault-status" "vault-status" args nil t t))

(defun eshell/vault-audit (&rest args)
  "Audit cryptographic Vault permissions and integrity."
  (aweshell--run-shell-fn "vault-audit" "vault-audit" args nil t t))

(defun eshell/vault-perms (&rest args)
  "Heal restrictive octal permissions on Vault files and directories with ARGS."
  (aweshell--run-shell-fn "vault-perms" "vault-perms" args nil t t))

(defun eshell/vault-lock (&rest args)
  "Lock cryptographic Vault via git-crypt with ARGS."
  (aweshell--run-shell-fn "vault-lock" "vault-lock" args nil t t))

(defun eshell/vault-unlock (&rest args)
  "Unlock cryptographic Vault via git-crypt with ARGS."
  (aweshell--run-shell-fn "vault-unlock" "vault-unlock" args nil t t))

(defun eshell/vault-backup (&rest args)
  "Create encrypted Vault backup with ARGS via Universal Shell."
  (if (eq system-type 'windows-nt)
      (if-let* ((vault (aweshell--resolve-vault-repo))
                (vsh (expand-file-name "vault.sh" vault))
                (sh-bin (or (executable-find "sh") "C:/msys64/usr/bin/sh.exe"))
                ((file-exists-p vsh))
                ((file-executable-p sh-bin)))
          (apply #'eshell-named-command sh-bin vsh "backup" args)
        (message "vault-backup requer vault.sh + MSYS2 sh no Windows."))
    (aweshell--run-shell-fn "vault-backup" "vault-backup" args nil t t)))

(defun eshell/runtime (&rest args)
  "Inspect or configure `SHELL_RUNTIME' mode across UNIX and Windows."
  (aweshell--run-shell-fn "runtime" "runtime" args nil nil nil))

(defun eshell/runtime-exec (&rest args)
  "Execute command inside the active or requested `SHELL_RUNTIME' backend."
  (aweshell--run-shell-fn "runtime-exec" "runtime-exec" args t nil nil))

(defalias 'eshell/rt 'eshell/runtime-exec)

(defun eshell/agy-native (&rest args)
  "Execute Antigravity CLI directly on host."
  (aweshell--run-shell-fn "agy-native" "agy-native" args t nil nil))

(defun eshell/agy-container (&rest args)
  "Execute Antigravity CLI inside an isolated container."
  (aweshell--run-shell-fn "agy-container" "agy-container" args t nil nil))

(defalias 'eshell/agy-ct 'eshell/agy-container)

(defun eshell/agy-compat (&rest args)
  "Execute Antigravity CLI under compatibility layer (FreeBSD Linuxulator / Windows MSYS2)."
  (if (eq system-type 'windows-nt)
      (if-let* ((sh-bin (or (executable-find "zsh") (executable-find "bash") (executable-find "sh"))))
          (apply #'eshell-named-command sh-bin "-lc"
                 (list (mapconcat (lambda (x) (shell-quote-argument (format "%s" x) t))
                                  (cons "agy" (flatten-tree args)) " ")))
        (message "agy-compat requer MSYS2/POSIX shell no Windows."))
    (aweshell--run-shell-fn "agy-compat" "agy" args t nil nil)))

(defalias 'eshell/agy-cp 'eshell/agy-compat)

(defun eshell/agy-bhyve (&rest args)
  "Execute Antigravity CLI in FreeBSD Bhyve Linux VM."
  (if (eq system-type 'windows-nt)
      (message "agy-bhyve é exclusivo do FreeBSD.")
    (aweshell--run-shell-fn "agy-bhyve" "agy" args t nil nil)))

(defalias 'eshell/agy-lx 'eshell/agy-bhyve)

(defun eshell/agy-wsl (&rest args)
  "Execute Antigravity CLI inside Windows WSL with ARGS."
  (aweshell--run-shell-fn "agy" "agy-wsl" args t nil nil))

(defun eshell/agy-kvm (&rest args)
  "Execute Antigravity CLI inside Linux KVM with ARGS."
  (if (eq system-type 'windows-nt)
      (message "agy-kvm é exclusivo de sistemas UNIX/KVM.")
    (aweshell--run-shell-fn "agy-kvm" "agy" args t nil nil)))

(defun eshell/agy-vz (&rest args)
  "Execute Antigravity CLI inside macOS Apple VZ with ARGS."
  (if (eq system-type 'windows-nt)
      (message "agy-vz é exclusivo do macOS.")
    (aweshell--run-shell-fn "agy-vz" "agy" args t nil nil)))

(defun eshell/linux-compat (&rest args)
  "Execute binary under FreeBSD Linuxulator or Windows MSYS2/WSL with ARGS."
  (if (eq system-type 'windows-nt)
      (cond
       ((executable-find "wsl.exe")
        (apply #'eshell-named-command "wsl.exe" args))
       ((or (executable-find "bash") (executable-find "sh"))
        (apply #'eshell-named-command (or (executable-find "bash") (executable-find "sh")) args))
       (t (message "linux-compat requer WSL ou MSYS2 no Windows.")))
    (aweshell--run-shell-fn "linux-compat" "agy" args t nil nil)))

(defalias 'eshell/compat-run 'eshell/linux-compat)

(defun eshell/linux-host (&rest args)
  "Execute command on FreeBSD Bhyve Linux host or Windows WSL with ARGS."
  (if (eq system-type 'windows-nt)
      (if (executable-find "wsl.exe")
          (apply #'eshell-named-command "wsl.exe" args)
        (message "linux-host requer Bhyve (FreeBSD) ou WSL (Windows)."))
    (aweshell--run-shell-fn "linux-host" "linux" args t nil nil)))

(defun eshell/update-wifi (&rest args)
  "Synchronize Wi-Fi credentials with ARGS."
  (aweshell--run-shell-fn "update-wifi" "Update-Wifi" args t t t))

(defalias 'eshell/upwf 'eshell/update-wifi)

(defun eshell/update-network (&rest args)
  "Orchestrate network configuration and connectivity check with ARGS."
  (aweshell--run-shell-fn "update-network" "Update-Network" args t t t))

(defalias 'eshell/upnet 'eshell/update-network)

(defun eshell/net-switch (&rest args)
  "Switch active default network route using ARGS.
Supports universal targets (`eth', `wifi', `usb', `auto', `status') and
explicit interfaces/backends (`wlan', `wifibox', `<iface> [N]')."
  (aweshell--run-shell-fn "net-switch" "Switch-Network" args nil nil nil))

(defalias 'eshell/net-use 'eshell/net-switch)
(defalias 'eshell/nsw 'eshell/net-switch)

(defun aweshell--unix-only-msg (cmd args)
  "Notify that CMD with ARGS is unsupported on Windows unless running on UNIX."
  (if (eq system-type 'windows-nt)
      (progn
        (message "%s é exclusivo de sistemas UNIX/BSD (ignorado no Windows)." cmd)
        nil)
    (aweshell--run-shell-fn cmd cmd args t nil nil)))

(defun eshell/pf-status (&rest args)
  "Inspect BSD PF firewall status and rules with ARGS."
  (if (eq system-type 'windows-nt)
      (aweshell--unix-only-msg "pf-status" args)
    (aweshell--run-shell-fn "pf-status" "pf-status" args nil nil nil)))

(defun eshell/pf-open (&rest args)
  "Open ephemeral PF port rule with ARGS."
  (aweshell--unix-only-msg "pf-open" args))

(defun eshell/pf-close (&rest args)
  "Close ephemeral PF port rule with ARGS."
  (aweshell--unix-only-msg "pf-close" args))

(defun eshell/pf-log (&rest args)
  "Monitor live PF packet log on `pflog0' with ARGS."
  (aweshell--unix-only-msg "pf-log" args))

(defun eshell/pf-unban (&rest args)
  "List or unban IPs in PF bruteforce table with ARGS."
  (aweshell--unix-only-msg "pf-unban" args))

(defun eshell/mount-device (&rest args)
  "Mount mobile device at `~/Device' with ARGS."
  (if (eq system-type 'windows-nt)
      (aweshell--unix-only-msg "mount-device" args)
    (aweshell--run-shell-fn "mount-device" "mount-device" args nil nil nil)))

(defalias 'eshell/mntdev 'eshell/mount-device)
(defalias 'eshell/mdev 'eshell/mount-device)

(defun eshell/umount-device (&rest args)
  "Unmount mobile device from `~/Device' with ARGS."
  (if (eq system-type 'windows-nt)
      (aweshell--unix-only-msg "umount-device" args)
    (aweshell--run-shell-fn "umount-device" "umount-device" args nil nil nil)))

(defalias 'eshell/umntdev 'eshell/umount-device)
(defalias 'eshell/umdev 'eshell/umount-device)
(defalias 'eshell/udev 'eshell/umount-device)

(defun eshell/upwsl (&rest args)
  "Update WSL distribution packages on Windows with ARGS."
  (if (eq system-type 'windows-nt)
      (aweshell--run-shell-fn "update-wsl" "Update-Wsl" args t nil t)
    (message "upwsl aplica-se apenas ao Windows com WSL.")))

(defalias 'eshell/update-wsl 'eshell/upwsl)

(defun eshell/upget (&rest args)
  "Update Winget packages on Windows with ARGS."
  (if (eq system-type 'windows-nt)
      (aweshell--run-shell-fn "update-winget" "Update-Winget" args t nil t)
    (message "upget (Winget) aplica-se apenas ao Windows.")))

(defun eshell/upscp (&rest args)
  "Update Scoop packages on Windows with ARGS."
  (if (eq system-type 'windows-nt)
      (aweshell--run-shell-fn "update-scoop" "Update-Scoop" args t nil t)
    (message "upscp (Scoop) aplica-se apenas ao Windows.")))

(defun eshell/upcho (&rest args)
  "Update Chocolatey packages on Windows with ARGS."
  (if (eq system-type 'windows-nt)
      (aweshell--run-shell-fn "update-choco" "Update-Choco" args t nil t)
    (message "upcho (Chocolatey) aplica-se apenas ao Windows.")))

(defun eshell/upwin (&rest args)
  "Run Windows Update with ARGS."
  (if (eq system-type 'windows-nt)
      (aweshell--run-shell-fn "update-windows" "Update-Windows" args t nil t)
    (message "upwin aplica-se apenas ao Windows.")))

(defun eshell/hist (&rest _)
  "Display Eshell command history interactively."
  (aweshell/search-history))

(defun eshell/hg (&rest args)
  "Filter Eshell command history matching pattern ARGS."
  (let* ((pat (mapconcat (lambda (a) (format "%s" a)) args " "))
         (ring (and (boundp 'eshell-history-ring) eshell-history-ring))
         (items (when (ring-p ring) (ring-elements ring))))
    (mapconcat #'identity
               (if (string-empty-p pat)
                   items
                 (seq-filter (lambda (line) (string-match-p (regexp-quote pat) line))
                             items))
               "\n")))

(defun eshell/uplx (&rest args)
  "Update Linux system packages with ARGS."
  (aweshell--run-shell-fn "update-linux" "Update-System" args t nil t))

(defalias 'eshell/updeb 'eshell/uplx)
(defalias 'eshell/update-linux 'eshell/uplx)

(defun eshell/upfb (&rest args)
  "Update FreeBSD system packages and ports with ARGS."
  (aweshell--run-shell-fn "update-freebsd" "Update-System" args t nil t))

(defalias 'eshell/update-freebsd 'eshell/upfb)

(defun eshell/upob (&rest args)
  "Update OpenBSD system packages and ports with ARGS."
  (aweshell--run-shell-fn "update-openbsd" "Update-System" args t nil t))

(defalias 'eshell/update-openbsd 'eshell/upob)

(defun eshell/upnb (&rest args)
  "Update NetBSD system packages and pkgsrc with ARGS."
  (aweshell--run-shell-fn "update-netbsd" "Update-System" args t nil t))

(defalias 'eshell/update-netbsd 'eshell/upnb)

(defun eshell/update-ports (&rest args)
  "Update BSD ports tree with ARGS."
  (aweshell--run-shell-fn "update-ports" "Update-System" args t nil t))

(defalias 'eshell/upp 'eshell/update-ports)
(defalias 'eshell/upport 'eshell/update-ports)

(dolist (spec '(("update-pacman" ("upman") . "Update-Pacman")
                ("update-apt" ("upapt") . "Update-System")
                ("update-dnf" ("updnf") . "Update-System")
                ("update-tdnf" ("uptdnf") . "Update-System")
                ("update-zypper" ("upzyp") . "Update-System")
                ("update-xbps" ("upxbps") . "Update-System")
                ("update-apk" ("upapk") . "Update-System")
                ("update-pkg" ("uppkg") . "Update-System")
                ("update-pkg-add" ("upadd" "uppkgadd") . "Update-System")
                ("update-pkgin" ("upin" "uppkgin") . "Update-System")
                ("update-ips" ("upips") . "Update-System")
                ("update-brew" ("upbrew") . "Update-System")
                ("update-mas" ("upmas") . "Update-System")
                ("update-aur" ("upaur" "upyay" "upparu") . "Update-System")
                ("update-flatpak" ("upflat") . "Update-System")
                ("update-snap" ("upsnap") . "Update-System")
                ("update-emerge" ("upemerge") . "Update-System")
                ("update-nix" ("upnix") . "Update-System")
                ("update-eopkg" ("upeopkg") . "Update-System")
                ("update-slackpkg" ("upslack") . "Update-System")
                ("update-guix" ("upguix") . "Update-System")
                ("update-opkg" ("upopkg") . "Update-System")))
  (let* ((fn-name (car spec))
         (aliases (cadr spec))
         (ps-name (cddr spec))
         (fn-sym (intern (concat "eshell/" fn-name))))
    (fset fn-sym
          (if (string= fn-name "update-pacman")
              (lambda (&rest args)
                (if (eq system-type 'windows-nt)
                    (if-let* ((pac (or (executable-find "pacman")
                                       (let ((p "C:/msys64/usr/bin/pacman.exe"))
                                         (when (file-executable-p p) p)))))
                        (apply #'eshell-named-command pac "-Syu" args)
                      (message "pacman não encontrado no Windows/MSYS2."))
                  (aweshell--run-shell-fn fn-name ps-name args t nil t)))
            (lambda (&rest args)
              (aweshell--run-shell-fn fn-name ps-name args t nil t))))
    (put fn-sym 'function-documentation
         (format "Run `%s' package manager update with ARGS via Universal Shell." fn-name))
    (dolist (al aliases)
      (defalias (intern (concat "eshell/" al)) fn-sym))))

(defun aweshell--hypervisor-visual-p (args)
  "Return non-nil when hypervisor ARGS request an interactive console or action."
  (let ((first (downcase (format "%s" (or (car args) "")))))
    (not (member first '("status" "list" "--status" "-h" "--help")))))

(defun eshell/fb (&rest args)
  "Dispatch FreeBSD hypervisor / VM command with ARGS."
  (cond
   ((eq system-type 'windows-nt)
    (message "Hypervisor 'freebsd' requer hospedeiro UNIX/Bhyve."))
   ((aweshell--resolve-shell-repo)
    (aweshell--run-shell-fn "freebsd" "freebsd" args
                            (aweshell--hypervisor-visual-p args) nil nil))
   ((executable-find "freebsd")
    (apply #'eshell-named-command "freebsd" args))
   (t
    (message "Comando 'freebsd' não disponível no sistema."))))

(defalias 'eshell/freebsd 'eshell/fb)

(defun eshell/ob (&rest args)
  "Dispatch OpenBSD hypervisor / VM command with ARGS."
  (cond
   ((eq system-type 'windows-nt)
    (message "Hypervisor 'openbsd' requer hospedeiro UNIX."))
   ((aweshell--resolve-shell-repo)
    (aweshell--run-shell-fn "openbsd" "openbsd" args
                            (aweshell--hypervisor-visual-p args) nil nil))
   ((executable-find "openbsd")
    (apply #'eshell-named-command "openbsd" args))
   (t
    (message "Comando 'openbsd' não disponível no sistema."))))

(defalias 'eshell/openbsd 'eshell/ob)

(defun eshell/deb (&rest args)
  "Dispatch Debian / Linux hypervisor or VM command with ARGS."
  (cond
   ((eq system-type 'windows-nt)
    (if (executable-find "wsl.exe")
        (apply #'eshell-named-command "wsl.exe" args)
      (message "Comando 'debian' requer hospedeiro UNIX ou WSL.")))
   ((aweshell--resolve-shell-repo)
    (aweshell--run-shell-fn "linux" "linux" args
                            (aweshell--hypervisor-visual-p args) nil nil))
   ((cl-some #'executable-find '("debian" "linux-host" "linux" "lx"))
    (apply #'eshell-named-command
           (cl-some #'executable-find '("debian" "linux-host" "linux" "lx"))
           args))
   (t
    (message "Comando 'debian' / 'linux-host' não disponível no sistema."))))

(defalias 'eshell/debian 'eshell/deb)

(defun eshell/resh (&rest args)
  "Reinstall and re-bootstrap Universal Shell."
  (aweshell--run-shell-fn "reinstall-shell" "Reinstall-Shell" args t nil t))

(defalias 'eshell/reinstall-shell 'eshell/resh)

(defun eshell/bsh (&rest args)
  "Run shell benchmark suite."
  (aweshell--run-shell-fn "bench-shell" "Bench-Shell" args nil nil t))

(defalias 'eshell/bench-shell 'eshell/bsh)
(defalias 'eshell/shell-bench 'eshell/bsh)

;;; --------------------------------
;;; VISUAL TUI LIFECYCLE
;;; --------------------------------

(defcustom aweshell-visual-commands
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
    "bluetoothctl" "iwctl")
  "List of commands dispatched to visual terminal emulator."
  :type '(repeat string)
  :group 'aweshell)

(defcustom aweshell-visual-subcommands
  '(("git" "log" "diff" "show")
    ("got" "log" "diff" "tree" "blame")
    ("systemctl" "status" "log"))
  "List of command subcommand entries dispatched to visual terminal."
  :type '(repeat (repeat string))
  :group 'aweshell)

(setq-default eshell-destroy-buffer-when-process-dies t)
(setq eshell-destroy-buffer-when-process-dies t)

(defun aweshell/find-fallback-parent-buffer (&optional exclude-buf)
  "Return a live fallback parent buffer excluding EXCLUDE-BUF."
  (or (let ((other (other-buffer exclude-buf t)))
        (when (and (buffer-live-p other)
                   (not (eq other exclude-buf))
                   (not (member (buffer-name other)
                                '("*Messages*" "*Warnings*" "*Backtrace*"
                                  "*Compile-Log*" "*Async-native-compile-log*"))))
          other))
      (cl-find-if
       (lambda (buf)
         (and (buffer-live-p buf)
              (not (eq buf exclude-buf))
              (with-current-buffer buf
                (derived-mode-p 'eshell-mode))))
       (buffer-list))
      (cl-find-if
       (lambda (buf)
         (and (buffer-live-p buf)
              (not (eq buf exclude-buf))
              (not (string-prefix-p " " (buffer-name buf)))))
       (buffer-list))
      (let ((scratch (get-buffer-create "*scratch*")))
        (if (eq scratch exclude-buf)
            (get-buffer-create "*Messages*")
          scratch))))

(defun aweshell/cleanup-visual-buffer (proc-buf &optional parent-buf)
  "Restore PARENT-BUF in windows showing PROC-BUF and kill PROC-BUF."
  (when (and proc-buf (buffer-live-p proc-buf))
    (let* ((origin (or (and parent-buf
                            (buffer-live-p parent-buf)
                            (not (eq parent-buf proc-buf))
                            parent-buf)
                       (with-current-buffer proc-buf
                         (and (boundp 'eshell-parent-buffer)
                              eshell-parent-buffer
                              (buffer-live-p eshell-parent-buffer)
                              (not (eq eshell-parent-buffer proc-buf))
                              eshell-parent-buffer))))
           (target-parent (or origin
                              (aweshell/find-fallback-parent-buffer proc-buf))))
      (when (buffer-live-p target-parent)
        (let* ((wins (get-buffer-window-list proc-buf nil t))
               (sel (selected-window))
               (selected-has-proc (and (window-live-p sel)
                                       (eq (window-buffer sel) proc-buf))))
          (dolist (win wins)
            (when (window-live-p win)
              (set-window-buffer win target-parent)))
          (when (eq (current-buffer) proc-buf)
            (if (or selected-has-proc (null wins))
                (switch-to-buffer target-parent)
              (set-buffer target-parent)))))
      (when-let* ((proc (get-buffer-process proc-buf)))
        (set-process-query-on-exit-flag proc nil))
      (let ((kill-buffer-query-functions nil))
        (when (buffer-live-p proc-buf)
          (kill-buffer proc-buf))))))

(defun aweshell/visual-sentinel (proc &optional _msg)
  "Unconditionally clean up the visual terminal buffer for PROC."
  (when (and (processp proc)
             (memq (process-status proc) '(signal exit closed failed)))
    (let ((proc-buf (process-buffer proc)))
      (when (and proc-buf (buffer-live-p proc-buf))
        (aweshell/cleanup-visual-buffer proc-buf)))
    (ignore-errors (delete-process proc))))

(defun aweshell/attach-visual-cleanup (buf &optional parent-buf)
  "Attach deterministic cleanup on BUF returning to PARENT-BUF."
  (when (and buf (buffer-live-p buf))
    (let ((origin (or (and parent-buf
                           (buffer-live-p parent-buf)
                           (not (eq parent-buf buf))
                           parent-buf)
                      (with-current-buffer buf
                        (and (boundp 'eshell-parent-buffer)
                             eshell-parent-buffer
                             (buffer-live-p eshell-parent-buffer)
                             (not (eq eshell-parent-buffer buf))
                             eshell-parent-buffer)))))
      (with-current-buffer buf
        (when (buffer-live-p origin)
          (setq-local eshell-parent-buffer origin))
        (setq-local eat-kill-buffer-on-exit nil)
        (setq-local vterm-kill-buffer-on-exit nil)
        (remove-hook 'eat-exit-hook #'eat--kill-buffer t)
        (add-hook 'eat-exit-hook
                  (lambda (_proc)
                    (aweshell/cleanup-visual-buffer buf origin))
                  nil t)
        (add-hook 'vterm-exit-functions
                  (lambda (&rest _)
                    (aweshell/cleanup-visual-buffer buf origin))
                  nil t))
      (when-let* ((proc (get-buffer-process buf)))
        (set-process-query-on-exit-flag proc nil)
        (unless (process-get proc 'aweshell-visual-sentinel)
          (process-put proc 'aweshell-visual-sentinel t)
          (let ((sentinel (process-sentinel proc)))
            (if sentinel
                (progn
                  (add-function :after (var sentinel) #'aweshell/visual-sentinel)
                  (set-process-sentinel proc sentinel))
              (set-process-sentinel proc #'aweshell/visual-sentinel))))
        (when (memq (process-status proc) '(signal exit closed failed))
          (aweshell/cleanup-visual-buffer buf origin))))))

(defun aweshell/on-eat-exec (proc)
  "Attach deterministic visual cleanup when Eat starts PROC."
  (when (and proc (processp proc))
    (when-let* ((buf (process-buffer proc)))
      (when (buffer-live-p buf)
        (let ((parent (with-current-buffer buf
                        (and (boundp 'eshell-parent-buffer)
                             eshell-parent-buffer
                             (buffer-live-p eshell-parent-buffer)
                             eshell-parent-buffer))))
          (when (or parent
                    (buffer-local-value 'eat-kill-buffer-on-exit buf))
            (aweshell/attach-visual-cleanup buf parent)))))))

(defun aweshell/eat-eshell-exec-visual-a (orig-fn &rest args)
  "Ensure visual cleanup around ORIG-FN called with ARGS."
  (if (and (aweshell--windows-wt-visual-p args)
           (fboundp 'shell/open-windows-terminal))
      (progn
        (shell/open-windows-terminal default-directory (aweshell--format-windows-wt-cmd args))
        nil)
    (let ((parent-buf (current-buffer))
          (succeeded nil)
          (res nil))
      (unwind-protect
          (progn
            (setq res (apply orig-fn args))
            (setq succeeded t)
            res)
        (let* ((sel (selected-window))
               (wb (and (window-live-p sel) (window-buffer sel)))
               (target-buf (cond
                            ((and (buffer-live-p wb) (not (eq wb parent-buf))) wb)
                            ((and (buffer-live-p (current-buffer))
                                  (not (eq (current-buffer) parent-buf)))
                             (current-buffer)))))
          (when (and target-buf
                     (with-current-buffer target-buf
                       (derived-mode-p 'eat-mode)))
            (if succeeded
                (aweshell/attach-visual-cleanup target-buf parent-buf)
              (aweshell/cleanup-visual-buffer target-buf parent-buf))))))))

(defun aweshell/exec-in-term (cmd-str buf-name)
  "Execute CMD-STR in terminal buffer BUF-NAME via eat, vterm, or ansi-term."
  (let* ((parent-buf (current-buffer))
         (is-win (eq system-type 'windows-nt))
         (win-pwsh (when is-win (aweshell--windows-pwsh)))
         (eat-prog (if is-win (or win-pwsh "cmd.exe") "/usr/bin/env"))
         (eat-args (if is-win
                       (if win-pwsh
                           (list "-NoLogo" "-NoProfile" "-ExecutionPolicy" "Bypass" "-Command" cmd-str)
                         (list "/c" cmd-str))
                     (list "sh" "-c" cmd-str))))
    (cond
     ((and (require 'eat nil t) (fboundp 'eat-exec))
      (let ((buf (get-buffer-create buf-name)))
        (with-current-buffer buf
          (unless (eq major-mode #'eat-mode)
            (eat-mode))
          (setq-local eshell-parent-buffer parent-buf)
          (pop-to-buffer-same-window buf)
          (eat-exec buf buf-name eat-prog nil eat-args)
          (aweshell/attach-visual-cleanup buf parent-buf)
          (when (fboundp 'eat-semi-char-mode)
            (eat-semi-char-mode))
          (when (bound-and-true-p evil-mode)
            (evil-insert-state)))
        buf))
     ((and (require 'vterm nil t) (fboundp 'vterm))
      (let* ((vterm-shell cmd-str)
             (buf (vterm buf-name)))
        (when (buffer-live-p buf)
          (with-current-buffer buf
            (setq-local eshell-parent-buffer parent-buf))
          (aweshell/attach-visual-cleanup buf parent-buf))
        buf))
     ((fboundp 'ansi-term)
      (let ((term-buf (ansi-term (or (getenv "SHELL") (executable-find "sh") "sh")
                                 (string-trim buf-name "\\*" "\\*"))))
        (when (buffer-live-p term-buf)
          (with-current-buffer term-buf
            (setq-local eshell-parent-buffer parent-buf))
          (aweshell/attach-visual-cleanup term-buf parent-buf)
          (when-let* ((proc (get-buffer-process term-buf)))
            (process-send-string proc (concat cmd-str "; exit\n"))))
        term-buf))
     (t
      (message "Nenhum emulador de terminal disponível.")))))

(defun aweshell-exec-visual (&rest args)
  "Execute visual command ARGS in a separate terminal emulator buffer."
  (let* ((parent-buf (current-buffer))
         (is-win (eq system-type 'windows-nt))
         (program (car args))
         (cmd-name (file-name-nondirectory (or program "")))
         (cmd-args (cdr args))
         (full-cmd (mapconcat (lambda (x) (shell-quote-argument (format "%s" x) is-win))
                              (cons program cmd-args) " ")))
    (cond
     ((and (aweshell--windows-wt-visual-p args)
           (fboundp 'shell/open-windows-terminal))
      (shell/open-windows-terminal default-directory (aweshell--format-windows-wt-cmd args))
      nil)
     ((and (require 'eat nil t) (fboundp 'eat-exec))
      (let* ((buf-name (format "*eat: %s*" cmd-name))
             (buf (get-buffer-create buf-name)))
        (with-current-buffer buf
          (unless (eq major-mode #'eat-mode)
            (eat-mode))
          (setq-local eshell-parent-buffer parent-buf)
          (pop-to-buffer-same-window buf)
          (if is-win
              (eat-exec buf buf-name program nil cmd-args)
            (eat-exec buf buf-name "/usr/bin/env" nil (list "sh" "-c" full-cmd)))
          (aweshell/attach-visual-cleanup buf parent-buf)
          (when (fboundp 'eat-semi-char-mode)
            (eat-semi-char-mode))
          (when (bound-and-true-p evil-mode)
            (evil-insert-state)))
        buf))
     ((and (require 'vterm nil t) (fboundp 'vterm))
      (let* ((buf-name (format "*vterm: %s*" cmd-name))
             (vterm-shell full-cmd)
             (buf (vterm buf-name)))
        (when (buffer-live-p buf)
          (with-current-buffer buf
            (setq-local eshell-parent-buffer parent-buf))
          (aweshell/attach-visual-cleanup buf parent-buf))
        buf))
     ((fboundp 'ansi-term)
      (let* ((buf-name (format "term: %s" cmd-name))
             (term-buf (ansi-term (or (getenv "SHELL") (executable-find "sh") "sh") buf-name)))
        (when (buffer-live-p term-buf)
          (with-current-buffer term-buf
            (setq-local eshell-parent-buffer parent-buf))
          (aweshell/attach-visual-cleanup term-buf parent-buf)
          (when-let* ((proc (get-buffer-process term-buf)))
            (process-send-string proc (concat full-cmd "; exit\n"))))
        term-buf))
     (t
      (message "Nenhum emulador de terminal disponível para comando visual.")))))

(defalias 'aweshell/exec-visual #'aweshell-exec-visual)

(defun aweshell--freebsd-script (name)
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

(defun aweshell--local-agy-present-p ()
  "Return non-nil when a local `agy' CLI binary exists on the host."
  (or (and (fboundp 'shell--resolve-agy-bin) (shell--resolve-agy-bin))
      (executable-find "agy")
      (file-executable-p (expand-file-name "~/.gemini/bin/agy"))
      (file-executable-p (expand-file-name "~/.gemini/antigravity-cli/bin/agy"))
      (file-executable-p "/usr/local/bin/agy")))

(defun aweshell--rewrite-visual-args (args)
  "Rewrite visual command ARGS for FreeBSD Linux compat or Bhyve when needed."
  (let* ((prog (car args))
         (cmd (and (stringp prog) (file-name-nondirectory prog)))
         (rt (downcase (or (getenv "SHELL_RUNTIME") "auto")))
         (bhyve-ip (or (getenv "BHYVE_LINUX_IP") (getenv "LINUX_HOST_IP")))
         (bhyve-ok (or (and (stringp bhyve-ip) (not (string-empty-p bhyve-ip)))
                       (and (fboundp 'shell--bhyve-vm-state-present-p)
                            (shell--bhyve-vm-state-present-p))))
         (spec (pcase cmd
                 ((or "agy-compat" "agy-cp") '("compat.sh" . "agy-compat"))
                 ((or "agy-lx" "agy-bhyve") '("bhyve.sh" . "agy-lx"))
                 ((or "a" "agy" "antigravity")
                  (cond
                   ((string= rt "native") nil)
                   ((string= rt "vm") '("bhyve.sh" . "agy-lx"))
                   ((and (member rt '("auto" "compat"))
                         (aweshell--local-agy-present-p))
                    '("compat.sh" . "agy-compat"))
                   ((and (string= rt "auto") bhyve-ok)
                    '("bhyve.sh" . "agy-lx"))
                   (t nil))))))
    (if-let* (((eq system-type 'berkeley-unix))
              (spec)
              (script (aweshell--freebsd-script (car spec))))
        (let* ((flat-args (mapcar (lambda (x) (shell-quote-argument (format "%s" x) t))
                                  (flatten-tree (cdr args))))
               (arg-str (mapconcat #'identity flat-args " "))
               (shell-cmd (format ". %s && %s%s"
                                  (shell-quote-argument script t)
                                  (cdr spec)
                                  (if (string-empty-p arg-str) "" (concat " " arg-str)))))
          (list "sh" "-c" shell-cmd))
      args)))

(defun aweshell--windows-wt-visual-p (args)
  "Return non-nil if ARGS is an interactive TUI command for Windows Terminal."
  (when (and (eq system-type 'windows-nt)
             (bound-and-true-p shell/windows-prefer-wt)
             (executable-find "wt.exe")
             (stringp (car args)))
    (let* ((raw (downcase (file-name-nondirectory (car args))))
           (cmd (if (string-suffix-p ".exe" raw) (substring raw 0 -4) raw))
           (rest (mapcar (lambda (x) (format "%s" x)) (flatten-tree (cdr args))))
           (agy-p (member cmd '("a" "agy" "antigravity" "agy-lx" "agy-compat" "agy-cp"))))
      (and (not (seq-some (lambda (a) (member a '("-h" "--help" "--version"))) rest))
           (or (not agy-p)
               (not (seq-some (lambda (a)
                                (member a '("-p" "--print" "--prompt"
                                            "update" "models" "acp" "agent" "agents"
                                            "mcp" "plugin" "plugins" "changelog")))
                              rest)))))))

(defun aweshell--format-windows-wt-cmd (args)
  "Format visual TUI ARGS command line for Windows Terminal dispatch."
  (let* ((raw (downcase (file-name-nondirectory (car args))))
         (base (if (string-suffix-p ".exe" raw) (substring raw 0 -4) raw))
         (prog (if (member base '("a" "antigravity")) "agy" base))
         (rest (mapcar (lambda (x)
                         (let ((s (format "%s" x)))
                           (if (string-match-p "[ \t'\"]" s)
                               (concat "'" (replace-regexp-in-string "'" "''" s t t) "'")
                             s)))
                       (flatten-tree (cdr args)))))
    (mapconcat #'identity (cons prog rest) " ")))

(defun aweshell/dispatch-visual (orig-fn &rest args)
  "Execute visual command ARGS via `eat' or ORIG-FN fallback.
Falls back to `aweshell-exec-visual' when in-place emulation is unavailable."
  (when (not (fboundp 'eat--eshell-exec-visual))
    (require 'eat nil t))
  (let ((args (aweshell--rewrite-visual-args args)))
    (cond
     ((and (aweshell--windows-wt-visual-p args)
           (fboundp 'shell/open-windows-terminal))
      (shell/open-windows-terminal default-directory (aweshell--format-windows-wt-cmd args))
      nil)
     ((fboundp 'eat--eshell-exec-visual)
      (apply #'eat--eshell-exec-visual args))
     ((or (bound-and-true-p eat-eshell-mode)
          (bound-and-true-p eat-eshell-visual-command-mode))
      (apply orig-fn args))
     (t
      (apply #'aweshell-exec-visual args)))))

(with-eval-after-load 'eat
  (setq-default eshell-destroy-buffer-when-process-dies t)
  (setq eshell-destroy-buffer-when-process-dies t)
  (when (boundp 'eshell-visual-commands)
    (dolist (cmd aweshell-visual-commands)
      (add-to-list 'eshell-visual-commands cmd)))
  (when (boundp 'eshell-visual-subcommands)
    (dolist (sub aweshell-visual-subcommands)
      (add-to-list 'eshell-visual-subcommands sub)))
  (add-hook 'eat-exec-hook #'aweshell/on-eat-exec)
  (advice-add 'eat--eshell-visual-sentinel :override #'aweshell/visual-sentinel)
  (advice-add 'eat--eshell-exec-visual :around #'aweshell/eat-eshell-exec-visual-a))

(with-eval-after-load 'em-term
  (setq-default eshell-destroy-buffer-when-process-dies t)
  (setq eshell-destroy-buffer-when-process-dies t)
  (dolist (cmd aweshell-visual-commands)
    (add-to-list 'eshell-visual-commands cmd))
  (dolist (sub aweshell-visual-subcommands)
    (add-to-list 'eshell-visual-subcommands sub))
  (advice-add 'eshell-term-sentinel :override #'aweshell/visual-sentinel)
  (advice-add 'eshell-exec-visual :around #'aweshell/dispatch-visual))

(defun eshell/nb (&rest args)
  "Dispatch NetBSD hypervisor / VM command with ARGS."
  (cond
   ((eq system-type 'windows-nt)
    (message "Hypervisor 'netbsd' requer hospedeiro UNIX."))
   ((aweshell--resolve-shell-repo)
    (aweshell--run-shell-fn "netbsd" "netbsd" args
                            (aweshell--hypervisor-visual-p args) nil nil))
   ((executable-find "netbsd")
    (apply #'eshell-named-command "netbsd" args))
   (t
    (message "Comando 'netbsd' não disponível no sistema."))))

(defalias 'eshell/netbsd 'eshell/nb)

(defun eshell/vm (&rest args)
  "Dispatch Linux hypervisor / VM command with ARGS."
  (cond
   ((eq system-type 'windows-nt)
    (if (executable-find "wsl.exe")
        (apply #'eshell-named-command "wsl.exe" args)
      (message "Comando 'vm'/'linux' requer hospedeiro UNIX ou WSL.")))
   ((aweshell--resolve-shell-repo)
    (aweshell--run-shell-fn "linux" "linux" args
                            (aweshell--hypervisor-visual-p args) nil nil))
   ((cl-some #'executable-find '("linux" "lx"))
    (apply #'eshell-named-command (cl-some #'executable-find '("linux" "lx")) args))
   (t
    (message "Comando 'linux' / 'lx' não disponível no sistema."))))

(defalias 'eshell/linux 'eshell/vm)
(defalias 'eshell/lx 'eshell/vm)

(defun eshell/il (&rest args)
  "Dispatch illumos/OmniOS hypervisor / VM command with ARGS."
  (if (aweshell--resolve-shell-repo)
      (aweshell--run-shell-fn "illumos" "illumos" args (aweshell--hypervisor-visual-p args) nil nil)
    (message "Comando 'il' / 'illumos' requer Universal Shell.")))
(defalias 'eshell/illumos 'eshell/il)

(defun eshell/virt (&rest args)
  "Dispatch native host hypervisor VM command with ARGS."
  (if (aweshell--resolve-shell-repo)
      (aweshell--run-shell-fn "virt" "virt" args (aweshell--hypervisor-visual-p args) nil nil)
    (message "Comando 'virt' requer Universal Shell.")))

(defun eshell/fbc (&rest args)
  "Dispatch FreeBSD Jail container command with ARGS."
  (if (aweshell--resolve-shell-repo)
      (aweshell--run-shell-fn "fbc" "fbc" args (aweshell--hypervisor-visual-p args) nil nil)
    (message "Comando 'fbc' requer Universal Shell.")))

(defun eshell/lxc (&rest args)
  "Dispatch Linux container command (Devuan+OpenRC/Incus) with ARGS."
  (if (aweshell--resolve-shell-repo)
      (aweshell--run-shell-fn "lxc" "lxc" args (aweshell--hypervisor-visual-p args) nil nil)
    (message "Comando 'lxc' requer Universal Shell.")))

(defun eshell/ilc (&rest args)
  "Dispatch illumos Zone container command with ARGS."
  (if (aweshell--resolve-shell-repo)
      (aweshell--run-shell-fn "ilc" "ilc" args (aweshell--hypervisor-visual-p args) nil nil)
    (message "Comando 'ilc' requer Universal Shell.")))

(defun eshell/cntr (&rest args)
  "Dispatch unified host container command with ARGS."
  (if (aweshell--resolve-shell-repo)
      (aweshell--run-shell-fn "cntr" "cntr" args (aweshell--hypervisor-visual-p args) nil nil)
    (message "Comando 'cntr' requer Universal Shell.")))
(defalias 'eshell/container 'eshell/cntr)

(defun eshell/restore-point (&rest args)
  "Dispatch universal multi-OS/FS restore-point command with ARGS."
  (if (aweshell--resolve-shell-repo)
      (aweshell--run-shell-fn "restore-point" "restore-point" args nil nil nil)
    (message "Comando 'restore-point' requer Universal Shell.")))
(defalias 'eshell/rp 'eshell/restore-point)
(defalias 'eshell/checkpoint 'eshell/restore-point)
(defalias 'eshell/be-save 'eshell/restore-point)
(defalias 'eshell/zfs-checkpoint 'eshell/restore-point)

(defun eshell/gui (&rest args)
  "Launch GUI session."
  (if (executable-find "gui")
      (apply #'eshell-named-command "gui" args)
    (message "Iniciando interface gráfica...")))

(defun eshell/wgui (&rest args)
  "Launch Wayland GUI session."
  (if (executable-find "wgui")
      (apply #'eshell-named-command "wgui" args)
    (message "Iniciando sessão Wayland...")))

(defun eshell/xgui (&rest args)
  "Launch X11 GUI session."
  (if (executable-find "xgui")
      (apply #'eshell-named-command "xgui" args)
    (message "Iniciando sessão X11...")))

(defun eshell/wm (&rest args)
  "Launch Window Manager session."
  (if (executable-find "wm")
      (apply #'eshell-named-command "wm" args)
    (message "Iniciando Window Manager...")))

(defun eshell/wwm (&rest args)
  "Launch Wayland Window Manager session."
  (if (executable-find "wwm")
      (apply #'eshell-named-command "wwm" args)
    (message "Iniciando Wayland Window Manager...")))

(defun eshell/xwm (&rest args)
  "Launch X11 Window Manager session."
  (if (executable-find "xwm")
      (apply #'eshell-named-command "xwm" args)
    (message "Iniciando X11 Window Manager...")))

(defun eshell/ewm (&rest args)
  "Launch Emacs Window Manager."
  (if (fboundp 'ewm-start)
      (ewm-start)
    (if (executable-find "ewm")
        (apply #'eshell-named-command "ewm" args)
      (message "EWM não está carregado neste Emacs."))))

(defun eshell/exwm (&rest args)
  "Launch EXWM."
  (if (fboundp 'exwm-enable)
      (exwm-enable)
    (if (executable-find "exwm")
        (apply #'eshell-named-command "exwm" args)
      (message "EXWM não está carregado neste Emacs."))))

;;; ================================
;;; LOCAL REGION FACE
;;; ================================

(defun aweshell/setup-region-face ()
  "Locally remap region face in eshell."
  (let ((bg (face-background 'region (selected-frame) t)))
    (when (or (null bg)
              (string= bg "unspecified-bg")
              (string= bg "unspecified"))
      (setq bg "#28344a"))
    (face-remap-set-base 'region `(:background ,bg))))

(add-hook 'eshell-mode-hook #'aweshell/setup-region-face)

(defun aweshell/emacs (&rest args)
  "Open a file in Emacs with ARGS, Some habits die hard."
  (if (null args)
      (bury-buffer)
    (let ((file-list (if (fboundp 'flatten-tree)
                         (flatten-tree (reverse args))
                       (with-no-warnings (eshell-flatten-list (reverse args))))))
      (mapc #'find-file (mapcar #'expand-file-name file-list)))))

(defalias 'eshell/e 'aweshell/emacs)

(defun aweshell/open (&rest args)
  "Smart open files, URLs or directories with ARGS.
Code, text files, and PDFs open in Emacs buffers, whereas specialized binary
files (office documents, media) dispatch to system default applications."
  (if (null args)
      (message "Uso: open <arquivo|diretorio|url>")
    (let ((targets (if (fboundp 'flatten-tree)
                       (flatten-tree args)
                     (with-no-warnings (eshell-flatten-list args)))))
      (dolist (target targets)
        (if (fboundp 'emacs/universal-open)
            (emacs/universal-open (format "%s" target))
          (find-file (expand-file-name (format "%s" target))))))))

(defalias 'eshell/open 'aweshell/open)
(defalias 'eshell/o 'aweshell/open)

(defun eshell/procs (&rest _)
  "Open system process manager buffer."
  (proced))

(defun eshell/ediff (file-a file-b)
  "Open Ediff comparing FILE-A and FILE-B."
  (ediff-files (expand-file-name (format "%s" file-a))
               (expand-file-name (format "%s" file-b))))

(defun eshell/calc (&rest args)
  "Calculate expression via Calc or open interactive Calc buffer."
  (if args
      (let ((expr (mapconcat (lambda (a) (format "%s" a)) args " ")))
        (require 'calc)
        (calc-eval expr))
    (calc)))

(defun eshell/hex (target)
  "Open TARGET in Hexl mode for binary inspection."
  (hexl-find-file (expand-file-name (format "%s" target))))

(defun eshell/sql (target)
  "Open SQLite TARGET file in interactive SQLite mode."
  (let ((path (expand-file-name (format "%s" target))))
    (if (fboundp 'sqlite-mode-open-file)
        (sqlite-mode-open-file path)
      (find-file path))))

(defun aweshell/unpack (file &rest args)
  "Unpack FILE with ARGS."
  (let ((command (cl-some (lambda (x)
                            (if (string-match-p (car x) file)
                                (cadr x)))
                          '((".*\.tar.bz2" "tar xjf")
                            (".*\.tar.gz" "tar xzf")
                            (".*\.bz2" "bunzip2")
                            (".*\.rar" "unrar x")
                            (".*\.gz" "gunzip")
                            (".*\.tar" "tar xf")
                            (".*\.tbz2" "tar xjf")
                            (".*\.tgz" "tar xzf")
                            (".*\.zip" "unzip")
                            (".*\.Z" "uncompress")
                            (".*" "echo 'Could not unpack the file:'")))))
    (let ((unpack-command (concat command " " file " " (mapconcat 'identity args " "))))
      (message "Unpack command: %s" unpack-command)
      (eshell-command-result unpack-command))))

(defalias 'eshell/unpack 'aweshell/unpack)

;;; --------------------------------
;;; DIRECTORY BUFFER SYNC
;;; --------------------------------

(defun aweshell/sync-dir-buffer-name ()
  "Change aweshell buffer name by directory change."
  (when (equal major-mode 'eshell-mode)
    (rename-buffer (format "Aweshell: %s" (aweshell/theme-fish-path default-directory))
                   t)))

(add-hook 'eshell-directory-change-hook #'aweshell/sync-dir-buffer-name)
(add-hook 'eshell-mode-hook #'aweshell/sync-dir-buffer-name)

(when (executable-find "git")
  (defun pcmpl-git-commands ()
    "Return the most common git commands by parsing the git output."
    (with-temp-buffer
      (call-process "git" nil (current-buffer) nil "help" "--all")
      (goto-char (point-min))
      (search-forward "\n\n")
      (let (commands)
        (while (re-search-forward
                "^[[:blank:]]+\\([[:word:]-.]+\\)[[:blank:]]*\\([[:word:]-.]+\\)?"
                nil t)
          (push (match-string 1) commands)
          (when (match-string 2)
            (push (match-string 2) commands)))
        (sort commands #'string<))))

  (defconst pcmpl-git-commands (pcmpl-git-commands)
    "List of `git' commands.")

  (defvar pcmpl-git-ref-list-cmd "git for-each-ref refs/ --format='%(refname)'"
    "The `git' command to run to get a list of refs.")

  (defun pcmpl-git-get-refs (type)
    "Return a list of `git' refs filtered by TYPE."
    (with-temp-buffer
      (insert (shell-command-to-string pcmpl-git-ref-list-cmd))
      (goto-char (point-min))
      (let (refs)
        (while (re-search-forward (concat "^refs/" type "/\\(.+\\)$") nil t)
          (push (match-string 1) refs))
        (nreverse refs))))

  (defun pcmpl-git-remotes ()
    "Return a list of remote repositories."
    (split-string (shell-command-to-string "git remote")))

  (defun pcomplete/git ()
    "Completion for `git'."
    (pcomplete-here* pcmpl-git-commands)
    (cond
     ((pcomplete-match "help" 1)
      (pcomplete-here* pcmpl-git-commands))
     ((pcomplete-match (regexp-opt '("pull" "push")) 1)
      (pcomplete-here (pcmpl-git-remotes)))
     ((pcomplete-match "checkout" 1)
      (pcomplete-here* (append (pcmpl-git-get-refs "heads")
                               (pcmpl-git-get-refs "tags"))))
     (t
      (while (pcomplete-here (pcomplete-entries))))))
  )

(add-hook 'eshell-mode-hook
          (lambda ()
            (run-with-idle-timer
             1 nil
             #'(lambda ()
                 (require 'aweshell-did-you-mean)
                 (aweshell/did-you-mean-setup)
                 ))))

(defun aweshell/cat-with-syntax-highlight (filename)
  "Like cat(1) but with syntax highlighting."
  (let ((existing-buffer (get-file-buffer filename))
        (buffer (find-file-noselect filename)))
    (eshell-print
     (with-current-buffer buffer
       (if (fboundp 'font-lock-ensure)
           (font-lock-ensure)
         (with-no-warnings
           (font-lock-fontify-buffer)))
       (let ((contents (buffer-string)))
         (remove-text-properties 0 (length contents) '(read-only nil) contents)
         contents)))
    (unless existing-buffer
      (kill-buffer buffer))
    nil))

(advice-add 'eshell/cat :override #'aweshell/cat-with-syntax-highlight)

(defun eshell-command-alert (process status)
  "Send `alert' with severity based on STATUS when PROCESS finished."
  (let* ((cmd (process-command process))
         (buffer (process-buffer process))
         (msg (replace-regexp-in-string "\n" " " (string-trim (format "%s: %s" (mapconcat 'identity cmd " ")  status))))
         (buffer-visible (member buffer (mapcar #'window-buffer (window-list)))))
    (unless buffer-visible
      (message "%s %s"
               (propertize (format "[Aweshell Alert] %s" (string-remove-prefix "Aweshell: " (buffer-name buffer))) 'face 'aweshell/alert-buffer-face)
               (propertize msg 'face 'aweshell/alert-command-face)))))

(add-hook 'eshell-kill-hook #'eshell-command-alert)

;;; ================================
;;; REDIRECTION & HEREDOC
;;; ================================

(defvar-local aweshell--heredoc-state nil
  "State of active interactive heredoc session: (:cmd CMD :delim DELIM :lines LINES).")

(defun aweshell--heredoc-parse-start (input)
  "Detect if INPUT initiates a heredoc without ending it on the same line.
Returns a plist (:cmd CMD :delim DELIM :lines nil) or nil."
  (let ((clean (string-trim input)))
    (when (and (stringp clean)
               (not (string-match-p "\n" clean))
               (string-match "\\`\\(.*?\\)[ \t]*<<-?[ \t]*\\(['\"]?\\)\\([A-Za-z0-9_]+\\)\\2\\([ \t]*>.*\\)?\\'" clean))
      (let ((cmd (string-trim (match-string 1 clean)))
            (delim (match-string 3 clean))
            (redirs (or (match-string 4 clean) "")))
        (list :cmd (if (string-empty-p cmd) (string-trim redirs) (concat cmd " " (string-trim redirs)))
              :delim delim
              :lines nil)))))

(defun aweshell--rewrite-heredoc-multiline (input)
  "Rewrite complete multiline heredoc in INPUT into printf ... | cmd."
  (if (and (stringp input)
           (string-match "\\`\\(.*?\\)[ \t]*<<-?[ \t]*\\(['\"]?\\)\\([A-Za-z0-9_]+\\)\\2\\([ \t]*>.*\\)?\n\\(\\(?:.\\|\n\\)*?\\)\n[ \t]*\\3[ \t]*\\'" input))
      (let ((cmd (string-trim (match-string 1 input)))
            (redirs (or (match-string 4 input) ""))
            (body (match-string 5 input)))
        (format "printf \"%%s\\n\" %S | %s %s"
                body
                (if (string-empty-p cmd) "cat" cmd)
                (string-trim redirs)))
    input))

(defun aweshell--rewrite-input-redirection (input)
  "Rewrite '< file' to 'cat file | ...' avoiding 'Eshell does not support input redirection'."
  (if (and (stringp input)
           (string-match "[ \t]<[ \t]" input)
           (not (string-match-p "<<\\|<(" input)))
      (if (string-match "\\`\\(.*?\\)[ \t]+<[ \t]*\\([^<>|&;\n\t ]+\\)\\(.*\\)?\\'" input)
          (let ((cmd (string-trim (match-string 1 input)))
                (infile (string-trim (match-string 2 input)))
                (rest (string-trim (or (match-string 3 input) ""))))
            (format "cat %s | %s %s" infile cmd rest))
        input)
    input))

(defun aweshell/cancel-heredoc ()
  "Cancel an in-flight interactive heredoc session."
  (interactive)
  (when aweshell--heredoc-state
    (setq aweshell--heredoc-state nil)
    (insert-before-markers-and-inherit ?\n)
    (insert (propertize "[Heredoc cancelado]\n" 'face 'aweshell/invalid-command-color))
    (eshell-reset)))

(defun aweshell/send-input-advice (orig-fun &optional use-region queue-p no-newline)
  "Advice around `eshell-send-input` to handle interactive heredocs and POSIX redirections."
  (let ((input (buffer-substring-no-properties eshell-last-output-end (point))))
    (cond
     (aweshell--heredoc-state
      (let ((delim (plist-get aweshell--heredoc-state :delim))
            (cmd (plist-get aweshell--heredoc-state :cmd))
            (line (string-trim-right input "\n")))
        (if (string-equal (string-trim line) delim)
            (let* ((body (string-join (nreverse (plist-get aweshell--heredoc-state :lines)) "\n"))
                   (full-cmd (format "printf \"%%s\\n\" %S | %s"
                                     body
                                     (if (string-empty-p cmd) "cat" cmd))))
              (setq aweshell--heredoc-state nil)
              (delete-region eshell-last-output-end (point))
              (insert-before-markers-and-inherit ?\n)
              (set-marker eshell-last-output-end (point))
              (eshell-command full-cmd t))
          (push line (plist-get aweshell--heredoc-state :lines))
          (delete-region eshell-last-output-end (point))
          (insert-before-markers-and-inherit ?\n)
          (let ((inhibit-read-only t))
            (insert (propertize (format "heredoc [%s]> " delim)
                                'face 'aweshell/valid-separator-color
                                'read-only t
                                'rear-nonsticky t
                                'front-sticky t)))
          (set-marker eshell-last-output-end (point))
          (set-marker eshell-last-input-start (point))
          (set-marker eshell-last-input-end (point)))))

     ((aweshell--heredoc-parse-start input)
      (let* ((parsed (aweshell--heredoc-parse-start input))
             (delim (plist-get parsed :delim)))
        (setq aweshell--heredoc-state parsed)
        (delete-region eshell-last-output-end (point))
        (insert-before-markers-and-inherit ?\n)
        (let ((inhibit-read-only t))
          (insert (propertize (format "heredoc [%s]> " delim)
                              'face 'aweshell/valid-separator-color
                              'read-only t
                              'rear-nonsticky t
                              'front-sticky t)))
        (set-marker eshell-last-output-end (point))
        (set-marker eshell-last-input-start (point))
        (set-marker eshell-last-input-end (point))))

     (t
      (when (and (bound-and-true-p company-mode)
                 (fboundp 'company-abort))
        (company-abort))
      (when (fboundp 'aweshell/suggest-clear)
        (aweshell/suggest-clear))
      (let* ((rewritten-heredoc (aweshell--rewrite-heredoc-multiline input))
             (final-input (aweshell--rewrite-input-redirection rewritten-heredoc)))
        (unless (string-equal input final-input)
          (let ((inhibit-read-only t))
            (delete-region eshell-last-output-end (point))
            (insert final-input))))
      (funcall orig-fun use-region queue-p no-newline)))))

(advice-add 'eshell-send-input :around #'aweshell/send-input-advice)

(defun aweshell/interrupt-advice (orig-fun &rest args)
  "Cancel active heredoc session on process interrupt."
  (if aweshell--heredoc-state
      (aweshell/cancel-heredoc)
    (apply orig-fun args)))

(advice-add 'eshell-interrupt-process :around #'aweshell/interrupt-advice)

;;; ================================
;;; INLINE AUTOSUGGESTIONS
;;; ================================

(defvar-local aweshell--suggest-overlay nil
  "Overlay displaying the inline autosuggestion ghost-text.")

(defvar-local aweshell--suggest-current nil
  "Current ghost-text string being displayed after point.")

(defun aweshell/propertize-ghost-text (str)
  "Return STR propertized as ghost-text with cursor anchored before the first character."
  (if (or (null str) (string-empty-p str))
      ""
    (let ((ghost (copy-sequence (propertize str 'face 'aweshell/autosuggest-face))))
      (put-text-property 0 1 'cursor 1 ghost)
      ghost)))

(defun aweshell/suggest-clear ()
  "Clear active autosuggestion overlay and cached candidate."
  (when (overlayp aweshell--suggest-overlay)
    (delete-overlay aweshell--suggest-overlay))
  (setq aweshell--suggest-current nil))

(defun aweshell/suggest-pre-command ()
  "Clear ghost-text overlay before non-acceptance commands so cursor and edits never collide."
  (unless (memq this-command '(aweshell/suggest-accept
                               aweshell/accept-suggestion
                               aweshell/suggest-accept-word
                               aweshell/suggest-accept-end
                               aweshell/tab-complete))
    (aweshell/suggest-clear)))

(defun aweshell/find-suggestion (clean-prefix &optional hist)
  "Find the best autosuggestion candidate for CLEAN-PREFIX in HIST or fallback."
  (condition-case nil
      (when (and (stringp clean-prefix) (not (string-empty-p clean-prefix)))
        (setq hist (or hist (aweshell/parse-shell-history)))
        (let* ((is-single-token (not (string-match-p "[ \t]" clean-prefix)))
               (exact-cmd-p (and is-single-token
                                 (or (and (fboundp 'aweshell/command-valid-p)
                                          (aweshell/command-valid-p clean-prefix))
                                     (and (fboundp 'aweshell/history-command-valid-p)
                                          (aweshell/history-command-valid-p clean-prefix)))))
               (hist-match
                (cl-find-if
                 (lambda (h)
                   (and (stringp h)
                        (string-prefix-p clean-prefix h)
                        (aweshell/history-command-valid-p h)))
                 hist)))
          (cond
           ((and hist-match (string-equal clean-prefix hist-match))
            nil)
           (hist-match
            (let ((suffix (substring hist-match (length clean-prefix))))
              (cond
               ((and exact-cmd-p (not (string-prefix-p " " suffix)))
                (cl-find-if
                 (lambda (h)
                   (and (stringp h)
                        (string-prefix-p (concat clean-prefix " ") h)
                        (aweshell/history-command-valid-p h)))
                 hist))
               (t hist-match))))
           ((and is-single-token (not exact-cmd-p))
            (let* ((aliases (when (boundp 'eshell-command-aliases-list)
                              (mapcar #'car eshell-command-aliases-list)))
                   (builtins (mapcar (lambda (s) (substring s 7))
                                     (all-completions "eshell/" obarray #'fboundp)))
                   (bins (ignore-errors (all-completions clean-prefix (pcomplete-entries))))
                   (candidates (delete-dups (delq nil (append aliases builtins bins))))
                   (matching (cl-remove-if-not
                              (lambda (c)
                                (and (stringp c)
                                     (string-prefix-p clean-prefix c)
                                     (not (string-equal clean-prefix c))
                                     (not (string-match-p "-" c))))
                              candidates))
                   (sorted (sort matching (lambda (a b) (< (length a) (length b))))))
              (car sorted)))
           (t nil))))
    (error nil)))

(defun aweshell/suggest-update ()
  "Update inline autosuggestion ghost-text at point."
  (condition-case nil
      (if (and aweshell/auto-suggestion-p
               (derived-mode-p 'eshell-mode)
               (not aweshell--heredoc-state)
               (not (and (bound-and-true-p company-mode)
                         (fboundp 'company--active-p)
                         (company--active-p)))
               (aweshell/on-input-line-p)
               (= (point) (line-end-position))
               (= (point) (point-max))
               (not (get-text-property (point) 'read-only)))
          (if-let* ((bounds (aweshell/input-bounds))
                    (raw-prefix (buffer-substring-no-properties (car bounds) (point)))
                    (clean-prefix (string-trim-left raw-prefix)))
              (if (and (not (string-empty-p clean-prefix))
                       (not (string-prefix-p " " raw-prefix)))
                  (let* ((hist (aweshell/parse-shell-history))
                         (cand (aweshell/find-suggestion clean-prefix hist)))
                    (if cand
                        (let* ((raw-suffix (substring cand (length clean-prefix)))
                               (suffix (car (split-string raw-suffix "\n"))))
                          (if (and suffix (not (string-empty-p suffix)))
                              (progn
                                (unless (overlayp aweshell--suggest-overlay)
                                  (setq aweshell--suggest-overlay (make-overlay (point) (point) (current-buffer) t nil))
                                  (overlay-put aweshell--suggest-overlay 'priority 1000))
                                (move-overlay aweshell--suggest-overlay (point) (point) (current-buffer))
                                (overlay-put aweshell--suggest-overlay 'after-string
                                             (aweshell/propertize-ghost-text suffix))
                                (setq aweshell--suggest-current suffix))
                            (aweshell/suggest-clear)))
                      (aweshell/suggest-clear)))
                (aweshell/suggest-clear))
            (aweshell/suggest-clear))
        (aweshell/suggest-clear))
    (error (aweshell/suggest-clear))))

(defun aweshell/suggest-accept ()
  "Accept the active autosuggestion or complete selection in company."
  (interactive)
  (condition-case nil
      (cond
       ((and (bound-and-true-p company-mode)
             (fboundp 'company-complete-selection)
             (fboundp 'company--active-p)
             (company--active-p))
        (company-complete-selection))
       ((and aweshell--suggest-current
             (= (point) (point-max)))
        (let ((text aweshell--suggest-current))
          (aweshell/suggest-clear)
          (insert text)
          (when (fboundp 'aweshell/highlight-input-line)
            (aweshell/highlight-input-line))))
       (t
        (unless (= (point) (point-max))
          (if (fboundp 'right-char)
              (right-char 1)
            (forward-char 1)))))
    (error nil)))

(defalias 'aweshell/accept-suggestion #'aweshell/suggest-accept)

(defun aweshell/suggest-accept-word ()
  "Accept the next word of active autosuggestion (Fish / Zsh style)."
  (interactive)
  (condition-case nil
      (if (and aweshell--suggest-current
               (= (point) (point-max)))
          (if (and (stringp aweshell--suggest-current)
                   (string-match "\\`\\([ \t]*[^ \t\n]+[ \t]*\\|[ \t]+\\)" aweshell--suggest-current))
              (let* ((word (match-string 1 aweshell--suggest-current))
                     (rem (substring aweshell--suggest-current (match-end 0))))
                (insert word)
                (if (string-empty-p rem)
                    (aweshell/suggest-clear)
                  (setq aweshell--suggest-current rem)
                  (when (overlayp aweshell--suggest-overlay)
                    (move-overlay aweshell--suggest-overlay (point) (point) (current-buffer))
                    (overlay-put aweshell--suggest-overlay 'after-string
                                 (aweshell/propertize-ghost-text rem))))
                (when (fboundp 'aweshell/highlight-input-line)
                  (aweshell/highlight-input-line)))
            (aweshell/suggest-accept))
        (forward-word 1))
    (error nil)))

(defun aweshell/suggest-accept-end ()
  "Accept full autosuggestion and go to end of line."
  (interactive)
  (condition-case nil
      (if (and aweshell--suggest-current
               (= (point) (point-max)))
          (aweshell/suggest-accept)
        (move-end-of-line 1))
    (error nil)))

;;; ================================
;;; COMPLETION & COMPANY
;;; ================================

(defun aweshell/candidate-annotation (cand)
  "Return semantic category annotation for completion CANDIDATE."
  (condition-case nil
      (cond
       ((and (boundp 'eshell-command-aliases-list)
             (assoc cand eshell-command-aliases-list))
        " [alias]")
       ((fboundp (intern-soft (concat "eshell/" cand)))
        " [builtin]")
       ((member cand '("push" "pull" "status" "commit" "checkout" "branch"
                       "diff" "log" "merge" "rebase" "reset" "stash"
                       "clone" "fetch" "tag" "switch" "restore" "add" "rm"
                       "remote" "init" "revert" "cherry-pick"))
        " [git]")
       ((string-prefix-p "-" cand)
        " [option]")
       ((and (string-suffix-p "/" cand) (file-directory-p cand))
        " [dir]")
       ((file-exists-p cand)
        (if (file-directory-p cand) " [dir]" " [file]"))
       ((and (fboundp 'aweshell/executable-find-cached)
             (aweshell/executable-find-cached cand))
        " [bin]")
       (t ""))
    (error "")))

(defun aweshell/sort-dirs-first (candidates)
  "Sort CANDIDATES placing directories before files and options (Zsh list-dirs-first style)."
  (sort (copy-sequence candidates)
        (lambda (a b)
          (let ((dir-a (or (string-suffix-p "/" a) (ignore-errors (file-directory-p a))))
                (dir-b (or (string-suffix-p "/" b) (ignore-errors (file-directory-p b)))))
            (cond
             ((and dir-a (not dir-b)) t)
             ((and dir-b (not dir-a)) nil)
             (t (string-lessp a b)))))))

(defun aweshell/company-candidates (prefix)
  "Return candidates for PREFIX with pcomplete, valid history filter, and Zsh-like sorting."
  (condition-case nil
      (let* ((bounds (aweshell/input-bounds))
             (input-line (if bounds
                             (buffer-substring-no-properties (car bounds) (point))
                           ""))
             (tokens (split-string input-line))
             (first-word-p (or (null tokens)
                               (and (= (length tokens) 1)
                                    (not (string-suffix-p " " input-line))))))
        (if first-word-p
            (let* ((aliases (and (boundp 'eshell-command-aliases-list)
                                 (mapcar #'car eshell-command-aliases-list)))
                   (builtins (mapcar (lambda (s) (substring s 7))
                                     (all-completions "eshell/" obarray #'fboundp)))
                   (bins (ignore-errors (all-completions prefix (pcomplete-entries))))
                   (hist (cl-remove-if-not
                          (lambda (h)
                            (and (string-prefix-p prefix h)
                                 (aweshell/command-valid-p h)))
                          (mapcar (lambda (cmd) (car (split-string cmd)))
                                  (aweshell/parse-shell-history))))
                   (all (delete-dups (delq nil (append aliases builtins bins hist))))
                   (exact (cl-remove-if-not (lambda (c) (string-prefix-p prefix c)) all)))
              (or exact
                  (cl-remove-if-not (lambda (c) (string-prefix-p prefix c t)) all)))
          (let* ((cmpls (ignore-errors (pcomplete-completions)))
                 (exact (cond
                         ((or (functionp cmpls) (listp cmpls))
                          (all-completions prefix cmpls))
                         (t nil)))
                 (candidates (or exact
                                 (let ((completion-ignore-case t))
                                   (cond
                                    ((or (functionp cmpls) (listp cmpls))
                                     (all-completions prefix cmpls))
                                    (t nil))))))
            (aweshell/sort-dirs-first (delete-dups candidates)))))
    (error nil)))

(defun aweshell/current-word-prefix ()
  "Return the shell token or word prefix before point."
  (buffer-substring-no-properties
   (save-excursion
     (skip-chars-backward "^ \t\n")
     (point))
   (point)))

(defun aweshell/tab-complete ()
  "Complete current input or display selectable options menu on TAB (Zsh style)."
  (interactive)
  (condition-case nil
      (cond
       ((and (bound-and-true-p company-mode)
             (fboundp 'company--active-p)
             (company--active-p))
        (if (fboundp 'company-complete-common-or-cycle)
            (company-complete-common-or-cycle)
          (company-select-next)))

       (t
        (let* ((prefix (aweshell/current-word-prefix))
               (cands (aweshell/company-candidates prefix)))
          (cond
           ((and (bound-and-true-p aweshell--suggest-current)
                 (= (point) (point-max))
                 (or (null cands) (<= (length cands) 1)))
            (aweshell/suggest-accept))

           ((= (length cands) 1)
            (let ((cand (car cands)))
              (when (and (stringp cand)
                         (stringp prefix)
                         (> (length cand) (length prefix))
                         (string-prefix-p prefix cand))
                (insert (substring cand (length prefix))))
              (when (fboundp 'aweshell/suggest-clear)
                (aweshell/suggest-clear))
              (when (fboundp 'aweshell/highlight-input-line)
                (aweshell/highlight-input-line))))

           ((> (length cands) 1)
            (when (fboundp 'aweshell/suggest-clear)
              (aweshell/suggest-clear))
            (let ((common (try-completion prefix cands)))
              (when (and (stringp common)
                         (stringp prefix)
                         (> (length common) (length prefix)))
                (insert (substring common (length prefix)))))
            (if (and (bound-and-true-p company-mode)
                     (fboundp 'company-manual-begin))
                (company-manual-begin)
              (if (fboundp 'completion-at-point)
                  (completion-at-point)
                (pcomplete))))

           ((and (bound-and-true-p aweshell--suggest-current)
                 (= (point) (point-max)))
            (aweshell/suggest-accept))

           (t
            (if (fboundp 'completion-at-point)
                (completion-at-point)
              (pcomplete)))))))
    (error nil)))

(defun aweshell/company-backend (command &optional arg &rest _ignored)
  "`company-mode' backend for Aweshell with rich categorized options."
  (interactive (list 'interactive))
  (cl-case command
    (interactive (company-begin-backend 'aweshell/company-backend))
    (prefix (and (derived-mode-p 'eshell-mode)
                 (not (get-text-property (point) 'read-only))
                 (let ((p (aweshell/current-word-prefix)))
                   (if p p ""))))
    (candidates (aweshell/company-candidates arg))
    (annotation (aweshell/candidate-annotation arg))
    (sorted t)))

(with-eval-after-load 'company
  (define-key company-active-map (kbd "RET")     nil)
  (define-key company-active-map (kbd "<return>") nil)
  (define-key company-active-map (kbd "<right>") #'company-complete-selection)
  (define-key company-active-map [right]         #'company-complete-selection)
  (define-key company-active-map (kbd "C-f")     #'company-complete-selection)
  (define-key company-active-map (kbd "<tab>")   #'company-complete-common-or-cycle)
  (define-key company-active-map (kbd "TAB")     #'company-complete-common-or-cycle)
  (define-key company-active-map (kbd "<backtab>") #'company-select-previous)
  (define-key company-active-map (kbd "S-TAB")   #'company-select-previous))

(add-hook 'eshell-mode-hook
          (lambda ()
            (setq-local eshell-hist-ignoredups t)
            (setq-local eshell-input-filter #'aweshell/history-input-filter)
            (add-hook 'pre-command-hook #'aweshell/suggest-pre-command nil t)
            (add-hook 'post-command-hook #'aweshell/suggest-update nil t)
            (add-hook 'kill-buffer-hook #'aweshell/suggest-clear nil t)
            (when (fboundp 'company-mode)
              (company-mode 1)
              (setq-local company-idle-delay nil)
              (setq-local company-minimum-prefix-length 1)
              (setq-local company-backends '(aweshell/company-backend)))
            (when (fboundp 'completion-preview-mode)
              (completion-preview-mode -1))))


;;; ================================================================
;;; PARIDADE CANONICA ADICIONAL (AGY-EXPORT, VAULT-AGE, NET-HEAL, VMS)
;;; ================================================================
(defun eshell/agy-export (&rest args)
  "Export Antigravity CLI session with secret redaction using ARGS."
  (aweshell--run-shell-fn "agy-export" "agy-export" args nil nil nil))
(defalias 'eshell/agy-exp 'eshell/agy-export)
(defalias 'eshell/agye 'eshell/agy-export)

(defun eshell/vault-age-encrypt (&rest args)
  "Encrypt file(s) with Vault Age recipient using ARGS."
  (aweshell--run-shell-fn "vault-age-encrypt" "vault-age-encrypt" args nil t t))

(defun eshell/vault-age-decrypt (&rest args)
  "Decrypt Age-encrypted file(s) with Vault identity using ARGS."
  (aweshell--run-shell-fn "vault-age-decrypt" "vault-age-decrypt" args nil t t))

(defun eshell/vault-age-keygen (&rest args)
  "Generate or inspect Vault Age identity key using ARGS."
  (aweshell--run-shell-fn "vault-age-keygen" "vault-age-keygen" args nil t t))

(defun eshell/net-heal (&rest args)
  "Diagnose and self-heal network/Wi-Fi connectivity using ARGS."
  (aweshell--run-shell-fn "net-heal" "net-heal" args nil nil nil))
(defalias 'eshell/nheal 'eshell/net-heal)
(defalias 'eshell/wifi-heal 'eshell/net-heal)

(defalias 'eshell/ix 'eshell/il)
(defalias 'eshell/ixc 'eshell/ilc)

(defun eshell/mx (&rest args)
  "Dispatch macOS VM orchestrator with ARGS."
  (aweshell--run-shell-fn "mx" "mx" args (aweshell--hypervisor-visual-p args) nil nil))
(defalias 'eshell/macos-vm 'eshell/mx)

(defun eshell/wn (&rest args)
  "Dispatch Windows VM orchestrator with ARGS."
  (aweshell--run-shell-fn "wn" "wn" args (aweshell--hypervisor-visual-p args) nil nil))
(defalias 'eshell/windows-vm 'eshell/wn)

(defun eshell/vms (&rest args)
  "List VMs and containers overview with ARGS."
  (aweshell--run-shell-fn "vms" "vms" args nil nil nil))

(defun eshell/personal-server (&rest args)
  "Connect to personal server with ARGS."
  (aweshell--run-shell-fn "personal-server" "personal-server" args t nil nil))

(defun eshell/venture-server (&rest args)
  "Connect to venture server with ARGS."
  (aweshell--run-shell-fn "venture-server" "venture-server" args t nil nil))

(defun eshell/update-environment (&rest args)
  "Synchronize Environment repositories with ARGS."
  (aweshell--run-shell-fn "update-environment" "Update-Environment" args nil nil nil))

(provide 'aweshell)
