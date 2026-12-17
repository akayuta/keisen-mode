# keisen-emacs (`keisen-mode.el`)

viMarkdown の罫線モード（`Ctrl+矢印` 描画 / `Ctrl+Shift+矢印` 消去 / 罫線保護アルゴリズム）を Emacs で再現するマイナーモードです。  
Windows GUI 版 Emacs および WSL / Linux の `emacs -nw` の両方で動作するように設計されています。

## 主な機能

- **直感的な罫線描画・消去**
  - `C-<矢印>` で上下左右に罫線を描画（角 `┌ ┐ └ ┘`・T字 `├ ┤ ┬ ┴`・交差 `┼`・細線/太線の混在交差 `┯ ┷ ┠ ┨ ╂` を自動接続）
  - `C-S-<矢印>` で罫線を消去（隣接する角・交差を自動修復し、通常テキストは破壊しない）
- **3種類の線種切替**
  - Unicode 細線 (`─ │ ┌ ┐ └ ┘ ├ ┤ ┬ ┴ ┼`)
  - Unicode 太線 (`━ ┃ ┏ ┓ ┗ ┛ ┣ ┫ ┳ ┻ ╋`) ※細線と組み合わせ可能
  - ASCII (`- | +`)
- **viMarkdown 準拠の罫線保護 (`keisen-protect-mode`)**
  - `keisen-mode` ON 時に自動で有効化（個別トグルも可能）
  - 半角・全角（日本語）の表示幅を正確に計算し、入力・削除時に右側罫線直前の空白を増減して桁位置を維持
  - 余白が不足した場合は可能な範囲で空白を消費したうえで右への押し出しを許容
  - Markdown テーブルの `|` も自動で保護（`keisen-protect-ascii-pipe`）
  - BackSpace / Delete / `C-k` による罫線文字の誤削除ガード（`C-k` は右側罫線の手前までを削除して空白で補填）
  - 複数行編集・Undo・Emacs IME 変換中（Quail / Mozc / SKK）を安全にバイパス
- **ステータスバー（モードライン）表示**
  - `[罫線:細/保護]`, `[罫線:太/消去/保護]`, `[罫線:ASCII]` などの状態をハイライト表示
  - `keisen-protect-mode` 単体有効時は `[罫線保護]` を表示
- **`emacs -nw`（ターミナル）完全対応**
  - Unicode 罫線文字の東アジア曖昧幅（幅1 / 幅2）を `char-width` から動的判定
  - `C-S-<矢印>` が端末や tmux で渡らない環境向けに、`C-c k` プレフィックス（`p/n/b/f`・`P/N/B/F`、`repeat-mode` 対応）および `C-c k e`（ペン描画/消去切替）を提供

## インストール / 設定

`init.el` に以下を追加してください。

```elisp
(add-to-list 'load-path "/path/to/keisen-emacs")
(require 'keisen-mode)

;; 任意のトグルキー（例: F8 や C-c K）
(global-set-key (kbd "<f8>") #'keisen-mode)

;; -nw で C-c k p/n/b/f 等を連続入力しやすくしたい場合（Emacs 28+ 標準）
(repeat-mode 1)
```

### WSL / `emacs -nw` 利用時のヒント

- **Windows Terminal + WSL + Emacs 28+**: `C-<矢印>` および `C-S-<矢印>` は標準でそのまま認識されます。
- **tmux 経由の場合**: `tmux.conf` に `set -g extended-keys on`（または `set -g xterm-keys on`）を設定すると `C-S-<矢印>` も透過します。設定できない環境でも `C-c k e` でペンを消去モードに切り替えて `C-<矢印>` を使うか、`C-c k P/N/B/F` を利用できます。
- **全角/半角幅の自動調整（`keisen-box-char-width`）**: 日本語ロケール（`ja_JP.UTF-8`）では Emacs が `─│┌` などの Unicode 罫線文字を幅 2 と解釈する一方、Windows Terminal 等の現代的な端末は幅 1 で描画するため、そのままだと描画ズレや `-nw` の画面崩れが起きます。`keisen-mode` はバッファローカルで `U+2500..U+257F` の表示幅を自動で `1` に合わせます（日本語文字の幅 2 は維持）。幅 2 表示の端末・フォントをお使いの場合は `C-c k w`（または `(setq keisen-box-char-width 2)`）で切り替えられます。

