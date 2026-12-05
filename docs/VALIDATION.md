# 検証計画と記録
実行記録は`docs/log/VALIDATION_LOG.md`へ追記する。このファイルは検証方法と記録テンプレートだけを持つ（docs/CONTEXT_RULES.md）。

## 環境確認
Flutter/Dart、JDK、Android SDK、Gradleの実際の版と利用可能性を記録。リポジトリの設定と整合させる。
候補コマンド：`flutter analyze`、`flutter test`、`flutter build apk --debug`。
Kotlin検証は実在するモジュール・テストを確認してGradleタスクを選ぶ。SDKがない環境では実行不能と記録する。

## アプリ横断の主シナリオ
1. 帰還点を「数学の宿題」に設定。
2. YouTubeで「二次関数の解説を見る」、予定時間を設定。
3. Chromeへ移動し「続き」を選択。
4. 同じセッションID、目的、帰還点、計測方式に沿った残り時間が維持される。
5. HOME→ロック→再開時に、決定した時間計測・表示仕様どおりに動く。
6. 時間終了後に目的を再提示。達成を選び、帰還点の提示からHOMEへ移動。
実際に勉強へ戻ったかは、本人の別報告として記録する。

## 境界シナリオ
別目的で開く／開かない／延長／脱線／イベント重複／除外アプリ／通話／通知拒否／権限解除／サービス再生成。
時間を短くして10回連続の起動・終了を確認。ロック中や通話中の割込み、二重表示、時間のリセットを確認する。
前面時間方式を採用した場合はHOME・ロック・除外・確認画面中の計測が決定と一致するかを重点確認。

## 記録テンプレート
- 日時・タスクID：
- コミット／未コミット差分：
- 端末・Android・APK版・ビルド元：
- 区分：自動／ビルド／実機／本人感想
- 手順またはコマンド：
- 期待結果：
- 実際の結果とログ：
- 判定：合格／不合格／未実施
- 残課題と次の対応：
## GitHub初回保存（2026-10-12／Codex）
- 対象：main、c094e0206a77c2c8e2e78148fb04be927116fe05。
- gh repo create moedann/Checkpoint --private：成功。
- git push -u origin main：成功。
- git rev-parse HEAD と git ls-remote origin refs/heads/main：同じコミットを確認。
- 保存対象の既知のトークン・秘密鍵パターン検索：該当なし。署名鍵・.env・*.hprofは除外。
- アプリの解析・テスト・APKビルド・実機確認：未実施（GitHub接続のみの作業）。

## Codex Cloudセットアップ検証（2026-10-12）
- 基準：main・2852d33f9bf40906a5a980ba728093e4b8e204d2。製品コード・ロックファイルの変更なしとのCodex報告。
- 担当：Codex Cloudが実行、Workが画面上の結果報告をレビュー。Workからの独立再実行はしていない。
- 環境：Flutter 3.44.0／Dart 3.12.0、JDK 17.0.20.1、Android SDK 36、Build Tools 35/36、NDK 28.2.13676358、Gradle 8.11.1。
- 保存用導入スクリプト再実行：成功。凍結した依存取得：成功、ロックファイル変更なし。
- Flutter既存テスト：14件すべて成功。
- Flutter解析：完走。既存コードの情報レベル指摘16件、終了コード1。解析成功とは扱わない。
- Android通常設定：Kotlin単体テスト32件成功、デバッグAPK生成・署名検証成功。Kotlinの環境側バージョン上書きは使用していない。
- 切り分け：初期Flutter 3.38.5はロック内のSDK依存に不一致→環境のFlutterを3.44.0へ変更。コンパイラ不足→JDK 17導入。追加JDKの証明書エラー→環境提供のシステム信頼ストアを指定。TLS検証は維持。
- 接続先：パッケージマネージャーの既定許可＋storage.googleapis.com・maven.google.com。環境公開後に接続反映を確認。
- 残課題：Kotlinの宣言1.8.22とログ上の実効2.0.0の差、互換性警告、解析指摘。修正は別タスク。
- Pixel 7a実機・権限・他アプリ上のオーバーレイ・ライフサイクル：未実施。
- 詳細報告：https://chatgpt.com/local/01a12d51-c03b-77c2-b3d5-5b41204840fb?hostId=local

