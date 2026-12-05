"""Checkpoint Question Pack v2 参照検証器（設計検証用。アプリ実装の仕様の写し）

使い方: python -I validate_cpq.py <file> [--fix-prompt]
終了コード: 0=取り込み可（警告のみ含む） 1=エラーあり 2=ファイルを読めない

標準ライブラリのみ。規則の正本は docs/IMPORT_VALIDATION.md。
"""
from __future__ import annotations

import difflib
import json
import re
import sys
import unicodedata
from dataclasses import dataclass, field

TYPES = ["single", "multiple", "input", "table", "order", "group", "fill"]
TOP_KEYS = ["format", "version", "title", "exam", "questionCount", "passages", "choiceSets", "questions"]
COMMON_KEYS = ["id", "type", "passageId", "question", "explanation"]
TYPE_KEYS = {
    "single": ["options"],
    "multiple": ["options"],
    "input": ["blanks"],
    "table": ["columns", "rows"],
    "order": ["items"],
    "group": ["groups"],
    "fill": ["text", "extraWords"],
}
ID_RE = re.compile(r"^[A-Za-z0-9_\-぀-ヿ一-鿿]{1,40}$")
BLANK_RE = re.compile(r"\[\[(.*?)\]\]")
LABEL_PREFIX_RE = re.compile(r"^\s*([①-⑳]|([ア-ンA-Za-z]|\d{1,2}|\(\w\)|（\w）)\s*[\.．、:：)）])")
PASSAGE_WORDS = re.compile(r"本文|上の文|次の文章|長文|according to the (passage|text|story|article)|in the (passage|text|story|article)", re.I)
ALL_OF_ABOVE = ["上記のすべて", "上記すべて", "以上すべて", "すべて正しい", "どれも正しくない", "上記のいずれでもない", "all of the above", "none of the above"]


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)
    fixes: list[str] = field(default_factory=list)
    truncated: bool = False

    def err(self, code: str, where: str, msg: str) -> None:
        self.errors.append(f"[{code}] {where}：{msg}")

    def warn(self, code: str, where: str, msg: str) -> None:
        self.warnings.append(f"[{code}] {where}：{msg}")


def norm(s: str) -> str:
    """採点用の正規化：NFKC、前後空白除去、連続空白を1つ、英字小文字化"""
    s = unicodedata.normalize("NFKC", s).strip()
    s = re.sub(r"\s+", " ", s)
    return s.lower()


def is_text(v) -> bool:
    return isinstance(v, str) and v.strip() != ""


def is_number(v) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def suggest(key: str, allowed: list[str]) -> str:
    m = difflib.get_close_matches(key, allowed, n=1, cutoff=0.5)
    return f"（「{m[0]}」の書き間違いではありませんか）" if m else ""


# ---------- 1. 読み取り（意味を変えない修正だけ自動で行う） ----------

def strip_trailing_commas(s: str) -> tuple[str, int]:
    """文字列の外にある ,} ,] のカンマだけを除く"""
    out, i, n, in_str, esc, count = [], 0, len(s), False, False, 0
    while i < n:
        c = s[i]
        if in_str:
            out.append(c)
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if c == ",":
            j = i + 1
            while j < n and s[j] in " \t\r\n":
                j += 1
            if j < n and s[j] in "}]":
                count += 1
                i += 1
                continue
        out.append(c)
        i += 1
    return "".join(out), count


MARKDOWN_ESCAPABLE = "[]{}()*_#+-.!|<>~`=:;,?@$%&^'"


def strip_markdown_escapes(s: str) -> tuple[str, int]:
    r"""Markdown として画面に出た出力をコピーした時に付く、記号の前の \ を除く（例：\[ → [）。
    文字列の中の正しいエスケープ（\" \\ \/ \n など）と、文字の前の \ はそのまま残す"""
    out, i, n, in_str, count = [], 0, len(s), False, 0
    while i < n:
        c = s[i]
        nxt = s[i + 1] if i + 1 < n else ""
        if c == "\\":
            if nxt and nxt in MARKDOWN_ESCAPABLE:
                count += 1
                i += 1
                continue
            if in_str:
                out.append(c + nxt)
                i += 2
                continue
        elif c == '"':
            in_str = not in_str
        out.append(c)
        i += 1
    return "".join(out), count


