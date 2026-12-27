## 0.3.3 — 2026-12-27 (fork solboki/webnest)

- Optional advert blocking per app ("Block adverts" in the privacy
  settings): requests to well-known advertising servers are cancelled and
  the spaces they leave are hidden. The list is built in.
- The loading indicator no longer stays over pages that never finish
  loading; it stops as soon as the page is shown.

## 0.3.2 — 2026-12-19 (fork solboki/webnest)

- Interface translated into 46 languages, the same as DeejayFish; British
  English stays the source. The translations are machine-assisted.
- Interface language button in the manager: system language, English or
  one of the translations. The manager changes at once; each web app uses
  the choice the next time it is opened.
- The keyboard context script of the 0.3.1 test builds is retired from
  generated apps.

## 0.3.1 — 2026-12-06 (fork solboki/webnest)

- Start addresses may include a query or fragment, stored only in the app's
  private data; the start address of an existing app can be changed.
- Saving settings closes the app first and shows the result inline.
- Launcher icons and the WebNest icon in the Sailfish drop shape.
- French translation, compiled into the executable.
- Navigation toolbar: always visible, auto-hide or always hidden, plus a
  Sailfish pull-down menu at the top of the page.
- Per-app website colour scheme: automatic, light or dark.

## 0.3.0 RC1 — 2026-11-30

- Refine interface text, user-facing messages and documentation.
- Clarify the management and browsing architecture.
- Revise the RPM release to 0.2 for in-place upgrades of the initial candidate; retain existing application identities, profiles and dependencies.
- Canonicalise the test fixture path for macOS; no runtime security checks changed.
- Security, engine maintenance and wider device-validation gates remain unresolved.
- Prepare the first ARM64 release candidate and publication kit.
- Include RPM documentation and architecture metadata; stage the actual RPM,
  matching source, checksums, listing, and dependency report.
- No browser, registrar authorisation, or sandbox-policy changes from 0.2.10.
- Public binary release remains blocked by security and integration reviews.

# Changelog

## 0.2.10 — release preparation

- Remove the test native file picker, browser diagnostic panel, Wake action,
  manager test-menu entry and picker observation scripts. Retain native page-stack
  integration and mandatory isolation preflight. No frame script is injected
  in cross-domain mode; the normal external-link hook remains.
- Remove provisional feature labels from the UI, retain precise permission
  descriptions and the registrar security disclosure.
- Declare all six community ESR153 component dependencies in RPM metadata,
  add a package changelog and provide an approved-RPM kit assembly tool.
- Update current source, security, privacy, dependency and release documentation.
  The community engine must be kept patched; the root registrar remains a
  public-release blocker. No engine binaries included and no silent installer.

## 0.2.9 - private cross-domain navigation preview

- Add an opt-in per-app **Open other websites inside this app** setting, defaulting to the existing external-browser confirmation behaviour. Allow HTTPS redirects without cancelling/replaying the original links or form navigation. Show a foreign hostname above the viewport and retain the manual browser handover.
- Preserve the working 0.2.8 native picker integration with an observer-only frame script in cross-domain mode. No changes to the registrar authorisation policy, permissions, cookie policy or private profile locations. Pop-up-based sign-in remains unverified.
- Add option validation, scope/revocation and observer migration/removal tests.

## 0.2.8 - private browser integration preview

- Make the native page stack and containing page explicit for the ESR153 WebView. Observe inherited picker and link signals without replacing the native handler. Add a no-upload native picker test, available only with a shared-file grant.
- Add frame-script handshake and counters for trusted file-input taps and native picker messages. Correct privileged URL parser initialisation and send the native message before cancelling a link click.
- Add manual system-browser handover with confirmation, visible failure, and explicit query-stripping copy fallback. Preserve independent sandboxes, unchanged permissions and 0.2.7 registrar policy. No claims of a verified on-device picker or external browser fix.

## 0.2.7 - private registration recovery

- Restore the 0.2.3 active-owner PolicyKit action with non-interactive flags and a ten-second authorisation timeout. Keep sender UID, capability, affirmative decision and caller recheck requirements; no permissive fallback.
- Retain 0.2.6 diagnostic logging and read-only refresh, 0.2.4 lifecycle changes, 0.2.5 file-picker opt-in and all existing sandbox profiles.
- Explain the known authorisation trade-off in the manager and documentation. Do not publish this binary; root registrar replacement or review is still required.

## 0.2.6 - authorisation compatibility and diagnostics

- Use explicit system-bus calls on a separate connection and a fresh administrator-authentication action. Fail closed; no cached or implicit owner approval.
- Report authorisation failure stages and bounded D-Bus errors; attempt cancellation on timeout.
- Separate read-only Refresh app list from authenticated Repair registrations.
- Add six mocked authorisation tests. Device authentication agent compatibility remains unverified.

## 0.2.5 - picker compatibility workaround

- Add explicit per-app opt-in for the reported next153 background-picker regression. Requires at least one shared-file grant, and restores the browser guard on revocation or disable/restart.
- Keep OS sandbox permissions and registrar authorisation unchanged.
- Test option validation, default denial, isolation and revocation. Actual picker operation and lifecycle/authentication still require device tests.

## 0.2.4 - private lifecycle and authentication preview

