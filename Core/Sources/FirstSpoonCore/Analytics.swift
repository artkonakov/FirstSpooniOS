import Foundation

/// Каталог продуктовых событий — единственное место, где они объявлены. Имена и параметры **те же, что в Android**
/// (`core/analytics/AnalyticsEvent.kt`): ключ AppMetrica у приложений общий, отчёты строятся по имени события.
/// Описание каждого события — `docs/analytics.md`; `AnalyticsCatalogTests` проверяет, что код и документ совпадают.
///
/// Параметры — только коды действий и тарифов. Публичный ID передаётся только для продуктов каталога в разрешённых событиях.
/// Имена, реакции, аллергены, заметки и идентификаторы своих продуктов не передаются. Поэтому параметры типизированы, а не произвольный словарь в месте вызова.
/// Имя — snake_case, после выпуска не переименовывать.
public enum AnalyticsEvent: Hashable, Sendable {
    public enum Theme: String, CaseIterable, Sendable { case system, light, dark }
    public enum LegalDocument: String, Sendable { case privacy, terms }
    public enum FeedbackVote: String, Sendable { case like, dislike }

    public enum AssistantEntry: String, Sendable { case home = "tabs", product, settings }
    public enum AssistantFailure: String, Sendable { case network, quota, auth, server, other }
    public enum DeviceOperation: String, Sendable { case list, revoke }

    public enum Food: Hashable, Sendable {
        case catalog(String), custom, unknown

        func fields(includeID: Bool = true) -> [String: AnalyticsValue] {
            switch self {
            case .catalog(let id):
                return includeID ? ["product_type": .string("catalog"), "product_id": .string(id)] : ["product_type": .string("catalog")]
            case .custom: return ["product_type": .string("custom")]
            case .unknown: return ["product_type": .string("unknown")]
            }
        }
    }

    public enum OnboardingOption: Hashable, Sendable {
        case goal(String), solids(Bool)
        case sex(Sex)
        case milkFeeding(MilkFeeding)

        public enum MilkFeeding: String, Hashable, Sendable { case breast, formula, mixed }

        var codes: (String, String) {
            switch self {
            case .goal(let code): return ("feeding_goals", code)
            case .solids(let yes): return ("solids_started", yes ? "yes" : "not_yet")
            case .sex(let value): return ("sex", value.rawValue)
            case .milkFeeding(let value): return ("milk_feeding", value.rawValue)
            }
        }
    }

    case entryUpdated(food: Food, meal: Meal? = nil, amount: Amount? = nil)
    case entryDeleted(food: Food)
    case entryReactionChanged(food: Food)
    case productOpened(food: Food)
    case productFavoriteChanged(food: Food, liked: Bool)
    case productMarkRemoved(food: Food)
    case customProductDeleted
    case onboardingOptionChanged(option: OnboardingOption, selected: Bool)
    case assistantOpened(source: AssistantEntry)
    case assistantHistoryOpened
    case assistantChatCreated
    case assistantChatSelected
    case assistantChatDeleted
    case assistantMessageSent
    case assistantReplyReceived
    case assistantRequestFailed(reason: AssistantFailure)
    case assistantRequestStopped
    case assistantAnswerCopied
    case assistantShareOpened
    case deviceSessionsFailed(operation: DeviceOperation)
    case diarySyncEnabled
    case diarySyncDisabled
    case deviceSessionsOpened
    case deviceSessionRevoked
    case themeChanged(mode: Theme)
    case legalDocumentOpened(document: LegalDocument)
    case assistantSourceOpened
    case assistantRetried
    case assistantFeedbackTapped(vote: FeedbackVote)