def json_end(s: str, start: int) -> int:
    """start の { に対応する } の位置。文字列の中は数えない。閉じていなければ -1"""
    depth, in_str, esc = 0, False, False
    for i in range(start, len(s)):
        c = s[i]
        if in_str:
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c in "{[":
            depth += 1
        elif c in "}]":
            depth -= 1
            if depth == 0:
                return i
    return -1


TRUNCATED_MSG = "JSONが途中で切れています（閉じ括弧が足りません）。AIの出力上限に達した可能性があります。問題数を減らして（10問以下）作り直してください"


def read_json(raw: str, rep: Report):
    text = raw
    if text.startswith("﻿"):
        text = text[1:]
        rep.fixes.append("先頭のBOMを除きました")
    start = text.find("{")
    if start == -1:
        rep.err("E-PARSE-00", "全体", "JSONが見つかりません。AIの出力から { で始まるJSON部分をそのまま貼り付けてください")
        return None
    end = json_end(text, start)
    if end == -1:
        rep.err("E-PARSE-02", "全体", TRUNCATED_MSG)
        rep.truncated = True
        return None
    if text[:start].strip() or text[end + 1:].strip():
        rep.fixes.append("JSONの前後にあった説明文やコードブロック記号（```）を除きました")
    body = text[start:end + 1]
    body, m = strip_markdown_escapes(body)
    if m:
        rep.fixes.append(f"コピーの時に記号の前に付いた \\ を{m}か所除きました")
    body, n = strip_trailing_commas(body)
    if n:
        rep.fixes.append(f"不要な末尾カンマを{n}か所除きました")
    try:
        return json.loads(body)
    except json.JSONDecodeError as e:
        line = body.splitlines()[e.lineno - 1] if e.lineno - 1 < len(body.splitlines()) else ""
        hint = ""
        if any(q in line for q in "“”„"):
            hint = "飾りの引用符（“ ”）が使われています。半角の \" に直してください。"
        elif "//" in line or "/*" in line:
            hint = "JSONにはコメントを書けません。コメントを消してください。"
        rep.err("E-PARSE-01", f"{e.lineno}行目{e.colno}文字目", f"JSONとして読めません（{e.msg}）。{hint}該当行：{line.strip()[:80]}")
        return None


# ---------- 2. 構造と意味の検査 ----------

def check_keys(obj: dict, allowed: list[str], where: str, rep: Report) -> None:
    for k in obj:
        if k not in allowed:
            rep.err("E-KEY-01", where, f"使えないキー「{k}」があります{suggest(k, allowed)}。使えるキー：{', '.join(allowed)}")


def need_text(obj: dict, key: str, where: str, rep: Report) -> bool:
    if key not in obj:
        rep.err("E-REQ-01", where, f"「{key}」がありません")
        return False
    if not is_text(obj[key]):
        rep.err("E-TYPE-01", where, f"「{key}」は空でない文字列にしてください")
        return False
    return True


def check_number(v, where: str, key: str, rep: Report) -> bool:
    if is_number(v):
        return True
    if isinstance(v, str):
        cleaned = unicodedata.normalize("NFKC", v).replace(",", "").strip()
        try:
            float(cleaned)
            rep.err("E-TYPE-02", where, f"「{key}」が文字列 \"{v}\" になっています。カンマや単位を付けず、引用符なしの数値 {cleaned} で書いてください")
            return False
        except ValueError:
            pass
    rep.err("E-TYPE-02", where, f"「{key}」は数値（引用符なし、カンマなし）で書いてください")
    return False


