# Implementation Plan: Dock Presence, Login Item Reliability, and App Icon

## Overview

Fix macOS integration and branding: the app should return to a menu-bar-only presence after its last user window closes unless explicitly pinned, Open at Login should explain unsigned-bundle limitations, and the app icon should use the supplied black glass waveform artwork.

## Evidence and diagnosis

### Dock presence

- `Sources/MacPerfMonitor/App/PresenceController.swift` previously kept the app regular when `showDockIcon` was true or a Dock trend was selected.
- The current machine has `showDockIcon = 1` for bundle ID `uk.co.bzwrd.macperfmonitor`.
- `dockTileMetric` is not set, so the Dock trend is not the cause on this machine.
- With no pin and no trend, the existing controller is designed to demote from `.regular` to `.accessory` after the last real app window closes.

The implementation must make the desired menu-bar-only state deterministic and testable. The user wants an explicit Dock pin to control the background exception, defaulting off. A selected Dock trend is also an explicit Dock-presence choice because it needs a visible tile.

### Open at Login

- `Sources/MacPerfMonitor/Util/LoginItemManager.swift` calls `SMAppService.mainApp.register()` directly and only surfaces `localizedDescription`.
- The installed app at `/Applications/Mac Performance Monitor.app` has no code signature. `codesign` reports that the app and its main executable are not signed, and `spctl` reports `source=no usable signature`.
- `.github/workflows/release.yml` publishes unsigned ZIP and PKG artifacts by design.
- `Scripts/run.sh` can also produce an ad-hoc signed app, which is suitable for local launching but is not the same as a Developer ID signed release.
- Apple documents `SMAppService.mainApp` as the API for configuring the main app to launch at login. Registration is subject to user approval, and the service status can be `enabled`, `requiresApproval`, `notRegistered`, or `notFound`.

The fix therefore has two parts: make the app's registration/status handling precise and user-actionable, and ensure the distributable app used for this feature is signed and installed as a release artifact.

## Architecture decisions

- Keep `LSUIElement` true. The app should launch quietly into the menu bar and only become a regular Dock application while a user window is open or a selected Dock trend requires it.
- Treat menu-bar-only behavior as the default when no real window is open. Use a new `dockIconPinned` key for the explicit pin and ignore the legacy `showDockIcon` value so old installs cannot remain pinned accidentally.
- Use the supplied `MacPerformanceMonitorAppIcon.png` as the app icon source. Keep the separate menu bar glyph unchanged because it is rendered as a small status-item template asset.
- Keep `SMAppService.mainApp`; do not add a legacy `SMLoginItemSetEnabled` fallback. The main app is the correct login item for this app, and the remaining work is status/error handling plus valid packaging.
- Do not report a raw `Operation not permitted` string as the complete diagnosis. Include the service status, bundle location, and whether the current bundle is signed, then offer a direct path to System Settings when approval is required.
- Keep registration state injectable in tests through a small Service Management adapter, so tests do not need to mutate the user's real login-item registration.

## Task List

### Phase 1: Presence behavior

## Task 1: Add regression coverage for Dock presence

**Description:** Extract or expose the decision logic needed to test the desired activation policy without depending on live Dock state. Cover the no-window menu-bar-only case, an open window, an explicit Dock pin, and a selected Dock trend.

**Acceptance criteria:**

- [ ] No real app window, no pin, and `appIcon` trend resolve to accessory/menu-bar-only presence.
- [ ] A real visible or miniaturized app window resolves to regular presence.
- [x] An explicit Dock pin or selected Dock trend preserves regular presence.
- [ ] Infrastructure windows such as `RouterHostWindow` do not keep the app in the Dock.

**Verification:**

- [ ] Focused `PresenceController` and window classification tests pass.
- [ ] The tests use isolated defaults and do not read the developer machine's preferences.

**Dependencies:** None

**Files likely touched:**

- `Sources/MacPerfMonitor/App/PresenceController.swift`
- `Sources/MacPerfMonitor/App/WindowRouterHost.swift`
- `Tests/MacPerfMonitorTests/`

**Estimated scope:** Medium

## Task 2: Make menu-bar-only demotion reliable

