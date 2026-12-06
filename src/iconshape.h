#pragma once
#include <QColor>
#include <QImage>
#include <QPainter>
#include <QPainterPath>
#include <QRect>
#include <QtMath>

// Puts website icons into the Sailfish launcher shape: a circle whose
// top-left quarter is a square corner (the drop used for Android App Support
// and Flatpak icons). Icons that already fill their canvas are cut out
// directly; the others are drawn smaller on a plate tinted from the icon.
// Adapted from flatpak-runner's IconShaper by the same author.
namespace IconShape {

inline QPainterPath path(int size) {
    QPainterPath circle; circle.addEllipse(QRectF(0,0,size,size));
    QPainterPath corner; corner.addRect(QRectF(0,0,size/2.0,size/2.0));
    return circle.united(corner).simplified();
}

namespace detail {
const int opaqueAlpha=230, visibleAlpha=16;

inline QImage mask(int size) {
    QImage m(size,size,QImage::Format_ARGB32_Premultiplied); m.fill(Qt::transparent);
    QPainter p(&m); p.setRenderHint(QPainter::Antialiasing); p.fillPath(path(size),Qt::white);
    return m;
}

// Share of the shape covered by opaque icon pixels.
inline qreal coverage(const QImage &icon,const QImage &m) {
    qint64 inside=0, opaque=0;
    for(int y=0;y<m.height();++y){
        const QRgb *mm=reinterpret_cast<const QRgb*>(m.constScanLine(y));
        const QRgb *p=reinterpret_cast<const QRgb*>(icon.constScanLine(y));
        for(int x=0;x<m.width();++x){ if(qAlpha(mm[x])<128) continue; ++inside; if(qAlpha(p[x])>=opaqueAlpha) ++opaque; }
    }
    return inside ? qreal(opaque)/inside : 0;
}

// Average opaque colour near the edge: continues the icon's own background.
inline QColor edgeColor(const QImage &icon) {
    const qreal c=icon.width()/2.0, rmin=0.40*icon.width(), rmax=0.50*icon.width();
    qint64 r=0,g=0,b=0,n=0;
    for(int y=0;y<icon.height();++y){
        const QRgb *p=reinterpret_cast<const QRgb*>(icon.constScanLine(y));
        for(int x=0;x<icon.width();++x){
            const qreal d=qSqrt((x+0.5-c)*(x+0.5-c)+(y+0.5-c)*(y+0.5-c));
            if(d<rmin||d>rmax||qAlpha(p[x])<opaqueAlpha) continue;
            r+=qRed(p[x]); g+=qGreen(p[x]); b+=qBlue(p[x]); ++n;
        }
    }
    return n ? QColor(int(r/n),int(g/n),int(b/n)) : QColor(Qt::white);
}

// Light tint of the dominant hue (dark behind light icons); neutral if grey.
inline QColor plateColor(const QImage &icon) {
    const int bins=36; qreal weight[bins]={}, sat[bins]={}; qreal total=0, lightness=0;
    for(int y=0;y<icon.height();++y){
        const QRgb *p=reinterpret_cast<const QRgb*>(icon.constScanLine(y));
        for(int x=0;x<icon.width();++x){
            if(qAlpha(p[x])<opaqueAlpha) continue;
            const QColor c(p[x]); total+=1; lightness+=c.lightnessF();
            if(c.hslHue()<0) continue;
            const qreal w=c.hsvSaturationF()*c.valueF(); const int bin=c.hslHue()*bins/360;
            weight[bin]+=w; sat[bin]+=w*c.hslSaturationF();
        }
    }
    const bool light=total>0 && lightness/total>0.75;
    int best=0; for(int i=1;i<bins;++i) if(weight[i]>weight[best]) best=i;
    if(total<=0 || weight[best]<0.05*total) return QColor::fromHslF(0,0,light?0.22:0.95);
    return QColor::fromHslF((best+0.5)/bins,qMin(sat[best]/weight[best],0.75),light?0.25:0.88);
}

inline QRect visibleRect(const QImage &icon) {
    int l=icon.width(), t=icon.height(), r=-1, b=-1;
    for(int y=0;y<icon.height();++y){
        const QRgb *p=reinterpret_cast<const QRgb*>(icon.constScanLine(y));
        for(int x=0;x<icon.width();++x){ if(qAlpha(p[x])<visibleAlpha) continue; l=qMin(l,x); r=qMax(r,x); t=qMin(t,y); b=qMax(b,y); }
    }
    return r<0 ? QRect() : QRect(QPoint(l,t),QPoint(r,b));
}

inline qreal visibleRadius(const QImage &icon,const QRect &rect) {
    const QPointF c=QRectF(rect).center(); qreal r2=0;
    for(int y=rect.top();y<=rect.bottom();++y){
        const QRgb *p=reinterpret_cast<const QRgb*>(icon.constScanLine(y));
        for(int x=rect.left();x<=rect.right();++x){
            if(qAlpha(p[x])<visibleAlpha) continue;
            const qreal dx=x+0.5-c.x(), dy=y+0.5-c.y(); r2=qMax(r2,dx*dx+dy*dy);
        }
    }
    return qSqrt(r2);
}
} // namespace detail

// Returns a size x size premultiplied ARGB image in the launcher shape.
inline QImage shape(const QImage &icon,int size) {
    using namespace detail;
    const QImage scaled=icon.scaled(size,size,Qt::KeepAspectRatio,Qt::SmoothTransformation);
    QImage src(size,size,QImage::Format_ARGB32); src.fill(Qt::transparent);
    { QPainter p(&src); p.drawImage((size-scaled.width())/2,(size-scaled.height())/2,scaled); }
    const QImage m=mask(size);
    QImage out(size,size,QImage::Format_ARGB32_Premultiplied);
    QPainter p(&out); p.setRenderHint(QPainter::Antialiasing); p.setRenderHint(QPainter::SmoothPixmapTransform);
    if(coverage(src,m)>=0.85) { out.fill(edgeColor(src)); p.drawImage(0,0,src); }
    else {
        out.fill(plateColor(src));
        const QRect visible=visibleRect(src);
        if(visible.isValid()){
            const qreal box=qMax(visible.width(),visible.height());
            const qreal radius=qMax<qreal>(visibleRadius(src,visible),1);
            const qreal k=qMin(0.70*size/box,0.42*size/radius);
            const QSizeF target=QSizeF(visible.size())*k;
            p.drawImage(QRectF((size-target.width())/2,(size-target.height())/2,target.width(),target.height()),src,visible);
        }
    }
    p.setCompositionMode(QPainter::CompositionMode_DestinationIn);
    p.drawImage(0,0,m);
    p.end();
    return out;
}

} // namespace IconShape