    // Аккаунт
    case welcomeShown
    case guestStarted
    case login(fromGuest: Bool)
    case emailLinked
    case logout
    case accountDeleted
    // Дневник
    /// `step` — ключ шага онбординга (`OnboardingStep.key`): воронка онбординга.
    case onboardingStep(step: String)
    case onboardingPreparationStarted
    case onboardingPreparationCompleted
    case onboardingBackToWelcome
    /// `readiness` — итог (`FeedingReadiness.Result.rawValue`); `knownFoods` — сколько основных продуктов отметили.
    case onboardingCompleted(readiness: FeedingReadiness.Result?, knownFoods: Set<String>, inDiary: Set<String>)
    /// На главной «Малыш уже держит голову и сидит».
    case readyMarked
    case childAdded
    case entryAdded(food: Food, meal: Meal? = nil, amount: Amount? = nil, source: String = "other")
    /// Код отметки (`known` / `excluded` / `allergy`), без продукта.
    case productMarked(mark: ProductMark, food: Food? = nil)
    case customProductAdded
    // Рекомендации
    case feedingHandoff(action: String)
    case recommendationRecord
    case recommendationOther
    /// Тап по карточке прогресса на главной — открыт экран статистики.
    case statsOpened
    // Профиль и фото
    /// `photos`: `none` | `reactions` | `all` — какие фото проб попали в PDF (`none` и когда фото у ребёнка нет).
    case diaryExported(photos: String)
    /// Фото прикреплено к пробе (из галереи). По событию на фото, при сохранении пробы.
    case entryPhotoAdded
    case childPhotoSet
    case customProductPhotoSet
    // Сеть
    case networkBlockedShown
    // Плюс (на iOS пейвола пока нет — события объявлены для единого каталога с Android)
    public enum PaywallSkip: String, Sendable { case active, test, unavailable }
    case paywallSkipped(reason: PaywallSkip)
    case paywallOpened(source: String)
    case purchaseStarted(product: String)
    case purchaseCompleted(product: String)
    case purchaseFailed(product: String)
    case restoreTapped
    case completedRegistration
    case onboardingOptionSaved(option: OnboardingOption)
    case recipeMealSaved(editing: Bool, ingredients: Int, meal: Meal?, amount: Amount?)
    case readinessOpened(source: String)
    case readinessStep(position: Int)
    case readinessAction(action: String)
    case paywallClosed(source: String)
    case testPlusStarted
    case testPlusExpired
    case premiumFeatureUsed(feature: String, access: String)
    case premiumFeatureLocked(feature: String)
    case firstEntryAdded
    case secondFeedingDay
    case firstProductIntroduced
    case entryFormOpened(source: String)
    case entryFormAbandoned(source: String)
    case entrySaveFailed(source: String)
    case recommendationShown
    case recommendationOpened
    case articleOpened(article: String)
    case articleRead(article: String)
    case recipeOpened(recipe: String)
    case catalogSearch
    case catalogSearchEmpty
    case catalogFilterUsed(filter: String)
    case notificationPermissionResult(granted: Bool)
    case reminderEnabled
    case reminderSentOnboarding
    case reminderOpenedOnboarding
    case reminderSent(kind: String)
    case reminderOpened(kind: String)
    case loginCodeRequested(link: Bool)
    case loginCodeFailed(link: Bool, stage: String)
    case loginCodeResent(link: Bool)

    /// Все имена каталога (для теста сверки с документом). Новое событие — добавить и сюда.
    public static let allNames: [String] = [
        "entry_updated",
        "entry_deleted",
        "entry_reaction_changed",
        "product_opened",
        "product_favorite_changed",
        "product_mark_removed",
        "custom_product_deleted",
        "onboarding_option_changed",
        "assistant_opened",
        "assistant_history_opened",
        "assistant_chat_created",
        "assistant_chat_selected",
        "assistant_chat_deleted",
        "assistant_message_sent",
        "assistant_reply_received",
        "assistant_request_failed",
        "assistant_request_stopped",
        "assistant_answer_copied",
        "assistant_share_opened",
        "device_sessions_failed",
        "diary_sync_enabled",
        "diary_sync_disabled",
        "device_sessions_opened",
        "device_session_revoked",
        "theme_changed",
        "legal_document_opened",
        "assistant_source_opened",
        "assistant_retried",
        "assistant_feedback_tapped",
        "welcome_shown", "guest_started", "login", "email_linked", "logout", "account_deleted",
        "onboarding_step", "onboarding_back_to_welcome", "onboarding_completed", "onboarding_preparation_started", "onboarding_preparation_completed", "ready_marked", "child_added", "entry_added", "product_marked", "custom_product_added",
        "feeding_handoff", "recommendation_record", "recommendation_other", "stats_opened",
        "diary_exported", "entry_photo_added", "child_photo_set", "custom_product_photo_set", "network_blocked_shown",
        "paywall_skipped", "paywall_opened", "purchase_started", "purchase_completed", "purchase_failed", "restore_tapped",
        "COMPLETED_REGISTRATION",
        "onboarding_option_saved",
        "recipe_meal_saved",
        "readiness_opened",
        "readiness_step",
        "readiness_action",
        "paywall_closed",
        "test_plus_started",
        "test_plus_expired",
        "premium_feature_used",
        "premium_feature_locked",
        "first_entry_added",
        "second_feeding_day",
        "first_product_introduced",
        "entry_form_opened",
        "entry_form_abandoned",
        "entry_save_failed",
        "recommendation_shown",
        "recommendation_opened",
        "article_opened",
        "article_read",
        "recipe_opened",
        "catalog_search",
        "catalog_search_empty",
        "catalog_filter_used",
        "notification_permission_result",
        "reminder_enabled",
        "reminder_sent_onboarding",
        "reminder_opened_onboarding",
        "reminder_sent",
        "reminder_opened",
        "login_code_requested",
        "login_code_failed",
        "login_code_resent",
    ]

