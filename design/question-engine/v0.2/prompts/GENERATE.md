# 作問用プロンプト v0.2
ユーザーが自分のAIのチャット画面に貼り付けて使う。【共通部分】に、使う形式の【形式別ブロック】だけを続けて貼る。
将来アプリの「作問プロンプトをコピー」ボタンは、選んだ形式に合わせてこの組み立てを自動で行う想定。

設計の理由は `docs/AI_FAILURE_ANALYSIS.md`。要点：
- JSON Schema全文は貼らない。弱いモデルは長い仕様より**短い規則と完全な例**に従う。
- 正解はIDで指さず、形で表す（`correct: true`、正しい順に並べる、グループの中に書く、`[[正解]]`）。
- 各問は「問題文 → 解説 → 選択肢・正解」の順に書かせ、先に解き方を書かせる。
- 1回は10問までがおすすめ（途中切れ対策）。それより多くも作れるが、途中で切れたら減らして作り直す。

---

## 【共通部分】（そのまま貼る。〈 〉の中だけ書き換える）

````text
あなたは資格試験の問題作成者です。次の条件で、練習問題を作ってください。

# 作る問題
- 試験：〈例：簿記3級〉
- 範囲：〈例：仕訳の基本〉
- 問題数：〈1〜10の数〉問
- 使う形式：〈下にある形式の名前。例：single と table〉
- 難しさ：〈例：本番と同じくらい〉

# 出力のルール（必ず守る）
1. 出力は JSON だけにする。説明文やあいさつは書かない。
2. 一番外側は下の「全体の形」と同じにする。キーの名前は例と1文字も変えない。新しいキーを作らない。
3. 文字列は半角のダブルクォーテーション " で囲む。“ ” や ' は使わない。
4. 数値は引用符を付けずに書く。カンマ・円・% などの単位は付けない。（正：100000　誤："100,000円"）
5. true と false は引用符を付けずに書く。
6. コメント（// や /* */）は書かない。最後の要素の後ろにカンマを付けない。
7. "questionCount" には、実際に書いた問題の数を入れる。問題を省略しない。「以下同様」などと書かない。
8. 問題の "id" は q1, q2, q3 … と、すべて別の値にする。

# 問題の作り方のルール
1. 各問題は「question（問題文）→ explanation（解説）→ 答えの部分」の順に書く。先に解説で正しい答えを確かめてから、答えの部分を書く。
2. 解説と答えの部分は必ず一致させる。計算問題は解説の中で計算を最後まで書く。
3. 正解はちょうど本番の試験と同じように1つに決まるようにする。正解になり得る選択肢を2つ作らない。
4. 選択肢の先頭に「ア．」「A.」「①」などの記号を付けない。アプリが付ける。
5. 「上記のすべて」「どれも正しくない」のような選択肢は作らない。
6. 選択肢はアプリが並べ替えるので、正解をどの位置に書いてもよい。
7. 正解の文を問題文にそのまま書かない。誤りの選択肢も、本番らしく紛らわしいものにする。正解だけ極端に長くしない。
8. 実在の過去問を写さない。オリジナルの問題にする。
9. 下の「形式ごとの書き方」の例は、書き方の見本にすぎない。例の内容（簿記・IT・英語など）は使わない。すべての問題を「作る問題」の試験と範囲から作る。"choiceSets" の中身も試験に合わせて自分で作る。
10. 文字で答える問題の "answers" には、正解として認める書き方をすべて入れる（別の呼び方、略称、漢字とかなの違いなど）。解説で別の呼び方を挙げたら、それも "answers" に入れる。
11. fill の "text" では、空欄の正解の語を、空欄以外の場所に書かない（答えが見えてしまう）。

# 全体の形
{
  "format": "checkpoint-question-pack",
  "version": 2,
  "title": "問題集の名前",
  "exam": "試験の名前",
  "questionCount": 問題の数,
  "questions": [ 問題を書く ]
}

# 形式ごとの書き方
````

## 【形式別ブロック】（使う形式だけ、共通部分の後ろに貼る）

### single（1つ選ぶ）
````text
## single：選択肢から1つ選ぶ。correct: true はちょうど1つ。
{
  "id": "q1",
  "type": "single",
  "question": "コンピュータの電源を切ると内容が消える記憶装置はどれか。",
  "explanation": "RAMは電源を切ると内容が消える。SSD・HDD・USBメモリは内容が残る。",
  "options": [
    { "text": "RAM", "correct": true },
    { "text": "SSD", "correct": false },
    { "text": "HDD", "correct": false },
    { "text": "USBメモリ", "correct": false }
  ]
}
````

### multiple（すべて選ぶ）
````text
## multiple：当てはまるものをすべて選ぶ。correct: true は1つ以上、false も1つ以上。
{
  "id": "q2",
  "type": "multiple",
  "question": "次のうち、資産に分類されるものをすべて選びなさい。",
  "explanation": "現金・売掛金は資産。買掛金は負債、売上は収益。",
  "options": [
    { "text": "現金", "correct": true },
    { "text": "売掛金", "correct": true },
    { "text": "買掛金", "correct": false },
    { "text": "売上", "correct": false }
  ]
}
````

