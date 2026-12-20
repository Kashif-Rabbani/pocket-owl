// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Pocket Owl.
import Cocoa
import QuartzCore

enum PreviewLayerTransition {
    static let deceleration = CAMediaTimingFunction(controlPoints: 1 / 3, 1, 2 / 3, 1)
    static let smoothstep = CAMediaTimingFunction(controlPoints: 1 / 3, 0, 2 / 3, 1)

    static func set(_ layer: CALayer, _ key: String, to value: Any, duration: TimeInterval,
                    timing: CAMediaTimingFunction = WindowPreviewDeceleration.timingFunction) {
        let animationKey = "preview." + key
        let current = layer.presentation()?.value(forKeyPath: key) ?? layer.value(forKeyPath: key)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.setValue(value, forKeyPath: key)
        layer.removeAnimation(forKey: animationKey)
        if duration > 0 {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = current
            animation.toValue = value
            animation.duration = duration
            animation.timingFunction = timing
            layer.add(animation, forKey: animationKey)
        }
        CATransaction.commit()
    }
}

/// Cancelling a fade invalidates its completion before removing the animation.
final class PreviewOpacityAnimation {
    private weak var layer: CALayer?
    private var generation = UUID()
    private(set) var isAnimating = false

    func cancel() {
        generation = UUID()
        isAnimating = false
        if let layer {
            let opacity = layer.presentation()?.opacity ?? layer.opacity
            PreviewLayerTransition.set(layer, "opacity", to: opacity, duration: 0)
        }
    }

    func set(_ layer: CALayer, to opacity: CGFloat, duration: TimeInterval,
             timing: CAMediaTimingFunction = PreviewLayerTransition.deceleration,
             completion: (() -> Void)? = nil) {
        cancel()
        self.layer = layer
        let generation = generation
        guard duration > 0, abs(CGFloat(layer.opacity) - opacity) > 0.001 else {
            PreviewLayerTransition.set(layer, "opacity", to: Float(opacity), duration: 0)
            completion?()
            return
        }
        isAnimating = true
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.generation == generation else { return }
                self.isAnimating = false
                completion?()
            }
        }
        PreviewLayerTransition.set(layer, "opacity", to: Float(opacity), duration: duration, timing: timing)
        CATransaction.commit()
    }
}

/// The deceleration curve for snap previews (from Rectangle's WindowAnimationCurve.swift;
/// the rest of WindowAnimation is not ported).
enum WindowPreviewDeceleration {
    static let duration: TimeInterval = 0.20

    static var timingFunction: CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: 0.1, 0.9, 0.2, 1)
    }

    static func value(at time: Double) -> CGFloat {
        let x = min(1, max(0, time))
        if x == 0 || x == 1 { return CGFloat(x) }
        func bezier(_ t: Double, _ a: Double, _ b: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
        }
        var lower = 0.0, upper = 1.0
        for _ in 0..<40 {
            let t = (lower + upper) / 2
            if bezier(t, 0.1, 0.2) < x { lower = t } else { upper = t }
        }
        return CGFloat(bezier((lower + upper) / 2, 0.9, 1))
    }
}

/// Steps a footprint frame by elapsed time, so the surface, live material, outline and shadow
/// share one geometry each frame. Pocket Owl: the footprint-only subset of Rectangle's
/// WindowFrameAnimation (WindowAnimation/ is not ported).
final class FootprintFrameAnimation {
    private let origin: CGRect
    private let destination: CGRect
    private let startTime: TimeInterval
    private let duration: TimeInterval
    private let curve: (Double) -> CGFloat
    private let write: (CGRect) -> Bool
    private let completion: (CGRect) -> Void
    private(set) var isFinished = false

    init(from: CGRect, to: CGRect, startTime: TimeInterval, duration: TimeInterval,
         curve: @escaping (Double) -> CGFloat, write: @escaping (CGRect) -> Bool,
         completion: @escaping (CGRect) -> Void) {
        origin = from
        destination = to
        self.startTime = startTime
        self.duration = duration
        self.curve = curve
        self.write = write
        self.completion = completion
    }

    func tick(at time: TimeInterval) {
        guard !isFinished else { return }
        let progress = duration > 0 ? min(1, max(0, time - startTime) / duration) : 1
        guard progress < 1 else { return finish() }
        let eased = curve(progress)
        let frame = CGRect(x: origin.minX + (destination.minX - origin.minX) * eased,
                           y: origin.minY + (destination.minY - origin.minY) * eased,
                           width: origin.width + (destination.width - origin.width) * eased,
                           height: origin.height + (destination.height - origin.height) * eased)
        if !write(frame) { finish() }
    }

    func finish() {
        guard !isFinished else { return }
        isFinished = true
        completion(destination)
    }

    func cancel() {
        isFinished = true
    }
}