    public var name: String {
        switch self {
        case .entryUpdated: return "entry_updated"
        case .entryDeleted: return "entry_deleted"
        case .entryReactionChanged: return "entry_reaction_changed"
        case .productOpened: return "product_opened"
        case .productFavoriteChanged: return "product_favorite_changed"
        case .productMarkRemoved: return "product_mark_removed"
        case .customProductDeleted: return "custom_product_deleted"
        case .onboardingOptionChanged: return "onboarding_option_changed"
        case .assistantOpened: return "assistant_opened"
        case .assistantHistoryOpened: return "assistant_history_opened"
        case .assistantChatCreated: return "assistant_chat_created"
        case .assistantChatSelected: return "assistant_chat_selected"
        case .assistantChatDeleted: return "assistant_chat_deleted"
        case .assistantMessageSent: return "assistant_message_sent"
        case .assistantReplyReceived: return "assistant_reply_received"
        case .assistantRequestFailed: return "assistant_request_failed"
        case .assistantRequestStopped: return "assistant_request_stopped"
        case .assistantAnswerCopied: return "assistant_answer_copied"
        case .assistantShareOpened: return "assistant_share_opened"
        case .deviceSessionsFailed: return "device_sessions_failed"
        case .diarySyncEnabled: return "diary_sync_enabled"
        case .diarySyncDisabled: return "diary_sync_disabled"
        case .deviceSessionsOpened: return "device_sessions_opened"
        case .deviceSessionRevoked: return "device_session_revoked"
        case .themeChanged: return "theme_changed"
        case .legalDocumentOpened: return "legal_document_opened"
        case .assistantSourceOpened: return "assistant_source_opened"
        case .assistantRetried: return "assistant_retried"
        case .assistantFeedbackTapped: return "assistant_feedback_tapped"
        case .welcomeShown: return "welcome_shown"
        case .guestStarted: return "guest_started"
        case .login: return "login"
        case .emailLinked: return "email_linked"
        case .logout: return "logout"
        case .accountDeleted: return "account_deleted"
        case .onboardingStep: return "onboarding_step"
        case .onboardingBackToWelcome: return "onboarding_back_to_welcome"
        case .onboardingPreparationStarted: return "onboarding_preparation_started"
        case .onboardingPreparationCompleted: return "onboarding_preparation_completed"
        case .onboardingCompleted: return "onboarding_completed"
        case .readyMarked: return "ready_marked"
        case .childAdded: return "child_added"
        case .entryAdded: return "entry_added"
        case .productMarked: return "product_marked"
        case .customProductAdded: return "custom_product_added"
        case .feedingHandoff: return "feeding_handoff"
        case .recommendationRecord: return "recommendation_record"
        case .recommendationOther: return "recommendation_other"
        case .statsOpened: return "stats_opened"
        case .diaryExported: return "diary_exported"
        case .entryPhotoAdded: return "entry_photo_added"
        case .childPhotoSet: return "child_photo_set"
        case .customProductPhotoSet: return "custom_product_photo_set"
        case .networkBlockedShown: return "network_blocked_shown"
        case .paywallSkipped: return "paywall_skipped"
        case .paywallOpened: return "paywall_opened"
        case .purchaseStarted: return "purchase_started"
        case .purchaseCompleted: return "purchase_completed"
        case .purchaseFailed: return "purchase_failed"
        case .restoreTapped: return "restore_tapped"
        case .completedRegistration: return "COMPLETED_REGISTRATION"
        case .onboardingOptionSaved: return "onboarding_option_saved"
        case .recipeMealSaved: return "recipe_meal_saved"
        case .readinessOpened: return "readiness_opened"
        case .readinessStep: return "readiness_step"
        case .readinessAction: return "readiness_action"
        case .paywallClosed: return "paywall_closed"
        case .testPlusStarted: return "test_plus_started"
        case .testPlusExpired: return "test_plus_expired"
        case .premiumFeatureUsed: return "premium_feature_used"
        case .premiumFeatureLocked: return "premium_feature_locked"
        case .firstEntryAdded: return "first_entry_added"
        case .secondFeedingDay: return "second_feeding_day"
        case .firstProductIntroduced: return "first_product_introduced"
        case .entryFormOpened: return "entry_form_opened"
        case .entryFormAbandoned: return "entry_form_abandoned"
        case .entrySaveFailed: return "entry_save_failed"
        case .recommendationShown: return "recommendation_shown"
        case .recommendationOpened: return "recommendation_opened"
        case .articleOpened: return "article_opened"
        case .articleRead: return "article_read"
        case .recipeOpened: return "recipe_opened"
        case .catalogSearch: return "catalog_search"
        case .catalogSearchEmpty: return "catalog_search_empty"
        case .catalogFilterUsed: return "catalog_filter_used"
        case .notificationPermissionResult: return "notification_permission_result"
        case .reminderEnabled: return "reminder_enabled"
        case .reminderSentOnboarding: return "reminder_sent_onboarding"
        case .reminderOpenedOnboarding: return "reminder_opened_onboarding"
        case .reminderSent: return "reminder_sent"
        case .reminderOpened: return "reminder_opened"
        case .loginCodeRequested: return "login_code_requested"
        case .loginCodeFailed: return "login_code_failed"
        case .loginCodeResent: return "login_code_resent"
        }
    }

