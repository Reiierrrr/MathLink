# Prototype 6 verification

Historical P5 tests and results are preserved in ML/History/TESTS-P5.md. Existing recognition and math fixtures remain intact; additional P6 checks cover grammar, late equality placement, subscript detection and learned weights.

## Local commands (Swift 6.0.3 Linux or Swift on macOS)
Run from the project root. The RowNet loader may need a symlink/copy of the packaged RowNet.bin beside the standalone binary. Do not copy the binary into source folders twice.

~~~bash
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/main.swift -o /tmp/math-tests && /tmp/math-tests
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/RecognitionTests.swift -o /tmp/recognition && /tmp/recognition
swiftc MathInk.swiftpm/Sources/Models/Notebook.swift MathInk.swiftpm/Sources/Services/NotebookStore.swift Tests/StorageTests.swift -o /tmp/storage && /tmp/storage
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/ModelTests.swift -o /tmp/model && /tmp/model
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/CompactBench.swift -o /tmp/compact && /tmp/compact
python3 package.py
python3 Tests/check_release.py
~~~

The compact bench also accepts JSON full-expression fixtures from ML/train_merge.py and the P5 preparation procedure. Tests/ReplayBench.swift accepts ML/replay_p6.py's output; these are real held-out UCI digit shapes in synthetic arrangements and simulated OCR responses, not real complete handwriting. Use the same fixture files and same RowNet weights for comparison. Do not train or calibrate on test examples.

## Device acceptance (not completed in this environment)
1. Duplicate notebooks/backup before running this version. Run recognition check and confirm model resource loads or use fallback.
2. Test the README examples, multiple expressions on one page, and separate columns; record intended expression, transcript, displayed answer, correction and elapsed time. Count wrong automatic answers and abstentions separately.
3. Compare P6 on/off on fresh lines and repeat with different writing sizes and spacing. Test 5/6, 3/8, handwritten plus and x versus multiplication, small/multidigit exponent, fractions, dy/dx with a function above, and integrals.
4. Draw quickly after equals and verify no stale answer. Erase/edit a digit after equals (e.g. 5y+5=0 to 5y+10=0) and check invalidation. Undo, change page and reopen the notebook. Verify older manual notes remain.
5. Test Pencil responsiveness and memory with a 20-page notebook, both modes, both paper styles, and two-column layouts. On Mac/iPad use Instruments Allocations, Time Profiler and signposts/frame metrics. Record peak memory and p50/p95 recognition elapsed time separately from pause/debounce.
6. Export labeled samples, confirm JSON contains only label/strokes, and check that selecting an unconfirmed alternative does not silently export it. Test file exporter and permissions in Playgrounds.

Linux parses the SwiftUI/PencilKit files but cannot typecheck/link or exercise Apple-only code. A device build remains a release gate; simulated OCR is not Vision and device latency/memory are unknown.
