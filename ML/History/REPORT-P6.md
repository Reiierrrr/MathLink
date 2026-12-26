# MathLink Prototype 6 — Engineering and validation report
**25 December 2026 · 0.9.8 / build 19 · development release**

## 1. Executive assessment

Prototype 5 substantially improved isolated digits, but its full-expression accuracy was bottlenecked by premature symbol grouping, fixed input positions, incomplete two-dimensional layout interpretation and conflicting recognizers. Prototype 6 adds a compact, genuinely trained classifier and a learned stroke-affinity prior, retains the existing model as fallback, searches multiple segmentations and adds a conservative decision layer. It improves controlled readings and reduces incorrect automatic answers in the new replay. It does **not** yet establish reliable iPad handwriting recognition. Incorrect accepted results remain and most synthetic-layout replay requests still require manual review. The deliverable is an engineering prototype for immediate device testing, not a finished production recognizer.

The supplied P5 ZIP and screen recording were inspected. The source, package, original training tools, weights, documentation, recognition tests, math tests, UI and storage paths were reviewed. P5 remains intact. No user screen recording or notebook ink is included in training or the release. No paid training credits were used.

### Decisions in brief
- Preserve the notebook UI, blue answers, library, paper styles, tools and storage format.
- Keep calculation deterministic and local; handwriting recognition and solving are distinct tasks.
- Keep RowNet v5 (unchanged weights) and Vision as existing evidence. Do not replace working features with an unproven neural decoder.
- Add smaller learned components for fast hypothesis search. Do not scale the 102M parameter count merely for marketing.
- Abstain on uncertainty and let the student choose/edit a transcript. A mathematically plausible result is not proof of correct handwriting recognition.
- Limit expensive work and retain offline compatibility. A physical iPad build and usability run are still required.

## 2. Audit of the current implementation

| Component / source | P5 implementation and weakness | P6 changes |
|---|---|---|
| PenSymbols.swift / PenLine | Greedy grouping into glyphs from overlapping bounding boxes and synthetic contour matching; a merge or split is irreversible before joint inference. | Crossing-plus geometry repair; compact crop evidence for stacked notation; bounded alternate segmentations in separate decoder. |
| RowNet.swift | 12 positions, independently supplied 16×16 masks, 3,072 inputs, 30,720 hidden units, 252 logits. 102,144,252 parameters. Quantized 103,859,188-byte MLR5. Relies on correct grouping and fixed slots. Cannot directly infer relationships in a 2D expression. | Retain original model and fallback resource loading. Skip expensive pass only under tightly gated compact/OCR agreement, excluding rows containing 5/6. |
| LinearMath.swift / SpatialInk | Spatial rules estimate line groups, exponents, fraction stacks and preceding context, with size and distance assumptions. Some late edits changed the stroke order assumed by trailing equality. | Detect rightmost equality despite late edits; detect lowered marks and flag unsupported subscripts; token-local relative height and position inform candidate layout. Existing page rows/context retained. |
| InkRecognition.swift | Vision returns OCR candidates; pen path and RowNet fuse evidence; score thresholds are not calibrated for device data. Model-only readings need review, but correlated mistakes and arbitration can still approve wrong digits. | Compact ranked alternatives, calibrated glyph scores, grammar veto, competing digit check at moderate confidence, explicit review on materially different plausible expressions. Preserve legacy primary when new uncorroborated candidate is insufficient. |
| NotebookEditor.swift / InkReader | Whole-page row grouping, debounce, nearby row OCR, recent result cache; detached tasks could outlive newer strokes; context repeated OCR. | Propagate task cancellation, fingerprint raw rows, cap cache at 64 readings, attach context only after cache retrieval, clear on engine toggle/model recovery; export labeled row JSON only on request. |
| Notebook.swift / NotebookStore.swift | Local encoded notebook records and drawing data, automatic answer metadata. | Existing schema and identifiers unchanged. Existing user-versus-generated ink separation and answer invalidation retained. |
| Swift Playgrounds resources | Bundle lookup plus manual recovery; older Bundle.module failure. | No Bundle.module, no new Swift package dependency. Compact weights embedded in Swift source. Keep MLR5 recovery path. |
| Mathematical engine | Deterministic local solver, polynomial math, contextual assignment, derivative/integral, graph and step tools. | Preserved prior mathematical functionality. Added recognizer grammar to avoid silently evaluating malformed candidates. |

