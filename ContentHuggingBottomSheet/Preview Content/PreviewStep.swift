//
//  PreviewStep.swift
//  ContentHuggingBottomSheet
//
//  Created by Jo Lingenfelter on 11/9/26.
//


enum PreviewStep: Hashable, CaseIterable {
    case intro, choose, done

    var footerTitle: String {
        switch self {
        case .intro: "Continue"
        case .choose: "Turn On"
        case .done: "Done"
        }
    }

    var navigationTitle: String {
        switch self {
        case .intro: "Notifications"
        case .choose: "Choose Notifications"
        case .done: ""
        }
    }
}
