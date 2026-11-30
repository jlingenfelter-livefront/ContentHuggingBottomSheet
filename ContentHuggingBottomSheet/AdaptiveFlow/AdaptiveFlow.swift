//
//  AdaptiveFlow.swift
//  ContentHuggingBottomSheet
//
//  Created by Jo Lingenfelter on 11/9/26.
//

import SwiftUI

// MARK: - FlowNavigator

/// Describes one step's position in the flow and lets the caller move through it
/// without knowing the step order.
struct FlowNavigator<Step: Hashable> {
    let step: Step
    let index: Int
    let count: Int
    let next: Step?
    let previous: Step?

    fileprivate let move: (Step) -> Void
    fileprivate let finish: () -> Void

    var isFirst: Bool { previous == nil }
    var isLast: Bool { next == nil }

    /// Moves to the next step, or calls the flow's `onFinish` on the last step.
    func advance() {
        if let next {
            move(next)
        } else {
            finish()
        }
    }

    /// Moves to the previous step. Does nothing on the first step.
    func back() {
        if let previous {
            move(previous)
        }
    }

    /// Jumps directly to a step, e.g. "edit" links on a review step.
    func go(to step: Step) {
        move(step)
    }
}

// MARK: - AdaptiveFlow

struct AdaptiveFlow<Step: Hashable, StepContent: View, FooterContent: View, Toolbar: ToolbarContent>: View {
    typealias Navigator = FlowNavigator<Step>

    private let steps: [Step]
    @Binding private var currentStep: Step
    private let animation: Animation?
    private let onFinish: () -> Void
    private let content: (Navigator) -> StepContent
    private let footer: (Navigator) -> FooterContent
    private let toolbar: (Navigator) -> Toolbar

    init(
        steps: some Sequence<Step>,
        currentStep: Binding<Step>,
        animation: Animation? = .snappy,
        onFinish: @escaping () -> Void = {},
        @ViewBuilder content: @escaping (Navigator) -> StepContent,
        @ViewBuilder footer: @escaping (Navigator) -> FooterContent,
        @ToolbarContentBuilder toolbar: @escaping (Navigator) -> Toolbar
    ) {
        let steps = Array(steps)
        assert(!steps.isEmpty, "AdaptiveFlow requires at least one step")
        assert(Set(steps).count == steps.count, "AdaptiveFlow steps must be unique")

        self.steps = steps
        self._currentStep = currentStep
        self.animation = animation
        self.onFinish = onFinish
        self.content = content
        self.footer = footer
        self.toolbar = toolbar
    }

    init(
        steps: some Sequence<Step>,
        currentStep: Binding<Step>,
        animation: Animation? = .snappy,
        onFinish: @escaping () -> Void = {},
        @ViewBuilder content: @escaping (Navigator) -> StepContent,
        @ToolbarContentBuilder toolbar: @escaping (Navigator) -> Toolbar
    ) where FooterContent == EmptyView {
        self.init(
            steps: steps,
            currentStep: currentStep,
            animation: animation,
            onFinish: onFinish,
            content: content,
            footer: { _ in EmptyView() },
            toolbar: toolbar
        )
    }

    private var currentIndex: Int {
        guard let index = steps.firstIndex(of: currentStep) else {
            assertionFailure("currentStep \(currentStep) is not in steps")
            return 0
        }
        return index
    }

    private func navigator(for step: Step) -> Navigator {
        let index = steps.firstIndex(of: step) ?? 0
        let binding = $currentStep

        return Navigator(
            step: step,
            index: index,
            count: steps.count,
            next: index + 1 < steps.count ? steps[index + 1] : nil,
            previous: index > 0 ? steps[index - 1] : nil,
            move: { binding.wrappedValue = $0 },
            finish: onFinish
        )
    }

    var body: some View {
        NavigationStack {
            AdaptiveSheet(animation: animation) {
                StepSlideLayout(activeIndex: currentIndex) {
                    ForEach(steps, id: \.self) { step in
                        content(navigator(for: step))
                    }
                }
            } footer: {
                StepSlideLayout(activeIndex: currentIndex) {
                    ForEach(steps, id: \.self) { step in
                        footer(navigator(for: step))
                    }
                }
            }
            .animation(animation, value: currentStep)
            .toolbar {
                toolbar(navigator(for: currentStep))
            }
        }
    }
}

// MARK: - StepSlideLayout

private struct StepSlideLayout: Layout {
    let activeIndex: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.indices.contains(activeIndex) else { return .zero }
        let size = subviews[activeIndex].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, subview) in subviews.enumerated() {
            let x = bounds.minX + CGFloat(index - activeIndex) * bounds.width
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: nil)
            )
        }
    }
}

// MARK: - Preview

enum TestStep: String, Hashable, CaseIterable {
    case one
    case two
    case three

    var color: Color {
        switch self {
        case .one: .blue
        case .two: .red
        case .three: .yellow
        }
    }

    var textContent: String {
        switch self {
        case .one:
            "The first view in the stack"
        case .two:
            "This is the second view in the stack. It has a red background."
        case .three:
            "This is the third view in the stack. It should dismiss when you press next."
        }
    }

    var contentHeight: CGFloat {
        switch self {
        case .one: 200
        case .two: 600
        case .three: 300
        }
    }

    var footerHeight: CGFloat {
        switch self {
        case .one: 75
        case .two: 120
        case .three: 48
        }
    }
}

#Preview {
    @Previewable @State var currentStep = TestStep.one
    @Previewable @State var isPresentingSheet = true

    Button("Set Up Notifications") {
        isPresentingSheet = true
    }
    .sheet(isPresented: $isPresentingSheet, onDismiss: { currentStep = .one }) {
        AdaptiveFlow(
            steps: TestStep.allCases,
            currentStep: $currentStep,
            onFinish: { isPresentingSheet = false }
        ) { nav in
            Text(nav.step.textContent)
                .scenePadding(.horizontal)
                .frame(height: nav.step.contentHeight)
                .navigationTitle(currentStep.rawValue)
        } footer: { nav in
            Group {
                if nav.isLast {
                    VStack {
                        Button("Press me!") {}
                        Button("Done") { nav.advance() }
                    }
                } else {
                    Button("Next") { nav.advance() }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(.top)
            .frame(maxWidth: .infinity)
            .scenePadding(.horizontal)
        } toolbar: { nav in
            ToolbarItem(placement: .cancellationAction) {
                if nav.isFirst {
                    Button("Close", systemImage: "xmark") {
                        isPresentingSheet = false
                    }
                } else {
                    Button("Back", systemImage: "chevron.backward") {
                        nav.back()
                    }
                }
            }
        }
        .background(Color.yellow)
    }
}