def check_texts_list(v, where: str, key: str, rep: Report, min_items: int) -> list[str] | None:
    if not isinstance(v, list) or not all(is_text(x) for x in v):
        rep.err("E-TYPE-03", where, f"「{key}」は空でない文字列の配列にしてください")
        return None
    if len(v) < min_items:
        rep.err("E-COUNT-01", where, f"「{key}」は{min_items}個以上必要です（現在{len(v)}個）")
    dup = sorted({x for x in v if [norm(y) for y in v].count(norm(x)) > 1})
    if dup:
        rep.err("E-DUP-02", where, f"「{key}」に同じ内容が重複しています：{', '.join(dup)}")
    return v


def check_options(q: dict, where: str, rep: Report, single: bool) -> None:
    opts = q.get("options")
    if not isinstance(opts, list) or len(opts) < 2:
        rep.err("E-COUNT-01", where, "「options」は選択肢を2個以上の配列にしてください")
        return
    texts, n_correct = [], 0
    for i, o in enumerate(opts):
        w = f"{where} options[{i}]"
        if not isinstance(o, dict):
            rep.err("E-TYPE-04", w, "選択肢は {\"text\": \"...\", \"correct\": true または false} の形にしてください")
            continue
        check_keys(o, ["text", "correct"], w, rep)
        if need_text(o, "text", w, rep):
            texts.append(o["text"])
            if LABEL_PREFIX_RE.match(o["text"]):
                rep.warn("W-LABEL-01", w, f"選択肢の先頭に記号（「{o['text'][:3]}」など）があります。アプリが記号を付けて並べ替えるので、記号は書かないでください")
            if any(a in norm(o["text"]) for a in ALL_OF_ABOVE):
                rep.warn("W-ALL-01", w, "「上記すべて」のような選択肢は、並べ替えると意味が崩れます。具体的な内容の選択肢にしてください")
        c = o.get("correct")
        if not isinstance(c, bool):
            rep.err("E-TYPE-05", w, "「correct」は true か false（引用符なし）で書いてください")
        elif c:
            n_correct += 1
    normed = [norm(t) for t in texts]
    dup = sorted({t for t in texts if normed.count(norm(t)) > 1})
    if dup:
        rep.err("E-DUP-02", where, f"同じ内容の選択肢があります：{', '.join(dup)}")
    if single and n_correct != 1:
        rep.err("E-ANS-01", where, f"単一選択（single）は correct: true をちょうど1つにしてください（現在{n_correct}個）。正解が複数あるなら type を multiple にしてください")
    if not single:
        if n_correct == 0:
            rep.err("E-ANS-02", where, "複数選択（multiple）に correct: true が1つもありません")
        elif n_correct == len(opts):
            rep.warn("W-ANS-03", where, "すべての選択肢が正解になっています。意図どおりか確認してください")
        elif n_correct == 1:
            rep.warn("W-ANS-04", where, "正解が1つだけです。1つだけ選ぶ問題なら type を single にしてください")
    qtext = norm(q.get("question", "")) if is_text(q.get("question")) else ""
    for o in opts:
        if isinstance(o, dict) and o.get("correct") is True and is_text(o.get("text")) and len(norm(o["text"])) >= 4 and norm(o["text"]) in qtext:
            rep.warn("W-LEAK-01", where, f"正解の選択肢「{o['text']}」が問題文にそのまま含まれています")


def check_blank_obj(b, where: str, rep: Report, allow_label: bool) -> None:
    if not isinstance(b, dict):
        rep.err("E-TYPE-04", where, "空欄は {\"answers\": [...]} か {\"number\": 数値} の形にしてください")
        return
    has_a, has_n = "answers" in b, "number" in b
    if has_a and has_n:
        rep.err("E-SHAPE-01", where, "「answers」と「number」は同時に書けません。文字で答えるなら answers、数値で答えるなら number だけにしてください")
        return
    if not has_a and not has_n:
        allowed = (["label"] if allow_label else []) + ["answers", "number", "tolerance", "unit"]
        check_keys(b, allowed, where, rep)
        rep.err("E-REQ-01", where, "正解がありません。文字で答えるなら「answers」（配列）、数値で答えるなら「number」を書いてください")
        return
    if has_a:
        check_keys(b, (["label"] if allow_label else []) + ["answers"], where, rep)
        check_texts_list(b["answers"], where, "answers", rep, 1)
    else:
        check_keys(b, (["label", "unit"] if allow_label else []) + ["number", "tolerance"], where, rep)
        check_number(b["number"], where, "number", rep)
        if "tolerance" in b and check_number(b["tolerance"], where, "tolerance", rep) and b["tolerance"] < 0:
            rep.err("E-RANGE-01", where, "「tolerance」は0以上にしてください")
    for k in ("label", "unit"):
        if k in b and not is_text(b[k]):
            rep.err("E-TYPE-01", where, f"「{k}」は空でない文字列にしてください")


