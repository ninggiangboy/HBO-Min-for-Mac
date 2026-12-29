import GameController
import Testing
@testable import HBOMinCore

/// A controller made in software, whose buttons a test can press.
@MainActor
private func commands(_ press: (GCExtendedGamepad) -> Void) throws -> [RemoteCommand] {
    let pad = try #require(GCController.withExtendedGamepad().extendedGamepad)
    press(pad)
    var reader = PadReader()
    return reader.commands(for: PadState(pad), at: 0)
}

@MainActor
@Test func aControllerAndAKeyboardAskForTheSame() throws {
    let pairs: [(UInt16, (GCExtendedGamepad) -> Void)] = [
        (126, { $0.dpad.setValueForXAxis(0, yAxis: 1) }), (125, { $0.dpad.setValueForXAxis(0, yAxis: -1) }),
        (123, { $0.dpad.setValueForXAxis(-1, yAxis: 0) }), (124, { $0.dpad.setValueForXAxis(1, yAxis: 0) }),
        (126, { $0.leftThumbstick.setValueForXAxis(0.2, yAxis: 0.9) }),
        (124, { $0.leftThumbstick.setValueForXAxis(0.9, yAxis: -0.2) }),
        (36, { $0.buttonA.setValue(1) }), (53, { $0.buttonB.setValue(1) }), (49, { $0.buttonX.setValue(1) }),
    ]
    for (keyCode, press) in pairs {
        #expect(try commands(press) == [RemoteCommand(keyCode: keyCode)])
    }
}

@MainActor
@Test func readsTheButtonsAKeyboardLacks() throws {
    #expect(try commands { $0.buttonMenu.setValue(1) } == [.menu])
    #expect(try commands { $0.leftShoulder.setValue(1) } == [.rewind])
    #expect(try commands { $0.rightShoulder.setValue(1) } == [.forward])
    #expect(try commands { $0.leftTrigger.setValue(1) } == [.volumeDown])
    #expect(try commands { $0.rightTrigger.setValue(1) } == [.volumeUp])
    #expect(try commands { _ in } == [])
}

@Test func leavesOtherKeysAlone() {
    #expect(RemoteCommand(keyCode: 3) == nil)
}

@Test func repeatsADirectionThatIsHeldButNotAButton() {
    var reader = PadReader()
    let held = PadState(x: 1, buttons: [.select])
    #expect(Set(reader.commands(for: held, at: 0)) == [.right, .select])
    #expect(reader.isHolding)
    #expect(reader.commands(for: held, at: 0.3) == [])
    #expect(reader.commands(for: held, at: 0.45) == [.right])
    #expect(reader.commands(for: held, at: 0.5) == [])
    #expect(reader.commands(for: held, at: 0.6) == [.right])
    #expect(reader.commands(for: PadState(), at: 0.7) == [])
    #expect(!reader.isHolding)
    #expect(reader.commands(for: held, at: 0.8).contains(.select))
}

@Test func ignoresAStickThatHardlyMoves() {
    var reader = PadReader()
    #expect(reader.commands(for: PadState(x: 0.4), at: 0) == [])
    #expect(reader.commands(for: PadState(x: 0.6), at: 0.1) == [.right])
    // Easing off a little is still the same push.
    #expect(reader.commands(for: PadState(x: 0.4), at: 0.2) == [])
    #expect(reader.commands(for: PadState(x: 0.6), at: 0.3) == [])
    #expect(reader.commands(for: PadState(x: 0.2), at: 0.35) == [])
    #expect(reader.commands(for: PadState(x: 0.6), at: 0.36) == [.right])
}
