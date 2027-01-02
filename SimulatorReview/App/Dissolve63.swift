import UIKit
import WebKit
import Metal
import QuartzCore

// One immutable upload per confirmed edit. No WebKit calls from the draw loop.
// Immutable after initialization. Metal permits a queue and immutable
// pipeline state to be used from independent encoding threads.
private final class ParticlePipeline: @unchecked Sendable {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let motion: MTLComputePipelineState
    let light: MTLRenderPipelineState
    let plate: MTLRenderPipelineState?

    init?(_ device: MTLDevice) {
        guard let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary(),
              let kernel = library.makeFunction(name: "guide63") else { return nil }
        self.device = device
        self.queue = queue
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "spark63")
        descriptor.fragmentFunction = library.makeFunction(name: "light63")
        descriptor.inputPrimitiveTopology = .point
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.sourceAlphaBlendFactor = .one
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        do {
            motion = try device.makeComputePipelineState(function: kernel)
            light = try device.makeRenderPipelineState(descriptor: descriptor)
            descriptor.inputPrimitiveTopology = .triangle
            descriptor.vertexFunction = library.makeFunction(name: "plate68")
            descriptor.fragmentFunction = library.makeFunction(name: "plateLight68")
            plate = try? device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            print("Orbidue particles: \(error)")
            return nil
        }
    }

    // Even with compiled states, the first command on a cold queue can take
    // several refreshes to deliver its completion handler. Exercise that
    // path once offscreen with a neutral 16 × 16 card. No real seed data,
    // CAMetalLayer drawables, UI handoff, animation clock or trace is used.
    func primeCardPass(_ done: @escaping @Sendable (Double) -> Void) {
        guard let plate else { return }
        let target = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
            width: 16, height: 16, mipmapped: false)
        target.storageMode = .private
        target.usage = .renderTarget
        guard let surface = device.makeTexture(descriptor: target),
              let image = Face68.texture(device, 1, 1, .bgra8Unorm),
              let mask = Face68.texture(device, 1, 1, .r8Unorm),
              let command = queue.makeCommandBuffer() else { return }
        var white: UInt32 = .max
        let pixel = MTLRegionMake2D(0, 0, 1, 1)
        image.replace(region: pixel, mipmapLevel: 0, withBytes: &white, bytesPerRow: 4)
        mask.replace(region: pixel, mipmapLevel: 0, withBytes: &white, bytesPerRow: 1)
        let targets = MTLRenderPassDescriptor()
        targets.colorAttachments[0].texture = surface
        targets.colorAttachments[0].loadAction = .clear
        targets.colorAttachments[0].storeAction = .store
        // plate68 reads the same nine float4s as the live card.
        var params: [Float] = [
            8, 8, 16, 16,    8, 8, 8, 8,       0, 240, 850, 1050,
            1850, 1, 0, 0,   0, 1, 0, 0,       0, 0, 1, 1,
            0, 0, 0, 0,      0, 1, 0, 1,       0, 0, 0, 0
        ]
        // Exercising just the plate leaves the first dispatch and point draw
        // until the breakup. Submit one synthetic carrier in the same tiny
        // offscreen pass. A missing buffer still permits plate-only priming.
        var warmRay: MTLBuffer?
        if let ray = device.makeBuffer(length: 128, options: .storageModePrivate),
           let compute = command.makeComputeCommandEncoder() {
            // Seed63: xyuv, orbit, wind, clock, paint. No user data.
            let seed: [Float] = [
                1, 0, 0.5625, 0.5,  1, 0, 160, 1,  0, 0, 0.5, 0,
                0, 0, 0, 0,  16777215, 16777215, 0, 0
            ]
            params[28] = 48
            compute.setComputePipelineState(motion)
            seed.withUnsafeBytes { compute.setBytes($0.baseAddress!, length: $0.count, index: 0) }
            compute.setBuffer(ray, offset: 0, index: 1)
            params.withUnsafeBytes { compute.setBytes($0.baseAddress!, length: $0.count, index: 2) }
            let one = MTLSize(width: 1, height: 1, depth: 1)
            compute.dispatchThreadgroups(one, threadsPerThreadgroup: one)
            compute.endEncoding()
            warmRay = ray
        }
        guard let encoder = command.makeRenderCommandEncoder(descriptor: targets) else { return }
        var radius: Float = 2
        encoder.setRenderPipelineState(plate)
        params.withUnsafeBytes { encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 2) }
        encoder.setVertexBytes(&radius, length: MemoryLayout<Float>.stride, index: 3)
        encoder.setFragmentTexture(image, index: 0)
        encoder.setFragmentTexture(mask, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        if let warmRay {
            encoder.setRenderPipelineState(light)
            encoder.setVertexBuffer(warmRay, offset: 0, index: 1)
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: 1)
        }
        encoder.endEncoding()
        let submitted = CACurrentMediaTime()
        command.addCompletedHandler { completed in
            if completed.status == .completed { done((CACurrentMediaTime() - submitted) * 1000) }
        }
        command.commit()
    }
}

private protocol DissolvePass: AnyObject {
    var generation: UUID { get }
    var layer: CALayer { get }
    func submit(_ ms: Double)
}

// One token owns this immutable upload and three writable frame slots.
// The same allocations are used by quick taps and preloaded confirmations.
private struct ParticleBuffers63 {
    let seeds: MTLBuffer
    let guides: [MTLBuffer]
    let earliestBirth: Float

    init?(_ gpu: ParticlePipeline, _ data: Data) {
        let count = data.count / 80
        guard (1...2100).contains(count), count * 80 == data.count,
              let input = data.withUnsafeBytes({ raw in
                  gpu.device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
              }) else { return nil }
        var output = [MTLBuffer]()
        // Three separate tracked resources on one queue. The GPU orders
        // a slot's next compute write after its previous vertex read, even
        // if the CPU completion callback for that frame hasn't fired.
        for _ in 0..<3 {
            guard let buffer = gpu.device.makeBuffer(length: count * 128, options: [.storageModePrivate, .hazardTrackingModeTracked]) else { return nil }
            output.append(buffer)
        }
        // Seed63.clock.x is the earliest possible sample in a carrier.
        // Preserve the original blend order, even for simultaneous births.
        let floats = input.contents().assumingMemoryBound(to: Float.self)
        var first = Float.greatestFiniteMagnitude
        for i in 0..<count { first = min(first, floats[i * 20 + 12]) }
        earliestBirth = first
        seeds = input
        guides = output
    }
}

// Metal buffers are allocated once on a preparation queue. The producer
// never touches them after handing the complete packet to the main actor.
// The renderer takes sole ownership of the writable guide buffers at play.
private struct ParticleStream83: @unchecked Sendable {
    let data: Data
    let buffers: ParticleBuffers63?
    let background: Bool

    init?(_ text: String, pipeline: ParticlePipeline?, background: Bool) {
        guard text.utf8.count <= 224000, let bytes = Data(base64Encoded: text),
              (80...168000).contains(bytes.count), bytes.count % 80 == 0 else { return nil }
        data = bytes
        buffers = pipeline.flatMap { ParticleBuffers63($0, bytes) }
        self.background = background
    }
}

// Upload immutable, premultiplied pixels only while the confirmation
// sheet is visible. Rendering owns no UIKit references or WebKit callbacks.
private struct Face68 {
    let pipeline: MTLRenderPipelineState
    let image: MTLTexture
    let mask: MTLTexture
    let radius: Float

