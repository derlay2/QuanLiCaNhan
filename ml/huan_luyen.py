"""Huấn luyện và xuất mô hình hiểu câu. Chạy: python ml/huan_luyen.py

Câu của người thật: đặt tệp CSV tải từ Google Form vào ml/du_lieu/thu_thap/.
Mỗi dòng là một người. 30% số người được giữ riêng để kiểm tra và không bao
giờ có mặt trong phần học.
"""
import csv
import json
import random
import re
import statistics
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.naive_bayes import MultinomialNB

from mang import Net, matrix
from phieu_thu_thap import QUESTIONS
from sinh_du_lieu import (EXPENSE, INTENTS, TASK, TELL, full_vocab, generate, generate_tell, noise, split_tell,
                          split_vocab)
import tu_vung_tam as tv

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "ml" / "du_lieu"
HEADS = {"intent": INTENTS, "expense": EXPENSE, "task": TASK}
TRAIN_SIZE = 24000
TELL_FROM = 0.7  # giống SentenceModel.tellFrom


def read_people():
    """[[(câu, ý định, danh mục chi, danh mục việc)] cho từng người]"""
    label = {c: (i, k) for c, i, k, _ in QUESTIONS}
    people = []
    for path in sorted((DATA / "thu_thap").glob("*.csv")):
        with open(path, encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                rows = []
                for title, text in row.items():
                    code = re.match(r"(C\d\d)\b", title or "")
                    text = (text or "").strip()
                    if code and text:
                        intent, cat = label[code.group(1)]
                        rows.append((text, INTENTS.index(intent),
                                     EXPENSE.index(cat) if intent == "expense" else -1,
                                     TASK.index(cat) if intent == "add_task" else -1))
                if rows:
                    people.append(rows)
    return people


def labels(rows):
    return {k: np.array([r[i + 1] for r in rows]) for i, k in enumerate(HEADS)}


def train(vocab, real, seed):
    rng = random.Random(seed)
    rows = generate(vocab, TRAIN_SIZE, rng)
    # Câu thật ít hơn nhiều, nên lặp lại (có làm nhiễu) cho đủ sức nặng.
    rows += [(noise(t, rng), *y) for t, *y in real for _ in range(8)]
    X, Y = matrix([r[0] for r in rows]), labels(rows)
    return Net(HEADS, seed=seed).fit(X, Y, seed=seed).quantize(), X, Y


def score(net, X, Y, rows):
    Xt, Yt = matrix([r[0] for r in rows]), labels(rows)
    P, out = net.predict(Xt), {}
    for k in HEADS:
        ok = Yt[k] >= 0
        if ok.any():
            learn = Y[k] >= 0
            nb = MultinomialNB().fit(X[learn], Y[k][learn]).predict(Xt[ok])
            out[k] = {"so_cau": int(ok.sum()), "naive_bayes": float((nb == Yt[k][ok]).mean()),
                      "mang_no_ron": float((P[k][ok].argmax(1) == Yt[k][ok]).mean())}
    return out


def dump(path, rows):
    path.write_text(json.dumps([{"cau": t, **{k: HEADS[k][y] if y >= 0 else None for k, y in zip(HEADS, ys)}}
                                for t, *ys in rows], ensure_ascii=False, indent=0), encoding="utf-8")


def train_tell(vocab, tell, seed):
    """Nhờ làm hay chỉ kể. Học riêng, tuyến tính trên cùng đặc trưng, vì dồn các câu này vào
    mạng chính làm phần đoán ý định kém đi khoảng 0,03."""
    rows = generate_tell(vocab, tell, TRAIN_SIZE, random.Random(1000 + seed))
    fit = LogisticRegression(C=10, max_iter=400).fit(matrix([r[0] for r in rows]), [r[1] for r in rows])
    w = fit.coef_[0]
    s = float(np.abs(w).max()) / 127
    return np.round(w / s).astype(np.int8), s, float(fit.intercept_[0])


def tell_probability(model, X):
    w, s, b = model
    return 1 / (1 + np.exp(-(X @ (w * s) + b)))


def unseen_tell(seed):
    rng = random.Random(100 + seed)
    learn, held = split_vocab(rng)
    tell, tell_held = split_tell(random.Random(200 + seed))
    rows = generate_tell(held, tell_held, 4000, random.Random(300 + seed), share=0.3)
    p = tell_probability(train_tell(learn, tell, seed), matrix([r[0] for r in rows])) >= TELL_FROM
    y = np.array([r[1] for r in rows]) == 1
    return float(p[y].mean()), float(p[~y].mean())


def unseen_phrases(seed):
    rng = random.Random(100 + seed)
    learn, held = split_vocab(rng)
    net, X, Y = train(learn, [], seed)
    return score(net, X, Y, generate(held, 2000, rng))


def main():
    people = read_people()
    order = random.Random(7).sample(people, len(people))
    k = max(1, round(len(people) * 0.3)) if len(people) >= 3 else 0
    test_people, learn_people = order[:k], order[k:]
    test = [r for p in test_people for r in p]
    real = [r for p in learn_people for r in p]
    result = {"so_nguoi_hoc": len(learn_people), "so_nguoi_kiem_tra": len(test_people)}

    # 1. Cụm từ chưa gặp, dữ liệu tạm. Lặp 5 lần vì mỗi cách chia cho một số khác.
    with ProcessPoolExecutor(3) as pool:
        runs = list(pool.map(unseen_phrases, range(5)))
        tells = list(pool.map(unseen_tell, range(5)))
    result["cum_tu_chua_gap_du_lieu_tam"] = {
        h: {m: {"trung_binh": round(statistics.mean(r[h][m] for r in runs), 3),
                "thap_nhat": round(min(r[h][m] for r in runs), 3), "cao_nhat": round(max(r[h][m] for r in runs), 3)}
            for m in ("naive_bayes", "mang_no_ron")} for h in HEADS}

    result["nho_hay_ke_cum_tu_chua_gap"] = {
        name: round(statistics.mean(t[i] for t in tells), 3)
        for i, name in enumerate(("nhan_ra_cau_ke_hoac_phu_dinh", "chan_nham_cau_nho_that"))}

    # 2. Mô hình đưa vào app. Không bao giờ học câu của nhóm kiểm tra.
    net, X, Y = train(full_vocab(), real, 0)
    if test:
        result["nguoi_that_chua_gap"] = score(net, X, Y, test)
        dump(DATA / "thu_thap" / "kiem_tra.json", test)
        dump(DATA / "thu_thap" / "hoc.json", real)
    info = {"version": 1, "nguon": f"tam + {len(learn_people)} nguoi" if real else "du lieu tam"}
    tell = train_tell(full_vocab(), {name: getattr(tv, name) for name in TELL}, 0)
    path = ROOT / "assets" / "models" / "hieu_cau.bin"
    net.save(path, {**info, "tell": {"scale": tell[1], "bias": tell[2]}})
    with open(path, "ab") as f:
        f.write(tell[0].tobytes())

    # 3. Kết quả mẫu để test Dart đối chiếu hai cách cài đặt.
    samples = ["Cà phê sữa đá 35k", "mai 9h họp nhóm", "Đổ xăng 80.000đ hôm qua", "hoan hop nhom toi thu 6",
               "Lương tháng 12 về 15tr", "Bao giờ thi giữa kỳ?", "xin chào", "khám răng 500k", "TẬP GYM THỨ 2, 4, 6", "qwzx", "khoan bỏ họp nhóm", "Sáng nay kẹt xe quá"]
    P, told = net.predict(matrix(samples)), tell_probability(tell, matrix(samples))
    (ROOT / "test" / "fixtures").mkdir(exist_ok=True)
    (ROOT / "test" / "fixtures" / "hieu_cau.json").write_text(json.dumps(
        [{"cau": s, **{h: [round(float(x), 5) for x in P[h][i]] for h in HEADS}, "tell": round(float(told[i]), 5)} for i, s in enumerate(samples)],
        ensure_ascii=False, indent=1), encoding="utf-8", newline="\n")
    (ROOT / "ml" / "ket_qua.json").write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8", newline="\n")
    print(json.dumps(result, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