## TASK-FLOW-001：ブラウザ経由の依頼・受領確認（2026-10-12）
- 依頼基準：8bb2c26143b21606116da3a448b14d1e6db5098f。Codex実行HEAD：27599e572e70e7fb2c2371e2b505589f1664682f、ブランチwork。
- 成功：新規タスク送信→Codex起動→シェル読み取り→結果報告。Workから基準文書の抜粋を追加送信し、Codexが受領してローカル版と区別できたことも確認。
- Codex報告：開始・終了ともgit status --shortは空。Flutterの保持済み実行ファイルと版情報は3.44.0。java／javacは17.0.20.1。FlutterのPATH設定は別途保持された起動手順の有効化が必要。
- 失敗：git ls-remoteの通常Git接続でproxy port8080へ接続できず、リモート照合・fetchは未実施。Git同期成功とは扱わない。
- Work独立確認：GitHub接続で8bb2c26のWORKFLOW・STATUSを取得。GitHubのコミット比較で27599e5から8bb2c26は祖先関係あり、変更はSTATUS・WORKFLOWのみ。製品コードの差分なし。
- ソースの受け渡し・適用、実装後差分の保存、最新HEADでのテストは今回の検証範囲外。解析・テスト・APKビルドの再実行なし。
- 実行報告：https://chatgpt.com/local/01a12e80-b499-7233-922c-dc17127190fa

## TASK-003（2026-10-12）
対象：main 479cc4bcef750e475e3f228d58a4a150cb6e84a5からのtask-003-question-core-20261012差分。
環境：Linux x64、Flutter 3.44.0（559ffa3f75）、Dart 3.12.0。SDKは作業用一時領域に導入。
Flutterのフォント3個はGoogle Fontsの同名公開ファイルを取得し、Git blob SHAが基準コミットの各ファイルと一致することを確認。元ファイルは変更しない。

| 検証 | 実行 | 結果 |
|---|---|---|
| Flutter依存解決 | flutter pub get | 成功。unorm_dart 0.3.3のみ追加 |
| Flutter全テスト | flutter test --no-pub --reporter expanded | 成功、45件（既存14＋新規31） |
| 追加範囲の解析 | flutter analyze --no-pub lib/question_engine test/question_engine_test.dart | 成功、No issues found |
| 全体解析 | flutter analyze --no-pub | info16件で終了1。全件が未変更review_questions_screen.dartに所在。errors/warningsなし |
| JSON形式 | Python jsonschema Draft202012Validator.check_schema＋fixture validate | 成功、10問 |
| schema同期 | Pythonでschema_data.dartのraw JSONと公開schemaを比較 | 成功 |
| 差分空白 | git diff --check | 成功 |
| Kotlin/Gradle | 未実行 | Android SDK・Gradle実行環境なし。Kotlinは未変更 |
| APK・実機 | 未実行 | UI／ゲートは未接続、実機なし |

新規31件は10問の採点、正答IDの順序独立、誤答・部分正解、NFKC・trim・case設定、数値形式・絶対/相対許容差、表のセル別採点、順序/分類/語群対応、自己採点と未評価の区別、JSON往復・不変性、不正データ・ID/キー参照・上限、保存の重複/競合・版更新/同時インスタンス/読込失敗/最大長IDを含む。
最初の試験でfixtureのfield IDをcalcとしたテスト側の誤りを検出し、正しいcalculationに訂正。最終実行は45件成功。
Dart 3.7.2でも同じ31件をpackage:testの一時ハーネスで先行実行したが、上表の正式結果は元のFlutterテストファイルを使った3.44.0での実行。

注意：取り組み・採点成功と答え合わせ確認、他アプリ利用解放、学習効果を分ける。今回の結果から6方式の実機操作や188資格への対応を検証済みとは扱わない。

## UI設計 v0.1（2026-11-14／Claude Code）
- 対象：claude/session-a07de9、基準479cc4b。文書とHTMLの追加のみ。
- 実行：コントラスト比をWCAG 2.xの式でスクリプト計算（結果は design/ui/v0.1/UI_DESIGN.md §6.1）。mockups.html をブラウザで表示し、8画面がライト表示で崩れないことを目視確認。ダーク切替の表示は未確認。
- 未実施：Flutter解析・テスト、Kotlinテスト、APKビルド、Pixel 7a実機（製品コード変更なしのため）。
- 行番号の根拠は479cc4b時点。実装着手時に再確認する。

