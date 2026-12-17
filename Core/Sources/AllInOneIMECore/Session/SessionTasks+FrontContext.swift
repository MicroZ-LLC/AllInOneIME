import Foundation

// MARK: - What is in front: the web page, the window; what is attached: a screenshot

extension SessionTasks {
    /// A level-two request as the session starts it (`Composer.Effect.startConversion` and the like).
    public struct Request: Sendable {
        public var input: String
        /// UTF-16 ranges of XML-escaped prompt layers in `input` (from prompt construction), passed to `Redaction`.
        public var escapedLayers: [NSRange]
        /// The command (nil: improve).
        public var command: Command?
        /// The commands inside the text, run first (`CommandPlan`).
        public var plan: CommandPlan?
        /// Past any answer kept from before (`@question`'s re-ask).
        public var fresh: Bool
        /// `@reply`'s web page (`Prompt.replyMessageWithLayers(_:page:)` of nothing), added after its message once the
        /// commands inside it have run.
        public var replyPage: String
        public var replyPageEscapedLayers: [NSRange]
        /// `@reply`'s context (`Composer.replyContext`).
        public var replyContext: ReplyContext?
        /// `@question`'s conversation in the panel (`Composer.questionConversation`).
        public var conversation: QuestionConversation?
        /// Who the user is in the window in front whose text `@translate` or `@improve` works on
        /// (`Composer.yourNameForText`): said in its instructions (`Converter.told`).
        public var yourName: String

        public init(input: String, escapedLayers: [NSRange] = [], command: Command? = nil, plan: CommandPlan? = nil,
                    fresh: Bool = false, replyPage: String = "", replyPageEscapedLayers: [NSRange] = [],
                    replyContext: ReplyContext? = nil, conversation: QuestionConversation? = nil, yourName: String = "") {
            self.input = input
            self.escapedLayers = escapedLayers
            self.command = command
            self.plan = plan
            self.fresh = fresh
            self.replyPage = replyPage
            self.replyPageEscapedLayers = replyPageEscapedLayers
            self.replyContext = replyContext
            self.conversation = conversation
            self.yourName = yourName
        }
    }

    /// `@reply` prompt for a plan's combined intent plus its optional Chrome page, keeping all escaped-layer ranges.
    static func replyPlanPrompt(context: ReplyContext, intent: String, replyPage: String,
                                replyPageEscapedLayers: [NSRange]) -> PromptText {
        Prompt.replyMessageWithLayers(context.withIntent(intent))
            .appending(PromptText(replyPage, escapedLayers: replyPageEscapedLayers))
    }

    /// The web page (`PageSource.reader`): a blocking read of up to seconds, on a queue of its own rather than the pool
    /// (`offThePool`), answered even once the field is gone. Its id: what `TaskUpdate.page` answers.
    public func readPage(_ read: @escaping @Sendable () -> PageContext?) -> TaskID {
        start(nil) { post in post(.page(await Self.offThePool(read))) }
    }

    /// The window in front for request `id` (`SessionServices.frontContext`). `read` blocks (Accessibility, up to seconds):
    /// it runs off the pool (`offThePool`), waited for at most `FrontContext.timeout`, a screenshot's rule (one not over by
    /// then is left to end on its own). The answer: `TaskUpdate.front`. Only its kind and length are logged, never its text.
    public func readFront(_ read: @escaping @Sendable () throws -> FrontContext?, id: Int, focus: Int = 0) {
        let started = Date()
        start(nil) { post in
            do {
                let outcome = try await ScreenText.firstOf(seconds: FrontContext.timeout) {
                    await Self.offThePool { () -> Result<FrontContext?, FrontContextRefusal> in
                        do {
                            return .success(try read())
                        } catch let refusal as FrontContextRefusal {
                            return .failure(refusal)
                        } catch {
                            return .failure(.privateField)
                        }
                    }
                }
                let seconds = String(format: "%.2f", Date().timeIntervalSince(started))
                switch outcome {
                case let .success(context):
                    let length = context?.text(limit: .max).count ?? 0
                    Self.log.notice("front context \(id): \(context?.kind ?? "nothing readable"), \(length) chars in \(seconds)s")
                    post(.front(.read(context), request: id, focus: focus))
                case let .failure(refusal):
                    Self.log.notice("front context \(id): refused in \(seconds)s")
                    post(.front(.refused(refusal), request: id, focus: focus))
                }
            } catch {
                Self.log.notice("front context \(id): not read in time")
                post(.front(.timedOut, request: id, focus: focus))
            }
        }
    }

    /// The typing pause `id` waits for (`Composer.Effect.frontPause`): `seconds` (`SessionServices.frontPause`) without
    /// blocking anything, then `TaskUpdate.frontPaused`. A newer pause, or the draft's end, leaves it to end unheard: the
    /// composer answers only the one it waits for.
    public func frontPause(_ id: Int, after seconds: TimeInterval) {
        start(nil) { post in
            try? await Task.sleep(nanoseconds: UInt64(max(seconds, 0) * 1_000_000_000))
            post(.frontPaused(request: id))
        }
    }
    /// A screenshot pasted into the draft, read on the device (`ScreenText.recognize`) in `languages`, for request `id`.
    /// The image goes nowhere and isn't kept; the log has only how many lines were read.
    public func recognize(_ image: Data, id: Int, languages: [String], with recognizer: any TextRecognizer) {
        let started = Date()
        start(nil) { post in
            do {
                let (text, small) = try await ScreenText.recognizeWithImage(image, with: recognizer, languages: languages)
                Self.log.notice("screenshot \(id): \(text?.lineCount ?? 0) lines read in \(String(format: "%.2f", Date().timeIntervalSince(started)))s")
                post(.recognized(text, image: small, request: id))
            } catch {
                Self.log.notice("screenshot \(id): not read (\(String(describing: type(of: error))))")
                post(.recognitionFailed(error, request: id))
            }
        }
    }

    /// `work`'s result, worked out on a global queue: it blocks, and the pool's threads are few.
    static func offThePool<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: work()) }
        }
    }
}
