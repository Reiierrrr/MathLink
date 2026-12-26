# MathLink Prototype 7 engineering report

25 December 2026 · 0.9.9 (20) · Source release for Swift Playgrounds and Xcode

## What changed in practice

A handwritten 5 followed by a raised 4 can be a two-stroke digit above a base. The new recognizer compares that grouping with alternatives such as a separate 2 and 1. When two credible readings disagree on a number, MathLink asks for confirmation. This applies even if both readings give the same answer, as happens with 5/5 and 6/6.

On a development replay of 230 rows the new version wrote 121 correct automatic answers and asked for 109 reviews. P6 wrote 40 correct answers, 5 wrong ones and asked for 185 reviews. These numbers describe a controlled replay. **Real iPad performance remains unknown.** The biggest remaining limitation is reading longer, naturally written expressions.

## Matched comparisons

The original P6 archive matched the handoff SHA-256 identifier. The same public data, model resources, label conventions and default recognition settings were used for both versions. We ran the comparisons from source on Linux with Swift 6.0.3. The report from the previous release is preserved in ML/History/REPORT-P6.md.

| Task | P6 | P7 | What was tested |
|---|---:|---:|---|
| UCI official test digits | 3,375/3,498 | 3,412/3,498 | One correctly grouped digit at a time, all 21 classes available |
| Handwritten 5 | 304/335 | 324/335 | Same official test |
| MathWriting isolated validation symbols | 99/127 | 111/127 | ID-disjoint validation used for model selection |
| MathWriting flat expressions, exact first reading | 32/97 | 44/97 | Raw paths from complete human-written expressions |
| Same expressions, correct in top three | 46/97 | 57/97 | First three grammar-compatible candidates |

P6 isolated-symbol counts come from the original training metrics. The expression comparisons and both replays were rerun. The P7 model had zero direct 5-to-6 or 6-to-5 substitutions on these isolated UCI digits. It still missed 11 fives and 7 sixes. The weakest digit by proportion was 1 at 329/364. Neither this result nor the small validation set predicts recognition for a particular writer.

The 97 expressions came from two known development subsets of MathWriting, with 37 and 60 eligible examples. The first subset rose from 15 to 18 correct, the second from 17 to 26. These are flat layouts selected for the supported alphabet. The decoder receives a whole row. It has no Vision results, page detection, calculator or approval policy in this diagnostic. P7 still missed 53 rows, including some functions, parentheses, multiplications and repeated digits.

### Development replay of 230 assembled expressions

Each row contains official UCI digit traces in generated coordinates. The operator strokes and any OCR votes are synthetic. A trailing equality flag is supplied. P6 and P7 were both scored against the exact string and the reference value. Incorrect automatic output includes any accepted transcript mismatch even when the displayed answer happens to be correct.

| Kind | N | P6 exact | P7 exact | P7 correct auto | P7 wrong auto | P7 review |
|---|---:|---:|---:|---:|---:|---:|
| Addition | 75 | 43 | 72 | 56 | 0 | 19 |
| Conflicting OCR | 30 | 11 | 28 | 0 | 0 | 30 |
| Equal numerator and denominator | 50 | 36 | 49 | 26 | 0 | 24 |
| Powers | 75 | 47 | 72 | 39 | 0 | 36 |
| **Total** | **230** | **137** | **221** | **121** | **0** | **109** |

This set was used during debugging. Four incorrect automatic decisions in an intermediate version traced to a bent stroke and crossbar on 7 being labeled as a plus. We added straightness checks, an operator grammar guard and a regression example. The final result is a development measurement.

### Additional replay of 300 assembled expressions

This second set was generated with a different seed and evaluated on the final recognition logic. It reuses the UCI test population. The arrangements are new, but the digit writers overlap the other replay. The conflicts deliberately swap operands while leaving the sum unchanged.

| Kind | N | P6 exact | P7 exact | P7 correct auto | P7 wrong auto | P7 review |
|---|---:|---:|---:|---:|---:|---:|
| Number plus fraction | 60 | 0 | 56 | 32 | 0 | 28 |
| Powers and flattened OCR | 60 | 24 | 57 | 43 | 0 | 17 |
| Swapped operands in OCR | 60 | 10 | 52 | 0 | 0 | 60 |
| Two separate fraction bars | 60 | 0 | 49 | 23 | 0 | 37 |
| Unequal fraction | 60 | 40 | 57 | 37 | 0 | 23 |
| **Total** | **300** | **74** | **271** | **135** | **0** | **165** |

P6 accepted 46 exact answers and 4 incorrect transcriptions, each with a coincidentally correct value. It requested 250 reviews. P7 reviewed all 60 conflicts. Zero wrong automatic answers observed in these samples cannot establish a zero error rate. Both replays omit Apple OCR, drawing latency, physical equals detection and the iPad user interface. The paired output logs are in ML/Verification.

## Implementation

1. **Glyph recognition.** A new 168,941-parameter CNN combines a 28 × 28 antialiased raster and 24 trajectory features. Its 170,744-byte signed-int8 payload is embedded directly in Swift. The prior compact network checks the same stroke group. The original RowNet and stroke-affinity weights are unchanged. The models share training sources, so agreement can still be wrong.
2. **Grouping.** A bounded beam tracks consumed stroke IDs. It tries nearby nonconsecutive pairs, including a stroke that crosses another symbol's x range. Splitting closely overlapping strokes incurs a stronger penalty. Every emitted candidate accounts for each input stroke once. The search considers up to 64 strokes and the four nearest unclaimed positions in x order. More complex cases can still fail.
3. **Layout.** A local median-of-slopes fit helps group mildly slanted rows. Existing spatial rules still decide superscripts. Up to four disjoint bars can form fraction components with a prefix, intervening arithmetic or a suffix. Overlapping owners and ambiguous adjacency are rejected. Nested fractions, unrestricted two-dimensional notation and a learned relation graph remain outside the supported scope.
4. **Approval.** The default P7 path keeps per-symbol IDs, scores, margins and supporting labels. A typed disagreement blocks automatic insertion even if a later advisory is cleared. Visual agreement, confidence, the gap to the next reading and structural checks inform the decision. These thresholds are engineering choices without personal or device calibration. Review is still common.
5. **Notebook.** The app retains its original identity, storage format, drawing tools and blue overlays. Editing a page can invalidate an existing automatic answer even with automatic insertion switched off. The review sheet can reopen the row associated with a recent result. Diagnostics include grouping and recognition timings, input boxes and glyph assignments. The notebook store still serializes the entire notebook collection.
6. **Privacy and reproducibility.** Training used the locally available, checksum-verified public PenDigits and MathWriting data and generated variations. No private handwriting, external inference service or paid training credits were used. The training script, calibration, weights, logs, test commands and attribution are included. See ML/README.md for the data terms.

## Verification and limits

- Passed 99 math checks, 232 recognition and layout checks, 94 checks with aligned centerlines, and the storage suite. The 94 checks include multiple assertions per fixture and do not represent 94 independent samples.
- Swift matched all 808 CNN input features on each of ten Python reference cases. Maximum absolute logit error was about 0.0000115. The older compact and RowNet numerical checks also passed.
- The Swift sources and manifest were parsed, and the Xcode project property list was validated. The platform-independent code was compiled and executed. This Linux environment has no Apple SDK, so it could not build, launch or sign the iOS app, exercise Apple Pencil and Vision or measure on-device speed. The Accelerate path also needs Apple-side parity testing.
- Test a fresh writing session on the intended iPad before using the app in a live demonstration. Review the first transcription separately from the answer. Check corrections, rapid writing, page changes and saved notebooks. See TESTS.md for the procedure.
