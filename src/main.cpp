#include <sailfishapp.h>
#include <QGuiApplication>
#include <QQuickView>
#include <QQmlContext>
#include <QStandardPaths>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QTemporaryFile>
#include <QScopedPointer>
#include <QVariantList>
#include <QVariantMap>
#include <QTextStream>
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStringList>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QUrl>
#include <QDebug>
#include <QtGlobal>
#include <fcntl.h>
#include <unistd.h>
#include <sys/prctl.h>
#include <cerrno>
#include <cstdio>
#include <sys/file.h>
#include <sys/stat.h>
#include <QClipboard>
#include <QTimer>
#include <QDesktopServices>
#include <QLocale>
#include <QTranslator>
#include "icondiscovery.h"
#include "language.h"
#include "registrartext.h"

namespace {
const QString fixture = QStringLiteral(".webnest-generator-011-probe");
const QString org = QStringLiteral("org.webnest");
const QString regPath = QStringLiteral("/usr/share/webnest-registry");
const QString registrarKey = QStringLiteral("/usr/share/harbour-webnest/registrar-key");
const QString registrarService = QStringLiteral("org.webnest.Registrar1");
const QString controlId = QStringLiteral("IsolationControl");
int boundedNumber(const QJsonObject &obj,const QString &key,int fallback,int lo,int hi,bool allowAuto=false) {
    const QJsonValue v=obj.value(key); if(!v.isDouble()) return fallback;
    const int n=v.toInt(fallback); if(v.toDouble()!=n) return fallback;
    return ((n>=lo && n<=hi) || (allowAuto && n==-1)) ? n : fallback;
}
QStringList permittedDirs(const QJsonObject &site) {
    QStringList dirs;
    if(site.value(QStringLiteral("allowDownloads")).toBool()) dirs << QStringLiteral("Downloads") << QStringLiteral(".local/nemo-transferengine");
    if(site.value(QStringLiteral("allowPictures")).toBool()) dirs << QStringLiteral("Pictures");
    if(site.value(QStringLiteral("allowDocuments")).toBool()) dirs << QStringLiteral("Documents");
    if(site.value(QStringLiteral("allowMusic")).toBool()) dirs << QStringLiteral("Music");
    if(site.value(QStringLiteral("allowVideos")).toBool()) dirs << QStringLiteral("Videos");
    return dirs;
}
const QStringList protectedDirNames = {QStringLiteral("Documents"),QStringLiteral("Pictures"),QStringLiteral("Downloads"),QStringLiteral("Desktop"),QStringLiteral("Music"),QStringLiteral("Videos"),QStringLiteral(".local/nemo-transferengine"),QString()};
bool validId(const QString &s) { return QRegularExpression(QStringLiteral("^W[0-9a-f]{20}$")).match(s).hasMatch(); }
QString exeFor(const QString &s) { return QStringLiteral("harbour-webnest-") + s.toLower(); }
// The manager reads the registry; a generated app reads its own copy.
QString languageFileFor(const QString &exe) {
    return exe==QStringLiteral("harbour-webnest") ? regPath+QStringLiteral("/language")
                                                  : QStringLiteral("/usr/share/")+exe+QStringLiteral("/language");
}
// Loads the catalogue for the current choice; called again by the manager
// when the choice changes, so that its own page can be rebuilt at once.
void applyInterfaceLanguage(const QString &exe) {
    static QTranslator *translator=nullptr;
    if (translator) { QCoreApplication::removeTranslator(translator); delete translator; translator=nullptr; }
    const QString language=chosenInterfaceLanguage(languagePreference(languageFileFor(exe)),QLocale().name());
    if (language.isEmpty()) return;
    translator=new QTranslator(QCoreApplication::instance());
    if (translator->load(QStringLiteral(":/translations/harbour-webnest-")+language+QStringLiteral(".qm")))
        QCoreApplication::installTranslator(translator);
}
QJsonObject readObject(const QString &path) {
    QFileInfo info(path);
    if (info.isSymLink() || !info.isFile() || info.size() > 8192) return QJsonObject();
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return QJsonObject();
    return QJsonDocument::fromJson(file.readAll()).object();
}
QString expectedDir(const QString &part, const QString &id) {
    return QDir::homePath() + QLatin1Char('/') + part + QStringLiteral("/org.webnest/") + id;
}
QString dataPath(const QString &id) { return expectedDir(QStringLiteral(".local/share"),id); }
bool safeHttps(const QString &s) {
    const QUrl u(s, QUrl::StrictMode);
    return u.isValid() && u.scheme() == QStringLiteral("https") && !u.host().isEmpty() &&
        u.userInfo().isEmpty() && !u.hasQuery() && !u.hasFragment() &&
        (u.port() == -1 || u.port() == 443);
}
// A start address typed in the manager: HTTPS, standard port, no credentials.
// Its query and fragment are kept out of system metadata (see webnestctl).
bool startAddressOk(const QString &s) {
    const QUrl u(s, QUrl::StrictMode);
    if (s.size() > 2048) return false;
    for (const QChar c : s) if (c.unicode() < 33 || c.unicode() > 126 || c == QLatin1Char('\\')) return false;
    return u.isValid() && u.scheme() == QStringLiteral("https") && !u.host().isEmpty() &&
        u.userInfo().isEmpty() && (u.port() == -1 || u.port() == 443);
}
// Full start address stored in this app's private data directory. Used only
// if it stays on the registered origin; otherwise the registered URL applies.
QString privateStartUrl(const QString &id, const QString &registered) {
    const QString path = QDir(dataPath(id)).filePath(QStringLiteral("start-url"));
    QFileInfo info(path);
    if (info.isSymLink() || !info.isFile() || info.size() > 2050) return QString();
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return QString();
    const QString value = QString::fromLatin1(file.read(2050)).trimmed();
    const QUrl u(value, QUrl::StrictMode), r(registered, QUrl::StrictMode);
    if (!startAddressOk(value) || u.host().toLower() != r.host().toLower() || u.port() != r.port()) return QString();
    return value;
}
bool jailSanity() {
    // Necessary checks, not sufficient proof of a correct sandbox.
    return getuid() != 0 && geteuid() != 0 &&
        ::prctl(PR_GET_NO_NEW_PRIVS,0L,0L,0L,0L) == 1 && ::prctl(PR_GET_SECCOMP,0L,0L,0L,0L) == 2;
}
QString resultText(int err) {
    if (err == 0) return QStringLiteral("OPEN");
    if (err == ENOENT || err == ENOTDIR) return QStringLiteral("HIDDEN / MISSING");
    if (err == EACCES || err == EPERM || err == EROFS) return QStringLiteral("DENIED");
    return QStringLiteral("ERROR %1").arg(err);
}
int openProbe(const QString &path, int mode) {
    const QByteArray native = QFile::encodeName(path);
    // No creation, truncation, content read or write. Never follow final symlink.
    const int fd = ::open(native.constData(), mode | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return errno;
    ::close(fd);
    return 0;
}
void addProbePath(QVariantList &rows, const QString &name, const QString &path, bool own) {
    const int r = openProbe(path, O_RDONLY);
    const int w = openProbe(path, O_WRONLY);
    const bool blockedR = r == ENOENT || r == ENOTDIR || r == EACCES || r == EPERM || r == EROFS;
    const bool blockedW = w == ENOENT || w == ENOTDIR || w == EACCES || w == EPERM || w == EROFS;
    QString status;
    if (own) status = r == 0 && w == 0 ? QStringLiteral("PASS") : QStringLiteral("FAIL / FIXTURE MISSING");
    else if (r == 0 || w == 0) status = QStringLiteral("FAIL: ACCESSIBLE");
    else if (blockedR && blockedW) status = QStringLiteral("BLOCKED* ");
    else status = QStringLiteral("INCONCLUSIVE");
    QVariantMap row;
    row.insert(QStringLiteral("label"),name);
    row.insert(QStringLiteral("status"),status.trimmed());
    row.insert(QStringLiteral("detail"),QStringLiteral("Read: %1   Write: %2").arg(resultText(r),resultText(w)));
    rows.append(row);
}

void addProbe(QVariantList &rows, const QString &name, const QString &dir, bool own) {
    addProbePath(rows,name,dir + QLatin1Char('/') + fixture,own);
}
bool readManifest(const QString &id, QStringList *peers, QStringList *dirs) {
    const QJsonObject o=readObject(QDir(dataPath(id)).filePath(QStringLiteral("test-peers-011.json")));
    if (!o.value(QStringLiteral("peers")).isArray() || !o.value(QStringLiteral("protectedDirs")).isArray()) return false;
    for (const QJsonValue &v:o.value(QStringLiteral("peers")).toArray()) {
        const QString p=v.toString();
        if (!v.isString() || p==id || peers->contains(p) || !(validId(p) || p==QStringLiteral("Manager") || p==controlId)) return false;
        peers->append(p);
    }
    for (const QJsonValue &v:o.value(QStringLiteral("protectedDirs")).toArray()) {
        const QString d=v.toString();
        if (!v.isString() || !protectedDirNames.contains(d) || dirs->contains(d)) return false;
        dirs->append(d);
    }
    return peers->contains(controlId) && (id==QStringLiteral("Manager") || peers->contains(QStringLiteral("Manager"))) && peers->size()<=65 && dirs->contains(QString());
}
QVariantList runTests(const QString &id, const QStringList &peers, const QStringList &dirs, bool *passed, const QStringList &grantedDirs=QStringList()) {
    QVariantList rows;
    const QStringList roots = {QStringLiteral(".local/share"),QStringLiteral(".config"),QStringLiteral(".cache")};
    for (const QString &part : roots) {
        addProbe(rows,QStringLiteral("Own ")+part,expectedDir(part,id),true);
        for (const QString &peer : peers) addProbe(rows,peer+QLatin1Char(' ')+part,expectedDir(part,peer),false);
    }
    for (const QString &dir : dirs)
        addProbe(rows,grantedDirs.contains(dir)?QStringLiteral("Granted: ")+dir:(dir.isEmpty()?QStringLiteral("Home root"):dir),QDir::homePath()+QLatin1Char('/')+dir,grantedDirs.contains(dir));
    if (id != QStringLiteral("Manager")) addProbePath(rows,QStringLiteral("Manager registrar capability"),registrarKey,false);
    *passed = jailSanity();
    for (const QVariant &entry : rows) {
        const QString status = entry.toMap().value(QStringLiteral("status")).toString();
        if (status != QStringLiteral("PASS") && status != QStringLiteral("BLOCKED*")) *passed = false;
    }
    // QSaveFile verifies private storage write and records only synthetic tests.
    QSaveFile report(QDir(dataPath(id)).filePath(QStringLiteral("generator-isolation-0.1.1.txt")));
    if (!report.open(QIODevice::WriteOnly | QIODevice::Text)) { *passed = false; return rows; }
    QTextStream out(&report);
    out << "WebNest " << id << "\nNoNewPrivs / Seccomp sanity: " << (jailSanity()?"PASS":"FAIL") << "\n";
    for (const QVariant &entry : rows) {
        const QVariantMap r = entry.toMap();
        out << r.value(QStringLiteral("label")).toString() << ": " << r.value(QStringLiteral("status")).toString() << " | " << r.value(QStringLiteral("detail")).toString() << "\n";
    }
    out << "Result: " << (*passed?"PASS (fixture existence must be checked outside sandbox)":"FAIL") << "\n";
    out.flush();
    if (!report.commit()) *passed = false;
    return rows;
}
// Lock is held until process exit; the unprivileged erase worker takes the
// same lock. No other app directory is touched.
int sessionLock(const QString &id) {
    const QString dir=expectedDir(QStringLiteral(".config"),id);
    if (QFileInfo(dir).isSymLink() || !QDir().mkpath(dir)) return -1;
    QByteArray path=QFile::encodeName(QDir(dir).filePath(QStringLiteral(".webnest-session.lock")));
    int fd=::open(path.constData(),O_RDWR|O_CREAT|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK,0600);
    if(fd<0) return -1;
    struct stat info;
    if(::fstat(fd,&info)!=0 || !S_ISREG(info.st_mode) || ::flock(fd,LOCK_EX|LOCK_NB)!=0){::close(fd);return -1;}
    return fd;
}
// Gecko's QML default is QStandardPaths::CacheLocation. Set the process-local
// XDG cache root before creating any Gecko QML object. The unprivileged
// owner worker migrates the existing profile outside Firejail bind mounts.
bool persistentProfile(const QString &id, QString *error) {
    const QString old=expectedDir(QStringLiteral(".cache"),id);
    if(QStandardPaths::writableLocation(QStandardPaths::CacheLocation)!=old){*error=QCoreApplication::translate("WebNest","Unexpected original cache location.");return false;}
    const QString root=dataPath(id)+QStringLiteral("/engine-cache");
    const QString target=root+QStringLiteral("/org.webnest/")+id;
    const QStringList dirs={root,root+QStringLiteral("/org.webnest"),target};
    for(const QString &dir:dirs){
        if(QFileInfo(dir).isSymLink() || !QDir().mkpath(dir)){*error=QCoreApplication::translate("WebNest","Cannot prepare private engine data directory.");return false;}
    }
    const QByteArray previous=qgetenv("XDG_CACHE_HOME"); const bool had=qEnvironmentVariableIsSet("XDG_CACHE_HOME");
    qputenv("XDG_CACHE_HOME",QFile::encodeName(root));
    if(QStandardPaths::writableLocation(QStandardPaths::CacheLocation)!=target){
        if(had) qputenv("XDG_CACHE_HOME",previous); else qunsetenv("XDG_CACHE_HOME");
        *error=QCoreApplication::translate("WebNest","Qt rejected persistent profile location; no profile has been deleted. Contact support.");return false;
    }
    const QString a=old+QStringLiteral("/.mozilla"), b=target+QStringLiteral("/.mozilla");
    QFileInfo ai(a), bi(b);
    if(ai.isSymLink() || bi.isSymLink() || (ai.exists()&&!ai.isDir()) || (bi.exists()&&!bi.isDir()) || (ai.exists()&&bi.exists())){
        *error=QCoreApplication::translate("WebNest","Conflicting profile directories; no data moved. Contact support before deleting anything.");return false;
    }
    if(ai.exists()){
        *error=QCoreApplication::translate("WebNest","Existing profile needs migration. Close this app, open WebNest and choose Repair registrations. No data moved.");return false;
    }
    return true;
}
bool preparePrefs(const QString &id, bool scripts, bool blockAll, bool tracking, int frameRate, bool capture, bool pickerCompatibility) {
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (cache != dataPath(id)+QStringLiteral("/engine-cache/org.webnest/")+id) return false;
    const QString profile = QDir(cache).filePath(QStringLiteral(".mozilla"));
    if (QFileInfo(profile).isSymLink() || !QDir().mkpath(profile)) return false;
    const QString path = QDir(profile).filePath(QStringLiteral("user.js"));
    QFileInfo info(path);
    if (info.isSymLink() || (info.exists() && (!info.isFile() || info.size() > 262144))) return false;
    // These are new generated profiles, not Alpha/Beta or any stock browser.
    QByteArray prefs = QByteArrayLiteral(
        "// WebNest generated profile preferences\n"
        "user_pref(\"gfx.webrender.compositor\", false);\n"
        "user_pref(\"gfx.webrender.compositor.force-enabled\", false);\n"
        "user_pref(\"layers.acceleration.disabled\", false);\n"
        "user_pref(\"geo.enabled\", false);\n"
        "user_pref(\"media.navigator.permission.disabled\", false);\n"
        "user_pref(\"signon.rememberSignons\", false);\n"
        "user_pref(\"dom.security.https_only_mode\", true);\n");
    // Community ESR153 picker workaround, opt-in only. Explicitly restore
    // the background picker guard when the option is off or grants are revoked.
    prefs += pickerCompatibility ? QByteArrayLiteral("user_pref(\"browser.disable_pickers_background_tabs\", false);\n") : QByteArrayLiteral("user_pref(\"browser.disable_pickers_background_tabs\", true);\n");
    prefs += QByteArrayLiteral("user_pref(\"layout.frame_rate\", ")+QByteArray::number(frameRate)+QByteArrayLiteral(");\n");
    prefs += capture ? QByteArrayLiteral("user_pref(\"media.navigator.enabled\", true);\nuser_pref(\"media.peerconnection.enabled\", true);\n") : QByteArrayLiteral("user_pref(\"media.navigator.enabled\", false);\nuser_pref(\"media.peerconnection.enabled\", false);\n");
    prefs += blockAll ? QByteArrayLiteral("user_pref(\"network.cookie.cookieBehavior\", 2);\n") : QByteArrayLiteral("user_pref(\"network.cookie.cookieBehavior\", 1);\n");
    prefs += tracking ? QByteArrayLiteral("user_pref(\"privacy.trackingprotection.enabled\", true);\n") : QByteArrayLiteral("user_pref(\"privacy.trackingprotection.enabled\", false);\n");
    prefs += scripts ? QByteArrayLiteral("user_pref(\"javascript.enabled\", true);\n") : QByteArrayLiteral("user_pref(\"javascript.enabled\", false);\n");
    QSaveFile out(path);
    out.setDirectWriteFallback(false);
    return out.open(QIODevice::WriteOnly) && out.write(prefs)==prefs.size() && out.commit();
}
}

class Manager : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    explicit Manager(QObject *parent=nullptr):QObject(parent) {}
    bool busy() const { return m_busy; }
    Q_INVOKABLE QVariantList apps() const {
        QVariantList rows;
        const QDir d(regPath);
        for (const QString &f : d.entryList(QStringList()<<QStringLiteral("W*.json"),QDir::Files,QDir::Name)) {
            const QJsonObject r=readObject(d.filePath(f));
            const QString id=r.value(QStringLiteral("id")).toString();
            if (validId(id) && f==id+QStringLiteral(".json")) rows.append(r.toVariantMap());
        }
        return rows;
    }
    Q_INVOKABLE void add(const QString &name, const QString &url, bool javascript, bool autoIcon) {
        const QString u=url.trimmed();
        const QString n=name.trimmed().isEmpty()?QUrl(u).host():name.trimmed();
        if (n.isEmpty() || n.size()>64 || !startAddressOk(u)) {
            emit finished(false,tr("Enter a valid name and HTTPS address (no credentials).")); return;
        }
        m_autoIcon=autoIcon;
        call(QStringLiteral("Add"),QVariantList()<<n<<u<<javascript);
    }
    Q_INVOKABLE void remove(const QString &id) {
        if (!validId(id)) { emit finished(false,tr("Invalid application identity.")); return; }
        call(QStringLiteral("Remove"),QVariantList()<<id);
    }
    Q_INVOKABLE void configure(const QString &id,const QString &name,bool js,bool blockAll,bool tracking,bool notch,bool immersive,const QString &options) {
        if(!validId(id)||name.trimmed().isEmpty()||name.trimmed().size()>64){emit finished(false,tr("Invalid app name or identity."));return;}
        call(QStringLiteral("Configure"),QVariantList()<<id<<name.trimmed()<<js<<blockAll<<tracking<<notch<<immersive<<options);
    }
    Q_INVOKABLE void setStartUrl(const QString &id,const QString &url) {
        const QString u=url.trimmed();
        if(!validId(id)||!startAddressOk(u)){emit finished(false,tr("Enter a valid HTTPS address (no credentials)."));return;}
        call(QStringLiteral("SetStartUrl"),QVariantList()<<id<<u);
    }
    Q_INVOKABLE QVariantList languages() const { return interfaceLanguageRows(); }
    Q_INVOKABLE QString language() const { return languagePreference(regPath+QStringLiteral("/language")); }
    Q_INVOKABLE void setLanguage(const QString &code) {
        if(code==QStringLiteral("system")||code==QStringLiteral("en")||knownInterfaceLanguage(code)) call(QStringLiteral("SetLanguage"),QVariantList()<<code);
    }
    Q_INVOKABLE void clearData(const QString &id) { if(validId(id)) call(QStringLiteral("ClearData"),QVariantList()<<id); }
    Q_INVOKABLE void erase(const QString &id) { if(validId(id)) call(QStringLiteral("Erase"),QVariantList()<<id); }
    Q_INVOKABLE void letterIcon(const QString &id) { if(validId(id)) call(QStringLiteral("SetIcon"),QVariantList()<<id<<QByteArray()); }
    Q_INVOKABLE void fetchIcon(const QString &id) { fetch(id,false); }
    Q_INVOKABLE void sync() { call(QStringLiteral("Sync"),QVariantList()); }
    Q_INVOKABLE QString verifyIsolation() const {
        if (!jailSanity()) return tr("Sandbox sanity check failed.");
        QStringList peers, dirs;
        if (!readManifest(QStringLiteral("Manager"),&peers,&dirs)) return tr("Isolation fixtures not ready. Use Repair registrations.");
        bool passed=false;
        runTests(QStringLiteral("Manager"),peers,dirs,&passed);
        return passed?tr("Synthetic manager isolation checks passed."):tr("Isolation checks failed; inspect manager report.");
    }
signals:
    void busyChanged();
    void finished(bool success,const QString &message);
private:
    bool m_busy=false;
    bool m_autoIcon=false;
    bool m_addingIcon=false;
    IconDiscovery *discovery=nullptr;
    void fetch(const QString &id,bool afterAdd) {
        if(m_busy || !validId(id)) return;
        QJsonObject item=readObject(QDir(regPath).filePath(id+QStringLiteral(".json")));
        if(item.value(QStringLiteral("id")).toString()!=id){emit finished(afterAdd,tr("App registered; no website icon discovered."));return;}
        m_busy=true; emit busyChanged();
        if(!discovery) discovery=new IconDiscovery(this);
        discovery->start(QUrl(item.value(QStringLiteral("url")).toString()),[this,id,afterAdd](QByteArray pixels){
            m_busy=false; emit busyChanged();
            if(pixels.isEmpty()){emit finished(afterAdd,afterAdd?tr("App added with letter icon; website icon unavailable."):tr("No supported same-origin website icon found; existing icon retained."));return;}
            m_addingIcon=afterAdd;
            call(QStringLiteral("SetIcon"),QVariantList()<<id<<pixels);
        });
    }
    void call(const QString &method,const QVariantList &args) {
        if (m_busy) return;
        if (!jailSanity()) { emit finished(false,tr("Manager sandbox sanity check failed.")); return; }
        QFile file(registrarKey);
        if (!file.open(QIODevice::ReadOnly)) { emit finished(false,tr("Registrar capability is unavailable. Reinstall the package.")); return; }
        const QString key=QString::fromLatin1(file.read(66)).trimmed();
        if (!QRegularExpression(QStringLiteral("^[0-9a-f]{64}$")).match(key).hasMatch()) {
            emit finished(false,tr("Invalid registrar capability.")); return;
        }
        QDBusMessage message=QDBusMessage::createMethodCall(registrarService,QStringLiteral("/org/webnest/Registrar1"),registrarService,method);
        QVariantList params; params<<key; params+=args; message.setArguments(params);
        m_busy=true; emit busyChanged();
        QDBusPendingCallWatcher *watcher=new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message,180000),this);
        connect(watcher,&QDBusPendingCallWatcher::finished,this,[this,method](QDBusPendingCallWatcher *w){
            QDBusPendingReply<QString> reply=*w;
            m_busy=false; emit busyChanged();
            if (reply.isError()) {
                bool added=method==QStringLiteral("SetIcon") && m_addingIcon;
                m_addingIcon=false;
                // Show the registrar's own message, translated when known; keep
                // the D-Bus error name only for unexpected failures.
                const QString name=reply.error().name();
                const QString text=registrarText(reply.error().message().left(400));
                emit finished(added,(added?tr("App added; icon update failed: "):QString())+(name.startsWith(registrarService)?text:name+QStringLiteral(": ")+text));
            } else if(method==QStringLiteral("Add")) {
                if(m_autoIcon && validId(reply.value())) fetch(reply.value(),true);
                else emit finished(true,tr("App added. Open it from the app grid."));
            } else if(method==QStringLiteral("SetIcon") && m_addingIcon) {
                m_addingIcon=false; emit finished(true,tr("App added with website icon."));
            } else {
                // Reply in the new language; the page rebuilds itself on it.
                if(method==QStringLiteral("SetLanguage")) applyInterfaceLanguage(QStringLiteral("harbour-webnest"));
                emit finished(true,registrarText(reply.value()));
            }
            w->deleteLater();
        });
    }
};

