;;; test-modules-coverage.el --- Module, hook invariant, and launcher tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)

(declare-function system-is-unix-p "lib/core")
(declare-function system-is-bsd-p "lib/core")
(declare-function treesit/get-mode "lib/core")
(declare-function settings/patch-xterm-mouse-seq "etc/init/settings")
(declare-function ewm-available-p "etc/apps/ewm")
(declare-function auto-scroll-bar "etc/editor/scroll")
(declare-function auto-scroll-bar-schedule "etc/editor/scroll")
(declare-function typography/init "etc/init/typography")
(declare-function interface/ensure-dark-background "etc/init/interface")
(declare-function shell--w32-unwrap-cmd-exe "etc/tools/shell")
(declare-function shell--ps-quote-arg "etc/tools/shell")
(declare-function shell--w32-batch-shim-p "etc/tools/shell")
(declare-function shell/resolve-antigravity-ide "etc/tools/shell")
(declare-function shell--agy-command "etc/tools/shell")
(declare-function shell/open-antigravity "etc/tools/shell")
(declare-function emacs--w32-unwrap-shim "etc/apps/apps")
(declare-function emacs/spawn-desktop-app "etc/apps/apps")
(declare-function emacs/open-terminal "etc/apps/apps")
(declare-function github/fetch-latest-release-data "etc/tools/github")
(declare-function aweshell--ps-map-flag "usr/local/aweshell/aweshell")
(declare-function aweshell--ps-quote "usr/local/aweshell/aweshell")
(declare-function aweshell/theme--run-process "usr/local/aweshell/aweshell-theme")
(declare-function aweshell/theme--tty-shell-label "usr/local/aweshell/aweshell-theme")

(defun test-cov--lambda-calls-p (form target-sym)
  "Return non-nil if quoted lambda or list FORM references TARGET-SYM as call."
  (cond
   ((atom form) nil)
   ((eq (car form) target-sym) t)
   (t (or (test-cov--lambda-calls-p (car form) target-sym)
          (test-cov--lambda-calls-p (cdr form) target-sym)))))