The central failure is the product of several error probabilities: correct segmentation, correct class, relation, context, approval and calculation. High isolated digit accuracy cannot establish accuracy of an entire expression. A dense row model predicting fixed positions cannot undo a missing stroke, merged neighbors, or incorrect 2D linearization.

### Video observations and regression targets

The recording is approximately 117 seconds. Visual observations, not raw stroke or debug logs:
- First part: writing 5+5= can succeed and show 10.
- Around 20–30s: raised powers remain unresolved and competing readings trigger review.
- Around 40s: apparent 5³ yields blue 216 (the result of 6³), an important false acceptance; other raised powers stall.
- Middle: y assignment and forms such as 5y+5 are difficult to associate with an appropriate solve context.
- Later: x=5 followed by 5x+5 succeeds with 30.
- Final part: function plus stacked dy/dx exhibits spatial/context recognition difficulty.

The user's reported fraction, integral, plus/arrow and 5/6 failures were treated as regression targets. Random long strokes identified as a hardware issue were not used as training evidence. Timestamps are approximate, and visibility does not establish which engine made an individual error.

## 3. Implemented P6 architecture

PencilKit user strokes → page row geometry / trailing equals → Vision & existing pen evidence → compact glyph logits and learned pair prior → bounded alternative segmentation + spatial/grammar checks → retained RowNet when needed → contextual previous-row binding → approval or review → deterministic solver → blue result.

### 3.1 Compact glyph model

New architecture: 264 → 192 → 96 → 21. Inputs comprise 256 centerline-raster pixels and eight geometry/stroke features (relative aspect ratio, stroke count, pen start/end, displacement and path length). Two hidden ReLU layers; signed-int8 weights per output with Float32 scales and biases. Network size: **71,445 parameters**; binary payload **73,612 bytes** (base64 representation is larger). Calibration temperature 2.33061407315632 derived from joint validation logits. The MLR5 and new MLG6 weights have independent hashes. Swift performs local inference with no ML dependency. Compact logits match Python to 7.6293945e-06 max absolute error on ten fixture traces.

P6 adds the 71K network rather than replacing the 102M model outright. The compact payload is about 1,411 times smaller than the P5 payload; total packaged model footprint remains approximately 104 MB because RowNet is retained. Runtime memory depends on the decoded arrays and whether RowNet is loaded, and is not equal to these file sizes.

### 3.2 Learned segmentation prior

Logistic regression with ten normalized rectangle features (relative centers, overlap on each axis, gaps, width/height ratios, two aspect ratios); supervised by known pairs of symbol strokes within MathWriting parent expressions. Positive pairs share a symbol annotation; negatives belong to distinct annotated symbols within a proximity threshold. Training/validation/held-out split by parent sample ID. It supplements geometry, does not mandate a grouping. No handwriting provider ID is encoded in the classifier. The model can still mis-group overlapping symbols because supervision is incomplete and the held-out distribution has many positive pairs.

### 3.3 Layout and candidate search

Search a bounded lattice over left-to-right spatially ordered strokes, grouping 1–4 strokes per glyph and maintaining alternative hypotheses with a capped beam. Include crossed-plus/equality/bar geometry and score candidates with glyph probabilities and learned merge evidence. Relative token size and placement help identify raised/lowered marks. Recursively inspect single fraction stacks and separate numerator/denominator; a verified dy/dx pair is a differential context request rather than ordinary division. Distinguish impossible grammar before promotion. Rank alternate candidates independently of solved value; expose candidate and confidence diagnostics in Check.

Limitations: contiguous groups in sorted x-order still cannot model arbitrary disconnected/nonlocal strokes. Nested or multiple stacks, integral limits, radical trees, matrices, cross-line simultaneous equations and indexed symbolic variables are not comprehensively recognized. x vs × remains context-sensitive and unresolved in some writing. The existing line/column grouping handles multiple requests but is not a general page-level graph parser. Unsupported subscript hints require review rather than implementing general symbolic subscripts.

### 3.4 Context and safety

