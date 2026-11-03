# Stage 3B — text/URL Share Sheet design for review

Date: 1 November 2026. Status: owner explicitly approved the specified local schema/entitlement design on 1 November 2026. Implementation and Simulator verification complete; see [Stage 3B review](STAGE_3B_REVIEW.md). Apple account/portal changes remain outside scope. Editor fixes are accepted; the current UI is not frozen.

## Outcome and exact capability changes

From Safari or another text host, choose MyBrain in the system Share Sheet, review the supplied text/URLs, then Save or Cancel. Save succeeds offline while the main app is not running. No webpage fetch, preview download, image capture, AI or forced app launch.

Proposed local project identifiers (provisional, synthetic-data development only):

| Target / capability | Proposed value |
| --- | --- |
| Existing app bundle | `local.mybrainapp.preview` (unchanged) |
| New embedded Share extension | `local.mybrainapp.preview.share` |
| App Group on both targets | `group.local.mybrainapp.preview` |
| Entitlement key | `com.apple.security.application-groups` containing that one group |
| Extension point | `com.apple.share-services` |
| Activation | Plain text and up to 10 web URLs; no general file/image activation |

The shared group contains a protected capture inbox, not the main database. Registering identifiers with Apple, selecting a signing team, changing account settings or enrolling in a paid program is outside this approval. Simulator capability tests may use local ad-hoc signing; they cannot establish device provisioning. The latest read-only check found zero valid signing identities. If the simulator cannot use the real group container, show the failure and report the blocker; do not substitute a private container and claim sharing works.

## Storage and replay protection

Keep the library's existing private Core Data store location. Add a **V2 model with one optional String field, `capturePayloadDigest`, on StoredNote**. Preserve the V1 model, UUIDs, all text/metadata and creation dates. Existing text notes migrate with a nil digest; no store reset. Update record-version handling explicitly and verify a V1 fixture through migration/reopening before acceptance. No relationships or uniqueness constraints are needed for this change.

The digest identifies the complete immutable capture transaction even after the user edits the imported note. It prevents a conflicting replay with the same ID but different original payload from being mistaken for an already-imported capture. Future CloudKit compatibility remains unvalidated; no cloud schema is created.

Use a versioned JSON envelope: transaction UUID, original captured time, exact source text and URL strings, optional title, initial editable content and source/platform. Encode deterministically and compute SHA-256 over canonical payload bytes (digest excluded). One immutable filename per transaction; coordinate readers/writers and atomically commit a protected file. Serialize access, reject symlinks/unexpected filenames and reject unsupported schema versions. Never replace an existing different payload under the same UUID. Disable Save during commit; complete the extension request only after final data and protection checks succeed. Failure retains input for retry; Cancel before Save leaves no committed capture.

Import on launch/foreground through the app's existing serialized repository. Insert note and digest in one database transaction. A matching ID/digest means already imported, regardless of later manual edits; a mismatching digest is an import error, never an overwrite. Remove a queue file only after successful commit. A crash before cleanup replays safely. Corrupt, future-version or conflicting files remain available with a visible retry/error state. An import error must not prevent existing local notes from being read or edited. The extension never opens the library database.

Limits: 1 MiB UTF-8 text; at most 10 HTTP(S) URLs at 16 KiB each; encoded envelope at most 2 MiB. Enforce limits without trimming/truncating original data. Load supported provider representations without fetching URLs; use deterministic precedence to avoid duplicating alternative representations of one item while retaining actually separate supplied text and URLs. Review the provider matrix against real Safari and text-host payloads. Share Sheet source URLs are stored as supplied; a normal URL pasted in the editor remains exact text, not a fetched webpage.

## Required verification

1. V1 → V2 migration fixture: exact text/Unicode/URLs, IDs/dates/revisions and prior edit history fields preserved; reopening works; failed migration never resets the store.
2. Real on-disk inbox: limits, version/type validation, atomic visibility, coordinated concurrent captures/imports, repeated Save, identical/conflicting replay and partial/corrupt files.
3. Import: failed database save keeps the envelope; commit-before-cleanup replay imports once; replay after editing leaves the edit unchanged; existing local notes remain accessible after import errors.
4. Simulator host tests: Safari URL, selected text and combined payloads; app terminated, Save/Cancel/retry, relaunch and exact source verification. Use the actual App Group, not a test-directory substitute for end-to-end acceptance.
5. Physical iPhone: signing/App Group access, actual host apps, airplane mode, device restart and interrupted saves. These remain separate gates; simulator success alone does not complete CAP-09.

Stop for owner review at the end of this milestone. No commit/push, dependency installation or paid-service change is included.

## Approval requested

Approve the specified local Share extension/App Group project changes and one-field V1 → V2 migration so Stage 3B can be implemented and tested in the Simulator. Device signing/portal changes still need separate authorization when the actual account/team is known.

This review is required by [AGENTS.md](../AGENTS.md): “Present a plan and obtain review before ... data model/migration changes ... permission changes”, and by the [Stage 3 plan](STAGE_3_STORAGE_PLAN.md). It is not a request to reapprove the already accepted editor fixes.

References: [Apple App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups), [extension activation keys](https://developer.apple.com/library/archive/documentation/General/Reference/InfoPlistKeyReference/Articles/AppExtensionKeys.html), [lightweight migration](https://developer.apple.com/documentation/coredata/migrating-your-data-model-automatically).
