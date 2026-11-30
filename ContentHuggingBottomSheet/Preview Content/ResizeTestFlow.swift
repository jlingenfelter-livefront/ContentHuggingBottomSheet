//
//  ResizeTestFlow.swift
//  ContentHuggingBottomSheet
//
//  Created by Jo Lingenfelter on 11/30/26.
//

import SwiftUI

// MARK: - Scenario

/// When the simulated network call starts.
enum LoadTrigger: String, CaseIterable, Identifiable {
    /// Starts as soon as the flow appears, because every step is in the hierarchy.
    /// This is what a plain `.task` on a step's content does.
    case onFlowAppear = "On flow appear"
    /// Starts only once the step becomes current.
    case whenCurrent = "When step is current"

    var id: Self { self }
}

/// The knobs for one test run.
struct ResizeScenario {
    var trigger = LoadTrigger.onFlowAppear
    var delay = 2.0
    var loadedRowCount = 8
}

enum ResizeStep: Hashable, CaseIterable {
    case start
    case loads
    case end
}

// MARK: - Flow under test

struct ResizeTestFlow: View {
    let scenario: ResizeScenario

    @Environment(\.dismiss) private var dismiss
    @State private var step = ResizeStep.start

    var body: some View {
        AdaptiveFlow(
            steps: ResizeStep.allCases,
            currentStep: $step,
            onFinish: { dismiss() }
        ) { nav in
            switch nav.step {
            case .start:
                Text("The next step loads after \(scenario.delay, format: .number) s. Wait for it, or tap Next right away.")
                    .scenePadding(.horizontal)
                    .padding(.vertical, 24)
            case .loads:
                LoadingStepContent(scenario: scenario, currentStep: $step)
            case .end:
                Text("Last step")
                    .scenePadding(.horizontal)
                    .padding(.vertical, 24)
            }
        } footer: { nav in
            Button(nav.isLast ? "Done" : "Next") {
                nav.advance()
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity)
            .scenePadding(.horizontal)
        } toolbar: { nav in
            ToolbarItem(placement: .cancellationAction) {
                if nav.isFirst {
                    Button("Close", systemImage: "xmark") { dismiss() }
                } else {
                    Button("Back", systemImage: "chevron.backward") { nav.back() }
                }
            }
        }
    }
}

/// A step that shows a spinner, waits, then grows (or shrinks) to a list of rows.
/// Shows its own measured height and whether it finished loading on or off screen.
struct LoadingStepContent: View {
    let scenario: ResizeScenario
    /// A binding rather than a Bool, so the check after the delay reads the
    /// current step at that moment instead of a value captured when the task started.
    let currentStep: Binding<ResizeStep>

    private enum Phase: Equatable {
        case idle
        case loading
        case loaded(whileCurrent: Bool)
    }

    @State private var phase = Phase.idle
    @State private var height: CGFloat = 0

    private var isCurrent: Bool { currentStep.wrappedValue == .loads }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch phase {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            case .loaded(let whileCurrent):
                Text(whileCurrent ? "Loaded while visible" : "Loaded off screen")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(0..<scenario.loadedRowCount, id: \.self) { index in
                    Label("Result \(index + 1)", systemImage: "bell")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scenePadding(.horizontal)
        .padding(.vertical, 16)
        .overlay(alignment: .topTrailing) {
            Text("\(Int(height)) pt")
                .font(.caption2.monospacedDigit())
                .padding(4)
                .background(.yellow, in: .rect(cornerRadius: 4))
                .padding(4)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            height = newHeight
        }
        .task(id: taskID) {
            await load()
        }
    }

    /// With `.whenCurrent`, the task restarts whenever the step becomes current.
    private var taskID: Bool {
        scenario.trigger == .whenCurrent ? isCurrent : true
    }

    private func load() async {
        if scenario.trigger == .whenCurrent, !isCurrent { return }
        guard phase == .idle else { return }

        phase = .loading
        do {
            try await Task.sleep(for: .seconds(scenario.delay))
        } catch {
            phase = .idle
            return
        }
        phase = .loaded(whileCurrent: isCurrent)
    }
}

// MARK: - Preview

#Preview("Async resize") {
    @Previewable @State var scenario = ResizeScenario()
    @Previewable @State var isPresented = false

