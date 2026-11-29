# Desktop access · decision discussion

19 November 2026 · The owner subsequently agreed to the bounded Mac feasibility check, with portable folder/AI compatibility preserved. No full desktop or storage implementation is approved. See [the agreed direction](PORTABLE_DATA_AI_PLAN.md).

The owner needs a usable MacBook workflow in the first usable release: edit notes, assign Areas, pin/unpin, and add photos, videos and audio notes. Two-way Obsidian editing is required unless a demonstrated low-effort Mac alternative is accepted. The owner does not want a multi-day separate desktop project. Priority and urgency remain deferred.

| Route | What it reuses | Work still needed |
| --- | --- | --- |
| Obsidian on Mac | Existing editor, search and media attachment handling | Jot must reconcile note edits, Areas, pins and relative attachment links safely in both directions. Properties can represent metadata, but do not provide Jot's bubble/pin interface automatically. |
| Run the mobile app on an Apple-silicon Mac | Potentially the existing mobile interface | Compatibility, distribution and keyboard/file interaction must be tested. Access to the phone's same library still requires sync. Not tested here. |
| Mac app using shared code | Domain/storage and some SwiftUI screens | Current project is iPhone-only with Catalyst disabled and UIKit/audio-session dependencies. Desktop support, attachments and cross-device sync remain work. |

Apple documents [iOS apps on Apple-silicon Macs](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-macs-with-apple-silicon/) and [Mac Catalyst from iPad apps](https://developer.apple.com/help/account/capabilities/create-a-mac-version-of-an-ipad-app/). Neither establishes this app's compatibility or makes its private phone library available on Mac.

Obsidian supports [image/audio/video attachments](https://obsidian.md/help/file-formats) and [list/checkbox properties](https://obsidian.md/help/properties). A proposed Areas list and pinned checkbox could map to Jot metadata; this is not yet a selected file format. Pinning a tab in Obsidian must not be confused with pinning a Jot note.

Recommendation: a tightly bounded feasibility checkpoint, proposed maximum one hour, to assess reuse of the mobile interface before selecting a full Mac build. Demonstrate edit/Areas/pin using disposable local data; separately list remaining media and sync work. A window that opens is not desktop acceptance. No promise of completing the full requirement within two days is justified yet. Photo/video import is new shared asset work whichever desktop route is selected.

Next architecture review must define note/attachment ownership, offline edits, conflicting changes, stable IDs, media limits and backup/restore. A native Mac app needs dependable cross-device sync; the Obsidian route needs dependable file reconciliation. Neither route avoids that work. Keep SYNC-09 in scope until the owner accepts an alternative. CarPlay eligibility/entitlement remains a separate unverified product gate; no account changes or support promise is made here.

Follow-up, 20 November: [Mac feasibility result](MAC_FEASIBILITY_REVIEW.md) records a successful isolated build and interrupted, unverified interface check. The temporary logs are no longer available. No desktop route has been selected.
