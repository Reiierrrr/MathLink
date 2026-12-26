# MathLink 12 · recognition evaluation

Version 0.14.0 (25) · 25 December 2026

## How often does the full editor open?

On 530 controlled arithmetic examples, **8 needed a full edit** to recover the intended expression in the Balanced workflow. This counts the actions available in the app, using a simulated user who knows which reading is right. It is not an accuracy score or a guaranteed limit for new notes.

| Action required to reach the reference expression | Rows |
|---|---:|
| Answer inserted automatically | 265 |
| Tap a correct draft | 248 |
| Change one digit in a draft, then tap to insert | 9 |
| Open the full editor | 8 |
| Total | 530 |

There were **265 rows requiring user input**. Six had no usable draft. Two had a draft with the wrong structure. The other 257 could be handled directly in the notebook. The first draft was correct on 231 of 259 rows with a draft. Check the equation before selecting it. The test assumes the user can choose the best available option. It does not simulate mistaken taps or time the interaction.

The **Review** column below includes every row that failed automatic approval, including drafts. Only the automatic insertion decision is used for that column. The 530 rows have been inspected during development. The digit correction workflow was designed after inspecting misses, so these are regression results. See ML/Verification/P12/inline.log.

## Whole handwritten lines

These results use the Swift recognition engine with the same pre-grouped pen paths in both builds. An exact match requires the whole normalized expression. The app's first suggestion can include an editable draft. The grammar column counts only the first candidate accepted by MathLink's syntax rules. Every row remains in the denominator, including unsupported expressions.

| Set | Version | First suggestion | Grammar | Top three grammar | Approved | Wrong approvals |
|---|---|---:|---:|---:|---:|---:|
| Additional human rows | P11 | 343/436 (78.7%) | 304 | 338 | 18 | 2 |
| Additional human rows | P12 | 342/436 (78.4%) | 303 | 336 | 24 | 2 |
| Unseen subset | P11 | 100/114 (87.7%) | 95 | 105 | 4 | 0 |
| Unseen subset | P12 | 99/114 (86.8%) | 94 | 104 | 6 | 0 |
| P8 holdout | P11 | 39/66 (59.1%) | 38 | 47 | 0 | 0 |
| P8 holdout | P12 | 37/66 (56.1%) | 36 | 48 | 0 | 0 |
| Development | P11 | 89/97 (91.8%) | 82 | 84 | 4 | 0 |
| Development | P12 | 87/97 (89.7%) | 80 | 84 | 4 | 0 |

First suggestions on the 436 additional rows fell by one. P12 approved six more transcripts, with two wrong approvals in each version. The results do not establish a general increase in handwriting accuracy.

The new set contains 436 rows and 171 prompts from the next 75,000 MathWriting training entries. The 114-row subset contains 99 prompts absent from the earlier extracted prompts and both assembled training pools. These are custom splits, with possible writer overlap and repeated prompts. The subset is included in the 436. The earlier 66 rows cover just 13 prompts. The 97 development rows were used in earlier design decisions. See ML/README.md for the exact procedure. None of these counts establishes a personal recognition rate.

These replays supply no Apple Vision OCR, no page grouping and no extra equals-sign trigger. Approvals refer to accepted transcriptions, which are distinct from correct automatic answers. For prompt-weighted averages, see the logs under ML/Verification/P12.

## Automatic answer tests

| Assembled rows | Version | Exact reading | Correct automatic | Wrong automatic | Review |
|---|---|---:|---:|---:|---:|
| Original | P11 | 222/230 | 120 | 0 | 110 |
| Stress | P11 | 271/300 | 132 | 0 | 168 |
| Combined | P11 | 493/530 | 252 | 0 | 278 |
| Original | P12 | 225/230 | 132 | 0 | 98 |
| Stress | P12 | 270/300 | 133 | 0 | 167 |
| Combined | P12 | 495/530 | 265 | 0 | 265 |

The 530 controlled examples use assembled arithmetic with handwritten digits, generated layouts and scripted OCR responses. They include intentional conflicts. A wrong transcript counts as a failure even when the numerical result coincides. The reference result uses the calculator on the known label. These sets are regression tests, not a random sample of iPad notes. Zero observed mistakes cannot establish zero risk.

## What changed

The previous 198,974-parameter equation reader remains available. The additional 666,270-parameter network uses a wider representation and a residual layer for a seven-stroke context. An equal blend of both models improved exact symbol sequences from 325 to 341 on 746 broad validation rows. Requiring every position to be correct changed the count from 267 to 275. These are model-selection results on a larger alphabet, before the app decoder. The calculator and the optional 102M RowNet are unchanged.

## Verification limits

The math and recognition modules were compiled on Linux using Swift 6.0.3. The app source passed syntax checks. The Xcode project file passed the property list check. Swift and Python agree on the quantized P12 fixture within 0.000012 on the logits. Device testing is still needed for the native build, Accelerate, Vision, Apple Pencil and latency. See TESTS.md for the procedure.