    Form {
        Section("Scenario") {
            Picker("Load starts", selection: $scenario.trigger) {
                ForEach(LoadTrigger.allCases) { trigger in
                    Text(trigger.rawValue).tag(trigger)
                }
            }
            Stepper(value: $scenario.delay, in: 0...5, step: 0.25) {
                Text("Delay: \(scenario.delay, format: .number) s")
            }
            Stepper(value: $scenario.loadedRowCount, in: 0...20) {
                Text("Rows when loaded: \(scenario.loadedRowCount)")
            }
        }

        Section {
            Button("Present flow") { isPresented = true }
        }

        Section("Things to try") {
            Text("Wait on the first step until loading finishes, then tap Next. The step resized off screen.")
            Text("Tap Next immediately. The step resizes while visible.")
            Text("Set the delay to about 0.25 s and tap Next immediately. The step resizes during the slide.")
            Text("Set rows to 0. The step shrinks below its loading height.")
        }
        .font(.footnote)
    }
    .sheet(isPresented: $isPresented) {
        ResizeTestFlow(scenario: scenario)
    }
}

// MARK: - Load on Next

/// A flow where Next on the first step loads data before advancing, and the
/// next step's size depends on what was loaded.
struct LoadOnNextFlow: View {
    let delay: Double
    let shouldFail: Bool
    let rowCount: Int

    @Environment(\.dismiss) private var dismiss
    @State private var step = ResizeStep.start
    @State private var results: [String] = []
    @State private var errorMessage: String?

    private struct SimulatedError: LocalizedError {
        var errorDescription: String? { "Couldn't load results. Try again." }
    }

    var body: some View {
        AdaptiveFlow(
            steps: ResizeStep.allCases,
            currentStep: $step,
            onFinish: { dismiss() }
        ) { nav in
            VStack(alignment: .leading, spacing: 12) {
                switch nav.step {
                case .start:
                    Text("Tap Next. The button loads for \(delay, format: .number) s before the next step appears.")
                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                case .loads:
                    ForEach(results, id: \.self) { result in
                        Label(result, systemImage: "bell")
                    }
                case .end:
                    Text("Tap Done. The button saves for \(delay, format: .number) s, then the sheet closes.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .scenePadding(.horizontal)
            .padding(.vertical, 16)
        } footer: { nav in
            Button {
                nav.advance {
                    try await work(for: nav.step)
                }
            } label: {
                ZStack {
                    // Keep the title in the layout so the button doesn't change width.
                    Text(nav.isLast ? "Done" : "Next")
                        .opacity(nav.isAdvancing ? 0 : 1)
                    if nav.isAdvancing {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(nav.isAdvancing)
            .scenePadding(.horizontal)
        } toolbar: { nav in
            ToolbarItem(placement: .cancellationAction) {
                if nav.isFirst {
                    Button("Close", systemImage: "xmark") { dismiss() }
                } else {
                    // Left enabled while loading: tapping Back cancels the pending advance.
                    Button("Back", systemImage: "chevron.backward") { nav.back() }
                }
            }
        }
    }

    private func work(for step: ResizeStep) async throws {
        errorMessage = nil
        try await Task.sleep(for: .seconds(delay))

        if shouldFail {
            errorMessage = SimulatedError().errorDescription
            throw SimulatedError()
        }

        if step == .start {
            results = (1...max(rowCount, 1)).map { "Result \($0)" }
        }
    }
}

#Preview("Load on Next") {
    @Previewable @State var delay = 1.5
    @Previewable @State var shouldFail = false
    @Previewable @State var rowCount = 8
    @Previewable @State var isPresented = false

    Form {
        Section("Scenario") {
            Stepper(value: $delay, in: 0...5, step: 0.25) {
                Text("Delay: \(delay, format: .number) s")
            }
            Stepper(value: $rowCount, in: 1...20) {
                Text("Rows loaded: \(rowCount)")
            }
            Toggle("Fail the request", isOn: $shouldFail)
        }

        Section {
            Button("Present flow") { isPresented = true }
        }

        Section("Things to try") {
            Text("Tap Next and wait. The next step should appear at its loaded height.")
            Text("On the last step, tap Done, then Back while it's saving. The save is cancelled and the sheet stays open.")
            Text("Turn on failure and tap Next. The flow stays put and shows the error.")
            Text("Tap Next, then swipe the sheet down. The load is cancelled.")
        }
        .font(.footnote)
    }
    .sheet(isPresented: $isPresented) {
        LoadOnNextFlow(delay: delay, shouldFail: shouldFail, rowCount: rowCount)
    }
}
