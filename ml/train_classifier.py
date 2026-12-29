#!/usr/bin/env python3
"""
Train a lightweight, offline Multinomial Naive Bayes transaction classifier
for Paisa Pulse using word unigrams, bigrams, and character n-grams (3-4).

Zero external dependencies (Python 3 stdlib only).
Exports a compact JSON artifact to assets/models/txn_classifier_v1.json
that runs in < 0.1 ms per SMS on Android & iOS via pure Dart.

Usage:
    python3 ml/train_classifier.py
"""

from __future__ import annotations

import csv
import datetime as dt
import json
import math
import os
import random
import re
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATASET_PATH = Path(__file__).resolve().parent / "dataset.csv"
OUTPUT_PATH = ROOT / "assets" / "models" / "txn_classifier_v1.json"

TOKEN_RE = re.compile(r"[a-z0-9]+")
NOISE_TOKENS = {
    "pvt", "ltd", "limited", "private", "india", "ind", "inc", "llp",
    "upi", "ref", "utr", "txn", "inr", "rs", "debited", "credited",
    "spent", "paid", "from", "bank", "account", "card", "avl", "bal",
    "the", "and", "for", "with", "via", "com", "net", "org", "co",
    "blr", "mum", "del", "hyd", "chn", "pun", "ggn", "noi", "ok",
    "bangalore", "bengaluru", "mumbai", "delhi", "hyderabad", "chennai",
    "pune", "kolkata", "gurgaon", "gurugram", "noida", "jaipur",
}


