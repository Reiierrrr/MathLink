# Prototype 13 — experimental approval update

Target: at least 520 correct automatic answers out of 530, counting every interaction and incorrect answer as failure. This target is not verified or achieved in this release. P12 baseline: 265 correct automatic, 265 interventions, zero wrong automatic observed on the controlled set. See ML/History/REPORT-P12.md for historical metrics.

P13 adds an exact multi-reader consensus gate in Balanced and Fluid modes. It requires complete stroke coverage, separated layouts, matching OCR primary readings, strong matching shape or joint-row evidence, and matching compact glyph labels. Explicit conflicts, unsupported layout and Precise mode retain existing behavior. The gate is heuristic, not calibrated confidence. Existing models and UI are unchanged. No new training occurred: original datasets are absent and the download failed DNS resolution.

Verification: Swift syntax parse and 12 isolated consensus checks passed. Full recognition regression did not complete within the execution limit. The 530-row benchmark and native iPad build were not run. No new accuracy claim is made. Use Precise if experimental automatic approval is undesirable.
