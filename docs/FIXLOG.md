# Fix log

## 2026-12-24 The build could install an app with a broken signature

Symptom: `./build.sh` said "installed … (signed: …)", but the app's signature didn't verify.
Cause: the script took the first certificate listed, which can be listed and still not sign, and hid codesign's failure with `|| true`.
Fix: `build.sh` tries each certificate on a small file and uses the first that signs, stops when compiling, signing or verifying fails, and replaces the installed app only after that.
Rule: Never hide a signing failure. Verify the finished app before it replaces the one that works.

## 2026-12-10 A reinstall or a mod that fails to copy loses what was there

Symptom: when installing a package again failed (a damaged package, a file that couldn't be read or deleted), the profile's installed game in `assets/xbla-world` or `assets/xbla-jp` was gone; adding a mod again that failed to copy left half of the new mod and none of the old one.
Cause: `ProfileBuilder.installPackage` and `ModFiles.add` removed the old folder first and then extracted or copied the new one into its place, so any failure after the removal left nothing whole behind.
Fix: both now extract or copy beside the old folder (a dot name the game and the Mods list skip) and swap it in with `FileManager.replaceItemAt`, keeping the old one aside until the swap is done. Checked in "Reinstalling a package that fails keeps the installed game" and "Adding a mod again that fails to copy keeps the mod that was there".
Rule: replace a folder that holds people's data by building the new one beside it and swapping it in one step (`replaceItemAt`), never by removing the old one first.
