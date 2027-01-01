public enum Steady {
    @MainActor
    public static func wait(every pause: Duration = .milliseconds(250), for needed: Int = 4, atMost looks: Int = 10,
                            _ holds: () -> Bool) async {
        var inARow = 0
        for _ in 0..<looks where inARow < needed {
            try? await Task.sleep(for: pause)
            inARow = holds() ? inARow + 1 : 0
        }
    }
}
