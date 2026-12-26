# MathLink Prototype 8 · recognition results

25 December 2026 · 0.10.0 (21) · Swift Playgrounds and Xcode source

**The original 97-row benchmark rose from 44 correct first readings to 82, or 84.5%.** The P8 result on a separate set of 66 rows was 38 correct, or 57.6%. This build has not demonstrated 80% accuracy on unfamiliar handwriting.

## Exact whole-row results

| Pre-segmented human handwriting | P7 original | P8 original | P7 held out | P8 held out |
|---|---:|---:|---:|---:|
| First grammar-compatible candidate | 44/97 | 82/97 | 13/66 | 38/66 |
| That score with each prompt weighted equally | 36.9% | 84.2% | 24.6% | 67.3% |
| Correct within three candidates | 57/97 | 84/97 | 20/66 | 47/66 |
| First suggestion including review drafts, no OCR | 43/97 | 89/97 | 14/66 | 39/66 |
| First suggestion with each prompt weighted equally | 37.7% | 93.3% | 28.5% | 71.1% |
| Transcripts approved without review, no OCR | 9 | 4 | 1 | 0 |
| Incorrect approvals, no OCR | 6 | 0 | 0 | 0 |

The main score uses the unchanged P7 syntax check and normalized text comparison. All strokes and the entire text must match the scoring rules. Skips and syntax failures count as misses. Eight original reference lines and two held-out lines fall outside those rules. The app can show unfinished or unsupported drafts for correction, so the suggestion rate differs from the main score. Neither metric measures automatic answer insertion. With no OCR votes or final equals trigger supplied, most human examples required review.

The development rows include 55 distinct prompts, one repeated 24 times. They informed model and decoder choices. The held-out set was scored after freezing the model and Swift reader. It contains 13 distinct prompts, 65 lines with raised digits and nine with an equals sign. Its notation is harder and its distribution differs. Neither set guarantees separate writers. Both come from the public MathWriting train partition. The P8 training split excluded both sets and matching prompts. See ML/README.md for details.

## Build and checks

The bundled P8 network trained on 6,019 real handwritten rows and an additional arithmetic pass with a pool of 4,414 assembled examples. It uses nearby stroke geometry, an alignment loss and separate position scores. Stacked fraction fragments retain the earlier glyph reader. Low-confidence readings can require a correction. Large overlapping strokes, uncommon notation, long sequences and raised digits remain difficult.

Swift 6.0.3 on Linux passed 99 mathematics checks, 232 recognition and layout fixtures, 103 aligned ink checks, storage tests and all model parity checks. The P8 fixture had a maximum absolute output difference below 0.00001 against Python. The alignment test matched exhaustive enumeration. The portable full-reader replay with assembled arithmetic layouts returned 222/230 and 271/300 correct first transcripts. It wrote 120 and 132 correct automatic answers, respectively, with zero incorrect answers in those controlled runs. These examples use simulated layouts and OCR conflicts. They do not estimate real handwriting accuracy.

The app source was syntax-checked. Compilation against the Apple SDK, Swift Playgrounds import, Apple Pencil, Accelerate and live OCR still need an Apple device or Mac. The bundle contains source and embedded trained models. See README.md to run it, TESTS.md to reproduce results and ML/History/REPORT-P7.md for the earlier version.