    static func texture(_ device: MTLDevice, _ width: Int, _ height: Int,
                        _ format: MTLPixelFormat) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format,
                        width: width, height: height, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        return device.makeTexture(descriptor: desc)
    }

    static func photograph(_ source: CGImage, _ device: MTLDevice) -> MTLTexture? {
        let w = source.width, h = source.height
        let flags = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard w > 0, h > 0, w <= 4096, h <= 4096,
              let colour = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                  bytesPerRow: w*4, space: colour, bitmapInfo: flags),
              let pixels = context.data, let result = texture(device,w,h,.bgra8Unorm) else { return nil }
        context.setBlendMode(.copy)
        context.draw(source, in: CGRect(x:0,y:0,width:CGFloat(w),height:CGFloat(h)))
        result.replace(region: MTLRegionMake2D(0,0,w,h), mipmapLevel:0,
                       withBytes:pixels, bytesPerRow:context.bytesPerRow)
        return result
    }
}

// A contour describes only a release time at each grid point. It contains
// neither the photograph nor the carrier colours. Repeating a deletion can
// bind the existing R8 texture and CA fallback bytes without baking or
// uploading a second atlas. No writer touches this texture after publication.
private struct Coverage82: @unchecked Sendable {
    let grid: Data
    let lift, sweep: Double
    let texture: MTLTexture
    let alpha: Data

    func matches(_ bytes: Data, lift: Double, sweep: Double, device: MTLDevice) -> Bool {
        texture.device === device && self.lift == lift && self.sweep == sweep && grid == bytes
    }
}

// Prepare a swapchain for the measured viewport during the decision.
// This layer is detached and has a single owner. The worker releases the
// unpresented drawable before publishing the surface to the main actor.
// A fast tap, rotation or cancellation never waits for this operation.
private final class ReadySurface69: @unchecked Sendable {
    let layer = CAMetalLayer()
    let size: CGSize
    let scale: CGFloat
    init(_ gpu: ParticlePipeline, size: CGSize, scale: CGFloat) {
        self.size = size
        self.scale = scale
        layer.maximumDrawableCount = 3
        layer.device = gpu.device
        layer.pixelFormat = .bgra8Unorm
        layer.isOpaque = false
        layer.framebufferOnly = true
        layer.contentsScale = scale
        layer.frame = CGRect(origin: .zero, size: size)
        layer.drawableSize = CGSize(width: ceil(size.width*scale), height: ceil(size.height*scale))
    }
    func prime() -> Bool {
        autoreleasepool { layer.nextDrawable() != nil }
    }
}

#if DEBUG && targetEnvironment(simulator)
// One trace per pass. Keep every timestamp on the callback's own thread,
// without waking WebKit's UI thread for every command and presentation.
// Late callbacks retain only their own trace, never the next deletion's.
private final class FrameTrace70: @unchecked Sendable {
    struct Samples {
        var presented = [Double](), completed = [Double](), errors = 0
        var firstErrorCode = 0, firstErrorStatus = 0
        var firstErrorRequestMs = -1.0
        var drawableMs = [Double](), gpuMs = [Double]()
        var drawableRequestAtMs = [Double](), completionLagMs = [Double]()
        var frameGate = "none"
        var callbackGateDrops = 0, drawableMisses = 0
        var firstDustRequestMs = -1.0, firstDustCompleteMs = -1.0
        var plateDraws = 0, firstMetalMs = 0.0
        var firstGPUEndMs = 0.0, firstCompletionLagMs = 0.0
        var firstRequestMs = 0.0, firstEncodeMs = 0.0, firstGPUStartMs = 0.0

        init() {
            presented.reserveCapacity(160)
            completed.reserveCapacity(160)
            drawableMs.reserveCapacity(160)
            drawableRequestAtMs.reserveCapacity(160)
            completionLagMs.reserveCapacity(160)
            gpuMs.reserveCapacity(160)
        }
    }
    private let lock = NSLock()
    private var samples = Samples()
    func record(_ write: (inout Samples) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        write(&samples)
    }
    func snapshot() -> Samples {
        lock.lock()
        defer { lock.unlock() }
        return samples
    }
}
#endif

