# Where the copied files come from

These files are copies. **Do not edit them.** `python tools/check_copies.py` compares each one with the SHA-256 below, and CI runs it.
To take a newer version: copy it again from the research repository, change its row here, and say why in `docs/DECISIONS.md`.

## From one commit

Commit `1d33944266cb5cf51ee3b06cda573c78f60c8a32`, read with `git show`, so Windows line ends cannot change them.

| Source in `edrak-grad-research` | Copy | SHA-256 |
|---|---|---|
| `opus_research/stages/contracts/EDRAK_CONTRACTS_v1.schema.json` | `contracts/edrak_contracts.schema.json` | `b73f3d20febd4d574c368689114ffda8c0734d265ddec5e898db7542d8f28b1a` |
| `opus_research/stages/golden/EDRAK_golden_v0.json` | `contracts/golden/EDRAK_golden_v0.json` | `4df0b1fbfd56fb28df976f5c71b8bd8f48b4e69cbf3febdaaa816c54ebd5d162` |
| `opus_research/tools/edrak_floor.py` | `server/src/edrak_server/engine/reference/edrak_floor.py` | `adb98a17b0b174a8cc3088d833973ae692d67a8962d53365fe59f355a272d385` |
| `opus_research/tools/floor_mutations.py` | `server/src/edrak_server/engine/reference/floor_mutations.py` | `735f1a80c19429b97bc704877c82bf5d95652243ecf49b25861525f06e737bc7` |
| `opus_research/poc/links.py` | `server/src/edrak_server/engine/reference/links_poc.py` | `13ae7f5075a99f16932609060d49684f6b54b43719b3e963cf4ff6e838ac9675` |
| `opus_research/poc/stub_s1.py` | `ai/edrak_ai/standins/stub_s1.py` | `5e3b1b328fb72eb5d8572e256f3cabab460232e07de0fcfca7d86b9ab0f80b3c` |
| `opus_research/poc/pipeline.py` | `docs/reference/poc/pipeline.py` | `aa6538171534c8583d2bd54ff2ff470a1d95d28e1c9925058da4d8c558ad4ce9` |
| `opus_research/poc/store.py` | `docs/reference/poc/store.py` | `d244febdb9b918832616c34114458be23530bf47de5b57e9edfc874c28c3abb6` |
| `opus_research/poc/test_poc.py` | `docs/reference/poc/test_poc.py` | `628a25f19736ca58a462e3784e7804e8a3ea6218f9a1743f7069c559ff5ca334` |
| `opus_research/poc/PHONE_API.md` | `docs/reference/PHONE_API_poc.md` | `d3f5af60c43a1a1d00656f02dc1e891c13f1683784adcd026294578d6bb7d5e1` |
| `opus_research/poc/examples/decision_caution.json` | `contracts/fixtures/poc/decision_caution.json` | `13a8d7705b8768c0551eef07260275db510cdcb7af64cb375834ea1eb73eb4ff` |
| `opus_research/poc/examples/decision_warn.json` | `contracts/fixtures/poc/decision_warn.json` | `8103c48083e0167697958f66a021e4b9b0c970535d04d2f3d66f3dc33b638ed0` |
| `opus_research/poc/examples/decision_warn_in_call.json` | `contracts/fixtures/poc/decision_warn_in_call.json` | `f1cb9559ce85095b3527757f0668b68cded09148efa1c10715cfe843e350cd17` |
| `opus_research/poc/examples/decision_help_now.json` | `contracts/fixtures/poc/decision_help_now.json` | `ea801e3a298e51c1e60ce6684e34aaf276a48564930f7c7ae86bf2eaa6b039f2` |
| `opus_research/final_handbooks/EDRAK_DESIGN.md` | `docs/reference/EDRAK_DESIGN.md` | `c1957711db4791379a22399d1cd5d32e0c745dafd8bc416d846e7c702546d11a` |

## The UI handoff

Copied from the working folder on 24 December 2026. The same files are in commit `1b3f83f3487e17102fddcc61e60cd3391aed2b47`.

