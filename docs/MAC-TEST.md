# First Mac test

Target machine reported by the user: MacBook Pro with a physical notch; macOS Tahoe “26.6.2”; current Xcode. The exact OS build was user-reported and not independently verified. The build script records `sw_vers` and Swift version.

## Build gate

- [ ] Run `bash scripts/build.sh` from the extracted project.
- [ ] All 22 tests across `CoreTests`, `InteractionTests` and `StatePolicyTests` pass.
- [ ] Release build succeeds and `codesign --verify` succeeds.
- [ ] Open the generated `.app`, not just the bare executable from Xcode.
- [ ] Menu-bar icon appears and opens Settings; the app has its generated Finder icon.

If a build fails, stop here and share the file in `build-logs/`. Do not treat the Windows syntax check as a native build.

## Notch and interaction gate

- [ ] Collapsed panel is flush with the top edge and does not put content behind the camera.
- [ ] Hover opens; leaving collapses after a short delay; pin holds open.
- [ ] Text fields and Notes editor receive keyboard focus; clicking another app collapses.
- [ ] Control–Option–Space and Escape work; a conflicting hotkey produces a clear notice.
- [ ] Module dock and all dashboard columns fit at 760, 940 and 1080 points; narrower modules resize smoothly.
- [ ] All modules remain usable with the notice banner visible.
- [ ] Settings can be opened and closed repeatedly; scroll each tab.
- [ ] Choose four launcher apps and verify each launches; test an unavailable app.
- [ ] Create/rename/replace/delete/apply a profile; test its schedule across the configured hour. Removing the default module must leave a valid launch selection.
- [ ] Test your normal display scaling, fullscreen apps, Spaces, external display, dock position, disconnect/reconnect and sleep/wake.
- [ ] Hide / Show truly removes/restores the panel before screen sharing.
- [ ] Run `bash scripts/capture-ui.sh`; inspect all 43 PNGs, including the visible Settings tab contents for clipping and overlap.
- [ ] Follow `UI-MOTION.md` for hover, rapid re-entry and menu/editor checks.
- [ ] Compare dashboard, Notes and Shelf appearance with the public reference at equal scale.

## Local data gate

- [ ] Add a task, complete it, trash it, restore it, quit and relaunch.
- [ ] Create/edit/search a note; copy and export it; verify it survives relaunch. Trash and restore it.
- [ ] Type task and translation drafts; switch modules and return without losing them.
- [ ] Rename a task, complete it, and check today's completion count.
- [ ] Click Dashboard → Reminders and confirm the native Reminders tab opens.
- [ ] Export a backup. Quit and copy it back as state.json after preserving the previous state; relaunch and verify notes/tasks/profiles.
- [ ] In a separate disposable test state, simulate unreadable JSON and verify a recovery copy is kept. Never test corruption against real notes.
- [ ] Start a one-minute timer, pause, sleep/wake, resume and observe one completion. Verify sound, silent mode and the optional completion reveal.
- [ ] Adjust wellbeing goals; confirm ring values use the configured goals.
- [ ] Change timer settings during a run; the active session keeps its duration.
- [ ] Start a breathing session, switch modules, and return after completion.
- [ ] Keep Awake prevents idle sleep and stops when toggled off or the app quits.
- [ ] Turn usage tracking on, use two apps, then idle for two minutes; verify counts and pause.

## Permissions and integrations gate

- [ ] Deny Calendar access; see a useful empty state. Then enable in System Settings and refresh.
- [ ] Repeat with Reminders. Add/complete a **test** reminder and check the native app. Revoke access and attempt submission; entered text must remain.
- [ ] Run Music, enable integration, grant Automation, and test previous/play/pause/next and seeking. Check the elapsed clock pauses and clamps at track end.
- [ ] Repeat with Spotify and verify artwork.
- [ ] In Reminders, select a writable test list, add a due-dated item, search it, mark complete and incomplete, and verify in Apple Reminders. Test a read-only or removed list and confirm no silent write to a different list.
- [ ] Open the due-date control; its popup must not trigger notch collapse.
- [ ] Search an ambiguous city; select the correct result. Change °C/°F both while Weather is open and while another module is selected. Return and verify units match the readings; relaunch and verify the saved location.
- [ ] Test weather offline; do not show invented conditions.
- [ ] Fetch a public GitHub repository. Test invalid repository and optional private token.
- [ ] Start Ollama with an installed model and translate a non-sensitive test sentence.
- [ ] Optional: configure your OpenAI key and test cloud translation only if wanted.
- [ ] Enable Accessibility, choose an ordinary resizable window, and exercise each snap layout. Undo and confirm the original window/position/size are restored. Test refusal by a fixed-size window and a closed original window.
- [ ] Check connected Bluetooth devices and compare CPU/storage/battery with native tools.

## File gate — use disposable copies

- [ ] Drop several files and a folder from Finder; add duplicate; relaunch; drag back out.
- [ ] Remove a shelf reference; original remains untouched.
- [ ] Reveal/open a file, then move its original in Finder; check bookmark resolution.
- [ ] Copy to a test directory; existing filename and destinations inside the source folder must be refused.
- [ ] Begin a large file copy or image conversion; switch modules and return. Busy state must remain and the notch must stay responsive.
- [ ] Move a disposable file; shelf reference must still open it.
- [ ] ZIP a test folder outside itself; open archive and compare contents.
- [ ] ZIP must refuse saving into its own source folder.
- [ ] Convert a disposable image to PNG/JPEG/TIFF; inspect dimensions and appearance.
- [ ] Test AirDrop with another available device and Open With a chosen app.

## Report back

Send the build log for compiler errors. For rendering issues, provide a screenshot, MacBook screen size, display scaling setting and steps to reproduce. Avoid sharing `state.json`, which can contain notes, tasks, file paths and app-usage data. `bash scripts/diagnose.sh` writes tool/build metadata only.
