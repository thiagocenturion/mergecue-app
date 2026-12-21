import Foundation

/// Provider markup that the providers' own web pages turn into something readable, done the same way for MergeCue
/// (D95): Bitbucket mentions (`@{account_id}` → `@Name`), Bitbucket emoji attributes
/// (`:thinking:{: data-emoji-id='1f914' data-emoji-text='🤔' }` → 🤔) and common `:shortcode:` emoji (GitHub,
/// GitLab and Bitbucket all write them). Code spans and fenced code blocks are left alone.
public enum ProviderMarkup {
    /// Text as people read it on the provider: emoji drawn, and mentions no name was found for shown as `@user`
    /// rather than an account id.
    public static func readable(_ text: String) -> String {
        guard text.contains(":") || text.contains("@{") else { return text }
        return transformingProse(text) { prose in
            var result = bitbucketEmoji(prose)
            result = shortcodes(result)
            if result.contains("@{") {
                result = result.replacingOccurrences(of: mentionPattern, with: "@user", options: .regularExpression)
            }
            return result
        }
    }

    /// `@{account_id}` → `@Name` for the ids in `names` (others stay as they are, for `readable(_:)`).
    public static func resolvingMentions(_ text: String, names: [String: String]) -> String {
        guard text.contains("@{"), !names.isEmpty, let regex = try? NSRegularExpression(pattern: mentionPattern) else { return text }
        let source = text as NSString
        var result = ""
        var last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            let id = source.substring(with: match.range(at: 1))
            guard let name = names[id] ?? names[id.trimmingCharacters(in: CharacterSet(charactersIn: "{}"))] else { continue }
            result += source.substring(with: NSRange(location: last, length: match.range.location - last))
            result += "@" + name
            last = match.range.location + match.range.length
        }
        guard last > 0 else { return text }
        return result + source.substring(from: last)
    }

    /// Mention names in a provider's rendered HTML (`data-atlassian-id="…">@Name<`), by account id: a fallback for
    /// people the API response names nowhere else.
    public static func mentionNames(inHTML html: String?) -> [String: String] {
        guard let html, html.contains("data-"),
              let regex = try? NSRegularExpression(
                  pattern: #"data-(?:atlassian-id|account-id|mention-id)\s{0,8}=\s{0,8}["']([^"'<>]{1,256})["'][^<>]{0,512}>\s{0,8}@?([^<]{1,256}?)\s{0,8}<"#
              ) else { return [:] }
        let source = html as NSString
        var names: [String: String] = [:]
        for match in regex.matches(in: html, range: NSRange(location: 0, length: source.length)) {
            let name = decodeEntities(source.substring(with: match.range(at: 2)))
            if !name.isEmpty { names[source.substring(with: match.range(at: 1))] = name }
        }
        return names
    }

    static let mentionPattern = #"@\{([^}\s]{1,128})\}"#

    // MARK: Emoji

    /// `:name:{: data-emoji-id='1f914' data-emoji-text='🤔' }` (and the attributes alone) → the emoji.
    ///
    /// Every repetition is bounded and an attribute block cannot contain a brace, so hostile text (`{:` repeated
    /// tens of thousands of times after `data-emoji`) is matched in linear time (M2); whether the block names an
    /// emoji is checked afterwards.
    static func bitbucketEmoji(_ text: String) -> String {
        guard text.contains("data-emoji"),
              let regex = try? NSRegularExpression(pattern: #"(?::([a-z0-9_+\-]{1,64}):[ \t]{0,8})?\{:([^{}]{0,512})\}"#,
                                                   options: [.caseInsensitive]) else { return text }
        let source = text as NSString
        var result = ""
        var last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            let attributes = source.substring(with: match.range(at: 2))
            guard attributes.range(of: "data-emoji", options: .caseInsensitive) != nil else { continue }
            let name = match.range(at: 1).location == NSNotFound ? nil : source.substring(with: match.range(at: 1))
            let emoji = drawnEmoji(attributes: attributes, name: name)
            result += source.substring(with: NSRange(location: last, length: match.range.location - last)) + emoji
            last = match.range.location + match.range.length
        }
        guard last > 0 else { return text }
        return result + source.substring(from: last)
    }

    /// `:+1:`, `:tada:`, `:white_check_mark:` … → the emoji, for the common names only (others stay as written).
    static func shortcodes(_ text: String) -> String {
        guard text.contains(":"),
              let regex = try? NSRegularExpression(pattern: #"(?<![\w:]):([a-z0-9_+\-]{1,40}):(?![\w:])"#) else { return text }
        let source = text as NSString
        var result = ""
        var last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            guard let emoji = shortcodeTable[source.substring(with: match.range(at: 1))] else { continue }
            result += source.substring(with: NSRange(location: last, length: match.range.location - last)) + emoji
            last = match.range.location + match.range.length
        }
        guard last > 0 else { return text }
        return result + source.substring(from: last)
    }

    /// The emoji Bitbucket's attributes name: its text, else its code points, else the shortcode.
    private static func drawnEmoji(attributes: String, name: String?) -> String {
        if let text = attribute("data-emoji-text", in: attributes), !text.isEmpty { return text }
        if let hex = attribute("data-emoji-id", in: attributes), let emoji = emoji(fromHex: hex) { return emoji }
        guard let name else { return "" }
        if let emoji = shortcodeTable[name.lowercased()] { return emoji }
        return ":" + name + ":"
    }

    private static func attribute(_ name: String, in attributes: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: name + #"\s*=\s*(?:'([^']*)'|"([^"]*)")"#),
              let match = regex.firstMatch(in: attributes, range: NSRange(location: 0, length: (attributes as NSString).length))
        else { return nil }
        let source = attributes as NSString
        let range = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
        return range.location == NSNotFound ? nil : source.substring(with: range)
    }

    /// `1f44d` or `1f44d-1f3fb` → the emoji; nil when it is not a list of emoji code points.
    static func emoji(fromHex hex: String) -> String? {
        let scalars = hex.split(whereSeparator: { $0 == "-" || $0 == "_" }).compactMap { UInt32($0, radix: 16).flatMap(Unicode.Scalar.init) }
        guard !scalars.isEmpty, scalars.contains(where: { $0.properties.isEmoji && $0.value > 0x7F }) else { return nil }
        var string = ""
        string.unicodeScalars.append(contentsOf: scalars)
        return string
    }

    private static func decodeEntities(_ text: String) -> String {
        text.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }

    // MARK: Code

    /// Applies `transform` to the text outside fenced code blocks and code spans.
    static func transformingProse(_ text: String, _ transform: (String) -> String) -> String {
        guard text.contains("`") else { return transform(text) }
        var output: [String] = []
        var fence: String?
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let open = fence {
                output.append(String(line))
                if trimmed.hasPrefix(open) { fence = nil }
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                fence = String(trimmed.prefix(3))
                output.append(String(line))
                continue
            }
            // Code spans: odd segments between backticks stay as written.
            let segments = line.split(separator: "`", omittingEmptySubsequences: false)
            output.append(segments.enumerated().map { $0.offset.isMultiple(of: 2) ? transform(String($0.element)) : String($0.element) }
                .joined(separator: "`"))
        }
        return output.joined(separator: "\n")
    }

    /// Common emoji shortcodes (GitHub, Slack and Bitbucket names).
    static let shortcodeTable: [String: String] = [
        "+1": "👍", "thumbsup": "👍", "-1": "👎", "thumbsdown": "👎", "clap": "👏", "pray": "🙏", "raised_hands": "🙌",
        "wave": "👋", "ok_hand": "👌", "muscle": "💪", "point_up": "☝️", "point_right": "👉", "point_left": "👈",
        "point_down": "👇", "eyes": "👀", "smile": "😄", "smiley": "😃", "grinning": "😀", "grin": "😁", "joy": "😂",
        "laughing": "😆", "sweat_smile": "😅", "rofl": "🤣", "wink": "😉", "blush": "😊", "slightly_smiling_face": "🙂",
        "upside_down_face": "🙃", "relaxed": "☺️", "heart_eyes": "😍", "kissing_heart": "😘", "sunglasses": "😎",
        "thinking": "🤔", "thinking_face": "🤔", "neutral_face": "😐", "expressionless": "😑", "confused": "😕",
        "worried": "😟", "slightly_frowning_face": "🙁", "cry": "😢", "sob": "😭", "scream": "😱", "rage": "😡",
        "angry": "😠", "roll_eyes": "🙄", "face_with_rolling_eyes": "🙄", "grimacing": "😬", "sweat": "😓",
        "facepalm": "🤦", "face_palm": "🤦", "shrug": "🤷", "partying_face": "🥳", "nerd_face": "🤓", "zipper_mouth_face": "🤐",
        "heart": "❤️", "broken_heart": "💔", "green_heart": "💚", "blue_heart": "💙", "fire": "🔥", "rocket": "🚀",
        "tada": "🎉", "confetti_ball": "🎊", "sparkles": "✨", "star": "⭐", "star2": "🌟", "zap": "⚡", "boom": "💥",
        "100": "💯", "bug": "🐛", "warning": "⚠️", "x": "❌", "heavy_check_mark": "✔️", "white_check_mark": "✅",
        "ballot_box_with_check": "☑️", "heavy_multiplication_x": "✖️", "no_entry": "⛔", "no_entry_sign": "🚫",
        "stop_sign": "🛑", "question": "❓", "grey_question": "❔", "exclamation": "❗", "bangbang": "‼️", "bulb": "💡",
        "memo": "📝", "pencil": "📝", "pencil2": "✏️", "book": "📖", "books": "📚", "blue_book": "📘", "green_book": "📗",
        "orange_book": "📙", "closed_book": "📕", "notebook": "📓", "bookmark": "🔖", "link": "🔗", "lock": "🔒",
        "unlock": "🔓", "key": "🔑", "wrench": "🔧", "hammer": "🔨", "hammer_and_wrench": "🛠️", "gear": "⚙️",
        "package": "📦", "construction": "🚧", "rotating_light": "🚨", "bell": "🔔", "mag": "🔍", "mag_right": "🔎",
        "chart_with_upwards_trend": "📈", "chart_with_downwards_trend": "📉", "bar_chart": "📊", "hourglass": "⌛",
        "hourglass_flowing_sand": "⏳", "stopwatch": "⏱️", "alarm_clock": "⏰", "calendar": "📆", "coffee": "☕",
        "beers": "🍻", "beer": "🍺", "recycle": "♻️", "arrow_right": "➡️", "arrow_left": "⬅️", "arrow_up": "⬆️",
        "arrow_down": "⬇️", "heavy_plus_sign": "➕", "heavy_minus_sign": "➖", "red_circle": "🔴", "large_blue_circle": "🔵",
        "blue_circle": "🔵", "green_circle": "🟢", "yellow_circle": "🟡", "orange_circle": "🟠", "white_circle": "⚪",
        "black_circle": "⚫", "robot": "🤖", "robot_face": "🤖", "ghost": "👻", "skull": "💀", "see_no_evil": "🙈",
        "speech_balloon": "💬", "thought_balloon": "💭", "mailbox": "📫", "email": "📧", "inbox_tray": "📥",
        "outbox_tray": "📤", "clipboard": "📋", "pushpin": "📌", "paperclip": "📎", "scissors": "✂️", "trophy": "🏆",
        "medal": "🏅", "crown": "👑", "gift": "🎁", "balloon": "🎈", "dart": "🎯", "checkered_flag": "🏁",
        "triangular_flag_on_post": "🚩", "information_source": "ℹ️", "new": "🆕", "ok": "🆗", "cool": "🆒", "up": "🆙",
        "white_circle_check": "✅", "lightning": "⚡", "snowflake": "❄️", "sunny": "☀️", "cloud": "☁️", "umbrella": "☔",
        "rainbow": "🌈", "seedling": "🌱", "herb": "🌿", "cactus": "🌵", "apple": "🍎", "pizza": "🍕", "cake": "🍰",
        "lipstick": "💄", "art": "🎨", "camera": "📷", "movie_camera": "🎥", "computer": "💻", "iphone": "📱",
        "keyboard": "⌨️", "floppy_disk": "💾", "cd": "💿", "battery": "🔋", "electric_plug": "🔌", "satellite": "📡",
        "money_with_wings": "💸", "moneybag": "💰", "dollar": "💵", "chart": "💹", "lock_with_ink_pen": "🔏",
        "shield": "🛡️", "crossed_fingers": "🤞", "v": "✌️", "handshake": "🤝", "writing_hand": "✍️", "nail_care": "💅",
        "bow": "🙇", "raising_hand": "🙋", "man_shrugging": "🤷‍♂️", "woman_shrugging": "🤷‍♀️",
    ]
}
