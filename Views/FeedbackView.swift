import SwiftUI

/// Feedback tab: a Title + Message form whose "Send via WhatsApp" button opens a
/// chat with the support number, already filled in.
struct FeedbackView: View {
    @Environment(\.openURL) private var openURL

    /// +65 8866 6375, in the form wa.me expects (no "+" or spaces).
    private let whatsAppNumber = "6588666375"

    @State private var title = ""
    @State private var message = ""
    @FocusState private var focusedField: Field?

    private enum Field { case title, message }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedMessage: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSend: Bool { !trimmedTitle.isEmpty || !trimmedMessage.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("We'd love your feedback on LahLah Note. Send it over WhatsApp and we'll get back to you.")
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Title").font(.headline)
                        TextField("Title", text: $title, prompt: Text("e.g. Feature request"))
                            .focused($focusedField, equals: .title)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .message }
                            .padding(14)
                            .brandCard()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Message").font(.headline)
                        TextEditor(text: $message)
                            .focused($focusedField, equals: .message)
                            .scrollContentBackground(.hidden)
                            .frame(height: 200)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .overlay(alignment: .topLeading) {
                                if message.isEmpty {
                                    Text("Your message…")
                                        .foregroundStyle(Color(.placeholderText))
                                        .padding(14)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                            }
                            .brandCard()
                            .accessibilityLabel("Message")
                    }

                    Button(action: send) {
                        Label("Send via WhatsApp", systemImage: "paperplane.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InkButtonStyle())
                    .disabled(!canSend)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .brandBackground()
            .navigationTitle("Feedback")
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                }
            }
        }
    }

    /// Opens WhatsApp through its wa.me link, which works with or without the app.
    /// The text stays in the form in case the person comes back without sending.
    private func send() {
        focusedField = nil
        var text = "LahLah Note feedback\n"
        if !trimmedTitle.isEmpty { text += "*\(trimmedTitle)*\n" }
        text += trimmedMessage

        var link = URLComponents()
        link.scheme = "https"
        link.host = "wa.me"
        link.path = "/\(whatsAppNumber)"
        // URLComponents leaves "+" as is, and WhatsApp would read it as a space.
        link.queryItems = [URLQueryItem(name: "text", value: text)]
        link.percentEncodedQuery = link.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        if let url = link.url { openURL(url) }
    }
}