def check_input(q: dict, where: str, rep: Report) -> None:
    blanks = q.get("blanks")
    if not isinstance(blanks, list) or not blanks:
        rep.err("E-REQ-01", where, "「blanks」（空欄の配列）が1個以上必要です")
        return
    for i, b in enumerate(blanks):
        check_blank_obj(b, f"{where} blanks[{i}]", rep, allow_label=True)
        if isinstance(b, dict) and len(blanks) > 1 and "label" not in b:
            rep.warn("W-LABEL-02", f"{where} blanks[{i}]", "空欄が複数あるときは、どの空欄か分かるように「label」を付けてください")
    qtext = norm(q.get("question", "")) if is_text(q.get("question")) else ""
    for i, b in enumerate(blanks):
        if isinstance(b, dict) and isinstance(b.get("answers"), list):
            for a in b["answers"]:
                if is_text(a) and len(norm(a)) >= 2 and norm(a) in qtext:
                    rep.warn("W-LEAK-01", f"{where} blanks[{i}]", f"正解「{a}」が問題文にそのまま含まれています")


def check_table(q: dict, where: str, rep: Report, choice_sets: dict) -> None:
    cols = q.get("columns")
    if not isinstance(cols, list) or not cols or not all(is_text(c) for c in cols):
        rep.err("E-TYPE-03", where, "「columns」は見出しの文字列の配列にしてください")
        return
    rows = q.get("rows")
    if not isinstance(rows, list) or not rows:
        rep.err("E-REQ-01", where, "「rows」（行の配列）が1行以上必要です")
        return
    n_input = 0
    for r, row in enumerate(rows):
        wr = f"{where} rows[{r}]"
        if not isinstance(row, list):
            rep.err("E-TYPE-03", wr, "各行はセルの配列にしてください")
            continue
        if len(row) != len(cols):
            rep.err("E-SHAPE-02", wr, f"セルの数（{len(row)}）が見出しの数（{len(cols)}）と合いません")
        for c, cell in enumerate(row):
            wc = f"{wr}[{c}]"
            if isinstance(cell, str):
                if not cell.strip():
                    pass  # 空の固定セルは表示上の空白として許可
                continue
            if is_number(cell):
                rep.err("E-TYPE-06", wc, f"固定セルに数値 {cell} がそのまま書かれています。表示するだけなら文字列 \"{cell}\" に、答えさせるなら {{\"number\": {cell}}} にしてください")
                continue
            if not isinstance(cell, dict):
                rep.err("E-TYPE-04", wc, "セルは文字列（表示のみ）か、答えさせるセルのオブジェクトにしてください")
                continue
            n_input += 1
            if "answer" in cell or "choices" in cell or "choiceSetId" in cell:
                check_keys(cell, ["answer", "choices", "choiceSetId"], wc, rep)
                if not need_text(cell, "answer", wc, rep):
                    continue
                has_c, has_s = "choices" in cell, "choiceSetId" in cell
                if has_c == has_s:
                    rep.err("E-SHAPE-03", wc, "選択セルは「choices」（選択肢の配列）か「choiceSetId」（共通の選択肢リストのID）のどちらか一方を書いてください")
                    continue
                if has_c:
                    pool = check_texts_list(cell["choices"], wc, "choices", rep, 2) or []
                else:
                    sid = cell["choiceSetId"]
                    if sid not in choice_sets:
                        rep.err("E-REF-02", wc, f"choiceSetId「{sid}」に当たる choiceSets がありません。存在するID：{', '.join(choice_sets) or 'なし'}")
                        continue
                    pool = choice_sets[sid]
                if norm(cell["answer"]) not in [norm(p) for p in pool]:
                    rep.err("E-ANS-05", wc, f"正解「{cell['answer']}」が選択肢の中にありません。選択肢の文字と完全に同じにしてください")
            else:
                check_blank_obj(cell, wc, rep, allow_label=False)
    if n_input == 0:
        rep.err("E-COUNT-02", where, "答えさせるセルが1つもありません")


