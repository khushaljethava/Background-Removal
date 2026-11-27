# Magic Eraser Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An "Erase objects" tool opened from Home: brush over anything in a photo, erase it on-device with MI-GAN, then save, share or remove the background next.

**Architecture:** `InpaintService` wraps a second ONNX session for the bundled `migan_pipeline_v2.onnx`; pure helpers in `eraser_mask.dart` build the hole mask and convert image layouts. `EraserScreen` takes an injectable inpaint function and the existing `EditorIo`, so it is widget-testable without ONNX.

**Tech Stack:** Flutter, flutter_onnxruntime (existing), image, go_router, gal/share_plus via `EditorIo`.

**Spec:** `docs/superpowers/specs/2026-11-27-magic-eraser-design.md`

## Global Constraints

- Model: `assets/models/migan_pipeline_v2.onnx` (28,079,181 bytes, MIT; licence text at `assets/models/MIGAN_LICENSE.txt`). Bundled, never downloaded.
- Model I/O: `image` uint8 `[1,3,H,W]` RGB, `mask` uint8 `[1,1,H,W]` with **0 = erase, 255 = keep**; output `result` uint8 `[1,3,H,W]`.
- Longest side capped at `AppConstants.maxOutputDimension` (4096); image decoded upright.
- Hole dilated by `max(2, round(0.01 * min(w, h)))` pixels before inpainting.
- Undo keeps at most 5 previous images.
- Saves: JPEG at `AppStateService().jpegQuality`, via `EditorIo.saveToGallery`; success → `AdMobService().afterSuccessfulSave()`; failure → snackbar `saveFailed`, no ad count.
- All strings in `lib/l10n/app_en.arb`; colours from `colorScheme`; no technical words in UI.

## Review Focus

1. **Erase pressed with nothing painted:** button disabled, nothing runs. Covered: Task 2 test.
2. **Leaving with unsaved erasures:** "Discard changes?" dialog; Cancel stays. Covered: Task 2 test.
3. **Inpaint throws (out of memory):** friendly snackbar, image and painted area kept. Covered: Task 2 test.
4. **Huge or rotated photo:** capped at 4096, upright (reuses `ImageProcessingService.loadImage`). Covered: Task 2 test (6000×1000 → 4096×683 passed to inpaint).
5. **Strokes at the image edge / beyond it:** clamped, no RangeError. Covered: Task 1 test.

---

### Task 1: Mask helpers and InpaintService

**Files:**
- Create: `lib/services/eraser_mask.dart`, `lib/services/inpaint_service.dart`, `assets/models/migan_pipeline_v2.onnx`, `assets/models/MIGAN_LICENSE.txt`
- Test: `test/eraser_mask_test.dart`

**Interfaces:**
- Produces:
```dart
class EraserMask {
  EraserMask(this.width, this.height);           // all 255 (keep)
  final int width, height;
  Uint8List get bytes;                            // row-major, one byte per pixel
  bool get isEmpty;                               // no 0 pixels
  void addStroke(List<Offset> points, double radius); // image-space points; stamps discs of 0, interpolated; clamps to bounds
  Uint8List dilated(int px);                      // copy with every hole grown by px (square/box dilation is fine)
  void clear();
}
int holeDilation(int w, int h);                   // max(2, round(0.01 * min(w, h)))
Uint8List rgbToChw(img.Image im);                 // [3*H*W] planes R,G,B
img.Image chwToImage(Uint8List chw, int w, int h);
typedef Inpaint = Future<img.Image> Function(img.Image image, Uint8List mask);
class InpaintService {                            // singleton like OnnxInferenceService
  Future<img.Image> inpaint(img.Image image, Uint8List mask); // opens session lazily
  Future<void> close();
}
```

- [ ] **Step 1: Write failing tests** in `test/eraser_mask_test.dart`:
  - `new mask is empty and all 255`
  - `stroke clears a disc`: 100×100, `addStroke([Offset(50,50)], 5)` → byte at (50,50) is 0, (50,60) is 255, `isEmpty` false.
  - `stroke between two points is continuous`: stroke (10,50)→(90,50), radius 3 → every x in 10..90 at y=50 is 0.
  - `strokes off the edge are clamped`: `addStroke([Offset(-20,-20), Offset(120,120)], 10)` throws nothing; (0,0) and (99,99) are 0.
  - `dilated grows the hole by px`: single point radius 1 at (50,50); `dilated(3)` has (53,50) == 0 and (55,50) == 255; original bytes unchanged.
  - `holeDilation`: (4000,3000) → 30; (100,50) → 2.
  - `rgb layout round-trips`: 3×2 image with distinct pixels → `chwToImage(rgbToChw(im),3,2)` equals pixel-for-pixel; `rgbToChw` puts R plane first.
