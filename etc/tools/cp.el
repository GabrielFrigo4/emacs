;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Competitive Programming Runner & Workspace
;; ----------------------------------------------------------------

(defcustom cp/cpp-compiler nil
  "Preferred C++ compiler executable for `cp/compile-and-run'."
  :type '(choice (const :tag "Auto-detect" nil) string)
  :group 'tools)

(defcustom cp/c-compiler nil
  "Preferred C compiler executable for `cp/compile-and-run'."
  :type '(choice (const :tag "Auto-detect" nil) string)
  :group 'tools)

(defun cp--resolve-cpp-compiler ()
  "Return the available C++ compiler executable path or nil."
  (or cp/cpp-compiler
      (executable-find "g++")
      (executable-find "clang++")))

(defun cp--resolve-c-compiler ()
  "Return the available C compiler executable path or nil."
  (or cp/c-compiler
      (executable-find "gcc")
      (executable-find "clang")))

(defun cp--run-command-with-input (cmd args input-file output-buf)
  "Execute CMD with ARGS feeding INPUT-FILE into OUTPUT-BUF and return elapsed ms."
  (let ((start (float-time))
        (exit-code nil))
    (with-current-buffer output-buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "$ %s%s%s\n\n"
                        cmd
                        (if args (concat " " (mapconcat #'identity args " ")) "")
                        (if input-file (format " < %s" (file-name-nondirectory input-file)) "")))
        (setq exit-code
              (apply #'call-process cmd input-file output-buf nil args))
        (let ((elapsed-ms (* 1000.0 (- (float-time) start))))
          (goto-char (point-max))
          (insert (format "\n\n[exit: %s | %.2f ms]\n" exit-code elapsed-ms)))))
    exit-code))

(defun cp/compile-and-run ()
  "Compile and execute current competitive programming source feeding `in.txt'."
  (interactive)
  (unless buffer-file-name
    (user-error "Buffer has no associated file"))
  (save-buffer)
  (let* ((src (expand-file-name buffer-file-name))
         (dir (file-name-directory src))
         (ext (downcase (or (file-name-extension src) "")))
         (exe (expand-file-name
               (concat (file-name-base src)
                       (if (eq system-type 'windows-nt) ".exe" ".out"))
               temporary-file-directory))
         (in-path (expand-file-name "in.txt" dir))
         (input-file (when (file-exists-p in-path) in-path))
         (out-buf (get-buffer-create "*cp-output*"))
         (default-directory dir))
    (pcase ext
      ((or "cpp" "cc" "cxx")
       (let ((cxx (cp--resolve-cpp-compiler)))
         (unless cxx (user-error "No C++ compiler (g++/clang++) found in PATH"))
         (let* ((flags (append '("-std=c++23" "-O2" "-Wall" "-Wextra")
                               (unless (eq system-type 'windows-nt)
                                 '("-fsanitize=address,undefined"))
                               (list src "-o" exe)))
                (compile-exit (with-current-buffer out-buf
                                (let ((inhibit-read-only t))
                                  (erase-buffer)
                                  (apply #'call-process cxx nil out-buf nil flags)))))
           (if (zerop compile-exit)
               (cp--run-command-with-input exe nil input-file out-buf)
             (with-current-buffer out-buf
               (goto-char (point-max))
               (insert (format "\n[compile failed with exit %s]\n" compile-exit)))))))
      ("c"
       (let ((cc (cp--resolve-c-compiler)))
         (unless cc (user-error "No C compiler (gcc/clang) found in PATH"))
         (let* ((flags (append '("-std=c23" "-O2" "-Wall" "-Wextra")
                               (unless (eq system-type 'windows-nt)
                                 '("-fsanitize=address,undefined"))
                               (list src "-o" exe)))
                (compile-exit (with-current-buffer out-buf
                                (let ((inhibit-read-only t))
                                  (erase-buffer)
                                  (apply #'call-process cc nil out-buf nil flags)))))
           (if (zerop compile-exit)
               (cp--run-command-with-input exe nil input-file out-buf)
             (with-current-buffer out-buf
               (goto-char (point-max))
               (insert (format "\n[compile failed with exit %s]\n" compile-exit)))))))
      ("py"
       (let ((py (or (executable-find "python3") (executable-find "python"))))
         (unless py (user-error "No Python interpreter found in PATH"))
         (cp--run-command-with-input py (list src) input-file out-buf)))
      ("lua"
       (let ((lua-bin (or (executable-find "luajit") (executable-find "lua"))))
         (unless lua-bin (user-error "No Lua interpreter found in PATH"))
         (cp--run-command-with-input lua-bin (list src) input-file out-buf)))
      (_
       (user-error "Unsupported competitive programming extension: .%s" ext)))
    (display-buffer out-buf '((display-buffer-reuse-window display-buffer-below-selected)
                              (window-height . 0.3)))))

(defalias 'cp/run #'cp/compile-and-run)

(defun cp/workspace ()
  "Configure a 3-pane competitive programming layout for source, `in.txt', and output."
  (interactive)
  (let* ((src-win (selected-window))
         (dir (if buffer-file-name (file-name-directory buffer-file-name) default-directory))
         (in-file (expand-file-name "in.txt" dir))
         (out-buf (get-buffer-create "*cp-output*")))
    (delete-other-windows src-win)
    (let* ((right-win (split-window-right))
           (bottom-win (with-selected-window right-win
                         (split-window-below))))
      (with-selected-window right-win
        (find-file in-file))
      (set-window-buffer bottom-win out-buf)
      (select-window src-win))))

(defun cp/resolve-templates-dirs ()
  "Discover external competitive programming repositories without bundling bloat."
  (let* ((home (expand-file-name "~/"))
         (xdg-docs (or (getenv "XDG_DOCUMENTS_DIR")
                       (seq-find #'file-directory-p
                                 (list (expand-file-name "Documentos" home)
                                       (expand-file-name "Documents" home)))))
         (candidates
          (delq nil
                (list (getenv "CP_TEMPLATES_DIR")
                      (when xdg-docs (expand-file-name "Training/Algorithms" xdg-docs))
                      (when xdg-docs (expand-file-name "Training/Marathon" xdg-docs))
                      (expand-file-name "Documentos/Training/Algorithms" home)
                      (expand-file-name "Documentos/Training/Marathon" home)
                      (expand-file-name "Documents/Training/Algorithms" home)
                      (expand-file-name "Documents/Training/Marathon" home)))))
    (delete-dups (seq-filter #'file-directory-p candidates))))

(defun cp/new-problem (name &optional lang)
  "Create problem source NAME in LANG (default `cpp') and open `cp/workspace'."
  (interactive
   (list (read-string "Problema (ex: a, solve): " "a")
         (when current-prefix-arg
           (completing-read "Linguagem: " '("cpp" "c" "py" "lua") nil t nil nil "cpp"))))
  (let* ((ext (or lang "cpp"))
         (clean-name (if (string-match-p "\\." name) name (format "%s.%s" name ext)))
         (target (expand-file-name clean-name default-directory)))
    (find-file target)
    (when (and (zerop (buffer-size))
               (member (downcase (or (file-name-extension target) "")) '("cpp" "cc" "cxx")))
      (insert "#include <bits/stdc++.h>\nusing namespace std;\n\nint main() {\n    ios::sync_with_stdio(false);\n    cin.tie(nullptr);\n\n    return 0;\n}\n"))
    (cp/workspace)))

(defun cp/insert-snippet ()
  "Insert a snippet dynamically discovered from external training repositories."
  (interactive)
  (let* ((dirs (cp/resolve-templates-dirs))
         (files (apply #'append
                       (mapcar (lambda (d)
                                 (directory-files-recursively d "\\.\\(cpp\\|hpp\\|h\\)\\'"))
                               dirs))))
    (if (null files)
        (message "Nenhum repositório externo de treino encontrado em $CP_TEMPLATES_DIR ou Training/.")
      (let* ((pairs (mapcar (lambda (f) (cons (file-name-nondirectory f) f)) files))
             (choice (completing-read "Inserir snippet CP: " (mapcar #'car pairs) nil t))
             (path (cdr (assoc choice pairs))))
        (when (and path (file-readable-p path))
          (insert-file-contents path))))))

(when (bound-and-true-p cp/enable)
  (global-set-key (kbd "<f9>") #'cp/compile-and-run)
  (global-set-key (kbd "C-c C-p r") #'cp/compile-and-run)
  (global-set-key (kbd "C-c C-p w") #'cp/workspace)
  (global-set-key (kbd "C-c C-p n") #'cp/new-problem)
  (global-set-key (kbd "C-c C-p i") #'cp/insert-snippet))

(provide 'feature-cp)
