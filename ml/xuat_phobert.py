"""Xuất dữ liệu cho phobert_colab.ipynb: cùng phần học và phần kiểm tra với mô hình trong app.

Nếu đã có câu của người thật thì tệp xuất ra chứa chúng, nên tệp nằm trong thư
mục không đưa lên kho mã.
"""
import json
import random
import re

from huan_luyen import DATA, HEADS, ROOT, TRAIN_SIZE, read_people
from sinh_du_lieu import full_vocab, generate, noise

people = read_people()
order = random.Random(7).sample(people, len(people))
k = max(1, round(len(people) * 0.3)) if len(people) >= 3 else 0  # giống huan_luyen.py
rng = random.Random(0)
real = [r for p in order[k:] for r in p]
learn = generate(full_vocab(), TRAIN_SIZE, rng) + [(noise(t, rng), *y) for t, *y in real for _ in range(8)]


def rows(items):
    return [{"cau": t, **{h: HEADS[h][y] if y >= 0 else None for h, y in zip(HEADS, ys)}} for t, *ys in items]


source = (ROOT / "benchmark" / "category_benchmark_test.dart").read_text(encoding="utf-8")
source = source[source.index("_labeled"):source.index("};")]
notes = [{"cau": n, "intent": None, "expense": m[1], "task": None}
         for m in re.finditer(r"'(\w+)': \[(.*?)\]", source, re.S) for n in re.findall(r"'([^']+)'", m[2])]
known = {x for v in full_vocab()["expense"].values() for x in v}
out = DATA / "thu_thap" / "phobert_du_lieu.json"
out.write_text(json.dumps({"nhan": HEADS, "bo": {
    "hoc": rows(learn), "ghi_chu_120": notes, "ghi_chu_khong_trung": [n for n in notes if n["cau"] not in known],
    "nguoi_that": rows([r for p in order[:k] for r in p])}}, ensure_ascii=False), encoding="utf-8")
print("Đã ghi", out)
