// Checks the keyboard context frame script with a minimal DOM stand-in.
const assert = require('assert');
const vm = require('vm');
const fs = require('fs');
const source = fs.readFileSync(require('path').join(__dirname, '../qml/InputContext.js'), 'utf8');

const handlers = {}, messages = [];
const doc = {activeElement: null};
const context = {
    addEventListener: (name, fn) => (handlers[name] = handlers[name] || []).push(fn),
    content: {document: doc, setTimeout: (fn) => fn()},
    Services: {embedlite: {getIDByWindow: () => 7,
        sendAsyncMessage: (id, topic, data) => messages.push({id, topic, data: JSON.parse(data)})}},
};
vm.runInNewContext(source, context);
const fire = (name) => handlers[name].forEach(fn => fn({}));

doc.activeElement = {localName: 'textarea', value: 'bonjour le monde', selectionStart: 8, selectionEnd: 8, selectionDirection: 'none'};
fire('input');
assert.equal(messages.length, 1);
assert.equal(messages[0].id, 7);
assert.equal(messages[0].topic, 'InputMethodHandler:SetInputContext');
assert.deepEqual(messages[0].data, {surroundingText: 'bonjour le monde', cursorPosition: 8, anchorPosition: 8});

// The word being composed (preedit) is never reported as typed text.
fire('compositionstart');
doc.activeElement.value = 'bonjour salle monde';
fire('input');
assert.equal(messages.length, 1);
doc.activeElement.value = 'bonjour salut le monde'; doc.activeElement.selectionStart = doc.activeElement.selectionEnd = 13;
fire('compositionend');
assert.equal(messages.length, 2);
assert.deepEqual(messages[1].data, {surroundingText: 'bonjour salut le monde', cursorPosition: 13, anchorPosition: 13});

// A long text is cut around the caret, with positions moved accordingly.
const long = 'a'.repeat(5000) + 'b'.repeat(1000);
doc.activeElement = {localName: 'input', type: 'text', value: long, selectionStart: 5000, selectionEnd: 5000};
fire('keyup');
const last = messages.at(-1).data;
assert.equal(last.surroundingText.length, 2500);
assert.equal(last.cursorPosition, 2000);
assert.equal(last.surroundingText[last.cursorPosition], 'b');

// Password fields are never reported; the keyboard context is reset instead.
doc.activeElement = {localName: 'input', type: 'password', value: 'secret', selectionStart: 6, selectionEnd: 6};
fire('focus');
assert.equal(messages.at(-1).topic, 'InputMethodHandler:ResetInputContext');
const count = messages.length;
fire('input');
assert.equal(messages.length, count, 'no second reset');
assert(!messages.some(m => JSON.stringify(m.data).includes('secret')));

// Read-only fields and non-editable elements report nothing.
doc.activeElement = {localName: 'textarea', readOnly: true, value: 'x', selectionStart: 0, selectionEnd: 0};
fire('input');
doc.activeElement = {localName: 'div', isContentEditable: false};
fire('input');
assert.equal(messages.length, count);

// A failing bridge leaves the page alone.
context.Services.embedlite.sendAsyncMessage = () => { throw Error('bridge failure'); };
doc.activeElement = {localName: 'textarea', value: 'abc', selectionStart: 1, selectionEnd: 1};
fire('input');
console.log('input context tests passed');