- Require non-cached interactive owner authorisation for manager mutations through a new PolicyKit action; do not authorise merely because an owner session is active. Actual authentication agent compatibility remains to be tested.
- Refresh existing closed registrations during the already-authorised RPM installation, rather than silently requesting privilege whenever the manager opens.
- For removal, use a root-owned per-app close request, wait for the matching process to exit, and check its private session lock through an unprivileged worker. Refuse deletion on timeout; no forced kill or new runtime IPC grant.
- Add scoped final RPM-uninstall clean-up, preserving owner browsing data and skipping clean-up during upgrades. Device uninstall remains untested and crash recovery is incomplete.
- Add seven lifecycle tests (34 total). Native per-app launcher-grid removal and elimination of the root registrar remain outstanding.

## 0.2.3 - private development preview

- Add per-app cover modes: private icon/name (default), native window preview (device-dependent), minimal name/domain.
- Add explicit opt-in MediaIndexing permission for native picker testing; photo/file upload fix not yet verified.
- Migrate trusted normalised app icons into the corresponding runtime payload for the private cover.
- Add registry tests for scoped permission changes and cover icon refresh/removal.
- Keep registrar and authorisation policy unchanged; registration redesign, native launcher removal and graceful stop-before-remove remain release blockers.

# 0.2.2 packaging release 2 (startup hotfix)

- Fix QML object-binding syntax in the three numeric settings validators.
- Replace the early return in the permission-confirmation signal handler with a guarded block, preserving the confirmation requirement.
- No registrar, permission, browser runtime or profile changes.

# Changelog

## 0.2.2 - development preview

- Per-app Max/custom FPS, page scale and text zoom settings in the manager.
- Confirm external-domain links and hand off to the default system browser;
  native URL-change guard remains a navigation aid, not a network filter.
- Native URL sharing with consent and sensitive-URL warning.
- Fixed allowlist of opt-in per-app Downloads, shared-file and media permissions;
  native transfer/capture support requires on-device verification.
- Updated startup isolation expectations and registry rollback tests for grants.
- Repository documentation, privacy notice, security model and release gates.
- Existing app identities and profiles retained; previous runtime-only 60 Hz
  override replaced by manager settings. Cold launch remains homepage-only.

# WebNest 0.1.2

First UX increment: a fixed, compact bottom toolbar with native Sailfish icons;
Back, Forward, Home, Reload/Stop and Menu. The menu contains optional diagnostics
and the recovery action. The loading progress line no longer changes the viewport.
The actual Gecko settings are unchanged: this release is a controlled UI baseline,
not a validated acceleration or kinetic-scrolling fix.

New and existing generated apps get deterministic, antialiased letter icons in
172x172 RGBA PNG format. Icons are generated locally from the validated app name
and hostname. No remote content, image decoding or new network permission is
introduced in the registrar or manager. Actual site favicon/manifest discovery
will be a separate increment. Existing registered IDs and site records remain
unchanged, and the migration only replaces the expected legacy launcher format.

The D-Bus registration service, polkit authorisation, native preflight, and
Sailjail permission profiles are unchanged. Existing private browsing profiles
are not migrated or erased. Profile storage remains cache-backed. As in 0.1.1,
this remains a development preview, not an audited security release.

## Verification on Jolla

1. Close the manager and all generated web apps, upgrade the RPM, then reopen
   WebNest. Wait for Ready; the existing apps are refreshed in place.
2. Check the app grid: The Arts Desk should have AD, Bachtrack B. Add a new app
   and verify its distinct icon. No terminal should be required for adding apps.
3. Launch The Arts Desk. The article should fill the screen above one bottom
   toolbar. Test Back, Forward, Home, Reload and the Menu. Scroll a long article
   and compare to 0.1.1; also test Bachtrack if installed.
4. Verify that your existing session was retained. Report any missing icons,
   startup error, blank screens, jerky scrolling or menu/layout issues.
5. If an existing app still shows the old layout, close it and use Repair and
   refresh in WebNest. Do not bypass isolation checks.

## Local validation

15 Python unit tests (including PNG format and determinism, migration, removal,
symlink rejection and fixed permissions), Python syntax and shell syntax.
Sailfish QML/launcher behaviour and RPM installation require device testing.

## 0.2.0 — consolidated preview

- Device-aware notch inset and landscape avoidance; optional Gecko-native toolbar
  auto-hide while keeping a fixed viewport during scroll gestures.
- Same-origin HTTPS icon discovery in the manager, bounded raster decoding and
  fixed-size RGBA handover; versioned launcher icons and monogram fallback.
- Expandable app settings, rename, icon refresh/reset, JavaScript, all-cookie
  blocking, optional tracking protection, notch and navigation preferences.
- Session-locked private-data migration, clear-data and remove/erase actions,
  with all home operations performed as defaultuser.
- Copy sanitised link, desktop/mobile request, retry and diagnostics menu.
- Preserve runtime permissions; manager Internet and four scoped registrar
  methods added. Device build, migration and privacy enforcement remain untested.

## 0.2.1 — viewport and input polish

- Reserve visible toolbar space even in auto-hide mode. Hide toolbar and
  restore overlay while the native input method is visible. Let Gecko manage
  the keyboard margin. No animation or nested scrolling container.
- Clarify the launcher-name input and its optional fallback.
- Optional per-app 60 Hz Gecko rendering setting; default remains normal
  vsync-driven timing. Close and reopen the app to apply.
- Add public-release checklist. No registrar, permission, profile migration,
  cookie or icon-discovery changes.
