# EDRAK app

Chat and calling app for Android and iPhone that warns people when a conversation turns into a risky request.
Before any work read: docs/PLAN.md (sections 1, 5, the phase you are in, and the parts its task names),
docs/PROGRESS.md, docs/DECISIONS.md.

## How to work
- Do one task of docs/PLAN.md at a time, in order, on its own branch (phase 0 is one branch).
  Do not start the next task in the same branch.
- A task is finished when its "Done when" check has been run and passes. Write the result in docs/PROGRESS.md.
- If a task waits for something from the team (plan, table 3B), write it in docs/PROGRESS.md and go on with the next one.
- Stop where the plan says "Stop for approval" and show pictures or a build.
- If the plan is wrong or a package behaves differently, stop, write it in docs/DECISIONS.md, and ask.
- Ask before you push or merge.

## Rules that never break
- One Flutter code base for Android and iPhone. Native code only in app/packages/edrak_calls, app/android and app/ios.
- Never store or log raw message content: text, codes, cards, PINs, ID numbers, or emails inside a message. Mask first.
- Account emails and push addresses live only in their own tables. Never log them. UUIDs may be logged.
- EDRAK never opens, fetches or previews a link from a message.
- Warnings go only to the protected person.
- Never show "Protected" when a part is not checking. Plan, rule R10.
- Files listed in contracts/SOURCE.md are copies. Do not edit them.
- Colours, sizes and motion come only from app/lib/design. Dark only. The look is approved: do not redesign it.
- User texts come only from docs/COPY.md. A new text goes there first and is approved at the next stop.
  One exception: the full reason in the details sheet comes from the server (field `text`).
  No text is written by a language model while the app runs.
- AI models plug in only through ai/edrak_ai/interfaces.py.
- Secrets only in .env and CI secrets. Never commit data sets, model files, Firebase files or personal data.

## Commands
Fill this in during tasks 0.5 to 0.8: run the app, run the server, run all tests, build Android, start services.