## UI設計 v0.2（2026-11-14／Claude Code）
- 対象：claude/session-a07de9、基準479cc4b。文書・HTML・SVGの追加のみ。
- 実行：`design/ui/v0.2/mockups.html` をEdgeのヘッドレス描画で画像化し、15画面の昼表示と、C・Dの夜表示に崩れがないことを目視。A・Bの夜表示は未確認。配色のコントラスト比を計算（v0.2 §3.1。一部の夜の組み合わせは未計算と明記）。
- 未実施：Flutter解析・テスト、Kotlinテスト、APKビルド、Pixel 7a実機（製品コード変更なしのため）。

## UI設計 v0.2 段階A＋B（2026-11-15）
- 基準：claude/mockups-html-new-ui-3393ab・479cc4b（未コミット差分で検証）。担当：Claude Code（ローカルWindows）。
- 環境：Flutter 3.44.8、JDK 17（C:/Program Files/Java/jdk-17）、Android SDK（ローカル）。
- `flutter analyze`：情報レベル16件、警告・エラー0件。16件はすべて既存の review_questions_screen.dart（変更前と同数）。終了コード1のため解析成功とは扱わない。
- `flutter test`：19件すべて成功（既存14件を新UIに合わせて更新＋旅のロジック4件・ホーム1件追加）。ホームのテストは360×760相当で実行。
- `flutter build apk --debug`：成功（app-debug.apk）。その後 StudyLog の保存形式を変更したため、最終状態のAPKは再生成していない。
- `gradlew :app:testDebugUnitTest`：35件すべて成功（既存32件＋StudyLog 3件）。最終状態の Kotlin をコンパイル済み。
- 途中で見つけて直したもの：StudyLog が org.json を使い JVM 単体テストで失敗→タブ区切りに変更。設定の行が装飾の箱の上にあり押した表示が見えない→Material に変更。ホームの切符が広い画面で画面外に出る→モックと同じく山の絵に重ねる配置に変更。
- 未実施：実機（Pixel 7a）での表示・昼夜・文字200%・TalkBack、開く前のオーバーレイで答えた結果がホームの道と記録に反映されること、既存データ（回答済みの問題）が「理解できた」0として表示されること。

### 追補：モックとの相違の詰め（2026-11-15）
- `flutter test`：20件すべて成功（今週の「戻ると選んだ」の集計1件を追加、記録画面の行を確認）。
- `flutter analyze`：既存の情報16件のみ（新規の指摘なし）。
- `gradlew :app:testDebugUnitTest`：37件すべて成功（既存回答の推定・戻る記録の2件を追加）。1回目は flutter test と同時実行で失敗、単独の再実行で成功。失敗の原因は特定していない。
- APKは再生成していない。実機で、時間切れの［戻る］が記録に数えられること、延長回数、書体の見え方は未確認。

### 追補：ホームの「いまのチェックポイント」と候補の追加（2026-11-15）
- `flutter test`：21件すべて成功（利用中だけ表示・検定名で補わないことの確認1件を追加）。`flutter analyze`：既存の情報16件のみ。
- `gradlew :app:testDebugUnitTest`：39件すべて成功（ReturnPointPresets 2件を追加）。単独実行。
- `flutter build apk --debug`：成功。最終状態のコードでビルド。
- 実機未確認：開く前の画面に「（検定名）の勉強」が先頭に出て選択済みにならないこと、利用中にホームへ戻ると戻る場所が表示されること、時間切れの［戻る］が記録に数えられること。

## 統合と段階C（2026-11-15）
- 統合後（TASK-003・販売計画のマージ後）：`flutter test` 52件成功、`flutter analyze` は既存の情報16件のみ。
- 段階C後：`flutter test` 53件すべて成功（設定で頻度を選ぶ1件を追加）。`flutter analyze` は既存の情報16件のみ。
- `gradlew :app:testDebugUnitTest`：42件すべて成功（ReviewFrequency 3件を追加）。単独実行。
- `flutter build apk --debug`：成功。最終状態のコードでビルド。
- 実機未確認（AGENTS.md の必須確認）：開く前の1問→［使う］で目的・時間へ進むこと、［勉強を続ける］［今は開かない］でHOMEへ戻りセッションが残らないこと、30分以内の2回目は問題が出ないこと、問題表示中のアプリ切替・HOME・ロック・再開、時間切れ・延長で問題が出ないこと、サービス再生成。

