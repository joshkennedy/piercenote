# TODOS

## P2: Church Calendar Awareness
**What:** Auto-detect liturgical occasions (Easter, Christmas Eve, Good Friday, Advent Sundays, etc.) from the recording date. Add `{{occasion}}` template variable.
**Why:** Churches care deeply about liturgical context. "Easter Sunday Sermon" in the YouTube description is much better than just the date.
**Pros:** High-value template data, universal across denominations for major holidays.
**Cons:** Easter/Christmas dates move yearly (Easter requires computus calculation), different denominations have different calendars beyond the major holidays.
**Context:** Deferred from the Speaker Roster CEO plan (2026-03-23). The template interpolation pipeline will already be extended for speaker/series variables — adding `{{occasion}}` is a small incremental change. Start with the ~10 dates that all Christian denominations share (Easter, Christmas, Good Friday, Palm Sunday, Pentecost, Ash Wednesday, Christmas Eve, Advent 1-4). Easter computation: use the Anonymous Gregorian algorithm.
**Effort:** M (human) → S with CC
**Priority:** P2
**Depends on:** Speaker Roster + template variable expansion (same pipeline)
