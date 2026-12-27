const assert = require('assert');
const vm = require('vm');
const fs = require('fs');
const source = fs.readFileSync(require('path').join(__dirname, '../qml/AdBlock.js'), 'utf8');
function setup(opts = {}) {
    const handlers = {}, sheets = [];
    let watcher = null, removed = false;
    const context = {
        addEventListener: (name, fn) => handlers[name] = fn,
        encodeURIComponent,
        Components: {interfaces: {nsIHttpChannel: 'http', nsIContentPolicy: {TYPE_DOCUMENT: 6}, nsIDOMWindowUtils: {USER_SHEET: 1}},
            results: {NS_ERROR_ABORT: 0x80004004},
            classes: {'@mozilla.org/observer-service;1': {getService: () => service}}},
    };
    const service = {addObserver: (o, topic) => { assert.strictEqual(topic, 'http-on-modify-request'); watcher = o; },
        removeObserver: () => { removed = true; }};
    if (!opts.noServices) context.Services = {obs: service};
    vm.runInNewContext(source, context);
    function request(host, type) {
        let cancelled = false;
        const channel = {loadInfo: {externalContentPolicyType: type}, URI: {host}, cancel: () => { cancelled = true; }};
        watcher.observe({QueryInterface: () => channel}, 'http-on-modify-request');
        return cancelled;
    }
    return {handlers, sheets, request, watcher: () => watcher, removed: () => removed, context};
}
for (const noServices of [false, true]) {
    const t = setup({noServices});
    assert.ok(t.watcher());
    assert.ok(t.request('securepubads.g.doubleclick.net', 2));
    assert.ok(t.request('DoubleClick.net', 3));
    assert.ok(t.request('widgets.outbrain.com', 2));
    assert.ok(t.request('boot.pbstck.com', 2));
    // Unlisted hosts, look-alikes and bare suffixes pass.
    assert.ok(!t.request('www.lemonde.fr', 3));
    assert.ok(!t.request('notdoubleclick.net', 3));
    assert.ok(!t.request('doubleclick.net.example.org', 3));
    assert.ok(!t.request('net', 3));
    // A page the user opens is never cancelled.
    assert.ok(!t.request('ad.doubleclick.net', 6));
    // Other topics and broken channels are ignored.
    t.watcher().observe({QueryInterface: () => { throw Error('not http'); }}, 'http-on-modify-request');
    t.watcher().observe({}, 'other-topic');
}
{
    const t = setup();
    const loaded = [];
    const win = {location: {protocol: 'https:'}, windowUtils: {loadSheetUsingURIString: (uri, kind) => loaded.push({uri, kind})}};
    t.handlers.DOMWindowCreated({target: {defaultView: win}});
    assert.strictEqual(loaded.length, 1);
    assert.strictEqual(loaded[0].kind, 1);
    const css = decodeURIComponent(loaded[0].uri.split(',').slice(1).join(','));
    assert.ok(css.includes('.dfp-slot') && css.endsWith('{display:none!important}'));
    t.handlers.DOMWindowCreated({target: {defaultView: {location: {protocol: 'about:'}, windowUtils: win.windowUtils}}});
    t.handlers.DOMWindowCreated({target: {defaultView: null}});
    assert.strictEqual(loaded.length, 1);
    t.handlers.unload.call(t.context, {target: t.context});
}
// The host list holds plain lower-case names only.
const list = source.split('var HOSTS = (')[1].split(').split(" ")')[0].match(/"([^"]*)"/g).join(' ').replace(/"/g, '').split(/\s+/).filter(Boolean);
assert.ok(list.length > 150);
assert.strictEqual(new Set(list).size, list.length);
for (const host of list) assert.ok(/^[a-z0-9-]+(\.[a-z0-9-]+)+$/.test(host), host);
console.log('ad block tests passed');
