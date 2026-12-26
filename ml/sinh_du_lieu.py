"""Sinh câu huấn luyện tạm và làm nhiễu (bỏ dấu, gõ sai)."""
import random

import tu_vung_tam as tv
from dac_trung import fold

INTENTS = ["add_task", "move_task", "cancel_task", "ask", "expense", "income", "other"]
EXPENSE = list(tv.EXPENSE)
TASK = list(tv.TASK)
_LETTERS = "abcdeghiklmnopqrstuvxy"


def noise(text, rng):
    roll = rng.random()
    if roll < 0.30:
        text = fold(text)
    elif roll < 0.38:
        text = " ".join(fold(w) if rng.random() < 0.5 else w for w in text.split())
    if rng.random() < 0.15 and len(text) > 4:
        i = rng.randrange(1, len(text) - 1)
        kind = rng.randrange(3)
        if kind == 0:
            text = text[:i] + text[i + 1:]
        elif kind == 1:
            text = text[:i] + text[i + 1] + text[i] + text[i + 2:]
        else:
            text = text[:i] + rng.choice(_LETTERS) + text[i:]
    return text


def split_vocab(rng, held_out=0.2):
    """Chia theo CỤM TỪ, không theo câu: cụm ở phần kiểm tra không có trong phần học."""
    def cut(items):
        items = list(items)
        rng.shuffle(items)
        k = int(len(items) * held_out)
        return items[k:], items[:k]

    parts = ({}, {})
    for name, value in (("expense", tv.EXPENSE), ("task", tv.TASK)):
        for p in parts:
            p[name] = {}
        for key, items in value.items():
            for p, chunk in zip(parts, cut(items)):
                p[name][key] = chunk
    for name in ("INCOME", "OTHER", "ADD", "MOVE", "CANCEL", "ASK", "MONEY", "MONEY_IN"):
        for p, chunk in zip(parts, cut(getattr(tv, name))):
            p[name] = chunk
    return parts


def full_vocab():
    names = ("INCOME", "OTHER", "ADD", "MOVE", "CANCEL", "ASK", "MONEY", "MONEY_IN")
    return {"expense": tv.EXPENSE, "task": tv.TASK, **{n: getattr(tv, n) for n in names}}


def generate(vocab, count, rng, with_noise=True):
    """Mỗi mẫu: (câu, ý định, danh mục chi, danh mục việc). -1 là không áp dụng."""
    rows = []
    weights = [30, 10, 9, 16, 22, 8, 5]
    for _ in range(count):
        intent = rng.choices(INTENTS, weights)[0]
        ex_key, tk_key = rng.choice(EXPENSE), rng.choice(TASK)
        e, t = rng.choice(vocab["expense"][ex_key]), rng.choice(vocab["task"][tk_key])
        w, a = rng.choice(tv.WHEN), rng.choice(tv.AMOUNT)
        y = INTENTS.index(intent)
        ex = tk = -1
        if intent == "add_task":
            text, tk = rng.choice(vocab["ADD"]), TASK.index(tk_key)
        elif intent == "move_task":
            text, tk = rng.choice(vocab["MOVE"]), TASK.index(tk_key)
        elif intent == "cancel_task":
            text, tk = rng.choice(vocab["CANCEL"]), TASK.index(tk_key)
        elif intent == "ask":
            text = rng.choice(vocab["ASK"])
        elif intent == "expense":
            text, ex = rng.choice(vocab["MONEY"]), EXPENSE.index(ex_key)
            if text == "{e}":  # chỉ có ghi chú: "đổ xăng" có thể là việc hoặc khoản chi
                y = -1
        elif intent == "income":
            text, e = rng.choice(vocab["MONEY_IN"]), rng.choice(vocab["INCOME"])
        else:
            text = rng.choice(vocab["OTHER"])
        text = text.format(e=e, t=t, w=w, a=a)
        rows.append((noise(text, rng) if with_noise else text, y, ex, tk))
    return rows


TELL = ("KEEP", "UNPAID", "STATE")
REQUESTS = ("add_task", "move_task", "cancel_task", "expense", "income")


def split_tell(rng, held_out=0.2):
    """Như split_vocab, cho các câu kể và câu bảo đừng làm."""
    parts = ({}, {})
    for name in TELL:
        items = rng.sample(getattr(tv, name), len(getattr(tv, name)))
        k = int(len(items) * held_out)
        parts[0][name], parts[1][name] = items[k:], items[:k]
    return parts


def generate_tell(vocab, tell, count, rng, share=0.15):
    """[(câu, 1 nếu chỉ kể hoặc bảo đừng làm, 0 nếu nhờ làm)]"""
    rows = [(text, 0) for text, y, *_ in generate(vocab, count, rng)
            if y >= 0 and INTENTS[y] in REQUESTS]
    for _ in range(int(len(rows) * share / (1 - share))):
        kind = rng.choice(TELL)
        text = rng.choice(tv.STORY if kind == "STATE" else tell[kind]).format(
            e=rng.choice(vocab["expense"][rng.choice(EXPENSE)]), t=rng.choice(vocab["task"][rng.choice(TASK)]),
            w=rng.choice(tv.WHEN), a=rng.choice(tv.AMOUNT), d=rng.choice(tv.DAY), s=rng.choice(tell["STATE"]))
        rows.append((noise(text, rng), 1))
    return rows
