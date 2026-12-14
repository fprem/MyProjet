# Design direction

Since nothing existed yet, the app was designed from scratch. The choices,
checked against Dieter Rams' principles (numbers in brackets):

1. Scanning is the one main action on a profile, as a single extended FAB:
   scan, check, save. (2, useful)
2. After a scan the app always shows an editable form with what it read.
   Text recognition is a guess, so nothing is saved without the user
   confirming it. (4, understandable)
3. The app says once, where it matters (the confirm screen and the empty
   list), that the photo is deleted and the data is encrypted on the phone,
   and makes no other claims. (6, honest)
4. Every list has an empty state; scanning has a loading state and a
   "couldn't read it" state that falls back to typing; deleting asks first.
   (8, thorough)
5. Two list screens and a form, one seed colour, Material 3 defaults, the
   system type scale, light and dark. (10, as little design as possible)
