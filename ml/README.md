# Paisa Pulse — On-Device Classifier Training

Reproducible, zero-dependency Python pipeline that trains the compact pluggable ML fallback model (`assets/models/txn_classifier_v1.json`) used inside Paisa Pulse's `ClassifierChain`.

## Why a Sparse Naive Bayes Model?

- **100% offline & zero native dependencies:** pure Dart inference in `lib/services/classifier/naive_bayes_classifier.dart` (no NDK/C++/TFLite bloat; builds identically on Android, iOS, and Linux CI).
- **Tiny footprint:** ~175 KB sparse JSON (vs. 300 MB–1 GB for an embedded LLM).
- **Instant inference:** `< 0.1 ms` per transaction on Pixel 7 and every iPhone.
- **Pluggable architecture:** sits behind `CategoryClassifier` in `ClassifierChain`, so you can swap in or layer an embedding model (LiteRT/CoreML) or OS-native AI (`Gemini Nano` on Pixel 9+ / `FoundationModels` on iOS) without changing `SmartTagger` or `TransactionPipeline`.

## How to Retrain

1. Add labeled rows to [`ml/dataset.csv`](dataset.csv):
   ```csv
   merchant,vpa,channel,category
   Kaveri Fresh Mart,kaverifresh@okaxis,upi,groceries
   ```
   Valid categories match `ExpenseCategory` enum names (`food`, `groceries`, `transport`, `shopping`, `bills`, `subscriptions`, `health`, `travel`, `housing`, `entertainment`, `education`, `personalCare`, `gifting`, `income`).

2. Run training & 5-fold stratified cross-validation:
   ```bash
   python3 ml/train_classifier.py
   ```
   This overwrites `assets/models/txn_classifier_v1.json` with updated sparse log-likelihood weights, CV accuracy, macro F1, and metadata.

3. Verify inside Flutter:
   ```bash
   flutter test test/classifier_test.dart
   ```
