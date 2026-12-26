# MathLink P18 · handwriting evaluation

The target is at least 576 exact matches on the original 720 human MathWriting rows. Every row counts. A wrong superscript or missing character fails the row.

| Reader | Exact matches | Accuracy |
|---|---:|---:|
| P17 Sequence17 |226/720|31.4%|
| P18 Sequence18 |317/720|44.0%|

The new reader is a draft option in Check. Its output never authorizes an automatic answer. In Check, inspect alternatives and diagnostics. The page menu toggles Sequence18 drafts. P17's reader remains packaged for comparison.

## Training and selection

The first run used the original 9,166 human expressions for 42 epochs. We kept epoch 24 by minimum validation loss. The second run resumed the best checkpoint through epoch 14 with a new optimizer and 8,819 additional human expressions from the official training partition. We allowed single-level scripts beyond digits in auxiliary training. The final two of its 18 epochs used only the original training set. The second candidate was selected by validation exact matches, with loss as a tiebreaker.

The two candidates and their equal-weight average of frame logits were compared on validation only. The selected configuration was mean with 310/759 validation matches. The selected configuration has 578,436 parameters, five residual layers with three-stroke windows, layer normalization and SiLU, and two CTC frames per stroke. Training used no generated rows. The extra set may include more examples of existing training prompts. The combined pool has disjoint record IDs and encoded prompts from validation and test. Writer overlap is unknown. The 720-row set contains 486 distinct prompts and has been used for earlier releases. It covers a restricted alphabet and at most 36 strokes. It does not measure general handwriting or end-to-end solver accuracy.

The strong and strongExact fields in ML/sequence18.json are exploratory counts above a validation-selected sum of log frame probabilities. No rows were removed from the main result. This diagnostic does not control app approvals.

Swift CPU output was compared with the PyTorch fixture. See ML/Verification/P18 for logs. Apple Accelerate, SwiftUI compilation and Apple Pencil input were not tested.

Sequence18 weights and fixture adapt Google LLC MathWriting 2024 through resampling, encoding and training. Distributed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). Source link and reproduction instructions are in TESTS.md. Earlier engine results and licenses are in ML/History/REPORT-P17.md.
