import SwiftUI
import FirstSpoonCore

struct AssistantHistory: View {
    let chats: [AssistantConversation]
    let newChat: () -> Void
    let select: (AssistantConversation) -> Void
    let delete: (AssistantConversation) -> Void
    let close: () -> Void
    @State private var deleting: AssistantConversation?

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(L.s("assistant_history")).font(AppFont.titleLarge)
                Spacer()
                Button(action: close) {
                    Image("ic_close").frame(width: 44, height: 44).background(AppColors.surface, in: Circle())
                }.accessibilityLabel(L.s("assistant_close_history"))
            }.padding(.horizontal, screenPadding)
            ScrollView {
                LazyVStack(spacing: 10) {
                    AppButton(L.s("assistant_new_chat"), kind: .soft, action: newChat)
                    ForEach(chats) { chat in
                        AppCard(padding: EdgeInsets()) {
                            HStack(spacing: 4) {
                                Button { select(chat) } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(chat.title).font(AppFont.titleSmall).lineLimit(2)
                                        TimelineView(.periodic(from: .now, by: 15)) { context in
                                            Text(timestamp(chat.updatedAt, now: context.date))
                                                .font(AppFont.bodySmall).foregroundStyle(AppColors.inkMuted)
                                        }
                                    }
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.leading, 16).padding(.vertical, 10).contentShape(Rectangle())
                                }
                                Button { deleting = chat } label: {
                                    Image("ic_trash").resizable().scaledToFit().frame(width: 20, height: 20)
                                        .foregroundStyle(AppColors.inkMuted).frame(width: 44, height: 44).contentShape(Rectangle())
                                }.padding(.trailing, 8).accessibilityLabel(L.s("delete"))
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(.horizontal, screenPadding).padding(.bottom, 16)
            }
        }
        .padding(.top, 8).foregroundStyle(AppColors.ink)
        .background(AppColors.background.ignoresSafeArea())
        .accessibilityAction(.escape, close)
        .alert(L.s("assistant_delete_chat"), isPresented: Binding(get: { deleting != nil },
            set: { if !$0 { deleting = nil } }), presenting: deleting) { chat in
            Button(L.s("delete"), role: .destructive) { delete(chat) }
            Button(L.s("cancel"), role: .cancel) {}
        }
    }

    private func timestamp(_ date: Date, now: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) {
            let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
            if minutes == 0 { return L.s("assistant_history_just_now") }
            if minutes < 60 { return L.s("assistant_history_minutes_ago", minutes) }
            return time
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) { return L.s("assistant_history_yesterday", time) }
        let sameYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
        let style = Date.FormatStyle().day().month(.wide).locale(UiLocale.locale)
        return L.s("assistant_history_date_time", date.formatted(sameYear ? style : style.year()), time)
    }
}
