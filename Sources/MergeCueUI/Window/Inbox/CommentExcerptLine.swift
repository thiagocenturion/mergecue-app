import MergeCueCore
import SwiftUI

/// "(avatar) Roman  Per merchant, two merchants can legitimately send the same key…" under an Inbox card's
/// headline (D65): who wrote the conversation's newest comment and up to two lines of it, as plain text.
struct CommentExcerptLine: View {
    let preview: CommentPreview

    var body: some View {
        let name = Text(Presentation.shortName(preview.author))
            .fontWeight(.semibold)
            .foregroundStyle(Theme.textPrimary)
        HStack(alignment: .top, spacing: 7) {
            PersonAvatar(person: preview.author, size: 16)
                .padding(.top, 1)
            // `verbatim`: the excerpt is untrusted text and must never be read as Markdown or a localization key.
            Text("\(name)  \(Text(verbatim: preview.excerpt))")
                .scaledFont(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
                .help("@\(preview.author.username)")
        }
        .accessibilityElement(children: .combine)
    }
}
