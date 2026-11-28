import Foundation
import MultipeerConnectivity
import UIKit

/// Lightweight transforms for the native nearby peer-to-peer mode.
/// This exchanges motion state directly between nearby Apple devices;
/// it does not depend on a website, relay server, or WebRTC.
struct PeerTransform: Codable {
    let flying: Bool
    let x: Float
    let y: Float
    let z: Float
    let yaw: Float
    let pitch: Float
    let bank: Float
}

final class NearbySession: NSObject, ObservableObject {
    @Published private(set) var status = "OFFLINE"
    @Published private(set) var peerCount = 0
    @Published private(set) var role = "OFF"

    var onTransform: ((String, PeerTransform) -> Void)?
    var onDisconnect: ((String) -> Void)?

    private static let serviceType = "isleflight"
    private let peerID: MCPeerID
    private let connection: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var seeking = false
    private var hosting = false
    private var invitedIDs = Set<String>()
    private let sender = DispatchQueue(label: "com.isleflight.nearby.send", qos: .utility)

    override init() {
        let suffix = String(Int.random(in: 1000...9999))
        let name = String(UIDevice.current.name.prefix(28)) + " " + suffix
        peerID = MCPeerID(displayName: name)
        connection = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        super.init()
        connection.delegate = self
    }

    func host() {
        stop()
        hosting = true
        role = "HOST"
        status = "WAITING FOR NEARBY PLAYER"
        let service = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil,
                                                serviceType: Self.serviceType)
        service.delegate = self
        advertiser = service
        service.startAdvertisingPeer()
    }

    func join() {
        stop()
        seeking = true
        role = "JOIN"
        status = "SEARCHING FOR NEARBY GAME"
        let service = MCNearbyServiceBrowser(peer: peerID, serviceType: Self.serviceType)
        service.delegate = self
        browser = service
        service.startBrowsingForPeers()
    }

    func stop() {
        hosting = false
        seeking = false
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        browser?.stopBrowsingForPeers()
        browser = nil
        connection.disconnect()
        invitedIDs.removeAll()
        role = "OFF"
        status = "OFFLINE"
        peerCount = 0
    }

    func send(_ transform: PeerTransform) {
        guard let bytes = try? JSONEncoder().encode(transform) else { return }
        sender.async { [weak self] in
            guard let self else { return }
            let recipients = self.connection.connectedPeers
            guard !recipients.isEmpty else { return }
            try? self.connection.send(bytes, toPeers: recipients, with: .unreliable)
        }
    }

    deinit {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        connection.disconnect()
    }
}

extension NearbySession: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                    didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?,
                    invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(hosting, hosting ? connection : nil)
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                    didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.status = "HOST ERROR: \(error.localizedDescription)"
        }
    }
}

extension NearbySession: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
                 withDiscoveryInfo info: [String: String]?) {
        guard seeking, !invitedIDs.contains(peerID.displayName) else { return }
        invitedIDs.insert(peerID.displayName)
        browser.invitePeer(peerID, to: connection, withContext: nil, timeout: 20)
        DispatchQueue.main.async { [weak self] in
            self?.status = "CONNECTING TO \(peerID.displayName)"
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        invitedIDs.remove(peerID.displayName)
    }

    func browser(_ browser: MCNearbyServiceBrowser,
                 didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.status = "JOIN ERROR: \(error.localizedDescription)"
        }
    }
}

extension NearbySession: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID,
                 didChange state: MCSessionState) {
        if state == .notConnected {
            onDisconnect?(peerID.displayName)
            if seeking {
                invitedIDs.remove(peerID.displayName)
            }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.peerCount = session.connectedPeers.count
            if self.peerCount > 0 {
                self.status = "CONNECTED · \(self.peerCount) PEER\(self.peerCount == 1 ? "" : "S")"
            } else if self.hosting {
                self.status = "WAITING FOR NEARBY PLAYER"
            } else if self.seeking {
                self.status = "SEARCHING FOR NEARBY GAME"
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let transform = try? JSONDecoder().decode(PeerTransform.self, from: data) else { return }
        onTransform?(peerID.displayName, transform)
    }

    func session(_ session: MCSession, didReceive stream: InputStream,
                 withName streamName: String, fromPeer peerID: MCPeerID) {}

    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String,
                 fromPeer peerID: MCPeerID, with progress: Progress) {}

    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String,
                 fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}