def normalize_text(text: str) -> str:
    text = text.lower()
    text = re.sub(r"@([a-z0-9]+)", r" vpa_\1 ", text)
    text = re.sub(r"\d{5,}", " ", text)
    text = re.sub(r"[^a-z0-9_]+", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def extract_features(merchant: str, vpa: str = "", channel: str = "") -> list[str]:
    norm_merchant = normalize_text(merchant)
    raw_words = [
        w for w in TOKEN_RE.findall(norm_merchant)
        if len(w) >= 2 and w not in NOISE_TOKENS
    ]
    feats: list[str] = []

    # Word unigrams (strong semantic signal, weighted 3x)
    for w in raw_words:
        feats.append(f"w:{w}")
        feats.append(f"w:{w}")
        feats.append(f"w:{w}")

    # Word bigrams (2x)
    for i in range(len(raw_words) - 1):
        bg = f"b:{raw_words[i]}_{raw_words[i + 1]}"
        feats.append(bg)
        feats.append(bg)

    # Word-bounded character n-grams (3, 4, 5) — helps match "pharma" in "citypharma",
    # "cafe" in "cafeblue", "mart" in "freshmart", "fuel" in "autocarefuel", etc.
    for w in raw_words:
        if w.isdigit() or len(w) < 3:
            continue
        padded = f"<{w}>"
        for n in (3, 4, 5):
            if len(padded) >= n:
                for i in range(len(padded) - n + 1):
                    feats.append(f"c:{padded[i : i + n]}")

    # Optional VPA handle hints (strong signal for Indian UPI handles)
    if vpa:
        local = vpa.lower().split("@")[0]
        for w in TOKEN_RE.findall(local):
            if len(w) >= 3 and w not in NOISE_TOKENS and not w.isdigit():
                feats.append(f"v:{w}")
                feats.append(f"v:{w}")

    # Keep only very strong channel hints (bank_transfer/auto_debit) as weak 1x signal
    # to prevent channel overfitting on upi vs credit_card.
    ch = channel.lower().strip()
    if ch in {"auto_debit", "bank_transfer", "net_banking"}:
        feats.append(f"ch:{ch}")

    return feats


def load_dataset(path: Path) -> list[tuple[str, str, str, str]]:
    rows: list[tuple[str, str, str, str]] = []
    with path.open("r", encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        for r in reader:
            cat = (r.get("category") or "").strip()
            merchant = (r.get("merchant") or "").strip()
            vpa = (r.get("vpa") or "").strip()
            channel = (r.get("channel") or "").strip()
            if cat and merchant:
                rows.append((merchant, vpa, channel, cat))
    return rows


class MultinomialNB:
    def __init__(self, alpha: float = 0.35, max_vocab: int = 3200):
        self.alpha = alpha
        self.max_vocab = max_vocab
        self.classes: list[str] = []
        self.vocab: list[str] = []
        self.log_priors: dict[str, float] = {}
        self.log_probs: dict[str, list[float]] = {}
        self.default_log_probs: dict[str, float] = {}
        self._feat_index: dict[str, int] = {}

    def fit(self, samples: list[tuple[list[str], str]]) -> None:
        class_counts: Counter[str] = Counter()
        feat_doc_freq: Counter[str] = Counter()
        feat_counts_by_class: dict[str, Counter[str]] = defaultdict(Counter)

        for feats, label in samples:
            class_counts[label] += 1
            for feat in set(feats):
                feat_doc_freq[feat] += 1
            for feat in feats:
                feat_counts_by_class[label][feat] += 1

        self.classes = sorted(class_counts.keys())
        total_docs = sum(class_counts.values())

        # Select informative features by smoothed variance of class ratios + doc freq.
        scored: list[tuple[float, str]] = []
        for feat, df in feat_doc_freq.items():
            if df < 2 and feat.startswith("c:"):
                continue
            probs = []
            for c in self.classes:
                cnt = feat_counts_by_class[c].get(feat, 0)
                probs.append((cnt + 0.5) / (class_counts[c] + 1.0))
            mean_p = sum(probs) / len(probs)
            variance = sum((p - mean_p) ** 2 for p in probs) / len(probs)
            score = variance * math.log1p(df)
            if feat.startswith("w:"):
                score *= 2.0
            elif feat.startswith("v:"):
                score *= 1.5
            elif feat.startswith("b:"):
                score *= 1.3
            scored.append((score, feat))

        scored.sort(key=lambda x: x[0], reverse=True)
        self.vocab = [feat for _, feat in scored[: self.max_vocab]]
        self._feat_index = {f: i for i, f in enumerate(self.vocab)}
        v_size = len(self.vocab)

        # Slightly flattened priors so smaller categories stay fair.
        for c in self.classes:
            self.log_priors[c] = math.log((class_counts[c] + 2.0) / (total_docs + 2.0 * len(self.classes)))

        self.log_probs = {}
        self.default_log_probs = {}
        for c in self.classes:
            counts = feat_counts_by_class[c]
            total_feats = sum(counts.get(feat, 0) for feat in self.vocab)
            denom = total_feats + self.alpha * v_size
            self.default_log_probs[c] = round(math.log(self.alpha / denom), 5)
            self.log_probs[c] = [
                round(math.log((counts.get(feat, 0) + self.alpha) / denom), 5)
                for feat in self.vocab
            ]

    def predict_proba(self, feats: list[str]) -> dict[str, float]:
        # Temperature scaling keeps softmax probabilities realistically calibrated.
        temperature = 6.0
        scores: dict[str, float] = {}
        for c in self.classes:
            s = self.log_priors[c]
            lp = self.log_probs[c]
            default_lp = self.default_log_probs[c]
            for feat in feats:
                idx = self._feat_index.get(feat)
                if idx is not None:
                    s += lp[idx] - default_lp
            scores[c] = s / temperature

        max_s = max(scores.values())
        exps = {c: math.exp(v - max_s) for c, v in scores.items()}
        total = sum(exps.values())
        return {c: v / total for c, v in exps.items()}

    def predict(self, feats: list[str]) -> tuple[str, float]:
        probs = self.predict_proba(feats)
        best_c = max(probs.items(), key=lambda x: x[1])
        return best_c[0], best_c[1]


def cross_validate(
    rows: list[tuple[str, str, str, str]],
    folds: int = 5,
    seed: int = 42,
) -> tuple[float, float, dict[str, tuple[float, float, int]]]:
    rng = random.Random(seed)
    by_class: dict[str, list[tuple[str, str, str, str]]] = defaultdict(list)
    for row in rows:
        by_class[row[3]].append(row)

    buckets: list[list[tuple[str, str, str, str]]] = [[] for _ in range(folds)]
    for cls, items in by_class.items():
        rng.shuffle(items)
        for i, item in enumerate(items):
            buckets[i % folds].append(item)

    tp: Counter[str] = Counter()
    fp: Counter[str] = Counter()
    fn: Counter[str] = Counter()
    correct = 0
    total = 0

    for fold_idx in range(folds):
        test_rows = buckets[fold_idx]
        train_rows = [r for i, b in enumerate(buckets) if i != fold_idx for r in b]

        train_samples = [(extract_features(m, v, ch), c) for m, v, ch, c in train_rows]
        model = MultinomialNB(alpha=0.35, max_vocab=3200)
        model.fit(train_samples)

        for m, v, ch, gold in test_rows:
            feats = extract_features(m, v, ch)
            pred, _ = model.predict(feats)
            total += 1
            if pred == gold:
                correct += 1
                tp[gold] += 1
            else:
                fp[pred] += 1
                fn[gold] += 1

    accuracy = correct / total if total else 0.0
    per_class: dict[str, tuple[float, float, int]] = {}
    f1_scores = []
    for c in sorted(by_class.keys()):
        p = tp[c] / (tp[c] + fp[c]) if (tp[c] + fp[c]) else 0.0
        r = tp[c] / (tp[c] + fn[c]) if (tp[c] + fn[c]) else 0.0
        f1 = (2 * p * r / (p + r)) if (p + r) else 0.0
        f1_scores.append(f1)
        per_class[c] = (p, r, len(by_class[c]))

    macro_f1 = sum(f1_scores) / len(f1_scores) if f1_scores else 0.0
    return accuracy, macro_f1, per_class


def export_compact_model(model: MultinomialNB, cv_acc: float, macro_f1: float, total_samples: int) -> dict:
    # Store sparse log-prob deltas relative to default_log_probs to keep JSON super compact!
    feature_weights: dict[str, dict[str, float]] = {}
    for idx, feat in enumerate(model.vocab):
        diffs: dict[str, float] = {}
        for c in model.classes:
            lp = model.log_probs[c][idx]
            default_lp = model.default_log_probs[c]
            diff = round(lp - default_lp, 4)
            if abs(diff) >= 0.05:
                diffs[c] = diff
        if diffs:
            feature_weights[feat] = diffs

    return {
        "model_id": "paisa_pulse_nb_v1",
        "version": "1.0.0",
        "trained_at": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "training_samples": total_samples,
        "cv_accuracy": round(cv_acc, 4),
        "cv_macro_f1": round(macro_f1, 4),
        "temperature": 6.0,
        "vocab_size": len(feature_weights),
        "classes": model.classes,
        "log_priors": {c: round(v, 5) for c, v in model.log_priors.items()},
        "weights": feature_weights,
    }


def main() -> None:
    rows = load_dataset(DATASET_PATH)
    print(f"Loaded {len(rows)} labeled samples from {DATASET_PATH.relative_to(ROOT)}")

    cv_acc, macro_f1, per_class = cross_validate(rows, folds=5)
    print(f"\n5-fold Stratified CV Accuracy: {cv_acc * 100:.2f}% | Macro F1: {macro_f1 * 100:.2f}%")
    print("\nPer-class metrics:")
    for c, (p, r, n) in per_class.items():
        print(f"  {c:<16} n={n:<3}  precision={p*100:5.1f}%  recall={r*100:5.1f}%")

    # Train final model on full dataset.
    all_samples = [(extract_features(m, v, ch), c) for m, v, ch, c in rows]
    final_model = MultinomialNB(alpha=0.35, max_vocab=3200)
    final_model.fit(all_samples)

    payload = export_compact_model(final_model, cv_acc, macro_f1, len(rows))
    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT_PATH.write_text(
        json.dumps(payload, separators=(",", ":"), ensure_ascii=True),
        encoding="utf-8",
    )
    size_kb = os.path.getsize(OUTPUT_PATH) / 1024
    print(f"\nSaved model to {OUTPUT_PATH.relative_to(ROOT)} ({size_kb:.1f} KB, {payload['vocab_size']} active features)")

    # Quick unseen-merchant generalization smoke check
    probes = [
        ("Kaveri Fresh Mart", "kaverifresh@okaxis", "upi"),
        ("Corner Bistro & Kitchen", "", "credit_card"),
        ("Sharma Medical Hall", "", "upi"),
        ("Highway Fuel Junction", "", "credit_card"),
        ("Royal Orchid Resort Goa", "", "credit_card"),
        ("Anand Hair Studio", "", "upi"),
        ("Wedding Shagun Gift Box", "", "upi"),
        ("XYZ98765", "", "upi"),
    ]
    print("\nUnseen merchant probes:")
    for m, v, ch in probes:
        cls, prob = final_model.predict(extract_features(m, v, ch))
        print(f"  {m:<28} -> {cls:<14} ({prob*100:4.1f}%)")


if __name__ == "__main__":
    main()
