# MathLink P16 · engineering report
25 December 2026 · experimental iPad source

## What was verified

The starting point was the supplied P15.1 Expanded archive. A separate P14 archive was unavailable. The baseline used its preserved P14 arithmetic code, trained weights and replay driver. Both previews retain the original auto-approval path. Auto was explicitly selected in the test process. The UI default stays Balanced. P15.1 remains the original fallback.

| Auto replay | Exact first readings | Correct without help | Wrong without help | Review |
|---|---:|---:|---:|---:|
| Original 530, before and after | 527 | 522 | 0 | 8 |
| Additional 600, before and after | 589 | 582 | 8 | 10 |

The first set met the target of at least 520 correct and zero wrong on this replay. Both tests use UCI pen digits placed into synthesized rows with an equals trigger. The first set uses scripted OCR. The second uses different arrangements and no OCR. Every intervention counts as review. One additional-set error had the right value with the wrong reading. The Python rational checker verified all 522 original automatic answers. No approval rule was tuned during this run.

For 89 whole human rows across 39 prompts, the legacy app reader returned the exact first transcript 73 times. Four transcripts were approved and all four matched. These are transcript approvals, not automatic answers. This is the same public subset used in an earlier P9 test. No genuinely new multiwriter Apple Pencil benchmark was available. The 89 rows are separate from the layout classification test.

The new layout classifier got the complete set of presence flags right on 517 of 2,500 test expressions. See ML/Layout.md for training, limitations and licenses. No overall handwriting accuracy is inferred. The personal suggestion test improved top-one isolated digit counts from 2,728 to 2,745 of 2,798, a gain of 17. Suggestions fired on 1,676 of those examples with no errors observed. The remaining 1,122 fell back to the glyph model.

## Performance

Swift 6.0.3, optimized Linux x86-64 CPU. The replay timer starts after path decoding and box construction and ends after the decision. It excludes pen-up delay, native grouping, OCR and drawing. The separate layout timer uses 51 warm runs on a single example. No iPad battery, frame rate or memory claim.

| Replay | Median ms | 95th percentile ms |
|---|---:|---:|
| 230 original | 1.188 | 1.555 |
| 300 stress | 1.220 | 2.271 |
| 600 additional | 1.242 | 1.722 |

~~~text
Graph checks passed. One 480-segment quadratic, Linux CPU median/p95 ms 0.24420200020358607 0.33462600003986154
Layout maximum probability difference 2.9802322e-07
Linux layout only ms, median/p95 4.3803629998819815 4.661089999899559
Linux replay ms median/p95 1.276300999961677 1.713499000061347
~~~

## Architecture and status

The PencilKit drawing stays separate from notes. The page groups pen strokes for the existing digit, CNN, equation and row readers. The review path runs the optional Layout15 classifier and local suggestions outside the main actor. The automatic branch bypasses these experiments. The existing 102,144,252-parameter RowNet, 666,270 and 198,974 parameter equation readers, 168,941-parameter Glyph7, 71,445-parameter compact model and 872-support-vector digit classifier remain. Only Layout15 was newly trained. The input archives are excluded from distribution.

| Feature | Status | Scope |
|---|---|---|
| Portable recognition | Implemented and tested | 232 layout fixtures, 103 aligned-ink checks, CNN, equation and RowNet parity, draft and consensus checks. |
| Whole-row layout model | Experimental | Eight presence flags influence Check suggestions only. Weak on integrals and roots. No transformer, joint decoder, symbol relation graph or Core ML export. |
| Personal learning | Implemented but not fully tested | 60 prompted examples, correction learning, raw XY, normalized vectors, CNN embeddings, legacy decoding, deletion and reset. 200-example limit. Local file excluded from iOS backup. Calibration UI and real Pencil improvement unverified. |
| Math engine | Partially implemented | Real-expression tree, bounded Int64 fractions with checked arithmetic for integer inputs, implicit multiplication, powers, factorials, percentages, scientific notation, trig, symbolic derivatives, numerical integrals and legacy polynomial calculus. Float inputs may round. Original domain restrictions still apply. |
| Tutor | Partially implemented | Hints, real degree-two solution sets and polynomial derivative/primitive checks. Uses floating tolerances. No general proof engine or arbitrary calculus step verification. |
| Worksheet | Partially implemented | Live recomputes a block with forward references, functions, cycle and missing-name checks. Old worksheet mode keeps sequential assignments. No cross-page dependency engine or incremental cache. |
| Physics | Implemented and tested | 13 example formulas, compatible compound units and dimension rejection. Formula selection and capitalisation are explicit. Inputs require a space before units. No general dimensional equation inference or affine temperatures. UI pending. |
| Paper and gestures | Experimental | Vertical extension beyond 20,000 points and viewport grid. Five geometry tests. Optional reviewed gestures, lasso, double tap and squeeze need hardware. Single PKDrawing storage remains. No horizontal infinity or segmented ink. |
| PDF and export | Implemented but not fully tested | 1–100 readable pages, separate PDF data and preview, direct Core Graphics background drawing, annotation raster, tiled long sheets, current page, notebook and share sheet. Plain text and supported LaTeX copy. No arbitrary selection of several pages. Original external links may be lost. |
| Persistence | Implemented and tested | Portable create, edit, duplicate, delete, reopen, optional fields, atomic saves, two prior session snapshots, damaged-file preservation, backup recovery and read-only handling without backup. No full history browser. Large saves and export can still occupy the main thread. |
| Native UX and diagnostics | Partially implemented | Original note design, material fallbacks, sample labels, larger targets, review timing and scores. No full accessibility audit, memory instrumentation or device tests. |
| Interactive graphs | Implemented but not fully tested | Three curves, linked parameters, visibility, colors, pan, zoom, trace, full screen, piecewise, polar, parametric, inequality, tables and numerical analysis. Core tests passed. No implicit plots or guaranteed detection of holes, poles and all roots. |
| Mathematical objects | Partially implemented | Graph data in page notes, preview, reopen, edit, duplicate, delete and PDF snapshot. Optional first-curve link uses a saved transcript. No free placement, resize or object undo stack. |
| Statistics | Implemented but not fully tested | Summary, population moments, regression, correlation, scatter, bars and histogram. UI rendering unverified. No probability distributions. |
| 3D and visuals | Experimental | Orthographic wireframe, plane or surface, sphere, fixed vector, rotation, zoom and a 2D unit circle preset. No general 3D engine. |