class BrowserActions : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE QString profileStatus() const {
        const QString id=QCoreApplication::applicationName();
        if(!validId(id)) return QStringLiteral("Invalid profile identity");
        const QString wanted=dataPath(id)+QStringLiteral("/engine-cache/org.webnest/")+id+QStringLiteral("/.mozilla");
        const QString legacy=expectedDir(QStringLiteral(".cache"),id)+QStringLiteral("/.mozilla");
        if(QFileInfo(legacy).exists()) return QStringLiteral("Legacy profile detected; migration needs review");
        if(QFileInfo(wanted+QStringLiteral("/prefs.js")).isFile()) return QStringLiteral("Preferences present in private data profile");
        return QStringLiteral("Waiting for Gecko to save preferences in private data profile");
    }
    // For a navigation UX guard only. Not a request filter or origin firewall.
    static bool publicWebUrl(const QUrl &url) {
        return url.isValid() && (url.scheme()==QStringLiteral("https") || url.scheme()==QStringLiteral("http")) && !url.host().isEmpty() && url.userInfo().isEmpty() && url.toEncoded().size()<=8192;
    }
    Q_INVOKABLE bool sameSite(const QString &value,const QString &start) const {
        const QUrl u(value,QUrl::StrictMode), s(start,QUrl::StrictMode);
        if(!publicWebUrl(u) || u.scheme()!=QStringLiteral("https") || (u.port()!=-1 && u.port()!=443)) return false;
        QString a=u.host().toLower(), b=s.host().toLower();
        if(a.startsWith(QStringLiteral("www."))) a.remove(0,4);
        if(b.startsWith(QStringLiteral("www."))) b.remove(0,4);
        return !a.isEmpty() && a==b;
    }
    // A top-level navigation preference, not a firewall or permission grant.
    Q_INVOKABLE bool canNavigateInside(const QString &value,const QString &start,bool allowExternal) const {
        if(sameSite(value,start)) return true;
        const QUrl url(value,QUrl::StrictMode);
        return allowExternal && publicWebUrl(url) && url.scheme()==QStringLiteral("https");
    }
    Q_INVOKABLE QString httpsHostLabel(const QString &value) const {
        const QUrl url(value,QUrl::StrictMode);
        if(!publicWebUrl(url) || url.scheme()!=QStringLiteral("https")) return QString();
        // Show ASCII/ACE hostnames rather than a site-controlled title or path.
        QString label=QString::fromLatin1(QUrl::toAce(url.host()));
        // Qt may return empty ACE for IP literals; the already validated host is safe plain text.
        if(label.isEmpty()) label=url.host();
        if(url.port()!=-1 && url.port()!=443) label+=QStringLiteral(":")+QString::number(url.port());
        return label;
    }
    Q_INVOKABLE bool sameDocument(const QString &a,const QString &b) const { return QUrl(a)==QUrl(b); }
    Q_INVOKABLE double initialPixelRatio(double measured) const {
        // Keep a fixed native baseline even if Gecko persists the previous
        // session's scale. This file lives only in this app's private config.
        const QString id=QCoreApplication::applicationName();
        if(!validId(id)) return 0;
        const QString path=QDir(expectedDir(QStringLiteral(".config"),id)).filePath(QStringLiteral("webnest-native-pixel-ratio"));
        QFileInfo info(path);
        if(info.isSymLink()) return 0;
        if(info.exists()) {
            QFile in(path); bool ok=false;
            if(!info.isFile() || info.size()>64 || !in.open(QIODevice::ReadOnly)) return 0;
            const double value=in.read(64).trimmed().toDouble(&ok);
            return ok && value>=0.25 && value<=10.0 ? value : 0;
        }
        if(!(measured>=0.25 && measured<=10.0)) return 0;
        QSaveFile out(path); out.setDirectWriteFallback(false);
        const QByteArray data=QByteArray::number(measured,'g',12);
        if(!out.open(QIODevice::WriteOnly) || out.write(data)!=data.size() || !out.commit()) return 0;
        return measured;
    }
    Q_INVOKABLE bool canOpenBrowser(const QString &value) const { return publicWebUrl(QUrl(value,QUrl::StrictMode)); }
    Q_INVOKABLE bool openBrowser(const QString &value) const {
        QUrl url(value,QUrl::StrictMode);
        return publicWebUrl(url) && QDesktopServices::openUrl(url);
    }
    Q_INVOKABLE QString shareUrl(const QString &value) const {
        QUrl url(value,QUrl::StrictMode);
        return publicWebUrl(url) && url.scheme()==QStringLiteral("https") ? url.toString(QUrl::FullyEncoded) : QString();
    }
    Q_INVOKABLE QString downloadDirectory() const { return QDir::homePath()+QStringLiteral("/Downloads"); }
    Q_INVOKABLE bool copyUrl(const QString &value) {
        QUrl url(value,QUrl::StrictMode);
        if(!url.isValid()||url.scheme()!=QStringLiteral("https")||url.host().isEmpty()||!url.userInfo().isEmpty())return false;
        // No silent network or share service call; deliberate clipboard only.
        url.setQuery(QString()); url.setFragment(QString());
        QGuiApplication::clipboard()->setText(url.toString()); return true;
    }
};

