//
//  PreviewNotificationFlow.swift
//  ContentHuggingBottomSheet
//
//  Created by Jo Lingenfelter on 11/9/26.
//

import SwiftUI

/// A notification setup flow that owns its step, so each presentation starts
/// from the first step.
struct PreviewNotificationFlow: View {
    @Environment(\.dismiss) private var dismiss
    @State private var step = PreviewStep.intro
    @State private var selection: Set<PreviewNotification> = [.classReminders, .waitlistUpdates]

    var body: some View {
        AdaptiveFlow(
            steps: PreviewStep.allCases,
            currentStep: $step,
            onFinish: {
                dismiss()
            },
            content: { nav in
                Group {
                    switch nav.step {
                    case .intro:
                        PreviewIntroStep()
                    case .choose:
                        PreviewChooseStep(selection: $selection)
                    case .done:
                        PreviewDoneStep(selection: selection)
                    }
                }
                .scenePadding(.horizontal)
                .navigationTitle(step.navigationTitle)
            },
            footer: { nav in
                // One button for every step, so only its title and action change.
                Button {
                    nav.advance()
                } label: {
                    Text(nav.step.footerTitle)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.backport(.glassProminent))
                .controlSize(.large)
                .disabled(nav.step == .choose && selection.isEmpty)
                .scenePadding(.horizontal)
            },
            toolbar: { nav in
                ToolbarItem(placement: .cancellationAction) {
                    if nav.isFirst {
                        Button("Close", systemImage: "xmark") {
                            dismiss()
                        }
                    } else if !nav.isLast {
                        Button("Back", systemImage: "chevron.backward") {
                            nav.back()
                        }
                    }
                }

                ToolbarItem(placement: .destructiveAction) {
                    if !nav.isFirst && !nav.isLast {
                        Button("Close", systemImage: "xmark") {
                            dismiss()
                        }
                    }
                }
            }
        )
        .interactiveDismissDisabled(step == .choose)
    }
}

#Preview {
    @Previewable @State var isPresented = true

    Button("Set Up Notifications") {
        isPresented = true
    }
    .sheet(isPresented: $isPresented) {
        PreviewNotificationFlow()
    }
}

