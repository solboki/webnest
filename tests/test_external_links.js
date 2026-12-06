const assert = require('assert');
const vm = require('vm');
const fs = require('fs');
const source = fs.readFileSync(require('path').join(__dirname, '../qml/ExternalLinks.js'), 'utf8');
function setup(opts = {}) {
    const handlers = {}, messages = [];
    const context = {addEventListener: (name, fn) => handlers[name] = fn,
        sendAsyncMessage: (topic, data) => {
            if (opts.throwTopic === topic) throw Error('bridge failure');
            messages.push({topic, data});
        }};
    if (!opts.missingURL) context.URL = URL;
    if (opts.importURL) context.Components = {utils: {importGlobalProperties: () => context.URL = URL}};
    if (!opts.allowExternal) vm.runInNewContext(source, context);
    function click(url, config = {}) {
        let prevented = false, stopped = false;
        const view = {}; view.top = config.subframe ? {} : view;
        const link = {href: url, ownerDocument: {URL:'https://example.org/page', defaultView:view}, hasAttribute: () => !!config.download};
        if (handlers.click) handlers.click({isTrusted: !config.untrusted, button: 0, defaultPrevented: false,
            target: {nodeType:1, closest: (s) => s.includes('input') ? (config.file ? {} : null) : url ? link : null},
            preventDefault: () => prevented = true, stopImmediatePropagation: () => stopped = true});
        return {prevented, stopped};
    }
    return {messages, click};
}
let s = setup(); assert.equal(s.messages.length, 0);
assert.equal(s.click('https://www.example.org/page2').prevented, false);
assert.equal(s.click('https://example.net/').prevented, true); assert.equal(s.messages.at(-1).data.url, 'https://example.net/');
assert.equal(s.click('https://example.net/', {download:true}).prevented, false);
assert.equal(s.click('https://example.net/', {subframe:true}).prevented, false);
assert.equal(s.click('https://example.net/', {untrusted:true}).prevented, false);
assert.equal(s.click('https://secret:pass@example.net/').prevented, false);
assert.equal(s.click('file:///home/test').prevented, false);
const count=s.messages.length; assert.equal(s.click(null, {file:true, subframe:true}).prevented, false); assert.equal(s.messages.length,count);
s = setup({throwTopic:'webnest:externalLink'}); assert.equal(s.click('https://example.net').prevented, false);
s = setup({missingURL:true}); assert.equal(s.click('https://example.net').prevented, false);
s = setup({missingURL:true, importURL:true}); assert.equal(s.click('https://example.net').prevented, true);
console.log('PASS: frame bridge, link validation, click preservation, no picker instrumentation');

// In-app mode must not cancel or recreate a link, including when the URL parser
// is unavailable. No frame script is loaded in this mode.
s = setup({allowExternal:true, missingURL:true});
assert.equal(s.messages.length, 0);
for (const target of ['https://auth.example.net/login?state=example', 'https://example.org/page2', 'https://example.net/', 'http://example.net/']) {
    assert.deepEqual(s.click(target), {prevented:false, stopped:false});
}
assert.equal(s.messages.filter(m => m.topic === 'webnest:externalLink').length, 0);
assert.deepEqual(s.click(null, {file:true}), {prevented:false, stopped:false});
assert.equal(s.messages.length, 0);
console.log('PASS: in-app mode loads no frame script and preserves original navigation');

// Exercise the QML navigation routing functions with a mocked native URL
// validator. This validates control flow, not Qt's URL parser or Gecko itself.
const qml = fs.readFileSync(require('path').join(__dirname, '../qml/Browser.qml'), 'utf8');
assert(!qml.includes('Test native file picker'));
assert(!qml.includes('PickerObserver.js'));
assert(!qml.includes('webnest:fileInput'));
assert(qml.includes('webViewPage: page'));
assert(qml.includes('property var pageStack: page.nativeStack'));
assert(qml.includes('if (!siteAllowExternal)'));
function routing(allow) {
    const context = {qsTr:s=>s, qsTranslate:(c,s)=>s, siteAllowExternal:allow, siteUrl:'https://example.org/',
        page:{settingsReady:true, initialDocument:'data:initial', lastLocalUrl:'https://example.org/previous', navigationBlocked:false},
        web:{url:'https://example.org/', stop(){this.stops=(this.stops||0)+1;}},
        browserActions:{canNavigateInside(target,start,allowExternal){
            try {const u=new URL(target), base=new URL(start); return u.protocol==='https:' && !u.username && !u.password && (allowExternal || (!u.port && u.hostname.replace(/^www\./,'')===base.hostname.replace(/^www\./,'')));} catch {return false;}
        }, sameDocument(a,b){return a===b;}, canOpenBrowser(target){return /^https?:\/\//.test(target);}}};
    for (const name of ['allowedInside','confirmExternal','checkNavigation','returnToSite']) {
        const start=qml.indexOf('    function '+name+'(');
        assert(start>=0);
        const end=name==='allowedInside' ? qml.indexOf('\n',start) : qml.indexOf('\n    }',start)+6;
        context.page[name]=vm.runInNewContext('('+qml.slice(start,end).trim()+')',context);
    }
    return context;
}
let r=routing(false);
r.web.url='https://auth.example.net/login?state=test'; r.page.checkNavigation();
assert.equal(r.page.navigationBlocked,true); assert.equal(r.web.stops,1);
r.page.returnToSite(); assert.equal(r.web.url,'https://example.org/previous');
r=routing(true);
r.web.url='https://auth.example.net/login?state=test'; r.page.checkNavigation();
assert.equal(r.page.navigationBlocked,false); assert.equal(r.web.stops,undefined);
assert.equal(r.web.url,'https://auth.example.net/login?state=test');
r.page.confirmExternal(r.web.url,false,false); assert.equal(r.page.navigationBlocked,false);
r.page.confirmExternal(r.web.url,false,true); assert.equal(r.page.navigationBlocked,true);
r.page.returnToSite(); assert.equal(r.web.url,'https://auth.example.net/login?state=test');
r.web.url='http://auth.example.net/'; r.page.checkNavigation(); assert.equal(r.page.navigationBlocked,true);
r.page.returnToSite(); r.web.url='file:///etc/passwd'; r.page.checkNavigation(); assert.equal(r.page.navigationBlocked,true); assert.equal(r.page.pendingExternal,'');
console.log('PASS: QML routing, default confirmation, in-app HTTPS, manual handoff and non-HTTPS guard (mocked native validation)');