(ert-deftest test-coverage/frame-hooks-harfbuzz-safety ()
  "Ensure frame/window resize hooks do not call `window-text-pixel-size' without `with-selected-frame'."
  (dolist (hook-sym '(after-make-frame-functions
                      window-size-change-functions
                      window-configuration-change-hook))
    (dolist (fn (and (boundp hook-sym) (symbol-value hook-sym)))
      (when (and (symbolp fn) (fboundp fn))
        (let ((def (symbol-function fn)))
          (when (and (consp def)
                     (test-cov--lambda-calls-p def 'window-text-pixel-size))
            (should (test-cov--lambda-calls-p def 'with-selected-frame)))))))
  (let ((init-file (expand-file-name
                    "etc/editor/scroll.el"
                    (file-name-directory (directory-file-name (file-name-directory (or load-file-name buffer-file-name)))))))
    (when (file-exists-p init-file)
      (with-temp-buffer
        (insert-file-contents init-file)
        (should (string-match-p "with-selected-frame" (buffer-string))))))
  (should-not (memq #'auto-scroll-bar after-make-frame-functions))
  (with-temp-buffer
    (should-not (auto-scroll-bar (selected-frame)))))

(ert-deftest test-coverage/w32-launchers-and-shims ()
  "Verify Windows shim unwrapping, PowerShell quoting, and zero-console launching."
  (should (string= (shell--ps-quote-arg "it's ok") "'it''s ok'"))
  (should (shell--w32-batch-shim-p "C:/bin/antigravity-ide.cmd"))
  (should (shell--w32-batch-shim-p "script.BAT"))
  (should-not (shell--w32-batch-shim-p "C:/Program Files/Antigravity IDE.exe"))
  (let* ((tmp (make-temp-file "emacs-w32-shim-" t))
         (bin-dir (expand-file-name "bin" tmp))
         (cmd-path (expand-file-name "antigravity-ide.cmd" bin-dir))
         (exe-path (expand-file-name "Antigravity IDE.exe" tmp)))
    (unwind-protect
        (progn
          (make-directory bin-dir t)
          (with-temp-file cmd-path (insert "@echo off\n"))
          (with-temp-file exe-path (insert "MZ"))
          (let ((exe-true (downcase (file-truename exe-path))))
            (cl-letf (((symbol-function 'file-executable-p)
                       (lambda (p) (string= (downcase (expand-file-name p))
                                            (downcase (expand-file-name exe-path)))))
                      ((symbol-function 'w32-long-file-name) #'identity))
              (let ((res-shell (let ((system-type 'windows-nt))
                                 (shell--w32-unwrap-cmd-exe cmd-path)))
                    (res-emacs (let ((system-type 'windows-nt))
                                 (emacs--w32-unwrap-shim cmd-path))))
                (should (string= (downcase (file-truename res-shell)) exe-true))
                (should (string= (downcase (file-truename res-emacs)) exe-true))))))
      (ignore-errors (delete-directory tmp t))))
  (let ((system-type 'windows-nt)
        (agy-exe "C:/Local/Programs/Antigravity IDE/Antigravity IDE.exe"))
    (cl-letf (((symbol-function 'shell--resolve-agy-bin) (lambda () agy-exe))
              ((symbol-function 'convert-standard-filename)
               (lambda (p) (replace-regexp-in-string "/" "\\" p t t))))
      (let ((cmd (shell--agy-command "-c" "two words")))
        (should (string-prefix-p "& '" cmd))
        (should (string-match-p "'-c'" cmd))
        (should (string-match-p "'two words'" cmd)))))
  (let ((system-type 'windows-nt)
        (launched nil))
    (cl-letf (((symbol-function 'shell/resolve-antigravity-ide) (lambda () "C:/App/Antigravity IDE.exe"))
              ((symbol-function 'convert-standard-filename)
               (lambda (p) (replace-regexp-in-string "/" "\\" p t t)))
              ((symbol-function 'shell--w32-launch)
               (lambda (prog &optional args dir)
                 (setq launched (list prog args dir))
                 t)))
      (shell/open-antigravity nil "C:/Work")
      (should (string= (car launched) "C:/App/Antigravity IDE.exe"))
      (should (string= (replace-regexp-in-string "\\\\" "/" (car (cadr launched)))
                       (expand-file-name "C:/Work"))))
    (setq launched nil)
    (cl-letf (((symbol-function 'emacs/resolve-desktop-app) (lambda (&rest _) '("C:/App/foo.exe")))
              ((symbol-function 'shell--w32-launch)
               (lambda (prog &optional args _dir)
                 (setq launched (list prog args))
                 t)))
      (emacs/spawn-desktop-app "Foo" '("foo") "--flag")
      (should (equal launched '("C:/App/foo.exe" ("--flag")))))
    (setq launched nil)
    (cl-letf (((symbol-function 'shell/open-windows-terminal)
               (lambda (&optional dir _cmd) (setq launched (list :wt dir)) t)))
      (emacs/open-terminal "C:/Dir")
      (should (equal launched (list :wt (expand-file-name "C:/Dir")))))))

(ert-deftest test-coverage/aweshell-and-theme ()
  "Verify `aweshell' cross-platform helpers and `aweshell-theme' process safety."
  (when (require 'aweshell nil t)
    (should (string= (aweshell--ps-map-flag "-s") "-Status"))
    (should (string= (aweshell--ps-map-flag "-n") "-DryRun"))
    (should (string= (aweshell--ps-map-flag "-h") "-Help"))
    (should (string= (aweshell--ps-map-flag "-d") "-Doctor"))
    (should (string= (aweshell--ps-map-flag "-f") "-Force"))
    (should (string= (aweshell--ps-map-flag "-q") "-Quiet"))
    (should (string= (aweshell--ps-map-flag "--no-config") "-NoConfig"))
    (should (string= (aweshell--ps-quote "a'b") "'a''b'"))
    (dolist (fn '(eshell/upwsl eshell/upget eshell/upscp eshell/upcho eshell/upwin
                               eshell/vault-lock eshell/vault-unlock eshell/hist eshell/hg eshell/upman))
      (should (fboundp fn))))
  (when (require 'aweshell-theme nil t)
    (should-not (string= (face-attribute 'aweshell/theme-delimiter-face :foreground nil t) "black"))
    (let ((process-environment (cons "MSYSTEM=UCRT64" process-environment)))
      (should (string= (aweshell/theme--tty-shell-label) "UCRT64/aweshell")))
    (let ((process-environment (cons "MSYSTEM=" process-environment)))
      (should (string= (aweshell/theme--tty-shell-label) "aweshell")))
    (let ((called-prog nil)
          (called-args nil))
      (cl-letf (((symbol-function 'executable-find) (lambda (p &rest _) p))
                ((symbol-function 'call-process)
                 (lambda (prog _in dest _disp &rest args)
                   (setq called-prog prog
                         called-args args)
                   (let ((out-buf (if (listp dest) (car dest) dest)))
                     (cond
                      ((eq out-buf t) (insert "output-ok\n"))
                      ((bufferp out-buf)
                       (with-current-buffer out-buf (insert "output-ok\n")))))
                   0)))
        (should (string= (aweshell/theme--run-process "git" "status" "-uno") "output-ok"))
        (should (string= called-prog "git"))
        (should (member "-uno" called-args))))))

(ert-deftest test-coverage/core-settings-exwm-github-ewm ()
  "Verify core predicates, settings helper, EXWM clipboard binding, GitHub error signaling, and EWM."
  (let ((system-type 'gnu/linux))
    (should (system-is-unix-p))
    (should-not (system-is-bsd-p)))
  (let ((system-type 'berkeley-unix))
    (should (system-is-unix-p))
    (should (system-is-bsd-p)))
  (should (symbolp (treesit/get-mode 'python-mode)))
  (when (fboundp 'settings/patch-xterm-mouse-seq)
    (should (stringp (settings/patch-xterm-mouse-seq "\e[?1000h"))))
  (when (fboundp 'ewm-available-p)
    (let ((system-type 'windows-nt))
      (should-not (ewm-available-p))))
  (when (fboundp 'github/fetch-latest-release-data)
    (should-not (github/fetch-latest-release-data "invalid-no-slash")))
  (let ((exwm-file (expand-file-name
                    "etc/apps/exwm.el"
                    (file-name-directory (directory-file-name (file-name-directory (or load-file-name buffer-file-name)))))))
    (when (file-exists-p exwm-file)
      (with-temp-buffer
        (insert-file-contents exwm-file)
        (should (string-match-p "interprogram-paste-function" (buffer-string)))))))

(defun test-cov--tree-has-call-p (form fn &optional arg-pred)
  "Return non-nil when FORM contains a call `(FN ...)' matching ARG-PRED."
  (when (consp form)
    (cond
     ((and (eq (car form) fn)
           (or (null arg-pred) (funcall arg-pred (cdr form))))
      t)
     ((memq (car form) '(quote defmacro)) nil)
     (t (or (test-cov--tree-has-call-p (car form) fn arg-pred)
            (test-cov--tree-has-call-p (cdr form) fn arg-pred))))))

(ert-deftest test-coverage/elpaca-bootstrap-macro-order ()
  "Ensure `packages.el' separates `(require 'elpaca)' and `(elpaca ...)' top-level forms."
  (let* ((root (file-name-directory (directory-file-name (file-name-directory (or load-file-name buffer-file-name)))))
         (pkg-file (expand-file-name "etc/init/packages.el" root))
         (forms nil))
    (should (file-exists-p pkg-file))
    (with-temp-buffer
      (insert-file-contents pkg-file)
      (goto-char (point-min))
      (condition-case nil
          (while t
            (push (read (current-buffer)) forms))
        (end-of-file nil)))
    (setq forms (nreverse forms))
    (dolist (top forms)
      (let ((has-req (test-cov--tree-has-call-p
                      top 'require (lambda (args) (equal args '('elpaca)))))
            (has-macro (or (test-cov--tree-has-call-p top 'elpaca)
                           (test-cov--tree-has-call-p top 'setf))))
        (should-not (and has-req has-macro))))
    (should (seq-some
             (lambda (top)
               (test-cov--tree-has-call-p
                top 'elpaca
                (lambda (args)
                  (and (consp args)
                       (not (eq (car args) 'elpaca-order))
                       (test-cov--tree-has-call-p (car args) 'elpaca-order)
                       t))))
             forms))))

(ert-deftest test-coverage/elpaca-source-remote-matches ()
  "Verify `emacs/elpaca-source-remote-matches-p' detects stale origin remotes."
  (let* ((tmp (make-temp-file "emacs-remote-test-" t))
         (git-dir (expand-file-name ".git" tmp))
         (git-cfg (expand-file-name "config" git-dir)))
    (unwind-protect
        (progn
          (make-directory git-dir t)
          (with-temp-file git-cfg
            (insert "[core]\n\trepositoryformatversion = 0\n"
                    "[remote \"origin\"]\n\turl = https://github.com/emacs-compat/compat\n"
                    "[branch \"main\"]\n\tremote = origin\n"))
          (should (emacs/elpaca-source-remote-matches-p tmp '(:repo "emacs-compat/compat")))
          (should-not (emacs/elpaca-source-remote-matches-p tmp '(:repo "emacsmirror/compat")))
          (should-not (emacs/elpaca-source-remote-matches-p
                       tmp '(:repo ("https://git.savannah.gnu.org/git/auctex.git" . "auctex"))))
          (should (emacs/elpaca-source-remote-matches-p tmp '(:repo nil)))
          (with-temp-file git-cfg
            (insert "[remote \"origin\"]\n\turl = https://git.savannah.gnu.org/git/auctex.git\n"))
          (should (emacs/elpaca-source-remote-matches-p
                   tmp '(:repo ("https://git.savannah.gnu.org/git/auctex.git" . "auctex"))))
          (let ((sub-file (expand-file-name "sub/foo.el" git-dir)))
            (make-directory (file-name-directory sub-file) t)
            (with-temp-file sub-file (insert ";; ok\n"))
            (should (emacs/elpaca-path-in-dir-p sub-file tmp))
            (should-not (emacs/elpaca-path-in-dir-p sub-file (expand-file-name "sub" tmp) ))
            (should-not (emacs/elpaca-path-in-dir-p "/nonexistent/outside.el" tmp))))
      (ignore-errors (delete-directory tmp t)))))

(when (and noninteractive (not (bound-and-true-p test-runner/active)))
  (ert-run-tests-batch-and-exit "^test-coverage/"))
