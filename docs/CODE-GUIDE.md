# Developer guide: reading and extending WebNest

[User guide](../README.md) · [Security](../SECURITY.md) · [Contributing](../CONTRIBUTING.md)

This guide describes the 0.3.0 RC1 source, not a proposed redesign. The revised candidate retains the security and browsing mechanisms of the initial candidate. Start with the diagram, then follow the entry points below. WebNest is native C++/Qt, QML/Silica, Python and a small JavaScript bridge, not a Python web browser or a shared multi-tab application.

![Administration and runtime architecture](assets/architecture.svg)

## 1. Repository map

| Path | Responsibility / where to begin |
| --- | --- |
| [`src/main.cpp`](../src/main.cpp) | Shared executable entry point, identity and preflight, C++ QML backends, app lifecycle. Start at `main()`, then `Manager`, `BrowserActions`. |
| [`src/language.h`](../src/language.h), [`translations/`](../translations) | Choice of the interface language and the catalogues; see [Interface languages](LANGUAGES.md). |
| [`src/icondiscovery.h`](../src/icondiscovery.h) | `IconDiscovery`: bounded HTTPS discovery, manifest/favicon candidates and raster conversion in the unprivileged manager. |
| [`qml/Manager.qml`](../qml/Manager.qml) | Main form, app list, expandable settings, confirmation flow and status. |
| [`qml/Runtime.qml`](../qml/Runtime.qml) | Per-app `ApplicationWindow`, native covers, page stack and fail-closed initial page. |
| [`qml/Browser.qml`](../qml/Browser.qml) | Single Gecko `WebView`, viewport, toolbar, link confirmation, native picker/stack integration, sharing, zoom and preferences. |
| [`qml/AdBlock.js`](../qml/AdBlock.js) | Frame script of the optional advert blocking: cancels requests to listed advertising hosts and hides the emptied spaces. |
| [`qml/ExternalLinks.js`](../qml/ExternalLinks.js) | Top-level frame hook for external link candidates in restricted navigation mode. |
| [`tools/webnestctl`](../tools/webnestctl) | Registry operations, input schema, generated files, ownership and locking, private-profile workers, lifecycle CLI. Main entry: `main()`; core: `Registry`. |
| [`registrar/registrar.py`](../registrar/registrar.py) | On-demand root D-Bus service; `Registrar.authorize`, `perform`, typed management methods. |
| [`registrar/`](../registrar/) | D-Bus activation, system bus ACL and PolicyKit action. Security-sensitive configuration. |
| [`permissions/`](../permissions/) | Manager-only registry/service grants and minimal Gecko resource profile. Sailjail adds its own platform policy. |
| [`harbour-webnest.desktop`](../harbour-webnest.desktop) | Manager launcher and Sailjail identity. |
| [`harbour-webnest.pro`](../harbour-webnest.pro), [`rpm/harbour-webnest.spec`](../rpm/harbour-webnest.spec), [`build.sh`](../build.sh) | Native build, installed file layout, dependencies, post-install / pre-uninstall lifecycle, pinned container. |
| [`tools/build_openrepos.py`](../tools/build_openrepos.py) | Historical filename; now also stages GitHub/Harpoon release artefacts. Does not publish or install. |
| [`tools/assemble_bundle.py`](../tools/assemble_bundle.py) | Optional local six-engine-RPM + WebNest kit; header and approved-hash validation, no engine download. |
| [`RELEASE-FILES.txt`](../RELEASE-FILES.txt) | Explicit staging allowlist. Add new public source/docs here or they will not enter the staged archive. |
| [`tests/`](../tests/) | Python registry, authorisation, bundle, staging tests and JS navigation tests. See section 8. |

## 2. Trust boundaries

| Component | Privilege / data | Expected restriction |
| --- | --- | --- |
| Manager | Device-owner process, distinct `org.webnest.Manager` identity | Read registry metadata; dedicated system D-Bus methods; Internet for icons; no peer profile access. |
| Registrar | Root, activated on system D-Bus | Fixed methods/paths/permission allowlist; authenticate and validate each request; no arbitrary shell or remote image decoding. Not independently audited. |
| Owner worker | Device-owner UID after privilege drop | Prepare synthetic fixtures, migrate/erase scoped private data, verify session locks. Keep user-tree operations out of the root context. |
| Generated app | Ordinary user process, unique `org.webnest.<ID>` identity | Sailjail enforces profile; Internet and minimal Gecko resources, plus chosen optional permissions; no explicit registrar grant. |
| Website / engine | Web content inside one embedding | Gecko origin protections and OS sandbox apply. Neither is a guarantee against engine vulnerabilities or all inter-app communication. |

The manager's capability is not secret from unsandboxed owner code. The non-interactive active-owner policy is a compatibility compromise following the failed fresh-authentication path. See [SECURITY.md](../SECURITY.md) for the specific risk and [registration redesign](REGISTRATION-REDESIGN.md) for alternatives. Do not add root capabilities to the browser to make features work.

## 3. Creation and registration