private final class MetalPass: DissolvePass {
    #if DEBUG && targetEnvironment(simulator)
    let trace = FrameTrace70()
    // The old callback gate is opt-in. Paired WebKit runs must share the production drawable path.
    private let referenceGate: DispatchSemaphore? =
        ProcessInfo.processInfo.arguments.contains("-LegacyCallbackGate") ? DispatchSemaphore(value: 3) : nil
    #endif
    let generation = UUID()
    var layer: CALayer { surface }
    // Each pass owns its own fence. Neither rendering nor UI waits on it.
    // The first entry covers a worker that may be inside nextDrawable.
    // The second entry, per committed frame, outlives its encoding scope.
    let draining = DispatchGroup()
    let surface: CAMetalLayer
    // The first command that actually contains the face owns the transfer.
    // Merely starting a display link does not mean any pixels exist yet.
    var onFirstFace: (@MainActor @Sendable (UUID) -> Void)?
    private var faceSubmitted = false
    let pipeline: ParticlePipeline
    // A snapshot that raced a tap may finish during the lift. Publish an
    // immutable pair exactly once. The worker never blocks on the UI thread
    // and takes a strong local reference for the entire command buffer.
    private let plateLock = NSLock()
    private var pendingPlate: Face68?
    private var activePlate: Face68? // Particle clock only.
    // Only the clock writes this flag, under the same lock as an offer.
    private var plateRetired = false
    func offer(_ face: Face68) -> Bool {
        plateLock.lock()
        defer { plateLock.unlock() }
        guard !plateRetired else { return false }
        pendingPlate = face
        return true
    }
    private func retirePlate() {
        // The normal command buffers retain their encoded textures until
        // completion. Drop our ownership on the render thread at the end
        // of erosion, before Undo can interrupt the particle-only tail.
        // If a late offer owns the lock, retry on the next frame.
        guard !plateRetired, plateLock.try() else { return }
        plateRetired = true
        let late = pendingPlate
        pendingPlate = nil
        plateLock.unlock()
        activePlate = nil
        withExtendedLifetime(late) {}
    }
    private func currentPlate() -> Face68? {
        if activePlate == nil && plateLock.try() {
            activePlate = pendingPlate
            pendingPlate = nil
            plateLock.unlock()
        }
        return activePlate
    }
    private let earliestBirth: Float
    private let seeds: MTLBuffer
    private let guides: [MTLBuffer]
    // Only the render thread uses this descriptor. The encoder snapshots
    // its attachments, so release the drawable texture after encoding.
    private let targets: MTLRenderPassDescriptor = {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0,0,0,0)
        pass.colorAttachments[0].storeAction = .store
        return pass
    }()
    private var slot = 0
    var epoch = 0.0
    private let count, lanes: Int
    private var params: [Float]

    init?(_ gpu: ParticlePipeline, _ upload: Data, _ parameters: [Float], size: CGSize, scale: CGFloat, ready: ParticleBuffers63?, prepared: ReadySurface69?) {
        count = Int(parameters[31])
        lanes = Int(parameters[17])
        guard count > 0, count <= 2100, lanes > 0, lanes <= 48, count*lanes <= 100000,
              upload.count == count * 80,
              let buffers = ready ?? ParticleBuffers63(gpu, upload) else { return nil }
        earliestBirth = buffers.earliestBirth
        seeds = buffers.seeds
        guides = buffers.guides
        pipeline = gpu
        params = parameters
        if let prepared, prepared.size == size, prepared.scale == scale {
            surface = prepared.layer
        } else {
            surface = ReadySurface69(gpu, size: size, scale: scale).layer
        }
        params[29] = Float(surface.drawableSize.width)/(2*parameters[0])
        #if DEBUG && targetEnvironment(simulator)
        let mode = referenceGate == nil ? "drawable" : "callback"
        trace.record { $0.frameGate = mode }
        #endif
    }

    func submit(_ ms: Double) {
        let fence = draining
        fence.enter()
        defer { fence.leave() }
        let thread = Thread.current
        let end = epoch + Double(params[12]) / 1000
        // Before the snapshot arrives WebKit owns the lift. A transparent
        // CAMetalLayer has nothing to present until the first particle.
        if Float(ms) < earliestBirth && currentPlate() == nil { return }
        guard !thread.isCancelled else { return }
        autoreleasepool {
            #if DEBUG && targetEnvironment(simulator)
            let gate = referenceGate
            if let gate, gate.wait(timeout: .now()) != .success {
                trace.record { $0.callbackGateDrops += 1 }
                return
            }
            var queued = false
            defer { if !queued { gate?.signal() } }
            let requested = CACurrentMediaTime()
            #endif
            // One command buffer presents one exclusive drawable. The
            // three-drawable swap chain provides backpressure on this
            // dedicated thread. Don't throttle on CPU callback delivery
            // too: that notification can arrive well after GPU completion.
            // There is no queue of display-link ticks to replay on return.
            guard let drawable = surface.nextDrawable() else {
                #if DEBUG && targetEnvironment(simulator)
                trace.record { $0.drawableMisses += 1 }
                #endif
                return
            }
            let acquired = CACurrentMediaTime()
            // A blocked drawable request may outlive a pose switch or undo.
            guard !thread.isCancelled, acquired < end,
                  let cmd = pipeline.queue.makeCommandBuffer() else { return }
            let guide = guides[slot]
            params[28] = Float(max(ms, (acquired - epoch)*1000))
            let hasDust = params[28] >= earliestBirth
            if hasDust {
                guard let encoder = cmd.makeComputeCommandEncoder() else { return }
                encoder.setComputePipelineState(pipeline.motion)
                encoder.setBuffer(seeds, offset: 0, index: 0)
                encoder.setBuffer(guide, offset: 0, index: 1)
                params.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 2) }
                let width = pipeline.motion.threadExecutionWidth
                encoder.dispatchThreadgroups(MTLSize(width: (count+width-1)/width, height: 1, depth: 1),
                                             threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
                encoder.endEncoding()
            }
            targets.colorAttachments[0].texture = drawable.texture
            defer { targets.colorAttachments[0].texture = nil }
            guard let render = cmd.makeRenderCommandEncoder(descriptor: targets) else { return }
            // The card and dust pipelines read the same uniform block at
            // slot 2. A pipeline change preserves encoder bindings.
            params.withUnsafeBytes { render.setVertexBytes($0.baseAddress!, length: $0.count, index: 2) }
            // No second blend surface, CA mask offscreen pass or per-frame
            // bridge round trip. Both primitives use this frame's clock.
            let plate = params[28] < params[10] ? currentPlate() : nil
            if let plate {
                render.setRenderPipelineState(plate.pipeline)
                var radius = plate.radius
                render.setVertexBytes(&radius, length: MemoryLayout<Float>.stride, index: 3)
                render.setFragmentTexture(plate.image, index: 0)
                render.setFragmentTexture(plate.mask, index: 1)
                render.drawPrimitives(type:.triangleStrip, vertexStart:0, vertexCount:4)
            }
            if hasDust {
                render.setRenderPipelineState(pipeline.light)
                render.setVertexBuffer(guide, offset: 0, index: 1)
                render.drawPrimitives(type: .point, vertexStart: 0, vertexCount: count*lanes)
            }
            render.endEncoding()
            // No callbacks for an abandoned, uncommitted command. Once
            // the command owns a fence entry, always submit it. The old
            // host stays alive but invisible if Undo races this point.
            guard !thread.isCancelled, CACurrentMediaTime() < end else { return }
            fence.enter()
            cmd.addCompletedHandler { _ in fence.leave() }
            #if DEBUG && targetEnvironment(simulator)
            let sink = trace
            let encodedFace = plate != nil && params[28] < params[10]
            let animationStart = epoch
            let encodedAt = CACurrentMediaTime()
            observe63(drawable) { stamp in
                sink.record { $0.presented.append(stamp) }
            }
            #endif
            if plate != nil, !faceSubmitted, let onFirstFace {
                faceSubmitted = true
                let id = generation
                cmd.addCompletedHandler { command in
                    guard command.status == .completed else { return }
                    DispatchQueue.main.async { onFirstFace(id) }
                }
            }
            #if DEBUG && targetEnvironment(simulator)
            cmd.addCompletedHandler { command in
                gate?.signal()
                let stamp = CACurrentMediaTime(), success = command.status == .completed
                let gpuMs = (command.gpuEndTime - command.gpuStartTime)*1000
                let gpuStart = command.gpuStartTime
                sink.record { log in
                    if success {
                        if encodedFace { log.plateDraws += 1 }
                        if log.completed.isEmpty {
                            log.firstMetalMs = (stamp-animationStart)*1000
                            log.firstRequestMs = (requested-animationStart)*1000
                            log.firstEncodeMs = (encodedAt-animationStart)*1000
                            if gpuStart.isFinite && gpuStart >= animationStart && gpuStart <= stamp {
                                log.firstGPUStartMs = (gpuStart-animationStart)*1000
                                let end = command.gpuEndTime
                                if end.isFinite && end >= gpuStart && end <= stamp {
                                    log.firstGPUEndMs = (end-animationStart)*1000
                                    log.firstCompletionLagMs = (stamp-end)*1000
                                }
                            }
                        }
                        log.completed.append(stamp)
                        // Pair each drawable wait with its elapsed request
                        // time. Reuse the trace lock and existing timestamps.
                        let requestMs = (requested - animationStart)*1000
                        log.drawableRequestAtMs.append(requestMs)
                        log.drawableMs.append((acquired - requested)*1000)
                        if hasDust && log.firstDustRequestMs < 0 {
                            log.firstDustRequestMs = requestMs
                            log.firstDustCompleteMs = (stamp - animationStart)*1000
                        }
                        if gpuMs.isFinite && gpuMs > 0 { log.gpuMs.append(gpuMs) }
                        let end = command.gpuEndTime
                        if gpuStart >= animationStart && end >= gpuStart && end <= stamp {
                            log.completionLagMs.append((stamp - end) * 1000)
                        }
                    }
                    else {
                        if log.errors == 0 {
                            log.firstErrorCode = (command.error as NSError?)?.code ?? -1
                            log.firstErrorStatus = Int(command.status.rawValue)
                            log.firstErrorRequestMs = (requested-animationStart)*1000
                        }
                        log.errors += 1
                    }
                }
            }
            #endif
            #if DEBUG && targetEnvironment(simulator)
            queued = true
            #endif
            cmd.present(drawable)
            cmd.commit()
            slot = (slot + 1) % guides.count
            if params[28] >= params[10] { retirePlate() }
        }
    }
}

// Keep the particle clock off WebKit's UI thread. The display callback
// encodes one frame directly, with no FIFO of missed vsync requests. Only
// the owner creates, attaches and removes layers, all on the main thread.
// Single-use run loop transferred to its dedicated Thread. Cancellation
// uses Thread.cancel(); all mutable drawing state stays on that thread.
private final class ParticleClock63: NSObject, @unchecked Sendable {
    private let pass: MetalPass
    private let epoch: Double
    private let end: Double

    init(pass: MetalPass, epoch: Double, duration: Double) {
        self.pass = pass
        self.epoch = epoch
        self.end = epoch + duration / 1000
    }

