# Testing Prototype 7

Run from the extracted project root with Swift 6 or a compatible Apple toolchain. Keep the original archive and a backup of the notebooks. The app itself does not require Python or an internet connection.

## Portable Swift checks

Run the commands in a fresh terminal session. The symlink lets standalone binaries find the real model in the project.

~~~bash
set -eu
tmpdir="$(mktemp -d)"
ln -s "$PWD/MathInk.swiftpm/Sources/Resources/RowNet.bin" "$tmpdir/RowNet.bin"
for test in main RecognitionTests HandwritingTests ModelTests Glyph7Tests CompactBench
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

The existing tests include historical OCR placeholders. HandwritingTests adds aligned paths, page coordinates, physical equals strokes, a slanted pair of lines, multi-stroke exponents, disjoint fractions, late cancellation and same-answer disagreements. Its coordinates and OCR inputs are synthetic. The in-app model check is a shorter subset. Run Glyph7Tests on macOS to test the Accelerate path too.

## Public-data comparisons

Prepare the verified archives and expression JSON using [ML/README.md](ML/README.md). For the full diagnostic use the optional extra rows. The following commands use the source root and the same temporary folder as above.

~~~bash
python3 ML/replay_p6.py ../data
python3 ML/replay7.py ../data
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/ExactReplay.swift -o "$tmpdir/ExactReplay"
"$tmpdir/ExactReplay" ../data/p6_replay.json ../data/stress7.json
"$tmpdir/CompactBench" ../data/expressions.json ../data/independent.json
~~~

To compare with P6, compile the same ExactReplay.swift against an untouched P6 Math folder with its own RowNet link. Use the same input JSON files and default model settings. A correct automatic answer requires both the exact expected primary transcript and a matching result. The reference value in ExactReplay comes from the same deterministic calculator applied to the known label. Check solver correctness separately with the math suite. The historic ReplayBench scores only the value.

## Apple acceptance still needed

1. Build the Xcode scheme on macOS or import the playground on iPad. Check for startup errors, model availability, controls, the overlay, older notebooks and switching between light and dark appearance. The included GitHub workflow can build the simulator target on a Mac runner.
2. Use fresh pages and write the examples in the README at different sizes. Record the intended expression and first reading before correction. Track false automatic answers, correct answers and review prompts separately. Test new sessions that were never used to tune the model.
3. Change 5y+5=0 to 5y+10=0 with a y= request underneath. The old answer should disappear. Test moving or erasing a source row, two neighboring columns, undo, highlighters, changing pages while recognition is running, backgrounding and reopening. Confirm that editing while auto-solve is disabled also invalidates old automatic answers and leaves manual notes intact.
4. Check how quickly the Pencil responds on a large notebook. Time page grouping, the 320 ms pause, OCR, layout and decision separately. Check native memory with and without RowNet. Storage still saves the whole notebook file.
5. Export a single confirmed example and inspect the label and strokes locally. Do not use private work for training without permission.