## 段階D（2026-11-15）
- `flutter test`：53件すべて成功。`flutter analyze`：既存の情報16件のみ。
- `gradlew :app:testDebugUnitTest`：45件すべて成功（ExpirationChoices 2件、OverlayPalette の昼夜コントラスト比 1件を追加）。flutter test と同時実行だったが成功。
- `flutter build apk --debug`：成功。最終状態のコードでビルド。
- 実機未確認（すべての実装の後にまとめて確認）：時間切れ3択の表示、+3／+5／+10分の延長でタイマーと通知が続くこと、達成・脱線で戻る画面が出て［アプリを閉じる］で HOME、［戻って1問解く］でこのアプリが開くこと、戻る画面の表示中のロック・アプリ切替、確認画面の昼／夜の配色、記録の「戻ると選んだ」「延長した」が増えること。

## 時間の扱い D-005〜D-008（2026-11-15）
- `gradlew :app:testDebugUnitTest`：52件すべて成功（SessionManager の前面時間4件に置き換え、SessionPersistence 5件を追加）。単独実行。
- `flutter test`：53件すべて成功。`flutter analyze`：既存の情報16件のみ。
- `flutter build apk --debug`：1回目は終了コード4で失敗（残った出力は KGP 版の警告のみで原因を特定できず）。コード変更なしの再実行で成功。最終状態のコードでビルド。
- 実機未確認（すべての実装の後にまとめて確認）：対象アプリを閉じている間に残り時間が減らないこと、通知の「止まっています」表示と再開時のカウント、確認画面の表示中に時間が進まないこと、サービス再生成（設定でユーザー補助を切って戻す）後にセッションが止まった状態で戻ること、端末再起動後はセッションが戻らず戻る場所だけ残ること、ロック中に時間が進まないこと。

## 段階E：切替の確認 C-4（2026-11-15）
- `gradlew :app:testDebugUnitTest`：59件すべて成功（SessionManager の切替5件、SwitchChoices 2件を追加）。単独実行。
- `flutter test`：53件すべて成功（Dart の変更なし）。
- `flutter build apk --debug`：成功。最終状態のコードでビルド。
- 実機未確認（すべての実装の後にまとめて確認）：YouTube で利用中に X を開くと確認が出ること、［続きとして使う］で問題が出ず残り時間が続き通知のアプリ名が変わること、［別の目的で使う］で前のセッションが終わり1問→目的と時間へ進むこと、［今は開かない］で HOME へ戻り前のセッションが残ること、同じアプリへ戻る時に出ないこと、確認の表示中に時間が進まないこと、確認の表示中のロック・HOME、続きの後に元のアプリを開くと再び確認が出ること、サービス再生成後の候補。

## TASK-004：6方式の回答画面（2026-11-15）
- `flutter test test/question_player_test.dart`：12件すべて成功（単一・複数・入力・数値・表・並べ替え（↑↓）・分類・語群・自己採点2件・練習画面・同梱見本の一致）。
- `flutter test`：65件すべて成功。`flutter analyze`：既存の情報16件のみ（新しいコードの指摘なし）。
- `flutter build apk --debug`：成功（見本を asset として同梱）。最終状態のコードでビルド。
- Kotlin の変更なし。
- 実機未確認（すべての実装の後にまとめて確認）：見本10問を最後まで解けること、キーボード表示中に入力欄と［答える］が隠れないこと、表の横スクロール、並べ替えのドラッグと↑↓、TalkBack での選択肢・並べ替えの読み上げ、夜の配色。

