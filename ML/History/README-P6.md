# MathLink Prototype 6 — 0.9.8 (build 19)

Open **MathInk.swiftpm** inside this extracted folder in Swift Playgrounds on iPad. Choose Run. Keep a backup of your notebooks and your Prototype 5 project; the notebook format, Playgrounds app identifier, Xcode identifier, drawing tools, paper styles and UI are deliberately unchanged. This is a development release, **not yet built or tested on Apple hardware**.

## What's different

- New 71,445-parameter calibrated raster/stroke classifier, a learned 10-feature stroke-pair segmentation prior, and a bounded multi-hypothesis layout decoder supplement the retained 102M RowNet model, Vision and geometry recognizers.
- Multiple grouping hypotheses, spatial exponent/subscript detection, stacked fraction/differential candidates, grammar filtering and review on disagreements. Unsupported indexing is not silently multiplied or exponentiated.
- Fingerprinted row caching and cancellation of superseded automatic reads. Generated answers are excluded from input as before.
- Inspect readings in **Check → Recognition details**. Correct/select the transcript before approving. Toggle **… → Compact recognition (P6)**, or **RowNet 102M v5**, to compare.
- **Check → More → Export labeled row…** saves one user-confirmed row to local Files as JSON. Nothing is automatically uploaded.

Read [REPORT.md](REPORT.md) for the full audit, measurements, remaining risks and roadmap. [TESTS.md](TESTS.md) has verification and iPad acceptance steps. [ML/README.md](ML/README.md) records training, attribution and reproducibility.

## Model availability

Run **… → Run recognition check** first. Original expected RowNet fixture: 5y+5=0, 4/4 calculator checks and 6/6 synthetic stroke checks. If RowNet is unavailable use **… → Load RowNet from folder**, then select the extracted folder containing MathInk.swiftpm. This requires about 104 MB of extra device space. Compact weights are compiled into Swift, so do not need Bundle.module. The built-in RowNet check does not measure Vision or real Pencil accuracy.

## Test on a fresh page

| Write | Expected (if confidently recognized) |
|---|---|
| 5+5= | 10 |
| 5³=, 5⁴= | 125, 625 |
| 5y+5=0, then y= below | −1 |
| y=3x³+5x, then stacked dy/dx= | 9x²+5 |
| ∫(3x²+x+5)dx= | x³+x²/2+5x+C |
| 5 over 5, then = | 1 |

If the app requests review, edit the reading rather than forcing it to accept an uncertain answer. The calculator understands the typed examples; live recognition is not guaranteed.

## Train on your own writing

Raw strokes are best. On a fresh page write one symbol or full expression per row. Open **Check**, select the row, edit/select the correct reading, then **More → Export labeled row…**. Save each with a unique name. Keep files from separate sessions in train, validation and test folders; don't split random rows from the same page across them. Do not share names or identifiable school information.

A photographed or PDF homework page also helps with offline vision training, but first needs reliable transcription and segmentation labels. It cannot reconstruct stroke order. The included personal sample preparation script only ingests JSON exports. See ML/README.md. Personal files are not included in this release.

## License and scope

Noncommercial prototype: UCI PenDigits (CC BY 4.0), Google MathWriting (CC BY-NC-SA 4.0). Retain attribution and review dataset/derived-weight conditions before commercial use. No paid credits spent. No external app requests or new third-party Swift dependencies.
