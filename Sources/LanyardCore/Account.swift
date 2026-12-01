public enum Account: String, CaseIterable, Sendable {
    case work = "Work", personal = "Personal"

    public var other: Account { self == .work ? .personal : .work }
}