    public var params: [String: AnalyticsValue] {
        switch self {
        case .feedingHandoff(let action): return ["source": .string("after_save"), "action": .string(action)]
        case .assistantOpened(let source): return ["source": .string(source.rawValue)]
        case .assistantRequestFailed(let reason): return ["reason": .string(reason.rawValue)]
        case .deviceSessionsFailed(let operation): return ["operation": .string(operation.rawValue)]
        case .themeChanged(let mode): return ["mode": .string(mode.rawValue)]
        case .legalDocumentOpened(let document): return ["document": .string(document.rawValue)]
        case .assistantFeedbackTapped(let vote): return ["vote": .string(vote.rawValue)]
        case .login(let fromGuest): return ["from_guest": .bool(fromGuest)]
        case .onboardingStep(let step): return ["step": .string(step)]
        case .onboardingPreparationStarted: return [:]
        case .onboardingPreparationCompleted: return ["destination": .string("home")]
        case .onboardingCompleted(let readiness, let knownFoods, let inDiary):
            let foods = knownFoods.intersection(FeedingReadiness.knownFoodsChoices)
            var fields: [String: AnalyticsValue] = [
                "readiness": .string(readiness?.rawValue ?? "pending"), "known_foods": .int(foods.count)
            ]
            for id in foods.subtracting(inDiary) { fields["food_\(id)"] = .bool(true) }
            return fields
        case .entryAdded(let food, let meal, let amount, let source):
            return AnalyticsEvent.entryUpdated(food: food, meal: meal, amount: amount).params.merging(["source": .string(source)]) { _, new in new }
        case .entryUpdated(let food, let meal, let amount):
            return food.fields().merging(["meal": .string(meal?.rawValue ?? "unset"), "amount": .string(amount?.rawValue ?? "unset")]) { _, new in new }
        case .entryDeleted(let food), .productOpened(let food):
            return food.fields()
        case .entryReactionChanged(let food), .productMarkRemoved(let food):
            return food.fields(includeID: false)
        case .productFavoriteChanged(let food, let liked):
            return food.fields().merging(["liked": .bool(liked)]) { _, next in next }
        case .productMarked(let mark, let food):
            return (food?.fields(includeID: mark == .known) ?? [:]).merging(["mark": .string(mark.rawValue)]) { _, next in next }
        case .customProductAdded, .customProductDeleted, .customProductPhotoSet:
            return Food.custom.fields()
        case .onboardingOptionChanged(let option, let selected):
            let (step, code) = option.codes
            return ["step": .string(step), "option": .string(code), "selected": .bool(selected)]
        case .diaryExported(let photos): return ["photos": .string(photos)]
        case .onboardingOptionSaved(let option): return ["step": .string(option.codes.0), "option": .string(option.codes.1)]
        case .recipeMealSaved(let editing, let ingredients, let meal, let amount): return ["editing": .bool(editing), "ingredients": .int(ingredients), "meal": .string(meal?.rawValue ?? "unset"), "amount": .string(amount?.rawValue ?? "unset")]
        case .readinessOpened(let source): return ["source": .string(source)]
        case .readinessStep(let position): return ["position": .int(position)]
        case .readinessAction(let action): return ["action": .string(action)]
        case .paywallSkipped(let reason): return ["reason": .string(reason.rawValue)]
        case .paywallOpened(let source), .paywallClosed(let source): return ["source": .string(source)]
        case .premiumFeatureUsed(let feature, let access): return ["feature": .string(feature), "access": .string(access)]
        case .premiumFeatureLocked(let feature): return ["feature": .string(feature)]
        case .entryFormOpened(let source): return ["source": .string(source)]
        case .entryFormAbandoned(let source): return ["source": .string(source)]
        case .entrySaveFailed(let source): return ["source": .string(source)]
        case .articleOpened(let article): return ["article": .string(article)]
        case .articleRead(let article): return ["article": .string(article)]
        case .recipeOpened(let recipe): return ["recipe": .string(recipe)]
        case .catalogFilterUsed(let filter): return ["filter": .string(filter)]
        case .notificationPermissionResult(let granted): return ["granted": .bool(granted)]
        case .reminderSent(let kind): return ["kind": .string(kind)]
        case .reminderOpened(let kind): return ["kind": .string(kind)]
        case .loginCodeRequested(let link): return ["link": .bool(link)]
        case .loginCodeFailed(let link, let stage): return ["link": .bool(link), "stage": .string(stage)]
        case .loginCodeResent(let link): return ["link": .bool(link)]
        case .purchaseStarted(let p), .purchaseCompleted(let p), .purchaseFailed(let p): return ["product": .string(p)]
        default: return [:]
        }
    }
}

