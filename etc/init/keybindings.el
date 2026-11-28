;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Keybindings & Aliases
;; ----------------------------------------------------------------

;;; ================================
;;; ALIASES
;;; ================================

(defalias 'toml-mode 'conf-toml-mode)
(defalias 'bash-mode 'sh-mode)
(defalias 'zsh-mode  'sh-mode)

;;; ================================
;;; TERMINAL KEY DECODING
;;; ================================

(defun emacs/setup-input-decode (&optional frame)
  "Configure terminal key decoding and backspace mapping on FRAME."
  (let ((target (or frame (selected-frame))))
    (when (frame-live-p target)
      (with-selected-frame target
        (let* ((term-obj (and (fboundp 'frame-terminal) (frame-terminal target)))
               (term-name (and term-obj (fboundp 'terminal-name) (terminal-name term-obj)))
               (graphic-p (display-graphic-p target)))
          (when (and term-obj (fboundp 'set-terminal-parameter))
            (set-terminal-parameter term-obj 'normal-erase-is-backspace (if graphic-p 1 0)))
          (when (and (fboundp 'normal-erase-is-backspace-mode)
                     (not (equal term-name "initial_terminal")))
            (normal-erase-is-backspace-mode (if graphic-p 1 0)))
          (define-key input-decode-map "\e[3~" [deletechar])
          (define-key input-decode-map "\e[3;2~" [S-delete])
          (define-key input-decode-map "\x7f" [backspace])
          (define-key input-decode-map "\e[1;5D" [C-left])
          (define-key input-decode-map "\e[1;5C" [C-right])
          (define-key input-decode-map "\e[5D"   [C-left])
          (define-key input-decode-map "\e[5C"   [C-right])
          (define-key input-decode-map "\eOd"    [C-left])
          (define-key input-decode-map "\eOc"    [C-right])
          (unless graphic-p
            (define-key input-decode-map "\C-h" [backspace])
            (dolist (pair '(("\e[A"  . [up])      ("\eOA"  . [up])
                            ("\e[B"  . [down])    ("\eOB"  . [down])
                            ("\e[C"  . [right])   ("\eOC"  . [right])
                            ("\e[D"  . [left])    ("\eOD"  . [left])
                            ("\e[H"  . [home])    ("\eOH"  . [home])
                            ("\e[F"  . [end])     ("\eOF"  . [end])
                            ("\e[1~" . [home])    ("\e[7~" . [home])
                            ("\e[4~" . [end])     ("\e[8~" . [end])
                            ("\e[2~" . [insert])
                            ("\e[5~" . [prior])   ("\e[6~" . [next])
                            ("\e[1;2A" . [S-up])    ("\e[1;2B" . [S-down])
                            ("\e[1;2C" . [S-right]) ("\e[1;2D" . [S-left])
                            ("\e[1;5A" . [C-up])    ("\e[1;5B" . [C-down])
                            ("\e[1;5C" . [C-right]) ("\e[1;5D" . [C-left])
                            ("\e[5A"   . [C-up])    ("\e[5B"   . [C-down])
                            ("\e[5C"   . [C-right]) ("\e[5D"   . [C-left])
                            ("\eOa"    . [C-up])    ("\eOb"    . [C-down])
                            ("\eOc"    . [C-right]) ("\eOd"    . [C-left])
                            ("\e[1;3A" . [M-up])    ("\e[1;3B" . [M-down])
                            ("\e[1;3C" . [M-right]) ("\e[1;3D" . [M-left])))
              (define-key input-decode-map (car pair) (cdr pair)))))))))

(emacs/setup-input-decode)
(add-hook 'tty-setup-hook #'emacs/setup-input-decode)
(add-hook 'after-make-frame-functions #'emacs/setup-input-decode)
(add-hook 'server-after-make-frame-hook #'emacs/setup-input-decode)
(add-hook 'elpaca-after-init-hook #'emacs/setup-input-decode)

;;; ================================
;;; GLOBAL KEYBINDINGS
;;; ================================

(global-set-key (kbd "M-]")          'other-window)
(global-set-key (kbd "C-;")          'other-window)
(global-set-key (kbd "C-<tab>")      'other-window)
(global-set-key (kbd "<backtab>")    'other-window)
(global-set-key (kbd "C-M-<up>")     'enlarge-window)
(global-set-key (kbd "C-M-<down>")   'shrink-window)
(global-set-key (kbd "C-M-<right>")  'enlarge-window-horizontally)
(global-set-key (kbd "C-M-<left>")   'shrink-window-horizontally)

(global-set-key (kbd "C-c b e")  'eval-buffer)
(global-set-key (kbd "C-c b k")  'kill-current-buffer)
(global-set-key (kbd "C-c w k")  'kill-buffer-and-window)
(global-set-key (kbd "C-c n")    'buffer/kill-nstd-other)

(global-set-key (kbd "<apps>")   'execute-extended-command)
(global-set-key (kbd "<menu>")   'execute-extended-command)
(global-set-key (kbd "C-c i")    'insert-char)
(global-set-key (kbd "M-s q")    'replace-regexp)
(global-set-key (kbd "M-s r")    'replace-string)

(defun emacs/escape-dwim ()
  "Exit Evil non-normal state if active, else run `keyboard-escape-quit'."
  (interactive)
  (cond
   ((and (bound-and-true-p evil-local-mode)
         (fboundp 'evil-visual-state-p)
         (evil-visual-state-p))
    (evil-exit-visual-state))
   ((and (bound-and-true-p evil-local-mode)
         (fboundp 'evil-emacs-state-p)
         (fboundp 'evil-normal-state-p)
         (not (evil-emacs-state-p))
         (not (evil-normal-state-p)))
    (evil-normal-state))
   (t
    (keyboard-escape-quit))))

(global-set-key
 (kbd "<escape>")
 `(menu-item "" emacs/escape-dwim
             :filter ,(lambda (cmd)
                        (when (display-graphic-p (selected-frame))
                          cmd))))

(global-set-key [backspace]           #'backward-delete-char-untabify)
(global-set-key (kbd "<backspace>")   #'backward-delete-char-untabify)
(global-set-key (kbd "S-<backspace>") #'backward-delete-char)
(global-set-key (kbd "DEL")           #'backward-delete-char-untabify)
(global-set-key [delete]              #'delete-forward-char)
(global-set-key [deletechar]          #'delete-forward-char)
(global-set-key (kbd "<delete>")      #'delete-forward-char)
(global-set-key (kbd "<deletechar>")  #'delete-forward-char)
(global-set-key (kbd "C-d")           #'delete-forward-char)
(global-set-key [C-left]              #'backward-word)
(global-set-key [C-right]             #'forward-word)
(global-set-key (kbd "<C-left>")      #'backward-word)
(global-set-key (kbd "<C-right>")     #'forward-word)

(with-eval-after-load 'evil
  (define-key evil-normal-state-map [C-left] #'backward-word)
  (define-key evil-normal-state-map [C-right] #'forward-word)
  (define-key evil-normal-state-map (kbd "<C-left>") #'backward-word)
  (define-key evil-normal-state-map (kbd "<C-right>") #'forward-word)
  (define-key evil-insert-state-map [C-left] #'backward-word)
  (define-key evil-insert-state-map [C-right] #'forward-word)
  (define-key evil-insert-state-map (kbd "<C-left>") #'backward-word)
  (define-key evil-insert-state-map (kbd "<C-right>") #'forward-word)
  (define-key evil-motion-state-map [C-left] #'backward-word)
  (define-key evil-motion-state-map [C-right] #'forward-word)
  (define-key evil-motion-state-map (kbd "<C-left>") #'backward-word)
  (define-key evil-motion-state-map (kbd "<C-right>") #'forward-word))

(global-set-key (kbd "C-c M-t")  'term)
(global-set-key (kbd "C-c M-v")  'vterm)
(global-set-key (kbd "C-c M-e")  'eat)
(global-set-key (kbd "C-c C-e")  'eat)
(global-set-key (kbd "C-c e")    'eshell)
(global-set-key (kbd "C-c E")    'shell/open-terminal)
(global-set-key (kbd "C-c C-s")  'shell-command)
(global-set-key (kbd "C-c C-a")  'aweshell/toggle)

;;; ================================
;;; APPLICATION & OPEN LAUNCHERS
;;; ================================
(global-set-key (kbd "C-c o o") 'emacs/universal-open)
(global-set-key (kbd "C-c o f") 'emacs/universal-open)
(global-set-key (kbd "C-c o b") 'emacs/open-browser)
(global-set-key (kbd "C-c o w") 'emacs/open-office)
(global-set-key (kbd "C-c o d") 'emacs/open-file-manager)
(global-set-key (kbd "C-c o t") 'emacs/open-terminal)
(global-set-key (kbd "C-c o a") 'aweshell/new)
(global-set-key (kbd "C-c o e") 'shell/open-terminal)
(global-set-key (kbd "C-c o z") 'olivetti-mode)
(global-set-key (kbd "C-c o T") 'org/open-todo)
(global-set-key (kbd "C-c o c") 'remote/connect)
(global-set-key (kbd "C-c o M") 'mandoc/open-manual)
(global-set-key (kbd "C-c o I") 'agy-inline)
(global-set-key (kbd "C-c I i") 'agy-inline)
(global-set-key (kbd "C-c I r") 'ai/cli-rewrite)
(global-set-key (kbd "C-c I b") 'ai/cli-select-backend)
(global-set-key (kbd "C-c I g") 'ai/select-gptel-backend)
(global-set-key (kbd "C-c I a") 'ai/acp-start)
(global-set-key (kbd "C-c I s") 'agy-side)
(global-set-key (kbd "<f5>")    'recompile)
(global-set-key (kbd "C-c k")   'compile)

(global-unset-key (kbd "M-<down-mouse-1>"))
(global-set-key (kbd "M-<mouse-1>")    'mc/add-cursor-on-click)
(global-set-key (kbd "C-S-<mouse-1>")  'mc/add-cursor-on-click)
(global-set-key (kbd "C-S-c")          'mc/edit-lines)
(global-set-key (kbd "C-S-a")          'mc/mark-all-like-this)
(global-set-key (kbd "C->")            'mc/mark-next-like-this)

(global-set-key (kbd "C-c C-v") #'latex/view)
(global-set-key (kbd "C-c p")   #'latex/preview)

(provide 'init-keybindings)
