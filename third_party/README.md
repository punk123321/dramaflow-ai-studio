# Third-party material

## nara-mini-v1/  (Apache License 2.0)

Source files of the **Nara Mini v1** Burmese text-to-speech frontend (`frontend/`, `synthesize.py`, `config.json`) with the project's
`LICENSE` and `NOTICE`, © Nara contributors — https://naraaudio.app, https://huggingface.co/YeeNyunn/nara-mini-v1.

* They are kept here only as the **reference** the Dart port is generated and tested against: `tools/nara/gen_nara_dart.py` reads them to write
  `lib/core/nara/nara_tables.dart`, `nara_data.dart` and `test/fixtures/nara_golden.json`; `lib/core/nara/nara_frontend.dart` is a hand translation of
  `frontend/g2p_my.py`, `char_map.py`, `my_numbers.py`, `nara_frontend.py` and `synthesize.py:split_speech`.
  **Modification notice:** the Dart files are translated and changed (Python -> Dart; no English / name handling, which needs misaki + eSpeak).
* **No model weights are in this repository or in the APK.** The INT8 ONNX files and `voice.json` are downloaded by the user from the Hugging Face repo above.
* `lib/ui/settings_screen.dart` (About) carries the recommended attribution text.