public enum AnalyticsValue: Hashable, Sendable, CustomStringConvertible {
    case string(String), bool(Bool), int(Int)
    public var any: Any { switch self { case .string(let s): return s; case .bool(let b): return b; case .int(let n): return n } }
    public var description: String {
        switch self { case .string(let s): return s; case .bool(let b): return String(b); case .int(let n): return String(n) }
    }
}

/// Получатель событий: система аналитики, лог, фейк в тестах.
public protocol AnalyticsTracker: Sendable {
    func track(_ event: AnalyticsEvent)
}

/// Точка входа: код вызывает только `Analytics.track(.x)`. Куда уходят события, решают трекеры, подключённые
/// один раз при старте (`Analytics.install`). Сменить систему аналитики = новый трекер, места вызова не меняются.
/// Без install события никуда не уходят (unit-тесты, превью).
public enum Analytics {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var trackers: [AnalyticsTracker] = []

    public static func install(_ list: [AnalyticsTracker]) {
        lock.lock(); trackers = list; lock.unlock()
    }

    /// Трекеры не бросают ошибок; падение внутри SDK — его ответственность, действие пользователя не ломается.
    public static func track(_ event: AnalyticsEvent) {
        lock.lock(); let list = trackers; lock.unlock()
        for t in list { t.track(event) }
    }
}
