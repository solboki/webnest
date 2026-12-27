Name: harbour-webnest
Summary: Native website applications for Sailfish OS
Version: 0.3.3
Release: 1
Group: Qt/Qt
ExclusiveArch: aarch64
License: MIT
# Set URL with tools/build_openrepos.py --project-url before staging.
URL: https://github.com/solboki/webnest
Source0: %{name}-%{version}.tar.gz
BuildRequires: pkgconfig(sailfishapp)
BuildRequires: pkgconfig(Qt5Core)
BuildRequires: pkgconfig(Qt5DBus)
BuildRequires: pkgconfig(Qt5Gui)
BuildRequires: pkgconfig(Qt5Network)
BuildRequires: pkgconfig(Qt5Qml)
BuildRequires: pkgconfig(Qt5Quick)
BuildRequires: desktop-file-utils
BuildRequires: qt5-qttools-linguist
Requires: sailfishsilica-qt5
# All six community ESR153 runtime components are required. The standalone
# browser UI is not needed. These are compatibility floors, NOT an assertion
# that this engine revision has current Mozilla security fixes.
Requires: xulrunner-qt5-next153 >= 153.2.0
Requires: qtmozembed-qt5-next153 >= 1.56.0
Requires: embedlite-components-qt5-next153 >= 2.0.0
Requires: sailfish-components-webview-qt5-next153 >= 1.7.0
Requires: sailfish-components-webview-qt5-next153-pickers >= 1.7.0
Requires: sailfish-components-webview-qt5-next153-popups >= 1.7.0
Requires: sailjail
Requires: python3-base
Requires: python3-dbus
Requires: python3-gobject
Requires: polkit

%description
Native WebNest manager and on-demand, restricted system registrar.
Creates unique root-owned launchers and Sailjail profiles. No arbitrary command
execution, setuid program or password storage.

%prep
%autosetup -n %{name}-%{version}

%build
%qmake5
%make_build

%install
%qmake5_install
install -Dm0644 harbour-webnest.desktop %{buildroot}%{_datadir}/applications/harbour-webnest.desktop
install -Dm0644 qml/Manager.qml %{buildroot}%{_datadir}/harbour-webnest/qml/harbour-webnest.qml
install -Dm0644 permissions/harbour-webnest.profile %{buildroot}%{_sysconfdir}/sailjail/permissions/harbour-webnest.profile
install -Dm0644 permissions/runtime.profile %{buildroot}%{_datadir}/webnest-payload/runtime.profile
install -Dm0644 qml/Runtime.qml %{buildroot}%{_datadir}/webnest-payload/Runtime.qml
install -Dm0644 qml/Browser.qml %{buildroot}%{_datadir}/webnest-payload/Browser.qml
install -Dm0644 qml/ExternalLinks.js %{buildroot}%{_datadir}/webnest-payload/ExternalLinks.js
install -Dm0644 qml/AdBlock.js %{buildroot}%{_datadir}/webnest-payload/AdBlock.js
install -Dm0755 tools/webnestctl %{buildroot}%{_bindir}/webnestctl
install -d -m0755 %{buildroot}%{_datadir}/webnest-registry
install -Dm0755 registrar/registrar.py %{buildroot}%{_datadir}/webnest-registrar/registrar.py
install -Dm0644 registrar/org.webnest.Registrar1.service %{buildroot}%{_datadir}/dbus-1/system-services/org.webnest.Registrar1.service
install -Dm0644 registrar/org.webnest.Registrar1.conf %{buildroot}%{_sysconfdir}/dbus-1/system.d/org.webnest.Registrar1.conf
install -Dm0644 registrar/org.webnest.manage-webapps.policy %{buildroot}%{_datadir}/polkit-1/actions/org.webnest.manage-webapps.policy
for size in 86 108 128 172; do
    install -Dm0644 icons/${size}x${size}/harbour-webnest.png %{buildroot}%{_datadir}/icons/hicolor/${size}x${size}/apps/harbour-webnest.png
done

%post
/usr/bin/python3 -I /usr/bin/webnestctl init-key || exit 1
/usr/bin/python3 -I /usr/bin/webnestctl upgrade-installed || exit 1

%preun
if [ "$1" -eq 0 ]; then
    /usr/bin/python3 -I /usr/bin/webnestctl cleanup-generated || exit 1
fi

%files
%license LICENSE
%doc README.md SECURITY.md PRIVACY.md CHANGELOG.md RELEASE-CHECKLIST.md docs/DEPENDENCIES.md
%{_bindir}/harbour-webnest
%{_bindir}/webnestctl
%dir %{_datadir}/harbour-webnest
%dir %{_datadir}/harbour-webnest/qml
%{_datadir}/harbour-webnest/qml/harbour-webnest.qml
%ghost %{_datadir}/harbour-webnest/registrar-key
%{_datadir}/webnest-registrar
%{_datadir}/dbus-1/system-services/org.webnest.Registrar1.service
%{_sysconfdir}/dbus-1/system.d/org.webnest.Registrar1.conf
%{_datadir}/polkit-1/actions/org.webnest.manage-webapps.policy
%{_datadir}/webnest-payload
%dir %{_datadir}/webnest-registry
%ghost %{_datadir}/webnest-registry/.webnest-uninstalling
%ghost %{_datadir}/webnest-registry/language
%{_datadir}/applications/harbour-webnest.desktop
%{_sysconfdir}/sailjail/permissions/harbour-webnest.profile
%{_datadir}/icons/hicolor/*/apps/harbour-webnest.png

%changelog
* Sun Dec 27 2026 Boris Solodki <solboki@solodki.fr> - 0.3.3-1
- Optional advert blocking per app.
- Loading indicator stops once the page is shown.

* Sat Dec 19 2026 Boris Solodki <solboki@solodki.fr> - 0.3.2-1
- Interface translated into 46 languages.
- Interface language button in the manager.

* Sun Dec 06 2026 Boris Solodki <solboki@solodki.fr> - 0.3.1-1
- Navigation toolbar: always visible, auto-hide or always hidden; the
  auto-hiding toolbar overlays the page instead of resizing it.
- Sailfish pull-down menu for navigation at the top of the page.
- Per-app website colour scheme: automatic, light or dark.
- Drop-shaped WebNest icon; fixed French translation contexts.

* Sun Dec 06 2026 Boris Solodki <solboki@solodki.fr> - 0.3.0-1
- Fork solboki/webnest.
- Start addresses may include a query or fragment, kept in the app's private
  data only; new setting to change the start address of an existing app.
- Saving settings closes the app first instead of failing silently.
- Launcher icons in the Sailfish drop shape (square top-left corner).
- French translation; translations are compiled into the executable.

* Mon Nov 30 2026 WebNest contributors - 0.3.0-0.2
- Refine manager text and user-facing registrar messages.
- Update documentation and retain the initial candidate designation.
- No changes to the engine, permissions or authorisation policy.

* Mon Nov 30 2026 WebNest contributors - 0.3.0-0.1
- First publication-preparation candidate; ARM64 only.
- Stage matching source, metadata and checksums; retain private-test authorisation.

* Mon Nov 30 2026 WebNest contributors - 0.2.10-1
- Remove browser picker diagnostics and polish application labels.
- Declare the complete community ESR153 runtime dependency set.
