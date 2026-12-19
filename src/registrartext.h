#pragma once
#include <QCoreApplication>
#include <QString>

// The root registrar (Python) replies in English. The manager translates the
// replies it knows; anything else is shown as received.
namespace {
const char *const registrarMessages[] = {
    QT_TRANSLATE_NOOP("Registrar", "Active-owner authorisation was not approved. No changes made."),
    QT_TRANSLATE_NOOP("Registrar", "App and private data removed. Use Repair registrations if checks need updating."),
    QT_TRANSLATE_NOOP("Registrar", "App did not close safely. No data removed; close it and retry."),
    QT_TRANSLATE_NOOP("Registrar", "App profile still in use; no data removed"),
    QT_TRANSLATE_NOOP("Registrar", "Both old and new profiles exist; neither changed"),
    QT_TRANSLATE_NOOP("Registrar", "Browsing data cleared. You will need to sign in again."),
    QT_TRANSLATE_NOOP("Registrar", "Caller disconnected or changed. No changes made."),
    QT_TRANSLATE_NOOP("Registrar", "Close the web app before migrating its profile"),
    QT_TRANSLATE_NOOP("Registrar", "Close the web app completely before clearing data"),
    QT_TRANSLATE_NOOP("Registrar", "Close this web app completely before changing settings or data"),
    QT_TRANSLATE_NOOP("Registrar", "Could not drop worker privileges"),
    QT_TRANSLATE_NOOP("Registrar", "Expected exactly 172 x 172 RGBA pixels"),
    QT_TRANSLATE_NOOP("Registrar", "Icon revision must change"),
    QT_TRANSLATE_NOOP("Registrar", "Identity and URL cannot be changed"),
    QT_TRANSLATE_NOOP("Registrar", "Identity collision; retry"),
    QT_TRANSLATE_NOOP("Registrar", "Incomplete application options"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid WebNest application ID"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid cover mode"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid external navigation option"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid generated cover icon"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid generated icon file"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid generated launcher"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid generated runtime file"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid icon dimensions"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid icon revision"),
    QT_TRANSLATE_NOOP("Registrar", "Interface language saved. It applies the next time WebNest and each web app are opened."),
    QT_TRANSLATE_NOOP("Registrar", "Invalid installed metadata"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid interface language"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid options payload"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid picker compatibility option"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid registered icon"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid registrar capability"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid registrar capability file"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid registration token"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid session lock"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid test manifest"),
    QT_TRANSLATE_NOOP("Registrar", "Invalid worker operation"),
    QT_TRANSLATE_NOOP("Registrar", "Launcher and private app data removed."),
    QT_TRANSLATE_NOOP("Registrar", "Launcher icon updated."),
    QT_TRANSLATE_NOOP("Registrar", "Launcher removed. Private browsing data retained."),
    QT_TRANSLATE_NOOP("Registrar", "Launcher removed; private data retained. Repair checks from WebNest if needed."),
    QT_TRANSLATE_NOOP("Registrar", "Maximum of 64 registered apps"),
    QT_TRANSLATE_NOOP("Registrar", "Name must contain 1-64 printable characters; no backslashes or surrounding whitespace"),
    QT_TRANSLATE_NOOP("Registrar", "Only the device owner may manage web apps."),
    QT_TRANSLATE_NOOP("Registrar", "Picker compatibility requires an explicit shared-file grant"),
    QT_TRANSLATE_NOOP("Registrar", "Ready. Apps, private profiles and isolation checks updated."),
    QT_TRANSLATE_NOOP("Registrar", "Ready. Close open web apps and use Repair registrations to update them."),
    QT_TRANSLATE_NOOP("Registrar", "Refusing to replace an unexpected launcher"),
    QT_TRANSLATE_NOOP("Registrar", "Refusing to replace unrelated file"),
    QT_TRANSLATE_NOOP("Registrar", "Registrar access denied."),
    QT_TRANSLATE_NOOP("Registrar", "Settings saved. Open the app again."),
    QT_TRANSLATE_NOOP("Registrar", "Start address reset to the registered address."),
    QT_TRANSLATE_NOOP("Registrar", "Start address saved. It applies the next time the app opens."),
    QT_TRANSLATE_NOOP("Registrar", "The start address must stay on the registered website"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected QML file; nothing removed"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected file in generated app directory; nothing removed"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected generated file; nothing removed"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected launcher; nothing removed"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected launcher; repair first"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected legacy picker observer; not removed"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected lifecycle marker; refusing changes"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected private start address file"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected registration fields"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected runtime profile; repair first"),
    QT_TRANSLATE_NOOP("Registrar", "Unexpected test manifest symlink"),
    QT_TRANSLATE_NOOP("Registrar", "Unknown application option"),
    QT_TRANSLATE_NOOP("Registrar", "Unknown registered app"),
    QT_TRANSLATE_NOOP("Registrar", "Unsafe private config path"),
    QT_TRANSLATE_NOOP("Registrar", "Unsafe private data path"),
    QT_TRANSLATE_NOOP("Registrar", "Unsafe private path; nothing deleted"),
    QT_TRANSLATE_NOOP("Registrar", "Unsafe profile location; original retained"),
    QT_TRANSLATE_NOOP("Registrar", "Unsupported device account"),
    QT_TRANSLATE_NOOP("Registrar", "Use a DNS hostname with the standard HTTPS port"),
    QT_TRANSLATE_NOOP("Registrar", "Use an ASCII HTTPS URL without whitespace or backslashes"),
    QT_TRANSLATE_NOOP("Registrar", "Use https://host/path without credentials, query or fragment"),
    QT_TRANSLATE_NOOP("Registrar", "WebNest package removal is in progress. No changes made."),
};
// Messages followed by a variable part, translated on their own.
const char *const registrarPrefixes[] = {
    QT_TRANSLATE_NOOP("Registrar", "Private-storage worker failed: "),
    QT_TRANSLATE_NOOP("Registrar", "System authorisation failed at "),
    QT_TRANSLATE_NOOP("Registrar", "Invalid numeric option: "),
    QT_TRANSLATE_NOOP("Registrar", "Invalid permission option: "),
    QT_TRANSLATE_NOOP("Registrar", "Invalid registered option: "),
    QT_TRANSLATE_NOOP("Registrar", "Unsafe system directory: "),
};

QString registrarText(const QString &message) {
    QString text = message.trimmed();
    if (text.startsWith(QStringLiteral("WebNest: "))) text = text.mid(9);
    for (const char *m : registrarMessages)
        if (text == QLatin1String(m)) return QCoreApplication::translate("Registrar", m);
    for (const char *p : registrarPrefixes)
        if (text.startsWith(QLatin1String(p)))
            return QCoreApplication::translate("Registrar", p) + registrarText(text.mid(int(qstrlen(p))));
    return text;
}
}