def check_order(q: dict, where: str, rep: Report) -> None:
    if "items" not in q:
        rep.err("E-REQ-01", where, "「items」（正しい順に並べた項目の配列）がありません")
        return
    check_texts_list(q["items"], where, "items", rep, 2)


def check_group(q: dict, where: str, rep: Report) -> None:
    groups = q.get("groups")
    if not isinstance(groups, list) or len(groups) < 2:
        rep.err("E-COUNT-01", where, "「groups」はグループを2個以上の配列にしてください")
        return
    all_items, names = [], []
    for i, g in enumerate(groups):
        w = f"{where} groups[{i}]"
        if not isinstance(g, dict):
            rep.err("E-TYPE-04", w, "グループは {\"name\": \"...\", \"items\": [...]} の形にしてください")
            continue
        check_keys(g, ["name", "items"], w, rep)
        if need_text(g, "name", w, rep):
            names.append(g["name"])
        items = g.get("items")
        if not isinstance(items, list) or not items or not all(is_text(x) for x in items):
            rep.err("E-TYPE-03", w, "「items」は1個以上の文字列の配列にしてください")
            continue
        all_items += items
    normed = [norm(x) for x in all_items]
    dup = sorted({x for x in all_items if normed.count(norm(x)) > 1})
    if dup:
        rep.err("E-DUP-02", where, f"同じ項目が複数のグループ（または同じグループ内）にあります：{', '.join(dup)}。1つの項目は1つのグループにだけ入れてください")
    nn = [norm(x) for x in names]
    if len(set(nn)) != len(nn):
        rep.err("E-DUP-02", where, "グループ名が重複しています")


def check_fill(q: dict, where: str, rep: Report) -> None:
    if not need_text(q, "text", where, rep):
        return
    blanks = BLANK_RE.findall(q["text"])
    if not blanks:
        rep.err("E-SHAPE-04", where, "「text」に空欄がありません。正解の語を [[ ]] で囲んで書いてください（例：日本の首都は[[東京]]です。）")
        return
    if any(not b.strip() for b in blanks):
        rep.err("E-SHAPE-04", where, "中身が空の [[ ]] があります。[[ ]] の中には正解の語を書いてください")
    rest = BLANK_RE.sub("", q["text"])
    if "[[" in rest or "]]" in rest:
        rep.err("E-SHAPE-04", where, "[[ と ]] の対応が崩れています")
    leaked = sorted({b for b in blanks if len(norm(b)) >= 2 and norm(b) in norm(rest)})
    if leaked:
        rep.warn("W-LEAK-02", where, f"空欄の正解「{'」「'.join(leaked)}」が、空欄以外の場所にも書かれていて答えが見えます。別の言い方に変えてください")
    extra = q.get("extraWords", [])
    if "extraWords" in q:
        if not isinstance(extra, list) or not all(is_text(x) for x in extra):
            rep.err("E-TYPE-03", where, "「extraWords」は文字列の配列にしてください")
            return
        nb = {norm(b) for b in blanks}
        clash = [x for x in extra if norm(x) in nb]
        if clash:
            rep.err("E-ANS-06", where, f"extraWords（誤りの語）に正解の語と同じものがあります：{', '.join(clash)}。どちらの空欄にも入り得るので、採点があいまいになります")
    if "extraWords" not in q or not extra:
        if len(set(norm(b) for b in blanks)) < 2:
            rep.warn("W-FILL-01", where, "語群が1語しかありません。extraWords に誤りの語を加えると問題になります")


