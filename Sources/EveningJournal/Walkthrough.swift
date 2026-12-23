import SwiftUI

/// A control the walkthrough can point at.
enum WalkthroughTarget { case date, numbers, answer, voice, footer }

struct WalkthroughStep {
    var target: WalkthroughTarget?
    var title: String
    var text: String

    static let all = [
        WalkthroughStep(title: "Welcome to Evening Journal",
            text: "It asks you three questions a night, with a short follow-up or two. Your answers become the entry. There's nothing else to write, and any question can be skipped."),
        WalkthroughStep(target: .answer, title: "Answer in your own words",
            text: "Type as much or as little as you like. Some questions also have choices to click. One word is a perfectly good answer."),
        WalkthroughStep(target: .voice, title: "Or just talk",
            text: "Click Dictate, speak, and click Stop dictating when you're done. The first time, your Mac asks for permission, so choose Allow. Read aloud speaks the question to you."),
        WalkthroughStep(target: .footer, title: "Don't like the question?",
            text: "Different question swaps it for another. Skip moves on. Once you've answered, the same button says Next."),
        WalkthroughStep(target: .numbers, title: "Change your mind",
            text: "Click a number to go back to any of tonight's questions and edit your answer."),
        WalkthroughStep(target: .date, title: "Look back",
            text: "The arrows step through earlier entries. Click the date to see them all in a list."),
        WalkthroughStep(title: "Everything saves by itself",
            text: "You can close the window at any time and pick up where you left off. Each day is an ordinary text file in your journal folder. File > Open Journal Folder shows you where.\n\nTo see this again, edit your questions, change the voice or send feedback, open the Evening Journal menu at the top left of your screen."),
    ]
}

struct WalkthroughAnchors: PreferenceKey {
    static let defaultValue: [WalkthroughTarget: Anchor<CGRect>] = [:]
    static func reduce(value: inout [WalkthroughTarget: Anchor<CGRect>], nextValue: () -> [WalkthroughTarget: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func walkthroughTarget(_ target: WalkthroughTarget) -> some View {
        anchorPreference(key: WalkthroughAnchors.self, value: .bounds) { [target: $0] }
    }
}

/// Dims the window apart from one control, with a card beside it.
struct WalkthroughOverlay: View {
    @ObservedObject var interview: Interview
    let step: Int
    let anchors: [WalkthroughTarget: Anchor<CGRect>]

    private let cardWidth: CGFloat = 360

    var body: some View {
        GeometryReader { window in
            let size = window.size
            let spot = WalkthroughStep.all[step].target.flatMap { anchors[$0] }.map { window[$0].insetBy(dx: -8, dy: -8) }
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: size))
                    if let spot { path.addRoundedRect(in: spot, cornerSize: CGSize(width: 10, height: 10)) }
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                .contentShape(Rectangle())
                .onTapGesture {}
                .accessibilityHidden(true)

                if let spot {
                    let below = spot.midY < size.height / 2
                    card
                        .padding(.leading, min(max(spot.midX - cardWidth / 2, 20), max(size.width - cardWidth - 20, 20)))
                        .padding(below ? .top : .bottom, below ? spot.maxY + 12 : size.height - spot.minY + 12)
                        .frame(width: size.width, height: size.height, alignment: below ? .topLeading : .bottomLeading)
                } else {
                    card.frame(width: size.width, height: size.height)
                }
            }
        }
    }

    private var card: some View {
        let current = WalkthroughStep.all[step]
        let isLast = step == WalkthroughStep.all.count - 1
        return VStack(alignment: .leading, spacing: 10) {
            Text(current.title).font(.system(size: 20, design: .serif)).accessibilityAddTraits(.isHeader)
            Text(current.text).font(.system(size: 14)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("\(step + 1) of \(WalkthroughStep.all.count)").font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                if !isLast { Button("Skip tour") { interview.endWalkthrough() }.keyboardShortcut(.cancelAction) }
                if step > 0 { Button("Back") { interview.walkthroughStep = step - 1 } }
                Button(isLast ? "Start" : "Next") {
                    if isLast { interview.endWalkthrough() } else { interview.walkthroughStep = step + 1 }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 6)
        }
        .padding(18)
        .frame(width: cardWidth)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .windowBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.3)))
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
    }
}
