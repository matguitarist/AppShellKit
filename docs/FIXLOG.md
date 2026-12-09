# Fix log

## 2026-12-09 Sparkle started with the template's placeholder feed

Symptom: an app built from the template with `SUFeedURL` still `__FEED__` started Sparkle, which then failed every
check with a feed error.
Cause: `AppUpdater.isReady` checked the key for a `__` placeholder but only checked the feed for being non-empty.
Fix: `AppUpdater.isRealFeed` wants an http or https URL with a host and no `__` in it.
Rule: Every value a template fills in gets the same placeholder check, not only the first one someone tripped on.

## 2026-12-09 A probe vanished when another area used the same name

Symptom: a "title" probe in the list and one in the detail left a single entry in <page>-layout.json, so
check-layout checked one of them and the overlay drew one.
Cause: GridProbes keyed its frames by kind and name only, so the second area's probe overwrote the first.
Fix: `GridProbes.key(kind:name:area:)` adds the area; `remove` takes the area too.
Rule: A registry key must hold every field that makes an entry distinct in its file format, not only the field
people usually make unique.
