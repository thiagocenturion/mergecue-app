import AppKit
import MergeCueCore
import MergeCueUI
import SwiftUI

/// D118: browser sign-in (OAuth device flow) with sample client IDs: the connect sheet leading with "Sign in with
/// GitHub/GitLab", and the device-code step (sample code, frozen countdown, labeled Preview data).
func signInScenes() -> [Scene] {
    [
        Scene(name: "sheet-connect-github-browser", kind: .view { model in
            AnyView(MergeCuePreview.browserSignInSheet(model: model, kind: .github, deviceCode: false)
                .background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "sheet-connect-github-device-code", kind: .view { model in
            AnyView(MergeCuePreview.browserSignInSheet(model: model, kind: .github, deviceCode: true)
                .background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "sheet-connect-gitlab-browser", kind: .view { model in
            AnyView(MergeCuePreview.browserSignInSheet(model: model, kind: .gitlab, deviceCode: false)
                .background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "sheet-connect-gitlab-device-code", kind: .view { model in
            AnyView(MergeCuePreview.browserSignInSheet(model: model, kind: .gitlab, deviceCode: true)
                .background(Color(nsColor: .windowBackgroundColor)))
        }),
    ]
}
