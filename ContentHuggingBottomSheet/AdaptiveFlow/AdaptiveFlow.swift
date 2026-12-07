//
//  AdaptiveFlow.swift
//  ContentHuggingBottomSheet
//
//  Created by Jo Lingenfelter on 11/9/26.
//

import SwiftUI

// MARK: - FlowNavigator

/// A step's position in an ``AdaptiveFlow`` and actions for moving through it.
///
/// Each step's `content` and `footer` get that step's navigator, which isn't always the
/// current step. The `toolbar` gets the current step's navigator.
struct FlowNavigator<Step: Hashable> {
    let step: Step

    /// Zero-based.
    let index: Int

    let count: Int
    let next: Step?
    let previous: Step?

    /// Whether an ``advance(after:)`` from this step is still running.
    let isAdvancing: Bool

    fileprivate let readCurrentStep: () -> Step
    fileprivate let move: (Step) -> Void
    fileprivate let finish: () -> Void
    fileprivate let beginAdvance: (@escaping @MainActor () async throws -> Void) -> Void

    /// Whether this is the flow's current step.
    ///
    /// Unlike the other values, this is read when accessed rather than when the navigator
    /// was built, so a task that started earlier sees where the flow is now.
    var isCurrent: Bool {
        readCurrentStep() == step
    }

    var isFirst: Bool {
        previous == nil
    }

    var isLast: Bool {
        next == nil
    }

    /// Moves to the next step, or calls `onFinish` on the last step.
    func advance() {
        if let next {
            move(next)
        } else {
            finish()
        }
    }

    /// Runs `work` on the main actor, then calls ``advance()`` if it succeeds.
    ///
    /// ``isAdvancing`` is `true` while `work` runs. The flow doesn't advance if `work`
    /// throws, or if the step changes or the flow disappears first (which cancels it).
    /// Ignored if an advance is already pending or this isn't the current step.
    func advance(after work: @escaping @MainActor () async throws -> Void) {
        beginAdvance(work)
    }

    /// Moves to the previous step. Does nothing on the first step.
    func back() {
        if let previous {
            move(previous)
        }
    }

    /// Moves directly to `step`, which must be one of the flow's steps.
    func go(to step: Step) {
        move(step)
    }
}

// MARK: - AdaptiveFlow

/// A multi-step flow in an ``AdaptiveSheet`` that slides between steps and resizes to
/// fit the current one.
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
/// .interactiveDismissDisabled(step == .intro)
/// ```
///
/// The flow creates its own `NavigationStack`, so present it directly rather than
/// pushing it. All steps are rendered at once, so each step's `onAppear` runs when
/// the flow appears.
///
/// When the step changes, VoiceOver focus moves to the new step's content once the
/// transition finishes, because the element that had focus is now hidden. A step that
/// moves accessibility focus itself when it becomes current would compete with this and is
/// overridden when the transition finishes.
///
/// To disable interactive dismissal for specific steps, apply
/// `interactiveDismissDisabled(_:)` to the outside of the flow using a condition
/// related to the current step, such as `.interactiveDismissDisabled(step == .choose)`.
///
/// A `ViewThatFits` in a step or footer may need `fixedSize(horizontal: false, vertical: true)`
/// applied outside it so its height resolves. The flow sizes the sheet from the active step's
/// measured height, so a height that resolves too small leaves content under the footer.
struct AdaptiveFlow<Step: Hashable, StepContent: View, FooterContent: View, Toolbar: ToolbarContent>: View {
    typealias Navigator = FlowNavigator<Step>

    private let steps: [Step]
    @Binding private var currentStep: Step
    private let animation: Animation?
    private let onFinish: () -> Void
    private let content: (Navigator) -> StepContent
    private let footer: (Navigator) -> FooterContent
    private let toolbar: ((Navigator) -> Toolbar)?

    /// An in-flight ``FlowNavigator/advance(after:)``. `id` tells a finishing task
    /// whether it's still pending.
    private struct PendingAdvance {
        let id: UUID
        let step: Step
        let task: Task<Void, Never>
    }

    @State private var pendingAdvance: PendingAdvance?
    @AccessibilityFocusState private var focusedStep: Step?

    // MARK: Initializers

    /// - Parameters:
    ///   - steps: The steps in order. Must be non-empty and unique.
    ///   - currentStep: Must be one of `steps`.
    ///   - animation: Animates step changes. Pass `nil` to disable.
    ///   - onFinish: Called when advancing past the last step.
    ///   - toolbar: Items for the current step only.
    init(
        steps: [Step],
        currentStep: Binding<Step>,
        animation: Animation? = .snappy,
        onFinish: @escaping () -> Void = {},
        @ContentBuilder content: @escaping (Navigator) -> StepContent,
        @ContentBuilder footer: @escaping (Navigator) -> FooterContent,
        @ToolbarContentBuilder toolbar: @escaping (Navigator) -> Toolbar
    ) {
        self.init(
            steps: steps,
            currentStep: currentStep,
            animation: animation,
            onFinish: onFinish,
            content: content,
            footer: footer,
            optionalToolbar: toolbar
        )
    }

    init(
        steps: [Step],
        currentStep: Binding<Step>,
        animation: Animation? = .snappy,
        onFinish: @escaping () -> Void = {},
        @ContentBuilder content: @escaping (Navigator) -> StepContent,
        @ContentBuilder footer: @escaping (Navigator) -> FooterContent
    ) where Toolbar == Never {
        self.init(
            steps: steps,
            currentStep: currentStep,
            animation: animation,
            onFinish: onFinish,
            content: content,
            footer: footer,
            optionalToolbar: nil
        )
    }