    func run() {
        pass.epoch = epoch
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        link.add(to: .current, forMode: .default)
        defer { link.invalidate() }
        let thread = Thread.current
        if !thread.isCancelled && CACurrentMediaTime() < end {
            pass.submit((CACurrentMediaTime() - epoch) * 1000)
        }
        // A suspended display link must not keep the short-lived thread alive.
        while !thread.isCancelled && CACurrentMediaTime() < end {
            autoreleasepool {
                _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
            }
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        guard !Thread.current.isCancelled, link.targetTimestamp < end else { return }
        pass.submit((link.targetTimestamp - epoch) * 1000)
    }
}

@MainActor
final class Dissolve63: NSObject, WKScriptMessageHandlerWithReply {
    weak var owner: OrbidueController?
    private var pipeline: ParticlePipeline?
    private var session: DissolvePass?
    private var host: UIView?
    private var display: CADisplayLink?
    private var rendererThread: Thread?
    private var epoch = 0.0, duration = 0.0
    private var active = "", warming = ""
    private var readySurface: ReadySurface69?
    private var waitingForPlate: ((String) -> Void)?
    private var snapshot: CGImage?
    private var atlas: CGImage?
    private var photoTexture: MTLTexture?
    private var maskTexture: MTLTexture?
    // The precomputed Metal coverage is also the CA mask. Keep one
    // copy until the face is accepted, cancelled or handed to CA.
    private enum BackupMask: Sendable {
        case baked(Data)
        case grid(Data)
    }
    private var backupMask: BackupMask?
    private var lastCoverage: Coverage82?
    private var coverageGeneration: UInt = 0
    #if DEBUG && targetEnvironment(simulator)
    private var reusedMask = false
    private static var maskHitAtStart = false
    #endif

    // Invalidate on pressure, resignation, rotation and Reduce Motion.
    // Outstanding work may still finish the current face but cannot prime
    // an older atlas for a new screen after invalidation.
    @objc private func invalidateCoverage(_ notification: Notification) {
        invalidateReturn(notification)
        forgetCoverage()
    }

    private func forgetCoverage() {
        coverageGeneration &+= 1
        lastCoverage = nil
    }

    private func rememberCoverage(_ result: Coverage82, generation: UInt) {
        guard generation == coverageGeneration else { return }
        coverageGeneration &+= 1
        lastCoverage = result
        let id = coverageGeneration
        DispatchQueue.main.asyncAfter(deadline: .now()+16) { [weak self] in
            guard let self, self.coverageGeneration == id else { return }
            self.forgetCoverage()
        }
    }

    private var texturesReady: (() -> Void)?
    // One visible region of the original detail, in memory only. It can
    // bridge a card or, below the fold, the stationary summary panel.
    private struct ReturnFrame {
        let key: String
        let viewport: CGSize
        let rect: CGRect
        let pixels: CGImage
        var region = CGRect(x:0, y:0, width:1, height:1)
        var stationary = false

