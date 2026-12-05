# Checkpoint：問題JSON形式 v2 設計セット（v0.2）
作成：2026-11-17／状態：**アプリに実装済み（実機確認は未実施）**／前版：`../v0.1/`／実装設計：`docs/IMPLEMENTATION.md`

## 製品上の位置づけ
チェックポイントの最大の特性は、**問題のJSONをアプリ内で作らず、ユーザーが自分で契約しているAIで作れる**こと。
そのため、この形式は「弱いモデルでも壊れにくく、壊れても必ず検出してAIに直させられる」ことを最優先に設計した。

## 会話で決めた前提（2026-11-17）
1. JSONを取り込むだけで問題が完成する（アプリ内で編集しない）。
2. 音声と画像は当面扱わない。
3. 回答方式は5つだけ：①単一選択 ②複数選択 ③テキスト・数値入力 ④表入力 ⑤操作式（並べ替え・分類・語群穴埋め）。自己採点はなし。図の領域選択もなし。
4. 試験への近さを優先する（表のセルで選択に対応、共通の本文に対応）。
- 1問あたりの難しさ・大きさの上限は決めない（人と理解度で変わるため）。
- 本文を共有する問題はまとめて出題する。

## ファイル
| ファイル | 内容 |
|---|---|
| `docs/AI_FAILURE_ANALYSIS.md` | AIの特性の調査（出典付き）、想定される失敗、対策、設計原則 |
| `formats/FORMAT_GUIDE.md` | 形式の説明、アプリが必ず行うこと、v0.1からの変更 |
| `formats/checkpoint-question-pack.v2.schema.json` | JSON Schema（draft 2020-12）。形の検査用 |
| `docs/IMPORT_VALIDATION.md` | 取り込み時の検査規則、エラー・警告の一覧、検証結果 |
| `tools/validate_cpq.py` | 検査規則の参照実装。`python -I tools/validate_cpq.py <file> --fix-prompt` |
| `prompts/GENERATE.md` | ユーザーがAIに貼る作問用プロンプト（共通部分＋形式別ブロック） |
| `prompts/VERIFY.md` | 別のAIで答えを検算する確認用プロンプト |
| `examples/sample-all-types.cpq.json` | 全形式・共通本文・選択肢リストを含む正しい例 |
| `examples/broken/` | 弱いモデルが出しそうな誤りの例（検査の動作確認用） |
| `docs/IMPLEMENTATION.md` | アプリ実装の設計（Dart・Kotlinの構成、ゲート、保存） |
| `tools/gen_prompt_templates.py` | GENERATE.md からアプリ内のプロンプト定数を生成 |
| `tools/export_expected_codes.py` | Dart版検査のテストが使う期待値を Python版から出力 |
| `trials/` | 作問プロンプトの試験（組み立てスクリプト、渡したプロンプト、AIの出力、結果） |

## 検証
- `tools/validate_cpq.py` を `examples/` の全ファイルで実行し、想定どおりの結果を確認（`docs/IMPORT_VALIDATION.md` 末尾）。
- JSON Schema自体の妥当性と、正しい例がスキーマに通ることを `jsonschema` で確認。
- Claude Haikuで作問プロンプトを試験（`trials/RESULTS.md`）。形式エラー0。内容の問題3件と、修正時のずるい直し方1件を見つけ、プロンプトと検査を直して再試験で解消を確認。
- **未実施**：ChatGPT・Geminiのチャット画面（無料版・小型モデルを含む）での試験。ユーザーが自分のアカウントで行う必要がある。

## 未決定
- 同じ問題集を直して再取り込みしたときの扱い（`id` で履歴を引き継ぐ想定だが、問題集の同一性の判定方法は未定）。
- 複数のJSONを1つの問題集にまとめる方法（10問ずつ作って合体する場合）。
- アプリの「作問プロンプトをコピー」ボタンの画面設計。
