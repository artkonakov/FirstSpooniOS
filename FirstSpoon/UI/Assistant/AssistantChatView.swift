import SwiftUI
import UIKit
import FirstSpoonCore

struct AssistantPresentation: Identifiable {
    let id = UUID()
    let source: AnalyticsEvent.AssistantEntry
    var productId: String?
}

struct AssistantView: View {
    @Environment(AppContainer.self) private var app
    let entry: AssistantPresentation
    @State private var nav = Navigator()
    @AppStorage("assistant_acknowledged_owner") private var accepted = ""
    @State private var verifyEmail = false
    @State private var tracked = false

    private var needsEmail: Bool {
        #if DEBUG
        if ApiClient.offline && UserDefaults.standard.bool(forKey: "demo_chat") { return false }
        #endif
        if case .loggedIn(let email) = app.session.state, email?.isEmpty == false { return verifyEmail }
        return true
    }

    var body: some View {
        Group {
            if !AssistantPilot.enabled || app.diary.activeChild == nil {
                Color.clear.onAppear { app.assistant = nil }
            } else if needsEmail {
                NavigationStack(path: $nav.path) {
                    LinkEmailFlow(fromChat: true, onVerified: { verifyEmail = false })
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { AssistantCloseButton() } }
                        .routes()
                }
            } else if let child = app.diary.activeChild {
                let scope = app.tokens.userId ?? "local"
                Group {
                    if accepted != scope {
                        AppColors.background.ignoresSafeArea()
                            .alert(L.s("assistant_privacy_title"), isPresented: .constant(true)) {
                                Button(L.s("auth_continue")) { accepted = scope }
                                Button(L.s("cancel"), role: .cancel) { app.assistant = nil }
                            } message: { Text(L.s("assistant_privacy_notice")) }
                    } else {
                        AssistantChatView(child: child, store: AssistantChatStore(database: app.db, owner: scope, child: child.id),
                                          entryProductId: entry.productId, verifyEmail: $verifyEmail)
                            .id("\(scope):\(child.id)")
                    }
                }
                .onAppear {
                    if !tracked {
                        Analytics.track(.assistantOpened(source: entry.source))
                        tracked = true
                    }
                }
            }
        }
        .environment(nav)
        .tint(AppColors.primary)
        .sheet(isPresented: Bindable(app.plus).presented) { PlusSheet() }
        .overlay { if app.networkAccess.blocked { NetworkBlockedView() } }
    }
}

private struct AssistantCloseButton: View {
    @Environment(AppContainer.self) private var app
    var body: some View {
        Button { app.assistant = nil } label: { Image("ic_close") }
            .accessibilityLabel(L.s("close"))
    }
}

private struct AssistantChatView: View {
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav
    let child: Child
    let store: AssistantChatStore
    let entryProductId: String?
    @Binding var verifyEmail: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var chat: AssistantConversation?
    @State private var entryProduct: Product?
    @State private var draft = ""
    @State private var history: [AssistantConversation] = []
    @State private var turns: [AssistantTurn] = []
    @State private var initialized = false
    @State private var sending = false
    @State private var limits = AssistantQuotaState()
    private var quota: AssistantQuota? { limits.quota }
    private var blocked: Bool { limits.blocked }
    @State private var requestTask: Task<Void, Never>?
    @State private var requestGeneration: UUID?
    @State private var showHistory = false
    @State private var sourceURL: URL?
    @State private var shareAnswer: SharedAssistantAnswer?
    @State private var showError = false
    @FocusState private var editing: Bool

    private var unfinished: AssistantTurn? {
        guard let last = turns.last, last.reply == nil, !last.stopped else { return nil }
        return last
    }

    private var canSend: Bool {
        initialized && !blocked && unfinished == nil && draft.utf16.count <= 1000
            && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        @Bindable var navigator = nav
        NavigationStack(path: $navigator.path) {
            conversation.routes()
        }
        .accessibilityHidden(showHistory)
        .overlay(alignment: .leading) {
            if showHistory {
                GeometryReader { geo in
                    Color.black.opacity(0.35).ignoresSafeArea().onTapGesture { showHistory = false }
                        .accessibilityHidden(true)
                    AssistantHistory(chats: history, newChat: {
                        chat = nil
                        turns = []
                        draft = ""
                        entryProduct = nil
                        showHistory = false
                    }, select: { item in
                        do {
                            let changed = chat?.id != item.id
                            try select(item)
                            if changed { Analytics.track(.assistantChatSelected) }
                        } catch { showError = true }
                        showHistory = false
                    }, delete: delete, close: { showHistory = false })
                    .frame(width: min(360, geo.size.width * 0.88))
                    .transition(reduceMotion ? .opacity : .move(edge: .leading))
                    .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { value in
                        if value.translation.width < -60 && abs(value.translation.height) < -value.translation.width {
                            showHistory = false
                        }
                    })
                }.transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: showHistory)
        .onDisappear {
            requestTask?.cancel()
            requestGeneration = nil
        }
    }