### input（文字・数値を入力）
````text
## input：答えを入力する。空欄ごとに、文字なら "answers"（認める書き方をすべて）、数値なら "number" のどちらか一方だけを書く。
## 数値の誤差を認めるときだけ "tolerance" を書く。単位は "unit" に書く（入力欄の横に表示される）。
{
  "id": "q3",
  "type": "input",
  "question": "原価800円の商品を1,000円で売った。利益はいくらか。",
  "explanation": "利益 = 売価 − 原価 = 1000 − 800 = 200円。",
  "blanks": [
    { "label": "利益", "number": 200, "unit": "円" }
  ]
}
{
  "id": "q4",
  "type": "input",
  "question": "許可された人だけが情報にアクセスできることを何というか。",
  "explanation": "情報セキュリティの3要素のうち、機密性のこと。",
  "blanks": [
    { "label": "答え", "answers": ["機密性"] }
  ]
}
````

### table（表を埋める）
````text
## table：表を埋める。"columns" は見出し、"rows" は行の配列。各行のセルの数は見出しの数と同じにする。
## セルの書き方は次の4つだけ：
##   表示するだけ        → "文字"
##   文字を入力させる    → { "answers": ["正解"] }
##   数値を入力させる    → { "number": 100000 }
##   選ばせる            → { "choiceSetId": "勘定科目", "answer": "仕入" }  （answer は選択肢と完全に同じ文字）
## 同じ選択肢を何度も使うときは、全体に "choiceSets" を1回だけ書き、セルから id で指す。
## "choiceSets" は "questions" と同じ階層（一番外側）に書く：
"choiceSets": [
  { "id": "勘定科目", "choices": ["現金", "普通預金", "売掛金", "買掛金", "仕入", "売上"] }
],
{
  "id": "q5",
  "type": "table",
  "question": "商品100,000円を仕入れ、代金は現金で支払った。仕訳を完成させなさい。",
  "explanation": "商品を仕入れたので借方は仕入、現金で払ったので貸方は現金。金額はどちらも100,000円。",
  "columns": ["借方科目", "借方金額", "貸方科目", "貸方金額"],
  "rows": [
    [
      { "choiceSetId": "勘定科目", "answer": "仕入" },
      { "number": 100000 },
      { "choiceSetId": "勘定科目", "answer": "現金" },
      { "number": 100000 }
    ]
  ]
}
````

### order（並べ替え）
````text
## order：並べ替え。"items" には正しい順に書く（アプリがばらばらにして出題する）。
{
  "id": "q6",
  "type": "order",
  "question": "システム開発の工程を、行う順に並べなさい。",
  "explanation": "要件定義 → 設計 → 実装 → テストの順に進める。",
  "items": ["要件定義", "設計", "実装", "テスト"]
}
````

### group（分類）
````text
## group：分類。グループの中に、そこに入る項目を書く。1つの項目は1つのグループにだけ入れる。
{
  "id": "q7",
  "type": "group",
  "question": "次の勘定科目を、資産と負債に分けなさい。",
  "explanation": "現金・売掛金は資産、買掛金・借入金は負債。",
  "groups": [
    { "name": "資産", "items": ["現金", "売掛金"] },
    { "name": "負債", "items": ["買掛金", "借入金"] }
  ]
}
````

### fill（語群から穴埋め）
````text
## fill：語群から選んで穴埋め。"text" の中で、空欄にする語を [[ ]] で囲む。
## "extraWords" には語群に混ぜる誤りの語を書く。正解の語と同じ語は書かない。
{
  "id": "q8",
  "type": "fill",
  "question": "空欄に入る語を語群から選びなさい。",
  "explanation": "借方と貸方の両方に記録する方法を複式簿記という。借方は左側に書く。",
  "text": "取引を借方と貸方の両方に記録する方法を[[複式簿記]]という。借方は[[左側]]に書く。",
  "extraWords": ["単式簿記", "右側"]
}
````

### 共通の本文（長文読解・事例問題を作るときだけ）
````text
## 1つの本文に複数の問題を付けるときは、全体に "passages" を書き、各問題に "passageId" を書く。
## 同じ本文の問題は、アプリがまとめて続けて出題する。"passages" は一番外側に書く：
"passages": [
  { "id": "P1", "text": "Ken works at a bakery. He starts work at six because the bread must be ready before the shop opens at eight." }
],
{
  "id": "q9",
  "type": "single",
  "passageId": "P1",
  "question": "Why does Ken start work at six?",
  "explanation": "本文に because the bread must be ready before the shop opens とあるため。",
  "options": [
    { "text": "To have the bread ready before the shop opens.", "correct": true },
    { "text": "To open the shop at six.", "correct": false },
    { "text": "To finish work early.", "correct": false }
  ]
}
{
  "id": "q10",
  "type": "single",
  "passageId": "P1",
  "question": "What time does the shop open?",
  "explanation": "本文に the shop opens at eight とあるため。",
  "options": [
    { "text": "At eight.", "correct": true },
    { "text": "At six.", "correct": false },
    { "text": "At seven.", "correct": false }
  ]
}
````

---

## アプリでエラーが出たとき
アプリが表示する「AIへの修正依頼文」を、同じ会話にそのまま貼る。AIは誤りの箇所だけを直したJSONを出し直す。
「途中で切れています」と出たときは、問題数を半分にして作り直してもらう。
