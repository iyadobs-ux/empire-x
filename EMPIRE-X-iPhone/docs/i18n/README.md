# English dictionary review (for Gemini)
- File: `GEMINI_TRANSLATION_REVIEW.csv` (3,354 Arabic UI segments).
- `draft_en` is a machine draft already merged into `src/i18n/en.js`. Review/correct it; do NOT change the key or the number of `#` placeholders.
- Rules: keep `#` count and order; British spelling (Defence, organisation); concise game-UI wording; standard English spelling for places/people; fragments (ending with "(" or "،") are joined at runtime — translate as fragments.
- Return a CSV with the same columns (only rows you changed) — it will be merged with `tools/i18n_merge.py`.
