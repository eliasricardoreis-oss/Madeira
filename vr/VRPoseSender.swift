// Adicionar ao alvo do app Madeira e chamar VRPoseSender.shared.start() ao abrir o jogo.
// Precisa de NSCameraUsageDescription no Info.plist. Nao testado.
import ARKit
import Vision
import Network

final class VRPoseSender: NSObject, ARSessionDelegate {
    static let shared = VRPoseSender()
    private let session = ARSession()
    private let link = NWConnection(host: "127.0.0.1", port: 5555, using: .udp)
    private let queue = DispatchQueue(label: "vr.pose")
    private var busy = false
    private var data: [Float] = [0,1.6,0,0,0,0,1, -0.2,1.2,-0.3,0,0,0,1, 0.2,1.2,-0.3,0,0,0,1, 0,0,0,0]

    func start() {
        link.start(queue: queue)
        session.delegate = self
        session.delegateQueue = queue
        session.run(ARWorldTrackingConfiguration())
    }

    func session(_ s: ARSession, didUpdate frame: ARFrame) {
        let cam = frame.camera.transform, k = frame.camera.intrinsics
        put(0, simd_float3(cam.columns.3.x, cam.columns.3.y + 1.6, cam.columns.3.z), simd_quatf(cam))
        data.withUnsafeBytes { link.send(content: Data($0), completion: .idempotent) }
        if busy { return }
        busy = true
        let image = frame.capturedImage
        DispatchQueue.global(qos: .userInteractive).async { [self] in
            let request = VNDetectHumanHandPoseRequest()
            request.maximumHandCount = 2
            try? VNImageRequestHandler(cvPixelBuffer: image, orientation: .up).perform([request])
            let size = SIMD2<Float>(Float(CVPixelBufferGetWidth(image)), Float(CVPixelBufferGetHeight(image)))
            queue.async { self.hands(request.results ?? [], size, k, cam); self.busy = false }
        }
    }

    private func put(_ i: Int, _ p: simd_float3, _ q: simd_quatf) {
        data.replaceSubrange(i * 7 ..< i * 7 + 7, with: [p.x, p.y, p.z, q.imag.x, q.imag.y, q.imag.z, q.real])
    }

    private func hands(_ found: [VNHumanHandPoseObservation], _ size: SIMD2<Float>, _ k: simd_float3x3, _ cam: simd_float4x4) {
        data.replaceSubrange(21..<25, with: [0, 0, 0, 0])
        for hand in found {
            let side = hand.chirality == .left ? 0 : 1
            guard let pts = try? hand.recognizedPoints(.all) else { continue }
            func px(_ j: VNHumanHandPoseObservation.JointName) -> SIMD2<Float>? {
                guard let p = pts[j], p.confidence > 0.3 else { return nil }
                return SIMD2(Float(p.location.x), Float(1 - p.location.y)) * size
            }
            guard let wrist = px(.wrist), let mcp = px(.middleMCP) else { continue }
            let palm = max(simd_distance(wrist, mcp), 5)
            let z = min(max(k[0][0] * 0.09 / palm, 0.15), 1)
            let c = simd_float4((wrist.x - k[2][0]) * z / k[0][0], -(wrist.y - k[2][1]) * z / k[1][1], -z, 1)
            let w = cam * c
            put(side + 1, simd_float3(w.x, w.y + 1.6, w.z), simd_quatf(cam))
            func near(_ a: VNHumanHandPoseObservation.JointName, _ b: SIMD2<Float>?, _ limit: Float) -> Bool {
                guard let p = px(a), let b else { return false }
                return simd_distance(p, b) < palm * limit
            }
            let fist = near(.middleTip, wrist, 1.2) && near(.ringTip, wrist, 1.2)
            let a = !fist && near(.thumbTip, px(.middleTip), 0.3)
            data[21 + side * 2] = Float((a ? 1 : 0) + (fist ? 2 : 0))
            data[22 + side * 2] = !fist && near(.thumbTip, px(.indexTip), 0.3) ? 1 : 0
        }
    }
}
