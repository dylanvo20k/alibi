import SwiftUI

/// Newsprint colours for the morning paper. The paper is the one light surface in the night-toned app.
enum Newsprint {
    static let paper = Color(red: 0.957, green: 0.937, blue: 0.890)
    static let ink = Color(red: 0.102, green: 0.094, blue: 0.086)
    static let fadedInk = Color(red: 0.333, green: 0.314, blue: 0.290)
    static let rule = Color(red: 0.180, green: 0.168, blue: 0.153)
    /// Rubber-stamp red for the outcome mark.
    static let stampRed = Color(red: 0.690, green: 0.157, blue: 0.133)
    static let stampGreen = Color(red: 0.180, green: 0.392, blue: 0.255)
}

/// A broadsheet front page drawn in code: masthead, dateline, headline, deck, byline, a two-column
/// story with a bold lead-in, the judge's grades and a real quote from the case. Fixed type sizes so the
/// shared image always looks the same.
struct BroadsheetView: View {
    var page: FrontPage
    /// Two columns when there is room; one on narrow widths and large text.
    var columns: Int = 2

    var body: some View {
        VStack(spacing: 0) {
            topLine
            masthead
            datelineBand
            VStack(alignment: .leading, spacing: 10) {
                Text(page.headline)
                    .font(.custom("Didot", size: 30).weight(.bold))
                    .lineSpacing(-2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(page.deck)
                    .font(.custom("Baskerville-Italic", size: 15))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(Newsprint.fadedInk)
                    .fixedSize(horizontal: false, vertical: true)
                ThinRule()
                HStack {
                    Text(page.byline.uppercased())
                        .font(.custom("Baskerville-SemiBold", size: 10)).tracking(1.2)
                    Spacer()
                    OutcomeMark(outcome: page.outcome)
                }
            }
            .padding(.top, 14)

            story.padding(.top, 10)

            if let quote = page.pullQuote {
                PullQuoteView(quote: quote).padding(.top, 14)
            }

            FindingsBox(findings: page.findings).padding(.top, 14)

            footer.padding(.top, 14)
        }
        .foregroundStyle(Newsprint.ink)
        .padding(18)
        .background(Newsprint.paper)
        .environment(\.colorScheme, .light)
    }

    private var topLine: some View {
        HStack {
            Text("VOL. I · NO. 1")
            Spacer()
            Text("LATE CITY EDITION")
            Spacer()
            Text("FIVE CENTS")
        }
        .font(.custom("Baskerville", size: 9)).tracking(1)
        .foregroundStyle(Newsprint.fadedInk)
        .padding(.bottom, 6)
    }

    private var masthead: some View {
        Text(page.masthead)
            .font(.custom("Didot", size: 38).weight(.heavy))
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .padding(.vertical, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private var datelineBand: some View {
        VStack(spacing: 3) {
            DoubleRule()
            Dateline(text: page.dateline)
                .padding(.vertical, 2)
            DoubleRule()
        }
    }

    @ViewBuilder private var story: some View {
        if columns >= 2 {
            HStack(alignment: .top, spacing: 12) {
                StoryParagraph(text: page.paragraphs.first ?? "", leadIn: true)
                Rectangle().fill(Newsprint.rule).frame(width: 0.75)
                StoryParagraph(text: page.paragraphs.dropFirst().first ?? "", leadIn: false)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(page.paragraphs.enumerated()), id: \.offset) { index, text in
                    StoryParagraph(text: text, leadIn: index == 0)
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 4) {
            DoubleRule()
            HStack {
                Text("Fair and cold tonight")
                Spacer()
                Text(page.origin == .model ? "Set in type this morning" : "From the wire")
            }
            .font(.custom("Baskerville-Italic", size: 9))
            .foregroundStyle(Newsprint.fadedInk)
        }
    }
}

/// "Place · Day, Month 1, Year" on one line where it fits; otherwise the place over the date, broken at the
/// separator and never inside the date (decision D21).
struct Dateline: View {
    var text: String

    static let separator = " \u{B7} "

    /// The dateline's parts, split at its separators.
    static func parts(of text: String) -> [String] {
        text.components(separatedBy: separator)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        let parts = Self.parts(of: text)
        ViewThatFits(in: .horizontal) {
            line(text)
            VStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    // A part too long for the column shrinks before it would ever break.
                    line(part, fixed: false).minimumScaleFactor(0.6)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private func line(_ text: String, fixed: Bool = true) -> some View {
        Text(text.uppercased())
            .font(.custom("Baskerville-SemiBold", size: 10)).tracking(1.4)
            .lineLimit(1)
            .fixedSize(horizontal: fixed, vertical: true)
    }
}

private struct StoryParagraph: View {
    var text: String
    /// The first words set in bold capitals, as a newspaper opens its lead story.
    var leadIn: Bool

    var body: some View {
        Group {
            if leadIn, let split = Self.split(text) {
                let opening = Text(split.opening.uppercased()).font(.custom("Baskerville-SemiBold", size: 11.5))
                let rest = Text(split.rest).font(.custom("Baskerville", size: 12.5))
                Text("\(opening)\(rest)")
            } else {
                Text(text).font(.custom("Baskerville", size: 12.5))
            }
        }
        .lineSpacing(1.5)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The first three words, and the remainder starting with its separating space.
    static func split(_ text: String) -> (opening: String, rest: String)? {
        var spaces = 0
        for index in text.indices where text[index] == " " {
            spaces += 1
            if spaces == 3 { return (String(text[..<index]), String(text[index...])) }
        }
        return nil
    }
}

private struct PullQuoteView: View {
    var quote: FrontPage.PullQuote

    var body: some View {
        VStack(spacing: 6) {
            ThinRule()
            Text("“\(quote.text)”")
                .font(.custom("Didot-Italic", size: 14.5))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("— \(quote.speaker.uppercased())")
                .font(.custom("Baskerville-SemiBold", size: 9)).tracking(1.2)
                .foregroundStyle(Newsprint.fadedInk)
            ThinRule()
        }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .combine)
    }
}

private struct FindingsBox: View {
    var findings: [FrontPage.Finding]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("THE COURT'S NOTEBOOK")
                .font(.custom("Baskerville-SemiBold", size: 9)).tracking(1.4)
            HStack(spacing: 0) {
                ForEach(Array(findings.enumerated()), id: \.offset) { index, finding in
                    if index > 0 { Rectangle().fill(Newsprint.rule).frame(width: 0.75) }
                    VStack(spacing: 2) {
                        Text(finding.kind.rawValue.capitalized)
                            .font(.custom("Didot", size: 13).weight(.bold))
                        Text(label(finding.support))
                            .font(.custom("Baskerville-Italic", size: 11))
                            .foregroundStyle(Newsprint.fadedInk)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .overlay(Rectangle().strokeBorder(Newsprint.rule, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func label(_ support: Support) -> String {
        switch support {
        case .established: "Established"
        case .partial: "Partly shown"
        case .unsupported: "Not shown"
        }
    }
}

private struct OutcomeMark: View {
    var outcome: Outcome

    var body: some View {
        Text(text)
            .font(.custom("Baskerville-SemiBold", size: 10)).tracking(1.6)
            .foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .overlay(Rectangle().strokeBorder(color, lineWidth: 1.25))
            .rotationEffect(.degrees(-3))
    }

    private var text: String {
        switch outcome {
        case .solved: "CASE CLOSED"
        case .rightCulpritWeakCase: "NOT PROVEN"
        case .wrongCulprit: "AT LARGE"
        }
    }

    private var color: Color { outcome == .solved ? Newsprint.stampGreen : Newsprint.stampRed }
}

private struct ThinRule: View {
    var body: some View { Rectangle().fill(Newsprint.rule).frame(height: 0.75) }
}

private struct DoubleRule: View {
    var body: some View {
        VStack(spacing: 2) {
            Rectangle().fill(Newsprint.rule).frame(height: 2)
            Rectangle().fill(Newsprint.rule).frame(height: 0.75)
        }
    }
}
