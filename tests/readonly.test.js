"use strict"
// Guards the read-only promise and the Qt 5.6 (ES5) constraint by scanning the sources.
const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const { root } = require("./qmljs")

function files(dir, exts) {
    const out = []
    for (const entry of fs.readdirSync(path.join(root, dir), { withFileTypes: true })) {
        const rel = path.join(dir, entry.name)
        if (entry.isDirectory())
            out.push(...files(rel, exts))
        else if (exts.some(e => entry.name.endsWith(e)))
            out.push(rel)
    }
    return out
}

const allowedPost = ["/iserver/auth/status", "/iserver/account", "/iserver/reauthenticate",
                     "/tickle", "/logout"]

test("the C++ gateway only allows POST to the session endpoints", () => {
    const src = fs.readFileSync(path.join(root, "src/gateway.cpp"), "utf8")
    const block = src.match(/kPostPaths\[\] = \{([\s\S]*?)\};/)
    assert.ok(block, "kPostPaths allowlist present")
    const paths = [...block[1].matchAll(/"([^"]*)"/g)].map(m => m[1])
    assert.deepEqual(paths.sort(), [...allowedPost].sort())
    assert.match(src, /if \(!isReadOnlyRequest\(method, apiPath\)\)/)
})

test("QML only POSTs to allowed endpoints and never references order endpoints", () => {
    for (const file of files("qml", [".qml", ".js"])) {
        const src = fs.readFileSync(path.join(root, file), "utf8")
        for (const m of src.matchAll(/gateway\.request\(\s*"(\w+)"\s*,\s*"([^"?]*)/g)) {
            assert.ok(m[1] === "GET" || m[1] === "POST", `${file}: method ${m[1]}`)
            if (m[1] === "POST")
                assert.ok(allowedPost.includes(m[2]), `${file}: POST ${m[2]}`)
        }
        assert.doesNotMatch(src, /\/orders?\b|\/reply\/|whatif/i, file)
    }
})

test("QML JavaScript stays ES5 for Qt 5.6", () => {
    for (const file of files("qml", [".qml", ".js"])) {
        const src = fs.readFileSync(path.join(root, file), "utf8")
            .replace(/\/\/.*$/gm, "")
        assert.doesNotMatch(src, /=>|\blet\s|\bconst\s|`|\bclass\s+\w+\s*\{/, file)
    }
})
