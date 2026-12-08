;;; -*- lexical-binding: t -*-
;;; ----------------------------------------------------------------
;;; Test: Obsolete Warning Filter Verification
;;; ----------------------------------------------------------------

(require 'ert)
(require 'bytecomp)
(require 'macroexp)
(require 'warnings)

;;; ================================
;;; HARNESS & CAPTURE UTILITIES
;;; ================================

(defvar test/captured-messages nil
  "List of formatted messages captured during test execution.")

(defun test/capture-message (orig-fn &rest args)
  "Capture message into `test/captured-messages' and delegate to ORIG-FN."
  (when (car args)
    (push (apply #'format-message (car args) (cdr args)) test/captured-messages))
  (apply orig-fn args))

(unless (get 'when-let 'byte-obsolete-info)
  (make-obsolete 'when-let "use `when-let*' or `and-let*' instead." "31.1"))

;;; ================================
;;; SUITE EXECUTION
;;; ================================

(defun test/run-obsolete-filter-suite ()
  "Execute verification tests for selective obsolescence warning filtering."
  (advice-add 'message :around #'test/capture-message)
  (unwind-protect
      (let* ((temp-dir (make-temp-file "emacs-test-filter-" t))
             (mock-dir (expand-file-name "var/lib/elpaca/builds/mock" temp-dir))
             (user-dir (expand-file-name "etc/editor" temp-dir))
             (mock-file (expand-file-name "mock.el" mock-dir))
             (user-file (expand-file-name "my-config.el" user-dir)))
        (unwind-protect
            (progn
              (make-directory mock-dir t)
              (make-directory user-dir t)
              (with-temp-file mock-file
                (insert ";;; -*- lexical-binding: t -*-\n(defun mock-fun () (when-let ((x 1)) x))\n"))
              (with-temp-file user-file
                (insert ";;; -*- lexical-binding: t -*-\n(defun user-fun () (when-let ((x 1)) x))\n"))

              (setq test/captured-messages nil)
              (let ((user-emacs-directory (file-name-as-directory temp-dir)))
                (load mock-file nil t))
              (when (seq-filter (lambda (m) (string-match-p "Warning" m)) test/captured-messages)
                (error "Obsolescence warning was improperly emitted for external mock package"))

              (setq test/captured-messages nil)
              (let ((user-emacs-directory (file-name-as-directory temp-dir)))
                (load user-file nil t))
              (unless (seq-filter (lambda (m) (string-match-p "Warning" m)) test/captured-messages)
                (error "Obsolescence warning was improperly silenced for authorial user config"))

              (let ((user-emacs-directory (file-name-as-directory temp-dir)))
                (setq test/captured-messages nil)
                (let ((load-file-name mock-file))
                  (display-warning '(obsolete) "mock-pkg display-warning obsolete")
                  (lwarn '(obsolete) :warning "mock-pkg lwarn obsolete"))
                (when (seq-filter (lambda (m) (string-match-p "mock-pkg" m)) test/captured-messages)
                  (error "display-warning/lwarn not silenced for external package"))

                (setq test/captured-messages nil)
                (let ((load-file-name user-file))
                  (display-warning '(obsolete) "user-config display-warning obsolete")
                  (lwarn '(obsolete) :warning "user-config lwarn obsolete"))
                (unless (= (length (seq-filter (lambda (m) (string-match-p "user-config" m)) test/captured-messages)) 2)
                  (error "display-warning/lwarn improperly silenced for user config"))

                (setq test/captured-messages nil)
                (let ((byte-compile-current-file mock-file))
                  (byte-compile-warn-obsolete 'when-let "macro"))
                (when (seq-filter (lambda (m) (string-match-p "when-let" m)) test/captured-messages)
                  (error "byte-compile-warn-obsolete not silenced for external package"))

                (setq test/captured-messages nil)
                (let ((byte-compile-current-file user-file))
                  (byte-compile-warn-obsolete 'when-let "macro"))
                (unless (seq-filter (lambda (m) (string-match-p "when-let" m)) test/captured-messages)
                  (error "byte-compile-warn-obsolete improperly silenced for user config"))

                (setq test/captured-messages nil)
                (display-warning '(files) "Missing ‘lexical-binding’ cookie in \"/usr/share/emacs/site-lisp/site-start.d/cmake-init.el\".")
                (when (seq-filter (lambda (m) (string-match-p "cmake-init" m)) test/captured-messages)
                  (error "site-start.d lexical-binding warning was not filtered"))

                (setq test/captured-messages nil)
                (let ((load-file-name "/usr/share/emacs/site-lisp/site-start.d/asy-init.el"))
                  (lwarn '(files) :warning "Missing 'lexical-binding' cookie in %s" load-file-name))
                (when (seq-filter (lambda (m) (string-match-p "asy-init" m)) test/captured-messages)
                  (error "lwarn site-start.d warning was not filtered"))

                (setq test/captured-messages nil)
                (display-warning '(native-compiler) "typescript-mode.el:2021:5: Warning: the function 'flyspell-generic-progmode-verify' is not known to be defined.")
                (when (seq-filter (lambda (m) (string-match-p "typescript-mode" m)) test/captured-messages)
                  (error "External native-compiler warning was not filtered"))

                (setq test/captured-messages nil)
                (display-warning '(native-compiler) "my-config.el:10:1: Warning: sample authorial warning")
                (unless (seq-filter (lambda (m) (string-match-p "my-config" m)) test/captured-messages)
                  (error "Authorial native-compiler warning was improperly filtered"))

                (unwind-protect
                    (progn
                      (with-current-buffer (get-buffer-create "*Warnings*")
                        (let ((inhibit-read-only t))
                          (erase-buffer)
                          (insert " ■  Warning (files): Missing ‘lexical-binding’ cookie in \"/usr/share/emacs/site-lisp/site-start.d/asy-init.el\".\nYou can add one with ‘M-x elisp-enable-lexical-binding RET’.\nSee ‘(elisp)Selecting Lisp Dialect’ and ‘(elisp)Converting to Lexical Binding’\nfor more information.\n ■  Warning (files): Missing ‘lexical-binding’ cookie in \"/usr/share/emacs/site-lisp/site-start.d/cmake-init.el\".\nYou can add one with ‘M-x elisp-enable-lexical-binding RET’.\nfor more information.\n")))
                      (emacs/prune-preinit-external-warnings)
                      (when (get-buffer "*Warnings*")
                        (error "Pre-init external site-start.d warnings buffer was not pruned"))

                      (with-current-buffer (get-buffer-create "*Warnings*")
                        (let ((inhibit-read-only t))
                          (erase-buffer)
                          (insert " ■  Warning (files): Missing ‘lexical-binding’ cookie in \"/usr/share/emacs/site-lisp/site-start.d/asy-init.el\".\nDetails line.\n ■  Warning (init): Sample authorial warning\n")))
                      (emacs/prune-preinit-external-warnings)
                      (unless (get-buffer "*Warnings*")
                        (error "Mixed *Warnings* buffer was improperly deleted"))
                      (with-current-buffer "*Warnings*"
                        (when (string-match-p "asy-init" (buffer-string))
                          (error "External site-start.d warning survived mixed prune"))
                        (unless (string-match-p "Sample authorial warning" (buffer-string))
                          (error "Authorial warning was removed during mixed prune"))))
                  (when-let* ((wbuf (get-buffer "*Warnings*")))
                    (let ((kill-buffer-query-functions nil))
                      (kill-buffer wbuf))))))
          (delete-directory temp-dir t)))
    (advice-remove 'message #'test/capture-message)))

(ert-deftest test-obsolete-filter/suite ()
  "Verify selective obsolescence, site-start.d, and native-compiler warning filtering."
  (test/run-obsolete-filter-suite))

(when (and noninteractive (not (bound-and-true-p test-runner/active)))
  (ert-run-tests-batch-and-exit "^test-obsolete-filter/"))
