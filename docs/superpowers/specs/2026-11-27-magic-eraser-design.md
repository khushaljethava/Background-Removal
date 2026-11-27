# Magic eraser (v2.0 addition) — Design

Date: 2026-11-27 · Branch: `v2-redesign` · Builds on `2026-11-27-v2-redesign-design.md`

## Intent / why

Brush over an unwanted object or person in **any** photo and it disappears, filled with believable background, **on the phone**. It brings in users who want "remove object" (a common search) and fits the app's promise: photos never leave the phone. The owner chose to ship it in v2.0, as its own tool opened from Home (approach A).

## Goals

1. New "Erase objects" tool on Home → pick a photo → brush → Erase → repeat/undo → Save / Share / "Remove background next".
2. Works offline with a bundled model; full photo resolution outside the erased area.
3. Same friendly look, plain words, honest privacy line ("Happening on your phone").

## Non-goals

- Eraser inside the cut-out editor (approach B, later).
- Saving eraser results as projects (projects are cut-outs).
- Automatic object detection / one-tap "remove people".

## Anti-goals

- Uploading anything, or downloading the model at runtime.
- Silently lowering photo quality.
- An ad between the user and their result.

## Approaches considered

| | Approach | Trade-off | |
|---|---|---|---|
| **A** | **Own tool from Home** | Works on any photo; reuses the Touch-up brush and save/share code | **chosen** |
| B | Tool inside the editor only | Cleans a project's original; hidden from users who don't need cut-outs; must re-run removal | later |
| C | Both | Most complete; about twice the work | later (B on top of A) |

Model: **MI-GAN pipeline v2** (`migan_pipeline_v2.onnx`, MIT licence, 28 MB, Hugging Face `andraniksargsyan/migan`) over LaMa (~200 MB, slow on cheap phones).

## Verified model facts (run on host onnxruntime)

- Inputs: `image` uint8 `[1,3,H,W]` (RGB), `mask` uint8 `[1,1,H,W]`; output `result` uint8 `[1,3,H,W]`.
- Mask: **0 = erase (hole), 255 = keep**.
- Any H×W works (the pipeline crops around the hole, runs at 512, pastes back); pixels outside the hole stay identical. 2000×1500 took 0.8 s on desktop CPU.
- License: MIT — include the licence text in the app's assets next to the model.

## Design

### Model service
`InpaintService` (mirrors `OnnxInferenceService`): copies the bundled asset `assets/models/migan_pipeline_v2.onnx` to app documents, opens a session lazily (XNNPACK → CPU fallback), `Future<Uint8List> inpaint(Uint8List rgb, Uint8List mask, int w, int h)` returning RGB bytes. Opened when the eraser screen opens; closed when it closes (keeps memory low alongside the background model).

### Image handling
- Decode upright (EXIF baked), cap the longest side at 4096 (same as cut-outs).
- Brush strokes are painted into a mask at image resolution; the hole is dilated by ~1% of the image's short side before running, so edges of the object don't leave a halo.
- Each Erase produces a new working image; undo keeps up to 5 previous images (files in the temp dir, not memory).

### Screen (`EraserScreen`)
```
┌──────────────────────────────┐
│ ✕ Erase objects        ↶     │
│                              │
│    [ photo, pinch to zoom ]  │
│     painted area in red      │
│                              │
│ Brush size ●───────○         │
│ ┌────────────────────────┐   │
│ │        Erase           │   │   ← enabled once something is painted
│ └────────────────────────┘   │
│  Save   Share   Remove background next
└──────────────────────────────┘
```
- One finger paints, two fingers zoom/move (same as Touch up). "Clear" removes the painted area.
- While erasing: overlay "Erasing…" + lock line "Happening on your phone".
- Save → gallery (JPEG at the Settings JPG quality; album = app name) → `AdMobService.afterSuccessfulSave()`. Share → share sheet (counts the same). Failures → friendly snackbar, no ad count.
- "Remove background next" → `/process` with the current image (normal flow from there).
- Leaving with unsaved erasures asks "Discard changes?".

### Entry
Home: a card under Camera / Several — "Erase objects · Remove people or things from any photo" → gallery picker → `/eraser` (extra: File). No Home tab changes.

## Calls I made (owner may override)
- Model bundled in the app (+28 MB) instead of downloaded on first use — keeps "works offline" true from the first launch.
- Results saved as JPEG (photos have no transparency); quality from Settings.
- Eraser results are not projects in v2.0.
- Up to 5 undo steps.

## Left to the builder
Dilation amount tuning, red overlay opacity, exact file/widget split, test strategy (expected: unit tests for mask building/dilation and the RGB↔tensor layout with a fake session; widget tests for paint → Erase → Save, undo, discard prompt, "Remove background next" navigation).
