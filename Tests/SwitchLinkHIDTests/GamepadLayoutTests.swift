import Testing
import Foundation
import SwitchLinkInput
@testable import SwitchLinkHID

/// Walks the generated descriptor so the layout constants and the descriptor can never diverge (HID-001 §2.1).
struct DescriptorWalker {
    var inputBits = 0
    var usages: [UInt8] = []
    var depth = 0
    var maxDepth = 0
    var reportSize = 0, reportCount = 0

    init(_ d: Data) {
        let b = [UInt8](d)
        var i = 0
        while i < b.count {
            let prefix = b[i]
            let size = [0, 1, 2, 4][Int(prefix & 3)]
            let tag = prefix & 0xFC
            let value = b[(i + 1)..<(i + 1 + size)].enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
            switch tag {
            case 0x74: reportSize = value               // Report Size
            case 0x94: reportCount = value              // Report Count
            case 0x80: inputBits += reportSize * reportCount   // Input
            case 0x08: usages.append(UInt8(value))      // Usage (local)
            case 0xA0: depth += 1; maxDepth = max(maxDepth, depth)
            default: break
            }
            if prefix == 0xC0 { depth -= 1 }
            i += 1 + size
        }
    }
}

struct GamepadLayoutTests {
    @Test func descriptorTotalInputBitsMatchTheReportLength() {
        let w = DescriptorWalker(GamepadLayout.descriptor)
        #expect(w.inputBits == GamepadLayout.reportLength * 8)
        #expect(GamepadLayout.reportLength == 12)
        #expect(w.depth == 0 && w.maxDepth == 1)       // one balanced application collection
    }

    @Test func descriptorDeclaresGamePadHatAndFourAxes() {
        let d = [UInt8](GamepadLayout.descriptor)
        #expect(Array(d.prefix(6)) == [0x05, 0x01, 0x09, 0x05, 0xA1, 0x01])   // Generic Desktop, Game Pad, collection
        #expect(d.last == 0xC0)
        let w = DescriptorWalker(GamepadLayout.descriptor)
        #expect(w.usages.contains(0x39))                                      // hat switch
        #expect(Array(w.usages.suffix(4)) == [0x30, 0x31, 0x32, 0x35])        // X, Y, Z, Rz
        // Button usage maximum equals the number of buttons
        let i = d.firstIndex(of: 0x29)!
        #expect(Int(d[i + 1]) == GamepadLayout.buttonCount)
    }

    @Test func everyOrderedButtonOwnsExactlyItsBit() {
        for (n, b) in GamepadLayout.buttonOrder.enumerated() {
            var s = NormalizedInputState.neutral
            s.buttons = ButtonSet(b)
            let r = [UInt8](GamepadLayout.report(for: s))
            for byte in 0..<3 {
                let expected: UInt8 = byte == n / 8 ? 1 << UInt8(n % 8) : 0
                #expect(r[byte] == expected, "button \(b.name) bit \(n)")
            }
        }
    }

    @Test func buttonOrderHasNoDuplicatesAndNoDpad() {
        #expect(Set(GamepadLayout.buttonOrder).count == GamepadLayout.buttonCount)
        let dpad: Set<LogicalButton> = [.dpadUp, .dpadDown, .dpadLeft, .dpadRight, .none]
        #expect(GamepadLayout.buttonOrder.allSatisfy { !dpad.contains($0) })
        #expect(GamepadLayout.buttonCount + 4 == LogicalButton.real.count)   // every real button is a button or a D-pad direction
    }

    @Test func dpadIsTheHatNotButtons() {
        var s = NormalizedInputState.neutral
        s.buttons = [ButtonSet(.dpadUp), ButtonSet(.dpadRight)].reduce(into: ButtonSet()) { $0.formUnion($1) }
        s.hat = .ne
        let r = [UInt8](GamepadLayout.report(for: s))
        #expect(r[0] == 0 && r[1] == 0 && r[2] == 0)
        #expect(r[3] == 1)
    }

    @Test(arguments: [(Hat.n, 0), (.ne, 1), (.e, 2), (.se, 3), (.s, 4), (.sw, 5), (.w, 6), (.nw, 7), (.neutral, 8)])
    func hatValues(_ hat: Hat, _ value: Int) {
        var s = NormalizedInputState.neutral; s.hat = hat
        #expect(GamepadLayout.report(for: s)[3] == UInt8(value))
    }

    @Test func neutralReportIsCentredWithHatReleased() {
        let r = [UInt8](GamepadLayout.neutralReport)
        #expect(r == [0, 0, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0])
    }

    @Test func axesAreSignedSixteenBitAndYIsNegated() {
        var s = NormalizedInputState.neutral
        s.leftStick = Vec2(1, 1)        // right and up in SwitchLink's convention
        s.rightStick = Vec2(-1, -1)
        let r = [UInt8](GamepadLayout.report(for: s))
        func axis(_ i: Int) -> Int16 { Int16(bitPattern: UInt16(r[4 + 2 * i]) | UInt16(r[5 + 2 * i]) << 8) }
        #expect(axis(0) == 32767)       // left X right
        #expect(axis(1) == -32767)      // left Y up becomes negative (HID: down is positive)
        #expect(axis(2) == -32767)      // right X left
        #expect(axis(3) == 32767)       // right Y down
    }

    @Test func outOfRangeAndNonFiniteAxesAreClamped() {
        var s = NormalizedInputState.neutral
        s.leftStick = Vec2(5, -5); s.rightStick = Vec2(.nan, .infinity)
        let r = [UInt8](GamepadLayout.report(for: s))
        func axis(_ i: Int) -> Int16 { Int16(bitPattern: UInt16(r[4 + 2 * i]) | UInt16(r[5 + 2 * i]) << 8) }
        #expect(axis(0) == 32767 && axis(1) == 32767)
        #expect(axis(2) == 0 && axis(3) == 0)
    }

    @Test func reportLengthIsConstant() {
        var s = NormalizedInputState.neutral
        s.buttons = ButtonSet(rawValue: .max)
        #expect(GamepadLayout.report(for: s).count == GamepadLayout.reportLength)
    }
}
