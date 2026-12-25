"""Tách đặc trưng. PHẢI giống hệt lib/ai/sentence_model.dart (có test đối chiếu)."""
import math
import re
import unicodedata

BUCKETS = 1 << 14
_TOKEN = re.compile(r"[^\W\d_]+|[0-9]+")


def fold(text):
    text = unicodedata.normalize("NFD", text)
    return "".join(c for c in text if not unicodedata.combining(c)).replace("đ", "d")


def tokens(text):
    text = unicodedata.normalize("NFC", text).lower()
    # Mọi con số thành "0": mô hình đoán ý, còn số tiền và ngày giờ do luật đọc.
    return ["0" if t[0] in "0123456789" else t for t in _TOKEN.findall(text)]


def _hash(text):
    h = 0x811C9DC5
    for b in text.encode("utf-8"):
        h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF
    return h % BUCKETS


def features(text):
    words = tokens(text)
    plain = [fold(w) for w in words]
    out = []
    for w, p in zip(words, plain):
        out.append(_hash("w:" + w))
        out.append(_hash("f:" + p))
        padded = "<" + p + ">"
        out += [_hash("c:" + padded[i:i + 3]) for i in range(len(padded) - 2)]
    for i in range(len(words) - 1):
        out.append(_hash("b:" + words[i] + " " + words[i + 1]))
        out.append(_hash("g:" + plain[i] + " " + plain[i + 1]))
    return out


def scale(n):
    return 1 / math.sqrt(n) if n else 0.0
