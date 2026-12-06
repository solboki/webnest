// Fixed packaged frame script. Tells the keyboard which text surrounds the
// caret in the focused field (input, textarea or rich text editor), so that
// word prediction follows what was typed. The engine's own handler covers
// only some fields and stays silent in rich text editors such as the ones of
// chat and mail sites. The text goes only to this app's keyboard connection,
// through the engine's input-method message: no network, no storage.
(function () {
    "use strict";
    var BLOCK = /^(P|DIV|LI|H[1-6]|PRE|BLOCKQUOTE|TD|TH|DD|DT|BODY)$/;
    var TEXT_TYPES = /^(text|search|url|email|tel|)$/;
    var reported = false;
    var pending = false;
    // While the keyboard composes a word (preedit), the engine already puts
    // it in the field. Reporting it would show the keyboard its own unfinished
    // word as typed text: the keyboard would take it back, lose letters and
    // stop predicting. Report again once the word is committed.
    var composing = false;

    function post(name, data) {
        var id = Services.embedlite.getIDByWindow(content);
        Services.embedlite.sendAsyncMessage(id, name, JSON.stringify(data));
    }
    function focusedField() {
        var el = content.document.activeElement;
        // Rich editors and fields inside same-origin frames.
        while (el && (el.localName === "iframe" || el.localName === "frame") && el.contentDocument)
            el = el.contentDocument.activeElement;
        return el || null;
    }
    function block(node, host) {
        var el = node.nodeType === 1 ? node : node.parentElement;
        while (el && el !== host && !BLOCK.test(el.tagName)) el = el.parentElement;
        return el && host.contains(el) ? el : host;
    }
    function offsetIn(root, node, offset) {
        var r = root.ownerDocument.createRange();
        r.selectNodeContents(root);
        r.setEnd(node, offset);
        return r.toString().length;
    }
    function context(el) {
        var tag = el.localName;
        if (tag === "textarea" || (tag === "input" && TEXT_TYPES.test(el.type || ""))) {
            if (el.readOnly || el.disabled) return null;
            var a = el.selectionDirection === "backward" ? el.selectionEnd : el.selectionStart;
            var c = el.selectionDirection === "backward" ? el.selectionStart : el.selectionEnd;
            return {text: el.value, cursor: c, anchor: a};
        }
        if (!el.isContentEditable) return null;
        var sel = el.ownerDocument.defaultView.getSelection();
        if (!sel || sel.rangeCount === 0 || !el.contains(sel.focusNode)) return null;
        var root = block(sel.focusNode, el);
        var cursor = offsetIn(root, sel.focusNode, sel.focusOffset);
        var anchor = root.contains(sel.anchorNode) ? offsetIn(root, sel.anchorNode, sel.anchorOffset) : cursor;
        return {text: root.textContent, cursor: cursor, anchor: anchor};
    }
    function update() {
        pending = false;
        if (composing) return;
        try {
            var el = focusedField();
            var ctx = el && context(el);
            if (!ctx) {
                if (reported) { reported = false; post("InputMethodHandler:ResetInputContext", []); }
                return;
            }
            // The keyboard only needs nearby text.
            var start = Math.max(0, Math.min(ctx.cursor, ctx.anchor) - 2000);
            var end = Math.min(ctx.text.length, Math.max(ctx.cursor, ctx.anchor) + 500);
            post("InputMethodHandler:SetInputContext",
                 {surroundingText: ctx.text.substring(start, end),
                  cursorPosition: ctx.cursor - start, anchorPosition: ctx.anchor - start});
            reported = true;
        } catch (e) { /* Prediction then works without context, as before. */ }
    }
    function schedule() {
        // Once per event burst, after the page has handled the event.
        if (pending) return;
        pending = true;
        content.setTimeout(update, 0);
    }
    addEventListener("compositionstart", function () { composing = true; }, true);
    addEventListener("compositionend", function () { composing = false; schedule(); }, true);
    addEventListener("focus", function () { composing = false; schedule(); }, true);
    addEventListener("blur", schedule, true);
    addEventListener("input", schedule, true);
    addEventListener("selectionchange", schedule, true);
    addEventListener("selectionchange", schedule, false);
    addEventListener("keyup", schedule, true);
})();
