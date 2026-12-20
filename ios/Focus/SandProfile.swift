import Foundation

// Measurements of the original rendered glass, shared with the Android artwork.
enum SandProfile {
    static let peak: [CGFloat] = [
        -0.985, -0.933, -0.915, -0.900, -0.887, -0.874, -0.861, -0.847,
        -0.834, -0.820, -0.806, -0.793, -0.779, -0.765, -0.749, -0.734,
        -0.718, -0.701, -0.685, -0.668, -0.652, -0.635, -0.619, -0.603,
        -0.587, -0.572, -0.557, -0.542, -0.529, -0.515, -0.503, -0.491,
        -0.480, -0.469, -0.460, -0.451, -0.443, -0.437, -0.430, -0.425,
        -0.421, -0.417, -0.414, -0.411, -0.409, -0.407, -0.406, -0.405,
        -0.404
    ]
    static let pit: [CGFloat] = [
        0.755, 0.682, 0.663, 0.647, 0.633, 0.620, 0.606, 0.592,
        0.579, 0.565, 0.551, 0.537, 0.523, 0.510, 0.496, 0.483,
        0.470, 0.457, 0.445, 0.432, 0.419, 0.406, 0.393, 0.379,
        0.366, 0.352, 0.338, 0.325, 0.311, 0.298, 0.284, 0.271,
        0.259, 0.247, 0.235, 0.223, 0.213, 0.202, 0.192, 0.183,
        0.174, 0.166, 0.158, 0.151, 0.144, 0.136, 0.126, 0.110,
        0.060
    ]
    static let wide: [CGFloat] = [
        0.000, 0.087, 0.118, 0.143, 0.166, 0.188, 0.210, 0.233,
        0.255, 0.278, 0.301, 0.323, 0.346, 0.368, 0.390, 0.411,
        0.432, 0.453, 0.474, 0.494, 0.496, 0.496, 0.496, 0.495,
        0.494, 0.492, 0.490, 0.486, 0.482, 0.477, 0.471, 0.464,
        0.456, 0.447, 0.437, 0.425, 0.412, 0.398, 0.383, 0.367,
        0.349, 0.329, 0.307, 0.283, 0.253, 0.214, 0.166, 0.107,
        0.023
    ]

    static func value(_ array: [CGFloat], _ moment: CGFloat) -> CGFloat {
        let i = Int(moment).bounded(0...47)
        return array[i] + (array[i + 1] - array[i]) * (moment - CGFloat(i))
    }

    static func moment(_ fraction: CGFloat) -> CGFloat {
        if fraction <= 0 { return 0 }
        if fraction >= 1 { return 48 }
        let w = CGFloat.pi * 2
        var low: CGFloat = 0
        var high: CGFloat = 1
        for _ in 0..<19 {
            let u = (low + high) / 2
            if u - sin(w * u) * 0.86 / w < fraction { low = u } else { high = u }
        }
        return (low + high) * 24
    }

    static func unit(_ z: CGFloat) -> CGFloat {
        13 / ((13 - sin(11 * CGFloat.pi / 180) * (z + 0.070)) * 3.12)
    }

    static func y(_ z: CGFloat) -> CGFloat {
        0.5 - cos(11 * CGFloat.pi / 180) * (z + 0.070) * unit(z)
    }
}
