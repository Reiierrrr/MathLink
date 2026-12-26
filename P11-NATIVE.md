# Prototype 11 — Native & Intelligent

Based on P10. Preserves PencilKit editor layout, existing model files and notebook schema.

- Library: neutral background, simpler recent row and covers, immediate pressed feedback, larger touch targets, shorter transitions. Native glass retained for navigation.
- Finger drawing defaults off using a new preference key; enable in Settings or editor menu. Existing P10 finger preference intentionally does not migrate.
- Recognition: Precise retains previous approval gates; Balanced and Fluid allow a narrowly scoped arithmetic gate only with separated layout, matching primary OCR and strong pen evidence, minimum 0.86 and margin 0.45, no explicit review reasons. This is a proposed heuristic, not measured calibration. Other blockers remain. Fluid uses shorter pause; neither mode accepts arbitrary drafts. Review receipt shows candidate rather than generic warning where possible. Cache keys include mode.
- Recognition pause 650/500/400 ms by mode; not learned from user behavior.
- Existing per-row cache, symbol correction, search, diagnostics and separate answer undo retained. Personal model adaptation, canvas inline uncertainty, expanded undo and automatic recovery UI are deferred.
- Storage: previous valid database snapshot saved once per session before first overwrite; no automatic restoration. Atomic saves retained.

Native iPad build, tap latency, Pencil behavior, and independent recognition accuracy remain unverified. Back up notebooks before testing. Test Precise versus Balanced on fresh handwritten arithmetic and record false automatic answers separately from review frequency.
