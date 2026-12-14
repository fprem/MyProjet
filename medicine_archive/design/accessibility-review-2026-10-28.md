# Accessibility review, version 1

Checked on 2026-10-28 against WCAG 2.1 AA, from the code and with Flutter's
guideline matchers in `test/ui/accessibility_test.dart` (tap targets of at
least 48 dp, labelled tap targets, text contrast of at least 4.5:1) on every
screen in light and dark. TalkBack still has to be tried on a real phone.

Five issues were found, two major and three minor, and all were fixed:

| Issue | WCAG | Severity | Fix |
|-------|------|----------|-----|
| "Reading the label…" was not announced to screen readers | 4.1.3 | Major | Live region |
| Save was disabled with no hint why | 3.3.2 | Major | "Required" under Name and Quantity until filled |
| Avatar letter read before the name ("A, Anna") | 1.3.1 | Minor | Avatar left out of semantics |
| Menu button announced as "Show menu" | 2.4.6 | Minor | Tooltip "More options" |
| Empty-state icons read as unlabelled images | 1.1.1 | Minor | Marked decorative |

The Material 3 scheme from seed `#00696B` passes the contrast check on all
screens in both themes, all controls pass the tap target check, and lists
and the form lay out without overflow at 200% text size.

Writing these tests also turned up a crash: two floating buttons shared a
hero tag when the reading state switched back, so opening the form after a
slow scan threw. Turning off the FAB hero animation fixed it.
