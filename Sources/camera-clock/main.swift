import CameraCore
import Foundation
import GPhoto

let usage = """
Usage : camera-clock <commande> [--port <port>] [--json]
  list      appareils détectés
  status    heure de l'appareil, écart avec le Mac et informations disponibles
  sync      met l'appareil à l'heure du Mac, puis relit l'heure pour vérifier
  set <réglage> <texte> [<réglage> <texte>…]
            modifie ownername (propriétaire), artist (auteur) ou copyright, puis relit
"""

// Read the Mac's time zone before neutralising TZ.
let zone = TimeZone(identifier: TimeZone.current.identifier) ?? TimeZone.current
GPhoto.useNeutralTimeZone()

var arguments = Array(CommandLine.arguments.dropFirst())
let json = arguments.contains("--json")
arguments.removeAll { $0 == "--json" }
var wantedPort: String?
if let index = arguments.firstIndex(of: "--port"), index + 1 < arguments.count {
    wantedPort = arguments[index + 1]
    arguments.removeSubrange(index...index + 1)
}

func chooseCamera() throws -> DetectedCamera {
    let cameras = try GPhoto.detect().filter { wantedPort == nil || $0.port == wantedPort }
    guard let first = cameras.first else {
        throw CameraError(.notFound, "Aucun appareil détecté. Vérifiez qu'il est allumé et branché.")
    }
    guard cameras.count == 1 else {
        throw CameraError(.other, "Plusieurs appareils sont branchés. Précisez --port (voir la commande list).")
    }
    return first
}

func run(_ command: String) throws -> Reply {
    let service = CameraService(zone: zone, open: GPhoto.open)
    switch command {
    case "list": return Reply(cameras: try GPhoto.detect())
    case "status": return Reply(status: try service.status(of: chooseCamera()))
    case "sync": return Reply(status: try service.synchronize(chooseCamera()))
    default:
        let pairs = stride(from: 1, to: arguments.count, by: 2).map { (arguments[$0], arguments[$0 + 1]) }
        return Reply(status: try service.setTexts(Dictionary(pairs) { $1 }, on: chooseCamera()))
    }
}

func printText(_ reply: Reply) {
    if let cameras = reply.cameras {
        print(cameras.isEmpty ? "Aucun appareil détecté." : cameras.map { "\($0.model)\t\($0.port)" }.joined(separator: "\n"))
    }
    if let status = reply.status {
        print("Appareil : \(status.camera.model) (\(status.camera.port))")
        if let clock = status.clock {
            print("Heure de l'appareil : \(clock.camera.formatted())")
            print("Heure du Mac : \(WallClock(date: clock.readAt, in: zone).formatted()) (\(zone.identifier))")
            print("Écart : \(ClockOffset.describe(clock.offset)) (\(clock.offset) s)")
            print("Réglable par USB : \(clock.writable ? "oui" : "non")")
        } else {
            print("Horloge : non exposée par cet appareil")
        }
        status.texts.forEach { print("\($0.label) : \($0.value.isEmpty ? "(vide)" : $0.value)") }
        status.info.forEach { print("\($0.name) : \($0.value)") }
    }
    if let error = reply.error {
        FileHandle.standardError.write(Data("Erreur : \(error.message)\n".utf8))
    }
}

let isSimple = arguments.count == 1 && ["list", "status", "sync"].contains(arguments[0])
let isSet = arguments.first == "set" && arguments.count >= 3 && arguments.count % 2 == 1
guard isSimple || isSet else {
    print(usage)
    exit(64)
}

var reply: Reply
do {
    reply = try run(arguments[0])
} catch {
    reply = Reply(error: error as? CameraError ?? CameraError(.other, error.localizedDescription))
}
if json {
    FileHandle.standardOutput.write(try JSONEncoder().encode(reply))
} else {
    printText(reply)
}
exit(reply.error == nil ? 0 : 1)
