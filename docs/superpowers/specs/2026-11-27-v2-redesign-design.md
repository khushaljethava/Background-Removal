# v2.0 Redesign — Design

Date: 2026-11-27 · App: `com.app.bg_remover` (same Play listing, same signing key, same `remove_ads` product)

## Intent / why

Today the app looks and reads like a developer tool: dark "neon lab" theme, ONNX / latency / FP16 jargon, ALL-CAPS labels, crowded screens. Users find it ugly and robotic, so it doesn't win new users.

v2.0 makes it **friendly, good-looking and effortless**, and leads with the one thing competitors (web/cloud removers) can't claim: **your photos never leave your phone**.

**Target user:** a newcomer who searches for a background remover *because* they don't want to upload photos. Low tolerance for friction; must believe the privacy claim within seconds.

**Success:** a first-time user goes from opening the app to a saved cut-out in under ~20 seconds without reading anything, and the privacy promise is visible on the first screen and the store listing.

## Goals

1. Rebuild every screen with a new light, friendly visual system (dark mode kept as an option).
2. Privacy as a visible, honest promise: home screen, onboarding, processing screen, store listing.
3. Plain language everywhere; no technical terms, no ALL-CAPS.
4. Fix all audit bugs (below).
5. Editor built on a **layer model** so v2.1–v2.3 features plug in without another rewrite.
6. One app name everywhere.

## Non-goals (v2.0)

- ID photo maker (v2.1), Template studio / text layers (v2.2), Magic eraser (v2.3). v2.0 must only *not block* them.
- Changing the business model (stays: ads + one-time $2.99 `remove_ads`).
- Accounts, cloud sync, analytics SDKs.
- A new on-device model (ormbg stays).

## Anti-goals (failure even if it "works")

- Cute but unclear. Clarity beats decoration.
- Privacy claim buried in Settings, or claims that aren't true (e.g. "no network" while AdMob is running).
- Any ad between the user and their result.
- Output silently lower quality than the input.

## Constraints

- Flutter; existing stack stays: `flutter_onnxruntime`, `image`, `image_picker`, `go_router`, `google_mobile_ads`, `in_app_purchase`, `gal`, `share_plus`, `super_clipboard`, `receive_sharing_intent`.
- Same package id and upload key; versionCode continues after the v11 hotfix (v2.0.0+12 or later).
- Existing users' history (`<docs>/bg_history/index.json`) and Pro flag (`is_pro` in SharedPreferences) must survive the update.
- **Fonts must be bundled.** `google_fonts` fetches fonts from the network at runtime, which contradicts "works offline". Bundle font files as assets (or disable runtime fetching).
- Honest wording: processing is offline; ads and purchases use the network. Say "Photos are never uploaded", not "the app never goes online".

## Approaches considered

| | Approach | Trade-off | |
|---|---|---|---|
| A | Restyle the current app in place | Fastest, but structural problems (934-line result screen, nav, hard-coded dark colours) survive under new paint | rejected |
| **B** | **New UI layer, keep the engine** | ~60% rewrite; editor built as layers from day one so later features plug in | **chosen** |
| C | Brand-new project | Re-wires listing, signing, purchases and a working engine for nothing | rejected |

**Release order (agreed):** v2.0 redesign + fixes → v2.1 ID photo maker → v2.2 Template studio → v2.3 Magic eraser.

## Decided with the owner

- Approach B; release order above.
- Name: **keep "Photo Background Cleaner AI"**, add a privacy tagline to the store title, e.g. "Background Cleaner AI: Offline & Private". Use one name in launcher label, `MaterialApp.title`, gallery album, share text and About.
- Ads + one-time Pro stays. **Free users get every feature (with ads); Pro ($2.99 `remove_ads`) removes all ads.** Nothing is locked behind Pro or behind watching an ad.
- Visual direction: friendly, light by default, plain language, privacy-first home (sketch below).

## Design

### Engine (kept, with fixes)

Keep `OnnxInferenceService`, `ImageProcessingService`, `HistoryService`, `AppStateService`, `ProService`, `AdMobService` (as patched in v11). Fixes:

1. **Full-resolution output.** Remove the 512/1024/2048 resolution presets. The model always runs at 1024; the mask is upsampled to the photo's own size. Safety cap on the longest side (default 4096) to avoid running out of memory. Same output for free and Pro users.
2. **No re-encode on import.** Call `image_picker` without `imageQuality` / `maxWidth` / `maxHeight`; downscale (if needed) in our own decode, which also bakes EXIF orientation.
3. **No silent quality drop.** Remove the automatic 512 px retry. On failure, show a friendly error with an explicit "Try a smaller version" button.
4. **No-subject photos.** Stop min-max stretching the mask. Clamp model output to [0,1]; if almost nothing is foreground (builder picks the threshold), show "We couldn't find a clear subject" instead of a blotchy result.
5. **History keeps its originals.** Copy the original photo into app storage alongside the cut-out, so reopening keeps Compare, Blur background and re-processing. Migrate old entries (a missing original just disables those features for that entry).
6. **Favourites are never auto-deleted.** The cap (50) applies to non-favourites only. Clearing history also clears favourite ids.
7. **Clean up temp files** written for save/share/batch (delete after use or on app start).
8. About reads the version from package info. Remove the fake "ONNX Runtime 1.16.0", model and input-shape rows.