The local solver reads existing nearby assignment, a prior linear equation for an isolated variable request, or an earlier function for a derivative. Context is attached after retrieving cached raw line results. The compact model cannot authorize an answer on confidence alone; aligned conflicting digits trigger review even at moderate candidate confidence. Strong OCR/shape agreement may recover recognized powers or crossed plus signs. Do not silently choose a reading just because it yields a neat answer.

A weakness persists: multiple recognizers can agree on the same wrong label. Calibrated glyph scores are not calibrated expression probabilities or a safety guarantee. This is evidenced by remaining automatic replay errors.

### 3.5 Responsiveness and storage

Cancelable automatic reads, detached work cancellation handlers, geometry-bounded decoders, recent-row fingerprints and a bounded raw OCR/recognition cache reduce repetitive work. Whole-page lightweight geometric grouping can still occur; no full notebook OCR is intentionally run after every stroke. Vision may not interrupt an in-flight framework call instantly. Old generated answers remain excluded from recognition; model toggles don't rewrite the notebook schema. UI and navigation remain P5's design. The added features are existing menu toggles and an export action.

## 4. Training methodology, datasets and licensing

### Actually used
| Dataset | Use | Split / provenance |
|---|---|---|
| UCI PenDigits original UNIPEN | Real digit pen traces | 6,244 train (25 writers), 1,250 validation (5 independent writers), 3,498 official test (14 held-out writers). No test fitting. |
| Google MathWriting isolated subset | 21-class supported symbols | 505 train, 127 validation, disjoint IDs; writer identity not available for a writer-disjoint guarantee. |
| Google MathWriting full parent sample partial annotations | Stroke merge geometry | 197 train, 46 validation, 36 held-out parent samples. 698/248/125 nearby labeled pairs. |
| Synthetic glyphs and transformed real samples | Rare class and geometric robustness | 37,517 compact training examples total including the 6,749 real records, augmentation and synthetic patterns. |

The project verified the UCI archive and 160 MiB MathWriting published archive prefix by SHA-256. The additional 352 MiB prefix reproduced the prior expression diagnostic. No full data archive is shipped. Ten small attributed UCI traces remain in the parity metrics for numerical regression. The classifier uses training/validation partition before fitting and validation for epoch selection and temperature. Same test digit set is used for P5/P6 comparison. The pair model is not trained to predict an entire expression; it uses real annotated geometry from full parent expressions. Attempts to obtain official full-expression validation/test coverage were limited to an excerpt: the strict flat filter produced zero eligible rows from the inspected 100 validation and 100 test entries. No independent MathWriting sequence accuracy is claimed.

### Dataset research / attribution
- E. Alpaydin and F. Alimoglu, UCI Pen-Based Recognition of Handwritten Digits (1996): https://doi.org/10.24432/C5MG6K — CC BY 4.0, https://creativecommons.org/licenses/by/4.0/. Original pen coordinates vertically reflected and rasterized; pen lifts retained.
- Google LLC, MathWriting (2024), Gervais, Fadeeva and Maksai: https://arxiv.org/abs/2404.10690 and https://github.com/google-research/google-research/tree/master/mathwriting — data CC BY-NC-SA 4.0, https://creativecommons.org/licenses/by-nc-sa/4.0/; repository software licensing distinct. The data is used here noncommercially. Rasterization, augmentation and pair feature extraction are modifications. Preserve source credit and applicable share-alike/noncommercial conditions. Obtain legal/licensing review before commercial distribution of any derived weights.
- CROHME 2014: https://www.isical.ac.in/~crohme/ — useful structured online mathematical benchmark, dataset release listed CC BY-NC-SA 3.0; confirm exact edition and conditions before obtaining. Not trained on here.
- MNIST: https://archive.ics.uci.edu/dataset/683/mnist+database+of+handwritten+digits — UCI listing CC BY 4.0; offline cropped digits lack stroke order. Not used; PenDigits is a better match for this pipeline.
- EMNIST: https://www.nist.gov/itl/products-and-services/emnist-dataset — broader offline character coverage; review dataset-specific license and provenance before use. Not used.
- HASYv2: https://arxiv.org/abs/1701.08380 — handwritten LaTeX symbols; paper describes ODbL licensing, verify archive-specific terms/attribution. Not used.
- MathWriting+ structural annotation research is relevant to relation learning; check specific data terms before integration. No data or results from it attributed to this release.

