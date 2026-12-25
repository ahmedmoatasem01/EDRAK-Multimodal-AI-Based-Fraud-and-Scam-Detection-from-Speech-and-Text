# The round with a screen reader

Task 3.3 did this round with TalkBack on the Android emulator, on 2026-12-25. Task 3.7 does it again with VoiceOver on an iPhone.
Everything below passed. What a machine can check stays checked by `accessibility_test.dart`, `large_text_test.dart` and `contrast_test.dart`.

| Step | What must be heard |
|---|---|
| Team menu, "Bank scam in a chat", open the chat, touch nothing | "Says it's Horizon Bank. Not verified. Share nothing.", then "Warning. Don't share the code. No bank or friend needs it.", then the next warning, each by itself when it comes |
| Swipe through the chat | The name, Call, More, the messages from old to new ("You" before my own, "EDRAK marked words in this message." before marked ones), the warning, its cross, its two buttons, the message box |
| Team menu, "Bank scam in a call", touch nothing | "Horizon Bank. Not in your contacts. Ringing", then the notice |
| Answer, and accept the notice | "Connecting", "Protected" |
| Wait for the warning, touch nothing | "Warning. Hang up. They want your code." is the first thing said |
| "I shared it" | Help now. The step, "Call", and then "Mark step 1 as done" |
| Swipe through Chats | Search, the filters with "selected", each chat as one text, with "Warning" first when it is flagged |

To hear nothing but see it on Android: TalkBack settings, Advanced, Developer settings, "Display speech output".