    init(
        steps: [Step],
        currentStep: Binding<Step>,
        animation: Animation? = .snappy,
        onFinish: @escaping () -> Void = {},
        @ContentBuilder content: @escaping (Navigator) -> StepContent,
        @ToolbarContentBuilder toolbar: @escaping (Navigator) -> Toolbar
    ) where FooterContent == EmptyView {
        self.init(
            steps: steps,
            currentStep: currentStep,
            animation: animation,
            onFinish: onFinish,
            content: content,
            footer: { _ in EmptyView() },
            optionalToolbar: toolbar
        )
    }

    init(
        steps: [Step],
        currentStep: Binding<Step>,
        animation: Animation? = .snappy,
        onFinish: @escaping () -> Void = {},
        @ContentBuilder content: @escaping (Navigator) -> StepContent
    ) where FooterContent == EmptyView, Toolbar == Never {
        self.init(
            steps: steps,
            currentStep: currentStep,
            animation: animation,
            onFinish: onFinish,
            content: content,
            footer: { _ in EmptyView() },
            optionalToolbar: nil
        )
    }

    /// The only init that assigns properties. The label keeps it from matching the public
    /// toolbar init, which would recurse.
    private init(
        steps: [Step],
        currentStep: Binding<Step>,
        animation: Animation?,
        onFinish: @escaping () -> Void,
        content: @escaping (Navigator) -> StepContent,
        footer: @escaping (Navigator) -> FooterContent,
        optionalToolbar: ((Navigator) -> Toolbar)?
    ) {
        self.steps = steps
        self._currentStep = currentStep
        self.animation = animation
        self.onFinish = onFinish
        self.content = content
        self.footer = footer
        self.toolbar = optionalToolbar
    }

    /// The index of `currentStep`, or `0` if it isn't in `steps`.
    private var currentIndex: Int {
        guard let index = steps.firstIndex(of: currentStep) else {
            return 0
        }
        return index
    }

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
            isAdvancing: pendingAdvance?.step == step,
            readCurrentStep: { binding.wrappedValue },
            move: { target in
                binding.wrappedValue = target
            },
            finish: onFinish,
            beginAdvance: { work in
                beginAdvance(from: step, work: work)
            }
        )
    }

    /// Runs `work` and advances on success. See ``FlowNavigator/advance(after:)``.
    private func beginAdvance(from step: Step, work: @escaping @MainActor () async throws -> Void) {
        guard pendingAdvance == nil, step == currentStep else { return }

        let id = UUID()
        // Both run on the main actor, so `pendingAdvance` is set before the task starts
        let task = Task { @MainActor in
            do {
                try await work()
            } catch {
                // Stay on this step; the caller handles the error
                if pendingAdvance?.id == id {
                    pendingAdvance = nil
                }
                return
            }

            // Cancelled while `work` ran
            guard pendingAdvance?.id == id else { return }

            pendingAdvance = nil
            guard step == currentStep else { return }
            navigator(for: step).advance()
        }
        pendingAdvance = PendingAdvance(id: id, step: step, task: task)
    }

    private func cancelPendingAdvance() {
        pendingAdvance?.task.cancel()
        pendingAdvance = nil
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                AdaptiveSheet(animation: animation) {
                    StepSlideLayout(currentIndex: currentIndex, insets: geometry.safeAreaInsets) {
                        ForEach(steps, id: \.self) { step in
                            ZStack {
                                content(navigator(for: step))
                            }
                            .frame(maxWidth: .infinity)
                            .accessibilityElement(children: .contain)
                            .accessibilityHidden(step != currentStep)
                            .allowsHitTesting(step == currentStep)
                            .accessibilityFocused($focusedStep, equals: step)
                        }
                    }
                } footer: {
                    StepSlideLayout(currentIndex: currentIndex, insets: geometry.safeAreaInsets) {
                        ForEach(steps, id: \.self) { step in
                            ZStack {
                                footer(navigator(for: step))
                            }
                            // Ensures steps that don't have footers are aligned
                            // with their content
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(step != currentStep)
                            .allowsHitTesting(step == currentStep)
                        }
                    }
                }
                .transaction(value: currentStep) { transaction in
                    transaction.animation = animation
                    // Focus once the new step has slid in, so VoiceOver can land on it
                    transaction.addAnimationCompletion {
                        focusedStep = currentStep
                    }
                }
                .toolbar {
                    if let toolbar {
                        toolbar(navigator(for: currentStep))
                    }
                }
            }
            .onChange(of: currentStep) {
                // A successful advance clears `pendingAdvance` first, so this only cancels interrupted ones
                cancelPendingAdvance()
            }
            .onDisappear {
                cancelPendingAdvance()
            }
        }
    }
}

// MARK: - StepSlideLayout

/// Lays out subviews side by side at full width with `currentIndex` in view, sized to
/// the active subview's height. Doesn't clip inactive subviews.
private struct StepSlideLayout: Layout {
    let currentIndex: Int
    let insets: EdgeInsets

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.indices.contains(currentIndex) else { return .zero }
        let size = subviews[currentIndex].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, subview) in subviews.enumerated() {
            let x = bounds.minX + CGFloat(index - currentIndex) * (bounds.width + insets.leading + insets.trailing)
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
    .sheet(isPresented: $isPresentingSheet) {
        PreviewNotificationFlow()
    }
}
