;;; keisen-mode-test.el --- ERT tests for keisen-mode -*- lexical-binding: t; -*-

;;; Commentary:
;; Automated test suite for `keisen-mode'.
;; Run with:
;;   emacs --batch -L . -l keisen-mode-test.el -f ert-run-tests-batch-and-exit

;;; Code:

(require 'ert)
(require 'keisen-mode)

(defvar quail-converting)

(defmacro keisen-test--with-buffer (initial-text &rest body)
  "Create a temporary buffer with INITIAL-TEXT and run BODY."
  (declare (indent 1))
  `(with-temp-buffer
     (insert ,initial-text)
     (goto-char (point-min))
     (keisen-mode 1)
     ,@body))

(defun keisen-test--column-of-char (line ch &optional occurrence)
  "Return visual column of OCCURRENCE-th (1-based) CH on 1-based LINE."
  (save-excursion
    (goto-char (point-min))
    (forward-line (1- line))
    (let ((eol (line-end-position))
          (target (or occurrence 1))
          (seen 0)
          col)
      (while (and (< (point) eol) (not col))
        (when (eql (char-after) ch)
          (setq seen (1+ seen))
          (when (= seen target)
            (setq col (current-column))))
        (forward-char 1))
      col)))

;;; 1. Mode toggle & mode-line indicator tests