## TASK-005：問題集ファイルの取り込み（2026-11-15）
- `flutter test test/pack_import_test.dart`：10件すべて成功（BOM、形式の誤り、壊れた JSON・UTF-8 以外、版の判定、一覧と削除、貼り付け→確認→保存、同じ版は拒否、新しい版で置き換え、不正なら保存しない、ファイル選択のキャンセル・大きすぎ・成功）。
- `flutter test`：75件すべて成功。`flutter analyze`：既存の情報16件のみ。
- `gradlew :app:testDebugUnitTest`：61件すべて成功（QuestionPackFilePicker の上限読み 2件を追加）。
- `flutter build apk --debug`：成功。最終状態のコードでビルド。
- 実機未確認（すべての実装の後にまとめて確認）：ファイル選択画面が開くこと（ダウンロード・Google ドライブ）、キャンセルで元の画面に戻ること、10MB を超えるファイルで止まること、取り込み後に一覧に出て解けること、削除の確認、アプリを入れ直さずに再起動しても一覧が残ること。

## TASK-006：取り込んだ問題集を旅の道と開く前の1問につなぐ（2026-11-15）
- `flutter test test/task006_test.dart`：8件すべて成功（理解できたの判定、IDの往復、道への合算と未使用時の除外・未理解の優先、全画面の1問：答えて使う／答えずに今は開かない／問題がない・要求がない時は止めない、ホームの1問で6方式を解いて記録）。
- `flutter test`：83件すべて成功。1回目の全体実行で TASK-005 の取り込みテスト1件が失敗（単独では成功、並列実行で重い時にファイルの読み込みが200msの待ちに間に合わない）。待ち方を実時間と画面の更新の繰り返しに直し、全体の再実行で成功。`flutter analyze`：既存の情報16件のみ。
- `gradlew :app:testDebugUnitTest`：65件すべて成功（PackIndex 4件を追加）。
- `flutter build apk --debug`：成功（GateActivity を含む）。テストの待ち方の修正はビルドの後だが、アプリのコードは変えていない。
- 実機未確認（次にまとめて確認）：開く前に取り込んだ問題が選ばれた時の全画面の起動時間、［使う］で対象アプリに戻り目的と時間が1回だけ出ること、［勉強を続ける］［今は開かない］で HOME、全画面で戻るキー・HOME を押した時、全画面の表示中のロック・通知、取り込み・削除後に「使用する問題冊子」と道が変わること。

## 実機確認の手順（2026-11-15）
- 段階A〜E・D-005〜D-008・TASK-004〜006 の実機未確認の項目を docs/DEVICE_CHECK_PIXEL7A.md にまとめた（S・T・X・E・R・Q・I・G・U の64項目）。未実施。結果はこの節の下に転記する。

## 実機確認の途中で出た指摘と修正（2026-11-17）
ユーザーが Pixel 7a で試した結果（手順 docs/DEVICE_CHECK_PIXEL7A.md の項目ごとの判定は未記入）。
1. 試験日のカレンダーが英語 → `flutter_localizations` を追加し、アプリと全画面の1問を日本語（ja_JP）に固定。テスト：日付選択に「キャンセル」が出る。
2. ［今は開かない］のあと YouTube が小さい画面（ピクチャー・イン・ピクチャー）で再生を続けた → ホームボタンの操作（GLOBAL_ACTION_HOME）の代わりに、ユーザー操作でない印（FLAG_ACTIVITY_NO_USER_ACTION）を付けてホーム画面を開く（失敗時だけ従来の操作）。YouTube が小さい画面に入るきっかけがこれで止まるかは実機で確認が必要。
3. 1問の画面でホームへスワイプしたあと、1問の画面が2回続けて出た → 原因の推定：前面の判定に typeWindowsChanged をそのまま使っており、YouTube の小さい画面の出入り・移動を「YouTube を開いた」と扱っていた。前面が変わった時（ACTIVE／FOCUSED）だけを通し、小さい画面（PIP）の変化は無視する `ForegroundEventFilter` を追加。あわせて、前面がホーム画面・ほかのアプリに移ったら開く前の画面を閉じる（下書きは残す）。デバッグ版は `adb logcat -s CheckpointFlow` でイベント（パッケージ名・種類だけ）を確認できる。
4. 記録タブの週の棒グラフが「BOTTOM OVERFLOWED BY 2.0 PIXELS」→ 高さを固定せず、曜日の文字は文字の大きさに合わせて伸ばす。テスト：Pixel 7a の画面・文字 1.3 倍ではみ出さない（修正前のコードでは 8px はみ出して失敗することを確認）。
- `flutter test`：85件すべて成功（device_findings_test 2件を追加）。`flutter analyze`：既存の情報16件のみ。
- `gradlew :app:testDebugUnitTest`：69件すべて成功（ForegroundEventFilter 4件を追加）。
- `flutter build apk --debug`：成功。最終状態のコードでビルド。
- 実機未確認：1〜4 の修正後の確認（とくに 2・3 は端末でしか確かめられない）。

