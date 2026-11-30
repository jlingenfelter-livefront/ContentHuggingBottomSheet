//
//  AdaptiveFlow.swift
//  ContentHuggingBottomSheet
//
//  Created by Jo Lingenfelter on 11/9/26.
//

import SwiftUI

/// A multistep sheet that resizes to fit each step.
///
/// Change `step` directly, not inside `withAnimation`. The flow uses `animation` for
/// both the step transition and the resize, so they stay in sync.
///
/// The flow sits in a `NavigationStack`, so each step can set its own title and
/// toolbar. Step content blurs between steps, while the footer updates in place.
///
/// - Important: Don't set `presentationDetents(_:)` on the content.
struct AdaptiveFlow<Step: Hashable, StepContent: View, FooterContent: View, Toolbar: ToolbarContent>: View {
    let steps: [Step]
    let currentStep: Step
    let animation: Animation?

    @ContentBuilder
    let content: (Step) -> StepContent

    @ContentBuilder
    let footer: (Step) -> FooterContent

    @ToolbarContentBuilder
    let toolbar: (Step) -> Toolbar

    private var currentIndex: Int {
        steps.firstIndex(of: currentStep) ?? 0
    }

    init(
        steps: [Step],
        currentStep: Step,
        animation: Animation? = .snappy,
        @ContentBuilder content: @escaping (Step) -> StepContent,
        @ContentBuilder footer: @escaping (Step) -> FooterContent,
        @ToolbarContentBuilder toolbar: @escaping(Step) -> Toolbar
    ) {
        self.steps = steps
        self.currentStep = currentStep
        self.animation = animation
        self.content = content
        self.footer = footer
        self.toolbar = toolbar
    }

    init(
        steps: [Step],
        currentStep: Step,
        animation: Animation? = .snappy,
        @ContentBuilder content: @escaping (Step) -> StepContent,
        @ToolbarContentBuilder toolbar: @escaping(Step) -> Toolbar
    ) where FooterContent == EmptyView {
        self.steps = steps
        self.currentStep = currentStep
        self.animation = animation
        self.content = content
        self.footer = { _ in EmptyView() }
        self.toolbar = toolbar
    }

    var body: some View {
        NavigationStack {
            AdaptiveSheet(animation: animation) {
                StepSlideLayout(activeIndex: currentIndex) {
                    ForEach(steps, id: \.self) { step in
                        content(step)
                    }
                }
            } footer: {
                StepSlideLayout(activeIndex: currentIndex) {
                    ForEach(steps, id: \.self) { step in
                        footer(step)
                    }
                }
            }
            .animation(animation, value: currentStep)
            .toolbar {
                toolbar(currentStep)
            }
        }
    }
}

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

enum TestStep: String, Hashable, CaseIterable {
    case one
    case two
    case three

    var color: Color {
        switch self {
        case .one:
                .blue
        case .two:
                .red
        case .three:
                .yellow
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
        case .one:
            200
        case .two:
            600
        case .three:
            300
        }
    }

    var footerHeight: CGFloat {
        switch self {
        case .one:
            75
        case .two:
            120
        case .three:
            48
        }
    }
}

#Preview {
    @Previewable @State var currentStep = TestStep.one
    @Previewable @State var isPresentingSheet = true


    Button("Set Up Notifications") {
        isPresentingSheet = true
    }
    .sheet(isPresented: $isPresentingSheet) {
        AdaptiveFlow(
            steps: TestStep.allCases,
            currentStep: currentStep,
            content: { step in
                ZStack {
                    Text(step.textContent)
                        .scenePadding(.horizontal)
                }
                .frame(height: step.contentHeight)
                .navigationTitle(currentStep.rawValue)
            }, footer: { step in
                Button("Next") {
                    switch step {
                    case .one:
                        currentStep = .two
                    case .two:
                        currentStep = .three
                    case .three:
                        isPresentingSheet = false
                        currentStep = .one
                    }
                }
                .padding(.top)
                .frame(maxWidth: .infinity)
                .buttonStyle(.borderedProminent)
                .scenePadding(.horizontal)
            },
            toolbar: { step in
                ToolbarItem(placement: .cancellationAction) {
                    if currentStep != .one {
                        Button("Back", systemImage: "chevron.backward") {

                        }
                    }
                }
            }
        )
        .background(Color.yellow)
    }
}
