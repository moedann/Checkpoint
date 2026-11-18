"""examples/ と trials/outputs/ の全ファイルについて、validate_cpq.py の結果（コードの並び）を
tools/expected_codes.json に書き出す。Dart版の検査（lib/question_pack/validator.dart）のテストが参照する。
使い方: python -I design/question-engine/v0.2/tools/export_expected_codes.py
"""
import importlib.util, json, pathlib, re, sys
here = pathlib.Path(__file__).resolve().parent
v02 = here.parent
spec = importlib.util.spec_from_file_location("validate_cpq", here / "validate_cpq.py")
v = importlib.util.module_from_spec(spec); sys.modules["validate_cpq"] = v; spec.loader.exec_module(v)
code_re = re.compile(r"^\[([A-Z]-[A-Z]+-\d+)\]")
result = {}
files = sorted(p for d in ("examples", "trials/outputs") for p in (v02 / d).rglob("*") if p.is_file())
for p in files:
    rep = v.Report()
    data = v.read_json(p.read_text(encoding="utf-8"), rep)
    if data is not None:
        v.validate(data, rep)
    result[p.relative_to(v02).as_posix()] = {
        "errors": [code_re.match(e).group(1) for e in rep.errors],
        "warnings": [code_re.match(w).group(1) for w in rep.warnings],
        "fixes": len(rep.fixes),
        "truncated": rep.truncated,
    }
(here / "expected_codes.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(len(result), "files")
