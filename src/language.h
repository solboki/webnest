#pragma once
#include <QFile>
#include <QFileInfo>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Interface languages besides the British English source. The codes and the
// matching rules are those of DeejayFish; one .ts file per code.
namespace {
const char *const interfaceLanguages =
    "ar eu bn bg ca zh-Hans zh-Hant zh-HK yue hr cs da nl et fi fr gl de el he hi hu id it ja ko "
    "lv lt ms nb fa pl pt ro ru sr sk sl es sw sv th tr uk ur vi";

// Native names for the language selector, in the order of interfaceLanguages.
const char *const interfaceLanguageNames[] = {
    "العربية",
    "Euskara",
    "বাংলা",
    "Български",
    "Català",
    "普通话（简体）",
    "國語（繁體・台灣）",
    "中文（繁體・香港）",
    "粵語",
    "Hrvatski",
    "Čeština",
    "Dansk",
    "Nederlands",
    "Eesti",
    "Suomi",
    "Français",
    "Galego",
    "Deutsch",
    "Ελληνικά",
    "עברית",
    "हिन्दी",
    "Magyar",
    "Bahasa Indonesia",
    "Italiano",
    "日本語",
    "한국어",
    "Latviešu",
    "Lietuvių",
    "Bahasa Melayu",
    "Norsk bokmål",
    "فارسی",
    "Polski",
    "Português",
    "Română",
    "Русский",
    "Српски",
    "Slovenčina",
    "Slovenščina",
    "Español",
    "Kiswahili",
    "Svenska",
    "ไทย",
    "Türkçe",
    "Українська",
    "اردو",
    "Tiếng Việt",
};

bool knownInterfaceLanguage(const QString &code) {
    return QString::fromLatin1(interfaceLanguages).split(QLatin1Char(' ')).contains(code);
}

// Returns the translation for a locale name such as "pt_BR.utf8" or
// "zh_Hant_HK"; an empty string means the English source texts.
QString interfaceLanguage(const QString &localeName) {
    QString name = localeName.section(QLatin1Char('.'), 0, 0).section(QLatin1Char('@'), 0, 0);
    const QStringList parts = name.replace(QLatin1Char('_'), QLatin1Char('-')).toLower().split(QLatin1Char('-'));
    QString code = parts.first();
    if (code == QLatin1String("zh")) {
        if (parts.contains(QStringLiteral("hk")) || parts.contains(QStringLiteral("mo"))) return QStringLiteral("zh-HK");
        if (parts.contains(QStringLiteral("hant")) || parts.contains(QStringLiteral("tw"))) return QStringLiteral("zh-Hant");
        return QStringLiteral("zh-Hans");
    }
    if (code == QLatin1String("no") || code == QLatin1String("nn")) code = QStringLiteral("nb");
    if (code == QLatin1String("iw")) code = QStringLiteral("he");
    if (code == QLatin1String("in")) code = QStringLiteral("id");
    return knownInterfaceLanguage(code) ? code : QString();
}

// Qt does not know every language (Cantonese, for one) and then reports the
// "C" locale: use the system setting itself.
QString systemLocaleName(const QString &qtName) {
    if (qtName != QLatin1String("C")) return qtName;
    for (const char *variable : {"LC_ALL", "LC_MESSAGES", "LANG"}) {
        const QByteArray value = qgetenv(variable);
        if (!value.isEmpty()) return QString::fromLatin1(value);
    }
    return qtName;
}

// The language chosen in the manager: "system", "en" or a code above. The
// registrar keeps it in a root-owned file, with a copy in each generated
// app's own directory, the only system directory its sandbox shows.
QString languagePreference(const QString &path) {
    const QFileInfo info(path);
    QFile file(path);
    if (info.isSymLink() || !info.isFile() || info.size() > 16 || !file.open(QIODevice::ReadOnly))
        return QStringLiteral("system");
    const QString code = QString::fromLatin1(file.readAll()).trimmed();
    return code == QLatin1String("en") || knownInterfaceLanguage(code) ? code : QStringLiteral("system");
}

// Catalogue to load: empty for the English source texts.
QString chosenInterfaceLanguage(const QString &preference, const QString &qtLocaleName) {
    if (preference == QLatin1String("en")) return QString();
    if (preference != QLatin1String("system")) return preference;
    return interfaceLanguage(systemLocaleName(qtLocaleName));
}

// Rows for the selector: code and native name, English first.
QVariantList interfaceLanguageRows() {
    QVariantList rows;
    QVariantMap english;
    english.insert(QStringLiteral("code"), QStringLiteral("en"));
    english.insert(QStringLiteral("name"), QStringLiteral("English"));
    rows.append(english);
    const QStringList codes = QString::fromLatin1(interfaceLanguages).split(QLatin1Char(' '));
    for (int i = 0; i < codes.size(); ++i) {
        QVariantMap row;
        row.insert(QStringLiteral("code"), codes.at(i));
        row.insert(QStringLiteral("name"), QString::fromUtf8(interfaceLanguageNames[i]));
        rows.append(row);
    }
    return rows;
}
}
