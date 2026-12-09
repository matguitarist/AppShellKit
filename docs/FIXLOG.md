# Fix log

## 2026-12-09 A probe vanished when another area used the same name

Symptom: a "title" probe in the list and one in the detail left a single entry in <page>-layout.json, so
check-layout checked one of them and the overlay drew one.
Cause: GridProbes keyed its frames by kind and name only, so the second area's probe overwrote the first.
Fix: `GridProbes.key(kind:name:area:)` adds the area; `remove` takes the area too.
Rule: A registry key must hold every field that makes an entry distinct in its file format, not only the field
people usually make unique.
