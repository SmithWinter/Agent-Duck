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
const port = chrome.runtime.__vibeduckConnectNative("com.example.host");
