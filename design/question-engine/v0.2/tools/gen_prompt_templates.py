"""prompts/GENERATE.md から lib/question_pack/prompt_templates.dart を生成する。
GENERATE.md を変えたら必ず再実行する（test/question_pack/prompt_builder_test.dart が一致を確認する）。
使い方: python -I design/question-engine/v0.2/tools/gen_prompt_templates.py
"""
import json, pathlib, re
v02 = pathlib.Path(__file__).resolve().parent.parent
repo = v02.parent.parent.parent
md = (v02 / "prompts" / "GENERATE.md").read_text(encoding="utf-8")
common = re.search(r"## 【共通部分】.*?````text\n(.*?)\n````", md, re.S).group(1)
blocks = re.findall(r"^### (.+?)\n````text\n(.*?)\n````", md, re.S | re.M)
keys = {"single": "single", "multiple": "multiple", "input": "input", "table": "table",
        "order": "order", "group": "group", "fill": "fill", "共通の本文": "passage"}
out = ["// 自動生成ファイル。手で編集しない。",
       "// 生成元：design/question-engine/v0.2/prompts/GENERATE.md",
       "// 生成：python -I design/question-engine/v0.2/tools/gen_prompt_templates.py",
       "",
       f"const promptCommonTemplate = {json.dumps(common, ensure_ascii=False)};",
       "",
       "const promptTypeBlocks = <String, String>{"]
for name, body in blocks:
    key = keys[name.split("（")[0].strip()]
    out.append(f"  {json.dumps(key)}: {json.dumps(body, ensure_ascii=False)},")
out += ["};", ""]
text = "\n".join(out).replace("$", "\$")
(repo / "lib" / "question_pack" / "prompt_templates.dart").write_text(text, encoding="utf-8")
print("blocks:", [keys[n.split("（")[0].strip()] for n, _ in blocks])