### Navigation

Bottom bar visible on all top-level screens: **Home · Projects · Settings**. "Tips" is no longer a tab; it becomes a small "Get better results" link on Home. Processing, editor and batch are full-screen flows pushed on top.

### Onboarding

One skippable screen: the privacy promise ("Your photos never leave your phone. Try it in airplane mode.") and a single "Choose a photo" button that opens the picker. Images shared into the app are queued and opened after onboarding (fixes the lost share on first launch).

### Home

```
┌──────────────────────────────┐
│  [logo]  Background Cleaner ⚙│
│   Remove backgrounds.        │
│   Privately.                 │
│   🔒 Photos never leave your  │
│      phone · works offline   │
│  ┌────────────────────────┐  │
│  │   ＋  Choose a photo    │  │
│  └────────────────────────┘  │
│   📷 Camera    🗂 Several    │
│  Recent  ▢ ▢ ▢ ▢   See all → │
├──────────────────────────────┤
│  Home     Projects   Settings│
└──────────────────────────────┘
```

Recent = latest Projects (persisted), not an in-memory list. Banner ad (free users) at the bottom of Home only.

### Processing

Original photo with a soft animated scan, "Removing background…", and the line "🔒 Happening on your phone". No step pipeline, no timer, no model/precision panel, **no ad**. Cancel button.

### Result → Editor

Result opens with the cut-out on a checkerboard and **one primary action**:

```
┌──────────────────────────────┐
│ ←                     ↶  ⋯   │
│      [ cut-out preview ]     │
│      hold to see original    │
│  [Background][Shadow][Outline]
│  [Touch up][Crop][Sizes]     │   ← scrollable tool row, icon + word
│  ┌────────────────────────┐  │
│  │        Save            │  │
│  └────────────────────────┘  │
│   Share      Copy    PNG/JPG │
└──────────────────────────────┘
```

- **Compare** becomes press-and-hold on the preview (no toggle tabs).
- **Layer model:** the composition is an ordered list of layers: `background` (none / colour / gradient / blur of original / photo), `subject` (cut-out + move/scale + shadow + outline), with room for `text` / `sticker` layers in v2.2. The edit state is a plain serialisable object; undo = snapshots of it; Projects store it as JSON so a project reopens with its edits.
- **Undo** records only real changes (fixes tap-adds-undo) and avoids duplicating full PNG bytes per step where possible.
- **Colour picker:** swatches plus a custom colour. **Outline** gets a colour choice (default white, switching to dark on light backgrounds).
- **Sizes** (Passport / Marketplace / Instagram / Sticker) **render the full composition** including background, shadow and outline (fixes presets ignoring edits).
- **Touch up** = the existing refine brush (erase / restore / soften), restyled.
- Save uses the default format from Settings; the secondary button saves the other format.
- **Ads:** interstitial only *after* a save/share completes, at most every 3rd save, never in the first session. The rewarded ad ("Ad → HD") and its "Redo in HD" button are **removed**, along with the rewarded ad unit code.

### Batch ("Several")

Pick many → progress grid of thumbnails → review grid (tap one to open it in the editor) → "Save all" / "Share all". Respects the auto-save setting, keeps the screen awake while running, and cancel stops after the current image.

### Projects (history)

Grid of saved projects, newest first, filter All / Favourites, multi-select delete. Tapping reopens the editor with its edits.

### Settings

Plain sections: **Appearance** (Light / Dark / System) · **Saving** (default format, JPG quality, auto-save to Photos) · **Remove ads** (buy / restore; if the store is unavailable, say so instead of a dead button) · **Privacy** (honest list: photos never uploaded; ads by Google AdMob in the free version; purchases via Google Play) · **About** (version, Rate us, privacy policy link). No ad in Settings.

### Visual system

Replace the "Neon Laboratory" `AppColors` with a theme-driven system: every widget reads colours from `Theme.of(context).colorScheme` (fixes light-mode colour bugs). Light default, warm neutral surfaces, one friendly accent colour, rounded 16–24 px corners, generous spacing, sentence-case labels, a bundled rounded sans-serif font. Accessibility basics: 48 dp tap targets, AA contrast in both themes, labels on icon buttons, layouts that survive 1.3× text scale and small phones (no fixed-height columns that overflow).

### Store listing (part of the release)

Title with privacy tagline; first screenshot leads with "Photos never leave your phone"; short description mentions offline / no upload; data-safety form matches the in-app privacy text (AdMob declared).

## Calls I made (owner may override)

- Projects reopen **with their edits** (edit state saved as JSON); the v2.2 template studio needs this anyway.
- Hold-to-compare instead of a Compare tab.
- Interstitial after save, at most every 3rd, none in the first session; banner on Home only; no native ads on processing or Settings.
- Android is the release target; code stays cross-platform (no iOS release in v2.0).
- Keep the screen awake during batch (small dependency such as `wakelock_plus`).
- **English only in v2.0**; all strings go through Flutter localisation files so translations are cheap later (owner didn't pick a language set).

## Left to the builder

Exact palette, font and icon refresh; animations; the no-subject threshold; file layout and widget breakdown; test strategy (expected: unit tests for mask/upsample/canvas math and history migration, widget tests for home → result → save).

## Open questions (owner)

None. Resolved: free = all features with ads, Pro = no ads.