(ert-deftest keisen-test-mode-toggle-and-lighter ()
  "Verify `keisen-mode' toggle, auto-protect, and mode-line lighter."
  (with-temp-buffer
    (should-not keisen-mode)
    (should-not keisen-protect-mode)
    (keisen-mode 1)
    (should keisen-mode)
    (should keisen-protect-mode)
    (should (string-match-p "罫線:細/保護" (keisen--mode-line-lighter)))
    ;; Style switch reflects in lighter
    (keisen-cycle-style)
    (should (eq keisen-style 'thick))
    (should (string-match-p "罫線:太/保護" (keisen--mode-line-lighter)))
    (keisen-cycle-style)
    (should (eq keisen-style 'ascii))
    (should (string-match-p "罫線:ASCII/保護" (keisen--mode-line-lighter)))
    ;; Pen toggle reflects in lighter
    (keisen-toggle-pen)
    (should (eq keisen-pen 'erase))
    (should (string-match-p "消去" (keisen--mode-line-lighter)))
    ;; Independent protect toggle while keisen-mode stays ON
    (keisen-protect-mode -1)
    (should keisen-mode)
    (should-not keisen-protect-mode)
    (should-not (string-match-p "保護" (keisen--mode-line-lighter)))
    ;; Turning keisen-mode off cleanly disables both
    (keisen-protect-mode 1)
    (keisen-mode -1)
    (should-not keisen-mode)
    (should-not keisen-protect-mode)
    ;; Standalone keisen-protect-mode shows its own lighter
    (keisen-protect-mode 1)
    (should (string-match-p "罫線保護" (keisen--protect-mode-line-lighter)))
    ;; English mode-line language
    (let ((keisen-mode-line-language 'english))
      (should (string-match-p "Keisen-P" (keisen--protect-mode-line-lighter)))
      (keisen-mode 1)
      (should (string-match-p "Keisen:thin/P" (keisen--mode-line-lighter))))))

;;; 2. Box drawing tests (thin, thick, mixed, ASCII)

(ert-deftest keisen-test-draw-thin-rectangle ()
  "Drawing right/down/left/up forms a closed thin Unicode box."
  (keisen-test--with-buffer ""
    (let ((w (keisen--style-width 'thin)))
      (keisen-draw-right 2)
      (keisen-draw-down 2)
      (keisen-draw-left 2)
      (keisen-draw-up 2)
      (should (equal (buffer-string)
                     (concat "┌─┐\n"
                             "│" (make-string w ?\s) "│\n"
                             "└─┘")))
      ;; Vertical walls share exact columns across all rows
      (should (= (keisen-test--column-of-char 1 ?┌)
                 (keisen-test--column-of-char 2 ?│ 1)
                 (keisen-test--column-of-char 3 ?└)))
      (should (= (keisen-test--column-of-char 1 ?┐)
                 (keisen-test--column-of-char 2 ?│ 2)
                 (keisen-test--column-of-char 3 ?┘))))))

(ert-deftest keisen-test-draw-thick-and-mixed-intersections ()
  "Thick outer box with thin inner divider produces proper mixed junctions."
  (keisen-test--with-buffer ""
    (let ((w (keisen--style-width 'thick)))
      (keisen-set-style 'thick)
      (keisen-draw-box 2 2)
      (should (equal (buffer-string)
                     (concat "┏━┓\n"
                             "┃" (make-string w ?\s) "┃\n"
                             "┗━┛")))
      ;; Move to middle of top border and draw a thin vertical divider downward
      (keisen-set-style 'thin)
      (goto-char (point-min))
      (move-to-column w)
      (keisen-draw-down 2)
      (should (equal (buffer-string)
                     (concat "┏┯┓\n"
                             "┃│┃\n"
                             "┗┷┛"))))))

(ert-deftest keisen-test-draw-ascii-box-and-cross ()
  "ASCII style draws `-', `|', `+' accurately including crossings."
  (keisen-test--with-buffer ""
    (keisen-set-style 'ascii)
    (keisen-draw-box 4 2)
    (should (equal (buffer-string)
                   (concat "+---+\n"
                           "|   |\n"
                           "+---+")))
    ;; Draw a vertical divider down the middle (col 2)
    (goto-char (point-min))
    (move-to-column 2)
    (keisen-draw-down 2)
    (should (equal (buffer-string)
                   (concat "+-+-+\n"
                           "| | |\n"
                           "+-+-+")))))

(ert-deftest keisen-test-draw-cross-and-erase-restores ()
  "Drawing a cross over a horizontal line and erasing it restores the line."
  (keisen-test--with-buffer ""
    (let ((w (keisen--style-width 'thin)))
      ;; Draw horizontal line on row 2: ───── (4 steps = 5 chars)
      (insert "\n")
      (keisen-draw-right 4)
      (should (equal (buffer-string) "\n─────"))
      ;; Start at row 1, col 2*w and draw straight down across row 2 to row 3
      (goto-char (point-min))
      (insert (make-string (* 2 w) ?\s))
      (keisen-draw-down 2)
      (should (equal (buffer-string)
                     (concat (make-string (* 2 w) ?\s) "│\n"
                             "──┼──\n"
                             (make-string (* 2 w) ?\s) "│")))
      ;; Now erase straight back up with C-S-up (2 steps)
      (keisen-erase-up 2)
      ;; Row 2 must be restored cleanly to ─────!
      (save-excursion
        (goto-char (point-min))
        (forward-line 1)
        (should (equal (buffer-substring (line-beginning-position) (line-end-position))
                       "─────")))
      ;; Rows 1 and 3 must have no box characters left
      (save-excursion
        (goto-char (point-min))
        (should-not (string-match-p "[│┼]" (buffer-substring (line-beginning-position) (line-end-position))))
        (forward-line 2)
        (should-not (string-match-p "[│┼]" (buffer-substring (line-beginning-position) (line-end-position))))))))

(ert-deftest keisen-test-erase-divider-and-preserve-text ()
  "Erasing a table divider restores top/bottom edges and preserves cell text."
  (keisen-test--with-buffer ""
    (let ((w (keisen--style-width 'thin)))
      ;; Build a 2-column table with a divider
      (keisen-draw-box 4 2)
      (goto-char (point-min))
      (move-to-column (* 2 w))
      (keisen-draw-down 2)
      ;; Verify divider created ┬ and ┴
      (should (eql (keisen--char-at 1 (* 2 w)) ?┬))
      (should (eql (keisen--char-at 2 (* 2 w)) ?│))
      (should (eql (keisen--char-at 3 (* 2 w)) ?┴))
      ;; Erase divider upward from (3, 2*w)
      (keisen-erase-up 2)
      (should (eql (keisen--char-at 1 (* 2 w)) ?─))
      (should (eql (keisen--char-at 2 (* 2 w)) ?\s))
      (should (eql (keisen--char-at 3 (* 2 w)) ?─))
      ;; Erasing over normal text leaves normal text untouched
      (goto-char (point-min))
      (forward-line 1)
      (move-to-column w)
      (let ((keisen--inhibit-protect t))
        (delete-char 1)
        (insert "A"))
      (keisen-erase-right 1)
      (should (eql (keisen--char-at 2 w) ?A)))))

(ert-deftest keisen-test-pen-toggle-for-nw ()
  "Toggling pen to `erase' makes `keisen-arrow-*' erase lines."
  (keisen-test--with-buffer ""
    (keisen-arrow-right 2)
    (should (equal (buffer-string) "───"))
    (keisen-toggle-pen)
    (keisen-arrow-left 2)
    (should-not (string-match-p "─" (buffer-string)))))

(ert-deftest keisen-test-boundary-stops-cleanly ()
  "Drawing up at line 1 or left at col 0 stops without error."
  (keisen-test--with-buffer ""
    (keisen-draw-up 1)
    (should (equal (buffer-string) ""))
    (keisen-draw-left 1)
    (should (equal (buffer-string) ""))))

;;; 3. Column-safe Japanese fullwidth & EAW=1/EAW=2 tests

(ert-deftest keisen-test-vertical-draw-through-japanese-preserves-columns ()
  "Drawing a vertical line through Japanese text keeps right columns aligned."
  (keisen-test--with-buffer "あいうえお\nあいうえお"
    ;; Column 1 is in the middle of 'あ' (cols 0..2).
    ;; Drawing ASCII '|' (width 1) at col 1 splits 'あ' -> " |いうえお".
    (keisen-set-style 'ascii)
    (goto-char (point-min))
    (move-to-column 1)
    ;; Using replace-columns directly via draw at col 1 on ASCII
    (keisen--replace-columns 1 1 1 "|")
    (should (equal (buffer-substring (line-beginning-position) (line-end-position))
                   " |いうえお"))
    ;; 'い' is still at column 2!
    (should (= (keisen-test--column-of-char 1 ?い) 2))
    (should (= (keisen-test--column-of-char 2 ?い) 2))))

(ert-deftest keisen-test-eaw-width-1-and-2-toggle ()
  "Default `keisen-box-char-width' sets box chars to width 1 while keeping kanji at 2.
Toggling width via `keisen-toggle-box-char-width' switches cleanly to width 2."
  (keisen-test--with-buffer ""
    (should (= (char-width ?─) 1))
    (should (= (char-width ?│) 1))
    (should (= (char-width ?あ) 2))
    (keisen-draw-box 13 4)
    ;; Move to row 2 inside box and type Japanese
    (goto-char (point-min))
    (forward-line 1)
    (forward-char 1)
    (insert " ああああ")
    (should (equal (buffer-string)
                   (concat "┌────────────┐\n"
                           "│ ああああ   │\n"
                           "│            │\n"
                           "│            │\n"
                           "└────────────┘")))
    (should (= (keisen-test--column-of-char 1 ?┐) 13))
    (should (= (keisen-test--column-of-char 2 ?│ 2) 13))
    (should (= (keisen-test--column-of-char 5 ?┘) 13)))
  ;; Width 2 mode (for legacy EAW=2 terminals/fonts)
  (let ((keisen-box-char-width 2))
    (keisen-test--with-buffer ""
      (should (= (char-width ?─) 2))
      (keisen-draw-box 2 2)
      (should (equal (buffer-string)
                     (concat "┌─┐\n"
                             "│  │\n"
                             "└─┘")))
      ;; Toggle back to 1
      (keisen-toggle-box-char-width)
      (should (= (char-width ?─) 1)))))

;;; 4. Rule Protection (罫線保護) tests

(ert-deftest keisen-test-protect-insert-ascii-and-japanese ()
  "Inserting ASCII and fullwidth Japanese chars keeps right wall fixed."
  (keisen-test--with-buffer "│          │"
    (let ((wall-col (keisen-test--column-of-char 1 ?│ 2)))
      ;; Move inside box (after left │)
      (goto-char (1+ (point-min)))
      (insert "abc")
      (should (equal (buffer-string) "│abc       │"))
      (should (= (keisen-test--column-of-char 1 ?│ 2) wall-col))
      ;; Insert Japanese (width 6)
      (insert "日本語")
      (should (equal (buffer-string) "│abc日本語 │"))
      (should (= (keisen-test--column-of-char 1 ?│ 2) wall-col))
      ;; Cursor stays right after '語'
      (should (eql (char-before) ?語)))))

(ert-deftest keisen-test-protect-insert-middle-of-text ()
  "Inserting in the middle of cell text shifts text into right padding."
  (keisen-test--with-buffer "│foobar    │"
    (let ((wall-col (keisen-test--column-of-char 1 ?│ 2)))
      ;; Point between 'foo' and 'bar'
      (search-forward "foo")
      (insert "XY")
      (should (equal (buffer-string) "│fooXYbar  │"))
      (should (= (keisen-test--column-of-char 1 ?│ 2) wall-col))
      (should (looking-at "bar")))))

(ert-deftest keisen-test-protect-delete-and-cursor-at-wall ()
  "Deleting text pads spaces before right wall and preserves point."
  (keisen-test--with-buffer "│あいう│"
    (let ((wall-col (keisen-test--column-of-char 1 ?│ 2)))
      ;; Place point immediately before right │
      (search-forward "あいう")
      (should (eql (char-after) ?│))
      ;; Delete 'う' (width 2) backward
      (keisen-protect-delete-backward 1)
      (should (equal (buffer-string) "│あい  │"))
      (should (= (keisen-test--column-of-char 1 ?│ 2) wall-col))
      ;; Crucial: point must stay BEFORE the 2 newly inserted spaces!
      (should (eql (char-before) ?い))
      (should (looking-at "  │"))
      ;; Delete 'い' backward again
      (keisen-protect-delete-backward 1)
      (should (equal (buffer-string) "│あ    │"))
      (should (eql (char-before) ?あ)))))

(ert-deftest keisen-test-protect-insufficient-space-fallback ()
  "When padding is insufficient, consume available space and allow overflow."
  (keisen-test--with-buffer "│abc │"
    ;; Only 1 space left; inserting 'あ' (width 2) removes 1 space and pushes wall by 1
    (search-forward "abc")
    (insert "あ")
    (should (equal (buffer-string) "│abcあ│"))
    ;; Now 0 spaces left; inserting 'Z' pushes wall by 1
    (insert "Z")
    (should (equal (buffer-string) "│abcあZ│"))))

(ert-deftest keisen-test-protect-fullwidth-space-split ()
  "A fullwidth space `　' before a wall splits cleanly into 1 ASCII space."
  (keisen-test--with-buffer "│ab　│"
    (let ((wall-col (keisen-test--column-of-char 1 ?│ 2)))
      (search-forward "ab")
      (insert "c")
      (should (equal (buffer-string) "│abc │"))
      (should (= (keisen-test--column-of-char 1 ?│ 2) wall-col)))))

(ert-deftest keisen-test-protect-side-by-side-boxes-and-markdown-table ()
  "Editing one column keeps its right wall and neighboring columns aligned."
  (keisen-test--with-buffer "| foo   | bar   |"
    (let ((pipe2 (keisen-test--column-of-char 1 ?| 2))
          (pipe3 (keisen-test--column-of-char 1 ?| 3)))
      (search-forward "foo")
      (insert "12")
      (should (equal (buffer-string) "| foo12 | bar   |"))
      (should (= (keisen-test--column-of-char 1 ?| 2) pipe2))
      (should (= (keisen-test--column-of-char 1 ?| 3) pipe3))
      ;; Now edit column 2
      (search-forward "bar")
      (insert "あ")
      (should (equal (buffer-string) "| foo12 | barあ |"))
      (should (= (keisen-test--column-of-char 1 ?| 3) pipe3)))))

(ert-deftest keisen-test-protect-deletion-guard-and-kill-line ()
  "Rule deletion guard blocks Backspace/Delete on rules and scopes `C-k'."
  (keisen-test--with-buffer "│foo bar  │ next"
    (let ((wall-col (keisen-test--column-of-char 1 ?│ 2)))
      ;; At start of cell, Backspace should NOT delete left │
      (goto-char (1+ (point-min)))
      (keisen-protect-delete-backward 1)
      (should (equal (buffer-string) "│foo bar  │ next"))
      ;; Right before right │, Delete should NOT delete right │
      (search-forward "foo bar  ")
      (should (eql (char-after) ?│))
      (keisen-protect-delete-forward 1)
      (should (equal (buffer-string) "│foo bar  │ next"))
      ;; C-k after "foo " kills only "bar  " and refills spaces, preserving right │
      (goto-char (point-min))
      (search-forward "foo ")
      (keisen-protect-kill-line)
      (should (equal (buffer-string) "│foo      │ next"))
      (should (= (keisen-test--column-of-char 1 ?│ 2) wall-col))
      ;; Disabling guard allows deleting left │
      (keisen-toggle-prevent-rule-deletion)
      (should-not keisen-protect-prevent-rule-deletion)
      (goto-char (1+ (point-min)))
      (keisen-protect-delete-backward 1)
      (should (equal (buffer-string) "foo      │ next")))))

(ert-deftest keisen-test-protect-multiline-and-undo ()
  "Multi-line edits skip protection; undo cleanly reverts edit + padding."
  (keisen-test--with-buffer "│ab    │"
    (buffer-enable-undo)
    (undo-boundary)
    (search-forward "ab")
    (insert "CD")
    (should (equal (buffer-string) "│abCD  │"))
    (undo-boundary)
    ;; Undo reverts both "CD" insertion and 2-space removal cleanly
    (undo)
    (should (equal (buffer-string) "│ab    │"))
    ;; Multi-line insert does not corrupt right wall
    (goto-char (point-min))
    (search-forward "ab")
    (insert "\n")
    (should (equal (buffer-string) "│ab\n    │"))))

(ert-deftest keisen-test-protect-skips-during-ime-preedit ()
  "Rule protection bypasses adjustments while Emacs IME is converting."
  (keisen-test--with-buffer "│ab    │"
    (let ((quail-converting t))
      (search-forward "ab")
      (insert "xy")
      ;; Spaces were NOT deleted while quail-converting is non-nil
      (should (equal (buffer-string) "│abxy    │")))))

(ert-deftest keisen-test-draw-box-around-japanese-and-edit ()
  "Drawing a box around existing Japanese text and editing it preserves layout."
  ;; Inner text " テスト" uses 1 + 6 = 7 cols; width 11 box has 10 inner cols
  (keisen-test--with-buffer "\n  テスト\n"
    (goto-char (point-min))
    (keisen-draw-box 11 2)
    ;; Verify walls align across all 3 rows and "テスト" is preserved
    (let ((right-col (keisen-test--column-of-char 1 ?┐)))
      (should (= right-col (keisen-test--column-of-char 2 ?│ 2)))
      (should (= right-col (keisen-test--column-of-char 3 ?┘)))
      (goto-char (point-min))
      (should (search-forward "テスト" nil t))
      ;; Append text inside the box; right wall must stay at right-col!
      (insert "OK")
      (should (= right-col (keisen-test--column-of-char 2 ?│ 2)))
      ;; Delete "OK" and "ト"; right wall must stay at right-col!
      (keisen-protect-delete-backward 3)
      (should (= right-col (keisen-test--column-of-char 2 ?│ 2))))))

(ert-deftest keisen-test-adjacent-boxes-do-not-auto-merge ()
  "Two adjacent boxes (`┐┌') remain independent unless connected."
  (keisen-test--with-buffer ""
    (let ((w (keisen--style-width 'thin)))
      ;; Draw first box at col 0..2*w
      (keisen-draw-box 2 2)
      ;; Move to col 3*w (immediately right of ┐) and draw second box
      (goto-char (point-min))
      (move-to-column (* 3 w))
      (keisen-draw-box 2 2)
      ;; First box's right corner must still be ┐ and second box's left corner ┌
      (should (eql (keisen--char-at 1 (* 2 w)) ?┐))
      (should (eql (keisen--char-at 1 (* 3 w)) ?┌))
      (should (eql (keisen--char-at 3 (* 2 w)) ?┘))
      (should (eql (keisen--char-at 3 (* 3 w)) ?└)))))

(ert-deftest keisen-test-keybindings-and-repeat-map ()
  "Verify GUI/`-nw' keybindings and `repeat-mode' metadata."
  (should (eq (lookup-key keisen-mode-map (kbd "C-<right>")) #'keisen-arrow-right))
  (should (eq (lookup-key keisen-mode-map (kbd "C-S-<right>")) #'keisen-erase-right))
  (should (eq (lookup-key keisen-mode-map (kbd "C-c k f")) #'keisen-draw-right))
  (should (eq (lookup-key keisen-mode-map (kbd "C-c k F")) #'keisen-erase-right))
  (should (eq (lookup-key keisen-mode-map (kbd "C-c k e")) #'keisen-toggle-pen))
  (should (eq (lookup-key keisen-mode-map (kbd "C-c k t")) #'keisen-protect-mode))
  (should (eq (get 'keisen-draw-right 'repeat-map) 'keisen-repeat-map))
  (should (eq (get 'keisen-erase-right 'repeat-map) 'keisen-repeat-map)))

(provide 'keisen-mode-test)
;;; keisen-mode-test.el ends here
