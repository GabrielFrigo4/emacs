;;; -*- lexical-binding: t -*-
;; ----------------------------------------------------------------
;; Test: UI Formatting, Responsive Dashboard & Async Probes
;; ----------------------------------------------------------------

(require 'ert)

(ert-deftest test-passo4/format-help-echo ()
  "Verify `emacs/format-help-echo' produces canonical tooltip strings."
  (should (equal (emacs/format-help-echo "C-c C-p o" "Abrir Contest" "caderno" "escolher linguagem")
                 "[C-c C-p o] Abrir Contest — caderno · Clique direito: escolher linguagem"))
  (should (equal (emacs/format-help-echo "F2" "Status")
                 "[F2] Status"))
  (should (equal (emacs/format-help-echo nil "Run" "executar")
                 "Run — executar")))

(ert-deftest test-passo4/format-prompt ()
  "Verify `emacs/format-prompt' flattens nested parentheses cleanly."
  (should (equal (emacs/format-prompt "Linguagem / toolchain (Contest):" "python (python3)")
                 "Linguagem / toolchain (Contest) [python · python3]: "))
  (should (equal (emacs/format-prompt "Remote: " "TRAMP")
                 "Remote [TRAMP]: "))
  (should (equal (emacs/format-prompt "Executar Aplicativo: ")
                 "Executar Aplicativo: ")))

(ert-deftest test-passo4/ui-abbreviate-and-tiers ()
  "Verify shared `emacs/ui-abbreviate' and `interface/dashboard-width-tier'."
  (should (equal (emacs/ui-abbreviate "Contest" 'wide) "Contest"))
  (should (equal (emacs/ui-abbreviate "Contest" 'compact) "CP"))
  (should (equal (emacs/ui-abbreviate "Antigravity" 'compact) "Agy"))
  (should (equal (emacs/ui-abbreviate "Contest" 'icons) ""))
  (should (eq (interface/dashboard-width-tier 100) 'wide))
  (should (eq (interface/dashboard-width-tier 70) 'compact))
  (should (eq (interface/dashboard-width-tier 40) 'icons)))

(ert-deftest test-passo4/async-helpers-defined ()
  "Verify async helper functions exist and invoke callbacks cleanly."
  (should (fboundp 'github/fetch-latest-release-data-async))
  (should (fboundp 'remote/refresh-async))
  (should (fboundp 'cp/warm-probes-async))
  (let ((called nil))
    (github/fetch-latest-release-data-async "invalid" (lambda (_d) (setq called t)))
    (should called)))

(provide 'test-passo4-ui-async)
