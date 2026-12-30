import Testing

@testable import MachinePulseCore

struct MotionDetectorTests {
    @Test func reportsAMovementButNotGrain() {
        var detector = MotionDetector()
        var random = SystemRandomNumberGenerator()
        func grid(moved: Bool) -> [Float] {
            (0..<64 * 36).map { cell in
                100 + Float.random(in: -2...2, using: &random) + (moved && cell < 12 ? 40 : 0)
            }
        }
        for step in 0..<150 {
            let isMoving = detector.detectsMotion(in: grid(moved: false), at: Double(step) / 5)
            #expect(!isMoving)
        }
        let isMoving = detector.detectsMotion(in: grid(moved: true), at: 30)
        #expect(isMoving)
    }
}
