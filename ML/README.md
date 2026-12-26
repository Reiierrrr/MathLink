# Prototype 12 · expanded equation reader

The new model is derived from Google MathWriting 2024 and UCI PenDigits. The new trained weights are distributed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). See the sources and reuse section below for attribution. Both equation models are stored in EquationWeights.swift. The P11 model payload, glyph models, stroke-merge model and RowNet remain unchanged.

## Training and confidence

The starting point is the original 38-epoch base checkpoint from P8. The new network widens the hidden layers to 256, 320 and 224 channels by duplicating selected neurons and dividing their outgoing weights across copies. A third context window with a residual connection increases the receptive field from five to seven strokes. Dropout breaks the symmetry between duplicate channels. The 94 outputs predict 91 symbols or continuations and three vertical roles. This is a local sequence reader. It cannot use arbitrarily distant context.

All layers are then updated using the full transcript alignment loss. Each epoch uses all 6,019 human training rows plus 1,100 sampled from 4,388 assembled rows. The latter use isolated training symbols and templates from mix8.py without its natural-crop option. Neither the 97 development rows nor the 66 original held-out rows are training inputs. There are no private notebook examples. We selected the lowest validation loss over the first seven epochs, epoch 4. Training continued separately past this selection window. This release freezes epoch 4. The provided training script stops after three non-improving epochs. The release replay in training12.log covers the selection window and the separate quantized export. Its export-only mode uses an existing checkpoint.

The 666,270 parameters serialize to 674,100 bytes with per-channel int8 weights, Float32 scales and biases. We fitted a temperature of 1.298 for the character logits on the 746 validation rows by minimizing alignment loss after quantization. This scaling softens the raw distribution. Position logits retain their original scale. Validation favored a 50/50 average of the scaled logits with the older 198,974-parameter equation model for exact symbol strings. The new pair has 865,244 parameters, separate from the optional 102M RowNet. Raw validation counts in comparison12.log precede layout, grammar and automatic approval. They include a broader alphabet than the calculator accepts.

The added approval rule requires both top readings to match stroke for stroke. For non-geometric glyphs the symbol classifier must score at least 0.92 with margin 0.78, and the combined sequence reader at least 0.58 with margin 0.30. Existing layout separation, explicit conflicts and recoverable-hint restrictions still apply. The readers share some data and geometry. Their agreement is a heuristic, not a probability of a correct answer. Precise and the previous-model switch disable this extra rule.

## Reproduce

Use a separate copy for training. First follow the P8 steps below through training the base checkpoint and creating the natural mix. Retain the bundled P8 weights in EquationWeights.swift for the comparison, since train8.py overwrites that file. Save the natural sample metadata before preparing the other mix. Record the toolchain and thread count since fine-tuning and quantization can vary with hardware.

~~~bash
cp ../data/mixmeta.json ../data/mixmeta_natural.json
python3 ML/mix8.py ../data
python3 ML/audit8.py ../data
OPENBLAS_NUM_THREADS=3 OMP_NUM_THREADS=3 python3 ML/train12.py ../data --install
OPENBLAS_NUM_THREADS=1 python3 ML/compare12.py ../data
~~~

For the fresh row replay use the first 838860800 bytes of the same MathWriting archive as new12.gz in the data directory. SHA-256 is 8bfd596399a3b4eccffdc4da3910e8d0151844fefdfc07a4b6f1fb3509157ee7. Run python3 ML/fresh12.py ../data. It uses human training entries 75001 through 150000 in archive order, excludes isolated-symbol parents, and retains digit-containing rows in the supported baseline/raised-digit alphabet. The smaller subset excludes all token/role prompts in the earlier extracted data and flattened text in either assembled training pool. Writers may overlap. These are custom splits within the public train directory.

---

# Prototype 8 · training on complete handwritten expressions

The app ships with the trained P8 model in EquationWeights.swift. It runs locally with no model download or training step on the iPad. The earlier P7, P6 and RowNet models are unchanged. The source credits and noncommercial reuse conditions in this file apply to P8. The new weights are offered under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/), with attribution to Google MathWriting 2024 and UCI PenDigits as detailed below.

## Data and split