    private var waitingForPlus: Bool { blocked && quota?.tier == "free" && app.plus.entitled }
    private var limitVisible: Bool { blocked && !waitingForPlus }
    @State private var quotaGeneration: UUID?
    @State private var reportTurn: AssistantTurn?
    @State private var notice: String?
    @State private var reporting = false

    private var composer: some View {
        let active = sending || canSend
        return HStack(alignment: .bottom, spacing: 8) {
            TextField(L.s("assistant_placeholder"), text: $draft, axis: .vertical)
                .lineLimit(1...5).appText(.bodyLarge)
                .padding(.leading, 14).padding(.vertical, 12)
                .focused($editing)
                .accessibilityIdentifier("assistantComposer")
                .disabled(!initialized || sending || unfinished != nil || blocked)
                .onChange(of: draft) { _, value in
                    if value.utf16.count > 1000 {
                        let prefix = value.utf16.prefix(1000)
                        draft = String(prefix) ?? String(decoding: prefix.dropLast(), as: UTF16.self)
                    }
                }
            Button {
                if sending { stopRequest() } else { startTurn() }
            } label: {
                Image(sending ? "ic_assistant_stop" : "ic_assistant_send")
                    .frame(width: 22, height: 22)
                    .foregroundStyle(active ? AppColors.onPrimary : AppColors.inkMuted)
                    .frame(width: 48, height: 48)
                    .background(active ? AppColors.primary : AppColors.surfaceSoft, in: Circle())
            }
            .buttonStyle(AssistantActionStyle()).disabled(!active)
            .accessibilityLabel(L.s(sending ? "assistant_stop" : "assistant_send"))
        }
        .padding(6)
        .background(AppColors.surface, in: RoundedRectangle(cornerRadius: AppRadius.large))
    }

    private var limitCard: some View {
        AppCard(spacing: 8) {
            Text(L.s(quota?.tier == "free" ? "assistant_free_limit_title" : "assistant_limit_title")).appText(.titleLarge)
            if quota?.tier != "free", let date = limits.resetDate, date > Date() {
                Text(L.s("assistant_quota_reset", date.formatted(.dateTime.day().month().hour().minute().locale(UiLocale.locale)))).appText(.bodyMedium)
                    .foregroundStyle(AppColors.inkMuted)
            }
        }

    }