### Adaption Lab
Reviewed publicly described Adaption/AutoScientist and Tiny AutoScientist capabilities, focused on model adaptation and compact/edge models: https://docs.adaption.ai/ and https://adaption.ai/. No verified public pathway was established for training arbitrary stroke-sequence encoders/CTC or exporting a custom Core ML handwriting model. Credits might be suitable only if the service confirms custom datasets, architectural objectives and offline export. Before any spend, request supported input/target format, train/validation controls, model export, privacy terms, costs and credit usage. **No credits were spent or account actions performed.** Local CPU training was available and used.

## 5. Measured results — separate test types

### 5.1 Isolated real digits (official UCI unseen-writer test, correctly grouped)
| Measure | P5 RowNet | P6 compact |
|---|---:|---:|
| All digits | 3,324/3,498 = 95.03% | 3,375/3,498 = 96.48% |
| 3 | 328/336 = 97.62% | 334/336 = 99.40% |
| 4 | 338/364 = 92.86% | 355/364 = 97.53% |
| 5 | 309/335 = 92.24% | 304/335 = 90.75% |
| 6 | 325/336 = 96.73% | 328/336 = 97.62% |
| 5 incorrectly called 6 | 0 | 0 |
| 6 incorrectly called 5 | 0 | 1 |
| Composed additions with perfect grouping | 1,585/1,749 = 90.62% | 1,631/1,749 = 93.25% |

The 5 class regressed; the more compact model does not uniformly improve all digits. The isolated data do not reproduce the user's 5→6 failure, which points to actual handwriting/domain shift, segmentation and OCR fusion issues. The composed additions reuse the same test digits and a synthetic plus: not an independent complete handwriting benchmark.

Validation: 1,222/1,250 PenDigits (97.76%), 99/127 MathWriting supported isolated symbols (77.95%). International mathematical symbol generalization remains weak. At temperature-calibrated confidence ≥0.90 the official UCI test accepts 3,045 isolated predictions, 17 wrong; ≥0.98 accepts 2,516, four wrong. These are classifier statistics, not automatic answer rates.

Pair prior held-out: 103/125 (82.4%) accuracy, precision 0.869, recall 0.921, F1 0.894, AUC 0.866. Validation: 196/248 (79.03%) accuracy. Test split is 101/125 positive, so an all-positive baseline is 80.8% accuracy; discrimination metrics and downstream tests matter more than this raw accuracy. No independent writer split for MathWriting is claimed.

### 5.2 Real complete flat expressions — development diagnostic
| Archive subset | P5 joint candidate exact | P6 candidate exact | P6 top 3 |
|---|---:|---:|---:|
| First 37 eligible | 8 | 15 | 20 |
| Next 60 eligible | 15 | 17 | 26 |
| All 97 | 23 (23.71%) | 32 (32.99%) | 46 (47.42%) |

39.1% relative increase in exact matches, 9 additional rows. P6 produces at least one grammar-plausible candidate for 87/97, P5 joint emitted a result for 79/97. These are the same development examples as P5 with raw row supplied, not a blind test. The decoder was adjusted using them. Repeated prompts/writers may occur. No Vision, multline page grouping, auto-approval or live iPad testing. 65 of 97 top-1 mistakes mean the recognition task is far from solved.

Candidate-only elapsed time (optimized Linux Swift, not iPad; one observed run):
| Subset | P5 median / p95 | P6 median / p95 |
|---|---:|---:|
| 37 | 3.57 / 6.49 ms | 1.05 / 1.82 ms |
| 60 | 3.37 / 5.17 ms | 0.76 / 1.86 ms |

Does not represent full application latency because P6 can still invoke both networks and Vision or wait for the user to finish writing.

### 5.3 Controlled raw-stroke replay (real UCI digits, synthetic layouts/operators and simulated OCR)
New fixed-seed 230-row diagnostic. All sampled digits from UCI's official held-out writers; synthetic positions and plus; fractions deliberately same digit; some samples repeat. No Vision/PencilKit or raw real expression layout. Expected result and primary transcript checked separately. We evaluated the initial design and tightened conflict checks on this same replay; therefore it is a development diagnostic.