- The public MathWriting prefix contains the complete symbol metadata. The extractor inspects the first 75,000 train entries, keeps human ink, and excludes the parent sample IDs of isolated symbol annotations. It supports flat rows and a subset of single-level superscripts and subscripts. Large structures such as LaTeX fractions and matrices are excluded. Each retained transcript has 2 to 40 tokens.
- The 97 rows from the P7 diagnostic were set aside before fitting. Every other normalized prompt was split by the first 32 bits of SHA-256 on the UTF-8 string P8-split/ followed by the whitespace-free normalized label, modulo 100. Values 0–79 train, 80–89 validate, and 90–99 test. Different writers can share a fold and a writer may appear in multiple folds.
- Training and validation require 1 to 64 nonempty strokes and at least one stroke per symbol. The 6,019 training rows contain 3,587 unique prompts, 67,987 strokes and 51,335 symbols. There are 2,740 lines containing an equals sign. Only 309 training rows fit the narrower digit-containing target grammar. Much of the training signal comes from broader handwriting, including letters, signs and scripts. There are 746 validation rows.
- For the new test, keep the 66 digit-containing rows in the P7 symbol alphabet with baseline symbols or raised digits. No stroke-count or readability exclusions are applied to this test. Its 13 prompts differ from all training, validation and P7 prompts. This is a custom holdout within the public train folder. The prompt counts matter because a few formulas repeat many times. The official MathWriting test split was not used for the P8 score.
- The same P7 training split contributed 6,244 UCI digits and 505 MathWriting symbols for shape support. P8 receives no personal notes, videos, private datasets or exported notebook samples.

## Optimization and inference

1. Resample each pen stroke at 24 equal arc-length positions, keep the original pen index and sort by horizontal center. Use 128 features per stroke covering shape, movement, position and both neighbors. The training code randomly varies scale, shear, position, point noise and stroke direction.
2. Train all layers together from full transcripts. A 160-unit dense layer processes individual strokes. Two overlapping three-stroke windows project to 192 and 128 units. Each output has 91 character or continuation logits and three vertical position logits. This gives a local context of up to five strokes. The monotone forward/backward loss sums over all contiguous assignments of strokes to symbols, including adjacent identical digits. Extra strokes of a glyph extend its first stroke. The position loss has weight 0.5. A geometry prior fades out over the first eight epochs.
3. Train for 38 epochs with Adam. Each epoch mixes 1,800 randomly selected training symbols with all real training rows. Keep the checkpoint with the lowest broad validation loss. For arithmetic adaptation, reuse groups from training sequences whose entire greedy character reading already matches the annotation. Use groups of up to three strokes, with minimum probability 0.65. These crops have inferred boundaries. They are not new human annotations.
4. Assemble 4,414 additional training rows from these groups, other training symbols and generated pen templates. Exclude held-out prompt text. Fine-tune from the base checkpoint with all 6,019 real rows and a sample of 2,050 assembled rows per epoch. Keep epoch 7 of 12 by validation loss. The shipped arithmetic variant was selected after comparing alternatives on the original 97 development rows. Those rows must never be presented as a blind test.
5. Quantize weights to signed 8-bit integers with per-output-channel scales and Float32 biases. There are 198,974 trainable parameters and 202,996 serialized bytes. The raw quantized arithmetic model matched all tokens on 325/746 broad validation rows, or 267/746 with every position correct. The base checkpoint scored 342 and 279 respectively. This tradeoff favored the narrower calculator domain. See equation8_metrics.json, base8_metrics.json, training8.log, refine8.log and audit8.log.
6. The app ranks up to 48 partial assignments per stroke and combines sequence scores with P7 shape evidence and geometry. Its calculator vocabulary remains smaller than the training vocabulary. Confidence uses scores from the full vocabulary, so unsupported writing reduces confidence. A score is evidence for a local stroke group, with no calibration guarantee for an entire row. Flat strokes are assigned once each. The structured fraction path uses the earlier glyph reader for fragments. The solver does not vote on candidate text.

## Reproduce P8 in a working copy

Use the verified files pen.zip, mw.gz (160 MiB prefix) and mw2.gz (352 MiB prefix) described below. The downloader is only needed if the archives are absent. Use Python 3.12, NumPy 2.3.5, SciPy 1.17.0, scikit-learn 1.8.0, GNU gzip and a C++17 compiler. Commands run at the project root and overwrite generated weights. Use a new sibling data folder. Pinning versions and threads still permits small hardware-dependent differences.

