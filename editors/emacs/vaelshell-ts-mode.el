;;; vaelshell-ts-mode.el --- VaelShell major mode with Tree-sitter support -*- lexical-binding: t; -*-

;; Author: Vaelworks
;; Version: 0.1.0
;; Package-Requires: ((emacs "29.1"))
;; Keywords: languages, vaelshell, vsh, tools
;; URL: https://github.com/vaelworks/vaelshell

;;; Commentary:

;; A lightweight major mode for VaelShell (`vsh`) scripts (`.vsh`,
;; `.vash`, `.vshm`) for Emacs 29+ built on the built-in `treesit' and `eglot'
;; support.
;;
;; Grammar: the registration below points `treesit' at
;; https://github.com/vaelworks/tree-sitter-vaelshell (pinned to the
;; same revision as the Helix setup in ../helix/), so
;; `M-x treesit-install-language-grammar vaelshell' fetches and builds
;; it.  Highlighting then comes from the Tree-sitter queries in
;; `vaelshell-ts-mode--treesit-font-lock-settings'; until the grammar
;; is installed a small regexp font-lock table is used instead.
;;
;; LSP: when `eglot' is loaded this file registers
;; ("vsh" "lsp") for `vaelshell-ts-mode'.  It does not start the
;; server by itself -- add `eglot-ensure' to
;; `vaelshell-ts-mode-hook' if you want that (see README.md).

;;; Code:

;; Tree-sitter is built into Emacs 29+, but tolerate its absence so
;; the file still loads (with regexp font-lock) without it.
(require 'treesit nil t)

(declare-function treesit-language-available-p "treesit")
(declare-function treesit-font-lock-rules "treesit")
(defvar treesit-language-source-alist)
(defvar treesit-font-lock-settings)
(defvar eglot-server-programs)

(defgroup vaelshell-ts nil
  "Major mode for VaelShell (`vsh`) scripts."
  :group 'languages
  :prefix "vaelshell-ts-")

(defconst vaelshell-tree-sitter-rev
  "3860f06c699d2eafa66b967ecfacea210a6c7c4a"
  "Pinned revision of the vaelshell Tree-sitter grammar.
Matches the `[[grammar]]' rev in ../helix/languages.toml.")

;; Register the grammar source so that
;; `M-x treesit-install-language-grammar RET vaelshell RET' works.
(when (boundp 'treesit-language-source-alist)
  (add-to-list 'treesit-language-source-alist
               (list 'vaelshell
                     "https://github.com/vaelworks/tree-sitter-vaelshell"
                     vaelshell-tree-sitter-rev)))

(defvar vaelshell-ts-mode-syntax-table
  (let ((table (make-syntax-table)))
    ;; Like C: `//' line comments and `/* ... */' block comments.
    (modify-syntax-entry ?/ ". 124b" table)
    (modify-syntax-entry ?* ". 23n" table)
    (modify-syntax-entry ?\n "> b" table)
    table)
  "Syntax table for `vaelshell-ts-mode'.")

