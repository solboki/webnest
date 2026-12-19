#pragma once
#include <QString>
#include <QStringList>

// Interface languages besides the British English source. The codes and the
// matching rules are those of DeejayFish; one .ts file per code.
namespace {
const char *const interfaceLanguages =
    "ar eu bn bg ca zh-Hans zh-Hant zh-HK yue hr cs da nl et fi fr gl de el he hi hu id it ja ko "
    "lv lt ms nb fa pl pt ro ru sr sk sl es sw sv th tr uk ur vi";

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
    return QString::fromLatin1(interfaceLanguages).split(QLatin1Char(' ')).contains(code) ? code : QString();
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
}