        // A scroll can expose a smaller vertical slice of the very same
        // face. Reuse its texture without a readback or image resampling.
        // Reject geometry changes, scaling and crops outside the capture.
        func slice(_ values: Any?, to target: CGRect?, in viewportNow: CGRect) -> ReturnFrame? {
            guard let target, let uv = values as? [Double], uv.count == 4,
                  uv.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }),
                  uv[0] == 0, uv[2] == 1, uv[3] > 0, uv[1]+uv[3] <= 1.000001,
                  viewportNow.size == viewport, viewportNow.insetBy(dx:-0.5,dy:-0.5).contains(target),
                  abs(rect.minX-target.minX) <= 0.5, abs(rect.width-target.width) <= 0.5,
                  abs(rect.height*CGFloat(uv[3])-target.height) <= 0.5,
                  target.width >= 44, target.height >= 23.5 else { return nil }
            var result = ReturnFrame(key:key, viewport:viewport, rect:target, pixels:pixels)
            result.region = CGRect(x:0,y:uv[1],width:1,height:uv[3])
            result.stationary = true
            return result
        }
    }
    private var reserveKey = ""
    private var cachedReturn: ReturnFrame?
    private var playingReturn: ReturnFrame?
    private var rebound: CALayer?
    private var reboundKey = ""
    private var reboundStart: CFTimeInterval = 0
    private var reboundHold: CFTimeInterval = 0.26

    @objc private func invalidateReturn(_ notification: Notification) { abandonReturn() }

    private func abandonReturn() {
        reserveKey = ""
        cachedReturn = nil
        playingReturn = nil
        discardRebound()
    }

    private func discardRebound() {
        rebound?.removeFromSuperlayer()
        rebound = nil
        reboundKey = ""
    }

    private func captureReturn(_ token: String, _ bounds: CGRect, _ web: WKWebView,
                               _ reply: @escaping (Any?, String?) -> Void) {
        guard !token.isEmpty, token.utf8.count < 40, active.isEmpty,
              web.window != nil, web.bounds.insetBy(dx: -1, dy: -1).contains(bounds),
              bounds.width > 15, bounds.height > 8 else { reply(false,nil); return }
        reserveKey = token
        cachedReturn = nil
        let size = web.bounds.size
        let config = WKSnapshotConfiguration()
        config.rect = bounds
        config.afterScreenUpdates = false
        web.takeSnapshot(with: config) { [weak self, weak web] image, _ in
            guard let self, let web, self.reserveKey == token, self.active.isEmpty,
                  let pixels = image?.cgImage, web.bounds.size == size, web.window != nil,
                  !UIAccessibility.isReduceMotionEnabled else { reply(false,nil); return }
            self.cachedReturn = ReturnFrame(key: token, viewport: size, rect: bounds, pixels: pixels)
            reply(true,nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now()+12) { [weak self] in
            guard let self, self.reserveKey == token else { return }
            self.reserveKey = ""
            self.cachedReturn = nil
        }
    }

    private func beginReturn(_ frame: ReturnFrame, _ web: WKWebView, _ visible: CGRect) {
        guard let parent = web.superview, web.window != nil, web.bounds.size == frame.viewport,
              !UIAccessibility.isReduceMotionEnabled,
              UIApplication.shared.applicationState == .active else { return }
        let target = web.convert(frame.rect, to: parent)
        guard visible.insetBy(dx:-1,dy:-1).contains(target) else { return }
        let layer = CALayer()
        reboundStart = CACurrentMediaTime()
        reboundKey = frame.key
        reboundHold = frame.stationary ? 0.1 : 0.26
        rebound = layer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = target
        layer.contents = frame.pixels
        layer.contentsRect = frame.region
        layer.contentsGravity = .resize
        layer.masksToBounds = true
        layer.cornerRadius = frame.region.height < 1 ? 0 : min(13,target.height/5)
        layer.cornerCurve = .continuous
        parent.layer.insertSublayer(layer, above: web.layer)
        if !frame.stationary {
            let depth = CABasicAnimation(keyPath: "transform.scale")
            depth.fromValue = 0.972
            depth.toValue = 1
            depth.duration = 0.26
            depth.timingFunction = CAMediaTimingFunction(controlPoints:0.18,0.76,0.22,1)
            layer.add(depth,forKey:"return")
        }
        let light = CABasicAnimation(keyPath: "opacity")
        light.fromValue = 0.48
        light.toValue = 1
        light.duration = 0.1
        layer.add(light,forKey:"arrival")
        CATransaction.commit()
        #if DEBUG && targetEnvironment(simulator)
        sampleReturn(layer,started:reboundStart)
        #endif
        // A suspended page may never get a second callback.
        DispatchQueue.main.asyncAfter(deadline: .now()+0.68) { [weak self, weak layer] in
            guard let self, let layer, self.rebound === layer else { return }
            self.finishReturn()
        }
    }

    private func finishReturn() {
        guard let layer = rebound, layer.animation(forKey:"settle") == nil else { return }
        let delay = max(0, reboundHold - (CACurrentMediaTime() - reboundStart))
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = 0.105
        fade.beginTime = CACurrentMediaTime()+delay
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        layer.add(fade,forKey:"settle")
        DispatchQueue.main.asyncAfter(deadline: .now()+delay+0.12) { [weak self, weak layer] in
            guard let self, let layer, self.rebound === layer else { return }
            self.discardRebound()
        }
    }
    #if DEBUG && targetEnvironment(simulator)
    private static var returnSample: [String: Double] = [:]
    private weak var returnProbeLayer: CALayer?
    private var returnProbeStart = 0.0
    private var returnProbe: CADisplayLink?
    private func resetReturnProbe() {
        returnProbe?.invalidate()
        returnProbe = nil
        returnProbeLayer = nil
        Self.returnSample = [:]
    }
    private func sampleReturn(_ layer: CALayer, started: CFTimeInterval) {
        let metadata = Self.returnSample
        resetReturnProbe()
        Self.returnSample = metadata
        Self.returnSample["available"] = 1
        returnProbeLayer = layer
        returnProbeStart = started
        Self.returnSample["attachMs"] = (CACurrentMediaTime() - started) * 1000
        let link = CADisplayLink(target: self, selector: #selector(checkReturn(_:)))
        returnProbe = link
        link.add(to: .main, forMode: .common)
    }
    @objc private func checkReturn(_ link: CADisplayLink) {
        guard link === returnProbe else { link.invalidate(); return }
        let elapsed = (CACurrentMediaTime() - returnProbeStart) * 1000
        if let layer = returnProbeLayer, let parent = layer.superlayer,
           let showing = layer.presentation(), !showing.isHidden, showing.opacity > 0.03,
           showing.frame.intersects(parent.bounds), showing.contents != nil {
            Self.returnSample["sampleMs"] = elapsed
            Self.returnSample["opacity"] = Double(showing.opacity)
        } else if elapsed < 500, returnProbeLayer?.superlayer != nil {
            return
        }
        link.invalidate()
        returnProbe = nil
        returnProbeLayer = nil
    }
    #endif

    #if DEBUG && targetEnvironment(simulator)
    private static let referenceLift = ProcessInfo.processInfo.arguments.contains("-ReferenceMotion73")
    #endif
    private var cachedStream: ParticleStream83?
    private var streamGeneration: UInt = 0

    private func invalidateStream() {
        streamGeneration &+= 1
        cachedStream = nil
    }

    private func prepareStream(_ text: String, token: String, background: Bool,
                               reply: @escaping (Any?, String?) -> Void) {
        invalidateStream()
        let ticket = streamGeneration
        let prepared = pipeline
        let accept: @MainActor @Sendable (ParticleStream83?) -> Void = { [weak self] packet in
            guard let self, let packet, self.streamGeneration == ticket,
                  self.warming == token, self.active != token else {
                reply(false,nil)
                return
            }
            self.cachedStream = packet
            reply(true,nil)
        }
        guard background else {
            accept(ParticleStream83(text,pipeline:prepared,background:false))
            return
        }
        // Play never waits on this task. The web client retains and sends
        // the exact seeds on a quick confirm until it sees an acknowledgement.
        DispatchQueue.global(qos:.userInitiated).async {
            let packet = ParticleStream83(text,pipeline:prepared,background:true)
            DispatchQueue.main.async { accept(packet) }
        }
    }
    #if DEBUG && targetEnvironment(simulator)
    fileprivate static var reportGeneration: UUID?
    private static var trace = FrameTrace70()
    static var software = [Double]()
    static var deviceName = "unavailable", nativeFace = false
    static var cardPreparation = "not-started"
    static var streamPrepared = false, fusedCard = false
    static var preallocated = false, firstFaceMs = 0.0
    private var primeMs = 0.0
    private static var workerStreamReady = false
    private static var primeAtStartMs = 0.0
    private static var nativeStopMs = -1.0, nativeStopAtMs = -1.0
    static func metrics() -> [String: Any] {
        func stats(_ samples: [Double]) -> [String: Any] {
            let sorted = Array(Set(samples)).sorted()
            let gaps = zip(sorted.dropFirst(), sorted).map { ($0 - $1)*1000 }
            return ["frames": sorted.count, "intervalsMs": gaps,
                    "fps": gaps.isEmpty ? 0 : 1000*Double(gaps.count)/gaps.reduce(0,+)]
        }
        let m = trace.snapshot()
        return ["returnSample":returnSample, "returnMode":referenceLift ? "hybrid82" : "hybrid83", "liftPath":"signal", "device":deviceName, "streamPrepared":streamPrepared, "coreAnimationCard":nativeFace, "fusedCard":fusedCard,
                "firstRequestMs":m.firstRequestMs, "firstEncodeMs":m.firstEncodeMs, "firstGPUStartMs":m.firstGPUStartMs,
                "maskReusedAtStart":maskHitAtStart, "workerStreamReady":workerStreamReady,
                "preparedSurface":preallocated, "faceReadyMs":firstFaceMs,
                "primeAtStartMs":primeAtStartMs, "firstGPUEndMs":m.firstGPUEndMs,
                "firstCompletionLagMs":m.firstCompletionLagMs,
                "nativeStopMs":nativeStopMs, "nativeStopAtMs":nativeStopAtMs,
                "fusedFrames":m.plateDraws, "firstMetalMs":m.firstMetalMs, "cardPreparation":cardPreparation, "errors":m.errors,
                "firstErrorCode":m.firstErrorCode, "firstErrorStatus":m.firstErrorStatus,
                "firstErrorRequestMs":m.firstErrorRequestMs,
                "drawableRequestAtMs":m.drawableRequestAtMs,
                "frameGate":m.frameGate, "callbackGateDrops":m.callbackGateDrops,
                "drawableMisses":m.drawableMisses, "completionLagMs":m.completionLagMs,
                "firstDustRequestMs":m.firstDustRequestMs, "firstDustCompleteMs":m.firstDustCompleteMs,
                "drawableWaitMs":m.drawableMs, "gpuExecutionMs":m.gpuMs,
                "simulatorCommits":stats(software), "presented":stats(m.presented), "completed":stats(m.completed)]
    }
    #endif

    @objc private func reduceMotionChanged(_ notification: Notification) {
        guard UIAccessibility.isReduceMotionEnabled else { return }
        stop()
        abandonReturn()
        forgetCoverage()
        clearWarm()
    }

    func install(_ controller: WKUserContentController) {
        for name in [UIApplication.willResignActiveNotification, UIApplication.didReceiveMemoryWarningNotification,
                     UIDevice.orientationDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(invalidateCoverage(_:)), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(reduceMotionChanged(_:)),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        #if targetEnvironment(simulator)
        controller.addScriptMessageHandler(self, contentWorld: .page, name: "dust63")
        #endif
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        #if DEBUG && targetEnvironment(simulator)
        Self.deviceName = device.name
        #endif
        #if !targetEnvironment(simulator)
        controller.addScriptMessageHandler(self, contentWorld: .page, name: "dust63")
        #endif
        let preheat = !UIAccessibility.isReduceMotionEnabled
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Resolve the system device on the encoding side of the boundary.
            let prepared = MTLCreateSystemDefaultDevice().flatMap { ParticlePipeline($0) }
            if preheat {
                prepared?.primeCardPass { [weak self] ms in
                    #if DEBUG && targetEnvironment(simulator)
                    DispatchQueue.main.async { [weak self] in self?.primeMs = ms }
                    #endif
                }
            }
            DispatchQueue.main.async { [weak self] in self?.pipeline = prepared }
        }
    }

    private func rect(_ values: Any?, in web: WKWebView) -> CGRect? {
        guard let a = values as? [Double], a.count == 4, a.allSatisfy({ $0.isFinite && abs($0) <= 1.01 }),
              a[2] > 0, a[3] > 0 else { return nil }
        let b = web.bounds
        return CGRect(x: a[0]*b.width, y: a[1]*b.height, width: a[2]*b.width, height: a[3]*b.height)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let web = message.webView, message.frameInfo.isMainFrame, owner?.isPage(web.url) == true,
              let body = message.body as? [String: Any], let token = body["token"] as? String,
              let op = body["op"] as? String else { replyHandler(false,nil); return }
        if op == "settle77" || op == "clear77" {
            if token == reboundKey {
                if op == "settle77" { finishReturn() } else { discardRebound() }
            }
            replyHandler(true,nil)
            return
        }
        if op == "stop" {
            if token == active {
                #if DEBUG && targetEnvironment(simulator)
                if let posted = body["returnSent79"] as? Double {
                    let delivery = Date().timeIntervalSince1970*1000 - posted
                    if delivery >= 0 && delivery < 2000 { Self.returnSample["ipcMs"] = delivery }
                }
                #endif
                let image = playingReturn, visible = host?.frame
                stop()
                if let image, let visible, body["restore77"] as? String == image.key {
                    beginReturn(image,web,visible)
                }
            }
            if token == warming { clearWarm() }
            replyHandler(true,nil)
            return
        }
        guard !UIAccessibility.isReduceMotionEnabled else { replyHandler(false,nil); return }
        if op == "cache77", let bounds = rect(body["card"], in: web) {
            captureReturn(token,bounds,web,replyHandler)
            return
        }
        if op == "warm", let bounds = rect(body["card"], in: web),
           let encoded = body["grid"] as? String, encoded.utf8.count < 170000,
           let lift = body["lift"] as? Double, let sweep = body["sweep"] as? Double,
           lift >= 0, sweep > lift, sweep < 1500 {
            clearWarm()
            warming = token
            let config = WKSnapshotConfiguration()
            config.rect = bounds
            config.afterScreenUpdates = false
            let prepared = pipeline?.plate == nil ? nil : pipeline
            if let prepared, let stage = rect(body["stage"], in: web),
               stage.width <= web.bounds.width + 1, stage.height <= web.bounds.height + 1 {
                let surface = ReadySurface69(prepared, size: stage.size,
                    scale: web.window?.screen.scale ?? web.traitCollection.displayScale)
                DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                    guard surface.prime() else { return }
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.warming == token, self.active != token else { return }
                        self.readySurface = surface
                    }
                }
            }
            web.takeSnapshot(with: config) { [weak self] image, _ in
                guard let self, self.warming == token, let photo = image?.cgImage else { return }
                self.snapshot = photo
                guard let prepared else { return }
                DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                    let texture = Face68.photograph(photo,prepared.device)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.warming == token else { return }
                        self.photoTexture = texture
                        if texture != nil && self.maskTexture != nil { self.texturesReady?() }
                    }
                }
            }
            // Older clients do not participate in reuse or populate the cache.
            let generation = (body["cacheCoverage82"] as? Bool) == true ? coverageGeneration : nil
            let previous = generation == nil ? nil : lastCoverage
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let bytes = Data(base64Encoded: encoded), bytes.count == 224*134*4 else { return }
                if let prepared, let previous,
                   previous.matches(bytes, lift: lift, sweep: sweep, device: prepared.device) {
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.warming == token else { return }
                        self.maskTexture = previous.texture
                        self.backupMask = .baked(previous.alpha)
                        #if DEBUG && targetEnvironment(simulator)
                        self.reusedMask = true
                        #endif
                        if self.photoTexture != nil { self.texturesReady?() }
                    }
                    return
                }
                // Same 64 phases as the CA fallback. R8 cuts the atlas
                // upload from 7.5 MiB to 1.88 MiB without changing alpha.
                if let prepared, let mask = Face68.texture(prepared.device,1808,1088,.r8Unorm) {
                    var tile = Data(count:1808*1088)
                    tile.withUnsafeMutableBytes { target in
                        bytes.withUnsafeBytes { grid in
                            bakeAlpha68(grid.bindMemory(to:Float.self).baseAddress!, Float(lift), Float(sweep),
                                        target.bindMemory(to:UInt8.self).baseAddress!)
                        }
                    }
                    tile.withUnsafeBytes { pixels in
                        mask.replace(region:MTLRegionMake2D(0,0,1808,1088), mipmapLevel:0,
                                     withBytes:pixels.baseAddress!,bytesPerRow:1808)
                    }
                    let result = Coverage82(grid:bytes,lift:lift,sweep:sweep,texture:mask,alpha:tile)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.warming == token else { return }
                        if let generation { self.rememberCoverage(result,generation:generation) }
                        self.maskTexture = result.texture
                        self.backupMask = .baked(result.alpha)
                        if self.photoTexture != nil { self.texturesReady?() }
                    }
                    return
                }
                self?.buildCAAtlas(.grid(bytes), lift:lift, sweep:sweep, token:token)
            }
            replyHandler(true,nil)
            return
        }
        // Start the snapshot first. Send the seed packet while the dialog
        // is open and never wait for it if the user confirms immediately.
        if op == "stream" {
            guard !token.isEmpty, warming == token, active != token,
                  let text = body["seeds"] as? String, text.utf8.count <= 224000 else {
                replyHandler(false,nil)
                return
            }
            prepareStream(text,token:token,background:body["asyncStream83"] as? Bool == true,
                          reply:replyHandler)
            return
        }
        guard op == "play", let bounds = rect(body["stage"], in: web), let parent = web.superview,
              let raw = body["params"] as? [Double], raw.count == 36,
              raw.allSatisfy({ $0.isFinite && abs($0) < 20000000 }),
              raw[0] > 0, raw[1] > 0, raw[2] > 0, raw[3] > 0, raw[9] > 0,
              raw[10] > raw[8], raw[12] > raw[10], raw[12] < 3000,
              raw[16] >= 0, raw[16] < 72, raw[28] >= 0, raw[28] < 300,
              (1...2100).contains(raw[31]), raw[31].rounded() == raw[31] else { replyHandler(false,nil); return }
        let stream = warming == token ? cachedStream : nil
        let seeds: Data
        if let stream, stream.data.count == Int(raw[31]) * 80 {
            seeds = stream.data
        } else if let encoded = body["seeds"] as? String, encoded.utf8.count <= 224000,
                  let bytes = Data(base64Encoded: encoded), bytes.count == Int(raw[31]) * 80 {
            seeds = bytes
        } else {
            replyHandler(body["seeds"] == nil ? "needs-seeds" : "invalid-seeds",nil)
            return
        }
        let scale = web.window?.screen.scale ?? web.traitCollection.displayScale
        let params = raw.map { Float($0) }
        var renderer: DissolvePass?
        if let gpu = pipeline {
            renderer = MetalPass(gpu, seeds, params, size: bounds.size, scale: scale,
                                 ready: stream?.data.count == seeds.count ? stream?.buffers : nil,
                                 prepared: warming == token ? readySurface : nil)
        }
        var engine = "metal"
        #if targetEnvironment(simulator)
        if renderer == nil {
            engine = "sim-cpu"
            renderer = SoftwarePass(seeds, params, size: bounds.size, scale: scale)
        }
        #endif
        guard let pass = renderer else { replyHandler(false,nil); return }
        let photo = cachedReturn
        stop()
        if let photo, body["returnKey77"] as? String == photo.key {
            if body["returnCrop79"] != nil || body["returnTarget79"] != nil {
                playingReturn = photo.slice(body["returnCrop79"], to: rect(body["returnTarget79"], in:web), in:web.bounds)
            } else {
                var frame = photo
                frame.stationary = body["returnPanel79"] as? Bool == true ||
                    body["returnStill83"] as? Bool == true
                playingReturn = frame
            }
        }
        active = token
        let container = UIView(frame: web.convert(bounds, to: parent))
        container.clipsToBounds = true
        container.isUserInteractionEnabled = false
        container.accessibilityElementsHidden = true
        parent.insertSubview(container, aboveSubview: web)
        host = container
        let radius = body["radius"] as? Double ?? 18
        func offerFace() -> Bool {
            guard let metal = pass as? MetalPass, let plate = metal.pipeline.plate, self.warming == token,
                  let photo = self.photoTexture, let mask = self.maskTexture else { return false }
            return metal.offer(Face68(pipeline:plate,image:photo,mask:mask,radius:Float(radius)))
        }
        func transferWhenDrawn() {
            // A single-use WebKit reply. The lift remains visible while
            // nextDrawable() is blocked. The fallback timer and stop()
            // settle a missing frame without blocking user interaction.
            waitingForPlate = { mode in replyHandler(mode,nil) }
            let id = pass.generation
            DispatchQueue.main.asyncAfter(deadline:.now() + max(0, (raw[10] - raw[28])/1000)) { [weak self] in
                guard let self, self.session?.generation == id else { return }
                self.resolvePlate("metal")
            }
        }
        if let metal = pass as? MetalPass {
            metal.onFirstFace = { [weak self] id in
                guard let self, self.session?.generation == id, self.waitingForPlate != nil else { return }
                #if DEBUG && targetEnvironment(simulator)
                Self.firstFaceMs = (CACurrentMediaTime() - self.epoch)*1000
                #endif
                self.resolvePlate("metal-fused")
            }
        }
        let merged = offerFace()
        epoch = CACurrentMediaTime() - raw[28]/1000
        duration = raw[12]
        #if DEBUG && targetEnvironment(simulator)
        Self.streamPrepared = stream?.data.count == seeds.count
        Self.workerStreamReady = Self.streamPrepared && stream?.background == true && stream?.buffers != nil
        resetReturnProbe()
        Self.returnSample["available"] = playingReturn == nil ? 0 : 1
        if let reason = body["returnReason79"] as? Int, (0...13).contains(reason) {
            Self.returnSample["source"] = Double(reason)
        }
        if let frame = playingReturn {
            Self.returnSample["regionHeight"] = Double(frame.rect.height)
            Self.returnSample["stationary"] = frame.stationary ? 1 : 0
        }
        Self.reportGeneration = pass.generation
        Self.nativeFace = false
        Self.fusedCard = false
        Self.trace = (pass as? MetalPass)?.trace ?? FrameTrace70()
        Self.firstFaceMs = 0
        Self.primeAtStartMs = primeMs
        Self.nativeStopMs = -1
        Self.nativeStopAtMs = -1
        Self.maskHitAtStart = warming == token && reusedMask
        Self.preallocated = readySurface != nil && pass.layer === readySurface?.layer
        Self.cardPreparation = warming == token ? "preparing" : "no-matching-preview"
        Self.software = []
        #endif
        container.layer.addSublayer(pass.layer)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.beginTime = epoch + (duration-165)/1000
        fade.duration = 0.165
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        pass.layer.add(fade, forKey: "embers")
        session = pass
        if let metal = pass as? MetalPass {
            let generation = metal.generation
            let clock = ParticleClock63(pass: metal, epoch: epoch, duration: duration)
            let thread = Thread { [weak self] in
                clock.run()
                DispatchQueue.main.async { [weak self] in
                    if self?.active == token, self?.session?.generation == generation { self?.stop() }
                }
            }
            thread.name = "app.orbidue.particles"
            thread.qualityOfService = .userInteractive
            rendererThread = thread
            thread.start()
        } else {
            let link = CADisplayLink(target: self, selector: #selector(frame(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            display = link
            pass.submit(raw[28])
        }
        if merged {
            clearWarm()
            #if DEBUG && targetEnvironment(simulator)
            Self.fusedCard = true
            Self.cardPreparation = "single-pass"
            #endif
            transferWhenDrawn()
            return
        }
        // Metal and the WebKit lift are already moving. If preparing the
        // texture raced the tap, let CA join the same clock during the
        // lift. Never make the first particle, commit or undo wait for it.
        // Index 8 is the erosion START (zero for full-screen poses).
        // Index 9 is the travel duration used by the CA transform below.
        let travelEnds = epoch + raw[9] / 1000
        let cutoff = min(epoch + 0.19, travelEnds - 0.035)
        // Texture completion and the watchdog both run on the main actor.
        // Claim the handoff once, before any code that may resolve WebKit.
        var claimed = false
        func attachIfReady() {
            guard !claimed else { return }
            guard self.active == token, self.host === container, self.warming == token else {
                claimed = true
                if self.warming == token { self.texturesReady = nil }
                replyHandler(engine, nil)
                return
            }
            let now = CACurrentMediaTime()
            let remaining = cutoff - now
            // A busy compositor may deliver an already complete pair after
            // the polling cutoff. Prefer the exact lift clock until travel
            // ends. Never wait longer or start a second WebKit lift.
            if now < travelEnds && offerFace() {
                claimed = true
                self.clearWarm()
                #if DEBUG && targetEnvironment(simulator)
                Self.fusedCard = true
                Self.cardPreparation = "joined-lift"
                #endif
                transferWhenDrawn()
                return
            }
            // A delayed main-thread callback can miss the poll deadline
            // even when both textures were ready during the lift.
            if let image = self.snapshot, let mask = self.atlas,
               CACurrentMediaTime() < travelEnds {
                claimed = true
                self.lift(image, mask, raw, container, radius: radius)
                self.clearWarm()
                #if DEBUG && targetEnvironment(simulator)
                Self.nativeFace = true
                Self.cardPreparation = "ready"
                #endif
                replyHandler(engine + "-ca", nil)
            } else if remaining > 0 {
                // Start CA backup only if the texture pair is still missing
                // near the end of the lift. Let it share the original clock.
                if remaining < 0.085, let grid = self.backupMask {
                    self.backupMask = nil
                    DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                        self?.buildCAAtlas(grid, lift:raw[8], sweep:raw[10], token:token)
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + min(remaining, 1.0 / 60.0)) {
                    attachIfReady()
                }
            } else {
                claimed = true
                #if DEBUG && targetEnvironment(simulator)
                Self.cardPreparation = self.snapshot == nil ? "late-snapshot" : self.atlas == nil ? "late-mask" : "past-lift"
                #endif
                self.clearWarm()
                replyHandler(engine, nil)
            }
        }
        // The watchdog still covers a missing texture, interruption and CA.
        // A completed pair does not have to wait for its next 60 Hz poll.
        if warming == token && pass is MetalPass {
            texturesReady = attachIfReady
        }
        attachIfReady()
    }

    nonisolated private func buildCAAtlas(_ source: BackupMask, lift:Double, sweep:Double, token:String) {
        var alpha = Data(count: 1808*1088*4)
        alpha.withUnsafeMutableBytes { target in
            let dst = target.bindMemory(to: UInt8.self).baseAddress!
            switch source {
            case .baked(let image):
                image.withUnsafeBytes { pixels in
                    expandMask76(pixels.bindMemory(to: UInt8.self).baseAddress!, dst)
                }
            case .grid(let bytes):
                bytes.withUnsafeBytes { grid in
                    bakeMask63(grid.bindMemory(to: Float.self).baseAddress!, Float(lift), Float(sweep), dst)
                }
            }
        }
        guard let provider = CGDataProvider(data: alpha as CFData),
              let image = CGImage(width:1808, height:1088, bitsPerComponent:8, bitsPerPixel:32,
                bytesPerRow:1808*4, space:CGColorSpaceCreateDeviceRGB(),
                bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                provider:provider, decode:nil, shouldInterpolate:true, intent:.defaultIntent) else { return }
        DispatchQueue.main.async { [weak self] in
            if self?.warming == token { self?.atlas = image }
        }
    }

    // The exact confirmation face lifts on the render server. The same
    // 64 erasure phases as the web renderer drive the alpha atlas.
    private func lift(_ image: CGImage, _ mask: CGImage, _ p: [Double], _ container: UIView, radius: Double) {
        let size = container.bounds.size
        let sx = size.width/(2*p[0]), sy = size.height/(2*p[1])
        let card = CALayer()
        card.contents = image
        card.bounds = CGRect(x: 0, y: 0, width: p[2]*sx, height: p[3]*sy)
        card.position = CGPoint(x: p[4]*sx, y: p[5]*sy)
        card.masksToBounds = true
        card.cornerRadius = radius*sx
        card.cornerCurve = .continuous
        let front = CALayer()
        front.frame = card.bounds
        front.contents = mask
        card.mask = front
        container.layer.insertSublayer(card, at: 0)
        func animate(_ layer: CALayer, _ key: String, _ values: [Any], _ begin: Double, _ end: Double) {
            let a = CAKeyframeAnimation(keyPath:key)
            a.values = values
            a.beginTime = epoch + begin/1000
            a.duration = (end-begin)/1000
            a.fillMode = .both
            a.isRemovedOnCompletion = false
            if key == "contentsRect" { a.calculationMode = .discrete }
            layer.add(a, forKey:key)
        }
        var transforms = [NSValue]()
        for i in 0...24 {
            let t = Double(i)/24
            let up = t*t*(3-2*t)
            let q = pow(1-t,3.0)
            let k = 1+(p[14]>0 ? -0.046 : 0.025)*sin(.pi*t)
            let table = p[18]>0
            let dx = table ? 0 : p[20]*q*sx
            let dy = table ? -4*up*sy : p[21]*q*sy
            let x = table ? 1+0.025*up : (1+(p[22]-1)*q)*k
            let y = table ? x : (1+(p[23]-1)*q)*k
            let matrix = CATransform3DScale(CATransform3DMakeTranslation(dx,dy,0),x,y,1)
            transforms.append(NSValue(caTransform3D:matrix))
        }
        animate(card,"transform",transforms,0,p[9])
        var cells = [NSValue]()
        for i in 0..<64 {
            let rect = CGRect(x:Double((i%8)*226+1)/1808, y:Double((i/8)*136+1)/1088,
                              width:224.0/1808, height:134.0/1088)
            cells.append(NSValue(cgRect:rect))
        }
        animate(front,"contentsRect",cells,p[8],p[10])
        animate(card,"opacity",[1,0],p[10]-8,p[10])
    }

    @objc private func frame(_ link: CADisplayLink) {
        let ms = (link.targetTimestamp-epoch)*1000
        if ms >= duration || host?.window == nil || UIAccessibility.isReduceMotionEnabled { stop(); return }
        if ms >= 0 { session?.submit(ms) }
    }

    private func resolvePlate(_ mode: String) {
        let pending = waitingForPlate
        waitingForPlate = nil
        pending?(mode)
    }

    func stop() {
        #if DEBUG && targetEnvironment(simulator)
        let stopStart = session == nil ? nil : CACurrentMediaTime()
        #endif
        abandonReturn()
        resolvePlate("metal")
        rendererThread?.cancel()
        rendererThread = nil
        // Software callbacks use superlayer as their cancellation guard.
        if let display {
            display.invalidate()
            self.display = nil
            session?.layer.removeFromSuperlayer()
        }
        if let metal = session as? MetalPass, let oldHost = host {
            // Hide on this transaction so Undo is immediate. Do not
            // invalidate a drawable which is still owned by the GPU.
            // Cleanup holds only this pass's view, never a successor.
            UIView.performWithoutAnimation { oldHost.alpha = 0 }
            metal.draining.notify(queue: .main) { [weak oldHost] in
                oldHost?.removeFromSuperview()
            }
            // Bound lifetime even if the renderer or driver stalls.
            DispatchQueue.main.asyncAfter(deadline: .now()+1.5) { [weak oldHost] in
                oldHost?.removeFromSuperview()
            }
        } else {
            host?.removeFromSuperview()
        }
        host = nil
        session = nil
        active = ""
        #if DEBUG && targetEnvironment(simulator)
        // Only count synchronous UI teardown. The page measures the time
        // to subsequent callbacks independently, in its own clock domain.
        if let start = stopStart {
            Self.nativeStopMs = (CACurrentMediaTime() - start) * 1000
            Self.nativeStopAtMs = (start - epoch) * 1000
        }
        #endif
    }

    private func clearWarm() {
        #if DEBUG && targetEnvironment(simulator)
        reusedMask = false
        #endif
        readySurface = nil
        invalidateStream()
        photoTexture = nil
        maskTexture = nil
        texturesReady = nil
        backupMask = nil
        snapshot = nil
        atlas = nil
        warming = ""
    }
}

