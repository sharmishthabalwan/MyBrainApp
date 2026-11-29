# Jot session review · getting more useful work from each allowance

25 November 2026 · Based on this chat’s local session log, project reviews, Git worktrees and a read-only account-usage check. No account identifiers, recordings or raw conversation logs are included.

## Main finding

Our workflow has become too context-heavy and too distributed. You see a short conversation, but the main assistant and several agents can be reading large histories, reasoning, compiling, investigating failures and exchanging updates at the same time. I should have made that cost and the difference between a prototype and a usable feature clearer.

A five-hour window is an allowance/reset period, not a promise of five hours of continuous work. Usage depends on context, model, reasoning, tools and task complexity. [OpenAI’s usage explanation](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan).

## What I could actually measure

| Evidence | Observation | What it means |
| --- | --- | --- |
| Current account snapshot | Plus; 3% of five-hour allowance used, 16% weekly used when checked on 25 November. | Account-wide, temporary values; not this project’s invoice. No reset or purchase was used. |
| One recent model call | 413,833 input tokens; 408,960 cached; 781 output tokens. | A short visible reply can carry a very large history. Cached input is discounted, not equivalent to no work. |
| Another adjacent call | 408,849 input tokens; only 13,312 cached. | Cache reuse varies. We cannot assume every large-history call gets the same discount. |
| Root chat lifetime, 1–25 November | About 248.7 million input-token processing events cumulatively; 243.6 million cached, 5.11 million uncached; about 849,000 output tokens. | Repeated processing across calls, not 248.7 million unique words, not one five-hour window and not a credit charge. |
| Historical activity | About 831 execution-wrapper calls, 76 computer-use JavaScript calls and four recorded context compactions at the audit cutoff. | This has been a long engineering session with substantial tool/observation overhead, not merely conversation. |
| Logged turn settings | 52 historical turn-context records name GPT-6.1 Sol with Medium reasoning. | There is no evidence here that Max reasoning alone explains the problem. These are historical markers, not a current setting change. |
| Parallel work | Main chat plus media, car and phone-shortcut agents; initial delegated tasks inherited conversation history. | Multiple workers and copied context increase total work. Faster wall-clock progress is not necessarily cheaper progress. |

Source: narrowly parsed metadata from this root chat’s local JSONL log. Counts are approximate snapshots and can grow while we work. Reasoning tokens are a subset of recorded output where identified, not an extra amount to add again. Child-agent billing is not fully attributed by this root log. Exact per-feature credit charges, speed multipliers and historical allowance debits cannot be reconstructed reliably from these counters.

OpenAI prices input, cached input and output separately; API prices should not be used to infer an included subscription task allowance. [Pricing and efficiency guidance](https://learn.chatgpt.com/docs/pricing). Parallel agents do their own model/tool work and generally consume more tokens than comparable single-agent runs. [Subagent guidance](https://learn.chatgpt.com/docs/agent-configuration/subagents).

## Where this project lost efficiency

1. **Too many concurrent tracks.** We ran core recovery, media, car capture and shortcut planning together. That created coordination messages, repeated context and competing Simulator work. You asked for parallelism; I should have proposed a bounded budget and explained the trade-off first.
2. **Long-history delegation and rereading.** Full-context agent forks, repeated large documentation reads and large tool outputs kept enlarging the session. `AGENTS.md` is now roughly 2,720 words, much of it milestone history. A short current handoff would be more economical than rereading the entire discussion.
3. **Infrastructure/selector retries.** Simulator startup, test selectors, settings input and permission-helper issues created extra loops. Some retries found real bugs; others were avoidable setup mistakes. Shared Simulator resources needed one owner at a time. Concurrency is a plausible contributor, not a proven explanation for every failure.
4. **Review and implementation became fragmented.** We accumulated plans, foundation tests and isolated previews before enough connected app behaviour. I stopped the car work at a coordinator when you expected screens; that caused another round of clarification and work.
5. **Branch isolation added integration work.** The three feature branches still start from the same committed base, while newer app changes remain uncommitted elsewhere. Isolated build copies preserve your data, but they require explicit overlays and later integration. A branch name alone does not mean a feature is integrated or ready for a PR.
6. **Parent coordination consumed work too.** I continued interpreting, reporting and checking while agents worked. Short final responses alone do not fix this; fewer model/tool round trips matter more.

## Recommended way to work from now on

- **One active implementation track by default.** Keep the other branches parked at their current checkpoint. Use one additional agent only for a clearly bounded independent job when its benefit is worth the extra usage.
- **Use a short feature chat/handoff.** Carry only: current goal, accepted requirements, relevant files, last passing check, next command and unresolved blocker. Start a fresh feature conversation at a natural checkpoint; do not copy this full chat into it. A new chat reduces carried history; it does not reset the account allowance.
- **Finish a visible vertical slice.** Define “done” as something you can open or see, its narrow tests and one review file. Use foundation-only milestones when storage risk warrants them, and label them clearly.
- **Batch technical work.** Read relevant file ranges once, run related checks together and return only useful log excerpts. Do not run more tests after success unless a new change or unresolved concern justifies it.
- **Serialize Simulator runs.** One device-test owner. After repeated infrastructure failure, switch to a bounded diagnosis instead of repeating the same run or restarting unrelated devices.
- **Make model/speed choices explicit.** Use an available economical setting for simple planning and edits; reserve deeper reasoning for migrations and difficult failures. I have not changed your model, speed or subscription settings.
- **Keep reviews small.** One primary review per feature, screenshots for UI, a short evidence/limitations list and the next checkpoint. Update the mission map once per completed checkpoint; no live polling agent.
- **Review checkpoint commits separately.** With your approval, small local commits would make later integration clearer. This report does not authorise or create commits, merges or pushes.

## A practical allowance-window brief

Aim for one well-defined outcome, not “continue everything.” A useful planning target is about 10% scope/context, 65% implementation, 20% validation and 5% handoff. These are workflow targets, not measured or guaranteed credit allocations.

For the next coding window, the clearest small outcome is **the horizontal 5:3 car preview correction**: layout, all control states, one focused UI journey and landscape screenshots. It is still pending verification. Then choose either finishing native photo-picker verification or the next data-integration slice—do not start all of them together. Live audio/CarPlay eligibility work remains a separate, more complex gate.

Use this starting brief:

> Work on [one milestone] only. Deliver [visible behaviour]. Read the current review and only the relevant source files. Use one agent; no parallel delegation unless I ask. Run the narrow meaningful checks, show screenshots for UI and stop at the review checkpoint. Preserve other branches. No installs, account changes, commits or pushes without approval. Report the usage snapshot at start/end if available; do not promise a fixed number of tasks per window.

## What this report does not claim

There is no verified “X% savings” figure or guaranteed number of milestones per five-hour allowance. We need before/after observations from similarly sized tasks to measure improvement. Current usage can include other chats/services; the account snapshot is not a project-only meter. No billing, model, connector or system settings were changed here. Existing account limits were read, not reset.

The [local mission map](mission-map/index.html) separates integrated checkpoints, isolated foundations, partly verified work and future milestones. Its data is a dated snapshot, not an automated claim of completion.

## Deliverable checks

The mission map has 21 milestones and four verified checkout entries. Its JavaScript syntax and review-file links pass checks; it has no external resource dependencies. Browser visual verification was blocked because the review browser does not permit local-file URLs. Open `Documentation/mission-map/index.html` directly in your browser to review its appearance.
