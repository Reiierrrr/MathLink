# Reproducing the P18 reader

Use a fresh copy and the same data locations and CPU dependencies listed below. Generate the original train, validation and test partitions with prepare17.py. Then run

~~~bash
python3 ML/more18.py ../data
python3 ML/train18.py ../data
python3 ML/extend18.py ../data
python3 ML/select18.py ../data
bash Tests/run.sh
python3 package.py
python3 Tests/check_release.py
~~~

Training replaces the bundled model and fixture. Use the other P17 preparation commands below for the optional legacy data tests. To replay just the new Swift reader, supply ../data/test17.json to the compiled SequenceTests18 executable from the project root. ML/records17.json and ML/more18.json identify the human samples. P18 logs are in ML/Verification/P18.

# Reproducing P17

Run training only in a separate copy. It replaces model binaries and fixtures. Use Python with CPU PyTorch 2.6.0, NumPy, SciPy and scikit-learn. Save [MathWriting](https://storage.googleapis.com/mathwriting_data/mathwriting-2024.tgz) as ../data/mw17.gz (SHA256 f1977f120b0efa8abf715ac544b0596b213b099133da99b5e64f946730929269) and [PenDigits](https://archive.ics.uci.edu/static/public/81/pen+based+recognition+of+handwritten+digits.zip) as ../data/pen.zip. From the extracted root run

~~~bash
python3 ML/prepare17.py ../data
python3 ML/train17.py ../data
python3 ML/verify17.py ../data
python3 ML/replay_p6.py ../data
python3 ML/replay7.py ../data
python3 ML/extra14.py ../data
python3 ML/personal15.py ../data
cp ../data/mw17.gz ../data/full.gz
python3 ML/unseen15.py ../data
bash Tests/run.sh ../data
~~~

See ML/Verification/P17 for recorded results. The graph test and following tests were rerun after fixing a missing module import in the test harness. Earlier version notes below are historical.

# Validation guide

From the extracted project root on Linux with Swift 6.0.3 and Python 3.12, run the following. The first run compiles the shared math sources. The second run adds public data replays if the data has been prepared as described in ML/Layout.md.

~~~bash
bash Tests/run.sh
bash Tests/run.sh ../data
python3 package.py
python3 Tests/check_release.py
~~~

The Xcode project and the existing macOS CI workflow provide a separate Apple build path. Neither was run here. In Xcode choose the MathInk scheme and an iPad simulator. For hardware select a signing team. Do not assume the Xcode and Playgrounds apps share a container.

## On-device acceptance checklist · pending

- Build and launch offline, verify both resources, run the model check, confirm first-tap behavior at default and largest text sizes, with VoiceOver, Reduce Motion and dark mode.
- Create, rename, duplicate, delete and reopen a disposable notebook. Keep a backup before opening old work. Check Pencil-only input, finger pan/zoom, recognition cancellation and the distinction between blue results and ink. Compare Balanced and Auto on the same expressions.
- Record 20 short and 20 complex requests after the pause, plus first-run latency, memory and energy. Time the whole operation with Instruments. Test page edits during recognition.
- Save and delete a calibration example, relaunch and check Reset. Test circles versus zeros, an underline versus an unfinished fraction and a scratch versus normal writing. Check Undo and Redo after confirmation. Test double-tap and squeeze on supported hardware.
- Import portrait, landscape and rotated PDFs, annotate, reopen and compare previews with exported originals. Test sharing, single-page and notebook export. Measure peak memory for a 100-page document and dense ink beyond 20,000 points.
- Verify numeric examples in README, saving results and LaTeX copying. In P16 additionally test three curves, zoom, poles, parameter playback, single-tap tracing, editing a linked transcript, PDF graph previews, statistics and 3D touch control.

## Historical notes from earlier prototypes

# Testing Prototype 12

Run from the extracted project root with Swift 6 or a compatible Apple toolchain. Keep the original archive and a backup of the notebooks. The app itself does not require Python or an internet connection.

## Portable Swift checks

Run the commands in a fresh terminal session. The symlink lets standalone binaries find the real model in the project.

~~~bash
set -eu
tmpdir="$(mktemp -d)"
ln -s "$PWD/MathInk.swiftpm/Sources/Resources/RowNet.bin" "$tmpdir/RowNet.bin"
for test in main RecognitionTests HandwritingTests ModelTests Glyph7Tests Equation8Tests Equation12Tests DraftTests CompactBench
do
  swiftc -O MathInk.swiftpm/Sources/Math/*.swift "Tests/$test.swift" -o "$tmpdir/$test"
  "$tmpdir/$test"
done
swiftc MathInk.swiftpm/Sources/Models/Notebook.swift MathInk.swiftpm/Sources/Services/NotebookStore.swift Tests/StorageTests.swift -o "$tmpdir/StorageTests"
"$tmpdir/StorageTests"
swiftc -frontend -parse MathInk.swiftpm/Sources/*/*.swift
python3 package.py
python3 Tests/check_release.py
~~~

The existing tests include historical OCR placeholders. HandwritingTests adds aligned paths, page coordinates, physical equals strokes, a slanted pair of lines, multi-stroke exponents, disjoint fractions, late cancellation and same-answer disagreements. Its coordinates and OCR inputs are synthetic. The in-app model check is a shorter subset. Run Glyph7Tests, Equation8Tests and Equation12Tests on macOS to test the Accelerate path too. The P8 parity test compares an artificial 2 + 7 to the output of the quantized Python network. Tests/Alignment8.py separately checks the training loss and gradients against enumeration of small alignments.

## Public-data comparisons

The following commands use the source root and the same temporary folder as above. Download the verified public archives as described in [ML/README.md](ML/README.md) with the extra rows option. The downloader calls math_ink twice to build expressions.json and independent.json. These evaluation commands keep the shipped weights.

~~~bash
python3 ML/download_ink.py ../data --extra-rows
python3 ML/prepare8.py ../data
python3 ML/features8.py ../data
python3 ML/replay_p6.py ../data
python3 ML/replay7.py ../data
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/ExactReplay.swift -o "$tmpdir/ExactReplay"
"$tmpdir/ExactReplay" ../data/p6_replay.json ../data/stress7.json
"$tmpdir/CompactBench" ../data/expressions.json ../data/independent.json
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/ExpressionReplay.swift -o "$tmpdir/ExpressionReplay"
"$tmpdir/ExpressionReplay" ../data/expressions.json ../data/independent.json
"$tmpdir/ExpressionReplay" ../data/holdout8.json
~~~

ExpressionReplay first uses the same candidate and grammar rules as CompactBench. It also runs InkRecognition.read with an empty OCR provider, preserving contextually recognized drafts in the first suggestion. It does not test page detection, OCR, the solver or automatic answer insertion. Set DETAILS=1 to inspect errors locally. The equal-prompt mean gives each normalized formula the same weight.

To compare with P7, compile the same ExpressionReplay.swift and ExactReplay.swift against an untouched P7 Math folder with its own RowNet link. Use the same input JSON files and default model settings. A correct automatic answer requires both the exact expected primary transcript and a matching result. The reference value in ExactReplay comes from the same deterministic calculator applied to the known label. Check solver correctness separately with the math suite. The historic ReplayBench scores only the value.

## Apple acceptance still needed

1. Build the Xcode scheme on macOS or import the playground on iPad. Check for startup errors, model availability, controls, the overlay, older notebooks and switching between light and dark appearance. The included GitHub workflow can build the simulator target on a Mac runner.
2. Use fresh pages and write the examples in the README at different sizes. Record the intended expression and first reading before correction. Track false automatic answers, correct answers and review prompts separately. Test new sessions that were never used to tune the model.
3. Change 5y+5=0 to 5y+10=0 with a y= request underneath. The old answer should disappear. Test moving or erasing a source row, two neighboring columns, undo, highlighters, changing pages while recognition is running, backgrounding and reopening. Confirm that editing while auto-solve is disabled also invalidates old automatic answers and leaves manual notes intact.
4. Check how quickly the Pencil responds on a large notebook. Time page grouping, the 500 ms Balanced pause, OCR, layout and decision separately. Check native memory with and without RowNet. Storage still saves the whole notebook file.
5. Toggle Full equations off and on and verify that stale results disappear. Export a single confirmed example and inspect the label and strokes locally. Do not use private work for training without permission.

## Prototype 12 checks

Run the equation parity tests from the project root. Equation12Tests checks the quantized model, residual layer, combined scores, matching stroke assignments, stroke order, cancellation and invalid inputs. In the notebook menu, switch to the previous equation model and repeat the recognition check. It should identify P8. Toggle back and confirm that a new scan uses P12.

For the new human-ink comparison, use the data procedure in ML/README.md and run ExpressionReplay separately with ../data/fresh12.json and ../data/novel12.json. The latter is a subset. Do not add the two counts. Use the same data in an unmodified Prototype 11 build for comparison. Run ExactReplay on p6_replay.json and stress7.json to test automated answers separately. Verify that deliberately conflicting votes require review.

## Draft workflow

Run DraftTests to verify the arithmetic-only filter, invalid expressions, competing results, Precise mode, editing and explicit confirmation boundary. Compile Tests/DraftReplay.swift in the same way as ExactReplay.swift. Pass p6_replay.json and stress7.json as arguments. The score counts automatic answers separately from available choices and from simulated digit corrections. The simulator uses the known reference only after inference to evaluate the possible actions. This cannot measure how often a human will choose the right answer.

On iPad, trigger an uncertain reading. Confirm that swiping alternatives does not save anything. Change one digit with the pencil and check that the result updates before tapping the selected draft. Undo the inserted answer. Edit the original pen strokes and check that the prior result disappears. Switch pages, draw another stroke and return from the background with a draft open. Verify that a stale draft cannot insert an answer. Precise should keep the full review workflow.

## P13 gate checks
Compile Tests/Consensus13Tests.swift with the Math sources. Twelve isolated checks cover agreement, conflicting OCR, missing evidence, layout, coverage and Precise mode. These are not end-to-end recognition accuracy tests. Repeat ExactReplay on both controlled sets before claiming any improvement.
