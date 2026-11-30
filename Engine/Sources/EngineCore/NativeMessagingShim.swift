import Foundation

/// The native-messaging stub shim injected into converted extensions.
///
/// When `NativeMessagingCallTransform` rewrites call sites to
/// `chrome.runtime.__vibeduckConnectNative` / `__vibeduckSendNativeMessage`,
/// this shim defines those two members as no-op stubs, preventing the
/// `TypeError` that would occur on Safari (R-11).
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
    /// - Plain ES5+ script, no module syntax.
    /// - Wrapped in an IIFE with "use strict" INSIDE the IIFE only.
    /// - Defines `__vibeduckSendNativeMessage` and `__vibeduckConnectNative` on
    ///   `chrome.runtime` and `browser.runtime` (whichever exists).
    /// - Uses `Object.defineProperty` with fallback to plain assignment.
    /// - `sendNativeMessage`: sets `runtime.lastError`, calls callback async, clears error.
    /// - `connectNative`: returns a fake Port with stub event handlers.
    /// - `console.warn` once per context.
    /// - Under ~2 KB.
    static let source: String = """
/* vibeduck-native-messaging-shim v1 */
(function () {
    'use strict';

    function stubEvent() {
        var listeners = [];
        return {
            addListener: function (cb) { listeners.push(cb); },
            removeListener: function (cb) {
                var idx = listeners.indexOf(cb);
                if (idx !== -1) { listeners.splice(idx, 1); }
            },
            hasListener: function (cb) { return listeners.indexOf(cb) !== -1; },
            fire: function () {
                if (typeof setTimeout === 'function') {
                    setTimeout(function () {
                        for (var i = 0; i < listeners.length; i++) {
                            try { listeners[i](); } catch (e) {}
                        }
                    }, 0);
                } else {
                    for (var i = 0; i < listeners.length; i++) {
                        try { listeners[i](); } catch (e) {}
                    }
                }
            }
        };
    }

    function defineruntime(rt) {
        try {
            Object.defineProperty(rt, '__vibeduckSendNativeMessage', {
                value: function (extensionId, message, callback) {
                    var lastError = { message: 'native messaging is not available in this converted Safari extension; the call was ignored' };
                    rt.lastError = lastError;
                    if (typeof callback === 'function') {
                        if (typeof setTimeout === 'function') {
                            setTimeout(function () { callback(); }, 0);
                        } else {
                            callback();
                        }
                    }
                    rt.lastError = undefined;
                    return undefined;
                },
                writable: true,
                configurable: true
            });
        } catch (e) {
            rt.__vibeduckSendNativeMessage = function (extensionId, message, callback) {
                var lastError = { message: 'native messaging is not available in this converted Safari extension; the call was ignored' };
                rt.lastError = lastError;
                if (typeof callback === 'function') {
                    if (typeof setTimeout === 'function') {
                        setTimeout(function () { callback(); }, 0);
                    } else {
                        callback();
                    }
                }
                rt.lastError = undefined;
                return undefined;
            };
        }

        try {
            Object.defineProperty(rt, '__vibeduckConnectNative', {
                value: function (extensionId) {
                    var onDisconnect = stubEvent();
                    return {
                        name: extensionId,
                        onMessage: stubEvent(),
                        onDisconnect: onDisconnect,
                        postMessage: function () {},
                        disconnect: function () {
                            onDisconnect.fire();
                        }
                    };
                },
                writable: true,
                configurable: true
            });
        } catch (e) {
            rt.__vibeduckConnectNative = function (extensionId) {
                var onDisconnect = stubEvent();
                return {
                    name: extensionId,
                    onMessage: stubEvent(),
                    onDisconnect: onDisconnect,
                    postMessage: function () {},
                    disconnect: function () {
                        onDisconnect.fire();
                    }
                };
            };
        }
    }

    var warned = false;

    // chrome.runtime
    if (typeof chrome !== 'undefined' && chrome && chrome.runtime) {
        defineruntime(chrome.runtime);
        if (!warned) {
            console.warn('native messaging is stubbed in this converted extension; calls are no-ops');
            warned = true;
        }
    }

    // browser.runtime (some extensions prefer the WebExtensions namespace)
    if (typeof browser !== 'undefined' && browser && browser.runtime && browser !== chrome) {
        defineruntime(browser.runtime);
        if (!warned) {
            console.warn('native messaging is stubbed in this converted extension; calls are no-ops');
            warned = true;
        }
    }
})();
"""
}
