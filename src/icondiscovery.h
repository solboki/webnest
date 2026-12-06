#pragma once
#include <QObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QTimer>
#include <QUrl>
#include <QByteArray>
#include <QRegularExpression>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QImageReader>
#include <QImage>
#include <QPainter>
#include <QBuffer>
#include <QMap>
#include <QList>
#include <QSharedPointer>
#include <QPointer>
#include <QStringList>
#include <QHostAddress>
#include <functional>
#include "iconshape.h"

// No WebView, script, cookie jar, local-file URL, or remote image decoder in
// the root registrar. Discovery is a bounded, cookie-free HTTPS operation
// in the manager sandbox. No third-party favicon service.
class IconDiscovery : public QObject {
public:
    using Done = std::function<void(QByteArray)>;
    explicit IconDiscovery(QObject *parent=nullptr): QObject(parent), network(this) {
        deadline.setSingleShot(true);
        QObject::connect(&deadline,&QTimer::timeout,this,[this](){
            auto cb=done; done=Done(); ++epoch;
            QPointer<QNetworkReply> reply=active; active=nullptr;
            if(reply) reply->abort();
            if(cb)cb({});
        });
    }
    void start(const QUrl &site, Done cb) {
        origin=site; done=cb; candidates.clear(); manifest=QUrl(); attempts=0; ++epoch; deadline.start(22000);
        if (!allowed(site)) { finish({}); return; }
        fetch(site,0,[this](const QByteArray &bytes,const QUrl &base){
            parsePage(bytes,base);
            if (!manifest.isEmpty()) fetch(manifest,0,[this](const QByteArray &b,const QUrl &u){
                parseManifest(b,u); next();
            });
            else next();
        });
    }
private:
    QNetworkAccessManager network;
    QTimer deadline;
    QPointer<QNetworkReply> active;
    int epoch=0;
    QUrl origin,manifest;
    QList<QPair<int,QUrl>> candidates;
    Done done;
    int attempts=0;
    const int maxBytes=1024*1024;
    bool allowed(const QUrl &url) const {
        QHostAddress numeric;
        const QString host=url.host().toLower();
        return url.isValid() && url.scheme()==QStringLiteral("https") && !host.isEmpty() &&
            host==origin.host().toLower() && !numeric.setAddress(host) && host.contains('.') &&
            !host.endsWith(QStringLiteral(".local")) && !host.endsWith(QStringLiteral(".localhost")) &&
            url.userInfo().isEmpty() && (url.port()==-1 || url.port()==443) &&
            url.toEncoded().size()<=2048;
    }
    QUrl resolved(const QUrl &base, QString value) const {
        value.replace(QStringLiteral("&amp;"),QStringLiteral("&"));
        QUrl u=base.resolved(QUrl(value,QUrl::StrictMode));
        u.setFragment(QString());
        return allowed(u)?u:QUrl();
    }
    using Received=std::function<void(const QByteArray&,const QUrl&)>;
    void fetch(const QUrl &u,int redirects,Received cb) {
        if (!allowed(u) || redirects>2) { cb({},u); return; }
        QNetworkRequest req(u);
        req.setAttribute(QNetworkRequest::CookieLoadControlAttribute,QNetworkRequest::Manual);
        req.setAttribute(QNetworkRequest::CookieSaveControlAttribute,QNetworkRequest::Manual);
        req.setAttribute(QNetworkRequest::AuthenticationReuseAttribute,QNetworkRequest::Manual);
#if QT_VERSION >= QT_VERSION_CHECK(5, 9, 0)
        req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,QNetworkRequest::ManualRedirectPolicy);
#elif QT_VERSION >= QT_VERSION_CHECK(5, 6, 0)
        req.setAttribute(QNetworkRequest::FollowRedirectsAttribute,false);
#endif
        req.setRawHeader("User-Agent","WebNest/0.2 icon discovery");
        req.setRawHeader("Accept","text/html,application/manifest+json,application/json,image/png,image/jpeg,image/x-icon,*/*;q=0.1");
        QNetworkReply *r=network.get(req); active=r; const int job=epoch;
        r->setReadBufferSize(65536);
        auto data=QSharedPointer<QByteArray>::create();
        auto oversized=QSharedPointer<bool>::create(false);
        auto drain=[r,data,oversized,this](){
            QByteArray chunk=r->readAll();
            if (data->size()+chunk.size()>maxBytes) { *oversized=true; r->abort(); return; }
            data->append(chunk);
        };
        QObject::connect(r,&QNetworkReply::readyRead,r,drain);
        QTimer::singleShot(7000,r,[r](){ if (!r->isFinished()) r->abort(); });
        QObject::connect(r,&QNetworkReply::finished,this,[this,r,u,redirects,cb,data,oversized,job](){
            if(job!=epoch){r->deleteLater();return;}
            active=nullptr;
            QByteArray rest=r->readAll();
            if (data->size()+rest.size()>maxBytes) *oversized=true;
            else data->append(rest);
            int code=r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            QUrl target=r->attribute(QNetworkRequest::RedirectionTargetAttribute).toUrl();
            bool ok=r->error()==QNetworkReply::NoError && !*oversized;
            QUrl actual=r->url(); r->deleteLater();
            if (ok && code>=300 && code<400 && !target.isEmpty()) {
                QUrl to=actual.resolved(target); to.setFragment(QString()); fetch(to,redirects+1,cb);
            } else cb(ok && code==200 && allowed(actual)?*data:QByteArray(),actual);
        });
    }
    void add(int score,const QUrl &u) {
        if (u.isEmpty() || candidates.size()>=24) return;
        for (const auto &p:candidates) if (p.second==u) return;
        candidates.append(qMakePair(score,u));
    }
    void parsePage(const QByteArray &bytes,const QUrl &base) {
        QString html=QString::fromUtf8(bytes);
        QRegularExpression tags(QStringLiteral("<link\\b[^>]{0,4096}>"),QRegularExpression::CaseInsensitiveOption);
        QRegularExpression attrs(QStringLiteral("([A-Za-z_:][-A-Za-z0-9_:.]*)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"));
        auto it=tags.globalMatch(html); int count=0;
        while (it.hasNext() && count++<100) {
            QMap<QString,QString> a; auto ai=attrs.globalMatch(it.next().captured());
            while(ai.hasNext()){ auto m=ai.next(); a[m.captured(1).toLower()]=!m.captured(2).isEmpty()?m.captured(2):(!m.captured(3).isEmpty()?m.captured(3):m.captured(4)); }
            QStringList rel=a.value(QStringLiteral("rel")).toLower().split(QRegularExpression(QStringLiteral("\\s+")));
            QUrl href=resolved(base,a.value(QStringLiteral("href")));
            if (a.value(QStringLiteral("href")).isEmpty() || href.isEmpty()) continue;
            if (rel.contains(QStringLiteral("manifest")) && manifest.isEmpty()) manifest=href;
            else if (rel.contains(QStringLiteral("apple-touch-icon")) || rel.contains(QStringLiteral("apple-touch-icon-precomposed"))) add(220,href);
            else if (rel.contains(QStringLiteral("icon"))) add(100,href);
        }
        add(50,resolved(origin,QStringLiteral("/apple-touch-icon.png")));
        add(20,resolved(origin,QStringLiteral("/favicon.ico")));
    }
    void parseManifest(const QByteArray &b,const QUrl &base) {
        QJsonArray icons=QJsonDocument::fromJson(b).object().value(QStringLiteral("icons")).toArray();
        int count=0;
        for (const QJsonValue &v:icons) {
            if (++count>32) break;
            QJsonObject o=v.toObject(); QString src=o.value(QStringLiteral("src")).toString();
            if(src.isEmpty()) continue;
            // Prefer sufficiently large 'any' icons over mask-only icons.
            QString purpose=o.value(QStringLiteral("purpose")).toString(QStringLiteral("any"));
            if(!purpose.split(' ').contains(QStringLiteral("any"))) continue;
            int size=0; auto it=QRegularExpression(QStringLiteral("(\\d{1,4})x(\\d{1,4})")).globalMatch(o.value(QStringLiteral("sizes")).toString());
            while(it.hasNext()){auto m=it.next(); size=qMax(size,qMin(m.captured(1).toInt(),m.captured(2).toInt()));}
            add(300+qMin(size,512),resolved(base,src));
        }
    }
    QByteArray raster(const QByteArray &data) const {
        QByteArray fmt;
        if(data.startsWith(QByteArray("\x89PNG\r\n\x1a\n",8))) fmt="png";
        else if(data.startsWith(QByteArray("\xff\xd8\xff",3))) fmt="jpeg";
        else if(data.startsWith(QByteArray("\0\0\1\0",4))) fmt="ico";
        else return {};
        QBuffer buf; buf.setData(data); if(!buf.open(QIODevice::ReadOnly)) return {};
        QImageReader reader(&buf,fmt);
        QSize size=reader.size();
        if(!size.isValid() || size.width()<16 || size.height()<16 || size.width()>1024 || size.height()>1024) return {};
        QImage image=reader.read();
        if(image.isNull() || image.width()>1024 || image.height()>1024) return {};
        // Launcher drop shape; the registrar expects straight (non-premultiplied) RGBA.
        const QImage canvas=IconShape::shape(image,172).convertToFormat(QImage::Format_RGBA8888);
        QByteArray pixels; pixels.reserve(172*172*4);
        for(int y=0;y<172;++y) pixels.append(reinterpret_cast<const char*>(canvas.constScanLine(y)),172*4);
        return pixels;
    }
    void next() {
        if(candidates.isEmpty() || attempts++>=6){finish({});return;}
        int best=0;
        for(int i=1;i<candidates.size();++i) if(candidates[i].first>candidates[best].first) best=i;
        QUrl u=candidates.takeAt(best).second;
        fetch(u,0,[this](const QByteArray &data,const QUrl &){ QByteArray pix=raster(data); if(pix.isEmpty()) next(); else finish(pix); });
    }
    void finish(const QByteArray &pixels) { deadline.stop(); auto cb=done; done=Done(); active=nullptr; if(cb) cb(pixels); }
};
