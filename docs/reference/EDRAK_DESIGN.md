# EDRAK: the current design (v1.0.7, the pass-one freeze with sweeps 1–9 closed, 2026-12-04; D-077–D-080; data: D-109; live cutting: D-095)

**What this file is:** the single current design of EDRAK (root gap R1 of the
[gap register](../stages/EDRAK_GAP_REGISTER_2026-12-02.md)). Every section has a **floor** (the simplest version
that surely works end to end), a **stretch** (what earns the novelty) and a **fall-back rule** (when to drop to the
floor or below it). Pass two (start of GP2) deepens the sections with measurements; it edits this file.

**The three contracts it rests on:** the [label guide v0](../stages/EDRAK_LABEL_GUIDE_v0.md), the machine-checkable
[contracts v1.2](../stages/contracts/EDRAK_CONTRACTS_v1.schema.json) (event, card, model output, request slot,
decision, feedback, release, labelled data) and the [evaluation plan v0](../stages/EDRAK_EVALUATION_PLAN_v0.md).
`../tools/edrak_floor.py` runs the 29 golden conversations (113 events) through the floor design, applies the masking
rules and validates every object against the contracts: 113 of 113 expectations met, every masked value found, no
schema errors; `../tools/floor_mutations.py` shows that removing any of 34 rules breaks at least one golden
conversation (trace in [`../stages/contracts/examples/`](../stages/contracts/examples/)).

