# Jot · feature-by-feature screen gallery

25 November 2026 · [Open the local HTML gallery](index.html).

72 real screenshots in 14 feature groups, plus 10 explicitly planned states without working screens. Includes Home, note capture/editing, Areas, pins, search/filter/sort, voice, transcription, photos/limits, Share Sheet, backup/recovery, shortcuts/Control Centre, CarPlay/widget and Insights.

## Use it

Open `index.html` in a browser. Choose a feature in the sidebar, filter by capture type or search titles/captions. Click a screenshot to enlarge; use Left/Right arrows and Escape. The enlarged image scrolls vertically. The `assets` folder must stay beside the HTML file; the whole folder can be copied for offline image review. Source-review links refer to this Mac's original project/worktrees.

- **Main app UI:** integrated core views. Fifteen new captures use current core sources in the existing isolated app copy, with disposable notes and generated audio/transcripts.
- **Separate preview:** phone controls, photo flow, system controls and car fixture. These branches have not been merged into the main app.
- **Earlier UI:** prior pin placement, search/error/accessibility and Share Sheet captures. The older Share Sheet still says MyBrain. These are labelled rather than presented as the latest appearance.
- **Placeholder:** the current Insights tab; it does not establish AI reflection functionality.
- **Plan / no screen:** video import/player, multiple audio, automatic jobs, live Obsidian, CloudKit, Mac, Watch, Android Auto and direct-start system recording. No working screen is invented for these.

This is an inventory of available captured states, not every OS prompt, appearance, locale or accessibility combination. Native microphone quality/paused playback and real CarPlay/hardware acceptance remain separate. See [the complete source index](SCREEN_INDEX.md).

## Evidence

Three focused capture journeys passed, creating 15 new full-display Simulator captures: core browse/compose/detail/search/filter; Areas/Insights; audio detail/transcript. Evidence: `/private/tmp/JotGalleryCapture.xcresult`, `/private/tmp/JotGalleryCapture.log`; test-only capture script: `/private/tmp/JotGalleryCapture.swift`. Original app/test/project hashes were unchanged. No app feature, migration, permission, account, commit or push was added.

JavaScript syntax and a temporary DOM harness pass for all 14 feature selections, six capture-type filters, search/no-match, enlarged viewer, arrow wrap and Escape. All 72 local PNG copies match original hashes; review paths exist. Browser rendering was not visually verified because the review browser blocks local-file URLs. Several newly captured app screens and existing source captures were visually inspected.

## Update

Update the source mappings/statuses in `build_gallery.py` after a verified capture checkpoint, then run:

```sh
python3 Documentation/screen-gallery/build_gallery.py
```

Capture only disposable material. Keep original image bytes/orientation, keep prototype/earlier/placeholder labels accurate, and do not convert a plan into a screen/completion claim. Rebuilding uses the original image folders/worktrees on this Mac; reading the gallery only needs this HTML/assets folder. Existing originals are preserved. No external dependencies, network resources, analytics or Figma upload.