- [ ] **Step 2: Run** `flutter test test/eraser_mask_test.dart` → FAIL (file missing).
- [ ] **Step 3: Implement** `eraser_mask.dart`. Copy the model from the scratchpad into `assets/models/`, write the MIT licence text (from the Hugging Face repo `LICENSE`) to `MIGAN_LICENSE.txt`. Implement `InpaintService` following `OnnxInferenceService` (copy asset to app docs if size differs, XNNPACK → CPU fallback; inputs via `OrtValue.fromList(Uint8List, shape)`; output `asFlattenedList()` → `chwToImage`).
- [ ] **Step 4: Run** `flutter test test/eraser_mask_test.dart` → PASS. Run the host check `migan_probe.py` once more against the copied asset → same output shape.
- [ ] **Step 5: Commit** `feat: eraser mask helpers and on-device inpaint service`

---

### Task 2: Eraser screen

**Files:**
- Create: `lib/screens/eraser_screen.dart`
- Modify: `lib/l10n/app_en.arb`
- Test: `test/eraser_screen_test.dart`

**Interfaces:**
- Consumes: `EraserMask`, `holeDilation`, `Inpaint` (Task 1); `EditorIo` (editor_screen.dart); `ImageProcessingService.loadImage(file, maxDimension:)`; `AdMobService().afterSuccessfulSave()`.
- Produces: `EraserScreen({required File imageFile, Inpaint? inpaint, EditorIo io = const EditorIo()})`; default inpaint = `InpaintService().inpaint`. Pushes `RouteNames.processing` with a `File` for "Remove background next".
- Copy (arb): title "Erase objects", hint "Brush over anything you want to remove", "Brush size", "Erase", "Erasing…", "Happening on your phone" (existing), "Clear", "Save", "Share", "Remove background next", "Discard changes?", "Your erasures will be lost.", "Discard", "Cancel", "Couldn't erase that. Try a smaller area."
- Layout per spec sketch: close (✕) + undo in the app bar; photo with pinch-zoom and one-finger painting (port the pointer handling from `touch_up_screen.dart`, painted area drawn in `colorScheme.error` at 45% alpha); brush slider; Erase (FilledButton, disabled when mask empty or busy); row Clear / Save / Share / Remove background next. Erasing: overlay with progress, "Erasing…" and the lock line. After Erase: image replaced, mask cleared, previous image pushed to undo (max 5, kept as temp PNG files under `Directory.systemTemp` named `bg_removed_undo_*`).

- [ ] **Step 1: Write failing widget tests** (fake `Inpaint` records its inputs and returns a solid-green image of the same size; `FakeIo` as in `editor_screen_test.dart`; `settle()` helper with `runAsync`):
  - `Erase is disabled until something is painted`
  - `paint then Erase calls inpaint with a dilated mask and shows the result` (drag across the photo; assert recorded mask contains 0s and more 0s than the painted stroke alone, then the displayed image is the fake's result → undo enabled)
  - `undo restores the previous image`
  - `inpaint failure shows a friendly message and keeps the painted area` (fake throws; text "Couldn't erase that. Try a smaller area."; Erase still enabled)
  - `Save writes a JPEG to the gallery and counts one save`
  - `closing with erasures asks to discard; Cancel stays`
  - `Remove background next opens processing with the erased photo`
  - `large photo is capped at 4096 before inpainting` (6000×1000 PNG → fake receives 4096×683)
  - `no overflow at 1.3x text on a 360x640 screen`
- [ ] **Step 2: Run** `flutter test test/eraser_screen_test.dart` → FAIL.
- [ ] **Step 3: Implement** `eraser_screen.dart`.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: magic eraser screen`

---

### Task 3: Entry from Home and route

**Files:**
- Modify: `lib/core/routing/route_names.dart` (add `eraser = '/eraser'`), `lib/app/router.dart`, `lib/screens/home_screen.dart`, `lib/l10n/app_en.arb`, `pubspec.yaml` (assets already include `assets/models/`; confirm)
- Test: `test/home_screen_test.dart` (extend), `test/navigation_test.dart` (extend)

**Interfaces:**
- Consumes: `EraserScreen` (Task 2), `PhotoPicker.pickPhoto(ImageSource.gallery)`.
- Home card under Camera / Several: icon `auto_fix_high`, title "Erase objects", subtitle "Remove people or things from any photo"; tap → picker → `context.push(RouteNames.eraser, extra: file)`.
- [ ] **Step 1: Write failing tests**: home `Erase objects opens the eraser with the picked photo` (route stub shows `eraser <path>`); navigation `eraser route is full-screen (no bottom bar)`.
- [ ] **Step 2: Run** `flutter test test/home_screen_test.dart test/navigation_test.dart` → FAIL.
- [ ] **Step 3: Implement** route (`GoRoute(path: RouteNames.eraser, builder: … EraserScreen(imageFile: s.extra as File))`, also in `testScreens`), Home card.
- [ ] **Step 4: Run** `flutter test` (whole suite) → PASS; `flutter analyze` → No issues found.
- [ ] **Step 5: Commit** `feat: Erase objects entry on Home`; update `docs/store-listing-v2.md` (feature bullet "Erase objects: remove people or things from any photo") in the same commit.