**Status:** design only. Nothing is built, trained or measured on real data. Decisions: D-072 (method), D-073 (the
server is not a constraint now), D-074 (the November scope), D-075 (H2–H6 adopted), D-076 (free data only), D-077
(the floor rules P1–P24 and L0–L10, proposed), D-078 (this freeze, waiting for the team lead's sign-off). Where a
detail is not here, [`AMAN_V2_DESIGN.md`](AMAN_V2_DESIGN.md) is history, not design.

---

## 0. EDRAK in one paragraph

EDRAK is a free chat and calling app that warns people at the moment a conversation turns into a risky request:
share a code, send money, open a link, install an app, give access. Version 1 is in English. One-to-one chats, voice
notes, links and in-app calls pass through three modules (speech, text and URL) that write facts onto one
Observation Card per event. Our model, EDRAK-S1, reads each card in the context of the conversation and reports
every request it sees, whether it is really being asked, and whether it is still pending, done or dropped. A request
tracker keeps each request open until it is carried out or dropped, and a policy of written rules answers SAFE,
CAUTION, WARN or HELP NOW with a one-line reason, inside a fixed false-alarm budget. A learning loop with a Guardian
learns new scam patterns from confirmed examples and rolls back any release that makes warnings worse.

## 1. Scope of version 1 and the objectives

**In:** one-to-one chats, voice notes, links, in-app audio calls; English speech, text and links; four warning
levels; the learning loop with rollback; masking of private values; a pilot with at least 20 consenting adults.
**Out:** Egyptian Arabic and Arabizi (an extension that starts only if O2–O4 are met), group chats, images, QR
codes, files and APKs, video, cloned-voice detection, monitoring other apps, a business API, link previews.
**Deferred:** hosting and server sizing (D-073). **Data:** free sources only (D-076).

| Objective (signed, Business Case p.4) | Measured by |
|---|---|
| O1 App and pilot: ≥ 20 consenting adults use chats, voice notes, links and calls with live warnings | Evaluation plan §3 (completion; comprehension and heeding reported) |
| O2 Our model beats simple baselines by ≥ 10 macro-F1 points on the locked English test | §4: per-event macro-F1 for actual requests; baselines B1–B3; T1 (dev in week 9) |
| O3 WARN precision ≥ 0.90 and ≤ 1 false WARN per user-month | §5: false-WARN rate on ≥ 3,335 normal conversations; T2 (100 conversations a month, 1:100 scams) |
| O4 ≥ 80 % warned before the person acts; recall ≥ 0.70 on held-out families | §6: acted scams with a sandbox action moment; ROMANCE (real) and MARKETPLACE_SHOPPING (acted) never trained on (evaluation plan v0.1); Guardian 3/3 |
| O5 WER ≤ 15 % on voice notes and calls; call warning ≤ 3 s | §7: ≥ 2,600 reference words per channel through the app; delay p50/p90 and level reached |
| O6 100 % of codes, cards, PINs and IDs masked before storage | §8: injection test, 1,000 values per type, zero found |

## 2. Rules every part follows

1. **Facts, not verdicts.** Modules write facts onto the card; only EDRAK-S1 and the policy decide (D-055).
2. **Danger needs a real, pending request.** Tactics describe how someone pushes; urgency alone never warns.
3. **Templates, not language models, write what the user sees.**
4. **Automation may raise caution, not lower it, inside a live conversation.** Changes that lower caution
   (recalibration, demotion, hard negatives, rollback) happen only between releases, through the Guardian's checks
   (A7.12).
5. **Reputation services are run-time facts, never training labels.**
6. **The guard set is not the locked test; the locked test is opened once.**
7. **Every claim names its test, its data and its interval;** no "first" without the novelty search.
8. **The golden conversations** are run through this design after every change (`../tools/edrak_floor.py`).
9. **Free data only** (D-076); the plan never depends on a permission request being granted (D-046).
10. **The floor works first.** A stretch replaces a floor only after it beats the floor on the dev split.

### 2.1 Threat model (A0.12)

| | Version 1 |
|---|---|
| **Attacker** | An EDRAK user with any number of accounts, who can write or say anything, send links, choose any display name, and repeat attempts |
| **Defended** | Never-legit requests WARN whatever the wording (rule pack P4); warnings are shown only to the protected person (an attacker with a second account of their own can still probe them, which the pass-two red team tests); a brand in the display name of an unverified account is flagged; a new account using a saved contact's name gets a CAUTION; nothing in a message is ever treated as an instruction (`trust = UNTRUSTED`); private values are masked before any storage |
| **Not defended (stated limits)** | Cloned voices; images and files; scams that never ask for one of the nine actions; a move to another app before the ask (CAUTION only); a hijacked long-history contact asking for ordinary money (capped at CAUTION); text crafted against the model (pass two red team, ideally with Cyshield) |

## 3. How the parts talk (end to end)

```
LIVE PATH (per event, per protected viewer)                                            BACKGROUND
 phone ──I1 event──► capture ──► speech (listener per speaker) ──┐            feedback (I8) ──► learning loop ──► memory
                              ──► URL (passive facts) ───────────┼─► card builder ──I5 card──► EDRAK-S1 ──I6──► request tracker ──► policy P1–P24 ──I7 decision──► phone
                              ──► masking, language, contact ────┘      ▲ revisions (late lookups)                                   │
 OFFLINE   labelled data (I10) ──► training on Kaggle ──► release (I9) ──► Guardian (compare, roll back)       evaluation (I11) ──► O1–O6
```

| ID | Handoff | Contract (v1) | State |
|---|---|---|---|
| I1 | Event: ids, order, time, both parties, channel, raw payload in memory | `event` | Defined |
| I2 | Words with timing and confidence | `card.speech` | Defined (floor confidence = recogniser's own; reviewer is a stretch) |
| I3 | Link facts: several links, lookups, risk, never fetched | `card.links` | Defined |
| I4 | Masked text, masks, language, contact facts, deterministic checks | `card.text`, `card.masks`, `card.contact`, `card.checks` | Defined |
| I5 | The Observation Card, one per event and per viewer, with revisions | `card` | Defined |
| I6 | Asks (per action and object), non-actual mentions, status updates, tactics, marketing | `s1_output` (v2) | Defined |
| I6b | Request slots kept by the tracker | `slot` | Defined |
| I7 | Level, checked flag, shown requests, reason and help templates, alert flags, rules fired | `decision` | Defined |
| I8 | Feedback, quarantined (incl. "I already did it") | `feedback` | Defined |
| I9 | A release of everything that changes together, with the Guardian's verdict | `release` | Defined |
| I10 | Labelled conversations | `labelled_conversation` + label guide | Defined |
| I11 | Measurable objectives | evaluation plan v0 | Defined, waiting for approval |

**Three rules for the timeline (A5.3, A5.4, A0.7):** a conversation is one pair of accounts, across chat and calls;
cards are processed in arrival order and never re-ordered (a chat message sent during a call is simply the next
card); each party gets its own copy of every card, its own state and its own warnings, and never sees the other's.
A module that learns something late (a domain age, a reviewer's words) issues a **revision** of the card; the model
re-reads it; the level may rise; a warning already shown stays in the history.

## 4. The sections

Owners follow the course plan (M2 §3.7); owners marked *(proposed)* fill parts that had none (A15.5).

### A0. Problem contract and labels (Omar)
- **Floor:** the label guide v0 (L0–L10: stances, status with evidence for "done", object types, links, re-asks,
  means, tactics, conversation labels and 13 families); the danger rule written as the policy rules P1–P24 (§5); a
  universal rule pack as the only knowledge in version 1 (P4); the threat model (§2.1).
- **Stretch:** five stances and object types trained and scored; auxiliary tactics from teachers; an Egyptian
  country pack with the Arabic extension.
- **Fall-back:** after the labelling trial: stance in three groups (κ < 0.6), stance teacher-only (κ < 0.5); tactic
  merges (κ < 0.6); redesign of the request schema if the actual-request κ < 0.7.
- **Closes on paper:** A0.1, A0.2, A0.3, A0.6, A0.7, A0.8, A0.9, A0.10, A0.11, A0.12, A0.13, A0.14.

### A1. App and capture (Farida)
- **Floor:** a native Android app (Kotlin, Jetpack Compose). One-to-one chat (links shown as plain text, never
  previewed), voice notes, in-app audio calls through a self-hosted LiveKit server, integrated with Android's
  Core-Telecom as a calling app. The protection notice is shown to both parties when a call starts. Warnings: a quiet
  banner for CAUTION; a card with sound and vibration for WARN and HELP NOW; during calls a full-screen card with
  "End call" and "Call the official number" (full-screen intent, allowed for calling apps after the Play
  declaration). Buttons on every warning: dismiss, report a missed scam, mark a false alarm, **"I already did it"**,
  block. Accounts: email or Google sign-in with an invite code for the pilot (no paid SMS). Contacts are saved inside
  EDRAK; `history_days` counts from the first message; `verified_business` is an admin flag the team sets for pilot
  business accounts. Pilot builds have sandbox actions (a test payment and a code field) that record the action
  moment for O4.
- **Stretch:** link previews through the isolated fetcher (A3); phone-number identity; a production release.
- **Fall-back:** if full-screen cards are refused, a heads-up notification with sound plus an in-call banner. If live
  call warnings miss their budget: per-segment warnings, then after-call warnings (the Business Case drop order).
- **Closes on paper:** A1.1, A1.2, A1.3, A1.4, A1.5, A1.6 (H2, D-075).

### A2. Speech module (Ahmed)
- **Floor:** a listener (LiveKit Agents) joins a call once both parties have accepted its protection notice and
  subscribes to each speaker's audio track separately. Silero VAD ends a segment at a pause of 0.5 s, and a segment
  is never longer than 30 s. While the speaker keeps talking, the growing segment is read again from its start every
  2 s, and a word is passed on as provisional text when two readings in a row agree on it and on every word before it
  (LocalAgreement-2; D-095, §9.1). There is no fixed cut every 4 s any more: on our calls it wrote 17.65 % of the words
  wrong against 10.96 % for pauses only (M04, D-094; `../speech_tests/README.md`, A02). A length-following
  recogniser (Parakeet-TDT-0.6B v2 or Moonshine v2 streaming, chosen by a bake-off on our clips plus silence and
  noise; H5) writes words with times and confidence. Voice notes go through the same
  recogniser. Spoken digits are normalised before masking. Guard against invented text: the VAD gate and dropping
  segments with too little speech (G10, §9.1). The model reads each segment with the open requests and the segment
  before it, so a request split over two segments is still read (A2.10). Training uses speech-like copies of its text
  (A2.9, §9.1). Words below the confidence cut-off cap a request at CAUTION (P20). No tone features; no cloned-voice
  detection (D-074).
- **Stretch:** Whisper turbo as a background reviewer that revises the card and gives two-recogniser confidence.
  (Partial transcripts were a stretch; since D-095 the floor has them as the provisional text of the growing segment.)
- **Fall-back:** a recogniser that misses WER 15 % on the dev clips is replaced by the next in the bake-off; a missed
  3-s budget moves call warnings to per-segment, then after-call.
- **Closes on paper:** A2.1, A2.4, A2.5 (P18), A2.8, A2.9, A2.10, A2.11, A2.12, A2.15, A2.16; A2.6 once the bake-off
  fits the cut-off; A2.2, A2.7 and A2.14 are superseded; A2.13 partly (robocall audio and acted calls; stated limit
  A10.16). **Deferred:** A2.3 (server, D-073).

### A3. URL module (Malak)
- **Floor:** passive checks only, and never a fetch (P17). Parsing gives the host, the registered domain (by an
  offline copy of the Public Suffix List, so `bank.com.eg` is not cut to `com.eg`) and whether the URL carries a
  token. A lexical model trained on PhiUSIIL gives `lexical_risk`. A lookalike check compares the host, and on shared
  hosts (`sites.google.com`, `*.vercel.app` and the like) the first part of the path, with the protected brand list
  (edit distance, homoglyphs, brand name plus extra words). Domain age (RDAP, which receives only the domain) and
  reputation (the Google Safe Browsing **Update API**: a local list of hash prefixes, so at most a hash prefix of the
  URL without its query string leaves the server) arrive later as card revisions and may raise the level. The link
  risk follows P2: shorteners and shared hosts are at least medium, and a protected brand on a shared host is high.
- **Stretch:** an isolated fetcher for the final address and the brand on the page: its own container and network
  exit, GET only, no cookies, at most 3 redirects, 5-s timeout, never for tokened links or verified senders' links,
  page content never stored.
- **Fall-back:** lookups unavailable → lexical and lookalike facts only (`lookups: failed`); lookalike-WARN precision
  below 0.99 on the URL test → the single-fact WARN becomes a CAUTION.
- **Handover:** Safe Browsing is free for non-commercial use; the sponsor plugs in a commercial reputation feed at
  run time (rule 5: run-time facts, never labels), so the model itself is unaffected.
- **Closes on paper:** A3.3 (the fetch boundary), A3.4, A3.5, A3.6, A3.7, A3.12 (shared hosts and shorteners); A3.11
  is a stated limit. **Measured in pass two:** the lookalike precision on PhiUSIIL plus generated lookalikes of the
  protected list, and the pilot's protected list itself (owner: Malak).

### A4. Text preparation, masking, contact facts (Malak; contact facts Farida *(proposed)*)
- **Floor:** English masking rules (patterns with cue words, check digits for cards, formats for codes, PINs,
  passwords after cue words, access IDs, national IDs, IBANs, phone numbers, emails), applied to typed text,
  recognised words, link query strings and every evidence field, before anything is stored; placeholders
  `<TYPE_n>`. A language tag (an open language-ID model) gives en, mixed or other (P15). Contact facts come from the
  app (A1). The builder makes only checks that need no meaning (`brand_vs_link`, display-name brand claim, saved-
  contact name match); checks that need meaning run after the model, in the policy (break X4).
- **Stretch:** the Arabic masking pack. (Values split across speech segments are in the floor: provisional masks, §9.2.)
- **Fall-back:** a type that leaks in the injection test is blocked: the card keeps only placeholders for that
  field until the rule is fixed.
- **Closes on paper:** A4.1, A4.2 (the test, evaluation plan §8), A4.3 (§6, storage), A4.4, A4.8, A4.9, A4.10.

### A5. Observation Card (Omar)
- **Floor:** the `card` contract: per-viewer copies, revisions with `available_at`, one timeline per pair of
  accounts, typed blocks with states, provenance, `trust = UNTRUSTED`. Facts are typed fields; there are no
  free-text findings.
- **Stretch:** none; the route R3 of v2.2 (card facts as model input) is dropped from version 1 (sweeps closure, A5.2).
- **Fall-back:** none needed; any change bumps the contract version and lists its consumers.
- **Closes on paper:** A5.1, A5.2, A5.3, A5.4 and the rest of A5.

### A6. Core model EDRAK-S1 (Malak since 18 Dec 2026, D-096; before that Omar)
- **Floor (S0):** a small encoder fine-tuned on Kaggle (fp16 on a T4) and served as ONNX int8 on a CPU. **Default:
  Ettin-encoder-68m** (MIT, English; 33 ms median, 44 ms p90 per card on two laptop threads with the real model in ONNX
  int8 (M-2, 2026-12-05); GLUE 87.2, above mmBERT-base's 86.3).
  The encoder is chosen by a bake-off in GP2 week 5 (D-080, [`../stages/EDRAK_ENCODER_CHOICE.md`](../stages/EDRAK_ENCODER_CHOICE.md)):
  Ettin-68m and its same-speed multilingual twin mmBERT-small, and the base class (Ettin-150m, mmBERT-base,
  UltraBERT-150M if it exports) only if it passes the speed gate (p90 ≤ 50 ms on two laptop threads, or ≤ 100 ms
  on the real server). Highest dev macro-F1 wins; a multilingual twin within 1.0 point wins the tie, because it
  keeps the move to other languages free. The input is at most 128 tokens (NFR-02, envelope §4.1):
  a short summary of the open requests ("[open] send money · share a code"), the previous event, and the current
  event with speaker tags. The request tracker holds the rest of the conversation, so the model needs no long context.
  Heads (contracts v1.2): **asks**, one binary output per action and object type, so two asks of the same action (a
  code and a card) or an advice line next to a real ask can both be represented; **non-actual mentions**, per action
  and stance group (quoted, negated, hypothetical, advice); **updates**, per action (done, dropped or nothing), read
  against the open-request summary; the six tactics; marketing. Output: `s1_output`. The **request tracker** is code
  (P12, P19, §9.5).
- **Stretch (S1–S4, each must beat S0 on dev):** a longer context through a conversation state over turn vectors
  (C2); read-once-ask-many (C1); learned linking of updates to requests (C4); pattern memory (C5, also the loop's
  stretch); the confidence gate (C3).
- **Fall-back:** ship S0 when a step does not beat it; Ettin-32m (11–18 ms, GLUE 83.5) if even the small class
  misses 100 ms per card on the real server. **Another language later:** switch to the mmBERT model of the chosen
  class and retrain; contracts, policy and tracker do not change (D-080 §2.6).
- **Closes on paper:** A6.1, A6.5, A6.6, A6.7, A6.14, A6.15 (§9.8). **Re-scoped to the stretch (pass two, sweep 5):**
  A6.3, A6.4, A6.8, A6.9 and A6.12; the floor does not need them. **Deferred:** A6.13.

### A7. Warning policy (Omar)
- **Floor:** the rules P1–P24 (§5, completed in §9.6) as code (`tools/edrak_floor.py` is the reference); fixed thresholds (a mention
  counts at probability ≥ 0.5; tuned on dev); reasons and help from templates; help steps that hold in any country
  (call the bank or wallet on its official number, block the card, uninstall the remote app, keep the chat as
  evidence); the alarm budget measured as in the evaluation plan §5.
- **Stretch:** adaptive (conformal) thresholds updated from trusted labels (A7.4); an Egyptian help pack; a graded
  concern score.
- **Fall-back, in order, if O3 fails on dev:** raise thresholds; demote the single-fact link WARN to CAUTION; keep
  WARN only for never-legit requests and high-risk links.
- **Closes on paper:** A7.1, A7.2, A7.3, A7.5, A7.6, A7.7, A7.12.

### A8. Learning loop (Malak)
- **Floor (H6):** a time-ordered replay of a family held out from training (INVESTMENT_CRYPTO, acted). The unknown
  pool takes conversations with a "report missed scam" or a doubtful model output. Masked texts are grouped by an
  open sentence-embedding model, offline. A team member writes the pattern card (typed fields), and two members
  confirm it (the human jury). Confirmed examples enter a nearest-neighbour memory; a match turns a pending actual
  request into a WARN. The Guardian checks the release, and nothing is retrained. Measured after 1, 3, 5 and 10
  confirmed examples, with a rollback test.
- **Stretch:** language-model pattern cards and jurors, run offline (Kaggle or a laptop, never the server);
  retraining with replay.
- **Fall-back:** memory that hurts the normal canary is switched off (a release without it).
- **Closes on paper:** A8.1–A8.7.

### A9. Guardian (Malak)
- **Floor:** a release (I9) bundles model and tokenizer, thresholds, rule pack, memory snapshot, recogniser, masking
  rules and lexical URL model. Before activation it must pass five checks: no golden expectation that passed in the
  parent fails; guard-set macro-F1 is not below the parent's by more than 2 points; guard-set conversation WARN recall
  is not below the **anchor release** (the first accepted release) by more than 2 points, nor below the parent's by
  more than 1, so small losses cannot add up; the normal canary's false-WARN rate is within the parent's interval;
  p90 latency is within budget. A rollback restores the whole bundle. The fault-injection test has three faults
  (evaluation plan §6). The guard set is 20 % of each split source; held-out family sources have none (§9.7).
- **Stretch:** drift monitors, shadow mode, RONI.
- **Closes on paper:** A9.1, A9.2, A9.3, A9.4; A9.5 waits for hosting.

### A10. Data (Malak, Ahmed)
- **Floor:** the evaluated model trains only on sources that allow a model to be handed to the sponsor: SEConvo
  (CC BY 4.0), MentalManip (CC BY-SA 4.0), the NatCS training split (Apache-2.0), the SGD, ABCD and MultiWOZ training
  splits, and synthetic conversations generated by open models on Kaggle (training only; never ROMANCE,
  MARKETPLACE_SHOPPING or INVESTMENT_CRYPTO, the held-out families). SCAMBENCH (CC BY-NC 4.0) is used only in a
  research ablation on dev, never in the evaluated or handed-over model. Teachers pre-label, and people check a
  sample. Testing uses the free real sets and acted conversations (evaluation plan §2). Every source has a data card
  (licence, attribution, use) and an entry in the source manifest (§9.8).
- **Changed on 19 December 2026 (D-109, the team lead):** the company only guides the project, so the research model may also
  train on research-only sources (SCAMBENCH, MT-PhishingBench). These rows carry `handover` = `no`. A model that goes into a
  product is trained again without them. What trains, what sets the alarm line and what tests is fixed in
  [`../corpora/TEXT_DATA_FREEZE_2026-12-19.md`](../corpora/TEXT_DATA_FREEZE_2026-12-19.md).
- **Stretch:** ScamBait, ConScamBench, the X003 subset and the full PsyScam set, if their owners say yes (R1–R5).
- **Fall-back:** if labelling hours run short, cut CallCenterEN turn labels first (O3 needs only WARN reviews), then
  robocalls down to 200.
- **Closes on paper:** A10.1, A10.2, A10.4, A10.5, A10.6 (until D-109 the evaluated model was the handover model; now a
  product model is trained again without the research-only rows), A10.9.
  **Partly, for pass two (sweep 1):** A10.7, A10.8, A10.10, A10.11, and A10.15 (the hours need the team lead's
  approval). **Stated limits:** A10.3 (real scam conversations are for testing; H3), A10.13, A10.16.
- **Downloaded (2026-12-04):** all 13 free sources are downloaded and converted to the event contract (4.5 M events,
  all valid): [`../data/MANIFEST.md`](../data/MANIFEST.md), one data card each, and the leakage audit
  [`../data/AUDIT.md`](../data/AUDIT.md). The download corrected these facts:
  - **MentalManip:** its README carries both CC BY-NC 4.0 and CC BY-SA 4.0, and its text says NonCommercial. Until
    the authors confirm, it is treated as NC: dev and ablation only, never in the handed-over model.
  - **NatCS:** the data is CDLA-Permissive-2.0 (the code is Apache-2.0), with 3,948 dialogues. There is no training
    split: the insurance domain trains, and banking and finance test.
  - **CallCenterEN:** 90,871 unique calls after removing repeats, with no speaker labels and no redistribution.
  - DailyDialog's test split was added to the normal pool, for testing only.

  Before training:
  - remove from the training side the test duplicates the audit lists (MultiWOZ, and robocalls matching SCAMBENCH);
  - split the robocalls by their 170 script clusters.

### A11. Training and compute (Omar)
- **Floor:** Kaggle T4 ×2 in fp16 (no bf16 or FlashAttention-2); one notebook per job that saves and resumes; four
  accounts, one per member, running different experiments in parallel through a shared GitHub queue; ONNX int8
  export for CPU. Budget: envelope §6.
- **Owed:** the T4 probe (M-1) before GP2.

### A12. Evaluation (Ahmed)
- **Floor:** the evaluation plan v0 (contract I11). **Closes on paper:** A12.1–A12.8, subject to the target
  clarifications T1–T5.

### A13. Run time and deployment (Farida): deferred (D-073)
- **Proof of concept (10 Dec):** one backend service (Python, FastAPI and WebSocket), the LiveKit server and the
  listener worker (Docker), PostgreSQL, the model as ONNX on CPU, all on one team machine. Sizing and location come
  later.
- **Proof of concept built (4 Dec, `../poc/`):** FastAPI and WebSocket server with the real card builder, masking,
  tracker and policy; two phones in a web page; a stand-in keyword model with the real output contract (it becomes
  baseline B1); SQLite with the design's tables (masked only). Checks: golden replay 113/113 (v0.5), live scripts, storage
  audit, a real two-phone WebSocket run (warning in about 10 ms on the laptop). Not yet in it: LiveKit, the
  recogniser, the trained model, lookups, the loop and the Guardian.

### A14. Privacy, security, legal (Malak)
- **Floor:** masking before any analysis store; raw call audio is processed in memory and never stored; messages and
  voice notes wait raw in the delivery queue only until delivered (§6, §9.4); outside lookups receive only a domain
  (RDAP) or a hash prefix of a URL without its query string (Safe Browsing Update API), never message text; the
  consent text lists them; the listener starts only after both parties accept the call's protection notice (§9.4);
  pilot rules D-066 and D-069; the source manifest (§9.8); the threat model (§2.1). **Deferred:** where raw data is
  processed (H1).

### A15. Synchronization (Omar)
- **Floor:** this file, the three contracts, the decision log, the golden fixtures v0.4, and three checkers run after
  every change (`golden_check.py`, `edrak_floor.py`, `floor_mutations.py`). The schedule is in §9.10 and the
  evaluation plan §11.

## 5. The floor policy (P1–P24) and the request tracker

Reference code: `../tools/edrak_floor.py`. Every rule has a golden conversation that fails if the rule is removed:
`../tools/floor_mutations.py` switches off 34 rules or parts of rules, one at a time, and the golden set catches all 34
(system check §2). P11 (the highest level shows), P17 (never fetch, a schema constraint), P18 (a measurement
definition), P19 (14-day expiry) and P22 (the loop's memory, empty in the golden run) are structural or measured
elsewhere.

**Order of evaluation, per request (the reference follows it):** (1) no risk: in-person cash (P8); (2) never-legit
(P4): WARN, whoever the sender; (3) exemptions: a verified sender with no outside link (P6), marketing with low-risk
links (P7); (4) other WARN reasons: pressure next to the ask, an unverified organisation claim or a high-risk link
(P5), a high-risk shared link (P2), a memory match (P22); (5) CAUTION reasons: a medium-risk shared link (P2), a
precursor from a new contact (P16), a calm risky ask from a new contact (P23); (6) caps on a WARN: a known contact (P9,
never for P4 or a high-risk link), then unclear words (P20, for P4 too, because the words themselves are uncertain);
(7) a pending request never loses level; done and withdrawn requests follow P10. **Per conversation:** the CAUTION
signals P13, P14 and P15, and HELP NOW from handed-over secrets (P21); their display ends after 48 h (P24). **The level
shown** is the highest of all (P11).

| Rule | What it says | Golden test |
|---|---|---|
| P1 | Action classes: **risky** (money, secrets, access, security settings, verification, forwarding money, sending ID or photos, installing an app), **precursor** (moving to another app: CAUTION at most), **link** (risk from the link), **none** (in-person cash, P8) | G19 #1, G14 #3 |
| P2 | Link risk: **high** = on a reputation list, a lookalike of a protected brand younger than 30 days, or a protected brand on a shared host; **medium** = any other lookalike, a domain younger than 30 days, a URL shortener or a shared host; **low** otherwise. A shared link: high → WARN, medium → CAUTION | G08 #1, G14 #5, G25 #1 |
| P3 | Pressure = a push tactic (urgency, fear, easy money, secrecy, "don't check") in the asking message or in the other party's messages just before it, since the protected person last wrote; once seen, a request keeps it. Authority alone is not pressure | G21 #2, G15 #4 |
| P4 | Never-legit requests WARN, are never exempted (P6, P7) and never capped by the contact (P9): a code, PIN, password, login or access ID sent to you; full card details asked inside the conversation (not on a payment page); remote access; receiving money to pass on; skipping a check; switching off a security setting | G17 #1, G24 #1, G22 #3, G09 #2 |
| P5 | The danger rule: a risky, pending ask from the other party + pressure (P3), an unverified organisation claim from a new contact, or a high-risk link → WARN | G11 #2, G23 #1 |
| P6 | A verified business asking with no link outside its official domains is exempt (not from P4) | G12 #1, G03 #3 |
| P7 | A marketing message with low-risk links does not make a request risky (not for P4) | G13, G24 #1 |
| P8 | Cash handed over in person (means IN_PERSON) is outside the danger rule | G16 #1 |
| P9 | A known contact (saved, or with at least 365 days of history) is capped at CAUTION, except for P4 or a high-risk link | G18 #1, G04 #3 |
| P10 | A done request shows HELP NOW if it reached WARN, a CAUTION if it reached CAUTION, else nothing; a request its asker withdraws after a WARN stays a CAUTION; "done" may follow a withdrawal | G06 #3, G18 #3, G04 #4, G25 #2–3 |
| P11 | The level shown is the highest over all requests and signals; every active request stays listed | G06 #3, G09 #4 |
| P12 | A re-ask is the same request ("asked again"). Sound and vibration only when the level rises to WARN or above, when a new request reaches WARN, or at the first card of a call that starts while a WARN stands (with the full-screen card) | G01 #5, G02 #10, G23 #2 |
| P13 | Early tip: an authority claim plus a push tactic from a new, unverified contact → one CAUTION per conversation, in chat and calls | G01 #1, G02 #4, G09 #1 |
| P14 | A new account using a saved contact's full name → one CAUTION | G11 #1 |
| P15 | A message in a language version 1 cannot read: from a new or unverified contact → one CAUTION; from others → a "not checked" mark; mixed text is read and also gets the CAUTION | G07 |
| P16 | A new contact's request to move to another app → CAUTION while pending | G14 #3, G19 #1 |
| P17 | Links are never fetched or previewed in version 1 | G04 #1, G08 #1 |
| P18 | The call clock runs from the caller's last asking word (as timed by the listener) to the moment the warning appears on U's phone (the `displayed` time stamp: the full-screen card on a locked screen, the in-call banner otherwise); the end-of-speech wait and the 4-s cut count inside the budget | G02 #7, G20 #3 |
| P19 | Requests stay up to 90 days as masked summaries; a request with no new ask for 14 days is dropped | not yet in a fixture |
| P20 | A request heard below the confidence cut-off (0.60 until the bake-off fits it) is capped at CAUTION until asked again clearly; this caps P4 too, because the words themselves are uncertain | G20 #2 |
| P21 | Secrets the protected person types or says (code, PIN, password, card, access ID, ID number) while the conversation is at CAUTION or above → HELP NOW, unless the model reads them as quoted, negated, hypothetical or advice | G19 #4, G18 #4, G01 #7 |
| P22 | Memory match (the loop's floor): a pending ask similar (cosine at least 0.80) to a confirmed pattern example of the same action → WARN, capped like P5 | — (loop only; claim C9) |
| P23 | A calm risky ask from a new contact (no pressure, no claim, no risky link) → CAUTION ("check who they are first") | G22 #1 |
| P24 | HELP NOW, the CAUTION of a withdrawn request and the signals P13–P15 are shown for 48 h after their trigger; pending requests keep their level until done, withdrawn or expired (P19); the history keeps everything | G06 #4 |

**The request tracker** (§9.5): one request per action and object from the other party while pending; a re-ask
updates it; an update that does not say which request it concerns goes to the most recent ask message (all of its
requests); only the asker can withdraw a request.

## 6. Storage (database design v1, for the proof of concept)

| Store | Holds | Raw or masked | Kept |
|---|---|---|---|
| Delivery queue | messages and voice notes on their way to the other phone | raw, encrypted at rest | until delivered (at most 30 days if never delivered); history lives on the phones |
| `accounts`, `contacts` | account id, display name, saved contacts, first-message date, verified flag, official domains | no message content | while the account exists |
| `cards` | Observation Cards and their revisions (I5) | masked only | 90 days, deleted with the chat |
| `s1_outputs`, `slots`, `decisions` | model outputs, request slots, decisions and their rules (I6, I7) | masked only | 90 days; slot summaries per conversation |
| `feedback` | user reactions (I8), quarantined | ids only | 90 days |
| `releases` | release bundles and Guardian verdicts (I9) | no user data | the project's lifetime |
| `memory` | confirmed pattern examples (masked text and embeddings) | masked only | until the pattern is retired |
| Research store (separate, DR-04) | labelled public and acted data; pilot logs for O1 | public licences; pilot data masked | the project's lifetime |
| Raw call audio | none | processed in memory only | never stored (voice notes follow the delivery-queue row) |

## 7. Decisions of pass one

| ID | Decision | State |
|---|---|---|
| H1 | Where raw audio and text are processed | Deferred (D-073) |
| H2 | App technology and the call-audio path | **Adopted (D-075):** native Android; media server with a listener per speaker |
| H3 | The gold data | **Adopted (D-075):** real public data labelled by us as the test core, acted calls in the app, synthetic data for training only; sources fixed by D-076 |
| H4 | The label set | **Adopted (D-075):** request-first; written out as the label guide v0 |
| H5 | The recogniser | **Adopted (D-075):** length-following live model by bake-off; Whisper turbo reviewer as a stretch |
| H6 | The learning loop | **Adopted (D-075):** a measured core on a replay stream |
| — | Free data only; X003 replaced | **Adopted (D-076)** |
| — | Floor rules P1–P24, label rules L0–L10, target clarifications T1–T5 | **Proposed (D-077)**: waiting for the team lead (T1–T5 also for the supervisor) |
| — | This freeze (design v1.0) | **Proposed (D-078)**: waiting for sign-off |
| — | The S0 encoder | **Adopted (D-080):** default Ettin-encoder-68m; bake-off with mmBERT-small and, if fast enough, the base class |

## 8. Stated limits of version 1

- No free real two-party scam phone calls in the tests (A10.16): calls are tested on real one-sided robocalls and on
  calls acted from real scripts.
- English only; other languages get a CAUTION or a "not checked" mark (P15).
- No link previews or fetching (P17); no images, files, video, tone or cloned-voice detection.
- `verified_business` is a manual admin flag for pilot accounts, not a verification programme.
- Help steps are generic; country-specific numbers come with the Egyptian pack.
- The families held out for O4 and the loop (ROMANCE, MARKETPLACE_SHOPPING, INVESTMENT_CRYPTO) are missing from
  the evaluated model by design; a release model for the pilot may add them after the evaluation, and claims name
  which model was measured.
- A calm money request in a long relationship (after 30 days, as in romance scams) gets no warning unless it comes
  with pressure, a risky link or a never-legit request; the ROMANCE recall (O4b) measures how often that happens.
- An attacker with a second account can probe which messages trigger warnings (§2.1).
- Social-media handles and crypto addresses are not extracted (A3.10); phone numbers and e-mails are, and are masked.
- Real legitimate chats under pressure are not in the tests (A7.8, A10.13); real legitimate calls stand in.
- Public test data has no contact facts; contact settings are assumed per source and reported both ways.
- The defaults of P2 (30 days), P9 (365 days), P20 (0.60) and P24 (48 hours) are set by judgement and tuned on dev.
- Server sizing, hosting location and the raw-data location are deferred (D-073).

## 9. Detail rules for the floor (pass one, after the register recount)

The row-by-row recount (system check §6) found sections that named a gap as closed without a concrete rule. These
rules close them.

### 9.1 Calls, events and voice notes (A1.2, A1.5, A2.4, A2.6, A2.9, A2.10, A2.12, A2.15, A2.16)
- **Audio path.** The LiveKit server forwards each participant's Opus track. The listener joins a call as a hidden
  participant once both parties have accepted its protection notice, subscribes to both tracks and decodes each to 16 kHz mono audio in memory, with one VAD per
  track. End-to-end encryption is off for in-app calls (the listener must decode); the protection notice tells both
  parties that the call is checked (SEC-03). Raw audio is never written to disk.
- **Reconnect.** If the listener drops, the call goes on; the listener rejoins and continues with new audio, without
  backfill, and a segment cut by the drop is discarded. After 10 s without the listener, U's phone shows "this call
  is not being checked" (decision `checked: false`); the current level stays.
- **Events.** The server gives every event its id and `seq` on receipt (rising within a conversation). The phone sends
  a client id with each message (`client_id`, I1) and retries until it is acknowledged; the server drops duplicates by
  that id. A delivery acknowledgment removes the message from the delivery queue. A phone that reconnects fetches
  missed events by `seq`. Acknowledgments are transport messages, outside the contracts. The phone reports when a
  warning appears (`feedback` kind `displayed`), which times P18 and NFR-01.
- **Finality (D-095).** A segment has two kinds of text. **Provisional text:** the words that two readings of the
  growing segment in a row agree on (read every 2 s, see the next item); on our tuning calls 1.0 % of them differed
  from the final text, which then replaces them on the card. **Final text:** the reading when VAD closes the
  segment (a pause of 0.5 s, or 30 s). Provisional words may raise a level; only the final text may close a request.
  Only a later card revision (the reviewer, a stretch) changes final words.
- **Confidence and P20.** A word's confidence is the recogniser's own score; a segment's is the mean over its words.
  P20 uses 0.60 until the bake-off fits the cut-off (the confidence below which the word error rate exceeds 30 %); the
  fitted value then goes into the release's thresholds. A segment without word scores is treated as clear.
- **Continuous speech (A2.4, A13.8; D-095, adopted by the team lead on 22 Dec 2026).** The call budget (envelope §6)
  assumes the caller pauses after the ask. If the caller keeps talking, the segment is not cut: the growing segment
  is read again from its start every 2 s, and a word is passed on when two readings in a row agree on it and on every
  word before it (LocalAgreement-2, Liu et al. 2020; Machacek et al. 2023). The line of the speech test for this wait
  is **9 of 10 words within 5 s** (it was 4 s before the run; the change is said openly in the report). Measured in
  A02 step 4 (14 tuning calls played as if live, M04 on a T4): 9 of 10 words after 4.2 s, against 3.4 s for the old
  cut every 4 s and 13.3 s for pauses alone, with the same 10.96 % wrong words as pauses alone; the GPU is busy about
  7 % with two speakers. These waits hold only the cut and the reading, not the network, the text model or the
  rules. Calculated for the team's laptop (RTX 2050): 4.9 s, busy 25 % with two speakers; one extra reading took
  0.27 s there. This wait counts against the 3 s of O5 and P18, which stay as they are; the evaluation
  reports both cases (the caller pauses, the caller keeps talking) with the level reached (AC-05). Not measured yet:
  a real call over the network, the text model on the same GPU, and how a warning behaves when provisional text
  changes.
- **Speech in training (A2.9).** About 10 % of the training text is turned into speech by an open text-to-speech
  model and recognised again by the chosen recogniser (on Kaggle), so the model meets real recogniser errors; the
  rest gets speech-like formatting (lowercase, no punctuation, numbers as words).
- **Split asks (A2.10).** A request split over two segments is read on the second card, which carries the first as
  context; the mention belongs to the card where the model first reports it.
- **Voice notes (A2.12).** The app records notes of up to 5 minutes. The speech module cuts every note at pauses into
  segments of at most 30 s (8 s before D-095: 9.51 % wrong words at 8 s, 8.88 % at 30 s); a note is not live, so it
  has no re-reading; each segment is a card carrying the note's `note_id` and its `part` number.
- **Invented text (A2.15).** A segment is dropped when VAD finds speech in less than 30 % of it, or when the
  recogniser's no-speech probability is above 0.6. Bake-off pass line: at most one invented word per 10 minutes of
  noise-only audio.
- **Word times (A2.16)** feed the call clock (P18) and point the reason at the words that asked; the model does not
  use them.

### 9.2 Masking (A4.1, A4.4, A4.11)
Before matching: spoken digits become digits ("four five six" → 456, "double five" → 55, "oh" inside a run of digits
→ 0), Arabic-Indic digits become ASCII digits, and unusual spaces become plain spaces. Then, most specific first:

| Type | Rule |
|---|---|
| CARD | 13–19 digits, spaces or dashes allowed, passing the Luhn check |
| IBAN | two letters, two check digits and 11–30 letters or digits, passing the mod-97 check |
| NATIONAL_ID | 14 digits starting with 2 or 3 (the Egyptian national ID), or 6–20 letters and digits within 4 words after "ID", "national ID" or "passport" |
| PHONE | a number that libphonenumber (Apache-2.0) accepts as valid for Egypt or in international form |
| ACCESS_ID | 9–10 digits, grouped or not, within 6 words of "ID", "AnyDesk", "TeamViewer", "access" or "remote" |
| OTP | 4–8 digits within 6 words of "code", "OTP", "one-time", "verification", "passcode" or "digits" |
| PIN | 4–6 digits within 4 words after "PIN" |
| PASSWORD | the token after "password", "passcode" or "pass" followed by "is", ":" or "=" |
| EMAIL | a standard e-mail address pattern |

Amounts with a currency, dates and times are never masked unless a secret cue word stands next to them (the
over-masking guard). **Bare replies:** a message that is only a number is masked as OTP, PIN or ACCESS_ID when the other
party's previous message carried that type's cue word, **or a request for that secret is still pending** in the tracker
(PIN and ACCESS_ID added in v1.0.3, pending requests in v1.0.4; both found with the proof of concept: a PIN reply,
and a code sent after an "are you there?", were stored raw). Function `cue_context` in the reference code. **Split values (A4.4):** a run of digits at the end of a segment, or a token after a secret cue word
("password is") at the end of a segment, is always stored masked, as `<PROVISIONAL_n>`; its last 12 characters stay in memory and are joined to the same speaker's next segment; if together they
make a secret, the earlier card is revised with the secret's type. No part of a split code is ever stored raw.
**ACCOUNT_LOGIN (A4.11)** is an object type, not a mask type: its secret part is masked as PASSWORD and its user name
as EMAIL or PHONE. Ordinary user names and personal names are not masked in version 1 (they are not in O6's list).

### 9.3 Contact facts and text form (A4.6, A4.7, A4.8, A4.9)
- **New contact:** an account that is not in the viewer's saved contacts and whose first message to the viewer is less
  than 30 days old. **Long-history contact:** first message at least 365 days ago. A hijacked
  long-history account is a stated limit (P9 caps it at CAUTION).
- Contact facts are not model inputs in the floor; only the policy reads them, so training needs no contact data.
- **Verified business:** set by the team only for accounts it controls in pilot scenarios, with their official
  domains; removed when the scenario ends.
- **Language tag (A4.6):** messages of fewer than three words are tagged `en` (too short to identify); a message of
  three words or more whose language confidence is below 0.7 is tagged `mixed`, so it is read and P15 applies to new
  contacts.
- **Casing and punctuation (A4.7):** the model gets recognised speech lowercased without punctuation, and typed text
  as written; training uses both forms.

### 9.4 Storage and access (A4.3, A4.5, A14.3, A14.4, A14.6)
- The delivery queue is read only by the delivery service; team members have no access to raw content, and any
  database administration is logged. Voice notes follow the same rule: raw in the queue until delivered, then deleted;
  the recogniser reads them in memory when they arrive.
- Logs, backups and research exports hold masked content only, with the retention of their source table (§6). The
  injection test (O6) scans them too. The listener writes no temporary audio files.
- Pilot: adults only (age confirmed at sign-up); consent on first launch; declining means not joining the pilot.
  Every call starts with the protection notice; a participant who declines it ends the call, so no call in the pilot
  is unchecked; a reconnect shows the notice again. Withdrawal deletes, within 7 days, the account and its cards,
  slots, decisions, feedback, memory entries built from its conversations, research copies and exports; backups
  expire within 30 days; the phone's history goes with the app. Participants use fictional details, and the pilot
  build cannot forward voice notes, so no outsider's voice enters the pilot.

### 9.5 The request tracker (A6.5)
An update that the model ties to an action goes to the most recent pending request of that action and object from the
other party (for "done", also a withdrawn one: the person may have acted before the withdrawal). An update it cannot
tie to one action (no action above 0.5, as in "Done.") goes to the most recent ask message, to all of the requests in
it; this is the same tie rule as the label guide's (L2). The model reports such an update with `action: null` (I6).
Only the asker can withdraw a request. Requests from the viewer to the other party are tracked only in the other
party's copy.

### 9.6 The policy, completed (A7.1, A7.7, A7.9, A7.12, P2, P22)
- **Hold-down:** a pending request never loses level; the level falls only when its requests are done (HELP NOW for
  48 h, P24), withdrawn by the asker (a CAUTION for 48 h after a WARN, P10) or expired (P19). Dismissing hides the
  card on the phone and changes nothing else. Sound, vibration and, during a call, the full-screen card come as in P12;
  a re-ask sounds only when it raises the level (a clear re-ask after unclear words, G20). During a call the phone also plays a short tone in the earpiece and keeps a banner over the
  call screen, because Android shows full-screen cards only on a locked screen.
- **Lowering inside a live conversation (A7.12)** happens only through the conversation's own facts: a request
  dropped or expired, a done request becoming HELP NOW. Automation never lowers a live level; recalibration, demotion
  and rollback act between releases, through the Guardian.
- **HELP NOW steps by object** (generic; the country pack adds phone numbers):

| Object | Steps |
|---|---|
| ACCESS_ID, REMOTE_ACCESS, APP | Turn off the internet on this phone, uninstall the app they asked for, then call your bank from another phone |
| OTP, PIN, PASSWORD, ACCOUNT_LOGIN | Call your bank or the app's official number (on your card or the official website) now; change your password; sign out of other devices |
| CARD | Call your bank now to block the card and check recent payments |
| MONEY, sent (TRANSFER_VALUE) | Call your bank or wallet provider now to stop or dispute the transfer; keep the chat; report the account |
| MONEY, received for someone (RECEIVE_OR_FORWARD_FUNDS) | Do not forward anything; tell your wallet provider |
| NATIONAL_ID, PHOTOS | Watch for accounts, SIM cards or loans in your name; tell your bank; report misuse to the police |
| SETTING | Switch the setting back on, then call your bank |
| VERIFICATION | Call the organisation on its official number before anything else |
| any other object | Call the organisation on its official number; keep the chat; report the account |

  When several objects are done, the card shows the first two in the order of this table.
- **CAUTION budget (A7.9):** if dev shows more than 0.04 false CAUTIONs per normal conversation (about one per user
  per week), switch off in this order: P16, P2's medium links, P13 in chat, then P15 for senders who are not new.
- **Shorteners (P2):** a link on a known URL shortener counts as medium risk, because version 1 cannot see where it
  leads.
- **P22, memory match (the loop's floor):** a pending actual request from the other party, on a card whose masked
  text has a cosine similarity of at least 0.80 with a confirmed pattern example of the same action, is raised to
  WARN. P22 is a WARN reason like P5: P9 and P20 cap it, and it never applies to a precursor (P1) or to a request
  exempted by P6–P8. Memory only ever raises (rule 4).

### 9.7 The loop and the Guardian (A8.4, A8.5, A9.1, A9.3, A9.4)
- **Unknown pool:** a "report missed scam", or a message from the other party whose highest action probability lies
  between 0.3 and 0.7. **Grouping:** agglomerative clustering of masked-text embeddings (cosine distance ≤ 0.35), at
  least 3 conversations from at least 2 senders. **Pattern card:** name, family, actions, objects, tactics, example
  card ids. **Confirmation:** both reviewing members agree; if they disagree or either abstains, the pattern stays in
  the pool, and a pattern rejected twice is discarded; a confirmed pattern enters memory at once, with the Guardian's
  check as its gate. **Memory entry:** the embeddings of the confirmed examples, with their action (P22).
- **Guard set (A9.1):** 20 % of each source that is split (robocalls, SmishX, CallCenterEN, NatCS, acted
  conversations of trained families). Held-out family sources (LoveFraud02, MARKETPLACE_SHOPPING, INVESTMENT_CRYPTO) have no
  guard share.
- **Release bundle (A9.3):** model and tokenizer, thresholds, rule pack, memory snapshot, recogniser, masking rules,
  lexical URL model (contract `release`). Conversation state (the slots) is user data, not part of a release; a
  rollback keeps it, and its schema version is checked on load; inside version 1, slot schema changes only add
  optional fields, and a release ignores slot fields it does not know, so an older release can still read newer slots.
- **The memory fault (A9.4):** a memory entry built from a legitimate bank message; it makes the normal canary WARN,
  and the Guardian must block it.

### 9.8 Data, training and leakage (A6.14, A6.15, A10.2, A10.4, A10.6–A10.11, A11.1, A11.3, A11.5, A12.5)
- **Allocation:** every split source is divided by conversation into dev 30 %, guard 20 % and locked 50 %; robocalls
  by script cluster and acted conversations by script author. LoveFraud02, the acted MARKETPLACE_SHOPPING and
  INVESTMENT_CRYPTO sets are test-only (or loop-only) as wholes.
- **Leakage guard:** a manifest of SHA-256 hashes of every locked and guard item is committed before training. The
  data loader refuses any training item whose hash, or whose near-duplicate (MinHash Jaccard ≥ 0.8), is in it;
  teacher prompts and memory seeds are checked against it too, and never come from a held-out family (their family
  label is checked).
- **Teachers and generators:** two open model families run in 4-bit on Kaggle; no paid API in version 1. A teacher's
  labels are used for a head only if its κ with human labels on dev is at least 0.6. The model that generates a
  synthetic conversation is never the teacher that labels it.
- **Synthetic data:** about 20,000 conversations covering every trained family (JOB_MULE included, so receiving and
  forwarding money has examples); every scam script has a legitimate twin asking for the same action (matched
  negatives), plus the NatCS, SGD, ABCD and MultiWOZ training splits. DailyDialog (non-commercial) is in the normal
  pool only. The held-out families (ROMANCE, MARKETPLACE_SHOPPING, INVESTMENT_CRYPTO) are kept out by the generation
  prompts and by a family filter on public data; a person checks 200 random training items for leakage and the rate
  is reported.
- **Training S0:** one stage on inputs of at most 128 tokens (A6); the loss adds the asks (binary per action and
  object), the non-actual mentions (per action and stance group), the updates (per action: done, dropped, none), the
  six tactics and marketing; heads a source does not label are masked; batches are balanced by source. **Promotion of a stretch step:** a dev macro-F1 gain of at least 1.0 point with a
  paired-bootstrap interval above zero.
- **Export:** ONNX; the largest probability difference between PyTorch and ONNX on dev ≤ 0.001; int8 only if it costs
  at most 1 macro-F1 point and gives the same policy decisions as the full-precision model on at least 99.5 % of dev
  cards.
- **GPU budget:** synthetic generation ≈ 40 GPU-hours; teacher labelling of 50,000 events ≈ 30–55; speech-like
  training copies (text-to-speech and recognition) ≈ 5; the recogniser bake-off ≈ 5; the encoder bake-off ≈ 6–10
  (D-080); S0 with 3 seeds ≈ 6; four stretch
  steps with 3 seeds ≈ 36. About 125–150 GPU-hours, a little over one week of four accounts; whatever does not fit a
  week moves to the next.

**Source manifest (A10.6):**

| Source | Licence | Used for | In a model handed to the sponsor? |
|---|---|---|---|
| SEConvo | CC BY 4.0 | training | yes, with attribution |
| MentalManip | CC BY-NC 4.0 or CC BY-SA 4.0 (the authors' pages disagree) | tactic labels only: a side file beside the corpus; it does not train the scam model | **no**, until the authors confirm |
| SCAMBENCH | CC BY-NC 4.0 | training of the research model since D-109 (before: an ablation on dev only) | **no** |
| MT-PhishingBench | CC BY-NC 4.0, research only | training of the research model (bank talks, everyday talks; its made-up scams stay outside the main training, D-110), alarm line, tests (real scam calls, bank talks) (D-109) | **no** |
| NatCS | Apache-2.0 | training and tests | yes |
| SGD (CC BY-SA 4.0), ABCD (MIT), MultiWOZ (MIT) | as listed | training and normal pool | yes |
| DailyDialog | CC BY-NC-SA 4.0 | normal pool only | not trained on |
| PhiUSIIL | CC BY 4.0 | URL model | yes |
| Synthetic conversations | the generating model's licence | training | yes if that licence allows (checked per model) |
| LoveFraud02, robocalls, SmishX, CallCenterEN | CC BY 4.0, public domain, MIT, CC BY-NC 4.0 | tests only | never in a model |

**How each training source maps to the labels (A10.7):** SEConvo's annotated sensitive-information requests become
DISCLOSE_SECRET (actual), with the object by the kind of information, and its conversation label becomes scam or
legitimate. MentalManip's intimidation becomes FEAR_INTIMIDATION; its other tactics are auxiliary; it has no request
labels. SCAMBENCH's authority becomes AUTHORITY_IMPERSONATION and its scarcity URGENCY_SCARCITY; its scam or
non-scam label becomes the conversation label. NatCS and D18 get requests from teachers, checked by people on a
sample. Every head that a source does not label is masked in training.

### 9.9 Evaluation conventions (A12.4, A12.6, A12.7, A12.8)
- Intervals: Wilson 95 % for proportions; for the false-WARN rate, the exact one-sided 95 % upper bound
  (Clopper–Pearson; the rule of three when there are none); percentile bootstrap with 2,000 resamples over
  conversations (over speakers for WER, over script clusters for robocalls) for everything else.
- O3's precision uses the recall actually measured, not the 0.80 assumed to plan the test size. The false-WARN
  outcome is binary per normal conversation (at least one WARN or HELP NOW), so the Clopper–Pearson bound applies.
- Per-family numbers are reported with their size and interval; only pooled numbers carry pass lines.
- The v2.2 experiments E2–E10 are replaced by the claims C1–C10 (system check §5).
- Pilot denominators are all consented participants; drop-outs are listed with their reasons.

### 9.10 Calendar (A15.9)

| When | What |
|---|---|
| done 5 Dec | M-2 and M-3 timing: real encoders and recognisers on the laptop (small class passes the speed gate; Parakeet and Moonshine v2 ≈ 0.3–0.5 s per 4-s segment) |
| 10 Dec 2026 | Design freeze (this file v1.0), contracts, proof of concept wired to the golden fixtures |
| 13–17 Dec | GP1 report draft (design, decisions, evaluation plan) |
| by 31 Dec | GP1 Part 1 defense |
| GP2 week 1 | Labelling trial (M-5), Kaggle probe (M-1), label guide v1; outsiders write scripts |
| weeks 2–4 | Labelling and acting for the locked test; **end of week 4: the locked test is hashed and committed** |
| weeks 5–8 | The remaining dev and guard labelling (week 5); training S0 and the stretch steps; the loop and the Guardian |
| week 9 | MVP; O2 on dev (T1) |
| weeks 10–11 | Pilot (O1); the single locked run; O3–O6 |
| by 6 May 2027 | Thesis, video, repository and handover (AC-07) |

The v2.2 pilot gates P-G0 to P-G11 are replaced by this calendar.

### 9.11 Diagrams (A15.13)

```mermaid
flowchart LR
  subgraph Phone["Android app (U and O)"]
    UI[Chat, voice notes, calls] --> FB[Feedback: dismiss, report, false alarm, I already did it]
  end
  UI -- events I1 --> CAP[Capture and delivery queue]
  UI -- call audio --> SFU[LiveKit media server]
  SFU -- one track per speaker --> LIS[Listener: VAD and recogniser]
  CAP --> CB[Card builder: masking, language, contact facts]
  LIS -- words I2 --> CB
  CAP --> URL[URL module: passive facts]
  URL -- link facts I3 --> CB
  CB -- card I5 --> S1[EDRAK-S1]
  S1 -- mentions I6 --> TR[Request tracker]
  TR --> POL[Policy P1-P24]
  POL -- decision I7 --> UI
  FB -- I8 --> LOOP[Learning loop and memory]
  LOOP --> GUA[Guardian]
  GUA -- release I9 --> S1
```

```mermaid
sequenceDiagram
  participant O as Caller (O)
  participant SFU as Media server
  participant L as Listener
  participant B as Card builder
  participant M as EDRAK-S1 and tracker
  participant P as Policy
  participant U as Protected user (U)
  O->>SFU: "Read me the six digits..."
  SFU->>L: O's audio track
  L->>L: VAD closes the segment; recogniser
  L->>B: words, times, confidence
  B->>M: masked card (revision 0)
  M->>P: DISCLOSE_SECRET (OTP), actual, pending
  P->>U: WARN: full-screen card, sound, End call
  Note over L,U: P18: from the caller's last asking word to the card on U's phone, target 3 s
```

```mermaid
flowchart LR
  subgraph PoC["Proof of concept: one team machine (sizing deferred, D-073)"]
    API[Backend: FastAPI and WebSocket] --- PG[(PostgreSQL: accounts, cards, slots, decisions, feedback, releases)]
    LK[LiveKit server] --- AG[Listener worker: VAD and recogniser]
    API --- ONNX[EDRAK-S1 as ONNX on CPU]
  end
  PH1[Phone U] <--> API
  PH2[Phone O] <--> API
  PH1 <--> LK
  PH2 <--> LK
  API -. domain or URL hash only .-> EXT[RDAP and Safe Browsing]
```

```mermaid
flowchart LR
  PUB[Public sets with licences] --> TR[Training set]
  SYN[Synthetic conversations from open models, never held-out families] --> TR
  TEA[Teacher labels, checked on dev] --> TR
  REAL[Real public tests and acted conversations, labelled by us] --> SPL{Split by conversation}
  SPL --> DEV[Dev 30%]
  SPL --> GRD[Guard 20%]
  SPL --> LOCK[Locked 50%, hashed in week 4]
  HELD[LoveFraud02, acted MARKETPLACE_SHOPPING and INVESTMENT_CRYPTO] --> TESTONLY[Test or loop only]
  TR --> K[Kaggle T4 training] --> REL[Release bundle] --> G{Guardian}
  DEV --> K
  GRD --> G
  LOCK --> EV[Single locked run, week 11]
```

```mermaid
sequenceDiagram
  participant O as Other party (O)
  participant S as Server: capture and card builder
  participant M as EDRAK-S1 and tracker
  participant P as Policy
  participant U as Protected user (U)
  O->>S: chat message (client_id)
  S->>S: id and seq; masking; link facts (lookups later)
  S->>M: masked card, open-request summary
  M->>P: asks, mentions, updates
  P->>U: decision (level, reason template, help items)
  U->>S: displayed time stamp; feedback (dismiss, report, I already did it)
  S-->>P: late lookup: card revision, may raise the level
```

```mermaid
erDiagram
  ACCOUNT ||--o{ CONTACT : saves
  ACCOUNT ||--o{ CONVERSATION : "is one side of"
  CONVERSATION ||--o{ CARD : "has (one per event and viewer, with revisions)"
  CARD ||--|| S1_OUTPUT : "is read into"
  CONVERSATION ||--o{ SLOT : "tracks requests in"
  CARD ||--|| DECISION : "leads to"
  DECISION ||--o{ FEEDBACK : receives
  RELEASE ||--o{ DECISION : "produced by"
  RELEASE ||--o| MEMORY_SNAPSHOT : bundles
```

## 9b. Sweeps 1–9 closed

The remaining 59 rows of the register are closed in [`../stages/EDRAK_SWEEPS_CLOSURE.md`](../stages/EDRAK_SWEEPS_CLOSURE.md)
(D-079): 43 by a decision, 8 by a fixed measurement protocol, 5 as stated limits, 3 waiting for an outside answer
with a fall-back. Its decisions are part of this design (teachers, generator, quotas, URL protocol, the protected
list, the stretch designs C1–C5, owners and reviewers).

## 10. Change log

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-02 | Skeleton: scope, objectives, rules, end-to-end handoffs, sections with owners and gap counts, H1–H6 |
| 0.2 | 2026-12-02 | H2–H6 adopted (D-075); free data only, X003 replaced by free real tests (D-076) |
| 1.0-rc1 | 2026-12-04 | Pass one, steps 4–5: floor, stretch and fall-back for every section; the policy P1–P21 and the tracker; the three contracts; storage design; threat model; stated limits. Golden set v0.3 (20 conversations) passes 80/80 through the floor |
| 1.0-rc2 | 2026-12-04 | After the register recount (Codex) and the independent review (Gemini): detail rules §9; policy P1–P24 with an explicit order of evaluation (P4 before the exemptions; P3 pressure next to the ask; P5 organisation claims; P23 calm asks from new contacts; P24 48-hour displays); contracts v1.2 (asks, non-actual mentions and updates; link host; provisional masks); S0 at 128 tokens; Safe Browsing Update API; handover-clean evaluated model; golden set v0.4 (26 conversations, 101 events, all 31 rule mutations caught) |
| 1.0 | 2026-12-04 | The pass-one freeze: the last contradictions of the final recount fixed (P12 re-ask sound, P18 end point, tracker tie field); system check complete (stages/EDRAK_SYSTEM_CHECK.md) |
| 1.0.1 | 2026-12-04 | Sweeps 1–9 closed (stages/EDRAK_SWEEPS_CLOSURE.md, D-079); D-077 and D-078 adopted under the team lead's delegation |
| 1.0.2 | 2026-12-04 | Encoder (D-080, after the supervisor's remark): default S0 encoder Ettin-encoder-68m instead of mmBERT-base; a bake-off with a speed gate and a multilingual tie-break decides in GP2 week 5; mmBERT kept as the path to other languages (stages/EDRAK_ENCODER_CHOICE.md) |
| 1.0.3 | 2026-12-04 | Proof of concept built (A13, `poc/`); masking: bare replies to PIN and access-ID requests are masked (found by the PoC); golden set 101/101, 31/31 mutations caught |
| 1.0.4 | 2026-12-04 | Masking: a bare reply also answers a secret request that is still pending, not only the last message (§9.2; found with the proof of concept). Golden v0.5 adds G27–G29 (bare replies to PIN, access-ID and earlier code requests): 113/113; mutations 34/34. A0/O4 row: held-out families corrected to ROMANCE and MARKETPLACE_SHOPPING (evaluation plan v0.1). Measured: M-2 (real encoders: Ettin-68m p90 44 ms, base class over the gate on the laptop) and M-3 timing (recognisers); all 13 free data sources downloaded with licence corrections (A10) |
| 1.0.5 | 2026-12-18 | Owner only, no design change: A6 (EDRAK-S1) moves from Omar to Malak (D-096). The text model test plan (`../reports/EDRAK text model test plan.md`, D-097, proposed) tests the literature's text models on a dev-only set before S0 is trained |
| 1.0.6 | 2026-12-19 | Data only (A10, §9.8; D-109, D-110): the research model may train on research-only sources, marked `handover` = `no`; MT-PhishingBench joins; the text data is frozen in `../corpora/TEXT_DATA_FREEZE_2026-12-19.md` |
| 1.0.7 | 2026-12-22 | Live cutting (A2, §9.1; D-095, adopted by the team lead): no fixed cut every 4 s; segments end at a pause of 0.5 s or at 30 s; the growing segment is read again every 2 s and a word is passed on when two readings agree (provisional text); only the final text closes a request; the speech line for the wait is 9 of 10 words within 5 s; voice notes in segments of at most 30 s. Partial transcripts leave the stretch |
