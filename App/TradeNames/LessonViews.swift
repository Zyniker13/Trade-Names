import SwiftUI
import TradeNamesTable

/// What the lesson says now, over the button at the bottom. Outside the lesson it is not there.
struct LessonCard: View {
    let session: TableSession

    var body: some View {
        if let text = session.lessonText {
            VStack(alignment: .leading, spacing: 10) {
                Text(text)
                    .font(.callout)
                    .foregroundStyle(Palette.labelText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("lesson.text")
                if session.lessonStep == .secret {
                    Button("Go On") { session.readLessonCard() }
                        .buttonStyle(.secondary)
                        .foregroundStyle(Palette.ink)
                        .accessibilityIdentifier("lesson.next")
                }
            }
            .padding(14)
            .background(Palette.label, in: .rect(cornerRadius: 6))
            // The card must leave room to see what it talks about.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .onChange(of: text) { _, new in AccessibilityNotification.Announcement(new).post() }
        }
    }
}

extension EnvironmentValues {
    private struct LessonTargetKey: EnvironmentKey { static let defaultValue: Lesson.Target? = nil }

    /// The one control that the lesson asks for now.
    var lessonTarget: Lesson.Target? {
        get { self[LessonTargetKey.self] }
        set { self[LessonTargetKey.self] = newValue }
    }
}

extension View {
    /// Marks a control that the lesson can point at, and lets the screen scroll to it.
    func lessonTarget(_ target: Lesson.Target) -> some View {
        modifier(LessonPointer(target: target)).id(target)
    }
}

private struct LessonPointer: ViewModifier {
    @Environment(\.lessonTarget) private var wanted
    let target: Lesson.Target

    func body(content: Content) -> some View {
        content.overlay {
            if wanted == target {
                Rectangle().strokeBorder(Palette.ink, style: StrokeStyle(lineWidth: 3, dash: [7, 4]))
                    .padding(-5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
