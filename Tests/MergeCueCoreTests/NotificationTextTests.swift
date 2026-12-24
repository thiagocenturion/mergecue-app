import MergeCueCore
import Testing

@Suite("Notification text")
struct NotificationTextTests {
    @Test func namesTitlesAndQuotesLoseInvisibleCharacters() {
        #expect(NotificationText.subtitle("\u{202E}Mei\u{202C}", nil, "\u{200B}", "checkout-api") == "Mei · checkout-api")
        #expect(NotificationText.body(["“Looks\u{2066} good”", "Looks good", nil, "", "Looks\u{200B} good"]) == "“Looks good”\nLooks good")
    }

    @Test func emojiAndOtherScriptsStay() {
        #expect(NotificationText.subtitle("👩‍💻 Zoë", "שלום") == "👩‍💻 Zoë · שלום")
    }
}