| Category | P5 exact primary / total | P6 exact primary / total | P5 correct auto / wrong auto / review | P6 correct auto / wrong auto / review |
|---|---:|---:|---:|---:|
| Addition | 43/75 | 43/75 | 8 / 5 / 62 | 8 / 3 / 64 |
| Power | 45/75 | 47/75 | 17 / 1 / 57 | 17 / 0 / 58 |
| Same-digit fraction | 15/50 | 36/50 | 15 / 1 / 34 | 15 / 0 / 35 |
| Contradictory simulated OCR | 11/30 | 11/30 | 0 / 3 / 27 | 0 / 2 / 28 |
| **Total** | **114/230** | **137/230** | **40 / 10 / 180** | **40 / 5 / 185** |

P6 exact primary 59.57% versus 49.57%. Wrong automatic answers per request reduced 4.35% → 2.17%; among accepted answers, wrong 10/50=20% → 5/45=11.11%. Correct automatic coverage remains 40/230 (17.39%). These are not acceptable final-product error/coverage rates. Some correct results occur despite a wrong transcription (especially identical fractions); the two metrics are not interchangeable. Power primary exact: 62.67%; fraction primary exact: 72%. Neither establishes real expression or actual iPad accuracy. Whole replay wall-clock around 1.06 s P5 and 1.24 s P6 on Linux; a repeat measured 1.12 s and 1.21 s. Peak standalone child process RSS on the repeat was 147,420 KiB P5 and 147,484 KiB P6 (roughly 144 MiB each, with existing RowNet loaded). No OCR included. These are Linux process measurements, not iPad memory. P6 extra evidence costs processing, even though compact standalone inference is faster.

### 5.4 Software regression and missing measurements
- 221 existing recognition/layout tests preserved; 11 new checks produce 232 total; final P6 run passed 232/232.
- 99 mathematical tests; storage tests; existing RowNet numerical parity maximum logit difference 0.001701355; compact numerical parity as above.
- Hardware-independent calculator supports the typed target equations, powers, polynomial derivative/integral and fraction. Simulated calculus and layout fixtures exist; no real handwriting calculus exact-match rate measured.
- Linux Swift 6.0.3 cannot compile/link SwiftUI, PencilKit, Vision and AppleProductTypes or run the iPad app. Swift source syntax parsed, but Apple API type compatibility, model loader, animation, Pencil feel and UI export require actual device build.
- Actual iPad false auto rate, recognition accuracy, latency, peak memory and responsiveness unknown. Disabled automatic solving or manual correction is appropriate when accuracy matters.

## 6. Math capability and demo readiness

Core typed engine already supports arithmetic, decimals, powers, linear equations/assignments, quadratic helper, basic trig/log, polynomial differentiation/integration, definite integral syntax, graph/steps tools. Core typed cases from brief:
- 5+5= → 10; 5³ → 125; 5⁴ → 625; 5/5 → 1.
- 5y+5=0 then y= → −1.
- y=3x³+5x then dy/dx= → 9x²+5.
- ∫(3x²+x+5)dx= → x³+x²/2+5x+C.

No claim these handwriting examples work reliably yet. General simultaneous equation systems, robust scientific notation, arbitrary symbolic calculus, root/limit layout, indexed variables, generalized functions and step-checking of all content remain roadmap. Existing typed features were not rewritten. For demo, prioritize simple numeric operations, raised powers, one-variable solve, one fraction and one polynomial derivative using real practice examples, with Check available as graceful recovery.

## 7. Personal handwriting strategy

The user's actual handwriting is valuable for domain adaptation. **Raw PencilKit points are most valuable**, because stroke order and geometry are preserved. P6's local export (Check → More → Export labeled row…) produces JSON with schema mathlink-ink-v1, verified transcript and selected row's translated strokes; no names, page IDs or notebook titles. It is explicit and local, not an upload. Review content before sharing. Photographs and PDFs are useful for offline layout and raster learning, but cannot recover actual pen order; ground truth must be provided manually rather than trusted from the imperfect app.