def validate(data, rep: Report) -> None:
    if not isinstance(data, dict):
        rep.err("E-TYPE-04", "全体", "JSONの一番外側は { } のオブジェクトにしてください")
        return
    check_keys(data, TOP_KEYS, "全体", rep)
    if data.get("format") != "checkpoint-question-pack":
        rep.err("E-FMT-01", "全体", "「format」は \"checkpoint-question-pack\" にしてください")
    if data.get("version") != 2:
        rep.err("E-FMT-02", "全体", "「version」は数値の 2 にしてください")
    need_text(data, "title", "全体", rep)
    need_text(data, "exam", "全体", rep)

    passages: set[str] = set()
    if "passages" in data:
        ps = data["passages"]
        if not isinstance(ps, list) or not ps:
            rep.err("E-TYPE-03", "passages", "「passages」は本文の配列にしてください（使わないならキーごと消してください）")
        else:
            for i, p in enumerate(ps):
                w = f"passages[{i}]"
                if not isinstance(p, dict):
                    rep.err("E-TYPE-04", w, "本文は {\"id\": \"...\", \"text\": \"...\"} の形にしてください")
                    continue
                check_keys(p, ["id", "text"], w, rep)
                need_text(p, "text", w, rep)
                pid = p.get("id")
                if not isinstance(pid, str) or not ID_RE.match(pid):
                    rep.err("E-ID-01", w, "「id」は英数字の短い文字列にしてください（例：P1）")
                elif pid in passages:
                    rep.err("E-DUP-01", w, f"本文のID「{pid}」が重複しています")
                else:
                    passages.add(pid)

    choice_sets: dict[str, list[str]] = {}
    if "choiceSets" in data:
        cs = data["choiceSets"]
        if not isinstance(cs, list) or not cs:
            rep.err("E-TYPE-03", "choiceSets", "「choiceSets」は選択肢リストの配列にしてください（使わないならキーごと消してください）")
        else:
            for i, s in enumerate(cs):
                w = f"choiceSets[{i}]"
                if not isinstance(s, dict):
                    rep.err("E-TYPE-04", w, "選択肢リストは {\"id\": \"...\", \"choices\": [...]} の形にしてください")
                    continue
                check_keys(s, ["id", "choices"], w, rep)
                sid = s.get("id")
                lst = check_texts_list(s.get("choices"), w, "choices", rep, 2)
                if not isinstance(sid, str) or not ID_RE.match(sid):
                    rep.err("E-ID-01", w, "「id」は短い文字列にしてください（例：勘定科目）")
                elif sid in choice_sets:
                    rep.err("E-DUP-01", w, f"選択肢リストのID「{sid}」が重複しています")
                elif lst:
                    choice_sets[sid] = lst

    qs = data.get("questions")
    if not isinstance(qs, list) or not qs:
        rep.err("E-REQ-01", "全体", "「questions」（問題の配列）が1問以上必要です")
        return
    qc = data.get("questionCount")
    if not (isinstance(qc, int) and not isinstance(qc, bool)):
        rep.err("E-REQ-02", "全体", "「questionCount」に問題の数を数値で書いてください")
    elif qc != len(qs):
        rep.err("E-COUNT-03", "全体", f"questionCount は {qc} ですが、実際の問題は {len(qs)} 問です。問題を省略せずにすべて書いてください（途中で切れた場合は問題数を減らして作り直してください）")

    seen_ids: set[str] = set()
    used_passages: set[str] = set()
    used_sets: set[str] = set()
    for i, q in enumerate(qs):
        qid = q.get("id") if isinstance(q, dict) else None
        where = f"questions[{i}]" + (f"（id: {qid}）" if isinstance(qid, str) else "")
        if not isinstance(q, dict):
            rep.err("E-TYPE-04", where, "問題は { } のオブジェクトにしてください")
            continue
        if not isinstance(qid, str) or not ID_RE.match(qid):
            rep.err("E-ID-01", where, "「id」は英数字の短い文字列にしてください（例：q1）")
        elif qid in seen_ids:
            rep.err("E-DUP-01", where, f"問題ID「{qid}」が重複しています。すべて別のIDにしてください")
        else:
            seen_ids.add(qid)
        t = q.get("type")
        if t not in TYPES:
            rep.err("E-TYPE-07", where, f"「type」が「{t}」になっています。{', '.join(TYPES)} のどれかにしてください{suggest(str(t), TYPES)}")
            check_keys(q, COMMON_KEYS + sorted({k for v in TYPE_KEYS.values() for k in v}), where, rep)
            continue
        check_keys(q, COMMON_KEYS + TYPE_KEYS[t], where, rep)
        need_text(q, "question", where, rep)
        need_text(q, "explanation", where, rep)
        if "passageId" in q:
            pid = q["passageId"]
            if pid not in passages:
                rep.err("E-REF-01", where, f"passageId「{pid}」に当たる本文が passages にありません（存在するID：{', '.join(sorted(passages)) or 'なし'}）。passages に id「{pid}」の本文を追加してください。passageId を消すと、本文を読む問題が成り立たなくなります")
            else:
                used_passages.add(pid)
        elif is_text(q.get("question")) and PASSAGE_WORDS.search(q["question"]):
            rep.warn("W-REF-03", where, "問題文が本文を参照していますが、passageId がありません。本文を passages に書き、passageId で指してください")
        if t == "single":
            check_options(q, where, rep, single=True)
        elif t == "multiple":
            check_options(q, where, rep, single=False)
        elif t == "input":
            check_input(q, where, rep)
        elif t == "table":
            check_table(q, where, rep, choice_sets)
            for row in q.get("rows", []) if isinstance(q.get("rows"), list) else []:
                for cell in row if isinstance(row, list) else []:
                    if isinstance(cell, dict) and isinstance(cell.get("choiceSetId"), str):
                        used_sets.add(cell["choiceSetId"])
        elif t == "order":
            check_order(q, where, rep)
        elif t == "group":
            check_group(q, where, rep)
        elif t == "fill":
            check_fill(q, where, rep)
    for pid in sorted(passages - used_passages):
        rep.warn("W-UNUSED-01", "passages", f"本文「{pid}」はどの問題からも使われていません")
    for sid in sorted(set(choice_sets) - used_sets):
        rep.warn("W-UNUSED-02", "choiceSets", f"選択肢リスト「{sid}」はどのセルからも使われていません")


