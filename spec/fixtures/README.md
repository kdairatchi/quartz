# signal fixtures

All fixtures here are **synthetic** — hand-written against the Flipper File
Format spec to exercise our parsers. They contain no real captures and no
third-party GPL content.

Why synthetic: most community capture repos (UberGuidoZ/Flipper,
djsime1/awesome-flipperzero) ship under GPL-3.0 or mixed licenses. Quartz is
MIT, so vendoring GPL test data would be a contamination risk. If you want to
run parsers against real captures, point `quartz signal info <path>` at your
own files.

Files:
- `sub_ghz/synthetic_princeton.sub` — OOK/Princeton style `.sub`
- `sub_ghz/synthetic_raw.sub` — RAW subghz capture
- `nfc/synthetic_mifare_classic.nfc` — Mifare Classic 1K dump with 2 blocks
- `ir/synthetic_tv.ir` — NEC/NECext + one raw signal
- `ibutton/synthetic.ibtn` — Dallas key
- `rfid/synthetic.rfid` — EM4100 LF RFID