**Description:** Fix the close-window transition so the app reliably reaches `.accessory` after the last user window closes unless the explicit Dock pin or Dock trend requires a visible Dock tile.

**Acceptance criteria:**

- [ ] Closing the last app window removes the Dock icon when the pin is off and the Dock metric is `Application Icon`.
- [ ] Closing a window never demotes while another real app window, Settings window, or onboarding window remains open.
- [ ] The router host and status-item infrastructure never count as user windows.
- [x] Settings exposes the explicit Dock pin with an off-by-default menu-bar-only default.
- [x] The legacy `showDockIcon` state is intentionally ignored; the new `dockIconPinned` setting can be turned off by the user.
- [ ] The implementation does not regress reopen-from-Finder, Spotlight, Dock, or menu-bar flows.

**Verification:**

- [ ] Run the focused presence tests.
- [ ] Manually open and close the main window, Settings, and onboarding on a signed build while observing the Dock.
- [ ] Manually verify that the menu-bar item continues sampling after the main window closes.

**Dependencies:** Task 1

**Files likely touched:**

- `Sources/MacPerfMonitor/App/PresenceController.swift`
- `Sources/MacPerfMonitor/App/MacPerfMonitorApp.swift`
- `Sources/MacPerfMonitor/Views/SettingsView.swift`
- `Sources/MacPerfMonitor/App/DockTile.swift`
- `Tests/MacPerfMonitorTests/`

**Estimated scope:** Medium

### Checkpoint: Presence

- [ ] Focused tests pass.
- [ ] Menu-bar-only mode has no Dock icon after the last user window closes.
- [ ] Menu-bar-only, pinned, and selected Dock-trend behavior is documented and manually verified.

### Phase 2: Login item behavior

## Task 3: Make login-item state and errors actionable

**Description:** Refactor `LoginItemManager` around an injectable Service Management adapter. Record the status before and after registration, preserve successful registration that is waiting for approval, classify common errors, and give the user a direct System Settings action when approval or bundle trust is the blocker.

**Acceptance criteria:**

- [ ] `enabled` is shown as enabled.
- [ ] `requiresApproval` is not treated as a generic failure; the UI tells the user to approve the item in System Settings.
- [ ] `notRegistered` and `notFound` are distinguished from a registration failure.
- [ ] `Operation not permitted` includes a clear explanation when the current bundle is unsigned, ad-hoc signed, or running from a non-installed development path.
- [ ] A button opens `SMAppService.openSystemSettingsLoginItems()` when manual approval is needed.
- [ ] Refreshing state after System Settings changes updates the toggle without relaunching the app.

**Verification:**

- [ ] Unit tests cover all `SMAppService.Status` cases and representative registration errors.
- [ ] The Settings UI shows a useful recovery action instead of only raw `localizedDescription`.

**Dependencies:** None

**Files likely touched:**

- `Sources/MacPerfMonitor/Util/LoginItemManager.swift`
- `Sources/MacPerfMonitor/Views/SettingsView.swift`
- `Sources/MacPerfMonitor/App/MacPerfMonitorApp.swift`
- `Tests/MacPerfMonitorTests/`

**Estimated scope:** Medium

## Task 4: Ship a Service Management-compatible release artifact

**Description:** Align release packaging with the login-item requirement. The release path must produce a Developer ID signed, notarized app before publishing the ZIP and PKG, or clearly mark unsigned artifacts as development-only and prevent the app from presenting Open at Login as available in those artifacts.

**Acceptance criteria:**

- [ ] The release app bundle and every nested executable/framework pass strict code-signature verification.
- [ ] `spctl --assess --type execute` accepts the installed release app.
- [ ] The release workflow has a defined signing/notarization path using protected CI secrets, or the unsigned workflow explicitly disables Open at Login and directs developers to a signed install.
- [ ] The installed app remains at a stable path, preferably `/Applications/Mac Performance Monitor.app`, while the login item is registered.
- [ ] Updating the app preserves the login-item registration for the stable bundle identifier.

**Verification:**