~~~bash
set -eu
mkdir -p ../data
python3 ML/download_ink.py ../data --extra-rows
export OPENBLAS_NUM_THREADS=2 OMP_NUM_THREADS=2
python3 ML/prepare8.py ../data
python3 ML/features8.py ../data
g++ -std=c++17 -O3 -shared -fPIC ML/align8.cpp -o ../data/align8.so
python3 Tests/Alignment8.py ../data
python3 -u ML/train8.py ../data > ML/training8.log
cp ML/equation8_metrics.json ML/base8_metrics.json
export OPENBLAS_NUM_THREADS=1
python3 -u ML/mix8.py ../data --natural > ML/harvest8.log
python3 ML/audit8.py ../data > ML/audit8.log
python3 -u ML/train8.py ../data --mixed > ML/refine8.log
cp ../data/equation8_metrics.json ML/
cp ../data/EquationWeights.swift MathInk.swiftpm/Sources/Math/
~~~

For evaluation with the shipped weights, skip training. Run prepare8.py, features8.py and the downloader with extra rows described in [TESTS.md](../TESTS.md). For a new experiment, keep the same data boundaries and create another untouched test set before making further changes. No raw full-row data or intermediate checkpoints are bundled.

---

# Prototype 7 handwriting model

The P7 app supplements the models below with a 168,941-parameter convolutional classifier trained from scratch. See [glyph7_metrics.json](glyph7_metrics.json) for the split, selected epoch, calibration, per-class counts, model checksum and reference outputs. [glyph7_training.log](glyph7_training.log) records the run. Credits and reuse conditions are in the Sources and reuse section below. Keep the Google MathWriting attribution and CC BY-NC-SA 4.0 terms with the derived model.

## Data and implementation

- UCI PenDigits contributed 6,244 original training digits. We kept the same five writers for validation (1,250 digits) and reserved the official 3,498 test digits for evaluation. MathWriting contributed 505 isolated training symbols with 127 reserved for validation by record ID. These symbol records can share writers.
- The 38,701 training examples include transformations and synthetic patterns. Five and six receive four transformed copies per training digit. Other digits receive two. Transforms include shear, jitter, aspect changes, stroke reversals and pen-order variation. No schoolwork, private PDF crops or notebook exports were used.
- Each input combines a 28 × 28 antialiased centerline raster and 24 features. They encode aspect ratio, stroke count, first and last point, endpoint distance, path length, an eight-bin direction histogram and eight local directional sums. Two stride-two convolutions (5 × 5 × 12, then 4 × 4 × 32) feed a 192-unit dense layer joined with the features at its input. Output order is the P6 alphabet. Training uses Adam, cross-entropy and dropout. The validation score weights digits by 0.76 and symbols by 0.24. Epoch 19 was selected from 21 epochs.
- The GLY7 payload is 170,744 bytes. It uses signed 8-bit weights and per-channel Float32 bias and scale arrays. Temperature was fitted after quantization on the two validation sets. The reported temperature applies to individual symbols. It gives no guarantee about the probability of an entire expression.
- Swift uses Accelerate for matrix products on Apple platforms and a portable path on Linux. The Swift parity tests reuse ten existing UCI traces from the P6 metrics. Confirm accelerated parity on an Apple build before using the app in a live demo.

## Reproduce

Use the verified public archives described below. Run these commands at the project root in a working copy. The training step overwrites the generated P7 Swift weights and metrics. Rebuilding on different BLAS implementations can produce different bytes.

~~~bash
OPENBLAS_NUM_THREADS=2 OMP_NUM_THREADS=2 python3 -u ML/train_glyph7.py ../data > ML/glyph7_training.log
python3 ML/replay_p6.py ../data
python3 ML/replay7.py ../data
~~~

The final two commands create test arrangements. Both reuse the same official UCI test population. The additional 300 cases use a second seed and contain unequal fractions, two bars, addition before a fraction, powers with flat simulated OCR, and swapped operands with the same sum. Keep both sets out of training. The personal-training option below is specific to the older P6 classifier. The P7 training command has no personal-data input.

---

# Prototype 6 additional recognition models

The P5 RowNet weights below are retained unchanged. P6 adds two learned components:

- Compact classifier: 264 input features (256 raster, 8 stroke/geometry), two ReLU dense layers (192, 96) and 21 class logits. 71,445 parameters, 73,612-byte int8 payload with float32 bias/scales, embedded in Swift. Temperature fitted on validation (2.3306). PenDigits: 6,244 training, 1,250 validation (five separate writers), 3,498 official test (14 unseen writers); 505 MathWriting isolated symbols train, 127 validation disjoint by IDs. 37,517 examples including synthetic/augmented. The metric JSON retains ten small UCI-derived parity traces with attribution; these are test fixtures, never fitting input.
- Stroke merge: logistic regression over 10 normalized pair-geometry features, trained from known symbol stroke annotations within full MathWriting parent expressions. 197 train/46 validation/36 held-out parent sample IDs; 698/248/125 pairs. This is partial supervision, not a full-expression sequence recognizer.

