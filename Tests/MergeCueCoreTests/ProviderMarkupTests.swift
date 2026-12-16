import Foundation
import Testing
@testable import MergeCueCore

/// Provider markup made readable (D95): Bitbucket mentions and emoji attributes, emoji shortcodes.
struct ProviderMarkupTests {
    @Test func bitbucketEmojiAttributesBecomeTheEmoji() {
        let comment = "Since when are specs in a separate folder? :thinking:{: data-emoji-id='1f914' data-emoji-text='🤔' } weird"
        #expect(ProviderMarkup.readable(comment) == "Since when are specs in a separate folder? 🤔 weird")
        #expect(ProviderMarkup.readable("Done :white_check_mark:{: data-emoji-id='2705' data-emoji-text='✅' }") == "Done ✅")
        // Without the text, the code points; without either, the shortcode.
        #expect(ProviderMarkup.readable(":+1:{: data-emoji-id=\"1f44d\" }") == "👍")
        #expect(ProviderMarkup.readable(":tada:{: data-emoji-foo='x' }") == "🎉")
    }

    @Test func shortcodesBecomeEmojiOutsideCode() {
        #expect(ProviderMarkup.readable(":blue_book: Last computed size :no_entry_sign: Danger") == "📘 Last computed size 🚫 Danger")
        #expect(ProviderMarkup.readable("LGTM :+1: :rocket:") == "LGTM 👍 🚀")
        #expect(ProviderMarkup.readable("at 10:30:45 and a:b:c") == "at 10:30:45 and a:b:c")
        #expect(ProviderMarkup.readable(":not_a_known_emoji:") == ":not_a_known_emoji:")
        #expect(ProviderMarkup.readable("use `:x:` here :x:") == "use `:x:` here ❌")
        let fenced = "```\nlet a = \":tada:\"\n```\n:tada:"
        #expect(ProviderMarkup.readable(fenced) == "```\nlet a = \":tada:\"\n```\n🎉")
    }

    @Test func mentionsShowNamesOrAPlaceholder() {
        let text = "@{6273a6f5b27b16006fba5cb9} Done, cc @{557058:abc-def}"
        let resolved = ProviderMarkup.resolvingMentions(text, names: ["6273a6f5b27b16006fba5cb9": "Óscar"])
        #expect(resolved == "@Óscar Done, cc @{557058:abc-def}")
        #expect(ProviderMarkup.readable(resolved) == "@Óscar Done, cc @user")
        #expect(ProviderMarkup.readable("mail me@{example}") == "mail me@user")
        let html = ##"<p><a href="#" class="ap-mention" data-atlassian-id="557058:abc-def">@Jin &amp; Co</a></p>"##
        #expect(ProviderMarkup.mentionNames(inHTML: html) == ["557058:abc-def": "Jin & Co"])
        #expect(ProviderMarkup.readable("plain text") == "plain text")
    }
}
