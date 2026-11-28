;;; test-dashboard-ui.el --- Dashboard icons, spacing, Manual and XDG Org tests -*- lexical-binding: t; -*-

(require 'cl-lib)

(defvar typography/symbol-fonts)
(defvar nerd-icons-font-family)
(defvar dashboard-navigator-buttons)

(declare-function interface/dashboard-icon "etc/init/interface")
(declare-function interface/dashboard-make-button "etc/init/interface")
(declare-function interface/dashboard-navigator-buttons "etc/init/interface")
(declare-function interface/dashboard-insert-navigator-a "etc/init/interface")
(declare-function mandoc/open-manual "etc/tools/mandoc")
(declare-function org/local-dir "etc/apps/org")
(declare-function org/open-todo "etc/apps/org")
(declare-function notes/open "etc/apps/org")
(declare-function notes/quick "etc/apps/org")

(defun test-ui/assert (cond-form &optional message)
  "Signal an error when COND-FORM evaluates to nil with optional MESSAGE."
  (unless cond-form
    (error "UI assertion failed%s" (if message (format ": %s" message) ""))))

(defun test-ui/run ()
  "Run comprehensive Dashboard UI, Manual cascade, and Local Org tests."
  (test-ui/assert (string= (car typography/symbol-fonts) "Symbols Nerd Font"))
  (let ((nerd-icons-font-family "Symbols Nerd Font"))
    (cl-letf (((symbol-function 'nerd-icons-mdicon)
               (lambda (name &rest _args) (format "G:%s" name))))
      (let* ((ic (interface/dashboard-icon 'nerd-icons-mdicon "nf-md-robot_outline"
                                           'font-lock-constant-face nil))
             (fprop (get-text-property 0 'face ic)))
        (test-ui/assert (equal (plist-get fprop :family) "Symbols Nerd Font"))
        (test-ui/assert (equal (plist-get fprop :height) 1.15))
        (test-ui/assert (keywordp (car fprop))))))
  (dolist (pkg '("dashboard" "nerd-icons"))
    (let ((dir (expand-file-name pkg (expand-file-name "~/.emacs.d/var/lib/elpaca/builds"))))
      (when (file-directory-p dir)
        (add-to-list 'load-path dir))))
  (when (require 'dashboard nil t)
    (with-temp-buffer
      (let* ((nerd-icons-font-family "Symbols Nerd Font")
             (ic (propertize "I" 'face '(:family "Symbols Nerd Font" :height 1.15 :inherit (font-lock-constant-face interface/dashboard-button-face))))
             (dashboard-navigator-buttons
              (list (list (interface/dashboard-make-button ic "One" "H1" #'ignore 'interface/dashboard-button-face nil)
                          (interface/dashboard-make-button ic "Two" "H2" #'ignore 'interface/dashboard-button-face nil))
                    (list (interface/dashboard-make-button ic "Three" "H3" #'ignore 'interface/dashboard-button-face nil)))))
        (cl-letf (((symbol-function 'dashboard-center-text) #'ignore))
          (interface/dashboard-insert-navigator-a))
        (test-ui/assert (string-match-p "I One   I Two " (buffer-string))
                        "Navigator must separate bordered GUI buttons horizontally with 1 space")
        (test-ui/assert (string-match-p "\n\n I Three" (buffer-string))
                        "Navigator must keep crisp vertical row spacer")
        (goto-char (point-min))
        (search-forward "I")
        (let ((rendered-face (get-text-property (1- (point)) 'face)))
          (test-ui/assert (and (listp rendered-face)
                               (keywordp (car rendered-face))
                               (string= (plist-get rendered-face :family) "Symbols Nerd Font")
                               (equal (plist-get rendered-face :height) 1.15))
                          "Navigator must apply flat proportional icon face directly without nested :inherit")))))
  (let ((man-called nil)
        (woman-called nil)
        (mandoc-called nil)
        (info-called nil))
    (cl-letf (((symbol-function 'man) (lambda () (interactive) (setq man-called t)))
              ((symbol-function 'woman) (lambda () (interactive) (setq woman-called t)))
              ((symbol-function 'eww/mandoc) (lambda () (interactive) (setq mandoc-called t)))
              ((symbol-function 'info) (lambda () (interactive) (setq info-called t)))
              ((symbol-function 'executable-find) (lambda (bin) (when (string= bin "man") "/usr/bin/man"))))
      (let ((system-type 'gnu/linux))
        (mandoc/open-manual))
      (test-ui/assert man-called))
    (cl-letf (((symbol-function 'completing-read)
               (lambda (_p choices &rest _)
                 (test-ui/assert (equal choices '("man" "woman" "mandoc" "info")))
                 "info"))
              ((symbol-function 'info) (lambda () (interactive) (setq info-called t))))
      (mandoc/open-manual '(4))
      (test-ui/assert info-called)))
  (let* ((tmp-root (make-temp-file "emacs-ui-org-test-" t))
         (xdg-dir (expand-file-name "xdg" tmp-root))
         (home-dir (expand-file-name "home" tmp-root)))
    (unwind-protect
        (progn
          (make-directory xdg-dir t)
          (make-directory home-dir t)
          (let ((process-environment (cl-list* (format "HOME=%s" home-dir)
                                               (format "XDG_DATA_HOME=%s" xdg-dir)
                                               "EMACS_ORG_DIR="
                                               "EMACS_NOTES_DIR="
                                               process-environment)))
            (test-ui/assert (string-equal
                             (directory-file-name (org/local-dir))
                             (directory-file-name (expand-file-name "org" xdg-dir))))
            (test-ui/assert (not (file-exists-p (org/local-dir))))
            (unwind-protect
                (progn
                  (cl-letf ((global-display-line-numbers-mode nil))
                    (notes/open))
                  (with-current-buffer "*notes-quick*"
                    (test-ui/assert (derived-mode-p 'org-mode))))
              (when-let* ((qb (get-buffer "*notes-quick*")))
                (let ((kill-buffer-query-functions nil))
                  (kill-buffer qb))))
            (let ((todo (cl-letf ((global-display-line-numbers-mode nil))
                          (org/open-todo))))
              (unwind-protect
                  (progn
                    (test-ui/assert (file-directory-p (org/local-dir)))
                    (with-current-buffer (get-file-buffer todo)
                      (test-ui/assert (derived-mode-p 'org-mode))))
                (when-let* ((tb (and todo (get-file-buffer todo))))
                  (let ((kill-buffer-query-functions nil))
                    (kill-buffer tb)))))))
      (ignore-errors (delete-directory tmp-root t)))))

(test-ui/run)
(message "Dashboard UI, Manual and Local Org suite passed.")
