// Loads a QML JavaScript file (plain ES5 functions, no exports) into a fresh VM
// context, the way QML imports it, with a minimal stand-in for Qt's locale formatting.
"use strict"
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const root = path.join(__dirname, "..")

// Qt extends Number.prototype.toLocaleString(locale, format, precision); this mimics
// a Finnish locale: no-break space as group separator, comma as decimal point.
const qtPrelude = `
Number.prototype.toLocaleString = function(locale, format, precision) {
    var parts = Math.abs(this).toFixed(precision).split(".")
    var whole = parts[0].replace(/\\B(?=(\\d{3})+(?!\\d))/g, "\\u00a0")
    return (this < 0 ? "-" : "") + whole + (parts.length > 1 ? "," + parts[1] : "")
}
var Qt = { locale: function() { return "fi_FI" } }
`

function loadQmlJs(...files) {
    const context = vm.createContext({})
    vm.runInContext(qtPrelude, context)
    for (const file of files)
        vm.runInContext(fs.readFileSync(path.join(root, file), "utf8"), context, { filename: file })
    return context
}

// values created inside the VM have their own prototypes; round-trip for deepStrictEqual
function plain(value) {
    return JSON.parse(JSON.stringify(value))
}

module.exports = { loadQmlJs, plain, root }
