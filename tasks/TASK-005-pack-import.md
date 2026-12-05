# TASK-005：問題集ファイルの取り込み
状態：実装済み・実機確認待ち
作業担当：Claude Code
基準ブランチ・コミット：claude/mockups-html-new-ui-3393ab／160aca4

## 背景と目的
外部のエディタや生成AIで作った問題集（.cpq.json）を、端末で確かめてから取り込み、6方式の回答画面（TASK-004）で解けるようにする。
## 現状と根拠
コード確認。`lib/question_engine/repository.dart` は preview（保存しない）と save（新規のみ、置き換えは版が新しい時だけ、原子的な rename）を持つが、一覧・削除と画面はなかった。既存の「問題を一括登録」「AIで問題を作る」は旧形式（問題文と答えの文字列）で、ファイル選択はなかった。
## 期待する動作
QUESTION_ENGINE_SPEC §4・インポート安全基準。ファイルを選ぶか JSON を貼り付ける → 検証（だめなら場所と理由、保存しない）→ プレビュー（題名、問題数、形式ごとの数、作者・出典・利用許諾・試験、最初の問題）→ 作者・出典・利用許諾の確認 → 保存。
- 同じ packId で版が同じか古い時は取り込まない。版が新しい時は置き換えを明示する。
- 端末の中だけに保存し、送信しない。外部URLを読まない。
- ファイル選択は Android の標準のファイル選択（Storage Access Framework）。新しい権限なし。10MB を超えたら読むのをやめる。UTF-8 以外は理由を出して止める。
- 問題集タブに「取り込んだ問題集」を出し、解く・削除（確認あり）ができる。
## 変更範囲
`lib/question_player/pack_import_screen.dart`、問題集タブ、`QuestionPackRepository.list／delete`、ブリッジ（`pickQuestionPackFile`、`questionPackDirectory`）、`QuestionPackFilePicker.kt`、`MainActivity.onActivityResult`。
扱わない：外部Web作問エディタ、CSV取り込み、生成AI向けの作問指示文の更新、画像・音声付きの .cpqpack、回答の保存と道への反映（TASK-006）。
## 未決定事項
なし（D-047）。
## 完成条件
見本ファイルを選んで取り込み、一覧から解けること。不正なファイル・重複・UTF-8 以外で保存されないこと。確認するまで保存しないこと。
## 検証
`test/pack_import_test.dart`、`QuestionPackFilePickerTest`。Pixel 7a でファイル選択（ダウンロード・Google ドライブ）、キャンセル、大きなファイル、取り込み後の一覧・解く・削除。
## 結果
docs/VALIDATION.md「TASK-005」を参照。
