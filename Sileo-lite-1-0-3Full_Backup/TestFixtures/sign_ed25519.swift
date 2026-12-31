import Foundation
import CryptoKit

// Reads index bytes from stdin, prints a fresh Ed25519 test key and signature.
let data = FileHandle.standardInput.readDataToEndOfFile()
let key = Curve25519.Signing.PrivateKey()
let signature = try key.signature(for: data)
let result: [String: String] = [
    "publicKey": key.publicKey.rawRepresentation.base64EncodedString(),
    "signature": signature.base64EncodedString()
]
let json = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
FileHandle.standardOutput.write(json)
