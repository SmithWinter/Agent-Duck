// Reduced from `assets/salesforce-urls.D7tpEDx1.js` in SFDC Police 1.1.20
// (store id pjpcgahadclnombmadpnhpkhlabccdno), the chunk the engine rejected.
//
// Both lines are verbatim from that file, at their original byte offsets:
// `import.meta` at byte 710 inside function `f`, and the `location.protocol`
// comparison against the extension scheme at byte 106800. The 138 KB file around
// them is other bundle code; it is the two constructs that interact, because the
// scheme rewrite has to survive a parse check on a module whose body also uses
// module-only expression syntax.
//
// The export form is the file's own tail (`export{…}` at byte 137520), cut to
// the three bindings these lines define.
function f(e){return import.meta.resolve?new URL(import.meta.resolve(e)):new URL(e,import.meta.url)}
var al=()=>typeof location<`u`&&location.protocol===`chrome-extension:`,ol=!1;
export{al as isExtensionProtocol,ol as onExtensionPage,f as resolveAsset};
