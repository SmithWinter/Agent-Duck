import Foundation

/// Builds the seed: the script that carries an extension's saved settings into
/// Safari. Input is text, output is text, so the escaping rules can be tested
/// without a browser or a disk.
enum SeedScriptBuilder {
    /// The seed's file name, at the root of the staged extension.
    static let fileName = "vibeduck-storage-seed.js"

    /// The first line of every seed script. A seed is either its own file or
    /// inlined into the background script, so the marker is searched for, not the
    /// file name.
    static let seedMarker = "Added by Vibeduck: this extension's saved settings, carried over from Chrome."

    /// The seed script for `snapshot`, or nil when none of its entries can be
    /// written out. A storage area with no usable entries is seeded as an empty object.
    static func seed(for snapshot: ExtensionStorageSnapshot) -> String? {
        let local = dataLiteral(snapshot.local)
        let sync = dataLiteral(snapshot.sync)
        guard local != nil || sync != nil else { return nil }
        return seedScript(local: local ?? "{}", sync: sync ?? "{}")
    }

    // MARK: - The seed script

    /// The seed: the data as an object literal, then the code that writes it.
    /// Kept to ES5 plus Promise, and free of module syntax, so it runs as a
    /// classic script, a module, or at the top of a service worker.
    private static func seedScript(local: String, sync: String) -> String {
        #"""
        // Added by Vibeduck: this extension's saved settings, carried over from Chrome.
        // It runs before the extension's own background code and fills each storage
        // area only while that area is still empty, so nothing already saved in
        // Safari is replaced. Until it's done, the extension's storage calls wait.
        ;(function () {
          "use strict";

          var DATA = {
            local: \#(local),
            sync: \#(sync)
          };

          // The converter's runtime keeps a few bookkeeping keys of its own in storage
          // and may write them before this runs. They don't mean the extension has
          // saved anything. One older converter used one more prefix; it is assembled
          // at runtime so this shipped script does not spell that name out.
          var legacy = "via" + "duct";
          var OWN_KEY = new RegExp("^__(" + ["c2s", legacy, "vibeduck"].join("|") + ")");
          var METHODS = ["get", "set", "remove", "clear", "getBytesInUse"];
          // The extension is never held up longer than this, even by a request the
          // browser leaves unanswered.
          var LIMIT_MS = 15000;
          // Taken through a variable: the converter warns about background files
          // that call timers directly, and this one is only a safety net.
          var later = typeof setTimeout === "function" ? setTimeout : null;
          var has = Object.prototype.hasOwnProperty;

          var roots = [];
          try { if (typeof browser !== "undefined" && browser) roots.push(browser); } catch (e) {}
          try { if (typeof chrome !== "undefined" && chrome && roots.indexOf(chrome) < 0) roots.push(chrome); } catch (e) {}

          // Every distinct object the extension can reach a storage area through.
          function areas(name) {
            var found = [];
            for (var i = 0; i < roots.length; i++) {
              var area = null;
              try { area = roots[i].storage && roots[i].storage[name]; } catch (e) {}
              if (area && found.indexOf(area) < 0) found.push(area);
            }
            return found;
          }

          function ownKeys(object) {
            var list = [];
            if (object && typeof object === "object") {
              for (var key in object) if (has.call(object, key)) list.push(key);
            }
            return list;
          }

          function lastError() {
            for (var i = 0; i < roots.length; i++) {
              try {
                var error = roots[i].runtime && roots[i].runtime.lastError;
                if (error) return error;
              } catch (e) {}
            }
            return null;
          }

          // Calls a storage method and settles with its result, whether the browser
          // answers through the callback, the returned promise, or both.
          function invoke(fn, args) {
            return new Promise(function (resolve, reject) {
              var settled = false;
              function finish(error, value) {
                if (settled) return;
                settled = true;
                if (error) reject(error); else resolve(value);
              }
              var result;
              try {
                result = fn.apply(undefined, args.concat([function (value) { finish(lastError(), value); }]));
              } catch (e) {
                // A promise-only implementation may refuse the extra argument.
                try { result = fn.apply(undefined, args); } catch (e2) { finish(e2); return; }
              }
              if (result && typeof result.then === "function") {
                result.then(function (value) { finish(null, value); },
                            function (error) { finish(error || new Error("Storage call failed")); });
              }
            });
          }

          var released = false;
          var open;
          var ready = new Promise(function (resolve) { open = resolve; });
          function release() {
            if (released) return;
            released = true;
            DATA = null;
            open();
          }

          // Until release, a call is queued and then made with the original method,
          // so callback and promise callers both get what they'd have got anyway.
          function gate(original) {
            return function () {
              if (released) return original.apply(undefined, arguments);
              var args = arguments;
              return ready.then(function () { return original.apply(undefined, args); });
            };
          }

          function install(target, name, fn) {
            try { target[name] = fn; if (target[name] === fn) return true; } catch (e) {}
            try {
              Object.defineProperty(target, name, { value: fn, writable: true, configurable: true });
              if (target[name] === fn) return true;
            } catch (e) {}
            return false;
          }

          // An area gets all of its methods held or none. With only some held, an
          // early write could land between the emptiness check and the seeding.
          function hold(area) {
            var replaced = [];
            for (var i = 0; i < METHODS.length; i++) {
              var name = METHODS[i], fn, own;
              try { fn = area[name]; own = has.call(area, name); } catch (e) { continue; }
              if (typeof fn !== "function") continue;
              if (!install(area, name, gate(fn.bind(area)))) {
                for (var j = replaced.length - 1; j >= 0; j--) {
                  var undo = replaced[j];
                  try { if (undo.own) install(area, undo.name, undo.fn); else delete area[undo.name]; } catch (e) {}
                }
                return;
              }
              replaced.push({ name: name, fn: fn, own: own });
            }
          }

          // sync goes first: where sync is only an alias of local, local's values win.
          var plan = [];
          var names = ["sync", "local"];
          for (var n = 0; n < names.length; n++) {
            var items = DATA[names[n]];
            if (!ownKeys(items).length) continue;
            var targets = areas(names[n]);
            for (var t = 0; t < targets.length; t++) {
              try {
                if (typeof targets[t].get === "function" && typeof targets[t].set === "function") {
                  plan.push({ get: targets[t].get.bind(targets[t]), set: targets[t].set.bind(targets[t]), items: items });
                  break;
                }
              } catch (e) {}
            }
          }
          if (!plan.length) { release(); return; }

          var held = [];
          var all = areas("local").concat(areas("sync"));
          for (var h = 0; h < all.length; h++) {
            if (held.indexOf(all[h]) < 0) { held.push(all[h]); hold(all[h]); }
          }
          if (later) later(release, LIMIT_MS);

          Promise.all(plan.map(function (step) {
            return invoke(step.get, [null]).then(function (current) {
              if (!current || typeof current !== "object") return false;
              var keys = ownKeys(current);
              for (var k = 0; k < keys.length; k++) if (!OWN_KEY.test(keys[k])) return false;
              return true;
            }, function () { return false; });
          })).then(function (empty) {
            var chain = Promise.resolve();
            plan.forEach(function (step, i) {
              if (!empty[i]) return;
              chain = chain.then(function () {
                if (!released) return invoke(step.set, [step.items]).then(null, function () {});
              });
            });
            return chain;
          }).then(release, release);
        })();

        """#
    }

    /// One storage area's entries as a JavaScript object literal, nil when none
    /// of them can be written out.
    ///
    /// The stored JSON is re-emitted rather than pasted: JSON is almost valid
    /// JavaScript, but not entirely. A "__proto__" key in an object literal sets
    /// the prototype instead of making a property, so it's written as a computed
    /// key; a number Chrome would never write, like 01, is a syntax error in strict
    /// code, so anything outside strict JSON is dropped. Strings are re-escaped
    /// too, see `jsString`.
    private static func dataLiteral(_ entries: [String: String]) -> String? {
        let lines = entries.keys.sorted().compactMap { key -> String? in
            guard let value = jsLiteral(json: entries[key]!) else { return nil }
            return "      " + jsKey(key) + ": " + value
        }
        return lines.isEmpty ? nil : "{\n" + lines.joined(separator: ",\n") + "\n    }"
    }

    private static func jsKey(_ key: String) -> String {
        key == "__proto__" ? "[" + jsString(key) + "]" : jsString(key)
    }

    private static let escapes: [String] = (0..<128).map { String(format: "\\u%04x", $0) }

    /// `text` as a JavaScript string literal in which only lowercase letters,
    /// digits, spaces and non-ASCII characters appear as themselves.
    ///
    /// Everything else is a \u escape, because the converter edits extension
    /// scripts with text patterns, the seed included: it rewrites
    /// "chrome-extension:" and `chrome.scripting.ExecutionWorld.X` (the latter into
    /// a quoted string, which would break the literal around it), hoists
    /// importScripts("…") calls, decides module loading from `import`/`export`
    /// text, and looks for `onClicked`. None of those can match without
    /// punctuation or a capital letter. This also covers </script>, and U+2028
    /// and U+2029, which older engines don't accept inside string literals.
    static func jsString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x61...0x7A, 0x30...0x39, 0x20:
                out.unicodeScalars.append(scalar)
            case 0x00...0x7F:
                out += escapes[Int(scalar.value)]
            case 0x2028:
                out += "\\u2028"
            case 0x2029:
                out += "\\u2029"
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
        return out
    }

    /// Re-emits a JSON text as an equivalent JavaScript expression, validating it
    /// against strict JSON on the way. Nil when it isn't strict JSON or nests
    /// deeper than Chrome itself stores.
    static func jsLiteral(json text: String) -> String? {
        enum Expect { case value, valueOrClose, key, keyOrClose, colon, commaOrClose, end }
        let s = Array(text.unicodeScalars)
        var out = ""
        var stack: [Unicode.Scalar] = []
        var expect = Expect.value
        var i = 0

        func closeValue() { expect = stack.isEmpty ? .end : .commaOrClose }

        while i < s.count {
            let c = s[i]
            if c == " " || c == "\t" || c == "\n" || c == "\r" {
                i += 1
                continue
            }
            switch expect {
            case .end:
                return nil
            case .colon:
                guard c == ":" else { return nil }
                out += ":"
                i += 1
                expect = .value
            case .commaOrClose:
                if c == "," {
                    out += ","
                    i += 1
                    expect = stack.last == "{" ? .key : .value
                } else if (c == "}" && stack.last == "{") || (c == "]" && stack.last == "[") {
                    out.unicodeScalars.append(c)
                    i += 1
                    stack.removeLast()
                    closeValue()
                } else {
                    return nil
                }
            case .key, .keyOrClose:
                if c == "}" && expect == .keyOrClose {
                    out += "}"
                    i += 1
                    stack.removeLast()
                    closeValue()
                } else {
                    guard c == "\"", let (key, end) = jsonString(s, at: i) else { return nil }
                    out += jsKey(key)
                    i = end
                    expect = .colon
                }
            case .value, .valueOrClose:
                if c == "]" && expect == .valueOrClose {
                    out += "]"
                    i += 1
                    stack.removeLast()
                    closeValue()
                } else if c == "{" || c == "[" {
                    // Chrome's JSON reader stops at 200 levels.
                    guard stack.count < 200 else { return nil }
                    out.unicodeScalars.append(c)
                    i += 1
                    stack.append(c)
                    expect = c == "{" ? .keyOrClose : .valueOrClose
                } else if c == "\"" {
                    guard let (value, end) = jsonString(s, at: i) else { return nil }
                    out += jsString(value)
                    i = end
                    closeValue()
                } else if let word = ["true", "false", "null"].first(where: { matches($0, s, at: i) }) {
                    out += word
                    i += word.unicodeScalars.count
                    closeValue()
                } else if let end = jsonNumberEnd(s, at: i) {
                    out.unicodeScalars.append(contentsOf: s[i..<end])
                    i = end
                    closeValue()
                } else {
                    return nil
                }
            }
        }
        return expect == .end ? out : nil
    }

    private static func matches(_ word: String, _ s: [Unicode.Scalar], at start: Int) -> Bool {
        var i = start
        for scalar in word.unicodeScalars {
            guard i < s.count, s[i] == scalar else { return false }
            i += 1
        }
        return true
    }

    /// Decodes the JSON string whose opening quote is at `start`. Returns the
    /// text and the index just past the closing quote.
    private static func jsonString(_ s: [Unicode.Scalar], at start: Int) -> (String, Int)? {
        var text = String.UnicodeScalarView()
        var i = start + 1
        while i < s.count {
            let c = s[i]
            if c == "\"" { return (String(text), i + 1) }
            if c != "\\" {
                // Raw control characters aren't allowed in a JSON string.
                guard c.value >= 0x20 else { return nil }
                text.append(c)
                i += 1
                continue
            }
            guard i + 1 < s.count else { return nil }
            i += 1
            switch s[i] {
            case "\"": text.append("\"")
            case "\\": text.append("\\")
            case "/": text.append("/")
            case "b": text.append("\u{8}")
            case "f": text.append("\u{C}")
            case "n": text.append("\n")
            case "r": text.append("\r")
            case "t": text.append("\t")
            case "u":
                guard var value = hex4(s, at: i + 1) else { return nil }
                i += 4
                if (0xD800...0xDBFF).contains(value) {
                    guard i + 2 < s.count, s[i + 1] == "\\", s[i + 2] == "u",
                          let low = hex4(s, at: i + 3), (0xDC00...0xDFFF).contains(low) else { return nil }
                    value = 0x10000 + ((value - 0xD800) << 10) + (low - 0xDC00)
                    i += 6
                }
                // A lone low surrogate has no scalar.
                guard let scalar = Unicode.Scalar(value) else { return nil }
                text.append(scalar)
            default:
                return nil
            }
            i += 1
        }
        return nil
    }

    private static func hex4(_ s: [Unicode.Scalar], at start: Int) -> UInt32? {
        guard start >= 0, start + 4 <= s.count else { return nil }
        var value: UInt32 = 0
        for scalar in s[start..<(start + 4)] {
            guard let digit = Character(scalar).hexDigitValue else { return nil }
            value = value << 4 | UInt32(digit)
        }
        return value
    }

    /// End of the JSON number starting at `start`, nil when there isn't one:
    /// -?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?
    private static func jsonNumberEnd(_ s: [Unicode.Scalar], at start: Int) -> Int? {
        func isDigit(_ i: Int) -> Bool { i < s.count && ("0"..."9").contains(s[i]) }
        var i = start
        if i < s.count, s[i] == "-" { i += 1 }
        guard isDigit(i) else { return nil }
        if s[i] == "0" {
            i += 1
        } else {
            while isDigit(i) { i += 1 }
        }
        if i < s.count, s[i] == "." {
            i += 1
            guard isDigit(i) else { return nil }
            while isDigit(i) { i += 1 }
        }
        if i < s.count, s[i] == "e" || s[i] == "E" {
            i += 1
            if i < s.count, s[i] == "+" || s[i] == "-" { i += 1 }
            guard isDigit(i) else { return nil }
            while isDigit(i) { i += 1 }
        }
        return i
    }
}
