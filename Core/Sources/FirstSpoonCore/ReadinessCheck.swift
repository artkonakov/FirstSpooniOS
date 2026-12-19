public enum ReadinessCheck {
    public static func forDiary(_ profile: ChildProfile) -> ChildProfile {
        guard profile.feedingReadiness == nil, !profile.isAnswered(.headControl),
              !profile.isAnswered(.sits) else { return profile }
        return profile.withReadiness("pending")
    }

    public static let keys = ["born_at_term","head_control","sits_with_support","brings_to_mouth","food_interest","swallows_food"]
    public static func questions(early: Bool, started: Bool) -> [String] {
        Array(keys.prefix(early ? 1 : started ? 6 : 5))
    }
    public static func outcome(_ a: [String:String], early: Bool, started: Bool) -> String? {
        guard let term = a[keys[0]] else { return nil }
        if term != "yes" || early && started { return "check" }
        if early { return "too_early" }
        if started, let swallow = a[keys[5]], ["no","not_sure"].contains(swallow) { return "check" }
        let skills = keys[1...3].compactMap { a[$0] }
        guard skills.count == 3 else { return nil }
        if skills.contains("no") { return "not_yet" }
        return skills.allSatisfy { $0 == "yes" } ? "ready" : "observe"
    }
}