| Source in `edrak-grad-research` | Copy | SHA-256 |
|---|---|---|
| `opus_research/app_plan/ui_handoff/fonts/OFL.txt` | `design/ui_handoff/fonts/OFL.txt` | `b41267a3903a45955f77b44596e080480c577fb7221df59672d0bc8cd8cd4b6f` |
| `opus_research/app_plan/ui_handoff/fonts/ReadexPro-Variable.ttf` | `design/ui_handoff/fonts/ReadexPro-Variable.ttf` | `268bba7e1e8f3b14d798b3fb0e40ebaa3fc39308c9ac0020e2faf6df181cc30e` |
| `opus_research/app_plan/ui_handoff/html/01_welcome.html` | `design/ui_handoff/html/01_welcome.html` | `7935384ef13369200782221d018c3d130ad8a7bfbcadbe0d58350a6d3a39bf7e` |
| `opus_research/app_plan/ui_handoff/html/02_chats.html` | `design/ui_handoff/html/02_chats.html` | `b223b65a67b21c521a4a35854be360f14a82a8f6b05d4f5784dac0830416364e` |
| `opus_research/app_plan/ui_handoff/html/02c_calls.html` | `design/ui_handoff/html/02c_calls.html` | `75a4b94378b2ba33024f56423c67c72a96589e729c8ee10ab0595f2c3da538bb` |
| `opus_research/app_plan/ui_handoff/html/03_chat_warning.html` | `design/ui_handoff/html/03_chat_warning.html` | `e606e5e3d82e14583d96971f4c49522d5c96fa753bcde4869f58d4362376b457` |
| `opus_research/app_plan/ui_handoff/html/03b_chat_hold_to_send.html` | `design/ui_handoff/html/03b_chat_hold_to_send.html` | `525a52f2e0c3129889a9a49d8f0878deb6abbfc5039c34da0bcb4f570765ba4e` |
| `opus_research/app_plan/ui_handoff/html/03c_chat_blocked.html` | `design/ui_handoff/html/03c_chat_blocked.html` | `34ae021ab7aaa5e81762660cebc9019c180a0623216c0319e8a5dc5f8bd9cc3e` |
| `opus_research/app_plan/ui_handoff/html/04_call.html` | `design/ui_handoff/html/04_call.html` | `ef85adaf312ee7c6a9e0624f3d1e2bf7c0bb0c7ffaf7544ce8d5688c6641153e` |
| `opus_research/app_plan/ui_handoff/html/05_call_warning.html` | `design/ui_handoff/html/05_call_warning.html` | `aa00253d85ac22b575decd3a6600ecdd2ec1f1aed2c8c05302ebf5fc4b946ef5` |
| `opus_research/app_plan/ui_handoff/html/06_help_now.html` | `design/ui_handoff/html/06_help_now.html` | `cd1559cfcf4e0d42f984b5c70fd9916391f12651c06a117a2b30c8775898a272` |
| `opus_research/app_plan/ui_handoff/html/06b_help_now_step_done.html` | `design/ui_handoff/html/06b_help_now_step_done.html` | `c99ef9c8673a1c8113b2e597babe97248da4bc3c105c0117cdd56afe036109dc` |
| `opus_research/app_plan/ui_handoff/html/07_shield.html` | `design/ui_handoff/html/07_shield.html` | `b0e253f7b2004c6df6afd05b766cd84a4fd2b38cfcbaa0ab43bfc89049a898ed` |
| `opus_research/app_plan/ui_handoff/options/02b_chats_footer_b.png` | `design/ui_handoff/options/02b_chats_footer_b.png` | `0fd6eed39f69d880888d0158330fe629ede23351efba176dffd67728ad755ce1` |
| `opus_research/app_plan/ui_handoff/options/05b_call_warning_glass.png` | `design/ui_handoff/options/05b_call_warning_glass.png` | `2f359a5fa9ece26bdc74ab3dc2616c8176aa2d21743fdd81e9fb63b9f92b3fe3` |
| `opus_research/app_plan/ui_handoff/options/05c_call_warning_lines.png` | `design/ui_handoff/options/05c_call_warning_lines.png` | `ada0e6f8e3c5f1804807061acd154f0454fc8f45eadc1b286886f76e842dfad1` |
| `opus_research/app_plan/ui_handoff/README.md` | `design/ui_handoff/README.md` | `ed72d43388beb4ed5a1e7f48a4010644a79b9276a39215b6d7be8645bb1ea754` |
| `opus_research/app_plan/ui_handoff/screens/00_brand.png` | `design/ui_handoff/screens/00_brand.png` | `d13ee447df1ae0a930f2389099582352a6740b7f11dd88e3adf3b5c21b6e7439` |
| `opus_research/app_plan/ui_handoff/screens/01_welcome.png` | `design/ui_handoff/screens/01_welcome.png` | `a587beb8adde8a9dd330e37a5c75ac8d622d7bd72b1226ac97f83b53c98e638c` |
| `opus_research/app_plan/ui_handoff/screens/02_chats.png` | `design/ui_handoff/screens/02_chats.png` | `02f5b274da15d32aa40373cd328be6d15581812344bc3107e71808f17eb8331b` |
| `opus_research/app_plan/ui_handoff/screens/02c_calls.png` | `design/ui_handoff/screens/02c_calls.png` | `ec30bc1c480608df89685c413a63aa6cd03c83fb9283172eb220d04d6c38cddb` |
| `opus_research/app_plan/ui_handoff/screens/03_chat_warning.png` | `design/ui_handoff/screens/03_chat_warning.png` | `374d3d99dfca1cff28de51f6e88739e580de7ffaf78148fc6e657364b29d47f5` |
| `opus_research/app_plan/ui_handoff/screens/03b_chat_hold_to_send.png` | `design/ui_handoff/screens/03b_chat_hold_to_send.png` | `899b9cea5a6ce251181481d4916e7f164b4ce7fd5f028f96024f86aa9930a29a` |
| `opus_research/app_plan/ui_handoff/screens/03c_chat_blocked.png` | `design/ui_handoff/screens/03c_chat_blocked.png` | `1431f2e5ad2c5539636c014f7b99fdb74c96712b2913f76af1d59e4244309d71` |
| `opus_research/app_plan/ui_handoff/screens/04_call.png` | `design/ui_handoff/screens/04_call.png` | `bbf23fbc8c0278f1c29347f9f8b9c80bba3a119b36ceb0ee46456d219ad9c99a` |
| `opus_research/app_plan/ui_handoff/screens/05_call_warning.png` | `design/ui_handoff/screens/05_call_warning.png` | `648aefa98c11658def02aa1bc0d23b3ac941e149448705ce0226626660f45bcb` |
| `opus_research/app_plan/ui_handoff/screens/06_help_now.png` | `design/ui_handoff/screens/06_help_now.png` | `ca23e44e05f0ef6a0ad95ea8d3b904d19e0ac8a12ada902f62f318511fd3006f` |
| `opus_research/app_plan/ui_handoff/screens/06b_help_now_step_done.png` | `design/ui_handoff/screens/06b_help_now_step_done.png` | `4f878c2b0efb5d82153bb4ad0b25d439568928fabca6e16d86c96cf7da55f661` |
| `opus_research/app_plan/ui_handoff/screens/07_shield.png` | `design/ui_handoff/screens/07_shield.png` | `e0cd966b72185fd473a416122da5a28af563c9b150e10d5f0c4ba2dc8c816935` |
| `opus_research/app_plan/ui_handoff/source/Call.dc.html` | `design/ui_handoff/source/Call.dc.html` | `1254a6dfc4fc762d2e58a2695b5a32bab5206215aea674624e46382463ff4671` |
| `opus_research/app_plan/ui_handoff/source/Calls.dc.html` | `design/ui_handoff/source/Calls.dc.html` | `873809a16ea16f137a558885175b31b9e9a11512ce7205af7a4340d9844b9597` |
| `opus_research/app_plan/ui_handoff/source/CallWarning.dc.html` | `design/ui_handoff/source/CallWarning.dc.html` | `100f12b2acc7e9f22c91f50d3e4b3eb42e25a94b9a1c28585777e2316775146a` |
| `opus_research/app_plan/ui_handoff/source/Chat.dc.html` | `design/ui_handoff/source/Chat.dc.html` | `820e8c53b45a6edbd7f5d58aa0efd3edfb48d4e549c7499971a157741c62feb3` |
| `opus_research/app_plan/ui_handoff/source/ChatCode.dc.html` | `design/ui_handoff/source/ChatCode.dc.html` | `8b7918ffbd015988e7bd7bcb93202e6b1ad17f2fb4cae2f8de167a7fcbbf8932` |
| `opus_research/app_plan/ui_handoff/source/Chats.dc.html` | `design/ui_handoff/source/Chats.dc.html` | `e3474d6c26a945c61f219082b81769cc9bd87c4db3c4c343e70cbbecc4bdf762` |
| `opus_research/app_plan/ui_handoff/source/HelpNow.dc.html` | `design/ui_handoff/source/HelpNow.dc.html` | `bf48f15f57ee15079bbd1861d5787c698e5f504bef9b10c5f7bacae169e88ae9` |
| `opus_research/app_plan/ui_handoff/source/Main.dc.html` | `design/ui_handoff/source/Main.dc.html` | `cc69234360a6f0f84758863b969868ac127dee898c4aec5dc6e722b344a25d6b` |
| `opus_research/app_plan/ui_handoff/source/Shield.dc.html` | `design/ui_handoff/source/Shield.dc.html` | `536d259cae7a0fe1b553e92499f6364a1f8681aa8b3b016e018c4c8902ccfa2f` |
| `opus_research/app_plan/ui_handoff/source/Welcome.dc.html` | `design/ui_handoff/source/Welcome.dc.html` | `9de1d4a2cb06f921a15349d0cf51ab1f22de0438fbdb8889a04f25b8e590b0a3` |
| `opus_research/app_plan/ui_handoff/tokens.json` | `design/ui_handoff/tokens.json` | `b0da95cac7bbfb048e3dcd0c6ae2ba4e86b13fb84a73f468a2d97513d50ff58e` |
| `opus_research/app_plan/ui_handoff/wallpaper_tile.svg` | `design/ui_handoff/wallpaper_tile.svg` | `a2586055c89540392f6136ac0f2901d55860057d91865d1c2c8b0b5b6b9cc0c7` |

## Without a hash

`docs/PLAN.md` started as `opus_research/app_plan/EDRAK_APP_PLAN.md`. The team changes it here, so it has no hash.
