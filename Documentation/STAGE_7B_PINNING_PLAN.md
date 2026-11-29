# Stage 7B proposal · Pin notes

14 November 2026

Approved for implementation on 19 November. The owner requested screenshot-led checkpoint reviews.

Pinning gives frequently used notes a consistent place on All. This checkpoint covers ORG-03 in the [draft PRD](../personal_knowledge_app_requirements_and_roadmap.md#43-manual-organisation--p0).

- Open a saved note and choose **Pin**. It moves above unpinned notes on All and shows a pin icon. Choose **Unpin** to put it back in date order.
- Latest first and Oldest first still apply within the pinned and unpinned groups. Search and filters apply before ordering, so pinned notes appear only when they match. Area lists keep their existing order.
- Pinning works for saved text, links and recordings and survives relaunch. Manual tags are a separate checkpoint.

## Proposed database change

Add an optional Boolean pin field to StoredNote in V6. Notes from V1–V5 start unpinned. Keep the older model files. Save the pin through the existing local writer without changing the note’s text, edit revision, dates, Area assignments, transcript or original recording. If saving fails, keep showing the last saved pin state and let the user retry.

## Checks and review

Test migration with a disposable V5 library that has a filed recording and transcript. Check pin and unpin after relaunch, both date orders, search and filters, and recovery from a failed save.

To review, save two disposable notes and pin the older one. It should move above the newer one under Latest first. Relaunch, search for the newer note, then clear search and unpin the older one. Check that date order is restored.