Recommended first collection:
- 20–40 isolated examples each of 3, 4, 5, 6, 7, 8, 9, +, −, ×, x, y, d, integral and equality; realistic variation.
- 50–100 full rows including addition, multiplication, 2nd/3rd/4th powers, stacked fractions with different numerator/denominator, linear equations, two-line context, derivative and integral.
- Include ordinary homework and test writing, not only carefully rewritten examples. Remove identifiers, marks and unrelated text; use only samples the owner chooses to share.
- Hold out entire writing sessions/pages (e.g. 60% train, 20% validation, 20% final test) to avoid leakage, with varied pen size and note style.
- The new ML/personal_samples.py validates local exports and refuses exact duplicate strokes across splits. It builds private row fixtures; only isolated supported classes can optionally enter train_compact.py through --personal-train. Full-expression fixtures support validation and future training, not automatic token labels. Do not include held-out labels in training. No personal model training has occurred.

If the user shares 10–20 homework/test pages, label representative expression crops for offline recognition, and request raw stroke exports in parallel. Evaluate before and after on genuinely unseen sessions. Ask permission before uploading to any cloud service. User can choose to keep all sample data local.

## 8. Priorities to mid-January 2027

| Priority | Work | Measurable release gate (targets, not achieved) |
|---|---|---|
| 0 | Install P6 on iPad, confirm package builds and existing notebook loads. Run real Pencil smoke and rapid edits. Repair Apple compiler errors if any. | 100% device smoke cases; no stale writes or notebook loss. |
| 1 | Collect personal labeled session splits; fix 5/6, +/arrow, x/×, cubed/fourth power and stacked fraction. Record raw ink and candidate diagnostics with consent. | On reserved demo-session set: ≥90% exact on simple arithmetic/powers, zero wrong auto in at least 100 test requests; report coverage and sample size. |
| 2 | Improve row/column linking and relation-aware decoder; explicit fraction/derivative trees and math grammar. | ≥85% exact on held-out simple fractions and main calculus targets; verify ambiguity review. |
| 3 | Prototype true expression-trained encoder: input both ink raster and variable-length stroke sequence, relation labels from structured data. | Compare writer-disjoint full-expression exact match, edit distance, structural metrics, selective accuracy, p95 and memory against P6 before changing default. |
| 4 | Apple optimization, native testing, demo script and fail-safe correction. | No drawing frame stalls noticed in repeated use; profile p95 from end-of-writing under a chosen target, e.g. 500 ms excluding debounce; validate offline startup and fallback. |

Possible architectures: lightweight CNN improves raster glyph discrimination; stroke Transformer sees sequence and pen lifts; CTC handles variable-length flat rows without fixed segmentation but is not sufficient for nested 2D relations; graph relation model assigns right/above/below/inside edges and recursive layout; image/stroke encoder-decoder can produce syntax-constrained LaTeX or MathML with positional relations but requires much more diverse complete-expression data, training and deployment validation. For the deadline, use the compact hybrid with bounded search and a lightweight graph/CTC exploration as next phase. The chosen measured compact MLP is pragmatic and not claimed to outperform untested CNNs/Transformers. A staged Core ML conversion on Mac would improve accelerator usage, but no Apple SDK here. Compare models on identical held-out examples and memory/latency, not parameter count alone.

## 9. Packaging and acceptance

The release verification passed archive CRC, source equality, manifest and Xcode references, original RowNet hash and embedded compact payload hash. The ZIP includes Swift Playgrounds project, Xcode project, source, trained unchanged P5 and new P6 weights, scripts, historical docs and tests. No raw downloaded datasets or supplied video in ZIP. Release version bumped; identifiers and data schema unchanged. Resource recovery remains available and compact weights are embedded, avoiding the Bundle.module compiler issue. Check file integrity using package.py and Tests/check_release.py. See TESTS.md for device checklist and README.md for install. No Apple-side build guarantee is made until the owner tests on iPad.

**Bottom line:** a real ML and engineering improvement, with calibrated evidence, more complete expression candidates and fewer wrong automatic answers in controlled replay. Remaining limitations — 5 accuracy regression, low full-expression exact match, poor auto coverage, limited 2D grammar and unknown iPad behavior — should drive the demo and next research cycle. Do not present any controlled result as iPad accuracy.
