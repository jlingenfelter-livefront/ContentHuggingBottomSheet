import SwiftUI

// MARK: - FlowNavigator

/// One step's position in an ``AdaptiveFlow``, plus actions for moving through the flow.
///
/// `AdaptiveFlow` creates a navigator for each step and passes it to the `content`,
/// `footer`, and `toolbar` closures. Use it instead of hard-coding step order at the
/// call site, so reordering or filtering steps doesn't require changing navigation code:
///
/// ```swift
/// Button(nav.isLast ? "Done" : "Next") {
///     nav.advance()
/// }
/// ```
///
/// A navigator describes the step it was created for, which is not always the current
/// step. The flow renders content and footers for every step at once, so each one
/// receives its own step's navigator. The toolbar receives the current step's navigator.
struct FlowNavigator<Step: Hashable> {
    /// The step this navigator describes.
    let step: Step

    /// The zero-based position of ``step`` in the flow.
    let index: Int

    /// The total number of steps in the flow.
    let count: Int

    /// The step after ``step``, or `nil` if ``step`` is the last step.
    let next: Step?

    /// The step before ``step``, or `nil` if ``step`` is the first step.
    let previous: Step?

    fileprivate let move: (Step) -> Void
    fileprivate let finish: () -> Void

    /// Whether ``step`` is the first step in the flow.
    var isFirst: Bool { previous == nil }

    /// Whether ``step`` is the last step in the flow.
    var isLast: Bool { next == nil }

    /// Moves to the step after ``step``.
    ///
    /// On the last step, calls the flow's `onFinish` closure instead.
    func advance() {
        if let next {
            move(next)
        } else {
            finish()
        }
    }

    /// Moves to the step before ``step``.
    ///
    /// On the first step, does nothing. To leave the flow from the first step, handle
    /// that at the call site, for example by checking ``isFirst`` and dismissing.
    func back() {
        if let previous {
            move(previous)
        }
    }

    /// Moves directly to `step`, skipping any steps in between.
    ///
    /// Use this for non-linear navigation, such as an "Edit" link on a review step
    /// that returns to an earlier step. `step` should be one of the flow's steps;
    /// passing any other value triggers an assertion in debug builds.
    ///
    /// - Parameter step: The step to make current.
    func go(to step: Step) {
        move(step)
    }
}

// MARK: - AdaptiveFlow

/// A multi-step flow inside an ``AdaptiveSheet`` that slides between steps and resizes
/// to fit the current step's content.
///
/// The flow owns step order and navigation. The caller owns the current step (through
/// a binding) and decides what happens when the flow finishes:
///
/// ```swift
/// AdaptiveFlow(
///     steps: OnboardingStep.allCases,
///     currentStep: $step,
///     onFinish: { isPresented = false }
/// ) { nav in
///     OnboardingStepView(step: nav.step)
/// } footer: { nav in
///     Button(nav.isLast ? "Done" : "Next") { nav.advance() }
/// } toolbar: { nav in
///     ToolbarItem(placement: .cancellationAction) {
///         if !nav.isFirst {
///             Button("Back") { nav.back() }
///         }
///     }
/// }
/// ```
///
/// ## Step requirements
///
/// Steps must be unique, because the flow uses each step as its own identity in a
/// `ForEach`. `currentStep` must be one of `steps`. Both are checked with assertions
/// in debug builds. In release builds, an unknown `currentStep` shows the first step.
///
/// ## Rendering
///
/// Content and footers for all steps are rendered at the same time and laid out side
/// by side, with only the current step's position in view. The flow sizes itself to
/// the current step, so steps with different heights animate between sizes. Because
/// every step is in the view hierarchy, a step's `onAppear` runs when the flow
/// appears, not when the step becomes current.
struct AdaptiveFlow<Step: Hashable, StepContent: View, FooterContent: View, Toolbar: ToolbarContent>: View {
    /// The navigator type passed to the `content`, `footer`, and `toolbar` closures.
    typealias Navigator = FlowNavigator<Step>