## 新UI と JSON v2 の統合（2026-11-18）
- `flutter test`：118件すべて成功（v2 の検査・採点・プロンプト・回答画面・取り込み画面・ゲートのテストを含む。ゲートのテストは答え合わせ後の3択に合わせて更新、詳細画面のテストは見本ファイルの改行が CRLF でも動くよう修正。新規 pack_journey_test 2件：旅の道への合算、ホームの1問で v2 を解いて記録）。
- `flutter analyze`：既存の情報16件のみ。
- `gradlew :app:testDebugUnitTest`：73件すべて成功（GateQuestionSelectorTest 5件、PackJourneyTest 3件を含む。v1 の PackIndexTest は削除）。
- `flutter build apk --debug`：成功。最終状態のコードでビルド。
- 実機未確認：AIで作った問題集の取り込み（貼り付け・ファイル選択）・検査・登録・練習・削除、開く前の1問がオーバーレイ内 Flutter で出ること（初回の起動時間、11/18 の「問題を表示できませんでした」が再発しないこと）、答え合わせ後の3択（使う→目的と時間、勉強を続ける・今は開かない→HOME）、キーボード、表の横スクロール、ホームの［出発する］で v2 の問題、旅の道・問題集タブの「理解できた」が増えること。

## 取り込みでコピーの \ を除く（2026-11-20、D-Q21）
- `flutter test`：121件すべて成功（validator_test に3件追加：見本 09 を自動修正して取り込み、`\"` と改行は残り fill の `[[ ]]` が戻ること、文字の前の \ は直さずに E-PARSE-01、Python 参照実装との一致に 09 を追加）。
- `flutter analyze`：既存の情報16件のみ。
- `python -I design/question-engine/v0.2/tools/validate_cpq.py`：examples/broken の 01〜09 の結果は、09（取り込み可・自動修正1件）を足しただけで、ほかは変わらない。`export_expected_codes.py` で expected_codes.json を作り直した。
- APK・Kotlin：Dart と Python だけの変更なので実行していない。
- 実機未確認：AIの画面から実際にコピーした出力（2026-11-20 のユーザー報告の30問・10問）を貼って取り込めること。

## UI v0.3 の実装（2026-11-20、D-050〜D-054）
- `flutter test`：136件すべて成功（新規 bookshelf_test 4件・trail_test 6件・record_test 5件。home_screen_test・widget_test・device_findings_test を新しい画面に合わせて更新。文字1.3倍の記録カードで、はみ出しを2か所直した）。
- `flutter analyze`：既存の情報11件のみ（review_questions_screen の古い書き方。前回の16件から、消したコードの分が減った）。
- `gradlew :app:testDebugUnitTest`：77件すべて成功（新規 JourneyStartTest 4件）。
- `flutter build apk --debug`：成功。最終状態のコードでビルド。
- 見本（design/ui/v0.3/mockups.html）：スクリプトの構文チェックと、Browser でのエラーなし・横スクロールなしを確認。
- 実機未確認：docs/DEVICE_CHECK_PIXEL7A.md の V 節すべて。

## ホームの道 rev3（2026-11-21、D-055）
- `flutter test`：141件すべて成功（trail_test に3件追加：60日の0〜60日目を明暗両方で描いて例外なし、札・読み上げ・地図から全体の道を開く、試験日なしで山頂・札・地図を出さない。home_screen_test は新しい配置で成功）。
- `flutter analyze`：既存の情報11件のみ。
- `flutter build apk --debug`：成功。
- 見た目：テスト内で 5・20・34・42・55・60日目を画像にして、モック（trail-rev3.html）と同じ流れ（平地→麓→つづら折り→山頂）になることを確認。左上の札と山頂の日付が重なったため、絵の中の日付をやめた。確認用の画像とテストは消した。
- Kotlin は変更なし（未実行）。
- 実機未確認：DEVICE_CHECK V1〜V4・V15〜V17。

