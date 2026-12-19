<p align="center"><img src="icons/172x172/harbour-webnest.png" width="104" alt="WebNest icon"></p>
<h1 align="center">WebNest</h1>
<p align="center">Give a website its own place on your Sailfish phone.</p>
<p align="center"><strong>Sailfish OS 5.2 · ARM64 · MIT · 0.3.0 RC1</strong></p>

[Installation](#installation) · [Using WebNest](#using-webnest) · [Settings](#per-app-settings) · [How it works](#how-it-works) · [Security](#security-and-known-limitations) · [Development](#development)

WebNest turns HTTPS websites into separate, native-feeling Sailfish applications. Each has a launcher icon, its own browser profile, individual settings and a distinct Sailjail identity. Open a publication, an interactive service such as ChatGPT, or a personal dashboard directly from the app grid, without mixing their browsing sessions.

> **Personal project / early release candidate.** I built WebNest primarily for my own use and use it myself. Feedback is welcome, but there is no commitment to active maintenance, timely security updates or support. Anyone who wants to reuse the idea or MIT-licensed code, improve it, or maintain a fork is encouraged to do so. The privileged registrar and community browser engine have unresolved security issues. This is not a security-audited product; do not rely on it for high-risk or sensitive browsing. Read [Security](SECURITY.md) and [Dependencies](docs/DEPENDENCIES.md) before installing a candidate.

![WebNest architecture: separate application identities and profiles, with explicit shared-resource grants and a distinct administration path](docs/assets/silos.svg)

## Installation

**Initial target:** Sailfish OS 5.2 on ARM64 (`aarch64`), developed on a Jolla Phone (2026). Other devices and firmware versions have not been validated. WebNest uses the community Gecko **ESR153** embedding; the stock browser engine alone is insufficient. It does not replace the stock browser. The community engine is not bundled in the WebNest RPM.

1. Read the [engine security warning and dependency guide](docs/DEPENDENCIES.md). Install the six compatible ESR153 runtime components from a trusted upstream source. If the upstream publisher's repository is enabled, Sailfish's normal package manager can resolve them automatically. Otherwise the six RPMs must be installed together using the manual procedure in that guide. **Harpoon alone is not a dependency repository.** Do not bypass dependency or trust checks.
2. Install [Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon/releases) for the correct Sailfish version and architecture. Its installation instructions are [here](https://github.com/JuhaniLehtimaeki/Harpoon#installing). Review any system prompt for third-party software installation.
3. Open Harpoon, pull down **Add app**, and enter `https://github.com/newuser124531/webnest`. For a published release candidate, enable pre-releases for this app and check again. Install only a release you have reviewed and trust. Draft releases will not appear.
4. Alternatively, download the matching `harbour-webnest-…aarch64.rpm` from [GitHub Releases](https://github.com/newuser124531/webnest/releases), open the downloaded RPM and confirm the system installation. If dependencies are missing, follow the dependency guide rather than forcing installation.
5. Open **WebNest** from the app grid. It is the manager, not the browser itself. All normal app creation and configuration take place here; no terminal commands are required for those operations.

See [the full installation guide](docs/DEPENDENCIES.md) for the six individual package names, links, versions, manual local installation and troubleshooting. [Harpoon guide](docs/HARPOON.md) covers release tracking, verification and updates. A public pre-release is not an assurance of security or maintenance; the unresolved [release gates](RELEASE-CHECKLIST.md) still apply.

## Using WebNest

**Language:** WebNest’s own interface and messages follow the system language, or the language chosen with the **Interface language** button of the manager, with translations into 46 languages besides the British English source; see [Interface languages](docs/LANGUAGES.md). Native Sailfish components, Gecko-generated messages and website content follow their own settings; WebNest does not override the system locale or the engine’s website language preferences.

![Illustrated workflow: add, configure and launch a web app, then remove it from the manager](docs/assets/lifecycle.svg)

### Add a website

1. Open WebNest and tap **Add web app**.
2. Enter its **HTTPS address**, such as `https://chatgpt.com/` or `https://example.org/`. The configured start address cannot contain embedded credentials, a query string or a fragment.
3. Enter **App name (shown in launcher)**, or leave it blank to use the hostname.
4. Enable **Allow website JavaScript** if the site needs it. Enable **Find website icon** to discover a public site icon; disable it to use a generated letter icon without icon-discovery requests.
5. Tap **Add app** and wait for the result. The launcher entry is generated automatically. Open it from the Sailfish app grid.
6. For additional settings, return to WebNest and tap the app's row to expand it. Close the generated app completely before saving changes. Tap **Save settings** and, when requested, tap **Confirm settings changes**. Reopen the generated app to apply them.

### Sign in to websites

Interactive sites often need JavaScript, and many sign-in systems use another hostname. For example, ChatGPT may navigate to a different authentication domain.

- Close the generated app, expand its settings in WebNest, turn on **Allow JavaScript** and **Open other websites inside this app**, and save/confirm. Keep **Block all cookies** off when you need a login.
- Reopen the app and sign in. Check the hostname shown in the native strip whenever you visit another site. Other HTTPS sites use the same app profile and existing app-wide permissions; this is not a restricted list of trusted identity providers.
- After authentication, you can close the app, turn cross-domain navigation off, save and reopen it. Leave it on if legitimate subsequent sign-in/refresh flows require it. Third-party cookie restrictions or pop-up-based authentication may still cause problems.

Your login is intended to persist in this app's private browser profile, even when a full close returns the next launch to its configured homepage. WebNest does not restore the last visited page. It does not intentionally share cookies with other wrappers or the stock browser.

### Select files, photos or downloads

A site's attachment control does not itself grant Sailfish filesystem access. In WebNest, grant only the directory that holds the intended file (for example **Photos / Pictures** for photographs, **Documents** for documents, or **Downloads** for downloaded files). Enable **Media library index** if the native picker needs indexed items; this may expose metadata beyond the selected folder. Save/confirm and relaunch. Select only a file you intend to send to that site.

If tapping Browse still does nothing, check JavaScript and the installed picker component. **File picker compatibility** is an opt-in workaround for Gecko's background-picker restriction; enable it only if necessary and only alongside a shared-file permission. It does not grant storage access or upload anything automatically. To test a picker without a real upload, use the [MDN file input demonstration](https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/input/file) with a disposable file. Revoke unneeded grants afterwards.

Enable **Downloads** for the app's native download actions; this grants shared Downloads and transfer-engine access. Native downloads, hardware capture and particular sites depend on the backend and still need wider device testing. Use the browser menu's **Share page link** to invoke the native share UI; it asks before sharing the full URL, potentially including private parameters.

### Remove or clear an app

Open WebNest, expand the app's settings, and scroll to **Data and removal**. The actions require a second confirmation tap.

| Action | Result |
| --- | --- |
| Clear browsing data | Deletes that app's browser profile (cookies, local website storage, login); keep its launcher. Close the app first. |
| Remove launcher only | Removes the generated registration and launcher while retaining its private data. |
| Remove app and erase data | Removes the registration and that app's private storage. |

Removal asks the selected runtime to close cooperatively and refuses if it cannot safely release its session. Other wrappers should not be closed or erased. If removal fails, close that wrapper and retry. Retained private data is **not automatically reattached** when you create a new app, since new apps receive new IDs. Shared downloads and remote website data are not erased by these actions. There is no secure-overwrite guarantee.

**Native launcher-grid × removal of an individual wrapper is not implemented.** Do not uninstall the WebNest manager to delete one wrapper. Final manager RPM removal attempts to remove all generated registrations and retains private data; recovery on reinstall is not automatic. Upgrade directly rather than uninstalling first.

## Per-app settings

The manager provides persistent defaults. Close the selected app before saving and restart it to apply them, particularly when changing permissions.

| Setting | What it does / default |
| --- | --- |
| App name, website icon | Rename launcher; fetch public website icon or use generated letters. |
| Avoid display notch | Reserves device cut-out space (on by default). |
| Auto-hide navigation | Hides native navigation during scrolling; reveal via opposite scroll or floating menu (off by default). |
| Cover mode | **Private** icon/name (default), **Page preview** (native window thumbnail, may be blank), **Minimal** name/domain. Preview may reveal sensitive page content. |
| Max frame rate | Gecko's display-driven timing; turn off to specify 15–240 FPS. Actual FPS depends on device/engine; try 60 if a complex site lags. |
| Page scale / Text size | Independent defaults from 50–200%, normally 100%; pinch zoom and session-only menu adjustments are also available. |
| Open other websites inside this app | Allow cross-domain HTTPS navigation and redirects; off by default. Otherwise ask before sending external links to the system browser. |
| Allow JavaScript | Off when creating a new app unless selected. Many modern sites require it. |
| Block all cookies | Off by default; third-party cookie blocking is requested regardless. Blocking all cookies can prevent sign-in. |
| Enhanced tracking protection | Request Gecko tracking protection; off by default and may break sites. No separate ad-blocking/filter-list engine. |
| File picker compatibility | Off by default; requires a shared-file grant, relaxes the background dialogue-box safeguard. |

### Optional device permissions

These are Sailjail grants for the **entire app process**, not single-file authorisation or a separate sandbox per website within one wrapper. All optional permissions are off by default. Actual effective permissions depend on the OS policy, including transitive grants.

| Permission | Scope |
| --- | --- |
| Downloads | Read/write shared Downloads; native transfer engine and shared transfer metadata. |
| Photos / Pictures | Read/write shared Pictures. |
| Documents | Read/write shared Documents. |
| Video files / Music files | Access to the corresponding shared directories. |
| Media library index | Indexed names and metadata, potentially beyond enabled folders; not itself a file-content grant. |
| Audio playback | OS Audio permission; may also expose recording at the OS level. |
| Microphone / Camera | Request hardware capture access; individual web prompts and Gecko support also matter. Not fully validated on hardware. |

Location, contacts and account permissions are not requested by design. Internet access is required for websites and is granted by default; it may reach local network services as well as public servers. Use the smallest set of grants that makes an app useful.

### Browser controls

The compact bottom bar provides back, forward, homepage, reload and menu. The menu offers auto-hide navigation, copy link (without query/fragment), mobile/desktop site request, open in system browser (confirmation), share link (confirmation) and session-only page/text adjustments. Persistent defaults live in WebNest's manager. There is no reader-mode extraction, configuration export/import or cloud synchronisation.

## How it works

WebNest is a C++/Qt and Sailfish Silica/QML manager and runtime, with a small Python system registrar and a shared community Gecko embedding. It creates a separate launcher and identity for each registered website. Sailjail, not WebNest's JavaScript, enforces the OS permissions. Runtime preflight checks must pass before Gecko loads.

![Administration path and independent runtime startup path](docs/assets/architecture.svg)

The manager reads registration metadata and sends narrowly defined requests to the on-demand root registrar. The registrar validates inputs, authorises the caller, writes fixed system metadata and delegates private storage work to the device owner. The generated runtime is an ordinary user process; it has its own profile, no explicit registrar grant and no default shared-folder access. Multiple wrappers use the same installed engine libraries, not the same cookie jar. See the [code and architecture guide](docs/CODE-GUIDE.md) for file-by-file entry points, storage paths, trust boundaries, startup, lifecycle, settings schema, tests and contribution ideas.

## Security and known limitations

**Isolation is useful but not absolute.** Development tests demonstrated separation of selected synthetic files and cookies across two apps on one phone. They do not prove complete IPC, network or filesystem isolation, immunity to Gecko vulnerabilities or protection from root/unsandboxed same-user code. Shared directories, OS services and network access may allow communication. A cross-domain wrapper gives all its visited sites the same OS grants.

**Privileged registrar:** the current service runs as root to create and remove system launchers and permission definitions. It accepts a fixed set of typed operations and checks owner UID, a locally generated capability and PolicyKit's active-owner policy; it does not accept arbitrary shell commands. However, the capability is readable by unsandboxed owner processes and the active-owner policy does not require fresh authentication. Such a process may invoke the permitted administrative operations, including destructive ones, without asking. This is a known release blocker, not evidence of an observed breach. A native OS-mediated replacement or independent security review is needed.

**Browser dependency:** the community port's newest verified ARM64 package listing was 153.2.0 on 30 November 2026, while Mozilla released 153.8.0 with further fixes on 24 November. A current patched Sailfish build or documented backports and a maintenance path have not been verified. The RPM's version floor means compatible, not safe. Do not confuse a personal project or pre-release label with a security guarantee.

**Privacy:** no WebNest account, cloud service or intentional telemetry endpoint is implemented. Sites, OS services and the engine have their own behaviour; icon discovery contacts the website; metadata is locally readable outside the sandbox; profiles are not an encrypted vault. See [Privacy](PRIVACY.md), [Security](SECURITY.md) and [release checklist](RELEASE-CHECKLIST.md). Use disposable test data, not valuable accounts, when evaluating this candidate.

## Development

Start with [Code guide](docs/CODE-GUIDE.md), [Contributing](CONTRIBUTING.md), [Device tests](docs/DEVICE-TESTS.md) and [build/release instructions](START-HERE.md). The project uses an ARM64 Sailfish Docker builder, pinned in `build.sh`. Python registry/authorisation/release tests and JavaScript navigation tests run locally; actual Qt/Silica/Gecko integration needs a Sailfish device. For a bug report, include OS version, architecture, WebNest/engine versions and a sanitised reproduction. Do not post credentials, cookies, capabilities or personal logs. See the [security reporting guidance](SECURITY.md).

Source is MIT licensed ([LICENSE](LICENSE)); contributions and forks are welcome. Thanks to the Sailfish/Sailjail, Silica/Qt, Mozilla, community Gecko port ([aviarus / smatkovi](https://github.com/smatkovi/gecko-dev)) and [Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon) developers. Their software and any website names/icons retain their own licences and marks. WebNest is an independent project, not endorsed by Jolla or any wrapped site.
