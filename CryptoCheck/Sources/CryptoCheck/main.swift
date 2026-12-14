// 加密一致性验证：Swift 实现 vs 云藏 JS(noble) 生成的黄金向量
// 由 workflow 在编译前把 VaultCrypto.swift 拷入本 target 一起编译。
import Foundation
import CryptoKit

func data(_ hex: String) -> Data {
    var d = Data(); var i = hex.startIndex
    while i < hex.endIndex {
        let j = hex.index(i, offsetBy: 2)
        d.append(UInt8(hex[i..<j], radix: 16)!)
        i = j
    }
    return d
}

func check(_ name: String, _ got: String, _ expect: String) -> Bool {
    let ok = (got == expect)
    print("\(ok ? "PASS" : "FAIL") \(name)")
    if !ok { print("  got=\(got)\n  exp=\(expect)") }
    return ok
}

var allOK = true

let salt = data("01020304050607080102030405060708")
do {
    let mk = try VaultCrypto.deriveMasterKey(password: "Test@Password123", salt: salt)
    allOK = check("Argon2id masterKey",
        mk.map { String(format: "%02x", $0) }.joined(),
        "9f62f932d2a5882bc55536d8da9b22250b1aae4a3492434a48a832dd7087d8c1") && allOK
} catch { print("FAIL Argon2id threw: \(error)"); allOK = false }

let mk = data("9f62f932d2a5882bc55536d8da9b22250b1aae4a3492434a48a832dd7087d8c1")
let sub = VaultCrypto.deriveSubkeys(masterKey: mk, salt: salt)
let authHex = sub.authKey.withUnsafeBytes { Data($0).map { String(format:"%02x",$0) }.joined() }
let wrapHex = sub.wrapKey.withUnsafeBytes { Data($0).map { String(format:"%02x",$0) }.joined() }
if authHex != "bd1e11cfa51980de04b905b8fbc37b66567076b57766aaf2a7d7de4da80f84ba" { print("FAIL HKDF authKey \(authHex)"); allOK = false }
else { print("PASS HKDF authKey") }
if wrapHex != "3c593fd1b9eaf49f3a0e7c61ad90ee9b7b183aeecc60ca1e62e0ac89589d161b" { print("FAIL HKDF wrapKey \(wrapHex)"); allOK = false }
else { print("PASS HKDF wrapKey") }

let ak = data("bd1e11cfa51980de04b905b8fbc37b66567076b57766aaf2a7d7de4da80f84ba")
// authHash 与 JS 侧一致返回 base64：b64e(SHA256(authKey))
let ah = VaultCrypto.authHash(authKey: SymmetricKey(data: ak))
if ah != "jGs8blUSD+74HhFA13Wt1x/VisGdinE6IJlKIGxkwss=" { print("FAIL authHash \(ah)"); allOK = false }
else { print("PASS authHash") }

do {
    let wk = SymmetricKey(data: data("3c593fd1b9eaf49f3a0e7c61ad90ee9b7b183aeecc60ca1e62e0ac89589d161b"))
    let blob = data("3031323334353637383961624bfbbe6f8890086b1579e0ff8a2b607c31d2591fa85c1103b930d62c601ff4d627c0673f75b1480fd36217b9df60cc8d")
    let plain = try VaultCrypto.aesDecrypt(key: wk, blob: blob, aad: "pv:accountkey")
    let ph = plain.map { String(format:"%02x",$0) }.joined()
    if ph != "abababababababababababababababababababababababababababababababab" { print("FAIL AES-GCM \(ph)"); allOK = false }
    else { print("PASS AES-GCM") }
} catch { print("FAIL AES-GCM threw: \(error)"); allOK = false }

if !allOK { exit(1) }
print("ALL_CRYPTO_VECTORS_PASS")
