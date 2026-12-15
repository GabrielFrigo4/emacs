;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Mandoc Feature
;; ----------------------------------------------------------------

;; --------------------------------
;; TEMPLATE VARIABLES
;; --------------------------------

(defvar mandoc/template-list
  ["https://www.commandlinux.com/man-page/man%s/%s.%s.html"
   "https://www.man7.org/linux/man-pages/man%s/%s.%s.html"
   "https://man.cx/%s(%s)"
   "https://man.freebsd.org/cgi/man.cgi?query=%s&sektion=%s"
   "https://man.openbsd.org/%s.%s"
   "https://man.netbsd.org/%s.%s"
   "https://man.dragonflybsd.org/?command=%s&section=%s"]
  "UNIX manual page URL template list.")

(defvar mandoc/active
  (cond
   ((and (fboundp 'system-is-openbsd-p) (system-is-openbsd-p)) 4)
   ((and (fboundp 'system-is-netbsd-p) (system-is-netbsd-p)) 5)
   ((system-is-freebsd-p) 3)
   ((eq system-type 'darwin) 2)
   (t 1))
  "Index of the active manual template in `mandoc/template-list`.")

;; --------------------------------
;; BROWSER BACKENDS
;; --------------------------------

(defun browser/mandoc (browser section command)
  "Open online manual page.
BROWSER is the function to open the URL.
SECTION is the manual section.
COMMAND is the manual entry name."
  (let* ((url-template (aref mandoc/template-list mandoc/active))
         (number (if (and (> (length section) 0)
                          (not (string-match-p "[0-9]" (string (aref section (1- (length section)))))))
                     (substring section 0 (1- (length section)))
                   section))
         (url (if (string-match "%s.*%s.*%s" url-template)
                  (format url-template (url-hexify-string number) (url-hexify-string command) (url-hexify-string section))
                (format url-template (url-hexify-string command) (url-hexify-string section)))))
    (funcall browser url)))

;; --------------------------------
;; INTERACTIVE COMMANDS
;; --------------------------------

(defun w3m/mandoc (entry)
  "Lookup manual entry via W3M."
  (interactive "sManual Entry (e.g. 3 printf): ")
  (let (section command)
    (cond
     ((string-match "^\\([0-9]+[a-z]?\\)\\s-+\\(.+\\)$" entry)
      (setq section (match-string 1 entry)
            command (match-string 2 entry)))
     ((string-match "^\\(.+\\)(\\([0-9]+[a-z]?\\))$" entry)
      (setq command (match-string 1 entry)
            section (match-string 2 entry)))
     ((string-match "^\\(.+\\)\\.\\([0-9]+[a-z]?\\)$" entry)
      (setq command (match-string 1 entry)
            section (match-string 2 entry)))
     (t (error "Invalid manual entry format")))
    (browser/mandoc #'w3m-browse-url section command)))

(defun eww/mandoc (entry)
  "Lookup manual entry via EWW."
  (interactive "sManual Entry (e.g. 3 printf): ")
  (let (section command)
    (cond
     ((string-match "^\\([0-9]+[a-z]?\\)\\s-+\\(.+\\)$" entry)
      (setq section (match-string 1 entry)
            command (match-string 2 entry)))
     ((string-match "^\\(.+\\)(\\([0-9]+[a-z]?\\))$" entry)
      (setq command (match-string 1 entry)
            section (match-string 2 entry)))
     ((string-match "^\\(.+\\)\\.\\([0-9]+[a-z]?\\)$" entry)
      (setq command (match-string 1 entry)
            section (match-string 2 entry)))
     (t (error "Invalid manual entry format")))
    (browser/mandoc #'eww-browse-url section command)))

(defun eshell/mandoc (&rest args)
  "Lookup manual entry from Eshell forwarding ARGS."
  (let ((entry (string-join (mapcar (lambda (arg) (format "%s" arg)) args) " "))
        section command)
    (cond
     ((string-match "^\\([0-9]+[a-z]?\\)\\s-+\\(.+\\)$" entry)
      (setq section (match-string 1 entry)
            command (match-string 2 entry)))
     ((string-match "^\\(.+\\)(\\([0-9]+[a-z]?\\))$" entry)
      (setq command (match-string 1 entry)
            section (match-string 2 entry)))
     ((string-match "^\\(.+\\)\\.\\([0-9]+[a-z]?\\)$" entry)
      (setq command (match-string 1 entry)
            section (match-string 2 entry)))
     (t (error "Invalid manual entry format: %s" entry)))
    (browser/mandoc #'eww-browse-url section command)))

;; --------------------------------
;; ALIASES
;; --------------------------------

(defalias 'mandoc 'eww/mandoc)

;; --------------------------------
;; WINDOWS COMPATIBILITY
;; --------------------------------

(defvar woman-manpath)

(defun mandoc--manpath-dirs (defaults)
  "Return candidate manpage directories combining MANPATH, woman, and DEFAULTS."
  (let* ((env-man (getenv "MANPATH"))
         (env-dirs (when (and env-man (not (string-empty-p env-man)))
                     (split-string env-man path-separator t)))
         (woman-dirs (when (boundp 'woman-manpath)
                       (delq nil
                             (mapcar (lambda (entry)
                                       (if (consp entry) (car entry) entry))
                                     woman-manpath)))))
    (append env-dirs woman-dirs defaults)))

(defun mandoc/has-local-manpages-p ()
  "Return non-nil when local manpage directories exist on the host OS."
  (let ((defaults (if (eq system-type 'windows-nt)
                      '("C:/msys64/usr/share/man"
                        "C:/msys64/ucrt64/share/man"
                        "C:/Program Files/Git/usr/share/man")
                    '("/usr/share/man"
                      "/usr/local/share/man"
                      "/opt/homebrew/share/man"))))
    (seq-some (lambda (dir)
                (and (stringp dir)
                     (file-directory-p dir)
                     (directory-files dir nil "\\`[^.]")))
              (mandoc--manpath-dirs defaults))))

(defun mandoc/windows-has-manpages-p ()
  "Return non-nil when local manpage directories exist for `woman' on Windows."
  (mandoc/has-local-manpages-p))

(defun mandoc--call-woman ()
  "Load `woman' only when needed and invoke it interactively."
  (unless (fboundp 'woman)
    (require 'woman nil t))
  (call-interactively #'woman))

(defun mandoc/open-manual (&optional arg)
  "Open local system manual (`man'/`woman') or `info', offline-first.
With prefix ARG, prompt between `man', `woman', `mandoc', and `info'."
  (interactive "P")
  (if arg
      (pcase (completing-read
              (if (fboundp 'emacs/format-prompt)
                  (emacs/format-prompt "Manual" "man")
                "Manual [man]: ")
              '("man" "woman" "mandoc" "info")
              nil t nil nil "man")
        ("man" (call-interactively #'man))
        ("woman" (mandoc--call-woman))
        ("mandoc" (call-interactively #'eww/mandoc))
        ("info" (call-interactively #'info)))
    (cond
     ((eq system-type 'windows-nt)
      (if (mandoc/windows-has-manpages-p)
          (mandoc--call-woman)
        (call-interactively #'info)))
     ((executable-find "man")
      (call-interactively #'man))
     ((mandoc/has-local-manpages-p)
      (mandoc--call-woman))
     (t
      (call-interactively #'info)))))

(defun eshell/woman (&rest args)
  "Invoke `woman' from Eshell with optional manual topic ARGS."
  (unless (fboundp 'woman)
    (require 'woman nil t))
  (let ((topic (string-join (mapcar (lambda (arg) (format "%s" arg)) args) " ")))
    (if (string-empty-p topic)
        (call-interactively #'woman)
      (woman topic))))

(when-windows
 (defalias 'man 'woman)
 (defalias 'eshell/man 'eshell/woman))

(provide 'feature-mandoc)
