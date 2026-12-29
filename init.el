;;; init.el --- Personal Emacs configuration -*- lexical-binding: t; -*-
;;; Commentary: Emacs 30+ configuration

;;; Code:

;; ============================================================
;; package.el
;; ============================================================
(require 'package)
(setq package-archives
      '(("melpa"  . "https://melpa.org/packages/")
        ("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")))
(package-initialize)

;; 毎起動のネットワーク通信は避けつつ、キャッシュが古すぎる場合は取得し直す。
;; MELPA は基本的に最新版しか配布しないため、archive-contents キャッシュが
;; 古いままだと「キャッシュに載っているバージョンが実際にはもう存在しない」
;; 状態になり、use-package のインストールが 404 で失敗する（例:
;; "Failed to install diff-hl: ... Not found"）。7日以上古ければ更新する。
(defun my/package-archive-contents-stale-p (max-age-days)
  "package-archive-contents のキャッシュが MAX-AGE-DAYS 日より古いか判定する。"
  (or (not package-archive-contents)
      (catch 'stale
        (dolist (archive package-archives)
          (let ((file (expand-file-name
                       (format "archives/%s/archive-contents" (car archive))
                       package-user-dir)))
            (when (or (not (file-exists-p file))
                      (> (float-time
                          (time-subtract (current-time)
                                         (file-attribute-modification-time
                                          (file-attributes file))))
                         (* max-age-days 24 60 60)))
              (throw 'stale t))))
        nil)))

(when (my/package-archive-contents-stale-p 7)
  (package-refresh-contents))

;; ============================================================
;; use-package (Emacs 29 組み込み)
;; ============================================================
(require 'use-package)
(setq use-package-always-ensure t)

;; ============================================================
;; exec-path-from-shell
;;   GUI (Finder/Dock) から起動した Emacs.app はシェルの PATH 等を
;;   引き継がないため、eglot が ruby-lsp を、consult-ripgrep が rg を
;;   見つけられない。シェルから環境変数を取り込んで解消する。
;;   PATH 系 (homebrew / mise / ~/.local/bin) は ~/.zshrc に書かれて
;;   いるため、ログインシェルだけでは読めない。-i を付けて
;;   インタラクティブシェルとして環境を取得する。
;; ============================================================
(use-package exec-path-from-shell
  :ensure t
  :if (memq window-system '(mac ns x))
  :custom
  (exec-path-from-shell-arguments '("-l" "-i"))
  :config
  (dolist (var '("ANTHROPIC_API_KEY"))
    (add-to-list 'exec-path-from-shell-variables var))
  (exec-path-from-shell-initialize)
  ;; mise の shims は `mise activate` の precmd フック経由で PATH に
  ;; 追加されるため、exec-path-from-shell では取り込めない（ruby-lsp が
  ;; 見つからない原因）。shims ディレクトリを明示的に追加する。
  ;; shim 自体がカレントディレクトリから tool のバージョンを解決するため、
  ;; static なパスを足すだけで repo ごとの ruby が選ばれる。
  (let ((mise-shims (expand-file-name "~/.local/share/mise/shims")))
    (when (file-directory-p mise-shims)
      (add-to-list 'exec-path mise-shims)
      (setenv "PATH" (concat mise-shims path-separator (getenv "PATH"))))))

;; ============================================================
;; custom.el に Custom の書き込みを分離
;; ============================================================
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(when (file-exists-p custom-file)
  (load custom-file 'noerror 'nomessage))

;; ============================================================
;; グローバル基本設定
;; ============================================================
(set-language-environment "UTF-8")
(setq-default indent-tabs-mode nil)
(setq inhibit-startup-screen t)
(setq initial-scratch-message nil)
(setq make-backup-files nil)
(setq auto-save-default nil)
(setq create-lockfiles nil)
(electric-pair-mode t)
(global-display-line-numbers-mode t)
(add-hook 'before-save-hook #'delete-trailing-whitespace)

;; Emacs 30 組み込み機能
(which-key-mode 1)               ; プレフィックスキー後に続きの候補を表示
(editorconfig-mode 1)            ; リポジトリの .editorconfig を尊重
(pixel-scroll-precision-mode 1)  ; macOS トラックパッドのなめらかスクロール

(global-set-key (kbd "s-z") #'undo)

(use-package dired
  :ensure nil
  :custom (dired-dwim-target t))

;; ============================================================
;; UI / テーマ
;; ============================================================
(require 'seq)

(defvar preferred-fonts
  '("JetBrains Mono" "SF Mono" "Menlo" "Monaco")
  "List of preferred monospace font families in descending order of priority.")

(defun find-preferred-font (&optional frame)
  "Find the first available font from `preferred-fonts' on FRAME."
  (seq-find (lambda (font)
              (find-font (font-spec :family font) frame))
            preferred-fonts))

(defun setup-font (&optional frame)
  "Configure default font on FRAME if running in a graphic display."
  (when (display-graphic-p frame)
    (when-let* ((font (find-preferred-font frame)))
      (when frame
        (set-face-attribute 'default frame :family font :height 140))
      (set-face-attribute 'default nil :family font :height 140))))

(if (daemonp)
    (add-hook 'after-make-frame-functions #'setup-font)
  (setup-font))

(use-package nerd-icons
  :ensure t)
;; 初回のみ: M-x nerd-icons-install-fonts

(use-package doom-themes
  :ensure t
  :config
  (setq doom-themes-enable-bold t
        doom-themes-enable-italic t)
  (load-theme 'doom-one-light t)
  (doom-themes-visual-bell-config))

(use-package doom-modeline
  :ensure t
  :hook (after-init . doom-modeline-mode)
  :custom
  (doom-modeline-height 25)
  (doom-modeline-icon t)
  (doom-modeline-major-mode-icon t))

;; ============================================================
;; ミニバッファ補完スタック (vertico + orderless + marginalia + consult + embark)
;; ============================================================
(use-package vertico
  :ensure t
  :init
  (vertico-mode)
  :custom
  (vertico-cycle t))

(use-package orderless
  :ensure t
  :custom
  (completion-styles '(orderless basic))
  (completion-category-overrides
   '((file (styles basic partial-completion)))))

(use-package marginalia
  :ensure t
  :init
  (marginalia-mode))

(use-package savehist
  :ensure nil
  :init
  (savehist-mode))

;; consult-recent-file (C-c r) が使う最近開いたファイルの履歴
(use-package recentf
  :ensure nil
  :init
  (recentf-mode)
  :custom
  (recentf-max-saved-items 200))

;; ファイルを開き直したときにカーソル位置を復元
(save-place-mode 1)

(defun my-consult-ripgrep-or-grep (&optional dir initial)
  "Run `consult-ripgrep' if `rg' is available, otherwise `consult-grep'."
  (interactive "P")
  (if (executable-find "rg")
      (consult-ripgrep dir initial)
    (consult-grep dir initial)))

(use-package consult
  :ensure t
  :bind
  (("C-s"   . consult-line)
   ("C-r"   . consult-line)
   ("C-c g" . my-consult-ripgrep-or-grep)
   ("C-c f" . project-find-file)
   ("C-c b" . consult-buffer)
   ("C-c r" . consult-recent-file)))

(use-package embark
  :ensure t
  :bind
  (("C-." . embark-act)
   ("C-;" . embark-dwim)))

(use-package embark-consult
  :ensure t
  :hook
  (embark-collect-mode . consult-preview-at-point-mode))

;; ============================================================
;; バッファ内補完 (corfu + cape)
;; ============================================================
(use-package corfu
  :ensure t
  :custom
  (corfu-auto t)
  (corfu-auto-delay 0)
  (corfu-auto-prefix 1)
  (corfu-cycle t)
  (corfu-quit-at-boundary nil)
  (corfu-separator ?\s)
  :bind
  (:map corfu-map
   ("C-n" . corfu-next)
   ("C-p" . corfu-previous))
  :init
  (global-corfu-mode))

(use-package nerd-icons-corfu
  :ensure t
  :after corfu
  :config
  (add-to-list 'corfu-margin-formatters #'nerd-icons-corfu-formatter))

(use-package cape
  :ensure t
  :init
  (add-to-list 'completion-at-point-functions #'cape-dabbrev)
  (add-to-list 'completion-at-point-functions #'cape-file)
  (add-to-list 'completion-at-point-functions #'cape-keyword))

;; ============================================================
;; ユーザー関数
;; ============================================================
(defun copy2clipboard ()
  "Copy region to macOS clipboard, or `kill-ring' if pbcopy is unavailable."
  (interactive)
  (when (region-active-p)
    (if (executable-find "pbcopy")
        (shell-command-on-region (region-beginning) (region-end) "pbcopy" nil nil)
      (kill-ring-save (region-beginning) (region-end))
      (message "pbcopy not available; copied to kill-ring"))))

(defun sort-js-import-lines (beg end)
  "Sort JS import lines from BEG to END."
  (interactive (list (region-beginning) (region-end)))
  (sort-regexp-fields nil "^import.+$" "from.+" beg end))

(defun counter-other-window ()
  "Move focus to the previous window."
  (interactive)
  (other-window -1))

(defun copy-file-path-with-line ()
  "Copy \"<repo-relative-path>:<line>\" of the current buffer to the clipboard.
For example, `app/sample.rb:455'.  The path is relative to the
project (VC) root; if no root is found it falls back to the
absolute file name."
  (interactive)
  (let ((file (buffer-file-name)))
    (if (not file)
        (user-error "Current buffer is not visiting a file")
      (let* ((root (or (when-let* ((proj (project-current)))
                         (project-root proj))
                       (vc-root-dir)))
             (path (if root
                       (file-relative-name file root)
                     file))
             (result (format "%s:%d" path (line-number-at-pos))))
        (kill-new result)
        (message "Copied: %s" result)))))

(defun git-remote-url-to-web-base (url)
  "Convert a git remote URL to its https web base (no trailing slash, no .git).
Handles `git@host:owner/repo.git', `ssh://git@host/owner/repo.git'
and `https://host/owner/repo.git' forms."
  (let ((u (replace-regexp-in-string "\\.git\\'" "" (string-trim url))))
    (cond
     ;; scp 形式: git@github.com:owner/repo
     ((string-match "\\`[^@]+@\\([^:]+\\):\\(.+\\)\\'" u)
      (format "https://%s/%s" (match-string 1 u) (match-string 2 u)))
     ;; ssh://git@github.com/owner/repo
     ((string-match "\\`ssh://\\(?:[^@]+@\\)?\\([^/]+\\)/\\(.+\\)\\'" u)
      (format "https://%s/%s" (match-string 1 u) (match-string 2 u)))
     ;; 既に https。埋め込まれた user@ があれば落とす
     ((string-match "\\`https?://" u)
      (replace-regexp-in-string "\\`\\(https?://\\)[^@/]+@" "\\1" u))
     (t (user-error "Unsupported remote URL: %s" url)))))

(defun github-permalink-url ()
  "Build a GitHub permalink for the current line (or region).
The link points at the current commit SHA so it never drifts.
Note: the commit must be pushed for the link to resolve on GitHub."
  (let ((file (buffer-file-name)))
    (unless file
      (user-error "Current buffer is not visiting a file"))
    (unless (executable-find "git")
      (user-error "git executable not found"))
    (let* ((default-directory (file-name-directory file))
           (remote (car (process-lines "git" "config" "--get" "remote.origin.url")))
           (sha    (car (process-lines "git" "rev-parse" "HEAD")))
           (root   (car (process-lines "git" "rev-parse" "--show-toplevel")))
           (rel    (file-relative-name file root))
           (base   (git-remote-url-to-web-base remote))
           (beg    (if (use-region-p) (region-beginning) (point)))
           (l1     (line-number-at-pos beg))
           ;; リージョンの終端が行頭なら、その手前の行までを範囲とする
           (l2     (when (use-region-p)
                     (let ((end (region-end)))
                       (line-number-at-pos
                        (if (and (> end beg) (eq (char-before end) ?\n))
                            (1- end)
                          end)))))
           (frag   (if (and l2 (/= l1 l2))
                       (format "#L%d-L%d" l1 l2)
                     (format "#L%d" l1))))
      (format "%s/blob/%s/%s%s" base sha rel frag))))

(defun copy-github-permalink ()
  "Copy a GitHub permalink for the current line (or region) to the clipboard."
  (interactive)
  (let ((url (github-permalink-url)))
    (kill-new url)
    (message "Copied: %s" url)))

(defun browse-github-permalink ()
  "Open a GitHub permalink for the current line (or region) in the browser."
  (interactive)
  (let ((url (github-permalink-url)))
    (browse-url url)
    (message "Opening: %s" url)))

;; ============================================================
;; グローバルキーバインド
;; ============================================================
(keymap-global-set "C-h"     #'delete-backward-char)
(keymap-global-set "C-c c"   #'copy2clipboard)
(keymap-global-set "C-c l"   #'copy-file-path-with-line)
(keymap-global-set "C-c L"   #'copy-github-permalink)
(keymap-global-set "C-c o"   #'browse-github-permalink)
(keymap-global-set "C-x O"   #'counter-other-window)
(keymap-global-set "C-c RET" #'find-file-at-point)
;; M-x は vertico が自動強化するので counsel-M-x は不要
;; C-s / C-r / C-c g / C-c f は consult の :bind で設定済み

;; ============================================================
;; whitespace-mode + highlight-indent-guides
;; ============================================================
(use-package whitespace
  :ensure nil
  :hook (prog-mode . whitespace-mode)   ; BUG FIX: was global-whitespace-mode
  :custom
  (whitespace-style '(face
                      tabs
                      trailing
                      space-before-tab
                      indentation
                      empty
                      space-after-tab
                      tab-mark)))

(use-package highlight-indent-guides
  :ensure t
  :hook (prog-mode . highlight-indent-guides-mode)
  :custom
  (highlight-indent-guides-method 'character))

;; ============================================================
;; ddskk (日本語入力 SKK)
;; ============================================================
(use-package ddskk
  :ensure t
  :hook (find-file . (lambda () (skk-latin-mode 1)))
  :custom
  (default-input-method "japanese-skk")
  (skk-server-host "localhost")
  (skk-server-portnum 1178)
  (skk-jisyo-code 'utf-8)
  (skk-egg-like-newline t)
  (skk-show-annotation t)
  (skk-delete-implies-kakutei nil)
  (skk-annotation-delay 0)
  (skk-show-tooltip t)
  :config
  (setq skk-rom-kana-rule-list
        (append '(("c" nil skk-abbrev-mode))
                skk-rom-kana-rule-list))
  (defconst overriding-skk-rom-kana-base-rule-list
    (seq-filter
     (lambda (x)
       (cond ((stringp (car x))
              (not (string= (substring (car x) 0 1) "c")))))
     skk-rom-kana-base-rule-list))
  (setq skk-rule-tree
        (skk-compile-rule-list
         overriding-skk-rom-kana-base-rule-list
         skk-rom-kana-rule-list)))

;; ============================================================
;; バージョン管理 (magit + forge + diff-hl)
;; ============================================================
(use-package magit
  :ensure t
  :custom
  (magit-diff-refine-hunk t)
  (magit-display-buffer-function
   (lambda (buffer)
     (display-buffer buffer '(display-buffer-same-window)))))

(use-package forge
  :ensure t
  :after magit
  :bind
  (:map magit-mode-map
   ("C-c C-w" . forge-browse-dwim)))

(use-package diff-hl
  :ensure t
  :hook ((magit-pre-refresh  . diff-hl-magit-pre-refresh)
         (magit-post-refresh . diff-hl-magit-post-refresh))
  :init
  (global-diff-hl-mode)
  :config
  (diff-hl-flydiff-mode))  ; 未保存の変更もリアルタイム反映

;; ============================================================
;; eglot (Emacs 29 組み込み LSP クライアント)
;; ============================================================
(use-package eglot
  :ensure nil
  :config
  (add-to-list 'eglot-server-programs
               '((ruby-mode ruby-ts-mode) . ("ruby-lsp")))
  (add-to-list 'eglot-server-programs
               '((typescript-ts-mode tsx-ts-mode web-mode) . ("typescript-language-server" "--stdio")))
  ;; eglot + corfu の補完スタイル
  ;; setq だと orderless 側で設定した file の override を破壊するので add-to-list
  (add-to-list 'completion-category-overrides '(eglot (styles orderless))))

;; ============================================================
;; flycheck
;; ============================================================
(use-package flycheck
  :ensure t
  :hook (after-init . global-flycheck-mode)
  :custom
  (flycheck-indication-mode 'left-margin)
  (flycheck-disabled-checkers '(emacs-lisp-checkdoc)))

;; ============================================================
;; treesit-auto (tree-sitter グラマー自動管理)
;; ============================================================
(use-package treesit-auto
  :ensure t
  :custom
  (treesit-auto-install 'prompt)
  ;; global-treesit-auto-mode はファイルを開くたびに全言語の
  ;; treesit-language-available-p を呼ぶ。未インストールの grammar は
  ;; 1つあたり ~0.1 秒かかり、全 62 言語だと数秒ブロックするため、
  ;; 使う言語に絞る。新しい言語を使うときはここに追加する。
  (treesit-auto-langs '(bash dockerfile javascript json ruby tsx typescript yaml))
  :config
  (treesit-auto-add-to-auto-mode-alist 'all)
  (global-treesit-auto-mode))

;; ============================================================
;; Ruby
;; ============================================================
(use-package ruby-ts-mode
  :ensure nil
  :hook
  ((ruby-ts-mode . eglot-ensure)
   (ruby-ts-mode . rubocop-mode)
   (ruby-ts-mode . (lambda ()
                     (setq flycheck-checker 'ruby-rubocop)))))

(defun my/rubocop-autocorrect-current-file ()
  "Run `rubocop -A' on the current file and show output in *rubocop* buffer."
  (interactive)
  (let ((file (buffer-file-name))
        (source-buf (current-buffer)))
    (unless file
      (user-error "Buffer is not visiting a file"))
    (unless (executable-find "rubocop")
      (user-error "RuboCop executable not found"))
    (save-buffer)
    (let ((buf (get-buffer "*rubocop*")))
      (when buf (kill-buffer buf)))
    (let* ((buf (get-buffer-create "*rubocop*"))
           (proc (start-process "rubocop" buf "rubocop" "-A" file)))
      (with-current-buffer buf
        (insert (format "$ rubocop -A %s\n\n" (file-name-nondirectory file))))
      (display-buffer buf)
      (message "Running rubocop -A %s..." (file-name-nondirectory file))
      (set-process-sentinel
       proc
       (lambda (process _event)
         (let ((status (process-status process)))
           (when (memq status '(exit signal))
             (let ((exit-code (process-exit-status process))
                   (proc-buf (process-buffer process)))
               (when (buffer-live-p proc-buf)
                 (with-current-buffer proc-buf
                   (let ((inhibit-read-only t))
                     (goto-char (point-max))
                     (insert (if (eq status 'exit)
                                 (format "\n\nProcess finished with exit code %d" exit-code)
                               (format "\n\nProcess terminated by signal %d" exit-code))))
                   (special-mode)))
               (when (and (eq status 'exit)
                          (memq exit-code '(0 1))
                          (buffer-live-p source-buf))
                 (with-current-buffer source-buf
                   (revert-buffer t t t)))
               (if (eq status 'exit)
                   (message "rubocop -A finished (exit %d)" exit-code)
                 (message "rubocop -A terminated (signal %d)" exit-code))))))))))

(use-package rubocop
  :ensure t
  :bind (:map rubocop-mode-map
              ("C-c C-r a" . my/rubocop-autocorrect-current-file)))

(use-package rspec-mode
  :ensure t
  :custom
  (rspec-spec-command "bin/docker/rspec")
  (rspec-use-bundler-when-possible nil)
  (rspec-use-relative-path t))

(setq ruby-insert-encoding-magic-comment nil)

;; ============================================================
;; TypeScript / TSX (組み込み ts-mode)
;; ============================================================
(use-package typescript-ts-mode
  :ensure nil
  :hook
  ((typescript-ts-mode . eglot-ensure)
   (tsx-ts-mode        . eglot-ensure)))

;; ============================================================
;; JavaScript / Dockerfile (組み込み ts-mode)
;; ============================================================
(use-package js
  :ensure nil
  :preface
  (defun my/js-ts-mode-eglot-ensure ()
    "Start `eglot-ensure' if typescript-language-server is available."
    (when (executable-find "typescript-language-server")
      (eglot-ensure)))
  :hook (js-ts-mode . my/js-ts-mode-eglot-ensure))

;; ============================================================
;; web-mode (HTML と Vue のみ)
;; ============================================================
(use-package web-mode
  :ensure t
  :mode (("\\.html?\\'" . web-mode)
         ("\\.vue\\'"   . web-mode))
  :hook (web-mode . eglot-ensure)
  :custom
  (web-mode-markup-indent-offset 2)
  (web-mode-css-indent-offset 2)
  (web-mode-code-indent-offset 2))

;; ============================================================
;; JSON (組み込み json-ts-mode)
;; ============================================================
(use-package json-ts-mode
  :ensure nil
  :custom (js-indent-level 2))

;; ============================================================
;; YAML (組み込み yaml-ts-mode)
;; ============================================================
(use-package yaml-ts-mode
  :ensure nil)

;; ============================================================
;; CSS / SCSS
;; ============================================================
(use-package css-mode
  :ensure nil
  :custom (css-indent-offset 2))

;; ============================================================
;; Markdown
;; ============================================================
(use-package markdown-mode
  :ensure t
  :mode "\\.md\\'")

;; ============================================================
;; ユーティリティ
;; ============================================================
(use-package string-inflection :ensure t)
(use-package multiple-cursors  :ensure t)
(use-package open-junk-file    :ensure t)
(use-package find-file-in-project
  :ensure t
  :config
  (cond
   ((executable-find "fd")
    (setq ffip-use-rust-fd t
          ffip-rust-fd-executable-name "fd"))
   ((executable-find "fdfind")
    (setq ffip-use-rust-fd t
          ffip-rust-fd-executable-name "fdfind"))
   (t
    (setq ffip-use-rust-fd nil))))
(use-package jest              :ensure t)
(use-package adoc-mode         :ensure t)
(use-package csv-mode          :ensure t)
(use-package sqlformat
  :ensure t
  :config
  (cond
   ((executable-find "sqlformat")
    (setq sqlformat-command 'sqlformat))
   ((executable-find "pg_format")
    (setq sqlformat-command 'pgformatter))))

;; ============================================================
;; server
;; ============================================================

;; emacsclient が使えるようにサーバーを起動（daemon モード以外のフォールバック）
;; TCP 化（Docker 連携）は未採用。必要なら server-use-tcp のみ有効にし、server-host は 0.0.0.0 にしない
(require 'server) ; server-running-p は autoload されない
(unless (server-running-p)
  (server-start))

;; emacs_debug の出力バッファ（*Debug* / *Error*）を下部の専用ウィンドウに出す
(add-to-list 'display-buffer-alist
             '("\\`\\*\\(Debug\\|Error\\)\\*\\'"
               (display-buffer-in-side-window)
               (side . bottom)
               (slot . 0)
               (window-height . 0.3)
               (window-parameters . ((no-delete-other-windows . t)))))

;;; init.el ends here
