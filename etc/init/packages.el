;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Elpaca Bootstrap
;; ----------------------------------------------------------------

(setq-default elpaca-queue-limit 5)
(setq-default elpaca-log-level 'error)
(setq-default elpaca-lock-file (expand-file-name "elpaca.lock" lock-dir))
(setq-default elpaca-depth nil)

(defvar elpaca-installer-version 0.12
  "Pinned Elpaca package manager installer API version.")
(defvar elpaca-directory (expand-file-name "lib/elpaca/" var-dir)
  "Base directory storing Elpaca repositories, builds, and caches.")
(defvar elpaca-builds-directory (expand-file-name "builds/" elpaca-directory)
  "Directory containing byte-compiled Elpaca package builds.")
(defvar elpaca-sources-directory (expand-file-name "sources/" elpaca-directory)
  "Directory containing cloned source repositories managed by Elpaca.")
(defvar elpaca-cache-directory (expand-file-name "cache/" elpaca-directory)
  "Directory storing cached package recipes and menu metadata.")

(dolist (dir (list elpaca-directory
                   elpaca-builds-directory
                   elpaca-sources-directory
                   elpaca-cache-directory))
  (unless (file-exists-p dir)
    (make-directory dir t)))

(let ((melpa-dir (expand-file-name "melpa/" elpaca-cache-directory)))
  (when (and (file-exists-p melpa-dir)
             (not (file-exists-p (expand-file-name "recipes/" melpa-dir))))
    (delete-directory melpa-dir t)))

(when (file-directory-p elpaca-sources-directory)
  (dolist (src-dir (directory-files elpaca-sources-directory t "^[^.]"))
    (when (file-directory-p src-dir)
      (let* ((pkg-name (file-name-nondirectory src-dir))
             (build-dir (expand-file-name pkg-name elpaca-builds-directory))
             (src-el (directory-files-recursively src-dir "\\.el$")))
        (cond
         ((null src-el)
          (ignore-errors (delete-directory src-dir t))
          (when (file-directory-p build-dir)
            (ignore-errors (delete-directory build-dir t))))
         ((and (file-directory-p build-dir)
               (not (string= pkg-name "elpaca")))
          (let* ((build-el (directory-files build-dir t "\\.el$"))
                 (broken-link (seq-some (lambda (f)
                                          (and (file-symlink-p f)
                                               (not (file-exists-p (file-truename f)))))
                                        build-el)))
            (when (or (null build-el) broken-link)
              (ignore-errors (delete-directory build-dir t))
              (ignore-errors (delete-directory src-dir t))))))))))

(when (file-directory-p elpaca-builds-directory)
  (dolist (build-dir (directory-files elpaca-builds-directory t "^[^.]"))
    (when (and (file-directory-p build-dir)
               (not (string= (file-name-nondirectory build-dir) "elpaca")))
      (let* ((build-el (directory-files build-dir t "\\.el$"))
             (broken-link (seq-some (lambda (f)
                                      (and (file-symlink-p f)
                                           (not (file-exists-p (file-truename f)))))
                                    build-el)))
        (when (or (null build-el) broken-link)
          (ignore-errors (delete-directory build-dir t)))))))

(defvar elpaca-order
  '(elpaca :repo "https://github.com/progfolio/elpaca.git"
           :ref nil
           :depth 1
           :inherit ignore
           :files (:defaults "elpaca-test.el" (:exclude "extensions"))
           :build (:not elpaca-activate))
  "Default Elpaca recipe specification for bootstrapping itself.")

(defvar elpaca-after-init-hook nil
  "Hook run after Elpaca finishes processing package queues.")

(defun emacs/offline-test-p ()
  "Return non-nil when running in offline CI/test mode without cloning packages."
  (let ((flag (getenv "EMACS_OFFLINE_TEST")))
    (and flag (not (string-empty-p flag)) (not (string= flag "0")))))

(defun emacs--normalize-remote-url (url)
  "Normalize git remote URL or owner/repo slug for comparison."
  (let ((s (downcase (string-trim (or url "")))))
    (while (string-suffix-p "/" s)
      (setq s (substring s 0 -1)))
    (when (string-suffix-p ".git" s)
      (setq s (substring s 0 -4)))
    s))