General CAS features such as arbitrary factorization, simultaneous systems, limits, integration by parts, matrices, complex algebra and series are outside this implementation. A full structural decoder, pressure and orientation training, model updates through Core ML, randomized independent device trials and production readiness remain open.

## Test history and known risks

An initial Linux shared-library test process crashed inside Foundation on resource lookup. The final harness uses a statically linked math module and the affected suites passed. An area test across a cusp initially failed the convergence check. Refining the first Simpson grid resolved it. Numerical quadrature can still miss narrow singularities. Long blank pages can produce many sheets. Recognition snapshots, database encoding and PDF export have main-thread work. Confirmation safeguards reduce the consequences of gesture confusion. The device checklist is still required.

The project passed portable Swift tests and source parsing. Apple-only types were not compiled. The native Playgrounds build, Apple Pencil, Apple Vision, Accelerate, UI performance, rendering and crash behavior on a physical iPad remain unverified. See ML/Verification/P16 for the complete logs. Earlier reports and training notes are historical.

## File changes from P15.1

The following files were added or changed, plus REPORT.md and the verification logs.

- ML/Layout.md
- ML/layout15.py
- ML/layout15_manifest.json
- ML/layout15_metrics.json
- ML/personal15.py
- ML/train_layout15.py
- ML/unseen15.py
- MathInk.swiftpm/Package.swift
- MathInk.swiftpm/Sources/Math/Expression15.swift
- MathInk.swiftpm/Sources/Math/Glyph7.swift
- MathInk.swiftpm/Sources/Math/Graph16.swift
- MathInk.swiftpm/Sources/Math/Layout15.swift
- MathInk.swiftpm/Sources/Math/LinearMath.swift
- MathInk.swiftpm/Sources/Models/Gesture15.swift
- MathInk.swiftpm/Sources/Models/MathExport15.swift
- MathInk.swiftpm/Sources/Models/Notebook.swift
- MathInk.swiftpm/Sources/Models/PlotBridge16.swift
- MathInk.swiftpm/Sources/Models/Worked15.swift
- MathInk.swiftpm/Sources/Resources/Layout15.bin
- MathInk.swiftpm/Sources/Services/NotebookStore.swift
- MathInk.swiftpm/Sources/UI/Calibration15.swift
- MathInk.swiftpm/Sources/UI/DataLab16.swift
- MathInk.swiftpm/Sources/UI/MathLabView.swift
- MathInk.swiftpm/Sources/UI/NotebookEditor.swift
- MathInk.swiftpm/Sources/UI/PencilCanvas.swift
- MathInk.swiftpm/Sources/UI/PlotView16.swift
- MathInk.swiftpm/Sources/UI/Study15.swift
- MathInk.xcodeproj/project.pbxproj
- README.md
- TESTS.md
- Tests/Adapt15.swift
- Tests/AutoReplay.swift
- Tests/Engine15.swift
- Tests/ExportTests.swift
- Tests/GestureTests.swift
- Tests/GraphTests.swift
- Tests/LinkTests.swift
- Tests/StorageTests.swift
- Tests/WorkedTests.swift
- Tests/check_release.py
- Tests/layout_parity.json
- Tests/run.sh
- package.py
