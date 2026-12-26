# The states of every screen

Made in task 3.1. Every name in `code` is a picture in `app/test/goldens/pictures`. The test `app/test/unit/ui_states_test.dart` checks that
each of them exists, and that no picture of a page is missing here. "None" means that the screen cannot be in that state, with the reason.

- **Loading**: the first moment. Nothing shows for 0.3 seconds, so a fast answer does not flicker. Then grey rows, or three dots in the button.
- **Slow**: a list says "This takes longer than usual." after 8 seconds. A button keeps its dots until the answer comes.
- **Offline**: Chats, Calls and a chat keep what they have and say "No connection. Messages wait here." A list that never came says the same
  after 3 seconds. A request that did not reach the server says "No connection. Try again." and the button can be pressed again.
- **Error**: the server said no and there are no better words: "Something went wrong. Try again."

## Pages with a list

| Screen | Loading | Empty | Error | Offline | Slow |
|---|---|---|---|---|---|
| Chats | `screen_chats_loading` | `screen_chats_empty` | None: it keeps what it has and asks again with the next connection | `screen_chats_offline`, `screen_chats_first_offline` | `screen_chats_slow` |
| Calls | `screen_calls_loading` | `screen_calls_empty` | None: as Chats | `screen_calls_offline`, `screen_calls_first_offline` | `screen_calls_slow` |
| Shield | `screen_shield_off`: until the server answers nothing is checked, and the page says so (rule R10) | `screen_shield_empty` | None: as Chats | `screen_shield_off` | `screen_shield_off` |
| New chat, New call | `screen_new_chat_loading` | `screen_new_call_empty` | `screen_new_chat_opens_refuses` | `screen_new_chat_first_offline`, `screen_new_chat_opens_offline` | `screen_new_chat_slow`, `screen_new_chat_opens_slow` |
| Blocked people | `screen_blocked_loading` | `screen_blocked_empty` | `screen_blocked_asks_refuses` | `screen_blocked_first_offline`, `screen_blocked_asks_offline` | `screen_blocked_slow`, `screen_blocked_asks_slow`: unblocking shows at once and is taken back if it fails |
| Report a scam, the chat | `screen_missed_scam_chats_loading` | `screen_missed_scam_chats_empty` | None: it asks nothing | `screen_missed_scam_chats_first_offline` | `screen_missed_scam_chats_slow` |

## Chat, call and warnings

| Screen | Loading | Empty | Error | Offline | Slow |
|---|---|---|---|---|---|
| Chat | None: it opens from a list that has come | `screen_chat_empty` | `screen_chat_states`: "Not sent" | `screen_chat_states` | `screen_chat_states`: "Not checked" when no decision came in time |
| Link sheet | `screen_link_unknown`: "Not checked yet" | None: it always has a link | None: "Something went wrong" only when the phone has no browser | `screen_link_unknown` | `screen_link_unknown` |
| Details sheet | None: the text came with the warning | None | None: feedback waits and goes out by itself | None: as Error | None: as Error |
| Call | `screen_call_rings` | None | `screen_call_offline` | `screen_call_offline`, `screen_call_reconnecting` | `screen_call_reconnecting` |
| Help now | None: everything is on the phone | None: it opens only with steps | None | None: it works without a connection | None |

## Pages that ask for one thing

Loading and slow look the same: the dots stand in the button until the answer comes.

| Screen | Loading and slow | Empty | Error | Offline |
|---|---|---|---|---|
| Welcome | `screen_welcome_slow` | None | `screen_welcome_problem` | `screen_welcome_problem` |
| Sign in | `screen_sign_in_slow` | `screen_sign_in` | `screen_sign_in_refuses`, `screen_sign_in_wrong_code` | `screen_sign_in_offline` |
| Invite | `screen_sign_in_slow`: the same button | `screen_invite` | `screen_sign_in_refuses` | `screen_sign_in_offline` |
| Consent | `screen_consent_slow` | `screen_consent` | `screen_consent_refuses` | `screen_consent_offline` |
| Your name | `screen_name_slow` | `screen_name` | `screen_name_refuses` | `screen_name_offline` |
| Permissions | None: it asks only the phone | None | `screen_permissions_refused` | None |
| Add by email | `screen_add_slow` | `screen_add_unknown` | `screen_add_refuses` | `screen_add_offline` |
| Contact page | `screen_person_loading`, `screen_person_slow`, `screen_person_asks_slow` | None | `screen_person_asks_refuses` | `screen_person_first_offline`, `screen_person_asks_offline` |
| My profile | `screen_profile_asks_slow` | None | `screen_profile_asks_refuses` | `screen_profile_asks_offline` |
| Report a person | `screen_report_asks_slow` | `screen_report` | `screen_report_asks_refuses` | `screen_report_asks_offline` |
| Report a scam, the message | `screen_missed_scam_asks_slow` | `screen_missed_scam_chats_empty`: the same words | `screen_missed_scam_asks_refuses` | `screen_missed_scam_asks_offline` |
| Test payment | `screen_test_payment_asks_slow` | `screen_test_payment` | `screen_test_payment_asks_refuses` | `screen_test_payment_asks_offline` |

## Pages with one state

Privacy, About, Licences, "Report saved" and the system pages (update needed, signed out) hold only text of the app. They ask nothing.

## Other pictures

Pictures of pages that show no state of this list, but a content:

`screen_add_found`, `screen_blocked`, `screen_call`, `screen_call_behind_chat`, `screen_call_not_checked`, `screen_call_notice`,
`screen_call_notice_again`, `screen_call_notice_not_checked`, `screen_call_warning`, `screen_call_warning_hidden`, `screen_calls`,
`screen_chat`, `screen_chat_blocked`, `screen_chat_blocked_later`, `screen_chat_code`, `screen_chat_menu`, `screen_chat_pilot`,
`screen_chat_recorded`, `screen_chat_recording`, `screen_chat_warning`, `screen_chat_warning_hidden`, `screen_chats`,
`screen_consent_needed`, `screen_consent_ticked`, `screen_details`, `screen_help_now`, `screen_help_now_step_done`,
`screen_help_now_two_things`, `screen_link_high`, `screen_link_low`, `screen_link_medium`, `screen_missed_scam`,
`screen_missed_scam_chats`, `screen_new_chat`, `screen_permissions`, `screen_permissions_ringing`, `screen_person_business`,
`screen_person_unknown`, `screen_privacy`, `screen_profile`, `screen_profile_delete`, `screen_shield`, `screen_shield_some_off`,
`screen_signed_out_deleted`, `screen_signed_out_expired`, `screen_signed_out_otherPhone`, `screen_signed_out_suspended`, `screen_update`,
`screen_welcome`.

## The longest and strangest content

Task 3.2: names of 80 letters, one word of 80 letters, no name, one letter, Arabic, and Arabic with English. The tests
`small_phone_test.dart` and `worst_content_test.dart` show every page on a phone of 320 by 568 points, with messages of 4,000 letters.

`screen_worst_chats`, `screen_worst_calls`, `screen_worst_chat_long`, `screen_worst_chat_unbroken`, `screen_worst_chat_none`,
`screen_worst_chat_letter`, `screen_worst_chat_arabic`, `screen_worst_chat_mixed`, `screen_worst_call_long`, `screen_worst_call_unbroken`,
`screen_worst_call_none`, `screen_worst_call_letter`, `screen_worst_call_arabic`, `screen_worst_call_mixed`, `screen_worst_person_long`,
`screen_worst_person_unbroken`, `screen_worst_person_none`, `screen_worst_person_letter`, `screen_worst_person_arabic`,
`screen_worst_person_mixed`.