### Windows 版 GUI Emacs で罫線がズレる場合

バッファの中身は正しい（端末にコピーすると揃う）のに Windows GUI 版 Emacs 上だけズレて見える場合、Emacs が `U+2500..U+257F`（罫線文字）の描画に日本語フォールバックフォント（MS ゴシック等・幅 2 相当）を使っているのが原因です。

WSL `-nw` や Markdown とファイル互換を保ったまま直すには、`init.el` に以下を追加して罫線ブロックを半角等幅フォント（`Cascadia Mono` や `Consolas`、あるいは半角罫線対応の日本語プログラミングフォント）に割り当ててください。

```elisp
;; Windows GUI Emacs で罫線文字を 1 桁幅の等幅フォントで描画する
(when (display-graphic-p)
  (set-fontset-font t '(#x2500 . #x257f)
                    (font-spec :family "Cascadia Mono"))) ; または "Consolas"
```

※ Emacs 上から `M-x keisen-check-font-width` でスペース・`─`・`あ` の実測ピクセル幅を確認でき、`M-x keisen-setup-gui-box-font` でその場ですぐにフォント割り当てを試せます。  
※ 逆に、Windows GUI Emacs 専用で日本語フォントの 2 桁幅罫線として扱いたい場合は `C-c k w`（または `(setq keisen-box-char-width 2)`）で切り替えられます。

## キーバインド一覧

| キー | コマンド | 動作 |
| --- | --- | --- |
| `M-x keisen-mode` | `keisen-mode` | 罫線モードの ON/OFF トグル |
| `M-x keisen-protect-mode` | `keisen-protect-mode` | 罫線保護のみ単独トグル |
| `C-<up/down/left/right>` | `keisen-arrow-*` | 罫線を描画（ペンが消去モード時は消去） |
| `C-S-<up/down/left/right>` | `keisen-erase-*` | 罫線を消去 |
| `C-c k p` / `n` / `b` / `f` | `keisen-draw-*` | `-nw` 向け描画（`repeat-mode` 対応） |
| `C-c k P` / `N` / `B` / `F` | `keisen-erase-*` | `-nw` 向け消去（`repeat-mode` 対応） |
| `C-c k <矢印>` / `S-<矢印>` | `keisen-draw-*` / `erase-*` | プレフィックス経由の描画 / 消去 |
| `C-c k e` | `keisen-toggle-pen` | `C-<矢印>` の動作を描画 ⇔ 消去で切替 |
| `C-c k s` | `keisen-cycle-style` | 線種を切替（細線 → 太線 → ASCII） |
| `C-c k 1` / `2` / `3` | `keisen-set-style-*` | 細線 / 太線 / ASCII を直接選択 |
| `C-c k t` | `keisen-protect-mode` | 罫線保護の ON/OFF トグル |
| `C-c k d` | `keisen-toggle-prevent-rule-deletion` | 罫線文字の誤削除ガード ON/OFF |
| `C-c k w` | `keisen-toggle-box-char-width` | 罫線文字の表示幅（1桁 ⇔ 2桁）を切替 |
| `C-c k x` | `keisen-draw-box` | 幅・高さを指定して矩形を描画 |
| `C-c k k` | `keisen-mode` | 罫線モードを終了 |
| `C-c k ?` | `keisen-help` | エコーエリアに簡易ヘルプ表示 |

## カスタマイズ変数

- `keisen-default-style`: 初期線種（`'thin` / `'thick` / `'ascii`、既定: `'thin`）
- `keisen-box-char-width`: Unicode 罫線文字の表示桁幅（`1` / `2` / `nil`、既定: `1`）
- `keisen-auto-enable-protect`: `keisen-mode` 有効化時に罫線保護を自動ONにするか（既定: `t`）
- `keisen-protect-prevent-rule-deletion`: BackSpace / Delete / `C-k` による罫線文字の誤削除を防ぐか（既定: `t`）
- `keisen-protect-ascii-pipe`: 全線種で `|`（Markdown テーブル等）を保護対象にするか（既定: `t`）
- `keisen-mode-line-language`: モードライン表示言語（`'japanese` / `'english`、既定: `'japanese`）
- `keisen-keymap-prefix`: `-nw` 向けプレフィックスキー（既定: `"C-c k"`）

## テストの実行

```bash
emacs --batch -L . -l keisen-mode-test.el -f ert-run-tests-batch-and-exit
```