int main(int argc,char **argv) {
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc,argv));
    // Translations are compiled into the executable: each generated app runs
    // a copy of it and its sandbox only sees its own system directory.
    const QString exe=QFileInfo(QCoreApplication::applicationFilePath()).fileName();
    applyInterfaceLanguage(exe);
    const QString id=QCoreApplication::applicationName();
    const bool manager=exe==QStringLiteral("harbour-webnest") && id==QStringLiteral("Manager");
    const bool identityOk=QCoreApplication::organizationName()==org &&
        (manager || (validId(id) && exe==exeFor(id))) &&
        QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)==dataPath(id);
    if (!identityOk) { qCritical()<<"WebNest: unexpected identity; refusing to start"; return 1; }
    Manager backend;
    BrowserActions actions;
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    QTimer closeTimer;
    const QString closeRequest = QStringLiteral("/usr/share/")+exe+QStringLiteral("/.webnest-close-request");
    const QString siteRecord = QStringLiteral("/usr/share/")+exe+QStringLiteral("/site.json");
    if (!manager) {
        if (QFileInfo::exists(closeRequest) || !QFileInfo::exists(siteRecord)) return 0;
        // An exact, root-owned per-app request. No cross-app IPC permissions,
        // process-name matching, signals, or user-writable shutdown channel.
        closeTimer.setInterval(750);
        QObject::connect(&closeTimer,&QTimer::timeout,app.data(),[&](){
            if (QFileInfo::exists(closeRequest) || !QFileInfo::exists(siteRecord)) app->quit();
        });
        closeTimer.start();
    }
    if (manager) {
        view->rootContext()->setContextProperty(QStringLiteral("managerBackend"),&backend);
        view->rootContext()->setContextProperty(QStringLiteral("managerSandboxOK"),jailSanity());
    } else {
        const QJsonObject site=readObject(QStringLiteral("/usr/share/")+exe+QStringLiteral("/site.json"));
        const QString name=site.value(QStringLiteral("name")).toString();
        const QString url=site.value(QStringLiteral("url")).toString();
        const bool scripts=site.value(QStringLiteral("javascript")).toBool(false);
        const bool blockAll=site.value(QStringLiteral("blockAllCookies")).toBool(false);
        const bool tracking=site.value(QStringLiteral("trackingProtection")).toBool(false);
        const int frameRate=boundedNumber(site,QStringLiteral("frameRate"),-1,15,240,true);
        const int pageZoom=boundedNumber(site,QStringLiteral("pageZoom"),100,50,200);
        const int textZoom=boundedNumber(site,QStringLiteral("textZoom"),100,50,200);
        const bool downloads=site.value(QStringLiteral("allowDownloads")).toBool();
        const bool camera=site.value(QStringLiteral("allowCamera")).toBool();
        const bool microphone=site.value(QStringLiteral("allowMicrophone")).toBool();
        const bool capture=camera || microphone;
        const bool pickerCompatibility=site.value(QStringLiteral("pickerCompatibility")).toBool(false) && !permittedDirs(site).isEmpty();
        const bool siteOk=site.value(QStringLiteral("id")).toString()==id && !name.isEmpty() && safeHttps(url);
        const QString startUrl=siteOk ? privateStartUrl(id,url) : QString();
        QStringList peers, dirs;
        const bool peersOk=readManifest(id,&peers,&dirs);
        bool passed=false;
        QVariantList rows;
        QString failure;
        if (!siteOk) failure=QCoreApplication::translate("WebNest","Invalid root-owned site registration.");
        else if (!jailSanity()) failure=QCoreApplication::translate("WebNest","Sandbox sanity check failed: NoNewPrivs=%1, Seccomp=%2. No website opened.")
            .arg(::prctl(PR_GET_NO_NEW_PRIVS,0L,0L,0L,0L)).arg(::prctl(PR_GET_SECCOMP,0L,0L,0L,0L));
        else if (sessionLock(id)<0) failure=QCoreApplication::translate("WebNest","App profile is already in use or the private session lock could not be acquired.");
        else if (QFileInfo::exists(closeRequest) || !QFileInfo::exists(siteRecord)) return 0;
        else if (!peersOk) failure=QCoreApplication::translate("WebNest","Isolation fixtures are missing or invalid. Open WebNest and select Repair registrations.");
        else {
            rows=runTests(id,peers,dirs,&passed,permittedDirs(site));
            if (!passed) failure=QCoreApplication::translate("WebNest","One or more isolation checks failed. No website opened. See results below.");
            else if (!persistentProfile(id,&failure)) { passed=false; }
            else if (!preparePrefs(id,scripts,blockAll,tracking,frameRate,capture,pickerCompatibility)) { passed=false; failure=QCoreApplication::translate("WebNest","Private Gecko profile could not be prepared."); }
        }
        view->rootContext()->setContextProperty(QStringLiteral("siteFailure"),failure);
        view->rootContext()->setContextProperty(QStringLiteral("siteTitle"),name);
        const QString coverMode=site.value(QStringLiteral("coverMode")).toString(QStringLiteral("private"));
        view->rootContext()->setContextProperty(QStringLiteral("siteCoverMode"),coverMode);
        view->rootContext()->setContextProperty(QStringLiteral("siteCoverIcon"),QUrl::fromLocalFile(QStringLiteral("/usr/share/")+exe+QStringLiteral("/cover-icon.png")));
        view->rootContext()->setContextProperty(QStringLiteral("siteHost"),QUrl(url).host());
        view->rootContext()->setContextProperty(QStringLiteral("siteUrl"),startUrl.isEmpty()?url:startUrl);
        view->rootContext()->setContextProperty(QStringLiteral("siteScripts"),scripts);
        view->rootContext()->setContextProperty(QStringLiteral("siteBlockAll"),blockAll);
        view->rootContext()->setContextProperty(QStringLiteral("siteTracking"),tracking);
        view->rootContext()->setContextProperty(QStringLiteral("siteBlockAds"),site.value(QStringLiteral("blockAds")).toBool(false));
        view->rootContext()->setContextProperty(QStringLiteral("siteFrameRate"),frameRate);
        view->rootContext()->setContextProperty(QStringLiteral("sitePageZoom"),pageZoom);
        view->rootContext()->setContextProperty(QStringLiteral("siteTextZoom"),textZoom);
        view->rootContext()->setContextProperty(QStringLiteral("siteDownloads"),downloads);
        view->rootContext()->setContextProperty(QStringLiteral("siteCamera"),camera);
        view->rootContext()->setContextProperty(QStringLiteral("siteMicrophone"),microphone);
        view->rootContext()->setContextProperty(QStringLiteral("siteCapture"),capture);
        view->rootContext()->setContextProperty(QStringLiteral("sitePickerCompatibility"),pickerCompatibility);
        view->rootContext()->setContextProperty(QStringLiteral("siteAllowExternal"),site.value(QStringLiteral("allowExternalNavigation")).toBool(false));
        view->rootContext()->setContextProperty(QStringLiteral("siteFileAccess"),!permittedDirs(site).isEmpty());
        view->rootContext()->setContextProperty(QStringLiteral("siteNotch"),site.value(QStringLiteral("notchCrop")).toBool(true));
        view->rootContext()->setContextProperty(QStringLiteral("siteImmersive"),site.value(QStringLiteral("immersive")).toBool(false));
        // Page colour scheme (prefers-color-scheme): 0 light, 1 dark, 2 follow the ambience.
        const QString scheme=site.value(QStringLiteral("colorScheme")).toString(QStringLiteral("auto"));
        view->rootContext()->setContextProperty(QStringLiteral("siteColorScheme"),
            scheme==QStringLiteral("light") ? 0 : scheme==QStringLiteral("dark") ? 1 : 2);
        view->rootContext()->setContextProperty(QStringLiteral("siteToolbarMode"),
            site.value(QStringLiteral("hideToolbar")).toBool(false) ? QStringLiteral("hidden")
            : site.value(QStringLiteral("immersive")).toBool(false) ? QStringLiteral("auto") : QStringLiteral("visible"));
        view->rootContext()->setContextProperty(QStringLiteral("browserActions"),&actions);
        view->rootContext()->setContextProperty(QStringLiteral("siteIdentity"),id);
        view->rootContext()->setContextProperty(QStringLiteral("siteReady"),passed);
        view->rootContext()->setContextProperty(QStringLiteral("siteTests"),rows);
    }
    if (!manager && (QFileInfo::exists(closeRequest) || !QFileInfo::exists(siteRecord))) return 0;
    view->setSource(SailfishApp::pathToMainQml());
    if (view->status()==QQuickView::Error) return 1;
    view->showFullScreen();
    return app->exec();
}
#include "main.moc"