(defun emacs/elpaca-source-remote-matches-p (src-dir recipe)
  "Return non-nil when SRC-DIR origin remote matches RECIPE `:repo'."
  (let* ((raw-repo (plist-get recipe :repo))
         (repo (if (consp raw-repo) (car raw-repo) raw-repo))
         (git-cfg (expand-file-name ".git/config" src-dir)))
    (if (or (not (stringp repo))
            (string-empty-p repo)
            (not (file-exists-p git-cfg)))
        t
      (let ((origin-url nil))
        (with-temp-buffer
          (insert-file-contents git-cfg)
          (goto-char (point-min))
          (when (re-search-forward "^\\[remote \"origin\"\\][ \t]*$" nil t)
            (let ((bound (save-excursion
                           (if (re-search-forward "^\\[" nil t)
                               (match-beginning 0)
                             (point-max)))))
              (when (re-search-forward "^[ \t]*url[ \t]*=[ \t]*\\(.+\\)$" bound t)
                (setq origin-url (match-string 1))))))
        (if (not (and origin-url (not (string-empty-p origin-url))))
            t
          (let ((norm-origin (emacs--normalize-remote-url origin-url))
                (norm-repo (emacs--normalize-remote-url repo)))
            (if (string-match-p "\\`\\(https?://\\|ssh://\\|git@\\)" norm-repo)
                (string= norm-origin norm-repo)
              (or (string-suffix-p (concat "/" norm-repo) norm-origin)
                  (string-suffix-p (concat ":" norm-repo) norm-origin)))))))))

(defun emacs/elpaca-path-in-dir-p (path dir)
  "Return non-nil when PATH resides under DIR across junctions or symlinks."
  (when (and path dir (file-directory-p dir))
    (let* ((expanded (expand-file-name path))
           (cur (if (file-directory-p expanded)
                    expanded
                  (file-name-directory expanded)))
           (depth 0)
           (found nil))
      (while (and cur (< depth 8) (not found))
        (if (file-equal-p cur dir)
            (setq found t)
          (let ((parent (file-name-directory (directory-file-name cur))))
            (setq cur (unless (or (null parent) (string= parent cur)) parent)
                  depth (1+ depth)))))
      found)))