- [ ] Clean-install the signed artifact into `/Applications`.
- [ ] Enable Open at Login, confirm the status becomes enabled or requires approval, approve it if prompted, log out/in, and confirm the app starts in the menu bar.
- [ ] Unregister it, confirm it no longer starts at login, then uninstall without leaving a stale registration.

**Dependencies:** Task 3

**Files likely touched:**

- `.github/workflows/release.yml`
- `Scripts/sign.sh`
- `Scripts/install.sh`
- `Scripts/run.sh`
- `Resources/Info.plist`
- `Sources/MacPerfMonitor/Util/LoginItemManager.swift`
- `docs/release-checklist.md`

**Estimated scope:** Large

### Checkpoint: Login item

- [ ] The signed installed app can enable and disable Open at Login.
- [ ] A login session starts the app quietly in the menu bar.
- [ ] Unsigned development artifacts explain why login registration is unavailable.

### Phase 3: Branding and final verification

## Task 6: Replace the app icon with the supplied artwork

**Description:** Replace the repository's app-icon source with the supplied black glass waveform artwork and keep the existing bundle-generation pipeline responsible for producing the multi-resolution `AppIcon.icns`. Do not replace the separate menu bar glyph.

**Acceptance criteria:**

- [x] `MacPerformanceMonitorAppIcon.png` matches the supplied artwork.
- [x] Bundling produces an `AppIcon.icns` from the new source.
- [ ] The installed app shows the new artwork in Finder/Dock metadata.

**Verification:**

- [x] Compare the source asset dimensions/hash with the supplied attachment.
- [x] Build or stage the app and inspect the generated icon resource.

**Dependencies:** None

**Files likely touched:**

- `MacPerformanceMonitorAppIcon.png`
- `Scripts/bundle.sh`

**Estimated scope:** Small

### Checkpoint: Branding

- [ ] The new icon is present in the repository and installed app.

### Phase 4: Final verification

## Task 5: Add end-to-end release checks and documentation

**Description:** Add the focused commands and manual checks to the release checklist, record the expected activation policy and login-item states, and remove ambiguity from the Settings copy.

**Acceptance criteria:**

- [ ] The release checklist includes Dock lifecycle, signature, Service Management status, and login-session checks.
- [ ] The behavior is documented for menu-bar-only, pinned Dock, and unsigned development builds.
- [ ] CI runs the unit tests and bundle/signature validation relevant to these changes.

**Verification:**

- [ ] `swift test` passes.
- [ ] Formatting/lint checks pass.
- [ ] The final signed-build manual matrix passes.

**Dependencies:** Tasks 1 through 4

**Files likely touched:**

- `docs/release-checklist.md`
- `docs/app-presence-design.md`
- `README.md`
- `.github/workflows/`

**Estimated scope:** Small

### Checkpoint: Complete

- [ ] All acceptance criteria are met.
- [ ] No user window leaves an unpinned menu-bar-only app in the Dock.
- [ ] Open at Login works from a signed installed release.
- [ ] The supplied app icon is installed.
- [ ] The TODO file is updated with completed tasks and verification evidence.

## Risks and mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| A stale `showDockIcon` preference is mistaken for an activation-policy bug | Medium | Ignore the legacy key, use a new explicit pin key, and cover both pin states with isolated tests. |
| macOS changes Service Management behavior across releases | High | Test status transitions, preserve raw domain/code in logs, and use the supported `SMAppService` API. |
| Unsigned or ad-hoc artifacts cannot register login items | High | Gate the feature on bundle trust or ship only signed/notarized release artifacts. |
| Changing activation policy during a SwiftUI window transition reintroduces a race | Medium | Keep pre-open promotion, delayed post-close demotion, and add open/close stress coverage. |
| Changing bundle identity or install path leaves stale login-item records | High | Keep the existing bundle identifier and stable `/Applications` install path; verify update and uninstall flows. |

## Resolved and remaining questions

- Resolved: the product returns to menu-bar-only mode after the last window closes. A selected Dock trend is the only background exception.
- Resolved: unsigned development builds keep the control visible, but explain that a signed `/Applications` release is required when Service Management rejects registration.
- Remaining: CI still needs Developer ID signing/notarization credentials before an unsigned release workflow can become a login-item-compatible release path.
