import Foundation

/// The native-messaging stub shim injected into converted extensions.
///
/// When `NativeMessagingCallTransform` rewrites call sites to
/// `chrome.runtime.__vibeduckConnectNative` / `__vibeduckSendNativeMessage`,
/// this shim defines those two members as no-op stubs, preventing the
/// `TypeError` that would otherwise occur on Safari (R-11).
///
/// The shim is prepended at the directive prologue end of each file that has
/// at least one rewritten call site and does not already contain the marker.
/// An insertion edit has `range.count == 0` so it consumes no diff budget.
///
/// Design (ADR-0006 direction A): per-file prepend rather than a single injection
/// point, because the transform's `mayApply` covers every .js/.mjs in the
/// extension (background worker, popup, options page, content scripts). A shim
/// hooked only into the background would leave popup/options contexts without
/// the members.
enum NativeMessagingShim {
    /// Marker comment that marks a file as already having the shim.
    /// Used for idempotency: the transform greps for this marker before prepending.
    static let marker = "vibeduck-native-messaging-shim v1"

    /// The full shim source as a Swift string constant.
    ///
    /// Requirements:
    /// - Plain ES5+ script, no module syntax; must parse as a classic script
    ///   and as a module (plain statements before import/export are legal at
    ///   module top level).
    /// - Wrapped in an IIFE with "use strict" INSIDE the IIFE only (never emit
    ///   a top-level directive, so prepending cannot demote the file's own
    ///   strict mode).
    /// - Defines the two members only when absent, via Object.defineProperty
    ///   with a plain-assignment fallback inside try/catch (the native slots
    ///   resist overwriting EXISTING members; these two names are new own
    ///   properties — which is exactly why the transform rewrites call sites
    ///   to them).
    /// - `sendNativeMessage`: sets `runtime.lastError` so the callback can read
    ///   it, calls the callback asynchronously, clears lastError after the
    ///   callback returns (mirroring Chrome), returns undefined. `lastError` is
    ///   a readonly IDL member in some engines, so a strict-mode assignment can
    ///   throw TypeError — the exact failure this shim exists to prevent — hence
    ///   the defensive `setLastError` (plain assignment, defineProperty fallback).
    /// - `connectNative`: returns a fake Port whose `onDisconnect` fires once,
    ///   asynchronously — no host exists in a converted Safari extension.
    /// - `console.warn` once per context that native messaging is stubbed.
    static let source: String = """
/* vibeduck-native-messaging-shim v1 */
(function () {
    'use strict';

    var LAST_ERROR = 'native messaging is not available in this converted Safari extension; the call was ignored';

    function stubEvent() {
        var listeners = [];
        var fired = false;
        return {
            addListener: function (cb) { listeners.push(cb); },
            removeListener: function (cb) {
                var i = listeners.indexOf(cb);
                if (i !== -1) { listeners.splice(i, 1); }
            },
            hasListener: function (cb) { return listeners.indexOf(cb) !== -1; },
            fire: function () {
                // Chrome fires each event at most once; without the guard a
                // port.disconnect() after the auto-fire would run handlers twice.
                if (fired) { return; }
                fired = true;
                var run = function () {
                    var cbs = listeners;
                    listeners = [];
                    for (var i = 0; i < cbs.length; i++) {
                        try { cbs[i](); } catch (e) {}
                    }
                };
                if (typeof setTimeout === 'function') { setTimeout(run, 0); } else { run(); }
            }
        };
    }

    // runtime.lastError may be a readonly IDL slot: a strict-mode assignment
    // to a read-only property throws TypeError, which is the exact failure
    // this shim exists to prevent. Set it defensively instead.
    function setLastError(rt, value) {
        try { rt.lastError = value; return; } catch (e) {}
        try {
            Object.defineProperty(rt, 'lastError', { value: value, writable: true, configurable: true });
        } catch (e2) {}
    }

    function sendNativeMessageStub(rt) {
        return function (extensionId, message, callback) {
            setLastError(rt, { message: LAST_ERROR });
            var done = function () {
                if (typeof callback === 'function') { callback(); }
                setLastError(rt, undefined);
            };
            if (typeof setTimeout === 'function') { setTimeout(done, 0); } else { done(); }
            return undefined;
        };
    }

    function connectNativeStub() {
        return function (extensionId) {
            var onDisconnect = stubEvent();
            var port = {
                name: extensionId,
                onMessage: stubEvent(),
                onDisconnect: onDisconnect,
                postMessage: function () {},
                disconnect: function () { onDisconnect.fire(); }
            };
            onDisconnect.fire();
            return port;
        };
    }

    function define(rt, name, fn) {
        if (typeof rt[name] === 'function') { return; }
        try {
            Object.defineProperty(rt, name, { value: fn, writable: true, configurable: true });
        } catch (e) {
            try { rt[name] = fn; } catch (e2) {}
        }
    }

    function install(rt) {
        define(rt, '__vibeduckSendNativeMessage', sendNativeMessageStub(rt));
        define(rt, '__vibeduckConnectNative', connectNativeStub());
    }

    var warned = false;
    function warnOnce() {
        if (warned) { return; }
        warned = true;
        console.warn('native messaging is stubbed in this converted extension; calls are no-ops');
    }

    if (typeof chrome !== 'undefined' && chrome && chrome.runtime) { install(chrome.runtime); warnOnce(); }
    if (typeof browser !== 'undefined' && browser && browser.runtime && browser !== chrome) { install(browser.runtime); warnOnce(); }
})();
"""
}
