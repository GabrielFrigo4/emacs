;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Auto Scroll Bar
;; ----------------------------------------------------------------

(defvar scroll--auto-bar-timer nil
  "Idle timer used to debounce `auto-scroll-bar' updates.")

(defun auto-scroll-bar (&optional frame)
  "Toggle right scroll bar per window on FRAME based on buffer content height."
  (let ((target (if (framep frame) frame (selected-frame))))
    (when (and (frame-live-p target)
               (display-graphic-p target)
               (fboundp 'set-window-scroll-bars))
      (with-selected-frame target
        (dolist (win (window-list target 'no-minibuf))
          (when (window-live-p win)
            (with-current-buffer (window-buffer win)
              (unless (derived-mode-p 'pdf-view-mode 'doc-view-mode 'image-mode
                                      'nov-mode 'dashboard-mode)
                (let* ((large-or-remote (or (file-remote-p default-directory)
                                            (> (buffer-size) 204800)))
                       (wstart (ignore-errors (window-start win)))
                       (at-top (or (not (numberp wstart)) (= wstart (point-min))))
                       (content-fits
                        (and (not large-or-remote)
                             at-top
                             (if (fboundp 'window-text-pixel-size)
                                 (let* ((body-px (window-body-height win t))
                                        (char-h (max 16 (or (ignore-errors (frame-char-height target)) 16)))
                                        (y-limit (+ body-px (* 4 char-h)))
                                        (px (ignore-errors
                                              (cdr (window-text-pixel-size win (point-min) (point-max) nil y-limit nil)))))
                                   (if (numberp px)
                                       (<= px body-px)
                                     (<= (line-number-at-pos (point-max))
                                         (window-body-height win))))
                               (<= (line-number-at-pos (point-max))
                                   (window-body-height win)))))
                       (current-state (window-parameter win 'auto-scroll-bar-state)))
                  (if content-fits
                      (unless (eq current-state 'hidden)
                        (set-window-scroll-bars win 0 nil)
                        (set-window-parameter win 'auto-scroll-bar-state 'hidden))
                    (unless (eq current-state 'visible)
                      (set-window-scroll-bars win nil 'right)
                      (set-window-parameter win 'auto-scroll-bar-state 'visible))))))))))))

(defun auto-scroll-bar-schedule (&optional object &rest _)
  "Schedule debounced `auto-scroll-bar' update for OBJECT."
  (let ((target (cond
                 ((framep object) object)
                 ((windowp object) (window-frame object))
                 (t (selected-frame)))))
    (when (timerp scroll--auto-bar-timer)
      (cancel-timer scroll--auto-bar-timer))
    (setq scroll--auto-bar-timer
          (run-with-idle-timer 0.08 nil #'auto-scroll-bar target))))

(if scroll/enable
    (progn
      (add-hook 'after-make-frame-functions #'auto-scroll-bar-schedule t)
      (add-hook 'window-size-change-functions #'auto-scroll-bar-schedule)
      (add-hook 'window-configuration-change-hook #'auto-scroll-bar-schedule)
      (when (boundp 'window-buffer-change-functions)
        (add-hook 'window-buffer-change-functions #'auto-scroll-bar-schedule)))
  (use-package yascroll
    :ensure (:type git :host github :repo "emacsmirror/yascroll" :branch "master")
    :config
    (global-yascroll-bar-mode 1)))
