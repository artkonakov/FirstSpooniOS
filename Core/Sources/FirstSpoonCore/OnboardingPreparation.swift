/// Отсчёт только для текущего запуска. Повторный показ продолжает тот же интервал.
public struct OnboardingPreparation: Sendable {
    private var deadline: ContinuousClock.Instant?
    public init() {}

    public mutating func start(at now: ContinuousClock.Instant) -> ContinuousClock.Instant {
        if let deadline { return deadline }
        let end = now + .seconds(5)
        deadline = end
        Analytics.track(.onboardingPreparationStarted)
        return end
    }
}