## 山頂への近づき方の修正（2026-11-21）
- テスト内で 46・52・56・58・59・60日目を画像にして確認：雲海の上に出て、旗が日ごとに大きくなり、59日目は旗の目の前、60日目に山頂の絵。旗が左上の札・右上の地図に隠れない。確認用の画像とテストは消した。
- `flutter test` 141件成功、`flutter analyze` 既存11件、`flutter build apk --debug` 成功。Kotlin は変更なし（未実行）。実機未確認。

## 設定 rev3（2026-11-21、D-056）
- `flutter test`：142件成功（widget_test の設定テストを新しい並びに更新、動いていない時に直す手順を並べるテストを追加）。最初の実行で流れの段の左列が13pxはみ出し、描き方を変えて解消。
- テスト内で通常時・動いていない時を画像にして配置を確認（幅400で「30分に1回」が2行になるため「30分おき」に変更）。確認用の画像とテストは消した。
- `flutter analyze` 既存11件、`flutter build apk --debug` 成功。Kotlin は変更なし（未実行）。実機未確認（V14 を差し替え）。

## 候補の編集画面（2026-11-21、D-056）
- `flutter test`：144件成功（新規 candidates_test 2件：ドラッグで並べ替えて順番を保存、追加、削除、初期の候補に×が無い、空の名前は足さない）。
- `gradlew :app:testDebugUnitTest`：82件成功（新規 CandidateOrderTest 3件）。
- `flutter analyze` 既存11件、`flutter build apk --debug` 成功。
- 実機未確認：DEVICE_CHECK V18。
- 設定の文言修正：flutter test（全件）・flutter analyze を実行。実機未確認。
- 設定の欄削除：flutter test 144件成功・flutter analyze 既存11件のみ。実機未確認。
- 候補編集の削除：flutter test 142件成功・flutter analyze 既存11件・Gradle testDebugUnitTest 成功。実機未確認。DEVICE_CHECK V18 は対象外になった。
- D-057：Gradle testDebugUnitTest 成功（AppUsageTallyTest 3件追加）、flutter test 143件成功、flutter analyze 既存11件、flutter build apk --debug 成功。実機未確認：数日使って提案が出るか、［守る］で足したアプリ（例 Chrome）で開く前の確認が出るか、HOME・ロックで時間が止まるか。
- D-058：Gradle testDebugUnitTest 成功（StartAppPickerTest 3件）、flutter test 143件成功（はじめの画面の通しテストを置き換え）、flutter analyze 既存11件、flutter build apk --debug 成功。実機未確認：使用状況の設定画面が開くか（機種差）、オンにして戻ると守るアプリへ進むか、使用時間の数字が端末の Digital Wellbeing と大きくずれないか、試してみるの動き、許可から戻った時の自動の進み、戻るキー。
- D-058 修正（試してみる）：flutter test 143件成功、flutter analyze 既存11件、APK ビルド成功。実機未確認。本物の開く前の1問が出るまでの待ち（ゲートの起動）は未調査。
- 試してみるの重なり表示：flutter test 143件成功、flutter analyze 既存11件、APK ビルド成功、一時ゴールデンで1問の重なりを目視（テスト用フォントで文字は箱）。実機未確認。
- D-059：flutter test 143件成功（はじめの画面の通しテストに問題を作る・貼り付けの誤り・修正依頼・登録・1問目を解くを追加）、flutter analyze 既存11件、Gradle testDebugUnitTest 成功（BrainQuestionsTest 1件追加、GateQuestionSelectorTest 更新）、flutter build apk --debug 成功。実機未確認：共有画面に ChatGPT・Gemini・Claude などが出て文字が渡るか、AIアプリから戻って貼り付けられるか（Android のクリップボード通知）、10問の答えが途中で切れずに取り込めるか、頭の回転で開く前に計算が出るか。DEVICE_CHECK V21。
- D-059 修正（AIへ渡したあとの手順）：flutter test 143件成功、flutter analyze 既存11件、一時ゴールデンで3つの手順の並びを目視（テスト用フォントで文字は箱）。APK 未ビルド。実機未確認。