    // При смене диалога chat и turns меняются вместе. Прокручиваем ленту один раз.
    private struct ScrollTarget: Equatable {
        let chatID: String?
        let turnID: String?
        let answer: String?
        let limitVisible: Bool
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(turns.enumerated()), id: \.element.id) { index, turn in
                        message(turn, first: index == 0)
                    }
                    if limitVisible { limitCard }
                    Color.clear.frame(height: 1).id("assistantBottom")
                }
                .padding(.horizontal, screenPadding)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: ScrollTarget(chatID: chat?.id, turnID: turns.last?.id,
                                       answer: turns.last?.reply?.answer, limitVisible: limitVisible)) {
                proxy.scrollTo("assistantBottom", anchor: .bottom)
            }
        }
        .onChange(of: limitVisible && quota?.tier == "free", initial: true) {
            if limitVisible && quota?.tier == "free" { Analytics.track(.premiumFeatureLocked(feature: "assistant")) }
        }
        .task(id: scenePhase == .active ? app.plus.entitled : nil) { if scenePhase == .active { await refreshQuota() } }
        .task(id: blocked ? limits.resetDate : nil) {
            guard let reset = limits.resetDate, reset > Date(), blocked else { return }
            do { try await Task.sleep(for: .seconds(reset.timeIntervalSinceNow + 1)) } catch { return }
            await refreshQuota()
        }
        .onAppear {
            if let chat, let updated = try? store.messages(chat) { turns = updated }
        }
        .bottomAction {
            VStack(spacing: 8) {
                if waitingForPlus {
                    Button(L.s("assistant_check_paid_quota")) { Task { await refreshQuota() } }.appText(.labelLarge)
                }
                if blocked && quota?.tier == "free" && !app.plus.entitled {
                    AppButton(L.s("assistant_view_plus"), kind: .soft) { app.plus.show("assistant") }
                } else {
                    composer
                }
                Text(L.s("assistant_disclaimer")).appText(.caption).foregroundStyle(AppColors.inkMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, screenPadding).padding(.vertical, 8)
        }
        .appScreen()
        .navigationTitle(L.s("assistant_chat_title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    editing = false
                    showHistory = true
                    Analytics.track(.assistantHistoryOpened)
                } label: { Image("ic_menu") }
                .accessibilityLabel(L.s("assistant_history"))
                .disabled(!initialized || sending)
            }
            ToolbarItem(placement: .topBarTrailing) { AssistantCloseButton() }
        }
        .sheet(item: $sourceURL) { url in
            SafariView(url: url, closeStyle: .close)
                .ignoresSafeArea()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $shareAnswer) { value in
            ShareSheet(items: [value.text])
                .onAppear { Analytics.track(.assistantShareOpened) }
        }
        .alert(L.s("assistant_report_title"), isPresented: Binding(get: { reportTurn != nil },
            set: { if !$0 { reportTurn = nil } }), presenting: reportTurn) { turn in
            Button(L.s("assistant_report_send")) { Task { await report(turn) } }
            Button(L.s("cancel"), role: .cancel) {}
        } message: { _ in Text(L.s("assistant_report_notice")) }
        .overlay(alignment: .top) {
            if let notice {
                Text(L.s(notice)).appText(.bodySmall).padding(12)
                    .background(AppColors.surface, in: Capsule()).shadow(radius: 3)
                    .task(id: notice) {
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        self.notice = nil
                    }
            }
        }
        .alert(L.s("assistant_storage_error"), isPresented: $showError) {
            Button(L.s("cancel"), role: .cancel) {}
        }
        .task {
            guard !initialized else { return }
            do {
                history = try store.conversations()
                if let saved = history.first(where: { entryProductId == nil || $0.productId == entryProductId }) {
                    try select(saved)
                } else if let entryProductId, let product = app.catalog.catalog.productsById[entryProductId] {
                    entryProduct = product
                    draft = L.s("assistant_product_question", product.name)
                }
                initialized = true
            } catch { showError = true }
        }
    }

    private func message(_ turn: AssistantTurn, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            questionText(turn.question, first: first)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColors.primarySoft, in: RoundedRectangle(cornerRadius: AppRadius.large))
            .padding(.leading, 32)
            if let reply = turn.reply {
                VStack(alignment: .leading, spacing: 8) {
                    if let snapshot = reply.snapshot {
                        AssistantRecommendationView(turn: turn, snapshot: snapshot, child: child.id, owner: store.owner,
                            latest: turns.last(where: { $0.reply?.snapshot != nil })?.id == turn.id,
                            waiting: sending || unfinished != nil, blocked: blocked,
                            refresh: { ask(L.s("assistant_today_question")) })
                    } else if reply.kind == "today_recommendation" {
                        Text(L.s("assistant_recommendation_unavailable")).appText(.bodyMedium)
                    }
                    if !reply.answer.isEmpty {
                        AssistantAnswerText(reply: reply) { url in
                            sourceURL = url
                            Analytics.track(.assistantSourceOpened)
                        }
                        replyActions(turn, reply: reply)
                    }
                    if turn.id == turns.last?.id && !blocked && !sending && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ForEach(reply.followUps, id: \.self) { prompt in
                            Button {
                                if turns.last?.id == turn.id { ask(prompt) }
                            } label: {
                                Text(prompt).appText(.titleSmall).multilineTextAlignment(.leading)
                                    .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 44)
                                    .background(AppColors.surface, in: RoundedRectangle(cornerRadius: AppRadius.medium))
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            } else if turn.stopped {
                Text(L.s("assistant_stopped")).appText(.bodyMedium).foregroundStyle(AppColors.inkMuted)
            } else if sending, unfinished?.id == turn.id {
                AssistantThinkingText()
            } else if !blocked {
                Text(L.s(errorKey(turn.failure))).appText(.bodyMedium).foregroundStyle(AppColors.alert)
                AppButton(L.s("assistant_edit_question"), kind: .ghost, size: .medium, fill: false) {
                    editFailedQuestion(turn)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                let startsNewRequest = needsNewRequest(turn.failure)
                AppButton(L.s(startsNewRequest ? "assistant_send_again" : "assistant_retry"),
                          kind: .soft, size: .medium, fill: false) { retry(turn, newRequest: startsNewRequest) }
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    @ViewBuilder
    private func questionText(_ question: String, first: Bool) -> some View {
        if first, let id = chat?.productId, let name = chat?.productName,
           app.catalog.catalog.productsById[id] != nil,
           let target = URL(string: "firstspoon-product://open") {
            var text = AttributedString(question)
            if let range = text.range(of: name, options: .caseInsensitive) {
                let linked = { () -> AttributedString in
                    text[range].link = target
                    return text
                }()
                Text(linked).appText(.bodyLarge).textSelection(.enabled)
                    .environment(\.openURL, OpenURLAction { url in
                        guard url == target else { return .discarded }
                        openProduct(id)
                        return .handled
                    })
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    productLink(id, name: name)
                    Text(question).appText(.bodyLarge).textSelection(.enabled)
                }
            }
        } else {
            Text(question).appText(.bodyLarge).textSelection(.enabled)
        }
    }

    private func replyActions(_ turn: AssistantTurn, reply: AssistantReply) -> some View {
        let sources = reply.validSources
        let text = ([reply.displayAnswer] + sources.map { "\($0.title): \($0.url)" }).joined(separator: "\n\n")
        return HStack(spacing: 0) {
            replyButton("ic_assistant_copy", "assistant_copy") {
                UIPasteboard.general.string = text
                notice = "assistant_copied"
                Analytics.track(.assistantAnswerCopied)
            }
            replyButton(turn.feedback == true ? "ic_assistant_like_fill" : "ic_assistant_like", "assistant_like", selected: turn.feedback == true) {
                vote(turn, positive: true)
            }
            replyButton(turn.feedback == false ? "ic_assistant_dislike_fill" : "ic_assistant_dislike", "assistant_dislike", selected: turn.feedback == false) {
                vote(turn, positive: false)
            }
            replyButton("ic_assistant_share", "assistant_share") { shareAnswer = SharedAssistantAnswer(text: text) }
            #if !DEBUG
            replyButton("ic_warning_fill", "assistant_report_title") { reportTurn = turn }.disabled(reporting)
            #endif
            if let time = turn.repliedAt {
                Text(Date(timeIntervalSince1970: Double(time) / 1000).formatted(date: .omitted, time: .shortened))
                    .appText(.caption)
                    .foregroundStyle(AppColors.inkMuted)
            }
        }
    }

    private func replyButton(_ icon: String, _ label: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(icon).frame(width: 20, height: 20)
                .foregroundStyle(AppColors.inkMuted)
                .frame(width: 36, height: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(AssistantActionStyle())
        .accessibilityLabel(Text(L.s(label)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func report(_ turn: AssistantTurn) async {
        struct Report: Encodable { let requestId: String; let answer: String }
        struct Receipt: Decodable { let accepted: Bool }
        guard !reporting, currentScope, let answer = turn.reply?.answer, !answer.isEmpty else { return }
        reporting = true
        defer { reporting = false }
        let result = await app.api.call("POST", "assistant/report",
            body: Report(requestId: turn.requestId, answer: String(answer.prefix(2400))), authorized: true,
            as: Receipt.self, encoder: JSONEncoder(), expectedOwner: store.owner)
        guard currentScope else { return }
        if case .success(let receipt) = result, receipt.accepted { notice = "assistant_report_sent" }
        else { notice = "assistant_report_failed" }
    }

    private func vote(_ turn: AssistantTurn, positive: Bool) {
        guard currentScope, let chat else { return }
        do {
            if try store.toggleFeedback(turn, positive: positive) {
                turns = try store.messages(chat)
                Analytics.track(.assistantFeedbackTapped(vote: positive ? .like : .dislike))
            }
        } catch { showError = true }
    }

    @ViewBuilder
    private func productLink(_ id: String, name: String) -> some View {
        if app.catalog.catalog.productsById[id] != nil {
            Button(name) { openProduct(id) }
            .appText(.titleSmall)
            .buttonStyle(.bordered)
            .tint(AppColors.primary)
        } else {
            Text(name).appText(.titleSmall).foregroundStyle(AppColors.inkMuted)
        }
    }

    private func openProduct(_ id: String) {
        nav.open(.product(id))
    }

    private func select(_ value: AssistantConversation) throws {
        turns = try store.messages(value)
        chat = value
        entryProduct = nil
        draft = ""
    }

    private func delete(_ value: AssistantConversation) {
        do {
            try store.delete(value)
            Analytics.track(.assistantChatDeleted)
            history = try store.conversations()
            if chat?.id == value.id { chat = nil; turns = []; draft = "" }
        } catch { showHistory = false; showError = true }
    }

    private var currentScope: Bool { (app.tokens.userId ?? "local") == store.owner && app.diary.activeChild?.id == child.id }

    private func ask(_ prompt: String) {
        guard initialized, !sending, !blocked, unfinished == nil, draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        draft = prompt
        startTurn()
    }

    private func refreshQuota() async {
        guard currentScope, !Task.isCancelled else { return }
        let generation = UUID()
        quotaGeneration = generation
        for delay in [0, 1, 2, 4] {
            if delay > 0 {
                guard waitingForPlus else { break }
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
            for attempt in 0...1 {
                guard currentScope, !Task.isCancelled, quotaGeneration == generation else { return }
                let result = await app.api.call("GET", "assistant/quota", authorized: true, as: AssistantQuota.self, expectedOwner: store.owner)
                guard currentScope, !Task.isCancelled, quotaGeneration == generation else { return }
                if case .success(let value) = result {
                    limits.refresh(value)
                } else if result.error?.code == "ASSISTANT_EMAIL_REQUIRED" {
                    verifyEmail = true
                    return
                } else if attempt == 0 && result.error?.isNetwork == true { continue }
                break
            }
        }
    }

    private func startTurn() {
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sending, !blocked, unfinished == nil, currentScope, !question.isEmpty, question.utf16.count <= 1000 else { return }
        let value = chat ?? AssistantConversation(id: UUID().uuidString, productId: entryProduct?.id,
            productName: entryProduct?.name, title: entryProduct?.name ?? String(question.prefix(80)))
        let id = UUID().uuidString
        let turn = AssistantTurn(id: id, requestId: id, question: question,
                                 context: AssistantContext(app: app, child: child, productId: value.productId),
                                 reply: nil, failure: nil)
        do {
            let createsChat = chat == nil
            try store.append(turn, to: value, create: createsChat)
            if createsChat { Analytics.track(.assistantChatCreated) }
            try select(value)
            history = try store.conversations()
            Analytics.track(.assistantMessageSent)
            app.plus.trackUse("assistant")
            request(turn, in: value)
        } catch { showError = true }
    }

    private func failureReason(_ error: ApiError) -> AnalyticsEvent.AssistantFailure {
        switch error.status {
        case nil: .network
        case 401, 403, 410: .auth
        case 429: .quota
        case let status? where status >= 500: .server
        default: .other
        }
    }

    /// Завершаем старую попытку локально. Отправка отредактированного текста
    /// только по кнопке, с новым requestId и актуальным контекстом ребёнка.
    private func editFailedQuestion(_ turn: AssistantTurn) {
        guard let chat, unfinished?.id == turn.id, !sending, !blocked, currentScope else { return }
        do {
            guard try store.stop(turn) else { return }
            turns = try store.messages(chat)
            draft = turn.question
            editing = true
        } catch { showError = true }
    }

    private func retry(_ turn: AssistantTurn, newRequest: Bool) {
        guard let chat, unfinished?.id == turn.id, !sending, !blocked, currentScope else { return }
        let retry = AssistantTurn(id: turn.id, requestId: newRequest ? UUID().uuidString : turn.requestId, question: turn.question,
                                  context: turn.context, reply: nil, failure: nil)
        do {
            guard try store.finish(retry, reply: nil, failure: nil) else { return }
            Analytics.track(.assistantRetried)
            request(retry, in: chat)
        } catch { showError = true }
    }

    private func request(_ turn: AssistantTurn, in value: AssistantConversation) {
        sending = true
        editing = false
        let previous = turns.filter { $0.reply != nil }.suffix(3).compactMap { item -> [AssistantMessage]? in
            guard let reply = item.reply, !reply.answer.isEmpty else { return nil }
            return [AssistantMessage(role: "user", text: item.question), AssistantMessage(role: "assistant", text: reply.answer)]
        }.flatMap { $0 }
        let body = AssistantRequest(requestId: turn.requestId, question: turn.question, history: previous,
                                    locale: turn.context.locale, ageMonths: turn.context.ageMonths, product: turn.context.product)
        let generation = UUID()
        requestGeneration = generation
        requestTask = Task {
            defer {
                if requestGeneration == generation {
                    requestGeneration = nil
                    requestTask = nil
                    sending = false
                }
            }
            guard currentScope else { return }
            let result = await AssistantPilot.reply(api: app.api, request: body, owner: store.owner)
            guard !Task.isCancelled, currentScope, requestGeneration == generation else { return }
            do {
                switch result {
                case .success(let response):
                    var reply = response
                    // Recommendations are generated locally, never trusted from a remote snapshot.
                    reply.snapshot = nil
                    if response.kind == "client_action", response.action == "today_recommendation" {
                        reply = AssistantReply(kind: "today_recommendation", answer: "", sources: [],
                            snapshot: app.recommendations.result.map { result in
                                AssistantSnapshot(day: .today(), current: result.recommendation, tomorrow: app.recommendations.tomorrow)
                            })
                    }
                    if try store.finish(turn, reply: reply, failure: nil) { Analytics.track(.assistantReplyReceived) }
                case .failure(let error):
                    Analytics.track(.assistantRequestFailed(reason: failureReason(error)))
                    let code = error.code ?? (error.isNetwork ? "NETWORK" : "HTTP_\(error.status ?? 0)")
                    if code == "ASSISTANT_EMAIL_REQUIRED" { verifyEmail = true }
                    if code == "ASSISTANT_TOKEN_LIMIT", try store.discardRejected(turn) {
                        limits.reject(remaining: error.remainingTokens, resetAt: error.resetAt)
                        draft = turn.question
                    } else {
                        try store.finish(turn, reply: nil, failure: code)
                    }
                }
                if currentScope {
                    turns = try store.messages(value)
                    history = try store.conversations()
                    sending = false
                    if result.error == nil || blocked { await refreshQuota() }
                }
            } catch { showError = true }
        }
    }

    private func stopRequest() {
        guard let chat, let turn = unfinished, requestTask != nil, currentScope else { return }
        do {
            guard try store.stop(turn) else { return }
            requestTask?.cancel()
            requestTask = nil
            requestGeneration = nil
            sending = false
            turns = try store.messages(chat)
            Analytics.track(.assistantRequestStopped)
        } catch { showError = true }
    }

    private func needsNewRequest(_ code: String?) -> Bool {
        code == "ASSISTANT_REQUEST_COMPLETED" || code == "ASSISTANT_REQUEST_UNCERTAIN"
    }

    private func errorKey(_ code: String?) -> String {
        switch code {
        case "NETWORK": return "assistant_network"
        case "AUTHORIZATION_REQUIRED", "ASSISTANT_EMAIL_REQUIRED", "PILOT_ACCESS_REQUIRED", "HTTP_401", "HTTP_403": return "assistant_access"
        case "ASSISTANT_TOKEN_LIMIT", "ASSISTANT_SERVICE_LIMIT", "ASSISTANT_RATE_LIMIT", "ASSISTANT_LIMIT", "HTTP_429": return "assistant_limit"
        case "ASSISTANT_REQUEST_IN_PROGRESS": return "assistant_pending"
        case "ASSISTANT_REQUEST_COMPLETED", "ASSISTANT_REQUEST_UNCERTAIN", nil: return "assistant_interrupted"
        default: return "assistant_error"
        }
    }
}

private struct AssistantThinkingText: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let period = 1.8
            let progress = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
            let start = -0.5 + 1.5 * progress
            let colors = reduceMotion ? [AppColors.inkMuted, AppColors.inkMuted] : [AppColors.inkMuted, AppColors.primary, AppColors.inkMuted]
            Text(L.s("assistant_pending"))
                .appText(.bodyMedium)
                .foregroundStyle(LinearGradient(colors: colors,
                                                startPoint: UnitPoint(x: start, y: 0.5),
                                                endPoint: UnitPoint(x: start + 0.5, y: 0.5)))
                .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

private struct SharedAssistantAnswer: Identifiable {
    let id = UUID()
    let text: String
}

private struct AssistantActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
    }
}