See compact_metrics.json, merge_metrics.json and training logs for measured results, exact weights and methods. Both use the same noncommercial data terms and credits as below. Model selection was on validation, not official UCI test. The 97 expression diagnostic was reused during engineering and is not independent. Official MathWriting validation/test excerpts contained no expressions meeting the strict flat filter; no benchmark accuracy is claimed for them.

## Reproduce P6

Run from a copy of the P6 source. Use Python with NumPy, SciPy and scikit-learn plus GNU gzip. Download verified prefixes with the existing downloader (see below), then:

~~~bash
OPENBLAS_NUM_THREADS=4 OMP_NUM_THREADS=4 python ML/train_compact.py ../data
python ML/train_merge.py ../data
python ML/replay_p6.py ../data
~~~

The last script creates controlled evaluation rows, not fitting data. Training commands overwrite the compact/merge Swift weights; keep shipped weights backed up. A future retraining may alter hashes; update release tests and rerun benchmarks before packaging.

## Personal handwriting (opt-in)

1. Export corrected rows from Check → More → Export labeled row… into local Files.
2. Separate entire sessions/pages into private train/validation/test directories. No automatic upload. Avoid identifiable labels and unrelated notes.
3. Validate/export private fixtures:

~~~bash
python ML/personal_samples.py --train ../private/train --validation ../private/val --test ../private/test --output ../private/splits
~~~

4. Optional experimental retraining of the compact glyph classifier **in a separate working copy**: `python ML/train_compact.py ../data --personal-train ../private/splits/train.json`. Only supported isolated glyphs are added to the training pool; complete expression rows are retained for separate sequence/layout evaluation and future supervised segmentation. This option has not been used for the supplied weights because no personal samples were provided. Never pass validation or test to the fitting command. Re-evaluate public test digits, personal validation/test sessions and auto-answer risk before shipping any personal checkpoint. The current temperature is calibrated on public validation; personal calibration needs its own evaluation.

PDF/photos need manual verified row transcription and separate offline image pipeline, not this raw-stroke importer. Do not automatically label your data using the existing recognizer.

---

# RowNet 102M v5

This is the handwriting model in MathLink Prototype 5. It runs on the device. It is a 21-class symbol recognizer with 12 output positions. The notebook groups strokes, supplies spatial structure and checks competing readings before solving. The model cannot learn the placement of a power or the fraction bar from its isolated masks alone.

## Sources and reuse

