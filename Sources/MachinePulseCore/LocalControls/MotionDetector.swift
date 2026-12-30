import Foundation

/// Finds movement in a fixed camera image. Each cell of a small grey grid is
/// compared with its own recent average and its own usual noise, so sensor
/// grain or an on-screen clock does not count as movement.
public struct MotionDetector {
    private static let columns = 64
    private static let rows = 36
    private static let averageSeconds = 2.0
    private static let noiseSeconds = 30.0
    private static let learningSeconds = 4.0
    /// Grey levels out of 255.
    private static let minimumChange: Float = 3.5
    private static let noiseMultiple: Float = 6
    private static let minimumCells = 6

    private var average: [Float] = []
    private var noise = [Float](repeating: 0, count: columns * rows)
    private var startTime: TimeInterval = 0
    private var lastTime: TimeInterval = 0

    public init() {}

    public mutating func detectsMotion(in grid: [Float], at time: TimeInterval) -> Bool {
        defer { lastTime = time }
        guard average.count == grid.count else {
            average = grid
            startTime = time
            return false
        }
        let elapsed = max(0, time - lastTime)
        let averageWeight = Float(1 - exp(-elapsed / Self.averageSeconds))
        let age = max(time - startTime, elapsed, .leastNonzeroMagnitude)
        let isLearning = age < Self.learningSeconds
        let noiseWeight = Float(min(1, elapsed / min(age, Self.noiseSeconds)))
        var movedCells = 0
        for cell in grid.indices {
            let difference = grid[cell] - average[cell]
            let change = abs(difference)
            let limit = max(Self.minimumChange, Self.noiseMultiple * noise[cell])
            if change > limit { movedCells += 1 }
            average[cell] += averageWeight * difference
            // The cap keeps one large movement from hiding the next small one.
            noise[cell] += noiseWeight * ((isLearning ? change : min(change, limit)) - noise[cell])
        }
        return !isLearning && movedCells >= Self.minimumCells
    }

    /// Averages every second pixel of an 8-bit grey plane into the grid.
    public static func grid(
        luma: UnsafePointer<UInt8>, width: Int, height: Int, bytesPerRow: Int
    ) -> [Float] {
        (0..<rows * columns).map { cell in
            let (row, column) = cell.quotientAndRemainder(dividingBy: columns)
            var sum = 0
            var count = 0
            for y in stride(from: row * height / rows, to: (row + 1) * height / rows, by: 2) {
                for x in stride(from: column * width / columns, to: (column + 1) * width / columns, by: 2) {
                    sum += Int(luma[y * bytesPerRow + x])
                    count += 1
                }
            }
            return Float(sum) / Float(max(count, 1))
        }
    }
}
