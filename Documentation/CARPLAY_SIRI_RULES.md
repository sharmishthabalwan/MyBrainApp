# CarPlay and Siri rules for Jot · research and request draft

Checked 30 November 2026. Documentation only: no app code, no account or portal action, nothing installed. Nothing in this file is Apple's approval of anything.

Marks used below: **[Apple]** = read directly in an Apple source this session. **[Apple, partial]** = the page confirms part of it. **[Unverified]** = forum post, press, inference, or something only a real device can show.

Main source: the [CarPlay Developer Guide (PDF, dated 2026-10-13)](https://developer.apple.com/download/files/CarPlay-Developer-Guide.pdf). Page numbers below are the numbers printed in that PDF.

---

## 1. One-page summary (for the owner)

**What the owner asked for:** a CarPlay app that only records a voice note. It starts recording at once, offers Pause/Resume and Save, and saves a new note to finish on the phone. It has no list, playback, text or editing.

**What Apple allows**
- A CarPlay app must belong to one of Apple's fixed categories and needs that category's entitlement. There is no "notes" or "recorder" category. [Apple, guide p.4, p.13]
- Recording while CarPlay is active is generally not supported. Apple makes one exception: navigation apps and "voice-based conversational" apps may record for voice input, but only together with the voice control template. [Apple, guide p.30]
- So the only door to recording on the car screen is the **voice-based conversational** category, with entitlement `com.apple.developer.carplay-voice-based-conversation`, iOS 26.4 or later. [Apple, guide p.14]

**The honest problem:** that category is defined as apps that "enable conversations with voice assistants", and its rule says the app must "appropriately respond to questions or requests and perform actions". [Apple, guide p.4, p.8] A recorder that stays silent does not obviously fit. It may fit loosely, because it performs an action on a request. **I cannot tell you Apple will accept it, and nothing public says either way.** Only Apple's review can settle this.

**Recommended route (two tracks, in this order)**
1. **Ship the car path that needs no approval first.** Siri / App Shortcut "Record a note in Jot", plus a small CarPlay widget and Live Activity. Apple says widgets and Live Activities in CarPlay do not need the app to be a CarPlay app. [Apple, guide p.10–11] Whether Siri can start a *recording* from the car is **[Unverified]**; it has to be proven on a real iPhone and car (section 5).
2. **File the CarPlay request truthfully, as voice-based conversational**, once the owner has a paid account. Say plainly that Jot is record-only and does not talk back, and ask Apple to say if it qualifies (draft in section 7). Do not rename or dress the app up as an assistant.
3. **Fallback if Apple says no:** keep track 1. The car then has no Jot screen of its own, only Siri and the widget. The record-only CarPlay app is dropped for v1. This needs an owner decision, because the first-release scope currently says the CarPlay app is included.

**Biggest risks**
- Rejection of the category (likely enough to plan for).
- An approval can take an unknown time; Apple states no review period. [Unverified]
- Starting a recording from Siri on a locked phone, in the background, may be refused by iOS. Apple's pages do not say. [Apple, partial]
- The guide forbids telling people to pick up the phone and requires every CarPlay flow to work without touching it. [Apple, guide p.5] The car screen therefore cannot say "finish this on your phone". The note simply appears there later.
- Recording to disk while the phone is locked needs file protection that allows it. This is an engineering check, not a policy question. [Apple, guide p.30; the Jot-specific conclusion is inference]

**What the owner must do:** join the paid Apple Developer Program (US$99 a year, individual), then submit the CarPlay request while signed in. Nobody else can. See section 8.

---

## 2. Q1 · Which CarPlay category fits a record-only app

### 2.1 Categories [Apple, guide p.4]
Audio, Communication, Driving task, EV charging, Fueling, Navigation, Parking, Public safety, Quick food ordering, Video, Voice-based conversational. "Multiple categories cannot be combined in a single app" except EV charging and fueling.

| Category | Fits Jot? | Why |
| --- | --- | --- |
| Audio | No | "enable audio playback". Jot's car flow has no playback. |
| Communication | No | Messaging or VoIP calling through SiriKit. |
| Driving task | No | "Tasks must actually help with the drive, not just be tasks that are done while driving." [Apple, guide p.6] A voice note is the second kind. The guide's recording exception does not list it. [Apple, guide p.30] |
| Navigation | No | Route guidance only. Do not pose as one to get the recording exception. |
| Voice-based conversational | **Only candidate; fit uncertain** | See 2.2. |
| The rest | No | Unrelated services. |

### 2.2 Voice-based conversational category
- **Eligibility wording [Apple, guide p.4]:** "Voice-based conversational apps enable conversations with voice assistants."
- **Guidelines [Apple, guide p.8]:**
  1. "must have a primary modality of voice upon launch; and after launch, appropriately respond to questions or requests and perform actions."
  2. "Only hold an audio session open when voice features are actively being used."
  3. "Optimize for voice interaction in the driving environment (for example, don't show text or imagery in response to queries)."
- **Entitlement:** `com.apple.developer.carplay-voice-based-conversation`, Boolean, iOS and iPadOS 26.4 minimum. Apple's key description: "A Boolean value that indicates whether the CarPlay app respond to questions or requests and perform actions." [Apple, [entitlement page](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.carplay-voice-based-conversation.md); guide p.14]
- **Templates [Apple, guide p.15]:** depth limit "3 templates", including the root, for voice-based conversational apps. Allowed set (the table shares one column with driving task apps): action sheet, alert, grid, list, tab bar, voice control (iOS 26.4+), and information. A search template row also exists with iOS 27 markers; which column it belongs to is unclear. The column layout is read from extracted PDF text; confirm against the PDF before building.
- **Voice control template [Apple, guide p.27]:** "Your app must display the voice control screen while voice-based services are active." From iOS 26.4 it can carry up to 2 action buttons plus leading and trailing navigation bar buttons.
- **Audio session [Apple, guide p.27, p.30]:** activate it "only when voice-based services are in use". Recording "may be used, but only in conjunction with the voice control template". Outside that, "configure audio sessions without recording features."
- **General rules for every CarPlay app [Apple, guide p.5]:** designed primarily for the category's feature; never tell people to pick up the iPhone; all flows possible without the iPhone; every feature meaningful while driving; templates used only for their intended purpose.
- **Phone locked [Apple, guide p.30]:** files with `NSFileProtectionComplete` or `CompleteUnlessOpen` and some keychain classes are unreadable while the iPhone is locked. Apple says to test with the phone locked.
- **What the request form asks:** Apple says to "provide information about your app, including the category of entitlement" and to agree to the CarPlay Entitlement Addendum. [Apple, guide p.13] The form itself sits behind an Apple Account sign-in (the [request page](https://developer.apple.com/contact/carplay/) redirects to sign-in), so its fields and wording are **[Unverified]**. The Addendum text was not read.
- **Process after approval [Apple, guide p.13]:** Apple assigns the entitlement to the developer account; then enable it on the App ID, create a new provisioning profile, add the key to an Entitlements file, and turn off automatic signing. Once added, the app icon appears on the CarPlay home screen for everyone, and Apple says to publish with CarPlay support "only when you are ready".
- **CarPlay Simulator [Apple, guide p.9]:** with Xcode 27 it is in Device Hub and needs an iPhone attached by USB. Whether the simulator will run voice control without the entitlement is **[Unverified]**.

---

## 3. Q2 · Does a recorder that does not talk back qualify?

**Deciding wording [Apple, guide p.4, p.8, entitlement page]:** the category is for "conversations with voice assistants"; the app must "appropriately respond to questions or requests and perform actions". Jot would be voice-first on launch (rule 1, first half) and would perform an action when asked (second half). It would not answer questions, and "conversations" is not obviously met.

**Reading:** *plausible but not safe.* Arguments for: the rules say "questions **or** requests" and "perform actions", and recording on request is an action. Arguments against: the category's one-line definition is about assistants, Apple's public examples and press coverage are all AI assistants, and nothing says silent capture counts. I found no Apple statement either way. Press and forum posts about this category (for example [this forum thread](https://developer.apple.com/forums/thread/821632)) are **[Unverified]** leads and were not relied on.

**Honest ways to improve the fit without changing the product:** short spoken or tonal confirmations of commands ("Recording", "Paused", "Saved") are a genuine response to a request. They are not a conversation, and the owner should decide whether to add them for their own sake, not to game review. The earlier prototype's greeting "Hi, I'm Jot. What would you like to note?" is outside the owner's new scope (recording starts at once); do not add it only for eligibility.

**Fallback if Apple declines:** no Jot screen in CarPlay. Keep Siri, the CarPlay widget and Live Activity. A widget can only open Jot in CarPlay if Jot is itself a CarPlay app [Apple, guide p.10], so without approval the widget cannot be a launch button. It can only show information, or run an App Intent button (the Siri/intent behaviour in CarPlay is unverified).

Do not: use the navigation or driving task category, or run recording in a non-voice-control CarPlay audio session. Both would break Apple's stated rules and risk the whole app's review.

---

## 4. Q3 · Siri and App Intents

### 4.1 Verified [Apple]
- **App Shortcuts** (`AppShortcut`, iOS 16+, watchOS 9+) surface intents in Siri, Spotlight and Shortcuts; they "are available as soon as someone installs your app". [[App Shortcuts](https://developer.apple.com/documentation/appintents/app-shortcuts.md)]
- **`AudioRecordingIntent`**, iOS 18+, watchOS 11+: "Adopt this protocol to create an app intent for audio recording functionality and tell the system that your app records audio." The system shows the recording indicator. **"You must start a Live Activity when you begin the audio recording and keep it active as long as you record audio. If you don't start a Live Activity, the audio recording stops."** (iOS, iPadOS, watchOS). [[AudioRecordingIntent](https://developer.apple.com/documentation/appintents/audiorecordingintent.md)]
- **Foreground:** "In general, your app needs to be in the foreground to start a Live Activity." The exception: an intent conforming to `LiveActivityIntent` can start the Live Activity in `perform()`, with the system launching the app process without opening the app. [[LiveActivityIntent](https://developer.apple.com/documentation/appintents/liveactivityintent.md)]
- **Modes:** `openAppWhenRun` and `ForegroundContinuableIntent` are deprecated; use `supportedModes` (iOS 26+): `.background`, `.foreground(.immediate/.dynamic/.deferred)`. [[supportedModes](https://developer.apple.com/documentation/appintents/appintent/supportedmodes.md)]

### 4.2 What the Apple pages do not say [Unverified]
The AudioRecordingIntent page does not state whether recording may start from a locked phone, the background, CarPlay, a Watch, or the Action button, nor the default mode. Community reports exist of "Target is not foreground" failures and of `AVAudioSession` activation failing from a Lock Screen or Action button start (for example [forum 815725](https://developer.apple.com/forums/thread/815725), [836958](https://developer.apple.com/forums/thread/836958)). They are not Apple answers, but they say plan for failure. The two Apple pages above also leave open whether an intent that is both `AudioRecordingIntent` and `LiveActivityIntent` can start a *new* recording in the background.

### 4.3 Siri in CarPlay [Unverified]
No Apple documentation page found says that a spoken App Shortcut runs in CarPlay. Forum replies are mixed: an older one says CarPlay did not support App Intents; a newer one from a framework engineer says Siri with App Intents provides a path in CarPlay (see [forum 782760](https://developer.apple.com/forums/thread/782760), [831674](https://developer.apple.com/forums/thread/831674)). Treat "Hey Siri, record a note in Jot" in the car as **unproven until tried**.

### 4.4 What must be proven on a real iPhone (and a real car or head unit)
| # | Test | Why |
| --- | --- | --- |
| 1 | Phone unlocked, Jot in foreground: say the phrase | Baseline |
| 2 | Phone locked, Jot not running: say the phrase | Background start and audio session |
| 3 | Recording continues with screen locked; Live Activity shown | Live Activity requirement |
| 4 | Same phrase through CarPlay Siri | Unverified in docs |
| 5 | Pause/Resume/Save from the Live Activity or voice | Control after start |
| 6 | Interrupt (call, Siri, route change), then the note survives | Existing protection |
| 7 | Audio file writes with the phone locked (file protection class) | Guide p.30 |
| 8 | Airplane mode | Local-first rule |

Simulator and builds cannot show 2 to 8.

---

## 5. Q4 · Apple Watch and Action button

- **Same intent, different surfaces.** `AudioRecordingIntent` lists watchOS 11+, and App Shortcuts list watchOS 9+, so one intent type can be exposed on Watch. [Apple] That is *availability*. That one intent will *run correctly* on the Watch, with its own microphone, Live Activity and storage, is **[Unverified]** and needs a Watch test. The Watch app is already planned as its own recorder; do not assume the iPhone intent is reused as is.
- **Action button.** Apple's [Action button page](https://developer.apple.com/documentation/appintents/actionbuttonarticle.md) covers only Apple Watch Ultra (workout and dive intents; it also says the button can run "a shortcut from the Shortcuts app"). It says nothing about recording or the iPhone Action button. [Apple, partial] iPhone Action button running a Shortcut that calls the intent is **[Unverified]**; the forum reports in 4.2 are about exactly this case.
- **Siri phrase:** the same App Shortcut phrase is what Siri hears on phone and (if it works) Watch. The Action button and Control Centre use the intent directly, not the phrase.

Recommendation: write one intent for all surfaces and prove it separately on phone, Watch, Action button and car. Do not promise any surface until it passes.

---

## 6. Prototype comparison (`codex/car-capture-feasibility`, read with `git show`, not merged)

Files read: `Prototypes/CarVoiceCapture/Native/Sources/CarPlayScene.swift`, `Info.plist`, `CarPresentation.swift`, and `Documentation/CAR_VOICE_CAPTURE_PLAN.md`.

**Good as is:** uses a genuine `CPTemplateApplicationScene` and `CPVoiceControlTemplate`, the only template that permits recording in CarPlay; keeps the microphone off (fail-closed); declares no entitlement it does not hold; its plan already quotes the same guide pages.

**What would have to change**

| Prototype | Needed for the owner's 29 November scope and Apple's rules |
| --- | --- |
| Separate "Jot Car Preview" app target | CarPlay "apps are not separate apps". [Apple, guide p.12] The scene must live in the real Jot app. |
| No entitlement, no availability gate | Add `com.apple.developer.carplay-voice-based-conversation` once granted; guard the voice control template on iOS 26.4 and the Pause/Resume action buttons on the iOS version the guide lists. Jot's minimum iOS is 18, so the car scene must degrade cleanly below 26.4. |
| "Ready" state, then greeting, then recording | Recording starts at once on launch (owner scope). Remove the greeting phase. |
| Greeting, "I'm listening", subtitles such as "Voice only. Save locally. Organise later." and spoken command hints | Guide: "don't show text or imagery in response to queries", keep UI minimal. Keep one short status title and the voice-control image. |
| Stop and Discard (trash button, confirm alert) | Owner scope is Pause/Resume and Save only. Remove Discard and its alert. Rename Stop to Save. Saving creates a real note via `NoteRepository` (the only database writer). |
| Fixture and "Demo saved" states | Replace with the real recording pipeline and its interruption protection. |
| Spoken command grammar ("Jot, pause") | Unproven engine; not in owner scope. Use touch buttons plus car controls first; voice commands are optional later. |
| Widget "Open Jot" button | Opens Jot in CarPlay only if Jot is a CarPlay app; otherwise it does nothing useful there. Use a widget that shows state, or one that runs an intent, and set `disfavoredLocations([.carPlay])` if it cannot work. [Apple, guide p.5, p.10] |
| Audio session | Activate only while recording or paused; deactivate on Save. [Apple, guide p.8, p.27] |
| Data protection | Recording files and store must be writable while the phone is locked. [Apple, guide p.30] |
| Copy such as "finish on your phone" | Not allowed on the car screen. [Apple, guide p.5] |
| Template depth | Prototype uses 1 root plus 1 alert (2). Final design needs 1. Limit is 3. |

---

## 7. Draft CarPlay request text (truthful; for the owner to review and submit)

Category requested: **Voice-based conversational**.

> **App:** Jot. A local-first notes app for iPhone. Notes and recordings are saved on the device with no account or network needed.
>
> **What the CarPlay app does, and nothing more:** it records one voice note. When the driver opens Jot in CarPlay, or asks Siri to record a note in Jot, recording starts immediately on the voice control screen. The driver can Pause, Resume and Save. Saving creates a new note on the iPhone for the driver to review later when parked. The CarPlay app has no list of notes, no playback, no text display, no search and no editing. It uses one template, the voice control template, and the microphone is used only while that screen is shown. The audio session is active only while recording and is released when the note is saved or the app is closed.
>
> **Why we chose this category, and what we want you to check:** Jot is voice-first on launch and performs an action on the driver's request. It is not a conversational assistant. It does not answer questions, call a server or use AI. It makes at most short spoken or tonal confirmations ("Recording", "Saved") [delete if the owner does not adopt these]. We believe the voice-first, recording-only use case is the reason the recording exception for voice control exists, but we know the category is described as conversations with voice assistants. If Jot does not qualify, please tell us, and tell us if any other category fits. We do not want to misrepresent the app.
>
> **Safety:** no typing, no browsing, no text of notes on the car screen, no instruction to touch the iPhone. Every control is on the CarPlay screen.
>
> **Data and privacy:** audio stays on the iPhone. Nothing is uploaded. The microphone is used only for the recording the driver started.
>
> **Availability:** CarPlay support requires iOS 26.4 or later; Jot supports earlier iOS versions without the car feature.

Notes for the owner: the wording of the real form is not known (it needs sign-in), so adjust to its fields. Remove any sentence that is not true when you submit. Do not claim a feature that is not built.

---

## 8. Enrolment checklist (owner's own steps)

Sources: [Enroll](https://developer.apple.com/programs/enroll/), [enrolment help](https://developer.apple.com/help/account/membership/program-enrollment), [renewal](https://developer.apple.com/help/account/membership/renewal), [membership comparison](https://developer.apple.com/support/compare-memberships/). All **[Apple]** unless marked.

- [ ] **Cost:** "99 USD per membership year", shown in local currency during enrolment; the INR figure is only shown in the flow. Pay with a card that can be charged in USD.
- [ ] Apple Account with **two-factor authentication** on.
- [ ] Be of legal age in your region. Enrol as an **Individual**.
- [ ] Use your **legal name** in the first and last name fields (an alias or company name delays approval). Apple confirms name, email, phone and address; no P.O. boxes.
- [ ] Government photo ID is requested if you pay with someone else's card.
- [ ] **India:** "Enrollment in India is only available through the Apple Developer app." (use the app on an iPhone). No other India step is documented.
- [ ] Approval time: Apple states none; contact Apple if no confirmation within 24 hours of purchase.
- [ ] **Renewal:** annual. If it lapses, apps leave the store and new submissions stop. Auto-renewal for app enrolments is a subscription.
- [ ] A free Apple ID gives no CarPlay entitlement. The comparison page does not list CarPlay; free teams have 7-day App IDs. Paid membership is the only documented route to the CarPlay request. [Apple, partial]
- [ ] **When can the CarPlay request be filed?** After the membership is active. The request is made from the signed-in account at [developer.apple.com/carplay](https://developer.apple.com/carplay/). Whether only the Account Holder can submit is **[Unverified]**; as an individual that is the owner anyway.
- [ ] Be ready to also agree to the CarPlay Entitlement Addendum (read it first).
- [ ] After approval: enable on the App ID, new provisioning profile, entitlement key, manual signing (Claude can do the code side once the owner confirms the entitlement is granted).

Not covered here: App Store review specifics for CarPlay. The App Review Guidelines mention CarPlay only as an example of an entitlement ([guidelines](https://developer.apple.com/app-store/review/guidelines/)). Relevant general rules: 2.5.4 limits background services to their intended purposes (audio is listed), and 2.3.1 requires new features to be described specifically in review notes. The recording-consent and hidden-feature rules (5.1.1, 2.5.14, 2.5.19) were read as summaries only. **[Unverified]** until the full text is read.

---

## 9. Open items

| Item | Who / how |
| --- | --- |
| CarPlay request form fields | Owner sees it after enrolment; update section 7 |
| CarPlay Entitlement Addendum text | Owner or next session once signed in |
| Siri App Shortcut in CarPlay; background start; Action button | Real iPhone and car, section 4.4 |
| Whether silent recording is accepted as voice-based conversational | Apple review only |
| WWDC session text on `AudioRecordingIntent` | Not read; transcripts were not fetched |
