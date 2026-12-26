# Prototype 5 verification

## Recording regression targets

| Time | Observed | Target |
| --- | --- | --- |
| 00:29 | 5 + 5 gave 10 | Keep |
| 00:37 and 00:42 | Two raised 3s needed review | 5³ = 125 |
| 00:48 | Raised 4 needed review | 5⁴ = 625 |
| 00:59 | 2 × 5 gave 10 | Keep |
| 01:10 | dy/dx prompted for numerator and denominator | 9x² + 5 with the cubic above |
| 01:19 | Status showed 6+6 = 12 on apparent 5+5 | 10 or review on conflict |
| 01:24 | Stacked digits needed review | 1 for 5 over 5 |

These targets come from visual inspection. The video provides no raw stroke order or per-engine logs. Recheck on a new page. Run **… → Run recognition check** for the synthetic cases. The last stroke case tests that contradictory digits trigger review.

## Completed in the development workspace

- Trained and exported the v5 model. Verified the actual 102,144,252 parameters, hash, dimensions, six-mask output and replay metrics. See [ML/README.md](ML/README.md) for the held-out handwriting comparison.
- Ran the Swift mathematics, recognition and layout, storage and model parity suites on Linux with Swift 6.0.3. The recognition tests ran with the model beside the executable and with no bundled model. Parsed Swift sources including the UI.
- The native iPad build, Apple OCR, Apple Pencil feel and the Accelerate fast path need testing on an Apple device. The included workflow covers Xcode and simulator compilation and was not run here.

## Run locally

```bash
swiftc MathInk.swiftpm/Sources/Math/*.swift Tests/main.swift -o /tmp/math-tests && /tmp/math-tests
swiftc MathInk.swiftpm/Sources/Math/*.swift Tests/RecognitionTests.swift -o /tmp/recognition && /tmp/recognition
swiftc MathInk.swiftpm/Sources/Models/Notebook.swift MathInk.swiftpm/Sources/Services/NotebookStore.swift Tests/StorageTests.swift -o /tmp/storage && /tmp/storage
swiftc -O MathInk.swiftpm/Sources/Math/*.swift Tests/ModelTests.swift -o /tmp/model && /tmp/model
python3 package.py
python3 Tests/check_release.py
```

On iPad, first run the built-in recognition check. Then use the README examples with RowNet on and off. Record the transcript separately from the calculated value. Edit 5y + 5 = 0 to 5y + 10 = 0 and confirm the answer under it updates to −2. Erase the source and confirm the old automatic answer disappears. Check the same workflow with two columns, an undone result and rapidly written equations. Reopen a notebook and check saved manual notes. On a crowded page, watch for a result going to the notes strip when no inline location is available.

Live iPad handwriting accuracy, device latency, memory use and Swift Playgrounds resource loading remain unverified. The six synthetic checks exercise the Swift stroke classification and decision logic when run. Passing them cannot establish accuracy on real handwriting.
