import AVFoundation
import CoreImage
import Vision
import ImageIO

// A CGImage snapshot is immutable. Pixel buffers and Vision objects never leave frames.
struct HandFrame: @unchecked Sendable {
    let image: CGImage
    let tip: CGPoint?
    let time: Double
}

final class HandCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    typealias Sink = @MainActor @Sendable (HandFrame) -> Void
    private let control = DispatchQueue(label: "astra.camera.session", qos: .userInitiated)
    private let frames = DispatchQueue(label: "astra.camera.vision", qos: .userInitiated)
    private let session = AVCaptureSession()    // control only
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let pose = VNDetectHumanHandPoseRequest() // frames only after init
    private let receive: Sink

    init(receive: @escaping Sink) {
        self.receive = receive
        super.init()
        pose.maximumHandCount = 1
    }

    func start(failed: @escaping @MainActor @Sendable (String) -> Void) {
        control.async { [self] in
            do {
                try configure()
                session.startRunning()
                if !session.isRunning { throw ToyError.message("Камера занята или недоступна.") }
            } catch {
                let message = error.localizedDescription
                Task { @MainActor in failed(message) }
            }
        }
    }

    // Synchronous barrier on exit. Neither capture queue ever waits for the UI.
    func stop() {
        control.sync {
            if session.isRunning { session.stopRunning() }
            for output in session.outputs {
                (output as? AVCaptureVideoDataOutput)?.setSampleBufferDelegate(nil, queue: nil)
                session.removeOutput(output)
            }
            for input in session.inputs { session.removeInput(input) }
        }
    }

    private func configure() throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        else { throw ToyError.message("Нужна задняя камера iPhone.") }
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureVideoDataOutput()
        guard session.canAddInput(input), session.canSetSessionPreset(.vga640x480)
        else { throw ToyError.message("Формат камеры недоступен.") }
        session.sessionPreset = .vga640x480
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        guard session.canAddOutput(output) else { throw ToyError.message("Нет видеовыхода.") }
        session.addOutput(output)
        guard let link = output.connection(with: .video), link.isVideoRotationAngleSupported(90)
        else { throw ToyError.message("Не поддерживается портретный видеопоток.") }
        link.videoRotationAngle = 90
        if link.isVideoMirroringSupported {
            link.automaticallyAdjustsVideoMirroring = false
            link.isVideoMirrored = false
        }
        output.setSampleBufferDelegate(self, queue: frames)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        autoreleasepool {
            guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let ci = CIImage(cvPixelBuffer: buffer)
            guard let image = context.createCGImage(ci, from: ci.extent) else { return }
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
            var tip: CGPoint?
            do {
                try handler.perform([pose])
                if let hand = pose.results?.first {
                    let p = try hand.recognizedPoint(.indexTip)
                    if p.confidence >= 0.45, (0...1).contains(p.location.x),
                       (0...1).contains(p.location.y) { tip = p.location }
                }
            } catch { tip = nil }
            let frame = HandFrame(image: image, tip: tip,
                                  time: CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds)
            Task { @MainActor [receive] in receive(frame) }
        }
    }
}
