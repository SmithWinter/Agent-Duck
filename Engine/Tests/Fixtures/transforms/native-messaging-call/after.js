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
})();const port = chrome.runtime.__vibeduckConnectNative("com.example.host");