    private let steps: [Step]
    @Binding private var currentStep: Step
    private let animation: Animation?
    private let onFinish: () -> Void
    private let content: (Navigator) -> StepContent
    private let footer: (Navigator) -> FooterContent
    private let toolbar: (Navigator) -> Toolbar

    /// Creates a flow with content, a footer, and toolbar items for each step.
    ///
    /// - Parameters:
    ///   - steps: The steps in display order. Must contain at least one step, and
    ///     each step must be unique. Any sequence works, for example `allCases` or
    ///     a filtered array.
    ///   - currentStep: A binding to the step that's currently shown. Navigator
    ///     actions write to this binding.
    ///   - animation: The animation used when the current step changes. Pass `nil`
    ///     to switch steps without animating.
    ///   - onFinish: Called when ``FlowNavigator/advance()`` is called on the last
    ///     step. Typically dismisses the flow.
    ///   - content: The main content for a step.
    ///   - footer: The footer for a step, usually its primary actions.
    ///   - toolbar: Toolbar items for the current step.
    init(
        steps: [Step],
        currentStep: Binding<Step>,
        animation: Animation? = .snappy,
        onFinish: @escaping () -> Void = {},
        @ViewBuilder content: @escaping (Navigator) -> StepContent,
        @ViewBuilder footer: @escaping (Navigator) -> FooterContent,
        @ToolbarContentBuilder toolbar: @escaping (Navigator) -> Toolbar
    ) {
        self.steps = steps
        self._currentStep = currentStep
        self.animation = animation
        self.onFinish = onFinish
        self.content = content
        self.footer = footer
        self.toolbar = toolbar
    }

    /// Creates a flow with content and toolbar items for each step, and no footer.
    ///
    /// - Parameters:
    ///   - steps: The steps in display order. Must contain at least one step, and
    ///     each step must be unique.
    ///   - currentStep: A binding to the step that's currently shown. Navigator
    ///     actions write to this binding.
    ///   - animation: The animation used when the current step changes. Pass `nil`
    ///     to switch steps without animating.
    ///   - onFinish: Called when ``FlowNavigator/advance()`` is called on the last
    ///     step.
    ///   - content: The main content for a step.
    ///   - toolbar: Toolbar items for the current step.
    init(
        steps: [Step],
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

    /// The index of `currentStep` in `steps`, falling back to the first step if
    /// `currentStep` isn't found.
    private var currentIndex: Int {
        guard let index = steps.firstIndex(of: currentStep) else {
            assertionFailure("currentStep \(currentStep) is not in steps")
            return 0
        }
        return index
    }

    /// Builds the navigator for `step`. Actions write through the binding, so they
    /// work from any step's closures, not just the current step's.
    private func navigator(for step: Step) -> Navigator {
        let index = steps.firstIndex(of: step) ?? 0
        let binding = $currentStep
        let steps = steps

        return Navigator(
            step: step,
            index: index,
            count: steps.count,
            next: index + 1 < steps.count ? steps[index + 1] : nil,
            previous: index > 0 ? steps[index - 1] : nil,
            move: { target in
                binding.wrappedValue = target
            },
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

/// Lays out subviews in a horizontal row, each the full proposed width, offset so the
/// subview at `activeIndex` sits at the layout's origin.
///
/// The layout reports the active subview's height as its own, so the container resizes
/// to the current step. Inactive subviews are placed outside the layout's bounds but
/// are not clipped; clip in the parent if they shouldn't be visible.
private struct StepSlideLayout: Layout {
    /// The index of the subview to bring into view.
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

#Preview {
    @Previewable @State var isPresentingSheet = true

    Button("Set Up Notifications") {
        isPresentingSheet = true
    }
    // Resetting in onDismiss covers every way the sheet closes, including swipe-to-dismiss.
    .sheet(isPresented: $isPresentingSheet) {
        PreviewNotificationFlow()
    }
}