(if (emacs/offline-test-p)
    (progn
      (let ((builds (expand-file-name "var/lib/elpaca/builds" user-emacs-directory)))
        (when (file-directory-p builds)
          (dolist (dir (directory-files builds t "^[^.]"))
            (when (file-directory-p dir)
              (add-to-list 'load-path dir)
              (dolist (auto (directory-files dir t "-autoloads\\.el\\'"))
                (load auto t t))))))
      (require 'use-package)
      (setq use-package-keywords
            (cons :ensure (delq :ensure use-package-keywords)))
      (defun use-package-normalize/:ensure (_name _keyword args)
        "Accept arbitrary `:ensure' recipe forms offline."
        (if args (car args) t))
      (defun use-package-handler/:ensure (name _keyword arg rest state)
        "Skip missing external `:ensure' packages offline while keeping built-ins."
        (if (and arg (not (locate-library (symbol-name name))))
            nil
          (use-package-process-keywords name rest state)))
      (defmacro elpaca (&rest _args)
        "Offline no-op replacement for `elpaca'."
        nil)
      (defmacro elpaca-queue (&rest _args)
        "Offline no-op replacement for `elpaca-queue'."
        nil)
      (defun elpaca-wait (&rest _args)
        "Offline no-op replacement for `elpaca-wait'."
        nil)
      (add-hook 'emacs-startup-hook
                (lambda () (run-hooks 'elpaca-after-init-hook))))

  (let* ((repo  (expand-file-name "elpaca/" elpaca-sources-directory))
         (build (expand-file-name "elpaca/" elpaca-builds-directory))
         (order (cdr elpaca-order))
         (default-directory repo))
    (add-to-list 'load-path repo)
    (when (file-exists-p build)
      (add-to-list 'load-path build))
    (unless (file-exists-p repo)
      (make-directory repo t)
      (when (<= emacs-major-version 28) (require 'subr-x))
      (condition-case-unless-debug err
          (if-let* ((buffer (pop-to-buffer-same-window "*elpaca-bootstrap*"))
                    ((zerop (apply #'call-process `("git" nil ,buffer t "clone"
                                                    ,@(when-let* ((depth (plist-get order :depth)))
                                                        (list (format "--depth=%d" depth) "--no-single-branch"))
                                                    ,(plist-get order :repo) ,repo))))
                    ((zerop (call-process "git" nil buffer t "checkout"
                                          (or (plist-get order :ref) "--"))))
                    (emacs (concat invocation-directory invocation-name))
                    ((zerop (call-process emacs nil buffer nil "-Q" "-L" "." "--batch"
                                          "--eval" "(byte-recompile-directory \".\" 0 'force)")))
                    ((require 'elpaca))
                    ((elpaca-generate-autoloads "elpaca" repo)))
              (progn (message "%s" (buffer-string)) (kill-buffer buffer))
            (error "%s" (with-current-buffer buffer (buffer-string))))
        ((error) (warn "%s" err) (delete-directory repo 'recursive))))
    (unless (require 'elpaca-autoloads nil t)
      (require 'elpaca)
      (elpaca-generate-autoloads "elpaca" repo)
      (let ((load-source-file-function nil)) (load "./elpaca-autoloads"))))

  (require 'elpaca))

(unless (emacs/offline-test-p)
  (with-no-warnings
    (defun emacs/elpaca-verify-build-advice (e)
      "Verify that `elpaca<-build-dir' in E matches `elpaca<-source-dir'."
      (when (and e (elpaca<-builtp e) (not (eq (elpaca<-id e) 'elpaca)))
        (let* ((src-dir (elpaca<-source-dir e))
               (build-dir (elpaca<-build-dir e))
               (valid-src (and src-dir (file-directory-p src-dir)))
               (build-el (and build-dir (file-directory-p build-dir)
                              (directory-files build-dir t "\\.el$")))
               (valid-links (and valid-src build-el
                                 (seq-every-p
                                  (lambda (f)
                                    (if (file-symlink-p f)
                                        (let ((target (file-truename f)))
                                          (and (file-exists-p target)
                                               (emacs/elpaca-path-in-dir-p target src-dir)))
                                      (file-exists-p f)))
                                  build-el))))
          (unless (and valid-src valid-links)
            (when (and build-dir (file-directory-p build-dir))
              (ignore-errors (delete-directory build-dir t)))
            (setf (elpaca<-builtp e) nil
                  (elpaca<-build-steps e) (elpaca-build-steps e)))))
      (when (and e
                 (not (elpaca<-builtp e))
                 (not (eq (elpaca<-id e) 'elpaca)))
        (let ((src-dir (elpaca<-source-dir e))
              (build-dir (elpaca<-build-dir e)))
          (when (and src-dir
                     (file-directory-p src-dir)
                     (not (emacs/elpaca-source-remote-matches-p src-dir (elpaca<-recipe e))))
            (when (and build-dir (file-directory-p build-dir))
              (ignore-errors (delete-directory build-dir t)))
            (ignore-errors (delete-directory src-dir t))
            (setf (elpaca<-builtp e) nil
                  (elpaca<-build-steps e) (elpaca-build-steps e)))))
      e)

    (defun emacs/elpaca-safe-call-advice (orig-fun &rest args)
      "Execute ORIG-FUN with ARGS catching unhandled errors safely."
      (condition-case err
          (apply orig-fun args)
        (error (message "[Elpaca] Ignored error in %S: %S" orig-fun err) nil)))

    (advice-add 'elpaca<-create :filter-return #'emacs/elpaca-verify-build-advice)
    (advice-add 'elpaca--fail :around #'emacs/elpaca-safe-call-advice)
    (advice-add 'elpaca-continue :around #'emacs/elpaca-safe-call-advice)
    (advice-add 'elpaca-process-queues :around #'emacs/elpaca-safe-call-advice))

  (with-eval-after-load 'elpaca-menu-melpa
    (defun elpaca-menu-melpa--clone (path)
      "Clone MELPA recipes repo to PATH."
      (let ((default-directory path))
        (make-directory path t)
        (make-directory (expand-file-name ".git/info/" path) t)
        (message "Downloading MELPA recipes...")
        (let* ((process-environment (append (list (format "GIT_CONFIG_SYSTEM=%s" null-device)
                                                  (format "GIT_CONFIG_GLOBAL=%s" null-device))
                                            process-environment))
               (branch (or (getenv "MELPA_BRANCH") "main"))
               (processes
                (list
                 (elpaca-process-call "git" "init")
                 (elpaca-process-call "git" "config" "core.sparseCheckout" "true")
                 (with-temp-buffer
                   (insert "recipes")
                   (append-to-file (point-min) (point-max)
                                   (expand-file-name ".git/info/sparse-checkout" path)))
                 (elpaca-process-call "git" "remote" "add" "origin" "https://github.com/melpa/melpa.git")
                 (elpaca-process-call "git" "pull" "--depth=1" "origin" branch)
                 (elpaca-process-call "git" "checkout" branch)
                 (elpaca-process-call "git" "branch" "--set-upstream-to" (format "origin/%s" branch) branch)))
               (err (car (cl-remove-if #'zerop (delq nil processes) :key #'car))))
          (when err (error "Unable to clone MELPA: %S" err))
          (message "Downloading MELPA recipes...100%%")))))

  (add-hook 'after-init-hook #'elpaca-process-queues)
  (elpaca `(,@elpaca-order))

  (elpaca elpaca-use-package
          (elpaca-use-package-mode))

  (elpaca-wait))

(provide 'init-packages)
