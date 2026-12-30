;;; check-syntax.el --- CI: Emacs Lisp の構文検証 -*- lexical-binding: t; -*-
;;; Commentary:
;; 引数で渡された .el ファイルを読み込みだけ行い (評価はしない)、
;; 括弧の対応・リーダーエラー・lexical-binding cookie の有無を検証する。
;; パッケージのインストールやネットワーク通信は行わない。
;; 使い方: emacs --batch -Q -l .github/ci/check-syntax.el -f ci-check-syntax FILE...

;;; Code:

(defun ci--check-file (file)
  "FILE を検証し、問題があればメッセージを出して nil を返す。"
  (with-temp-buffer
    (insert-file-contents file)
    (emacs-lisp-mode)
    (let ((ok t))
      (unless (save-excursion
                (goto-char (point-min))
                (eq t (cdr (assq 'lexical-binding
                                 (hack-local-variables-prop-line)))))
        (message "%s:1: lexical-binding cookie がありません" file)
        (setq ok nil))
      (condition-case err
          (check-parens)
        (user-error
         (message "%s:%d: 括弧の対応エラー: %s"
                  file (line-number-at-pos) (error-message-string err))
         (setq ok nil)))
      (when ok
        (goto-char (point-min))
        (condition-case err
            (while (progn (forward-comment (buffer-size))
                          (not (eobp)))
              (read (current-buffer)))
          (error
           (message "%s:%d: 読み込みエラー: %S" file (line-number-at-pos) err)
           (setq ok nil))))
      ok)))

(defun ci-check-syntax ()
  "コマンドライン引数の各ファイルを検証し、失敗があれば exit 1 する。"
  (let ((files command-line-args-left)
        (failed 0))
    (setq command-line-args-left nil)
    (unless files
      (message "検証対象のファイルがありません")
      (kill-emacs 1))
    (dolist (file files)
      (if (condition-case err
              (ci--check-file file)
            (error (message "%s: %S" file err) nil))
          (message "OK %s" file)
        (setq failed (1+ failed))))
    (kill-emacs (if (zerop failed) 0 1))))

;;; check-syntax.el ends here
