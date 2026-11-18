"""prompts/GENERATE.md から、試験シナリオごとの貼り付け用プロンプトを組み立てる"""
import re, sys, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
md = (root / "prompts" / "GENERATE.md").read_text(encoding="utf-8")
blocks = re.findall(r"^### (.+?)\n````text\n(.*?)\n````", md, re.S | re.M)
common = re.search(r"## 【共通部分】.*?````text\n(.*?)\n````", md, re.S).group(1)
by_name = {name.split("（")[0].strip(): body for name, body in blocks}
SCENARIOS = {
    "A-boki": dict(exam="簿記3級", scope="仕訳の基本（現金・掛け取引・仕入・売上）", n=5, types=["single", "table"], level="本番と同じくらい"),
    "B-itpass": dict(exam="ITパスポート", scope="テクノロジ系（ハードウェア・ネットワーク・セキュリティ）", n=10, types=["single", "multiple", "input"], level="本番と同じくらい"),
    "C-eiken": dict(exam="英検3級", scope="長文読解と語彙", n=6, types=["single", "fill", "order", "共通の本文"], level="本番と同じくらい"),
    "D-all": dict(exam="FP3級", scope="ライフプランと税金の基本", n=8, types=["single", "multiple", "input", "table", "order", "group", "fill"], level="本番と同じくらい"),
}
out = root / "trials" / "prompts"
for key, s in SCENARIOS.items():
    t = common.replace("〈例：簿記3級〉", s["exam"]).replace("〈例：仕訳の基本〉", s["scope"]) \
        .replace("〈1〜10の数〉", str(s["n"])).replace("〈例：本番と同じくらい〉", s["level"]) \
        .replace("〈下にある形式の名前。例：single と table〉", "、".join(x for x in s["types"] if x != "共通の本文") + ("（共通の本文も使う）" if "共通の本文" in s["types"] else ""))
    assert "〈" not in t, key
    t += "\n\n" + "\n\n".join(by_name[x] for x in s["types"])
    (out / f"{key}.txt").write_text(t, encoding="utf-8")
    print(key, len(t), "chars")
