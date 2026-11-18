# 問題JSON v2 アプリ実装設計
2026-11-17／対象：Flutter（`lib/question_pack/`）＋Kotlin（`android/.../nanisini/`）

## 方針
- **表示と採点はDartの1か所だけ**に書く。アプリ内の練習とゲートで同じコードを使う。Kotlinは保存・出題の選択・ゲートの進行だけを担う。
- 既存の「問と答え」の文字問題（問題冊子）はそのまま残し、ゲートでは新形式と混ぜて出題する。
- 取り込みの検査は `tools/validate_cpq.py` と同じ規則をDartで実装し、`examples/` の同じファイルで両者の結果が一致することをテストで確認する。

## 構成
| 層 | ファイル | 役割 |
|---|---|---|
| Dart | `question_pack/normalize.dart` | 採点用の正規化（NFKC＝`unorm_dart`、空白、英字小文字）、数値入力の解析 |
| Dart | `question_pack/validator.dart` | 読み取り（包み紙の除去・途中切れ判定）、検査、AIへの修正依頼文 |
| Dart | `question_pack/model.dart` | 検査済みJSONから問題モデルを作る。出題単位（本文を共有する問題のまとまり）を作る |
| Dart | `question_pack/grading.dart` | 回答の型と採点。結果は `correct / partial / incorrect` とパーツ別の正誤 |
| Dart | `question_pack/prompt_builder.dart` | 作問プロンプトの組み立て（`prompts/GENERATE.md` と一致することをテストで確認） |
| Dart | `question_pack/player.dart` | 5方式の回答画面、出題単位の進行、答え合わせ画面 |
| Dart | `question_pack/gate_app.dart` | オーバーレイ用のFlutterアプリ（エントリーポイント `questionGateMain`） |
| Dart | `screens/question_pack_screens.dart` | 作問プロンプト作成、取り込み（貼り付け→検査→プレビュー→登録）、問題集の詳細、練習 |
| Kotlin | `QuestionPackStore.kt` | 問題集の保存（`filesDir/question_packs/<id>.json`＋一覧）、解答の集計 |
| Kotlin | `GateQuestionSelector.kt` | 文字問題と新形式の出題単位を合わせて、設定の数だけ選ぶ |
| Kotlin | `FlutterQuestionGate.kt` | オーバーレイ用FlutterEngineとFlutterView、`nanishini/gate` チャネル |

## 保存
- 取り込み時、Dartは検査に通ったJSONを**整形し直した文字列**（包み紙を除いたもの）としてKotlinに渡す。Kotlinは中身を解釈せずファイルに保存し、一覧（id・タイトル・試験名・問題数・作成日時）を設定に保存する。
- 問題集のidはUUID。既存の問題冊子と同じ「出題に使う冊子」の選択（`selectedQuestionBookIds`）に入れる。取り込んだ問題集は自動で選択状態にする。
- 解答の集計は問題集ごとに `問題id → {回数, 正解数}` を保存する（ゲートと練習の両方で記録）。
- 再取り込み時の同一判定はしない（未決定）。直したJSONは新しい問題集として登録し、古いものはユーザーが削除する。

## ゲート
1. 目的を入力して開始 → `GateQuestionSelector` が出題単位を選ぶ。
   - 文字問題は1問＝1単位。新形式は `passageId` が同じ問題のまとまり＝1単位、それ以外は1問＝1単位。
   - 設定の出題数（1・2・3・5）だけ単位を無作為に選ぶ。本文のまとまりは全問出す（数は1単位として数える）。
2. 単位を順に表示。文字問題は既存のKotlinオーバーレイ、新形式は `FlutterQuestionGate`。
3. `FlutterQuestionGate`：初回にFlutterEngineを作り `questionGateMain` を実行して保持。Dartは起動すると `ready` を送る。Kotlinは `show`（単位のJSON、目的、アプリ名、最後の単位か）を送り、Dartは解答→答え合わせ→ボタンで `completed`（問題ごとの結果）を返す。
4. FlutterViewは既存の戻るボタンを無効にする全画面ルートに入れて、既存のオーバーレイと同じ窓として表示する。キーボード用に `SOFT_INPUT_ADJUST_RESIZE` を指定。
5. **失敗しても使えなくしない**：エンジンの初期化失敗、4秒以内に `ready` がない、単位の解釈に失敗した場合は、「問題を表示できませんでした」の画面から対象アプリを開けるようにする。
6. 時間切れ時の再出題（既存）は、同じ単位を同じ方法で出す。

## 回答画面（5方式）
| 方式 | 操作 | 未回答の判定 |
|---|---|---|
| single | 選択肢を1つ選ぶ（記号A〜はアプリが付ける） | 未選択 |
| multiple | チェックボックス | 0個 |
| input | 空欄ごとの入力欄（数値は数字キーボード、単位を横に表示） | 空欄あり |
| table | 横スクロールできる表。入力セル・数値セル・選択セル（ドロップダウン） | 入力セルに空欄あり |
| order | 並び替え（各項目の↑↓ボタン）。初期順は正解と必ず異なる | なし |
| group | 各項目にグループのボタン | 未分類あり |
| fill | 本文に番号付きの空欄。空欄ごとに語群から選ぶ | 空欄あり |

- 選択肢・並べ替え・分類の項目・語群は出題ごとに並べ替える。
- 答え合わせ画面：結果、自分の回答と正解（表はセルごと、複数選択は過不足）、解説。
- 解放の条件は答え合わせの表示（正解は不要）。

## 検証
- Dart単体テスト：正規化、検査（`examples/` と `trials/outputs/` の全ファイルでPython版とエラーコードが一致）、モデル、採点（全方式の正解・部分正解・不正解・表記ゆれ・誤差）、プロンプトの一致。
- Widgetテスト：取り込み画面（エラー表示・修正依頼文・プレビュー）、5方式の回答→答え合わせ。
- Kotlin単体テスト：出題単位の選択、問題集の保存。
- `flutter analyze`、`flutter test`、`flutter build apk --debug`。
- 実機確認（最後にまとめて）：ゲートでのFlutter表示、キーボード、戻るボタン、時間切れ時の再出題、アプリの切り替え・ロック中の動作。
