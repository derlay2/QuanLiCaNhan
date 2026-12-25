"""Mạng nơ-ron: tổng véc-tơ đặc trưng -> lớp ẩn ReLU -> 3 đầu ra. Tự viết bằng numpy."""
import json
import struct

import numpy as np
from scipy.sparse import csr_matrix

from dac_trung import BUCKETS, features, scale


def matrix(texts):
    data, idx, ptr = [], [], [0]
    for text in texts:
        f = features(text)
        idx += f
        data += [scale(len(f))] * len(f)
        ptr.append(len(idx))
    return csr_matrix((np.array(data, np.float32), idx, ptr), shape=(len(texts), BUCKETS))


def softmax(z):
    z = np.exp(z - z.max(1, keepdims=True))
    return z / z.sum(1, keepdims=True)


class Net:
    def __init__(self, heads, dim=32, hidden=64, seed=0):
        r = np.random.default_rng(seed)
        self.heads = heads  # {tên: [nhãn]}
        self.p = {"E": r.normal(0, 0.05, (BUCKETS, dim)), "W": r.normal(0, 0.15, (dim, hidden)), "b": np.zeros(hidden)}
        for h, labels in heads.items():
            self.p["W_" + h] = r.normal(0, 0.1, (hidden, len(labels)))
            self.p["b_" + h] = np.zeros(len(labels))
        self.p = {k: v.astype(np.float32) for k, v in self.p.items()}

    def predict(self, X):
        p = self.p
        h = np.maximum((X @ p["E"]) @ p["W"] + p["b"], 0)
        return {k: softmax(h @ p["W_" + k] + p["b_" + k]) for k in self.heads}

    def fit(self, X, ys, epochs=6, batch=64, lr=0.004, decay=2e-5, drop=0.3, smooth=0.1, seed=0):
        """Adam. Bảng E chỉ cập nhật các hàng có trong lô, nên chạy nhanh hơn nhiều."""
        p, r = self.p, np.random.default_rng(seed)
        m = {k: np.zeros_like(v) for k, v in p.items()}
        v = {k: np.zeros_like(x) for k, x in p.items()}
        seen = np.zeros(BUCKETS, bool)
        seen[np.unique(X.indices)] = True
        p["E"][~seen] = 0  # đặc trưng chưa gặp thì không đóng góp gì
        step, total = 0, epochs * (X.shape[0] // batch + 1)

        def adam(k, rows, grad):
            grad = grad + decay * p[k][rows]
            m[k][rows] += 0.1 * (grad - m[k][rows])
            v[k][rows] += 0.001 * (grad * grad - v[k][rows])
            up = np.float32(rate / (1 - 0.9 ** step))
            p[k][rows] -= up * m[k][rows] / (np.sqrt(v[k][rows] / np.float32(1 - 0.999 ** step)) + np.float32(1e-8))

        for _ in range(epochs):
            order = r.permutation(X.shape[0])
            for s in range(0, len(order), batch):
                ids = order[s:s + batch]
                x = X[ids]
                rows, col = np.unique(x.indices, return_inverse=True)
                # Bỏ ngẫu nhiên 20% đặc trưng để mô hình không dựa vào đúng một từ.
                x = csr_matrix((x.data * (r.random(len(x.data)) > 0.2), col, x.indptr), shape=(len(ids), len(rows)), dtype=np.float32)
                e = x @ p["E"][rows]
                z = e @ p["W"] + p["b"]
                on = ((z > 0) * (r.random(z.shape) > drop) / (1 - drop)).astype(np.float32)
                h = z * on
                g, gh = {}, np.zeros_like(h)
                for k, labels in self.heads.items():
                    y = ys[k][ids]
                    ok = y >= 0
                    d = softmax(h @ p["W_" + k] + p["b_" + k]) - np.float32(smooth / len(labels))
                    d[np.arange(len(y))[ok], y[ok]] -= 1 - smooth
                    d *= (ok[:, None] / max(ok.sum(), 1)).astype(np.float32)
                    g["W_" + k], g["b_" + k] = h.T @ d, d.sum(0)
                    gh += d @ p["W_" + k].T
                gz = gh * on
                g["W"], g["b"] = e.T @ gz, gz.sum(0)
                step += 1
                rate = lr * (1 - step / (total + 1))
                adam("E", rows, x.T @ (gz @ p["W"].T))
                for k in g:
                    adam(k, slice(None), g[k])
        return self

    def quantize(self):
        """Nén bảng véc-tơ xuống int8; các lớp nhỏ còn lại giữ float32."""
        s = float(np.abs(self.p["E"]).max()) / 127
        self.q, self.s = np.round(self.p["E"] / s).astype(np.int8), s
        self.p["E"] = self.q.astype(np.float32) * np.float32(s)
        return self

    def save(self, path, info):
        layers = ["W", "b"] + [n + "_" + h for h in self.heads for n in "Wb"]
        head = json.dumps({"buckets": BUCKETS, "dim": self.q.shape[1], "hidden": len(self.p["b"]), "scale": self.s,
                           "heads": self.heads, "layers": layers, **info}, ensure_ascii=False).encode()
        head += b" " * (-(4 + len(head)) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<I", len(head)) + head + self.q.tobytes())
            for k in layers:
                f.write(self.p[k].astype("<f4").tobytes())
