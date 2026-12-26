# Prototype 17 engineering results

## Mathematics

Math/Algebra17.swift and Matrix17.swift provide bounded rational polynomial operations, rational-root factoring, quadratic solutions including complex roots, linear and quadratic inequalities, square roots, simultaneous linear equations with up to eight variables, determinants, inverses and vector products. Models/Calculus17.swift adds selected substitutions and integration by parts, limits and numerical Taylor expansions up to order eight. Models/Engine17.swift exposes 17 operations including complex arithmetic, finite sums and binomial probabilities. Use the example in each operation for its input format.

395 checks passed, including 338 generated factor and expansion cases. These checks exercise Swift calculations, not the touchscreen. Integer and degree limits apply. Rational-root search cannot factor every polynomial. Integration rules cover selected patterns. Numerical results are estimates. This is a partial computer algebra system.

## Offline recognition

Sequence17 uses 206,018 parameters, local stroke features, attention and CTC. Trained for 20 epochs on 9,166 human MathWriting rows. Validation exact matches were 227/759. The broader test of 720 selected human rows gave 226 exact matches versus 55 for the legacy reader. Only 149 rows fit the legacy grammar. The test restricts alphabet, scripts and length to at most 36 strokes. Encoded prompts were separated across splits. Writer independence is unknown. On the older narrow set of 89 rows the new reader got 47 right versus 73 for the existing reader. These are transcript scores without OCR. Sequence17 offers an alternative draft and cannot authorize an automatic answer. Frame scores are not calibrated confidence.

Visual17 uses 58,858 parameters and two convolution layers over 24×24 digit traces. Training used 6,246 PenDigits samples and validation used 1,248. It classified 3,441/3,498 official test digits correctly. A disagreement at confidence 0.95 or higher can trigger review. It never substitutes a digit.

| Controlled arithmetic replay | Correct Auto | Wrong Auto | Review |
|---|---:|---:|---:|
| Original 530, default |522|0|8|
| Original 530, verifier on |520|0|10|
| Additional 600, default |582|8|10|
| Additional 600, verifier on |582|6|12|

Wrong includes one wrong transcript with the same numeric value on the additional set. These constructed rows do not estimate real iPad performance. The verifier remains optional.

Swift and Python fixture logits matched within 0.000006 on Linux CPU. Apple Accelerate, SwiftUI compilation, Pencil input, memory and latency on iPad still require Apple hardware or SDK testing.

## Attribution

Sequence17 weights and derived MathWriting fixtures adapt Google LLC MathWriting (2024) by resampling and training. Distributed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). Visual17 weights and derived fixtures adapt Alpaydin and Alimoglu's UCI Pen-Based Recognition of Handwritten Digits through rasterization and training under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See TESTS.md for source URLs and ML/Layout.md and ML/README.md for earlier assets. Respect the noncommercial restriction.
