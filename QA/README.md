# Cairo native UI checks

Run `QA/run-ui-tests.sh` from the repository root on a Mac with Xcode and XcodeGen. The script stages a separately signed `Cairo QA` bundle in `QA/.build`, then runs XCUITest against Cairo's `--design-demo` mode. It does not open the normal Cairo installation or its library.

The tests currently cover repeated one-click launcher opening, icon-only initial state, nested Anime and Settings menus, and the discovery controls. Add a test for each new high-value journey; assert the visible result of a click, not just the presence of a button. Record snapshots at fixed window sizes and appearance presets once the fixture is stable.

Xcode may require its UI Testing/Accessibility permission on the first run. A failed permission prompt is an environment block, not a passed app test.

Run the click suite while other apps are not covering Cairo. XCUITest sends real desktop clicks; an overlapping window can intercept them and produce a false failure. Keep the `.xcresult` bundle when a test fails so its UI hierarchy and screenshots can be inspected.
