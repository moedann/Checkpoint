# Checkpoint Question Pack 形式 v2（試案）
2026-11-17／入口は `*.cpq.json`（UTF-8のJSON）の1種類だけ。スキーマ：`checkpoint-question-pack.v2.schema.json`。

## 原則
1. **取り込むだけで問題が完成する。** 表示と採点に必要な情報はすべてJSONに書く。アプリ内で編集しない。外部URLや画像は参照しない。
2. **正解は形で表す。IDで指さない。**
3. **書き方は1つのことに1つだけ。**
4. アプリは試験ごとの専用コードを持たない。勘定科目の一覧なども `choiceSets` でJSONに書く。

## 全体
| キー | 必須 | 内容 |
|---|---|---|
| `format` | ○ | 常に `"checkpoint-question-pack"` |
| `version` | ○ | 常に数値の `2` |
| `title` | ○ | 問題集の名前 |
| `exam` | ○ | 試験名・科目（自由記述） |
| `questionCount` | ○ | `questions` の件数。省略や途中切れの検出に使う |
| `passages` |  | 共通の本文 `[{id, text}]` |
| `choiceSets` |  | 共通の選択肢リスト `[{id, choices[]}]` |
| `questions` | ○ | 問題の配列 |

## 問題（全形式共通）
| キー | 必須 | 内容 |
|---|---|---|
| `id` | ○ | 問題集の中で重複しない短い文字列（`q1` 等）。再取り込み時に履歴を結び付ける |
| `type` | ○ | `single` `multiple` `input` `table` `order` `group` `fill` |
| `passageId` |  | `passages` のID。同じ本文の問題はまとめて出題する |
| `question` | ○ | 問題文 |
| `explanation` | ○ | 答え合わせ画面の解説。AIには答えより先に書かせる |

## 形式別
| 回答方式 | `type` | 答えの書き方 | 採点 |
|---|---|---|---|
| ①単一選択 | `single` | `options: [{text, correct}]`。`correct: true` はちょうど1つ | 選んだものが正解か |
| ②複数選択 | `multiple` | 同上。`true` は1つ以上 | 選んだ組み合わせが正解と完全一致か。過不足を表示 |
| ③テキスト・数値入力 | `input` | `blanks: [{label?, answers[]}` または `{label?, number, tolerance?, unit?}]` | 文字：正規化後に `answers` のどれかと一致。数値：`|入力 − number| ≤ tolerance`（既定0） |
| ④表入力 | `table` | `columns[]`、`rows[][]`。セルは 文字列（固定）／`{answers[]}`／`{number, tolerance?}`／`{answer, choices[]}`／`{answer, choiceSetId}` | 入力セルごとに採点。全一致と、セル別の結果を表示 |
| ⑤操作式：並べ替え | `order` | `items[]` を正しい順に書く | 順番が完全一致か |
| ⑤操作式：分類 | `group` | `groups: [{name, items[]}]` | 各項目が正しいグループに入っているか |
| ⑤操作式：語群穴埋め | `fill` | `text` の中に `[[正解]]`、誤りの語は `extraWords[]` | 空欄ごとに語が一致するか |

## アプリが必ず行うこと
- **並べ替えて出題する**：選択肢、並べ替えの項目（正解の順と同じにならないように）、分類の項目、語群。AIが書いた順番は意味を持たない（正解の位置の偏り対策）。
- **選択肢の記号（ア・イ・ウ…）はアプリが付ける。**
- **文字の正規化**：Unicode NFKC、前後の空白除去、連続空白を1つにまとめる、英字の大文字小文字を区別しない。これ以外の表記ゆれは `answers` にすべて書く。
- **数値の入力**：全角数字・桁区切りカンマは受け付けて数値にする。単位は入力させない（`unit` を入力欄の横に表示）。
- `passageId` が同じ問題は1セットとしてまとめて出題し、出題数の設定より優先する。答え合わせはセットの最後にまとめる。

## v0.1からの変更
| v0.1 | v2 |
|---|---|
| `formatVersion: "1.0.0"` | `format` + `version: 2` |
| `single_choice` 等。正解は `answerKey.optionId` でID参照 | `single` 等。正解は `correct: true` |
| `entry` / `grid` / `interaction(ordering, grouping)` / `word_bank` | `input` / `table` / `order` / `group` / `fill` |
| `self_review` | 削除（会話での決定） |
| `stimulus`（画像・音声）、`.cpqpack`（ZIP） | 削除（当面扱わない） |
| 共通本文は将来拡張 | `passages` + `passageId` |
| 表のセルは文字・数値のみ | 選択セル、`choiceSets` を追加 |
| `prompt` | `question` |

## 改版の方針
- 互換性のない変更は `version` を上げる。アプリは知らない `version` を取り込まず、更新を案内する。
- 未知のキーはエラーにする（AIのキー名の書き間違いを見逃さないため）。キーを追加するときも `version` を上げる。
