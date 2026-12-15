;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Module: Emacs Ai Feature
;; ----------------------------------------------------------------

(use-package llm
  :if ia/enable
  :ensure (:type git :host github :repo "emacsmirror/llm" :branch "master")
  :defer t
  :config
  (setq-default llm-openai-api-key
                (or (getenv "OPENAI_API_KEY")
                    (auth-source-pick-first-password :host "api.openai.com")))
  (setq-default llm-deepseek-api-key
                (or (getenv "DEEPSEEK_API_KEY")
                    (auth-source-pick-first-password :host "api.deepseek.com")))
  (setq-default llm-google-api-key
                (or (getenv "GEMINI_API_KEY")
                    (auth-source-pick-first-password :host "generativelanguage.googleapis.com")))
  (setq-default llm-anthropic-api-key
                (or (getenv "ANTHROPIC_API_KEY")
                    (auth-source-pick-first-password :host "api.anthropic.com")))
  (setq-default llm-google-model "gemini-2.5-flash"))

(defvar gptel-models-list
  '("gemma4:e2b"
    "gemma4:e4b")
  "Models available for selection in GPTEL.")

(defvar gptel-think-p nil
  "When non-nil, keep thinking active in Ollama request payload (:think true).
When nil (default), natively skip thinking (:think false) and suppress tags.")

(defun gptel-toggle-think ()
  "Toggle native reasoning/thinking mode in Ollama and GPTEL."
  (interactive)
  (setq gptel-think-p (not gptel-think-p))
  (when (and (boundp 'ollama-backend)
             (fboundp 'gptel-backend-request-params))
    (setf (gptel-backend-request-params ollama-backend)
          (plist-put (copy-sequence (gptel-backend-request-params ollama-backend))
                     :think (if gptel-think-p t :json-false))))
  (message "Modo Think (Ollama nativo): %s"
           (if gptel-think-p "ATIVADO (pensamento ativo no modelo)" "DESATIVADO (pensamento desativado/ignorado no modelo)")))

(defun gptel--filter-think (text)
  "Filter out <think>...</think> blocks from TEXT if `gptel-think-p' is nil."
  (if (or gptel-think-p (null text))
      text
    (let ((clean (replace-regexp-in-string "<think>\\([[:ascii:][:nonascii:]]*?\\)</think>[\r\n]*" "" text)))
      (replace-regexp-in-string "</?think>[\r\n]*" "" clean))))

(defun gptel-select-model ()
  "Interactively select the model to use with GPTEL."
  (interactive)
  (let ((selected (completing-read
                   "Select model: "
                   gptel-models-list nil t nil nil
                   (if (boundp 'gptel-model) (symbol-name gptel-model) ""))))
    (unless (string-empty-p selected)
      (setq gptel-model (intern selected))
      (message "gptel-model: %s" gptel-model))))

(defun gptel/send-safe (&optional arg)
  "Send prompt to GPTEL with offline guard for local Ollama backend.
With prefix ARG (C-u C-c RET), open `gptel-menu'."
  (interactive "P")
  (if arg
      (call-interactively #'gptel-menu)
    (if (and (boundp 'ollama-backend)
             (boundp 'gptel-backend)
             (eq gptel-backend ollama-backend)
             (not (ollama-detect-p)))
        (message "[AVISO] Daemon Ollama offline em localhost:11434. Inicie o servico ou troque de modelo (C-c M).")
      (if (fboundp 'gptel-send)
          (call-interactively #'gptel-send)
        (message "[AVISO] gptel nao esta carregado.")))))

(use-package gptel
  :if ia/enable
  :ensure (:type git :host github :repo "emacsmirror/gptel" :branch "master")
  :defer t
  :bind
  (("C-c G"   . gptel)
   ("C-c M-g" . gptel)
   ("C-c RET" . gptel/send-safe)
   ("C-c R"   . gptel-rewrite)
   ("C-c +"   . gptel-add)
   ("C-c ?"   . gptel-menu)
   ("C-c M"   . gptel-select-model)
   ("C-c M-m" . gptel-select-model)
   ("C-c T"   . gptel-toggle-think))
  :config
  (add-hook 'gptel-response-filter-functions #'gptel--filter-think)
  (add-hook 'gptel-post-response-functions
            (lambda (beg end)
              (unless gptel-think-p
                (save-excursion
                  (goto-char beg)
                  (while (re-search-forward "<think>\\([[:ascii:][:nonascii:]]*?\\)</think>[\r\n]*" end t)
                    (replace-match ""))))))

  (setq-default chatgpt-backend
                (gptel-make-openai "ChatGPT"  :stream t :key llm-openai-api-key))
  (setq-default deepseek-backend
                (gptel-make-deepseek "DeepSeek" :stream t :key llm-deepseek-api-key))
  (setq-default gemini-backend
                (gptel-make-gemini "Gemini"   :stream t :key llm-google-api-key))
  (setq-default claude-backend
                (gptel-make-anthropic "Claude" :stream t :key llm-anthropic-api-key))

  (setq-default ollama-backend
                (gptel-make-ollama "Ollama"
                                   :host "localhost:11434"
                                   :stream t
                                   :models '(gemma4:e2b
                                             gemma4:e4b)
                                   :request-params '(:think :json-false)))

  (setq-default gptel-directives
                '((default  . "Você é um assistente técnico conciso e preciso integrado ao GNU Emacs. Forneça respostas diretas e objetivas, sem explicações desnecessárias.")
                  (code     . "Você é um engenheiro de software experiente com foco em UNIX, POSIX, C, Rust e Elisp. Escreva código limpo, performático, seguro e sem código de transição.")
                  (org      . "Você é um assistente especializado em Org-mode, estruturação de notas técnicas, planejamento e documentação em prosa clara.")
                  (cp-coach . "Você é um treinador de programação competitiva (ICPC/Codeforces). Ajude com análise assintótica, invariantes e casos de borda antes de escrever código C++23.")
                  (gamedev  . "Você é um especialista em arquitetura de jogos e engines leves em C, Lua e Raylib/SDL. Foque em game loops determinísticos, memória e tooling simples.")
                  (concise  . "Forneça exclusivamente a resposta ou comando solicitado, com zero texto introdutório ou conclusivo.")))

  (setq-default gptel-system-prompt
                (alist-get 'default gptel-directives))

  (setq-default gptel-model   'gemma4:e2b)
  (setq-default gptel-backend ollama-backend))

(use-package ellama
  :if ia/enable
  :ensure (:type git :host github :repo "emacsmirror/ellama" :branch "master")
  :defer t
  :bind-keymap ("C-c A" . ellama-command-map)
  :init
  (setopt ellama-language "Portuguese")
  (setopt ellama-auto-scroll t)
  :config
  (require 'llm-openai)
  (setopt ellama-provider
          (make-llm-openai-compatible
           :url "https://generativelanguage.googleapis.com/v1beta/openai/"
           :key (or (getenv "GEMINI_API_KEY")
                    (auth-source-pick-first-password
                     :host "generativelanguage.googleapis.com"))
           :chat-model "gemini-2.5-flash")))

(use-package org-ai
  :if ia/enable
  :ensure (:type git :host github :repo "emacsmirror/org-ai" :branch "master")
  :after (org llm)
  :hook (org-mode . org-ai-mode)
  :config
  (setq-default org-ai-default-chat-system-prompt
                "Act like a wizard that can only generate raw text. Your response should not contain any Markdown formatting or <think> tags. Provide direct plain text without internal thinking.")
  (setq-default org-ai-default-inject-sys-prompt-for-all-messages t)
  (setq-default org-ai-default-chat-model "gemma4:e2b")
  (unless (getenv "OPENAI_API_KEY")
    (setq-default org-ai-openai-api-token "ollama")
    (setq-default org-ai-openai-chat-endpoint "http://localhost:11434/v1/chat/completions")))

(use-package minuet
  :if minuet/enable
  :ensure (:type git :host github :repo "emacsmirror/minuet" :branch "master")
  :defer t
  :bind
  (("M-TAB" . minuet-complete-with-minibuffer)
   ("M-i"   . minuet-show-suggestion)
   :map minuet-active-mode-map
   ("M-i" . minuet-accept-suggestion)
   ("M-n" . minuet-next-suggestion)
   ("M-p" . minuet-previous-suggestion))
  :config
  (setopt minuet-provider 'gemini)
  (setopt minuet-gemini-model "gemini-2.5-flash")
  (setopt minuet-gemini-api-key
          (or (getenv "GEMINI_API_KEY")
              (auth-source-pick-first-password
               :host "generativelanguage.googleapis.com"))))

(defun ai/select-gptel-backend ()
  "Switch active `gptel' backend across Ollama, Gemini, OpenAI, Claude, DeepSeek."
  (interactive)
  (unless (require 'gptel nil t)
    (user-error "O pacote gptel nao esta habilitado neste boot (EMACS_AI=0)"))
  (let* ((choices '(("Ollama (Local - Gemma 4)" . (ollama-backend . gemma4:e2b))
                    ("Gemini (Google)"          . (gemini-backend . gemini-2.5-flash))
                    ("ChatGPT (OpenAI)"         . (chatgpt-backend . gptel-model))
                    ("Claude (Anthropic)"       . (claude-backend . claude-sonnet-4-5))
                    ("DeepSeek"                 . (deepseek-backend . deepseek-chat))))
         (pick (completing-read
                (if (fboundp 'emacs/format-prompt)
                    (emacs/format-prompt "Selecionar backend gptel")
                  "Selecionar backend gptel: ")
                (mapcar #'car choices) nil t))
         (spec (cdr (assoc pick choices)))
         (backend-sym (car spec))
         (default-model (cdr spec)))
    (if (and backend-sym (boundp backend-sym))
        (progn
          (setq gptel-backend (symbol-value backend-sym))
          (unless (eq default-model 'gptel-model)
            (setq gptel-model default-model))
          (message "gptel backend: %s (%s)" pick (bound-and-true-p gptel-model)))
      (user-error "Backend %s indisponivel nesta sessao" pick))))

;;; ================================
;;; CLI AI BACKEND (AGY / CLAUDE / GEMINI)
;;; ================================

(defcustom ai/cli-backend 'agy
  "Active non-interactive AI CLI backend for `agy-inline' and `ai/cli-rewrite'."
  :type '(choice (const :tag "Antigravity CLI (agy -p)" agy)
                 (const :tag "Claude Code CLI (claude -p)" claude))
  :group 'tools)

(defvar ai/cli-backends-alist
  '((agy    :bin "agy"
            :args ("-p" "--output-format" "text" "--disable-slash-commands")
            :acp-args ("acp" "--stdio"))
    (claude :bin "claude"
            :args ("-p" "--output-format" "text")))
  "Mapping of CLI AI backends to executable, print flags, and ACP flags.")

(defun ai/cli-resolve-command (&optional backend)
  "Resolve executable and non-interactive print args list for BACKEND."
  (let* ((id (or backend ai/cli-backend 'agy))
         (spec (cdr (assq id ai/cli-backends-alist)))
         (bin-name (plist-get spec :bin))
         (args (plist-get spec :args))
         (found (and bin-name (executable-find bin-name)))
         (bin (or (when (and (eq id 'agy) (eq system-type 'windows-nt))
                    (or (let ((exe (expand-file-name "~/.gemini/bin/agy.exe")))
                          (when (file-executable-p exe) exe))
                        (and found (not (string-suffix-p ".cmd" (downcase found))) found)))
                  found
                  (when (eq id 'agy)
                    (seq-find #'file-executable-p
                              (list (expand-file-name "~/.gemini/bin/agy")
                                    (expand-file-name "~/.gemini/antigravity-cli/bin/agy")))))))
    (when bin
      (cons bin args))))

(defun ai/cli--strip-code-fences (text)
  "Strip outer Markdown code fences from TEXT when present."
  (let ((trimmed (string-trim (or text ""))))
    (if (string-match "\\`[ \t]*```[^\n]*\n\\([[:ascii:][:nonascii:]]*?\\)\n```[ \t]*\\'" trimmed)
        (string-trim (match-string 1 trimmed))
      trimmed)))

(defun ai/cli--build-prompt (instruction &optional region-text file-name rewrite-p)
  "Build CLI prompt from INSTRUCTION, REGION-TEXT, FILE-NAME, and REWRITE-P."
  (let ((base (string-trim (or instruction "")))
        (ctx (when (and (stringp region-text) (not (string-empty-p region-text)))
               region-text)))
    (concat
     (if rewrite-p
         "Reescreva ou responda retornando APENAS o texto/codigo final, sem explicacoes e sem cercas Markdown.\n\n"
       "Responda de forma tecnica, objetiva e direta em Markdown.\n\n")
     (when (and (stringp file-name) (not (string-empty-p file-name)))
       (format "Arquivo: %s\n\n" (file-name-nondirectory file-name)))
     "Instrucao: " base
     (when ctx
       (format "\n\nContexto:\n%s" ctx)))))

(defun ai/cli--display-response (backend _prompt response)
  "Render CLI BACKEND RESPONSE inside dedicated side buffer `*ai-cli*'."
  (let ((buf (get-buffer-create "*ai-cli*"))
        (side-action (if (>= (frame-width) 120)
                         '((side . right) (window-width . 0.42))
                       '((side . bottom) (window-height . 0.40)))))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "# AI CLI (%s)\n\n%s\n" backend (string-trim (or response "")))))
      (cond
       ((fboundp 'markdown-mode) (markdown-mode))
       ((fboundp 'text-mode) (text-mode)))
      (goto-char (point-min))
      (view-mode 1)
      (local-set-key (kbd "q") #'quit-window))
    (display-buffer-in-side-window buf side-action)
    buf))

(defun ai/cli--apply-in-buffer (buf start-marker end-marker text)
  "Replace region between START-MARKER and END-MARKER in BUF with TEXT cleanly."
  (unwind-protect
      (when (buffer-live-p buf)
        (with-current-buffer buf
          (undo-boundary)
          (atomic-change-group
            (let ((beg (marker-position start-marker))
                  (end (marker-position end-marker)))
              (save-excursion
                (goto-char beg)
                (delete-region beg end)
                (insert (or text "")))))
          (undo-boundary)))
    (when (markerp start-marker) (set-marker start-marker nil))
    (when (markerp end-marker) (set-marker end-marker nil))))

(defun ai/cli--run-async (prompt on-complete &optional backend)
  "Run non-interactive CLI AI BACKEND with PROMPT and invoke ON-COMPLETE."
  (let* ((id (or backend ai/cli-backend 'agy))
         (cmd (ai/cli-resolve-command id)))
    (unless cmd
      (user-error "CLI de IA (%s) nao encontrado no PATH" id))
    (let* ((proj (and (fboundp 'project-current) (project-current nil)))
           (root (expand-file-name
                  (or (and proj (fboundp 'project-root) (project-root proj))
                      default-directory)))
           (default-directory root)
           (out-buf (generate-new-buffer " *ai-cli-output*")))
      (message "[%s] Consultando..." id)
      (make-process
       :name (format "ai-cli-%s" id)
       :buffer out-buf
       :command (append cmd (list prompt))
       :connection-type 'pipe
       :noquery t
       :sentinel
       (lambda (proc _event)
         (unless (process-live-p proc)
           (let ((code (process-exit-status proc))
                 (text (when (buffer-live-p out-buf)
                         (with-current-buffer out-buf
                           (buffer-string)))))
             (when (buffer-live-p out-buf)
               (kill-buffer out-buf))
             (funcall on-complete (or text "") code))))))))

(defun agy-inline (&optional replace-p)
  "Query CLI AI backend asynchronously using optional region context.
Display output in `*ai-cli*', or edit in-place with prefix REPLACE-P."
  (interactive "P")
  (let* ((has-region (use-region-p))
         (target-buf (current-buffer))
         (file-name (buffer-file-name target-buf))
         (beg (if has-region (region-beginning) (point)))
         (end (if has-region (region-end) (point)))
         (region-text (when has-region (buffer-substring-no-properties beg end)))
         (instruction (read-string (format "Prompt (%s%s): "
                                           ai/cli-backend
                                           (if replace-p ", inline" ""))))
         (prompt (ai/cli--build-prompt instruction region-text file-name replace-p))
         (start-m (when replace-p (copy-marker beg)))
         (end-m (when replace-p (copy-marker end t)))
         (backend ai/cli-backend))
    (ai/cli--run-async
     prompt
     (lambda (result exit-code)
       (if (not (zerop exit-code))
           (progn
             (when (markerp start-m) (set-marker start-m nil))
             (when (markerp end-m) (set-marker end-m nil))
             (message "[%s] Falhou (codigo %s): %s" backend exit-code (string-trim result)))
         (if replace-p
             (ai/cli--apply-in-buffer target-buf start-m end-m (ai/cli--strip-code-fences result))
           (ai/cli--display-response backend instruction result))))
     backend)))

(defun ai/cli-rewrite ()
  "Rewrite active region asynchronously using the CLI AI backend."
  (interactive)
  (unless (use-region-p)
    (user-error "Selecione uma regiao antes de chamar ai/cli-rewrite"))
  (agy-inline t))

(defun ai/cli-select-backend ()
  "Select active CLI AI backend (`agy' or `claude')."
  (interactive)
  (let* ((choices (mapcar (lambda (entry) (symbol-name (car entry)))
                          ai/cli-backends-alist))
         (picked (completing-read
                  (if (fboundp 'emacs/format-prompt)
                      (emacs/format-prompt "CLI Backend de IA" (symbol-name ai/cli-backend))
                    (format "CLI Backend de IA [%s]: " (symbol-name ai/cli-backend)))
                  choices nil t nil nil
                  (symbol-name ai/cli-backend))))
    (when (and picked (not (string-empty-p picked)))
      (setq ai/cli-backend (intern picked))
      (message "CLI AI backend: %s" ai/cli-backend))))

;;; ================================
;;; STRUCTURED ACP AGENT (OPT-IN)
;;; ================================

(use-package acp
  :if acp/enable
  :ensure (:type git :host github :repo "xenodium/acp.el" :branch "main")
  :defer t)

(use-package agent-shell
  :if acp/enable
  :ensure (:type git :host github :repo "xenodium/agent-shell" :branch "main")
  :defer t)

(defun ai/acp-start ()
  "Start structured ACP session via `agy acp' when `EMACS_ACP=1' is enabled."
  (interactive)
  (if (not (bound-and-true-p acp/enable))
      (message "[ACP] Subsistema opt-in desativado. Inicie com EMACS_ACP=1 ou use C-c o I (agy-inline) / M-x agy.")
    (if (and (require 'agent-shell nil t) (fboundp 'agent-shell))
        (call-interactively #'agent-shell)
      (message "[ACP] agent-shell ainda nao compilado no Elpaca."))))

(provide 'feature-ai)