```mermaid
sequenceDiagram
    actor U as User
    participant M as Manager.qml / Manager
    participant R as Root registrar
    participant G as Registry / owner worker
    participant L as Sailfish launcher
    U->>M: Name, HTTPS URL, JS, icon choice
    M->>R: Add (typed D-Bus method)
    R->>R: Owner UID + capability + PolicyKit + UID recheck
    R->>G: Locked registry create
    G->>G: Generate ID, files and owner fixtures
    G->>L: Publish desktop entry last
    R-->>M: App ID or error
    opt Discover website icon
        M->>M: Fetch and decode in manager
        M->>R: SetIcon (bounded raw pixels)
    end
    M-->>U: Open app from launcher
```

1. `Manager.qml` collects settings. `Manager::add()` trims input and falls back to the hostname for an empty name. `Manager::call()` sends the capability and typed arguments asynchronously on the system bus. `Manager::apps()` reads registration JSON for the list; ordinary **Refresh app list** is not privileged.
2. The service is `org.webnest.Registrar1`, object `/org/webnest/Registrar1`. Its D-Bus activation file launches Python in isolated mode as root. `authorize()` checks the caller UID, capability and affirmative PolicyKit result, then rechecks UID. `perform()` serialises registry operations. Denial/timeout must not mutate state.
3. `Registry.create()` generates `W` plus twenty lower-case hexadecimal characters, validates metadata, writes the copied executable, QML, site record, icon, permission profile and registry entry, and publishes the desktop launcher only after preparation. Atomic individual writes and rollback are useful but not equivalent to an atomic multi-file transaction. `run_owner_worker()` delegates owner-side tasks. `Registry.refresh()`/`upgrade_installed()` regenerate installed payloads without replacing existing IDs or profiles, skipping active wrappers.
4. Icon discovery runs only in the manager, outside the root service. The registrar accepts bounded raw pixels and encodes the icon locally; failed discovery leaves the deterministic monogram. Avoid introducing remote HTML execution or decoding under root.

### Registrar methods

| Method | Operation |
| --- | --- |
| `Add` | Register one app; returns its generated ID. |
| `Configure` | Validate and update name and settings for an existing ID. |
| `SetIcon` | Update a bounded raster icon; empty bytes select the letter icon. |
| `Sync` | Repair/update existing registrations and fixtures. |
| `ClearData` | Clear that app's browser profile, not its launcher. |
| `Remove` | Close and remove selected registration, retain private data. |
| `Erase` | Close and remove registration and selected private data. |

Do not accept free-form commands, filesystem paths, shell fragments or permission names from the UI. Preserve method ACLs and typed, bounded validation. Do not use these methods as a general public scripting interface.

## 4. Generated application startup

Follow `main()` in `src/main.cpp`. The executable and `QCoreApplication` identity distinguish the manager from a generated runtime. The program rejects unexpected organisation/application names or app-data paths. The runtime reads its root-owned `site.json`, checks close requests, checks `jailSanity()` (NoNewPrivs and seccomp), obtains its private session lock, reads its fixture manifest, runs synthetic access probes and prepares persistent profile storage. The resulting `siteReady` and failure information are passed to QML. `Runtime.qml` selects `Browser.qml` only when the checks pass; otherwise it displays the native failure page without importing the Gecko view.

`Browser.qml` imports `SailfishNext153.WebView 1.0` and `SailfishNext153.WebEngine 1.0`. It keeps a single WebView and reserves actual viewport space for visible native controls, cutouts and the foreign-host strip. `Runtime.qml` exposes the native page stack so WebView picker dialogue boxes can open; `findNativeStack()` retrieves it. The app opens its configured homepage each launch, rather than restoring its last URL. Gecko retains profile state separately.

For external links, read `BrowserActions::sameSite()`, `canNavigateInside()`, `httpsHostLabel()`, and `Browser.qml`'s `confirmExternal()`, `checkNavigation()`, `dispatchExternal()` and `returnToSite()`. Restricted mode uses the frame bridge plus native navigation fallback; the fallback can arrive after a request begins. Cross-domain mode lets native HTTPS navigation proceed, including sign-in redirects. The link hook is not a firewall or a replacement for origin checks. `Qt.openUrlExternally` sends the user-confirmed destination to the system dispatcher. Sharing uses a lazy-loaded `Sailfish.Share` action; failures should not prevent browsing.

## 5. Files and persistent state

`<ID>` denotes a generated W-prefixed ID, not the app's display name. `<id-lower>` is its lower-case spelling (the executable and launcher use lower-case). Check `Registry.paths()` and `main.cpp` for the exact canonical paths; do not derive them from a website name or URL.