- E. Alpaydin and F. Alimoglu (1996), [Pen-Based Recognition of Handwritten Digits](https://doi.org/10.24432/C5MG6K), UCI Machine Learning Repository. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Used the original UNIPEN traces. Reflected the vertical axis, kept pen lifts and rasterized to 16 × 16. Used 7,494 training examples from 30 writers. The official independent test set of 3,498 digits from 14 different writers was excluded from training.
- Google LLC, [MathWriting 2024](https://github.com/google-research/google-research/tree/master/mathwriting). Philippe Gervais, Anastasiia Fadeeva and Andrii Maksai, [MathWriting](https://arxiv.org/abs/2404.10690). [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). Used 632 human-written isolated symbols matching the 21 supported classes from the 6,423-entry symbols collection. Mapped the LaTeX integral label to ∫. Rasterized and augmented pen traces. Reserved a separate subset of full expressions for a small diagnostic.
- The previous Prototype 4.2 network and its synthetic templates supplied the initial parameters and synthetic examples. No user notebook or screen recording was used as training data. No raw dataset is included.

This build is for noncommercial use. Keep these credits and the MathWriting license with the model when sharing. Check the competition's rules before submission. Use independently licensed training data for a commercial release. No change of license is asserted for the pre-existing app source.

## Training

The base network has 102,144,252 parameters. The input is 12 × 256 binary pixels. The hidden layer has 30,720 ReLU units. The output has 12 × 21 logits for the alphabet 0123456789xy+-=∫df()/. We initialized with the 4.2 quantized checkpoint. The first stage averaged corresponding diagonal blocks, trained that shared classifier for nine epochs using Adam, and added its weight changes back to each slot. Each pass used 37,800 samples including all 8,126 human samples, oversampling rare classes and retaining synthetic examples. Augmentations included shear, width changes and pixel dropout.

The second stage updated all dense matrices and biases with 48 SGD steps on batches of 384 assembled rows. These 18,432 training rows combine real and synthetic glyphs in generated sequences. Their layouts were not written by a person. Empty slots contribute no loss. The final weights are signed 8-bit values with per-input, per-destination-slot Float32 scales and Float32 biases. The 103,859,188-byte file carries the MLR5 header to prevent accidental use of the old model. The smaller fallback classifier is unchanged.

## Measurements on the exported weights

| Task | Prototype 4.2 | Prototype 5 |
| --- | ---: | ---: |
| UCI isolated digits | 2,077 / 3,498 | 3,324 / 3,498 |
| UCI handwritten 5 | 237 / 335 | 309 / 335 |
| UCI handwritten 6 | 175 / 336 | 325 / 336 |
| Composed additions, all three symbols correct | 630 / 1,749 | 1,585 / 1,749 |
| Synthetic replay, individual symbols | 5,263 / 5,391 | 5,264 / 5,391 |
| Synthetic replay, exact rows | 901 / 1,024 | 903 / 1,024 |

The isolated test leaves all 21 outputs available and uses the first slot. The addition test reuses these same digits in disjoint pairs with a fixed synthetic plus sign. Both assume correct grouping. They omit Vision, PencilKit, spatial analysis, automatic approval, solving and rendering. The two tests are correlated. See handwriting.json for all digits and both model hashes.

## Full expression diagnostic

We used 97 real flat expressions from MathWriting as a separate diagnostic. We selected 2–12 characters in the supported alphabet, requiring a digit and excluding every source ID in symbols.jsonl. These examples come from the public train folder but were never included in fitting. They can share writers and repeated prompts. They were used to diagnose the preprocessing issue, so these results should not be treated as a blind benchmark. The application’s Swift PenLine.jointCandidate grouped raw strokes and produced one candidate per line. A skipped line counted as a miss. A complete row is supplied in advance. This diagnostic excludes Vision OCR, auto-approval, page grouping and the solver.

| Rows in archive order | 4.2 | Fine-tuned model only | v5 with curved parentheses |
| --- | ---: | ---: | ---: |
| First 25,000 entries, 37 eligible | 8 | 6 | 8 |
| Next 50,000 entries, 60 eligible | 6 | 14 | 15 |
| Exact transcriptions | 14 / 97 | 20 / 97 | 23 / 97 |

The main failure modes were merged or split symbols, variable substitutions and bracket confusion. Some prompts recur frequently. The results are specific to these samples. The v5 preprocessing preserves a narrow curve if it has a matching opposing arc. This reduces the chance of turning a parenthesis into a straight 1. The final candidate path skipped 18 of 97 lines.

## Reproduction

Use a working copy. The training command replaces the packaged weights and the numerical fixtures. The previous model must be the exact Prototype 4.2 checkpoint, SHA-256 a51684b8f9f47e7b4eb80442d8ac0d94bcd07600f8d5907073006362b46bacda. Keep input data outside the project. Training used Python 3.12, NumPy 2.3.5, SciPy 1.17.0, scikit-learn 1.8.0 and GNU gzip. Different BLAS implementations may change the learned bytes.

Before downloading, review the dataset terms above. The downloader reads UCI's 1.6 MB archive and the first 160 MiB of Google's published archive, which contains the entire symbols directory and the evaluation subset. It does not need the rest of the 3 GB archive. The reader verifies both digests and stops at a complete InkML record. An existing full archive can be placed at ../data/mw.gz. The script verifies the prefix. The optional --extra-rows flag also fetches a 352 MiB prefix to reproduce the second diagnostic. The iPad app needs neither Python nor the datasets.

Run from the project root, with a copy of the previous model at ../RowNet4.bin.

~~~bash
export OPENBLAS_NUM_THREADS=4 OMP_NUM_THREADS=4
python ML/download_ink.py ../data --extra-rows
python ML/finetune_ink.py ../data ../RowNet4.bin
python ML/validate_row.py
python ML/benchmark.py ../data ../RowNet4.bin
python ML/replay.py
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/InkBench.swift -o ../inkbench
../inkbench MathInk.swiftpm/Sources/Resources/RowNet.bin ../data/expressions.json
../inkbench MathInk.swiftpm/Sources/Resources/RowNet.bin ../data/independent.json
~~~

For the 4.2 expression baseline, compile InkBench.swift against the 4.2 Swift math sources and pass the original checkpoint to that binary. Legacy training helpers are included as source references. Do not use them to overwrite the shipped model.