#if targetEnvironment(simulator)
// Virtual macOS hosts can expose no MTLDevice at all. Reuse the same
// equations and full guide / lane count, including the upper-only crop.
// A missing drawing slot drops stale time, never a subset of the grains.
private final class SoftwarePass: DissolvePass {
    let generation = UUID()
    var layer: CALayer { surface }
    let surface: CALayer = CALayer()
    private let queue = DispatchQueue(label: "app.orbidue.simulator", qos: .userInteractive)
    private let inflight = DispatchSemaphore(value: 2)
    private let seeds: Data
    private var p: [Float]
    private let width, height, strideBytes: Int
    private let space = CGColorSpaceCreateDeviceRGB()
    init?(_ data: Data, _ params: [Float], size: CGSize, scale: CGFloat) {
        let count = Int(params[31]), lanes = Int(params[17])
        guard count > 0, count <= 2100, lanes > 0, lanes <= 48, count*lanes <= 100000,
              data.count == count * 80, size.width > 0, size.height > 0 else { return nil }
        let raster = min(scale, 1.75)
        width = Int(ceil(size.width*raster))
        height = Int(ceil(size.height*raster))
        strideBytes = (width*4+63) & ~63
        seeds = data
        p = params
        p[29] = Float(width)/(params[0]*2)
        surface.frame = CGRect(origin: .zero, size:size)
        surface.contentsScale = raster
        surface.isOpaque = false
    }
    func submit(_ ms: Double) {
        
        guard inflight.wait(timeout: .now()) == .success else { return }
        queue.async { [self] in
            autoreleasepool {
                p[28] = Float(ms)
                let bytes = strideBytes * height
                guard let raw = calloc(1, bytes) else { inflight.signal(); return }
                seeds.withUnsafeBytes { data in
                    p.withUnsafeBufferPointer { params in
                        render63(data.bindMemory(to: Float.self).baseAddress!, params.baseAddress!,
                            raw.assumingMemoryBound(to: UInt8.self), Int32(width), Int32(height), Int32(strideBytes))
                    }
                }
                let flags = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
                guard let provider = CGDataProvider(dataInfo:nil, data:raw, size:bytes,
                    releaseData: { _, ptr, _ in free(UnsafeMutableRawPointer(mutating:ptr)) }) else {
                    free(raw); inflight.signal(); return
                }
                guard let frame = CGImage(width:width, height:height, bitsPerComponent:8, bitsPerPixel:32,
                    bytesPerRow:strideBytes, space:space, bitmapInfo:CGBitmapInfo(rawValue:flags),
                    provider:provider, decode:nil, shouldInterpolate:true, intent:.defaultIntent) else {
                    inflight.signal(); return
                }
                DispatchQueue.main.async { [self] in
                    defer { inflight.signal() }
                    guard surface.superlayer != nil else { return }
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    surface.contents = frame
                    CATransaction.commit()
                    #if DEBUG
                    guard Dissolve63.reportGeneration == generation else { return }
                    Dissolve63.software.append(CACurrentMediaTime())
                    #endif
                }
            }
        }
    }
}
#endif
