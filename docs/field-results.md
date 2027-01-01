# Field results on the target Mac (macOS 27.3.1)

Measured with the installed test builds, which were named ViTy (`org.vity.*`) before the rename to VieTy on 2027-01-01. These results override assumptions in the other documents.

| Question | Result |
|---|---|
| Does an ad-hoc signed build load from `~/Library/Input Methods`? | Yes. It loads, activates and receives keys |
| Is a logout needed on first install? | No. VieTy appeared in System Settings and could be chosen with Fn. `TISEnableInputSource` returned 0 but did not enable it; adding it in System Settings did |
| ASCII-capable? | Reported as true |
| TextEdit, direct replacement | Works, 5 of 5, and an immediate read back shows the new letter |
| VS Code (`com.microsoft.VSCode`), direct replacement | Did not show the change on immediate read back, 0 of 4, and the user saw no Vietnamese. It is not known whether the focus was the editor or the terminal. Start VS Code on marked text; do not let it try direct mode until measured |
| VS Code, marked text | Works: the user typed `aa` and saw `â`. Editor or terminal focus was not stated |
| Menu icon changed by an update | The menu kept the old image until `TextInputMenuAgent` and `TextInputSwitcher` restarted; no logout needed. Scripts must not restart them; the README should mention it |
| Update while installed | Replacing the bundle and stopping the process kept the source enabled |

Not measured yet: Chrome (address bar and page), Word, Excel, Zalo, shortcuts.

## Only one launchable copy may exist

A VieTy process was found running from `dist/VieTy.app` in the project instead of the installed copy, because both have
the same bundle ID. An old build can therefore serve keys after an update. Requirements:

- Build scripts must not leave a launchable `VieTy.app` outside the install folder. Keep the finished bundle under a name
  that does not end in `.app` (for example `dist/VieTy.bundle-staging`) and give it its real name only when installing.
  Signature checks must run on the installed name as well.
- The install script stops every VieTy process, whatever its path, after confirming the bundle ID.
- At start, the input method exits if its bundle is not in an `Input Methods` folder, except for command line actions.

## Logo (user decision, 2027-01-01)

The logo is the two letters **VT**. The menu icon is `Resources/VieTyMenuVT.pdf`, made by `scripts/make-menu-icon.py`:
plain VT letters, black on clear, 16 x 16 pt. The app icon must also show **VT**, not a V with an accent. The status item is
text, not the logo: **VI** for Vietnamese and **EN** for English. The old icon, `VieTyMenu.pdf`, was removed;
`scripts/check-sources.sh` fails if it comes back.

## Resource use while developing (user request, 2027-01-01)

The user works on this Mac while tests run, and it must not lag. One test run was measured at 905% CPU.

- Build and test only through `scripts/swiftw`. It now runs at background priority with 4 jobs. Start any other heavy
  program with `taskpolicy -b`.
- Run one heavy test or build at a time. Do not loop heavy random tests; raise counts only for a final check.
- `SWIFTW_FULL_SPEED=1` is only for the short engine timing test, filtered to that test alone. A timing test that misses
  its target at background priority is not a regression until it also misses at full speed.
