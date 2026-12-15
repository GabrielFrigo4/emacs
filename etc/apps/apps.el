;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Applications Feature
;; ----------------------------------------------------------------

;;; ================================
;;; DOCUMENT READERS
;;; ================================

(setq-default doc-view-continuous t
              doc-view-resolution 192
              doc-view-scale-internally t)

(when (and (executable-find "pdftoppm")
           (fboundp 'doc-view-pdf->png-converter-poppler))
  (setq-default doc-view-pdf->png-converter-function #'doc-view-pdf->png-converter-poppler))

(add-to-list 'auto-mode-alist '("\\.\\(pdf\\|djvu\\|ps\\|eps\\|dvi\\|fb2\\|cbz\\)\\'" . doc-view-mode))

(defun apps/doc-view-initiate-display-advice (orig-fun &rest args)
  "Fallback to `doc-view-buffer-message' in batch mode.
Otherwise apply ORIG-FUN to ARGS."
  (if (and noninteractive (not (display-graphic-p)))
      (doc-view-buffer-message)
    (apply orig-fun args)))

(advice-add 'doc-view-initiate-display :around #'apps/doc-view-initiate-display-advice)

(defvar-local doc-view-inverted-p nil
  "Non-nil when dark mode color inversion is active in `doc-view-mode'.
Tracks inversion state for the current `doc-view-mode' buffer.")

(defun doc-view-invert-colors ()
  "Toggle inverted colors (dark mode) in `doc-view-mode'."
  (interactive)
  (setq doc-view-inverted-p (not doc-view-inverted-p))
  (let ((ol (ignore-errors (doc-view-current-overlay))))
    (when (overlayp ol)
      (overlay-put ol 'face (if doc-view-inverted-p '(:inverse-video t) nil))))
  (message "DocView Invert Colors: %s" (if doc-view-inverted-p "ON" "OFF")))

(defalias 'doc-view-rotate-current-page #'image-rotate)

(defun apps/reader-view-hook ()
  "Configure clean distraction-free reading state in document viewers.
Hide cursor, line numbers, and `hl-line-mode' in reader buffers."
  (setq-local large-file-warning-threshold nil
              cursor-type nil)
  (when (fboundp 'display-line-numbers-mode)
    (display-line-numbers-mode -1))
  (when (fboundp 'hl-line-mode)
    (hl-line-mode -1))
  (when (bound-and-true-p evil-local-mode)
    (setq-local evil-normal-state-cursor '(nil)
                evil-motion-state-cursor '(nil))))

(add-hook 'doc-view-mode-hook #'apps/reader-view-hook)
(add-hook 'doc-view-mode-hook
          (lambda ()
            (run-with-idle-timer 0.1 nil
                                 (lambda ()
                                   (when (derived-mode-p 'doc-view-mode)
                                     (ignore-errors (doc-view-fit-page-to-window)))))))

(with-eval-after-load 'doc-view
  (define-key doc-view-mode-map (kbd "j") #'doc-view-next-line-or-next-page)
  (define-key doc-view-mode-map (kbd "k") #'doc-view-previous-line-or-previous-page)
  (define-key doc-view-mode-map (kbd "<down>") #'doc-view-next-line-or-next-page)
  (define-key doc-view-mode-map (kbd "<up>") #'doc-view-previous-line-or-previous-page)
  (define-key doc-view-mode-map (kbd "n") #'doc-view-next-page)
  (define-key doc-view-mode-map (kbd "J") #'doc-view-next-page)
  (define-key doc-view-mode-map (kbd "<next>") #'doc-view-next-page)
  (define-key doc-view-mode-map (kbd "SPC") #'doc-view-next-page)
  (define-key doc-view-mode-map (kbd "p") #'doc-view-previous-page)
  (define-key doc-view-mode-map (kbd "K") #'doc-view-previous-page)
  (define-key doc-view-mode-map (kbd "<prior>") #'doc-view-previous-page)
  (define-key doc-view-mode-map (kbd "S-SPC") #'doc-view-previous-page)
  (define-key doc-view-mode-map (kbd "DEL") #'doc-view-previous-page)
  (define-key doc-view-mode-map (kbd "+") #'doc-view-enlarge)
  (define-key doc-view-mode-map (kbd "=") #'doc-view-enlarge)
  (define-key doc-view-mode-map (kbd "-") #'doc-view-shrink)
  (define-key doc-view-mode-map (kbd "0") #'doc-view-scale-reset)
  (define-key doc-view-mode-map (kbd "w") #'doc-view-fit-width-to-window)
  (define-key doc-view-mode-map (kbd "W") #'doc-view-fit-width-to-window)
  (define-key doc-view-mode-map (kbd "h") #'doc-view-fit-height-to-window)
  (define-key doc-view-mode-map (kbd "H") #'doc-view-fit-height-to-window)
  (define-key doc-view-mode-map (kbd "f") #'doc-view-fit-page-to-window)
  (define-key doc-view-mode-map (kbd "P") #'doc-view-fit-page-to-window)
  (define-key doc-view-mode-map (kbd "r") #'doc-view-rotate-current-page)
  (define-key doc-view-mode-map (kbd "R") #'doc-view-rotate-current-page)
  (define-key doc-view-mode-map (kbd "i") #'doc-view-invert-colors)
  (define-key doc-view-mode-map (kbd "m") #'doc-view-invert-colors)
  (define-key doc-view-mode-map (kbd "o") #'imenu)
  (define-key doc-view-mode-map (kbd "t") #'imenu)
  (define-key doc-view-mode-map (kbd "g") #'doc-view-goto-page)
  (define-key doc-view-mode-map (kbd "G") #'doc-view-last-page)
  (define-key doc-view-mode-map (kbd "q") #'quit-window))

(with-eval-after-load 'doc-view
  (with-eval-after-load 'evil
    (when (fboundp 'evil-define-key*)
      (evil-define-key* '(normal motion) doc-view-mode-map
                        (kbd "j") #'doc-view-next-line-or-next-page
                        (kbd "k") #'doc-view-previous-line-or-previous-page
                        (kbd "<down>") #'doc-view-next-line-or-next-page
                        (kbd "<up>") #'doc-view-previous-line-or-previous-page
                        (kbd "n") #'doc-view-next-page
                        (kbd "J") #'doc-view-next-page
                        (kbd "<next>") #'doc-view-next-page
                        (kbd "SPC") #'doc-view-next-page
                        (kbd "p") #'doc-view-previous-page
                        (kbd "K") #'doc-view-previous-page
                        (kbd "<prior>") #'doc-view-previous-page
                        (kbd "S-SPC") #'doc-view-previous-page
                        (kbd "DEL") #'doc-view-previous-page
                        (kbd "+") #'doc-view-enlarge
                        (kbd "=") #'doc-view-enlarge
                        (kbd "-") #'doc-view-shrink
                        (kbd "0") #'doc-view-scale-reset
                        (kbd "w") #'doc-view-fit-width-to-window
                        (kbd "W") #'doc-view-fit-width-to-window
                        (kbd "h") #'doc-view-fit-height-to-window
                        (kbd "H") #'doc-view-fit-height-to-window
                        (kbd "f") #'doc-view-fit-page-to-window
                        (kbd "P") #'doc-view-fit-page-to-window
                        (kbd "r") #'doc-view-rotate-current-page
                        (kbd "R") #'doc-view-rotate-current-page
                        (kbd "i") #'doc-view-invert-colors
                        (kbd "m") #'doc-view-invert-colors
                        (kbd "o") #'imenu
                        (kbd "t") #'imenu
                        (kbd "g") #'doc-view-goto-page
                        (kbd "G") #'doc-view-last-page
                        (kbd "q") #'quit-window))))

(defvar pdf-info-epdfinfo-program)
(declare-function pdf-info-running-p "pdf-info")
(declare-function pdf-info-check-epdfinfo "pdf-info")
(declare-function pdf-tools-install-noverify "pdf-tools")

(defun apps/resolve-epdfinfo ()
  "Return executable path to `epdfinfo' if installed, or nil."
  (or (and (boundp 'pdf-info-epdfinfo-program)
           (stringp pdf-info-epdfinfo-program)
           (file-executable-p pdf-info-epdfinfo-program)
           pdf-info-epdfinfo-program)
      (executable-find "epdfinfo")))

(defun apps/pdf-view-mode-guard-a (orig-fn &rest args)
  "Run `pdf-view-mode' ORIG-FN with ARGS only when `epdfinfo' is available.
Falls back cleanly to `doc-view-mode' without hijacking buffers when absent."
  (if (and buffer-file-name
           (or (and (fboundp 'pdf-info-running-p) (pdf-info-running-p))
               (when-let* ((epdf (apps/resolve-epdfinfo)))
                 (setq pdf-info-epdfinfo-program epdf)
                 (and (fboundp 'pdf-info-check-epdfinfo)
                      (ignore-errors (pdf-info-check-epdfinfo) t)))))
      (apply orig-fn args)
    (if (and buffer-file-name (fboundp 'doc-view-mode))
        (progn
          (message "[PDF] epdfinfo ausente; usando doc-view-mode (execute M-x pdf-tools-install para compilar).")
          (doc-view-mode))
      (message "[PDF] Buffer %s sem arquivo associado; ignorando pdf-view-mode." (buffer-name)))))

(use-package pdf-tools
  :ensure (:type git :host github :repo "emacsmirror/pdf-tools" :branch "master")
  :mode ("\\.pdf\\'" . pdf-view-mode)
  :magic ("%PDF" . pdf-view-mode)
  :config
  (when-let* ((epdf (apps/resolve-epdfinfo)))
    (setq pdf-info-epdfinfo-program epdf))
  (unless (advice-member-p #'apps/pdf-view-mode-guard-a 'pdf-view-mode)
    (advice-add 'pdf-view-mode :around #'apps/pdf-view-mode-guard-a))
  (when (and (apps/resolve-epdfinfo)
             (fboundp 'pdf-info-check-epdfinfo)
             (ignore-errors (pdf-info-check-epdfinfo) t))
    (save-current-buffer
      (when (fboundp 'pdf-tools-install-noverify)
        (pdf-tools-install-noverify))))
  (setq-default pdf-view-display-size 'fit-width
                pdf-view-use-scaling t
                pdf-view-use-imagemagick nil
                pdf-view-resize-factor 1.15
                pdf-cache-image-limit 64
                pdf-cache-prefetch-delay 0.5
                pdf-roll-vertical-margin 6
                pdf-roll-margin-color "#2d2d30"
                pdf-view-midnight-colors '("#e5e9f0" . "#1e1e22"))

  (add-hook 'pdf-view-mode-hook #'apps/reader-view-hook)
  (add-hook 'pdf-view-mode-hook
            (lambda ()
              (when (fboundp 'pdf-view-roll-minor-mode)
                (pdf-view-roll-minor-mode 1))))

  (with-eval-after-load 'pdf-view
    (define-key pdf-view-mode-map (kbd "j") #'pdf-view-next-line-or-next-page)
    (define-key pdf-view-mode-map (kbd "k") #'pdf-view-previous-line-or-previous-page)
    (define-key pdf-view-mode-map (kbd "<down>") #'pdf-view-next-line-or-next-page)
    (define-key pdf-view-mode-map (kbd "<up>") #'pdf-view-previous-line-or-previous-page)
    (define-key pdf-view-mode-map (kbd "n") #'pdf-view-next-page-command)
    (define-key pdf-view-mode-map (kbd "J") #'pdf-view-next-page-command)
    (define-key pdf-view-mode-map (kbd "<next>") #'pdf-view-next-page-command)
    (define-key pdf-view-mode-map (kbd "SPC") #'pdf-view-next-page-command)
    (define-key pdf-view-mode-map (kbd "p") #'pdf-view-previous-page-command)
    (define-key pdf-view-mode-map (kbd "K") #'pdf-view-previous-page-command)
    (define-key pdf-view-mode-map (kbd "<prior>") #'pdf-view-previous-page-command)
    (define-key pdf-view-mode-map (kbd "S-SPC") #'pdf-view-previous-page-command)
    (define-key pdf-view-mode-map (kbd "DEL") #'pdf-view-previous-page-command)
    (define-key pdf-view-mode-map (kbd "+") #'pdf-view-enlarge)
    (define-key pdf-view-mode-map (kbd "=") #'pdf-view-enlarge)
    (define-key pdf-view-mode-map (kbd "-") #'pdf-view-shrink)
    (define-key pdf-view-mode-map (kbd "0") #'pdf-view-scale-reset)
    (define-key pdf-view-mode-map (kbd "w") #'pdf-view-fit-width-to-window)
    (define-key pdf-view-mode-map (kbd "W") #'pdf-view-fit-width-to-window)
    (define-key pdf-view-mode-map (kbd "h") #'pdf-view-fit-height-to-window)
    (define-key pdf-view-mode-map (kbd "H") #'pdf-view-fit-height-to-window)
    (define-key pdf-view-mode-map (kbd "f") #'pdf-view-fit-page-to-window)
    (define-key pdf-view-mode-map (kbd "P") #'pdf-view-fit-page-to-window)
    (define-key pdf-view-mode-map (kbd "r") #'pdf-view-rotate)
    (define-key pdf-view-mode-map (kbd "R") #'pdf-view-rotate)
    (define-key pdf-view-mode-map (kbd "i") #'pdf-view-midnight-minor-mode)
    (define-key pdf-view-mode-map (kbd "m") #'pdf-view-midnight-minor-mode)
    (define-key pdf-view-mode-map (kbd "o") #'pdf-outline)
    (define-key pdf-view-mode-map (kbd "t") #'pdf-outline)
    (define-key pdf-view-mode-map (kbd "/") #'isearch-forward)
    (define-key pdf-view-mode-map (kbd "s") #'pdf-occur)
    (define-key pdf-view-mode-map (kbd "a") #'pdf-annot-add-highlight-markup-annotation)
    (define-key pdf-view-mode-map (kbd "g") #'pdf-view-goto-page)
    (define-key pdf-view-mode-map (kbd "G") #'pdf-view-last-page)
    (define-key pdf-view-mode-map (kbd "q") #'quit-window))

  (with-eval-after-load 'evil
    (when (fboundp 'evil-define-key*)
      (evil-define-key* '(normal motion) pdf-view-mode-map
                        (kbd "j") #'pdf-view-next-line-or-next-page
                        (kbd "k") #'pdf-view-previous-line-or-previous-page
                        (kbd "<down>") #'pdf-view-next-line-or-next-page
                        (kbd "<up>") #'pdf-view-previous-line-or-previous-page
                        (kbd "n") #'pdf-view-next-page-command
                        (kbd "J") #'pdf-view-next-page-command
                        (kbd "<next>") #'pdf-view-next-page-command
                        (kbd "SPC") #'pdf-view-next-page-command
                        (kbd "p") #'pdf-view-previous-page-command
                        (kbd "K") #'pdf-view-previous-page-command
                        (kbd "<prior>") #'pdf-view-previous-page-command
                        (kbd "S-SPC") #'pdf-view-previous-page-command
                        (kbd "DEL") #'pdf-view-previous-page-command
                        (kbd "+") #'pdf-view-enlarge
                        (kbd "=") #'pdf-view-enlarge
                        (kbd "-") #'pdf-view-shrink
                        (kbd "0") #'pdf-view-scale-reset
                        (kbd "w") #'pdf-view-fit-width-to-window
                        (kbd "W") #'pdf-view-fit-width-to-window
                        (kbd "h") #'pdf-view-fit-height-to-window
                        (kbd "H") #'pdf-view-fit-height-to-window
                        (kbd "f") #'pdf-view-fit-page-to-window
                        (kbd "P") #'pdf-view-fit-page-to-window
                        (kbd "r") #'pdf-view-rotate
                        (kbd "R") #'pdf-view-rotate
                        (kbd "i") #'pdf-view-midnight-minor-mode
                        (kbd "m") #'pdf-view-midnight-minor-mode
                        (kbd "o") #'pdf-outline
                        (kbd "t") #'pdf-outline
                        (kbd "/") #'isearch-forward
                        (kbd "s") #'pdf-occur
                        (kbd "a") #'pdf-annot-add-highlight-markup-annotation
                        (kbd "g") #'pdf-view-goto-page
                        (kbd "G") #'pdf-view-last-page
                        (kbd "q") #'quit-window))))

(use-package saveplace-pdf-view
  :ensure (:type git :host github :repo "emacsmirror/saveplace-pdf-view" :branch "master")
  :after pdf-tools
  :config
  (unless noninteractive
    (save-place-mode 1)))

(use-package djvu
  :defer t
  :ensure (:type git :host github :repo "emacsmirror/djvu" :branch "master"))

(use-package nov
  :defer t
  :ensure (:type git :host github :repo "emacsmirror/nov" :branch "master")
  :mode ("\\.epub\\'" . nov-mode)
  :config
  (setq-default nov-text-width 80
                nov-variable-pitch t)

  (defvar-local apps/nov--reflow-timer nil
    "Debounce timer for reflowing `nov-mode' documents on window width change.")

  (defun apps/nov-scroll-down ()
    "Scroll forward smoothly in `nov-mode' buffers."
    (interactive)
    (if (and (display-graphic-p) (fboundp 'pixel-scroll-precision-scroll-down))
        (pixel-scroll-precision-scroll-down 60)
      (scroll-up-line 3)))

  (defun apps/nov-scroll-up ()
    "Scroll backward smoothly in `nov-mode' buffers."
    (interactive)
    (if (and (display-graphic-p) (fboundp 'pixel-scroll-precision-scroll-up))
        (pixel-scroll-precision-scroll-up 60)
      (scroll-down-line 3)))

  (defun apps/nov-mode-hook ()
    "Configure distraction-free reading ergonomics for `nov-mode'."
    (visual-line-mode 1)
    (when (fboundp 'variable-pitch-mode)
      (variable-pitch-mode 1))
    (setq-local line-spacing 0.25)
    (when (fboundp 'display-line-numbers-mode)
      (display-line-numbers-mode -1))
    (when (fboundp 'hl-line-mode)
      (hl-line-mode -1))
    (setq-local header-line-format nil)
    (when (and (display-graphic-p (selected-frame))
               (fboundp 'olivetti-mode))
      (olivetti-mode 1))
    (when-let* ((win (get-buffer-window (current-buffer) t)))
      (set-window-parameter win 'nov--last-width (window-body-width win))))

  (defun apps/nov-window-size-change (frame)
    "Reflow open `nov-mode' documents on FRAME only when window width changes."
    (dolist (win (window-list frame 'no-minibuf))
      (when (window-live-p win)
        (let ((buf (window-buffer win)))
          (with-current-buffer buf
            (when (derived-mode-p 'nov-mode)
              (let ((cur-w (window-body-width win))
                    (prev-w (window-parameter win 'nov--last-width)))
                (unless (eql cur-w prev-w)
                  (set-window-parameter win 'nov--last-width cur-w)
                  (when (timerp apps/nov--reflow-timer)
                    (cancel-timer apps/nov--reflow-timer))
                  (setq apps/nov--reflow-timer
                        (run-with-idle-timer
                         0.25 nil
                         (lambda (target-buf)
                           (when (buffer-live-p target-buf)
                             (with-current-buffer target-buf
                               (let ((ratio (if (> (point-max) 1)
                                                (/ (float (point)) (point-max))
                                              0.0)))
                                 (ignore-errors (nov-render-document))
                                 (goto-char (max (point-min)
                                                 (min (point-max)
                                                      (round (* ratio (point-max))))))))))
                         buf))))))))))

  (add-hook 'nov-mode-hook #'apps/nov-mode-hook)
  (add-hook 'window-size-change-functions #'apps/nov-window-size-change)

  (with-eval-after-load 'nov
    (define-key nov-mode-map (kbd "j") #'apps/nov-scroll-down)
    (define-key nov-mode-map (kbd "k") #'apps/nov-scroll-up)
    (define-key nov-mode-map (kbd "<down>") #'apps/nov-scroll-down)
    (define-key nov-mode-map (kbd "<up>") #'apps/nov-scroll-up)
    (define-key nov-mode-map (kbd "n") #'nov-next-document)
    (define-key nov-mode-map (kbd "J") #'nov-next-document)
    (define-key nov-mode-map (kbd "<next>") #'nov-next-document)
    (define-key nov-mode-map (kbd "SPC") #'nov-next-document)
    (define-key nov-mode-map (kbd "p") #'nov-previous-document)
    (define-key nov-mode-map (kbd "K") #'nov-previous-document)
    (define-key nov-mode-map (kbd "<prior>") #'nov-previous-document)
    (define-key nov-mode-map (kbd "S-SPC") #'nov-previous-document)
    (define-key nov-mode-map (kbd "DEL") #'nov-previous-document)
    (define-key nov-mode-map (kbd "+") #'text-scale-increase)
    (define-key nov-mode-map (kbd "=") #'text-scale-increase)
    (define-key nov-mode-map (kbd "-") #'text-scale-decrease)
    (define-key nov-mode-map (kbd "0") #'text-scale-adjust)
    (define-key nov-mode-map (kbd "o") #'nov-goto-toc)
    (define-key nov-mode-map (kbd "t") #'nov-goto-toc)
    (define-key nov-mode-map (kbd "/") #'isearch-forward)
    (define-key nov-mode-map (kbd "g") #'beginning-of-buffer)
    (define-key nov-mode-map (kbd "G") #'end-of-buffer)
    (define-key nov-mode-map (kbd "q") #'quit-window))

  (with-eval-after-load 'evil
    (when (fboundp 'evil-define-key*)
      (evil-define-key* '(normal motion) nov-mode-map
                        (kbd "j") #'apps/nov-scroll-down
                        (kbd "k") #'apps/nov-scroll-up
                        (kbd "<down>") #'apps/nov-scroll-down
                        (kbd "<up>") #'apps/nov-scroll-up
                        (kbd "n") #'nov-next-document
                        (kbd "J") #'nov-next-document
                        (kbd "<next>") #'nov-next-document
                        (kbd "SPC") #'nov-next-document
                        (kbd "p") #'nov-previous-document
                        (kbd "K") #'nov-previous-document
                        (kbd "<prior>") #'nov-previous-document
                        (kbd "S-SPC") #'nov-previous-document
                        (kbd "DEL") #'nov-previous-document
                        (kbd "+") #'text-scale-increase
                        (kbd "=") #'text-scale-increase
                        (kbd "-") #'text-scale-decrease
                        (kbd "0") #'text-scale-adjust
                        (kbd "o") #'nov-goto-toc
                        (kbd "t") #'nov-goto-toc
                        (kbd "/") #'isearch-forward
                        (kbd "g") #'beginning-of-buffer
                        (kbd "G") #'end-of-buffer
                        (kbd "q") #'quit-window))))

;;; ================================
;;; NATIVE APPLICATIONS
;;; ================================

(setq-default image-auto-resize 'fit-window
              image-use-external-converter t)

(add-to-list 'auto-mode-alist
             '("\\.\\(zip\\|7z\\|jar\\|whl\\|apk\\|deb\\|ar\\|a\\|vsix\\|xpi\\|nupkg\\|war\\|ear\\|cbz\\)\\'" . archive-mode))
(add-to-list 'auto-mode-alist
             '("\\.\\(tar\\|tgz\\|tar\\.gz\\|tar\\.bz2\\|tbz2\\|tar\\.xz\\|txz\\|tar\\.zst\\|tzst\\|tar\\.lz4\\|tlz4\\|tar\\.br\\|tbr\\|tar\\.lz\\|tlz\\|tar\\.lzma\\|tlzma\\|tar\\.lzo\\|tlzo\\|tar\\.Z\\|tZ\\|pkg\\)\\'" . tar-mode))

(with-eval-after-load 'jka-compr
  (dolist (entry
           '(["\\.lz4\\'" "lz4 compressing" "lz4" ("-q" "-c") "lz4 uncompressing" "lz4" ("-d" "-q" "-c") nil t "\x04\x22\x4d\x18"]
             ["\\.br\\'" "brotli compressing" "brotli" ("-c") "brotli uncompressing" "brotli" ("-d" "-c") nil t nil]
             ["\\.lz\\'" "lzip compressing" "lzip" ("-c") "lzip uncompressing" "lzip" ("-d" "-c") nil t "LZIP"]
             ["\\.lzo\\'" "lzop compressing" "lzop" ("-c") "lzop uncompressing" "lzop" ("-d" "-c") nil t "\x89LZO"]))
    (unless (catch 'found
              (dolist (item jka-compr-compression-info-list)
                (when (and (vectorp item) (equal (aref item 0) (aref entry 0)))
                  (throw 'found t))))
      (add-to-list 'jka-compr-compression-info-list entry)))
  (when (fboundp 'jka-compr-update)
    (jka-compr-update)))
(auto-compression-mode 1)

(with-eval-after-load 'dired-aux
  (dolist (rule '(("\\.zip\\'" . "zip -r %o %i")
                  ("\\.tar\\.gz\\'" . "tar -czf %o %i")
                  ("\\.tar\\.xz\\'" . "tar -cJf %o %i")
                  ("\\.tar\\.zst\\'" . "tar --zstd -cf %o %i")
                  ("\\.7z\\'" . "7z a %o %i")))
    (add-to-list 'dired-compress-files-alist rule)))

(setq-default proced-auto-update-flag t
              proced-auto-update-interval 2
              proced-enable-color-flag t
              proced-format 'medium)
(defalias 'procs #'proced)
(defalias 'htop #'proced)

(setq-default ediff-window-setup-function 'ediff-setup-windows-plain
              ediff-split-window-function 'split-window-horizontally)

(setq-default dired-dwim-target t
              wdired-allow-to-change-permissions t)

(defun apps/resolve-reader-dirs ()
  "Resolve readable book/document root directories without creating missing dirs."
  (let* ((home (expand-file-name "~/"))
         (candidates
          (delq nil
                (list (getenv "EMACS_BOOKS_DIR")
                      (expand-file-name "Books" home)
                      (expand-file-name "Livros" home)
                      (expand-file-name "OneDrive/Documentos" home)
                      (expand-file-name "OneDrive/Documents" home)
                      (expand-file-name "Documentos" home)
                      (expand-file-name "Documents" home)
                      (expand-file-name "Downloads" home)))))
    (delete-dups (seq-filter #'file-directory-p candidates))))

(defun apps--collect-reader-files (dir &optional depth state)
  "Collect PDF, EPUB, DJVU, and CBZ files under DIR up to recursion DEPTH.
STATE is an optional cons cell (VISITED . MAX-DIRS) bounding traversal."
  (let ((level (or depth 0))
        (max-depth 3)
        (budget (or state (cons 0 300)))
        (skip-dirs '(".git" "node_modules" "var" "tmp" ".cache" "build" "target"
                     ".venv" "venv" "__pycache__" ".local" ".cargo" ".rustup"
                     "dist" "elpaca" "vendor"))
        (case-fold-search t)
        (acc nil))
    (when (and (<= level max-depth)
               (< (car budget) (cdr budget))
               (file-directory-p dir))
      (setcar budget (1+ (car budget)))
      (dolist (entry (ignore-errors (directory-files dir t "\\`[^.]")))
        (let ((name (file-name-nondirectory entry)))
          (cond
           ((file-directory-p entry)
            (unless (or (file-symlink-p entry)
                        (member name skip-dirs)
                        (>= (car budget) (cdr budget)))
              (dolist (sub (apps--collect-reader-files entry (1+ level) budget))
                (push sub acc))))
           ((and (file-regular-p entry)
                 (string-match-p "\\.\\(pdf\\|epub\\|djvu\\|cbz\\)\\'" name))
            (push entry acc))))))
    (nreverse acc)))

(defun apps/open-reader ()
  "Select and open a PDF, EPUB, DJVU, or CBZ file from reader directories."
  (interactive)
  (let* ((dirs (apps/resolve-reader-dirs))
         (files (delete-dups (apply #'append (mapcar #'apps--collect-reader-files dirs)))))
    (if (null files)
        (let ((default-directory (file-name-as-directory (or (car dirs) "~/"))))
          (call-interactively #'find-file))
      (let* ((pairs (mapcar (lambda (f) (cons (abbreviate-file-name f) f)) files))
             (choice (completing-read
                      (if (fboundp 'emacs/format-prompt)
                          (emacs/format-prompt "Abrir livro/documento" "PDF/EPUB/DJVU")
                        "Abrir livro/documento [PDF/EPUB/DJVU]: ")
                                      (mapcar #'car pairs) nil t))
             (path (cdr (assoc choice pairs))))
        (when (and path (file-readable-p path))
          (find-file path))))))

(global-set-key (kbd "C-c o R") #'apps/open-reader)

;;; ================================
;;; WEB BROWSING
;;; ================================

(use-package shr-tag-pre-highlight
  :ensure (:type git :host github :repo "emacsmirror/shr-tag-pre-highlight" :branch "master")
  :commands (shr-tag-pre-highlight))

(use-package shrface
  :ensure (:type git :host github :repo "emacsmirror/shrface" :branch "master")
  :commands (shrface-basic shrface-regexp shrface-tag-code)
  :config
  (setq-default shrface-toggle-bullets nil)
  (setq-default shrface-href-versatile t)
  (shrface-basic))

(use-package w3m
  :defer t
  :ensure (:type git :host github :repo "emacsmirror/w3m" :branch "master")
  :config (w3m-display-mode 'plain))

(use-package eww
  :ensure nil
  :config
  (when (locate-library "aweww")
    (require 'aweww)))

(use-package aweww
  :ensure nil
  :commands (aweww aweww-search aweww-doctor aweww/open-url)
  :init
  (when (locate-library "aweww")
    (autoload 'aweww "aweww" "Navegador Web Aweww com hidratação headless e polimento visual." t)
    (autoload 'aweww-search "aweww" "Pesquisa na web via Aweww." t)
    (autoload 'aweww-doctor "aweww" "Diagnóstico do componente Aweww." t)))

;;; ================================
;;; UNIVERSAL OPEN & APP LAUNCHERS
;;; ================================

(defun emacs/file-mime-type (file)
  "Return MIME type string for FILE via extension fast-path or OS `file' utility.
Compatible with Linux, FreeBSD, macOS, and MSYS2."
  (when (and (file-exists-p file)
             (not (file-directory-p file)))
    (let ((ext (downcase (or (file-name-extension file) ""))))
      (or (cdr (assoc ext '(("pdf"  . "application/pdf")
                            ("epub" . "application/epub+zip")
                            ("djvu" . "image/vnd.djvu")
                            ("png"  . "image/png")
                            ("jpg"  . "image/jpeg")
                            ("jpeg" . "image/jpeg")
                            ("svg"  . "image/svg+xml")
                            ("mp4"  . "video/mp4")
                            ("mp3"  . "audio/mpeg")
                            ("txt"  . "text/plain")
                            ("org"  . "text/plain")
                            ("md"   . "text/markdown"))))
          (when (executable-find "file")
            (with-temp-buffer
              (when (zerop (call-process "file" nil t nil "-b" "--mime-type" (expand-file-name file)))
                (let ((mime (string-trim (buffer-string))))
                  (unless (string-empty-p mime) mime)))))))))

(defun emacs/file-binary-p (file)
  "Return non-nil if FILE exists on disk and appears to be binary.
Uses the OS `file' utility (libmagic) as primary authority to detect MIME
type.  Files matching text/* or textual code/data types are treated as text.
Falls back to inspecting the first 1024 bytes for null bytes (\\0)."
  (and (file-exists-p file)
       (not (file-directory-p file))
       (let ((mime (emacs/file-mime-type file)))
         (if mime
             (cond
              ((string-prefix-p "text/" mime) nil)
              ((member mime '("application/json"
                              "application/xml"
                              "application/javascript"
                              "application/x-yaml"
                              "application/x-shellscript"
                              "application/toml"
                              "application/sql"
                              "application/graphql"
                              "application/x-perl"
                              "application/x-python"
                              "application/x-ruby"
                              "application/x-subrip"
                              "inode/x-empty"))
               nil)
              (t t))
           (with-temp-buffer
             (set-buffer-multibyte nil)
             (condition-case nil
                 (progn
                   (insert-file-contents-literally file nil 0 1024)
                   (goto-char (point-min))
                   (search-forward "\0" nil t))
               (error nil)))))))

(defconst emacs/viewable-extensions
  '("pdf" "epub" "djvu" "ps" "eps" "dvi" "cbz" "fb2"
    "sqlite" "sqlite3" "db" "db3"
    "zip" "tar" "gz" "tgz" "bz2" "tbz2" "xz" "txz" "zst" "tzst" "7z" "jar" "whl" "deb" "rpm"
    "png" "jpg" "jpeg" "gif" "webp" "svg" "bmp" "ico" "tiff" "tif" "pbm" "pgm" "ppm" "xpm")
  "File extensions viewable or inspectable natively inside Emacs.")

(defconst emacs/viewable-mime-types
  '("application/pdf"
    "application/epub+zip"
    "image/vnd.djvu"
    "application/postscript"
    "application/x-dvi"
    "application/vnd.sqlite3"
    "application/x-sqlite3"
    "application/zip"
    "application/x-tar"
    "application/gzip"
    "application/x-bzip2"
    "application/x-xz"
    "application/zstd"
    "application/x-7z-compressed")
  "MIME types viewable or inspectable natively inside Emacs.")

(defun emacs/emacs-viewable-p (file)
  "Return non-nil if FILE can be viewed or handled natively in Emacs."
  (let ((mime (emacs/file-mime-type file))
        (ext (downcase (or (file-name-extension file) ""))))
    (cond
     ((member ext emacs/viewable-extensions) t)
     ((and mime (or (member mime emacs/viewable-mime-types)
                    (string-prefix-p "image/" mime)))
      t)
     ((and (fboundp 'image-type-from-file-name)
           (image-type-from-file-name file))
      t)
     (t nil))))

(defun emacs/open-external (path)
  "Open PATH in the default or specialized external OS application."
  (interactive "fAbrir externamente: ")
  (let* ((expanded (expand-file-name path))
         (cmd (cond
               ((eq system-type 'gnu/linux) "xdg-open")
               ((eq system-type 'berkeley-unix) "xdg-open")
               ((eq system-type 'darwin) "open")
               ((eq system-type 'windows-nt) "cmd.exe")
               (t "xdg-open"))))
    (if (eq system-type 'windows-nt)
        (let ((win-path (if (fboundp 'convert-standard-filename)
                            (convert-standard-filename expanded)
                          expanded)))
          (if (fboundp 'w32-shell-execute)
              (w32-shell-execute "open" win-path)
            (let* ((w32-start-process-show-window nil)
                   (proc (start-process "emacs-ext-open" nil "cmd.exe" "/c" "start" "" win-path)))
              (when (processp proc)
                (set-process-query-on-exit-flag proc nil)))))
      (if (executable-find cmd)
          (let ((proc (start-process "emacs-ext-open" nil cmd expanded)))
            (when (processp proc)
              (set-process-query-on-exit-flag proc nil)))
        (message "[AVISO] Comando '%s' não encontrado para abrir: %s" cmd expanded)))
    (message "Abrindo externamente: %s" (file-name-nondirectory expanded))))

(defun emacs/universal-open (target)
  "Open TARGET intelligently using smart DWIM dispatch."
  (interactive "fAbrir arquivo, diretório ou URL: ")
  (cond
   ((string-match-p "\\`\\(https?\\|ftp\\|mailto\\|file\\)://" target)
    (browse-url target)
    (message "Abrindo URL no navegador: %s" target))
   ((file-directory-p target)
    (dired target))
   (t
    (let* ((clean (string-trim target))
           (expanded (expand-file-name clean)))
      (cond
       ((not (file-exists-p expanded))
        (let ((large-file-warning-threshold nil))
          (find-file expanded)))
       ((and (emacs/file-binary-p expanded)
             (not (emacs/emacs-viewable-p expanded)))
        (emacs/open-external expanded))
       ((and (fboundp 'sqlite-mode-open-file)
             (let ((ext (downcase (or (file-name-extension expanded) "")))
                   (mime (emacs/file-mime-type expanded)))
               (or (member ext '("sqlite" "sqlite3" "db" "db3"))
                   (member mime '("application/vnd.sqlite3" "application/x-sqlite3")))))
        (sqlite-mode-open-file expanded))
       (t
        (let ((large-file-warning-threshold nil))
          (find-file expanded))))))))

(defalias 'open 'emacs/universal-open)
(defalias 'open-file 'emacs/universal-open)

;;; ================================
;;; DESKTOP OS APP COMMANDS
;;; ================================

(defun emacs/normalize-app-args (args)
  "Normalize ARGS list passed from interactive, Elisp, or Eshell calls."
  (let ((flat (flatten-tree args)))
    (delq nil
          (mapcar (lambda (a)
                    (let ((s (format "%s" a)))
                      (unless (string-empty-p (string-trim s))
                        (if (and (not (string-match-p "\\`[a-zA-Z]+://" s))
                                 (not (string-prefix-p "-" s))
                                 (file-exists-p (expand-file-name s)))
                            (expand-file-name s)
                          s))))
                  flat))))

(defun emacs/ensure-standard-paths ()
  "Ensure standard application directories exist in `exec-path' and `PATH'."
  (dolist (dir '("/var/lib/flatpak/exports/bin"
                 "~/.local/share/flatpak/exports/bin"
                 "/snap/bin"
                 "~/.local/bin"
                 "/usr/local/bin"
                 "/opt"))
    (let ((expanded (expand-file-name dir)))
      (when (and (file-directory-p expanded)
                 (not (member expanded exec-path)))
        (setq exec-path (append exec-path (list expanded)))
        (setenv "PATH" (concat (getenv "PATH") path-separator expanded))))))

(defvar emacs/desktop-app-flatpak-map
  '(("onlyoffice" . ("org.onlyoffice.desktopeditors"))
    ("office" . ("org.libreoffice.LibreOffice" "org.onlyoffice.desktopeditors"))
    ("libreoffice" . ("org.libreoffice.LibreOffice"))
    ("firefox" . ("org.mozilla.firefox"))
    ("chrome" . ("com.google.Chrome" "org.chromium.Chromium"))
    ("chromium" . ("org.chromium.Chromium"))
    ("brave" . ("com.brave.Browser"))
    ("vlc" . ("org.videolan.VLC"))
    ("mpv" . ("io.mpv.Mpv"))
    ("gimp" . ("org.gimp.GIMP"))
    ("inkscape" . ("org.inkscape.Inkscape"))
    ("obs" . ("com.obsproject.Studio"))
    ("vscode" . ("com.visualstudio.code"))
    ("discord" . ("com.discordapp.Discord" "dev.vencord.Vesktop"))
    ("telegram" . ("org.telegram.desktop"))
    ("spotify" . ("com.spotify.Client"))
    ("thunderbird" . ("org.mozilla.Thunderbird"))
    ("evince" . ("org.gnome.Evince"))
    ("okular" . ("org.kde.okular"))
    ("dbeaver" . ("io.dbeaver.DBeaverCommunity"))
    ("foliate" . ("com.github.johnfactotum.Foliate"))
    ("postman" . ("com.getpostman.Postman"))
    ("insomnia" . ("rest.insomnia.Insomnia")))
  "Alist mapping application labels to known reverse-DNS Flatpak identifiers.")

(defun emacs--w32-unwrap-shim (bin)
  "Resolve native GUI `.exe' when BIN points to a Windows `.cmd' or `.bat' shim."
  (if (fboundp 'shell--w32-unwrap-cmd-exe)
      (shell--w32-unwrap-cmd-exe bin)
    bin))

(defvar emacs/w32-known-gui-paths
  '(("antigravity-ide" . ("~/AppData/Local/Programs/Antigravity IDE/Antigravity IDE.exe"
                          "~/AppData/Local/Programs/Antigravity/Antigravity.exe"
                          "C:/Program Files/Antigravity IDE/Antigravity IDE.exe"
                          "C:/Program Files/Antigravity/Antigravity.exe"))
    ("antigravity"     . ("~/AppData/Local/Programs/Antigravity IDE/Antigravity IDE.exe"
                          "~/AppData/Local/Programs/Antigravity/Antigravity.exe"))
    ("code"            . ("~/AppData/Local/Programs/Microsoft VS Code/Code.exe"
                          "C:/Program Files/Microsoft VS Code/Code.exe"))
    ("vscode"          . ("~/AppData/Local/Programs/Microsoft VS Code/Code.exe"
                          "C:/Program Files/Microsoft VS Code/Code.exe"))
    ("codium"          . ("~/AppData/Local/Programs/VSCodium/VSCodium.exe"
                          "C:/Program Files/VSCodium/VSCodium.exe"))
    ("chrome"          . ("C:/Program Files/Google/Chrome/Application/chrome.exe"
                          "C:/Program Files (x86)/Google/Chrome/Application/chrome.exe"))
    ("google-chrome"   . ("C:/Program Files/Google/Chrome/Application/chrome.exe"
                          "C:/Program Files (x86)/Google/Chrome/Application/chrome.exe"))
    ("firefox"         . ("C:/Program Files/Mozilla Firefox/firefox.exe"
                          "C:/Program Files (x86)/Mozilla Firefox/firefox.exe"))
    ("brave"           . ("C:/Program Files/BraveSoftware/Brave-Browser/Application/brave.exe"
                          "~/AppData/Local/BraveSoftware/Brave-Browser/Application/brave.exe"))
    ("vlc"             . ("C:/Program Files/VideoLAN/VLC/vlc.exe"
                          "C:/Program Files (x86)/VideoLAN/VLC/vlc.exe"))
    ("libreoffice"     . ("C:/Program Files/LibreOffice/program/soffice.exe"))
    ("soffice"         . ("C:/Program Files/LibreOffice/program/soffice.exe"))
    ("onlyoffice-desktopeditors" . ("C:/Program Files/ONLYOFFICE/DesktopEditors/DesktopEditors.exe"))
    ("desktopeditors"  . ("C:/Program Files/ONLYOFFICE/DesktopEditors/DesktopEditors.exe")))
  "Alist mapping desktop application names to native Windows GUI executables.")

(defun emacs/resolve-desktop-app (candidates &optional flatpak-ids mac-apps win-paths)
  "Resolve executable command for CANDIDATES across multiple operating systems.
Checks optional FLATPAK-IDS, MAC-APPS, and WIN-PATHS per platform.
Returns a list (EXECUTABLE . PREFIX-ARGS) or nil."
  (emacs/ensure-standard-paths)
  (let* ((cands (if (listp candidates) candidates (list candidates)))
         (f-ids (if (listp flatpak-ids) flatpak-ids (if flatpak-ids (list flatpak-ids) nil)))
         (m-apps (if (listp mac-apps) mac-apps (if mac-apps (list mac-apps) nil)))
         (w-paths (if (listp win-paths) win-paths (if win-paths (list win-paths) nil)))
         (all-bins (append cands f-ids)))
    (cond
     ((and (eq system-type 'windows-nt)
           (seq-some (lambda (p)
                       (let ((exp (expand-file-name p)))
                         (when (file-executable-p exp)
                           (list exp))))
                     (append w-paths
                             (mapcan (lambda (bin)
                                       (copy-sequence
                                        (cdr (assoc (downcase bin) emacs/w32-known-gui-paths))))
                                     cands)))))

     ((seq-some (lambda (bin)
                  (when-let* ((path (executable-find bin)))
                    (list (if (eq system-type 'windows-nt)
                              (emacs--w32-unwrap-shim path)
                            path))))
                all-bins))

     ((and (executable-find "flatpak")
           f-ids
           (seq-some (lambda (id)
                       (when (or (file-directory-p (format "/var/lib/flatpak/app/%s" id))
                                 (file-directory-p (expand-file-name (format "~/.local/share/flatpak/app/%s" id))))
                         (list "flatpak" "run" id)))
                     f-ids)))

     ((seq-some (lambda (bin)
                  (let ((snap (format "/snap/bin/%s" bin)))
                    (when (file-executable-p snap)
                      (list snap))))
                cands))

     ((seq-some (lambda (bin)
                  (let* ((dirs (list (expand-file-name "~/Applications")
                                     (expand-file-name "~/.local/bin")))
                         (matches (mapcan (lambda (d)
                                            (when (file-directory-p d)
                                              (file-expand-wildcards (format "%s/*%s*.AppImage" d bin))))
                                          dirs)))
                    (when-let* ((appimage (car (seq-filter #'file-executable-p matches))))
                      (list appimage))))
                cands))

     ((seq-some (lambda (bin)
                  (let ((paths (delq nil
                                     (list (format "/opt/%s/%s" bin bin)
                                           (format "/opt/%s/bin/%s" bin bin)
                                           (format "/opt/%s" bin)
                                           (when (string-match-p "onlyoffice\\|desktopeditors" bin)
                                             "/opt/onlyoffice/desktopeditors/DesktopEditors")))))
                    (when-let* ((opt-bin (car (seq-filter #'file-executable-p paths))))
                      (list opt-bin))))
                cands))

     ((and (memq system-type '(berkeley-unix))
           (seq-some (lambda (bin)
                       (let ((paths (list (format "/usr/local/bin/%s" bin)
                                          (format "/compat/linux/usr/bin/%s" bin)
                                          (format "/compat/linux/opt/%s/%s" bin bin))))
                         (when-let* ((bsd-bin (car (seq-filter #'file-executable-p paths))))
                           (list bsd-bin))))
                     cands)))

     ((eq system-type 'darwin)
      (or (seq-some (lambda (app)
                      (let ((app-path (format "/Applications/%s.app" app)))
                        (when (file-directory-p app-path)
                          (list "open" "-a" app))))
                    m-apps)
          (seq-some (lambda (bin)
                      (when-let* ((m (car (file-expand-wildcards (format "/Applications/*.app/Contents/MacOS/%s" bin)))))
                        (list m)))
                    cands)))

     ((memq system-type '(windows-nt cygwin))
      (or (seq-some (lambda (p)
                      (let ((exp (expand-file-name p)))
                        (when (file-executable-p exp)
                          (list exp))))
                    w-paths)
          (seq-some (lambda (bin)
                      (let* ((msys (or (getenv "MSYS2_ROOT") "C:/msys64"))
                             (paths (list (format "%s/ucrt64/bin/%s.exe" msys bin)
                                          (format "%s/mingw64/bin/%s.exe" msys bin)
                                          (format "C:/Program Files/%s/%s.exe" bin bin)
                                          (format "C:/Program Files (x86)/%s/%s.exe" bin bin)
                                          (expand-file-name (format "~/AppData/Local/Programs/%s/%s.exe" bin bin)))))
                        (when-let* ((w-bin (car (seq-filter #'file-executable-p paths))))
                          (list w-bin))))
                    cands))))))

(defun emacs/spawn-desktop-app (label candidates &rest args)
  "Launch application LABEL from CANDIDATES with ARGS using multi-OS resolution."
  (let* ((flatpak-ids (cdr (assoc label emacs/desktop-app-flatpak-map)))
         (resolved (emacs/resolve-desktop-app candidates flatpak-ids))
         (bin (car resolved))
         (prefix-args (cdr resolved))
         (clean-args (append prefix-args (emacs/normalize-app-args args)))
         (process-connection-type nil))
    (if bin
        (progn
          (if (and (eq system-type 'windows-nt) (fboundp 'shell--w32-launch))
              (shell--w32-launch bin clean-args default-directory)
            (let* ((w32-start-process-show-window
                    (not (and (eq system-type 'windows-nt)
                              (string-match-p "\\.\\(cmd\\|bat\\)\\'" (downcase bin)))))
                   (proc (apply #'start-process (format "emacs-app-%s" label) nil bin clean-args)))
              (when (processp proc)
                (set-process-query-on-exit-flag proc nil))))
          (message "Iniciado: %s%s" bin
                   (if clean-args (format " (%s)" (string-join clean-args " ")) "")))
      (message "[AVISO] Aplicativo '%s' (%s) não encontrado no PATH."
               label (string-join (if (listp candidates) candidates (list candidates)) ", ")))))

(defun emacs/open-browser (&rest args)
  "Launch universal web browser via fallback cascade with optional ARGS.
Resolution order: Google Chrome, Brave, Chromium, Edge, Firefox, Safari.
Accepts an optional URL in ARGS or prompts with `\\[universal-argument]'."
  (interactive
   (when current-prefix-arg
     (list (read-string "URL: " "https://duckduckgo.com"))))
  (let* ((clean-args (emacs/normalize-app-args args))
         (bin (seq-find #'executable-find
                        '("google-chrome-stable" "google-chrome"
                          "brave-browser" "brave"
                          "chromium" "chromium-browser" "chrome" "/usr/local/bin/chrome" "ungoogled-chromium"
                          "microsoft-edge-stable" "microsoft-edge"
                          "firefox" "firefox-esr" "librewolf"
                          "safari" "epiphany" "falkon" "qutebrowser"))))
    (cond
     (bin
      (apply #'emacs/spawn-desktop-app "browser" (list bin) clean-args))
     (clean-args
      (browse-url (car clean-args)))
     (t
      (browse-url "https://duckduckgo.com")))))

(defalias 'browser 'emacs/open-browser)
(defalias 'open-browser 'emacs/open-browser)
(defalias 'open-web 'emacs/open-browser)
(defalias 'ow 'emacs/open-browser)

(defun emacs/open-office (&rest args)
  "Launch office suite (LibreOffice or OnlyOffice) with optional ARGS."
  (interactive
   (when current-prefix-arg
     (list (read-file-name "Abrir documento no Office: "))))
  (apply #'emacs/spawn-desktop-app "office"
         '("libreoffice" "soffice" "onlyoffice-desktopeditors" "desktopeditors" "wps")
         args))

(defalias 'office 'emacs/open-office)

(defun emacs/open-file-manager (&optional dir)
  "Open graphical file manager in DIR (defaults to `default-directory')."
  (interactive
   (when current-prefix-arg
     (list (read-directory-name "Abrir pasta: " default-directory))))
  (let* ((target-dir (expand-file-name (or dir default-directory)))
         (bin (seq-find #'executable-find
                        '("nautilus" "dolphin" "thunar" "nemo" "caja" "pcmanfm-qt" "pcmanfm"))))
    (if bin
        (emacs/spawn-desktop-app "files" (list bin) target-dir)
      (emacs/open-external target-dir))))

(defalias 'files 'emacs/open-file-manager)
(defalias 'file-manager 'emacs/open-file-manager)

(defvar emacs/wm-terminal-classes
  '("foot" "xterm" "uxterm" "alacritty" "kitty" "wezterm" "urxvt" "st"
    "gnome-terminal" "konsole" "xfce4-terminal" "terminator" "tilix" "rxvt")
  "List of recognized terminal emulator class names.")

(defun emacs/wm-terminal-class-p (class-name)
  "Return non-nil if CLASS-NAME matches a known terminal emulator."
  (when (stringp class-name)
    (let ((down (downcase class-name)))
      (seq-some (lambda (term)
                  (string-match-p (regexp-quote term) down))
                emacs/wm-terminal-classes))))

(defun emacs/open-terminal (&optional dir)
  "Open an external graphical terminal emulator in DIR."
  (interactive
   (when current-prefix-arg
     (list (read-directory-name "Abrir terminal na pasta: " default-directory))))
  (let* ((target-dir (expand-file-name (or dir default-directory)))
         (candidates (if (eq system-type 'windows-nt)
                         '("wt" "wezterm" "alacritty" "kitty" "pwsh")
                       '("foot" "xterm" "ptyxis" "konsole" "alacritty" "wezterm" "kitty" "gnome-terminal")))
         (term-bin (seq-find #'executable-find candidates))
         (process-connection-type nil))
    (if (and (eq system-type 'windows-nt)
             (fboundp 'shell/open-windows-terminal))
        (progn
          (shell/open-windows-terminal target-dir)
          (message "Terminal externo aberto em: %s" target-dir))
      (if term-bin
          (let ((default-directory target-dir)
                (term-name (file-name-sans-extension (file-name-nondirectory term-bin))))
            (cond
             ((string-equal term-name "foot")
              (start-process "emacs-ext-term" nil term-bin "-D" target-dir))
             ((string-equal term-name "xterm")
              (start-process "emacs-ext-term" nil term-bin "-bc" "-bcf" "600" "-bcn" "600"))
             ((string-equal term-name "wt")
              (let ((win-dir (if (and (eq system-type 'windows-nt)
                                      (fboundp 'convert-standard-filename))
                                 (convert-standard-filename target-dir)
                               target-dir)))
                (start-process "emacs-ext-term" nil term-bin "-d" win-dir)))
             (t
              (start-process "emacs-ext-term" nil term-bin)))
            (message "Terminal externo (%s) aberto em: %s" term-bin target-dir))
        (message "[AVISO] Nenhum emulador de terminal gráfico encontrado no PATH.")))))

(defalias 'terminal 'emacs/open-terminal)
(defalias 'open-terminal 'emacs/open-terminal)
(defalias 'ot 'emacs/open-terminal)

(defun emacs/app-firefox (&rest args)
  "Launch Mozilla Firefox (or ESR/LibreWolf variant) with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "firefox" '("firefox" "firefox-esr" "librewolf") args))
(defalias 'firefox 'emacs/app-firefox)
(defalias 'open-firefox 'emacs/app-firefox)
(defalias 'of 'emacs/app-firefox)

(defun emacs/app-chrome (&rest args)
  "Launch Google Chrome (or Chromium fallback) with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "chrome"
         '("google-chrome-stable" "google-chrome" "chrome" "/usr/local/bin/chrome" "chromium" "chromium-browser" "ungoogled-chromium")
         args))
(defalias 'chrome 'emacs/app-chrome)
(defalias 'google-chrome 'emacs/app-chrome)

(defun emacs/app-chromium (&rest args)
  "Launch Chromium web browser with optional ARGS.
Transparently resolves `chrome' on FreeBSD and `chromium' on Linux."
  (interactive)
  (apply #'emacs/spawn-desktop-app "chromium"
         '("chromium" "chromium-browser" "chrome" "/usr/local/bin/chrome" "ungoogled-chromium")
         args))
(defalias 'chromium 'emacs/app-chromium)

(defun emacs/app-brave (&rest args)
  "Launch Brave web browser with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "brave" '("brave-browser" "brave") args))
(defalias 'brave 'emacs/app-brave)

(defun emacs/app-libreoffice (&rest args)
  "Launch LibreOffice with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "libreoffice"
         '("libreoffice" "soffice" "org.libreoffice.LibreOffice") args))
(defalias 'libreoffice 'emacs/app-libreoffice)
(defalias 'soffice 'emacs/app-libreoffice)
(defalias 'open-libreoffice 'emacs/app-libreoffice)
(defalias 'ol 'emacs/app-libreoffice)

(defun emacs/app-onlyoffice (&rest args)
  "Launch OnlyOffice Desktop Editors with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "onlyoffice"
         '("onlyoffice-desktopeditors" "desktopeditors" "org.onlyoffice.desktopeditors") args))
(defalias 'onlyoffice 'emacs/app-onlyoffice)
(defalias 'open-onlyoffice 'emacs/app-onlyoffice)
(defalias 'oo 'emacs/app-onlyoffice)

(defun emacs/app-nautilus (&rest args)
  "Launch GNOME Files (Nautilus) with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "nautilus" '("nautilus") (or args (list default-directory))))
(defalias 'nautilus 'emacs/app-nautilus)

(defun emacs/app-dolphin (&rest args)
  "Launch KDE Dolphin file manager with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "dolphin" '("dolphin") (or args (list default-directory))))
(defalias 'dolphin 'emacs/app-dolphin)

(defun emacs/app-thunar (&rest args)
  "Launch Xfce Thunar file manager with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "thunar" '("thunar") (or args (list default-directory))))
(defalias 'thunar 'emacs/app-thunar)

(defun emacs/app-foot (&rest args)
  "Launch Foot Wayland terminal with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "foot" '("foot") args))
(defalias 'foot 'emacs/app-foot)

(defun emacs/app-xterm (&rest args)
  "Launch XTerm terminal emulator with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "xterm" '("xterm") args))
(defalias 'xterm 'emacs/app-xterm)

(defun emacs/app-konsole (&rest args)
  "Launch KDE Konsole terminal emulator with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "konsole" '("konsole") args))
(defalias 'konsole 'emacs/app-konsole)

(defun emacs/app-mpv (&rest args)
  "Launch MPV media player with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "mpv" '("mpv" "celluloid") args))
(defalias 'mpv 'emacs/app-mpv)
(defalias 'open-mpv 'emacs/app-mpv)
(defalias 'om 'emacs/app-mpv)

(defun emacs/app-vlc (&rest args)
  "Launch VLC media player with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "vlc" '("vlc") args))
(defalias 'vlc 'emacs/app-vlc)
(defalias 'open-vlc 'emacs/app-vlc)
(defalias 'ov 'emacs/app-vlc)

(defun emacs/app-kate (&rest args)
  "Launch KDE Kate text editor with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "kate" '("kate") (or args (list default-directory))))
(defalias 'kate 'emacs/app-kate)

(defun emacs/app-wireshark (&rest args)
  "Launch Wireshark network analyzer with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "wireshark" '("wireshark") args))
(defalias 'wireshark 'emacs/app-wireshark)
(defalias 'open-wireshark 'emacs/app-wireshark)
(defalias 'open-shark 'emacs/app-wireshark)
(defalias 'os 'emacs/app-wireshark)

(defun emacs/app-kdeconnect (&rest args)
  "Launch KDE Connect application with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "kdeconnect" '("kdeconnect-app" "kdeconnect-indicator" "kdeconnect-settings") args))
(defalias 'kdeconnect 'emacs/app-kdeconnect)
(defalias 'kdeconnect-app 'emacs/app-kdeconnect)

(defun emacs/app-thunderbird (&rest args)
  "Launch Thunderbird email client with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "thunderbird" '("thunderbird") args))
(defalias 'thunderbird 'emacs/app-thunderbird)
(defalias 'open-thunderbird 'emacs/app-thunderbird)
(defalias 'omail 'emacs/app-thunderbird)
(defalias 'oth 'emacs/app-thunderbird)

(defun emacs/app-gimp (&rest args)
  "Launch GIMP image editor with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "gimp" '("gimp") args))
(defalias 'gimp 'emacs/app-gimp)

(defun emacs/app-inkscape (&rest args)
  "Launch Inkscape vector graphics editor with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "inkscape" '("inkscape") args))
(defalias 'inkscape 'emacs/app-inkscape)

(defun emacs/app-obs (&rest args)
  "Launch OBS Studio with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "obs" '("obs" "obs-studio") args))
(defalias 'obs 'emacs/app-obs)

(defun emacs/app-pavucontrol (&rest args)
  "Launch audio mixer (PulseAudio or PipeWire) with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "pavucontrol" '("pavucontrol" "pavucontrol-qt" "pwvucontrol") args))
(defalias 'pavucontrol 'emacs/app-pavucontrol)
(defalias 'audio 'emacs/app-pavucontrol)

(defun emacs/app-evince (&rest args)
  "Launch Evince or Papers document viewer with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "evince" '("evince" "papers" "okular" "zathura") args))
(defalias 'evince 'emacs/app-evince)

(defun emacs/app-okular (&rest args)
  "Launch KDE Okular document viewer with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "okular" '("okular" "evince") args))
(defalias 'okular 'emacs/app-okular)

(defun emacs/app-spotify (&rest args)
  "Launch Spotify desktop client with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "spotify" '("spotify") args))
(defalias 'spotify 'emacs/app-spotify)

(defun emacs/app-discord (&rest args)
  "Launch Discord or Vesktop client with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "discord" '("vesktop" "discord" "armcord") args))
(defalias 'discord 'emacs/app-discord)

(defun emacs/app-telegram (&rest args)
  "Launch Telegram Desktop client with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "telegram" '("telegram-desktop" "telegram") args))
(defalias 'telegram 'emacs/app-telegram)

(defun emacs/app-vscode (&rest args)
  "Launch Visual Studio Code or VSCodium with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "vscode" '("code" "vscode" "codium") (or args (list default-directory))))
(defalias 'vscode 'emacs/app-vscode)

(defun emacs/app-antigravity (&rest args)
  "Launch Antigravity IDE with optional ARGS."
  (interactive)
  (apply #'emacs/spawn-desktop-app "antigravity" '("antigravity-ide") (or args (list default-directory))))
(defalias 'antigravity 'emacs/app-antigravity)

(dolist (pair '((browser       . emacs/open-browser)
                (open-browser  . emacs/open-browser)
                (open-web      . emacs/open-browser)
                (ow            . emacs/open-browser)
                (office        . emacs/open-office)
                (files         . emacs/open-file-manager)
                (file-manager  . emacs/open-file-manager)
                (terminal      . emacs/open-terminal)
                (open-terminal . emacs/open-terminal)
                (ot            . emacs/open-terminal)
                (firefox       . emacs/app-firefox)
                (open-firefox  . emacs/app-firefox)
                (of            . emacs/app-firefox)
                (chrome        . emacs/app-chrome)
                (google-chrome . emacs/app-chrome)
                (chromium      . emacs/app-chromium)
                (brave         . emacs/app-brave)
                (libreoffice   . emacs/app-libreoffice)
                (soffice       . emacs/app-libreoffice)
                (open-libreoffice . emacs/app-libreoffice)
                (ol            . emacs/app-libreoffice)
                (onlyoffice    . emacs/app-onlyoffice)
                (open-onlyoffice . emacs/app-onlyoffice)
                (oo            . emacs/app-onlyoffice)
                (nautilus      . emacs/app-nautilus)
                (dolphin       . emacs/app-dolphin)
                (thunar        . emacs/app-thunar)
                (foot          . emacs/app-foot)
                (xterm         . emacs/app-xterm)
                (konsole       . emacs/app-konsole)
                (mpv           . emacs/app-mpv)
                (open-mpv      . emacs/app-mpv)
                (om            . emacs/app-mpv)
                (vlc           . emacs/app-vlc)
                (open-vlc      . emacs/app-vlc)
                (ov            . emacs/app-vlc)
                (kate          . emacs/app-kate)
                (wireshark     . emacs/app-wireshark)
                (open-wireshark . emacs/app-wireshark)
                (open-shark    . emacs/app-wireshark)
                (os            . emacs/app-wireshark)
                (kdeconnect    . emacs/app-kdeconnect)
                (kdeconnect-app . emacs/app-kdeconnect)
                (thunderbird   . emacs/app-thunderbird)
                (open-thunderbird . emacs/app-thunderbird)
                (omail         . emacs/app-thunderbird)
                (oth           . emacs/app-thunderbird)
                (gimp          . emacs/app-gimp)
                (inkscape      . emacs/app-inkscape)
                (obs           . emacs/app-obs)
                (pavucontrol   . emacs/app-pavucontrol)
                (audio         . emacs/app-pavucontrol)
                (evince        . emacs/app-evince)
                (okular        . emacs/app-okular)
                (spotify       . emacs/app-spotify)
                (discord       . emacs/app-discord)
                (telegram      . emacs/app-telegram)
                (vscode        . emacs/app-vscode)
                (antigravity   . emacs/app-antigravity)
                (apps          . emacs/os-app-launcher)
                (app-launcher  . emacs/os-app-launcher)))
  (defalias (intern (format "eshell/%s" (car pair))) (cdr pair)))

;;; ================================
;;; XDG APP LAUNCHER & OS KEYS
;;; ================================

(defvar emacs/desktop-apps-cache nil
  "Cached alist of (DISPLAY-NAME . EXEC-COMMAND) from XDG .desktop files.")

(defun emacs/collect-desktop-apps (&optional force-refresh)
  "Return an alist of installed desktop applications from XDG directories.
When FORCE-REFRESH is non-nil, bypasses and rebuilds the cache."
  (if (and emacs/desktop-apps-cache (not force-refresh))
      emacs/desktop-apps-cache
    (let ((dirs (list "/usr/share/applications"
                      "/usr/local/share/applications"
                      (expand-file-name "applications" (or (getenv "XDG_DATA_HOME") "~/.local/share"))
                      "/var/lib/flatpak/exports/share/applications"))
          (apps nil)
          (seen (make-hash-table :test 'equal)))
      (dolist (dir dirs)
        (when (file-directory-p dir)
          (dolist (file (directory-files dir t "\\.desktop\\'"))
            (when (file-readable-p file)
              (with-temp-buffer
                (insert-file-contents file nil 0 4096)
                (goto-char (point-min))
                (unless (re-search-forward "^\\(?:NoDisplay\\|Hidden\\)=true" nil t)
                  (goto-char (point-min))
                  (let ((name (when (re-search-forward "^Name=\\(.+\\)$" nil t)
                                (string-trim (match-string 1))))
                        (exec (progn
                                (goto-char (point-min))
                                (when (re-search-forward "^Exec=\\(.+\\)$" nil t)
                                  (replace-regexp-in-string
                                   " *%[fFuUdDnNickvm]" ""
                                   (string-trim (match-string 1)))))))
                    (when (and name exec (not (gethash name seen)))
                      (puthash name t seen)
                      (push (cons name exec) apps)))))))))
      (setq emacs/desktop-apps-cache
            (sort apps (lambda (a b) (string-lessp (car a) (car b))))))))

(defun emacs/os-app-launcher (&optional force-refresh)
  "Interactive XDG desktop application launcher for Emacs OS.
When FORCE-REFRESH is non-nil, reloads cached desktop entries."
  (interactive "P")
  (let* ((apps (emacs/collect-desktop-apps force-refresh))
         (choice (completing-read
                  (if (fboundp 'emacs/format-prompt)
                      (emacs/format-prompt "Executar Aplicativo")
                    "Executar Aplicativo: ")
                  (mapcar #'car apps) nil t))
         (cmd (cdr (assoc choice apps))))
    (when (and cmd (not (string-empty-p cmd)))
      (let ((process-connection-type nil))
        (start-process-shell-command choice nil cmd)
        (message "Iniciado: %s" choice)))))

(defalias 'app-launcher 'emacs/os-app-launcher)
(defalias 'apps 'emacs/os-app-launcher)

(defun emacs/os-volume-up ()
  "Increase system audio volume by 5% (PipeWire, PulseAudio, or FreeBSD mixer)."
  (interactive)
  (cond
   ((executable-find "wpctl")
    (start-process "os-vol" nil "wpctl" "set-volume" "-l" "1.5" "@DEFAULT_AUDIO_SINK@" "5%+"))
   ((executable-find "pactl")
    (start-process "os-vol" nil "pactl" "set-sink-volume" "@DEFAULT_SINK@" "+5%"))
   ((executable-find "mixer")
    (start-process "os-vol" nil "mixer" "vol=+5%"))))

(defun emacs/os-volume-down ()
  "Decrease system audio volume by 5% (PipeWire, PulseAudio, or FreeBSD mixer)."
  (interactive)
  (cond
   ((executable-find "wpctl")
    (start-process "os-vol" nil "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%-"))
   ((executable-find "pactl")
    (start-process "os-vol" nil "pactl" "set-sink-volume" "@DEFAULT_SINK@" "-5%"))
   ((executable-find "mixer")
    (start-process "os-vol" nil "mixer" "vol=-5%"))))

(defun emacs/os-volume-mute ()
  "Toggle system audio mute via PipeWire, PulseAudio, or FreeBSD mixer."
  (interactive)
  (cond
   ((executable-find "wpctl")
    (start-process "os-vol" nil "wpctl" "set-mute" "@DEFAULT_AUDIO_SINK@" "toggle"))
   ((executable-find "pactl")
    (start-process "os-vol" nil "pactl" "set-sink-mute" "@DEFAULT_SINK@" "toggle"))
   ((executable-find "mixer")
    (start-process "os-vol" nil "mixer" "vol.mute=^"))))

(defun emacs/os-brightness-up ()
  "Increase display brightness by 5% via `brightnessctl' or `backlight'."
  (interactive)
  (cond
   ((executable-find "brightnessctl")
    (start-process "os-bright" nil "brightnessctl" "set" "+5%"))
   ((executable-find "backlight")
    (start-process "os-bright" nil "backlight" "incr" "5"))))

(defun emacs/os-brightness-down ()
  "Decrease display brightness by 5% via `brightnessctl' or `backlight'."
  (interactive)
  (cond
   ((executable-find "brightnessctl")
    (start-process "os-bright" nil "brightnessctl" "set" "5%-"))
   ((executable-find "backlight")
    (start-process "os-bright" nil "backlight" "decr" "5"))))

(provide 'feature-apps)