| Location | Purpose |
| --- | --- |
| `/usr/share/webnest-registry/<ID>.json` | Root-owned registration metadata; readable by manager. |
| `/usr/share/webnest-registry/` | Icon revisions and registry bookkeeping. |
| `/usr/bin/harbour-webnest-<id-lower>` | Separate copied native executable. |
| `/usr/share/harbour-webnest-<id-lower>/` | Site record, generated QML and scoped close marker. |
| `/usr/share/applications/harbour-webnest-<id-lower>.desktop` | Launcher including Sailjail identity/permissions. |
| `/etc/sailjail/permissions/harbour-webnest-<id-lower>.profile` | Minimal app-specific Gecko resource grants and optional transfer-engine additions. |
| `~/.local/share/org.webnest/<ID>/` | Private app data; persistent browser profile below `engine-cache/org.webnest/<ID>/.mozilla`. |
| `~/.config/org.webnest/<ID>/`, `~/.cache/org.webnest/<ID>/` | Private settings, cache locations, session/fixture bookkeeping. |
| `/usr/share/harbour-webnest/registrar-key` | Per-device management capability; initialised at installation. Not a source file, password or cryptographic guarantee. Never publish it. |

The registry schema version in `tools/webnestctl` is distinct from the RPM version. Profile migration moves an old cache-based profile into persistent private data; `migrate_private()` checks for conflicting paths and refuses unsafe migration. Test on disposable profiles. Root registry operations and owner file operations are deliberately separated; never use broad recursive operations on an arbitrary home path.

## 6. Changing settings or permissions

The schema is anchored in `OPTIONS_DEFAULTS`, `OPTIONAL_PERMISSIONS`, `FILE_GRANTS`, `validate_options()`, `parse_options()` and `permissions_for()` in `tools/webnestctl`. Defaults: optional device grants false, `frameRate=-1` (display-driven), `pageZoom=textZoom=100`, `coverMode="private"`, `pickerCompatibility=false`, `allowExternalNavigation=false`. Core name/URL/JS/cookie/tracking/notch/immersive fields are validated separately. The configuration options JSON is bounded and must contain exactly the accepted option keys for a complete update.

When adding a setting, update the validation/defaults and compatibility migration first, then the QML manager's options object, C++ runtime context, and QML consumption; test serialisation, default, scope, rejection of invalid values and revocation. For a permission, also review the actual Sailjail grant and any transitive access, fixture expectations, descriptions, and opt-in confirmation. Preserve the minimal runtime profile; importing the entire stock `WebView.permission` would broaden access. Settings changes apply on relaunch. A browser preference is a request to Gecko, not an OS permission.

## 7. Lifecycle and package management

- `close_request()` creates a root-owned per-ID request marker; the selected runtime polls it and quits cooperatively. `wait_closed()` and `check_owner_session()` guard profile use. `remove_registered()` validates expected files and removes only that ID; failure to close must not delete the active profile. No blanket kill of similarly named processes.
- `erase_private()` deletes selected profile or all selected private directories as owner, with path/session checks. `Registry.remove()` handles system registration metadata. Removing a launcher alone retains data. The UI does not restore retained IDs automatically.
- `%post` in the RPM calls `init-key` and `upgrade-installed`; `%preun` invokes `cleanup-generated` only on final removal. This is not native per-wrapper package removal. Each generated launcher is not an independently installed RPM, so launcher-grid × is unsupported. Lifecycle, interruption and recovery need independent tests.
- Avoid changing the privileged layer or RPM dependency floor in an interface-only patch. Rebuild and publish a new tag/version if shipping changed executable content; never silently replace an old binary.

## 8. Tests and development loop

From the repo root:

```sh
python3 -m unittest discover -s tests -v
node tests/test_external_links.js
sh -n build.sh
```

| Test file | What it checks |
| --- | --- |
| `test_registry.py` | Temporary-root creation/rollback, fixed grants, IDs, icon operations, migration, fixtures, deletion and close/lifecycle guards. |
| `test_authorization.py` | Mocked bus, UID/capability and affirmative PolicyKit decision, denial/timeout/recheck. |
| `test_bundle.py` | Local kit validation, complete package set, approved hashes, version, architecture and traversal rejection. |
| `test_release_stage.py` | Project URL, RPM metadata, requirements and allowlisted source snapshot. |
| `test_external_links.js` | JavaScript interception behaviour with a simulated page context. |

On macOS, test fixture paths must start from a canonical temporary root (`Path(self.tmp.name).resolve()`) because `/var` can resolve through `/private/var`. Fix the test setup, not production symlink protection. Validate QML syntax with a Qt 5 parser, compile using `sh build.sh` with Docker running, and test against Sailfish's actual Qt 5.6/Silica/Gecko modules. Local tests do not prove live D-Bus authorisation, OS sandbox behaviour, compositor behaviour or hardware permissions. See [device test plan](DEVICE-TESTS.md).

## 9. Where contributions would help most

- Replace or independently review the root registrar without sacrificing per-app Sailjail identities; native launcher-grid removal is a related problem. See [redesign notes](REGISTRATION-REDESIGN.md).
- Coordinate with the ESR153 upstream maintainers on security fixes, matched packages and updates; test dependency resolution on a stock-only ARM64 device.
- Review effective inter-app IPC, shared services, permissions, foreground picker handling, OAuth flows, external dispatch, media capture and downloads. Preserve fail-closed behaviour and use disposable fixtures.
- Simplify synthetic startup checks and lifecycle recovery; improve code structure and test coverage without assuming tests are a security audit.

The maintainer uses the app personally but does not promise ongoing support. Forks, architectural replacements and independently maintained derivatives are encouraged under the MIT licence.