(defconst vaelshell-ts-font-lock-keywords
  '(;; Declarations and control flow.
    ("\\b\\(var\\|let\\|const\\|fn\\|typedef\\)\\b" 0 font-lock-keyword-face)
    ("\\b\\(if\\|else\\|switch\\|case\\|default\\|fallthrough\\|match\\|for\\|in\\|while\\|break\\|continue\\|return\\|try\\|catch\\|defer\\)\\b"
     0 font-lock-keyword-face)
    ("\\b\\(import\\|export\\|unset\\|module\\|source\\)\\b" 0 font-lock-keyword-face)
    ;; Function definitions: `fn name ...'
    ("\\b\\(fn\\)[ \t]+\\([A-Za-z_][A-Za-z0-9_-]*\\)" 2 font-lock-function-name-face)
    ;; Primitive types.
    ("\\b\\(string\\|long\\|double\\|bool\\|binary\\|duration\\|datetime\\|list\\|record\\|object\\|slice\\|secret\\|result\\|error\\|any\\|void\\|semver\\|block\\)\\b"
     0 font-lock-type-face)
    ;; Boolean / null literals.
    ("\\b\\(true\\|false\\|null\\|undefined\\)\\b" 0 font-lock-constant-face)
    ;; Reserved globals and ordinary $variables.
    ("\\$\\(env\\|host\\|globals\\|args\\|PWD\\|CWD\\|LAST_EXIT_CODE\\|SCRIPT_DIR\\|SCRIPT_FILE\\|IS_INTERACTIVE\\)\\b"
     0 font-lock-builtin-face)
    ("\\$[A-Za-z_][A-Za-z0-9_]*" 0 font-lock-variable-name-face)
    ;; Attributes (@help, @alias, ...) and CLI-style flags.
    ("@[A-Za-z_][A-Za-z0-9_-]*" 0 font-lock-preprocessor-face)
    ("--[A-Za-z][A-Za-z0-9-]*" 0 font-lock-variable-name-face)
    ("\\(?:\\s-\\|^\\)\\(-[A-Za-z]\\b\\)" 1 font-lock-variable-name-face))
  "Fallback regexp font-lock keywords for `vaelshell-ts-mode'.
Used until the Tree-sitter grammar is installed; once it is, the
queries in `vaelshell-ts-mode--treesit-font-lock-settings' apply.")

(defun vaelshell-ts-mode--treesit-font-lock-settings ()
  "Return Tree-sitter font-lock settings for VaelShell, or nil.
Nil unless the built-in `treesit' support and the `vaelshell'
grammar are both available.  Node names mirror
../../tree-sitter/queries/highlights.scm (also used by Zed,
Neovim and Helix)."
  (when (and (featurep 'treesit)
             (fboundp 'treesit-language-available-p)
             (treesit-language-available-p 'vaelshell)
             (fboundp 'treesit-font-lock-rules))
    (treesit-font-lock-rules
     :language 'vaelshell
     :feature 'comment
     :queries '((shebang) @font-lock-comment-face
                (line_comment) @font-lock-comment-face
                (block_comment) @font-lock-comment-face)
     :feature 'string
     :queries '((single_quoted_string) @font-lock-string-face
                (double_quoted_string) @font-lock-string-face
                (backtick_string) @font-lock-string-face
                (heredoc) @font-lock-string-face)
     :feature 'constant
     :queries '((number) @font-lock-constant-face
                (duration) @font-lock-constant-face
                (true) @font-lock-constant-face
                (false) @font-lock-constant-face
                (null) @font-lock-constant-face
                (undefined) @font-lock-constant-face)
     :feature 'type
     :queries '((type_identifier) @font-lock-type-face
                (typedef_declaration name: (type_identifier) @font-lock-type-face))
     :feature 'function
     :queries '((function_declaration name: (identifier) @font-lock-function-name-face)
                (call_expression function: (identifier) @font-lock-function-name-face)
                (command_invocation name: (identifier) @font-lock-function-name-face))
     :feature 'variable
     :queries '((variable) @font-lock-variable-name-face
                (parameter name: (identifier) @font-lock-variable-name-face))
     :feature 'keyword
     :queries '((["if" "else" "switch" "case" "default" "fallthrough"
                 "match" "for" "in" "while" "break" "continue"
                 "return" "try" "catch" "defer"] @font-lock-keyword-face)
                (["var" "let" "const" "typedef"] @font-lock-keyword-face)
                ("fn" @font-lock-keyword-face)))))

;;;###autoload
(define-derived-mode vaelshell-ts-mode prog-mode "VaelShell"
  "Major mode for VaelShell (`vsh`) scripts.

`//` line comments and `/* ... */' block comments, Tree-sitter
font-lock when the `vaelshell' grammar is installed (regexp
font-lock otherwise), and `eglot' support via `vsh lsp'."
  :syntax-table vaelshell-ts-mode-syntax-table
  (setq-local comment-start "// ")
  (setq-local comment-end "")
  (setq-local comment-start-skip "\\(?://\\|/\\*\\)[ \t]*")
  (setq-local font-lock-defaults
              '(vaelshell-ts-font-lock-keywords nil nil nil nil))
  (let ((settings (vaelshell-ts-mode--treesit-font-lock-settings)))
    (when settings
      (setq-local treesit-font-lock-settings settings))))

;; `.vsh'/`.vash'/`.vshm' files, and extensionless scripts run via `vsh'.
(add-to-list 'auto-mode-alist '("\\.v\\(a?sh\\|shm\\)\\'" . vaelshell-ts-mode))
(add-to-list 'interpreter-mode-alist '("vsh" . vaelshell-ts-mode))

;; Optional LSP: register ("vsh" "lsp") with eglot when it is loaded.
;; This only teaches eglot how to start the server for this mode;
;; add `eglot-ensure' to `vaelshell-ts-mode-hook' to start it
;; automatically (see README.md).
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '(vaelshell-ts-mode . ("vsh" "lsp"))))

(provide 'vaelshell-ts-mode)

;;; vaelshell-ts-mode.el ends here
