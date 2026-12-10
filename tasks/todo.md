# TODO: Dock Presence, Login Item Reliability, and App Icon

Implementation is in progress. Completed items include the menu-bar-only presence rule and actionable Service Management state handling. This checklist tracks the plan in [tasks/plan.md](plan.md).

## Phase 1: Presence behavior

- [x] Task 1: Add regression coverage for Dock presence.
  - [x] Menu-bar-only with no window resolves to accessory.
  - [x] Real windows resolve to regular.
  - [x] Dock trend behavior is covered.
  - [x] Existing real-window classification remains the source of truth for infrastructure-window exclusion.
- [x] Task 2: Make menu-bar-only demotion reliable.
  - [x] Last-window close schedules accessory demotion when no Dock trend is selected.
  - [x] Secondary windows prevent demotion through the existing real-window check.
  - [x] Explicit Dock pin defaults off and keeps the app in the Dock when enabled.
  - [x] Legacy `showDockIcon` state is ignored; the new `dockIconPinned` setting can be turned off.
  - [x] Reopen flows retain the existing request grace and delayed demotion logic.

### Checkpoint: Presence

- [ ] Focused presence tests pass. Local XCTest is unavailable because this machine has only CommandLineTools; CI is now enabled for `CleanupFunction/mac-performance-monitor` on macOS runners.
- [x] Installed no-window state is confirmed as `type="UIElement"` by `lsappinfo`; open/close window lifecycle remains a manual follow-up.

## Phase 2: Login item behavior

- [x] Task 3: Make login-item state and errors actionable.
  - [x] Enabled, requiresApproval, notRegistered, and notFound are distinguished in manager state.
  - [x] Approval gets an Open Login Items Settings action.
  - [x] Unsigned/ad-hoc permission errors explain that a signed `/Applications` install is required.
  - [x] Unit tests cover pending approval and unsigned registration error mapping, pending XCTest runtime availability.
- [ ] Task 4: Ship a Service Management-compatible release artifact.
  - [ ] Signed nested bundle passes strict verification.
  - [ ] `spctl` accepts the installed app.
  - [ ] Release workflow has a signed path or gates the feature for unsigned builds.
  - [ ] Login registration survives install/update and works after sign-in.

### Checkpoint: Login item

- [ ] Signed app enables and disables Open at Login.
- [ ] Login starts the app quietly in the menu bar.
- [x] Unsigned builds explain the limitation after Service Management rejects registration.

## Phase 3: Final verification

- [ ] Task 5: Add end-to-end release checks and documentation.
  - [ ] Release checklist updated.
  - [ ] Presence modes documented.
  - [x] CI verification is enabled for the implementation branch through the Blacksmith macOS build/test workflow.

- [x] Task 6: Replace the app icon with the supplied artwork.
  - [x] Repository app-icon source matches the attachment.
  - [x] Bundle icon is regenerated from the new source.
  - [x] Installed app contains the regenerated `AppIcon.icns`.

### Checkpoint: Complete

- [ ] `swift test` passes.
- [ ] Formatting/lint checks pass.
- [ ] Signed-build manual matrix passes.
- [x] Supplied icon is installed; Finder cache refresh may be needed before visual metadata updates.
- [ ] This TODO is updated with completion evidence. Presence and login-item implementation evidence is recorded above; signed release and local XCTest verification remain open.