def fix_prompt(rep: Report) -> str:
    if rep.truncated:
        return ("あなたが作ったJSONは途中で切れていて、問題アプリに取り込めませんでした。出力の長さの上限に達したようです。\n"
                "同じ条件で、問題数を半分に減らして作り直してください。questionCount も実際の問題数に合わせてください。出力はJSONだけにしてください。")
    lines = [
        "あなたが作ったJSONを問題アプリに取り込んだところ、次の誤りが見つかりました。",
        "誤りの箇所だけを直し、それ以外の内容は変えずに、JSON全体をもう一度出力してください。出力はJSONだけにしてください。",
        "",
    ]
    lines += [f"- {e}" for e in rep.errors]
    if rep.warnings:
        lines += ["", "あわせて、次の点も直してください。"] + [f"- {w}" for w in rep.warnings]
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(__doc__)
        return 2
    try:
        with open(argv[1], encoding="utf-8") as f:
            raw = f.read()
    except (OSError, UnicodeDecodeError) as e:
        print(f"ファイルを読めません：{e}")
        return 2
    rep = Report()
    data = read_json(raw, rep)
    if data is not None:
        validate(data, rep)
    for x in rep.fixes:
        print(f"自動修正: {x}")
    for x in rep.errors:
        print(f"エラー: {x}")
    for x in rep.warnings:
        print(f"警告: {x}")
    if rep.errors:
        print(f"\n結果: 取り込めません（エラー{len(rep.errors)}件・警告{len(rep.warnings)}件）")
        if "--fix-prompt" in argv:
            print("\n----- AIへの修正依頼文 -----\n" + fix_prompt(rep))
        return 1
    print(f"結果: 取り込めます（警告{len(rep.warnings)}件）")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main(sys.argv))
