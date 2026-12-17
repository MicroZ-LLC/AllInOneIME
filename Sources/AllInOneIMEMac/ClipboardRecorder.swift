import AllInOneIMECore
import Foundation

// Clipboard history's recording on this Mac: what it reads of the clipboard and when it records a copy into the store
// (`ClipboardHistoryStore`, beside it).

/// Whether this app may read the clipboard now without the system asking the user (macOS 15.4:
/// `NSPasteboard.accessBehavior`, Privacy & Security → Paste from Other Apps), as told without asking.
public enum ClipboardAccess: String, Equatable, Sendable {
    /// Allow (or a macOS before 15.4, which never asks).
    case allowed
    /// Ask: each read asks first.
    case asks
    /// Never asked yet: the app isn't in Paste from Other Apps' list until a read has asked once.
    case notListed
    /// Deny.
    case denied
}

/// What clipboard history reads of a pasteboard (the general one, `SystemClipboard`; a test's fake): the change count
/// and `access`, which never ask the user; the types on it and its text, read only once `access` is `.allowed`.
public protocol ClipboardSource: AnyObject {
    var changeCount: Int { get }
    var access: ClipboardAccess { get }
    var types: [String] { get }
    /// Its plain text (rich text's too); nil: no text (an image, a colour), or none read (`SystemClipboard`: a copy made
    /// on an iPhone or another Mac).
    func text() -> String?
    /// The image on it, as PNG, where an image is what was copied (its first type an image's: a screenshot, Copy Image);
    /// nil otherwise (0.6.8.2).
    func image() -> ClipboardImage?
}

/// An image being made ready off the main thread (`ClipboardRecorder.imageWork`): what that came to, told from any thread,
/// and its adding to the store, on the main thread once: at its turn there, or earlier, as ⌃V's look finds it ready.
// Unchecked: `result` is behind the lock; `add` and `outcome` are used on the main thread only.
private final class PreparingImage: @unchecked Sendable {
    private let lock = NSLock()
    private var value: ClipboardHistoryStore.Prepared?
    /// Adds it to the store; nil once it has.
    var add: ((ClipboardHistoryStore.Prepared) -> ClipboardRecorder.Outcome)?
    /// What adding it came to (`imageQueued` until it has).
    private(set) var outcome = ClipboardRecorder.Outcome.imageQueued

    /// What making it ready came to; nil: not yet.
    var result: ClipboardHistoryStore.Prepared? { lock.withLock { value } }

    /// Made ready (on any thread): `prepared` kept, and handed on.
    func prepared(_ prepared: ClipboardHistoryStore.Prepared) -> ClipboardHistoryStore.Prepared {
        lock.withLock { value = prepared }
        return prepared
    }

    /// Added to the store, once (main thread).
    func added(_ prepared: ClipboardHistoryStore.Prepared) {
        guard let add else { return }
        self.add = nil
        outcome = add(prepared)
    }
}

/// A value handed back to the main thread it came from (unchecked: it is only ever used there).
private struct MainThreadOnly<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// The clipboard source handed to the reader's queue for one read (`ClipboardRecorder.readOffMain`; unchecked: its copies
/// are read there only, each through a connection of its own (one read at a time, but for one beside a read past its
/// time: `ClipboardReader`), and meanwhile the main thread reads only its change count and access, which
/// `SystemClipboard` asks AppKit for, never the reader's connection).
private struct ReadElsewhere: @unchecked Sendable {
    let value: ClipboardSource
    init(_ value: ClipboardSource) { self.value = value }
}

/// Records each copy into `store` (`poll`, on a timer): an image where one was copied (`ClipboardSource.image`; one over
/// `ClipboardHistoryImage.maxBytes` isn't), else the text copied, as `ClipboardSource.text` reads it, unless
/// reading it would ask the user (`access` not `.allowed`: nothing is read then, only the change count and the access,
/// which never ask), it was copied during secure input (a password field had the keys when it changed, or at the look
/// before), it was copied in a password manager (`PasswordManagers`: its app frontmost when it changed, or at the look
/// before: Keychain Access's Copy Password marks nothing), it is marked never to be kept (`neverRecorded`: password managers and clipboard tools mark theirs, as
/// TerminalPaste marks its own writes), it is neither an image nor text (a file, a colour) or was copied on an iPhone or
/// another Mac (Universal Clipboard: never read, `SystemClipboard.remoteType`), it is blank, or it is longer than
/// `ClipboardHistoryItem.maxLength`; nor the clipboard TerminalPaste puts back after its paste (`putBack`). Used on one
/// thread (the input method's main one).
public final class ClipboardRecorder {
    /// Why a change wasn't recorded.
    public enum Outcome: Equatable, Sendable {
        case unchanged, recorded
        case notAllowed, secureInput, marked, notText, blank, tooLong
        /// Copied in a password manager (`PasswordManagers`): its app was the frontmost when it changed, or at the look before.
        case passwordManager
        /// An image being made ready off the main thread (`imageWork`): recorded once it is.
        case imageQueued
        /// It couldn't be written (a full disk): nothing kept.
        case notSaved
        /// The newest kept already (a copy of it again).
        case same
        /// Being read off the main thread (`readLimit`): recorded, or skipped, once it is.
        case reading
        /// Not looked at yet: the settings are being read anew (`poll`'s `waiting`); looked at by a look after.
        case waiting
    }

    /// What a look read of a copy (`read`): what it is, as `poll` goes by it.
    enum Copied: Sendable {
        case marked, notText
        case image(ClipboardImage)
        case text(String)
    }

    /// Never recorded (nspasteboard.org's markers, which password managers and clipboard tools set, and the older ones of
    /// 1Password, KeeWeb and others, as `@reply`'s ⌃V leaves them alone too), nor a file (Finder's copy has its name as
    /// text).
    public static let neverRecorded: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
        "com.agilebits.onepassword", "de.petermaurer.TransientPasteboardType", "com.typeit4me.clipping", "Pasteboard generator type",
        "net.antelle.keeweb", "public.file-url",
    ]

    public let store: ClipboardHistoryStore
    let source: ClipboardSource
    /// Where images are made ready, one at a time (a later copy never overtakes an earlier one); as soon as the system can,
    /// as ⌃V's panel may be showing without one.
    static let imageQueue = DispatchQueue(label: "com.allinoneime.inputmethod.clipboard-images", qos: .userInitiated)
    /// Runs an image's preparation (its PNG, id, thumbnail and files: `ClipboardHistoryStore.prepare`) and hands its result
    /// to the second closure on the main thread: off the main thread by default, so a large copy never holds typing up;
    /// a test's runs it at once.
    public var imageWork: (@escaping @Sendable () -> ClipboardHistoryStore.Prepared, @escaping (ClipboardHistoryStore.Prepared) -> Void) -> Void = { prepare, done in
        // `done` runs on the main thread only, where the recorder is used; one image after another, in the order copied.
        let main = MainThreadOnly(done)
        ClipboardRecorder.imageQueue.async {
            let prepared = prepare()
            DispatchQueue.main.async { main.value(prepared) }
        }
    }
    /// Told on the main thread when a copy read off it (`readLimit`), or an image made ready off it, is kept after the look
    /// that found it returned: an open ⌃V panel shows its row anew (the input method's `ClipboardHistoryShared`).
    public var keptLater: (() -> Void)?
    /// How long a copy may take to be read, off the main thread (`ClipboardReader`: one read at a time): an app hands its
    /// data over only when it is read, and may be slow to (Excel, a remote desktop, a large image), which the main thread
    /// would wait for. Not read within it, the copy isn't recorded. Nil: read at once, on the calling thread (tests).
    public var readLimit: TimeInterval?
    /// A read off the main thread is under way, its time not up (`readLimit`): a later change waits for it, then is looked at.
    private var reading = false
    /// A look is under way (`poll`): an image kept within it (made ready at once, or ready as ⌃V looks) isn't told as kept
    /// later.
    private var looking = false
    /// The images being made ready, in the order copied, until each is added on the main thread.
    private var preparing: [PreparingImage] = []
    let secureInput: () -> Bool
    /// The frontmost app's bundle id (nil: none known).
    let frontmostApp: () -> String?
    let now: () -> Date
    /// The change count last looked at (nil: none yet: what's on the clipboard is recorded at the first look, at launch),
    /// and whether secure input was on then.
    private var seen: Int?
    private var wasSecure = false
    /// Whether a password manager was the frontmost app at the last look.
    private var wasInPasswordManager = false
    /// The access as told at the last change.
    public private(set) var access: ClipboardAccess
    /// The change count of the copy the store has as its newest (recorded, or the newest already); nil: none since launch.
    private var newestSeen: Int?

    /// Whether what's on the clipboard now is the store's newest copy, unchanged since (the change count only: never asks).
    public var clipboardIsNewest: Bool { newestSeen != nil && newestSeen == source.changeCount }

    public init(source: ClipboardSource, store: ClipboardHistoryStore, secureInput: @escaping () -> Bool,
                frontmostApp: @escaping () -> String?, now: @escaping () -> Date = Date.init) {
        self.source = source
        self.store = store
        self.secureInput = secureInput
        self.frontmostApp = frontmostApp
        self.now = now
        access = source.access
    }

    /// A look at the clipboard: a change since the last recorded (`limit`: how many are kept), its change count and access
    /// looked at here, what was copied read off the main thread with `readLimit` (`ClipboardReader`, never AppKit's object
    /// for the pasteboard, which isn't safe from two threads; `reading` until it is in), else here; its file written off
    /// the main thread after (`ClipboardHistoryStore`). An image copied is made ready off the main thread (`imageWork`)
    /// and kept once it is (`imageQueued` until then). `quick`: the look of a panel about to show (⌃V), which never waits: images made ready
    /// by then, their turn on the main thread not come yet, kept now; one still being made ready is kept, and the panel
    /// shown anew, once it is (`keptLater`): meanwhile the panel offers the image on the clipboard.
    ///
    /// A change seen while a read is under way, or while the settings are being read anew (`waiting`: the history may
    /// just have been turned off), is looked at by a later look; but one made during secure input or in a password
    /// manager is skipped at once, at the first look that sees it, as ever: looked at later, it would go by whether secure
    /// input is on then.
    @discardableResult
    public func poll(limit: Int, quick: Bool = false, waiting: Bool = false) -> Outcome {
        let secure = secureInput()
        let inPasswordManager = PasswordManagers.contains(frontmostApp())
        looking = true
        defer { (wasSecure, wasInPasswordManager, looking) = (secure, inPasswordManager, false) }
        let count = source.changeCount
        guard count != seen else {
            if quick { addReady() }
            return reading ? .reading : .unchanged
        }
        let later = reading || waiting
        if !later {
            seen = count
            access = source.access
            guard access == .allowed else { return .notAllowed }
        }
        guard !secure, !wasSecure else {
            seen = count
            return .secureInput
        }
        guard !inPasswordManager, !wasInPasswordManager else {
            seen = count
            return .passwordManager
        }
        guard !later else {
            if quick { addReady() }
            return reading ? .reading : .waiting
        }
        guard let readLimit else { return record(Self.read(source), count: count, date: nil, limit: limit, quick: quick) }
        readOffMain(count: count, limit: limit, within: readLimit)
        return .reading
    }

    /// What was copied, as a look reads it from `source`: its types first (a marked copy's text is never read), then an
    /// image, then its text.
    static func read(_ source: ClipboardSource) -> Copied {
        guard Set(source.types).isDisjoint(with: neverRecorded) else { return .marked }
        if let image = source.image() { return .image(image) }
        return source.text().map(Copied.text) ?? .notText
    }

    /// The copy at change count `count` read off the main thread (on `ClipboardReader`'s queue), then recorded on it as
    /// `poll` records one, as copied now; not where it wasn't read within `seconds`, something else was copied meanwhile
    /// (the next look reads that one), or the history was cleared or turned off. A text kept is told as kept later
    /// (`keptLater`; an image is as it is kept). `reading` until the read ends or its time is up: a look meanwhile starts
    /// no other read behind it. One that hangs (a frozen app's) holds nothing up after that: a later copy is read beside
    /// it (`ClipboardReader`), and what it reads at last is dropped.
    private func readOffMain(count: Int, limit: Int, within seconds: TimeInterval) {
        reading = true
        let (source, date, generation) = (ReadElsewhere(source), now(), store.generation)
        let recorded = MainThreadOnly { [weak self] (copied: Copied?) in
            guard let self else { return }
            reading = false
            guard let copied, self.source.changeCount == count, store.generation == generation else { return }
            if record(copied, count: count, date: date, limit: limit, quick: false) == .recorded, case .text = copied { keptLater?() }
        }
        // What was read, or nil at `seconds` if it isn't by then (never read at all where its turn hadn't come).
        ClipboardReader.read(within: seconds, { Self.read(source.value) }) { copied in
            DispatchQueue.main.async { recorded.value(copied) }
        }
    }

    /// `copied` (at change count `count`) recorded, as `poll` records a copy: as copied at `date`, or now.
    private func record(_ copied: Copied, count: Int, date: Date?, limit: Int, quick: Bool) -> Outcome {
        switch copied {
        case .marked:
            return .marked
        case .notText:
            return .notText
        case let .image(image):
            let (store, date, generation) = (store, date ?? now(), store.generation)
            let preparing = PreparingImage()
            preparing.add = { [weak self] prepared in
                guard let self else { return .imageQueued }
                self.preparing.removeAll { $0 === preparing }
                return self.keep(prepared, count: count, date: date, limit: limit, generation: generation)
            }
            self.preparing.append(preparing)
            imageWork({ preparing.prepared(store.prepare(image)) }) { preparing.added($0) }
            if quick { addReady() }
            return preparing.outcome
        case let .text(text):
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .blank }
            guard text.utf16.count <= ClipboardHistoryItem.maxLength * 4, text.count <= ClipboardHistoryItem.maxLength else { return .tooLong }
            newestSeen = count
            return store.record(text, at: date ?? now(), limit: limit) ? .recorded : .same
        }
    }

    /// An image made ready off the main thread, copied at `date` (change count `count`), kept (`limit` at most), unless the
    /// history was cleared or turned off since (`generation`); told as kept later where no look is under way (`keptLater`).
    private func keep(_ prepared: ClipboardHistoryStore.Prepared, count: Int, date: Date, limit: Int, generation: Int) -> Outcome {
        // Cleared or turned off meanwhile: not kept.
        if case let .ready(ready) = prepared, store.generation != generation {
            store.discard(ready)
            return .imageQueued
        }
        switch prepared {
        case let .ready(ready):
            // The newest still on the clipboard only if nothing was copied since.
            if source.changeCount == count { newestSeen = count }
            guard store.add(ready, at: date, limit: limit) else { return .same }
            if !looking { keptLater?() }
            return .recorded
        case .tooLarge:
            return .tooLong
        case .notSaved:
            return .notSaved
        }
    }

    /// The images made ready by now added, in the order copied, not at their turn on the main thread (⌃V's look: never
    /// waited for).
    private func addReady() {
        for image in preparing {
            guard let prepared = image.result else { break }
            image.added(prepared)
        }
    }

    /// What's on the clipboard now is never recorded, only a copy made after it (Clear History, the history turned off
    /// and on again): its change count is remembered as looked at, which never asks.
    public func forget() {
        seen = source.changeCount
        newestSeen = nil
    }

    /// The clipboard put back at change count `count` as it was at `was`, after a paste of ours (`TerminalPaste`): never
    /// recorded as a new copy, where `was` was looked at already (recorded, or skipped: copied during secure input, before
    /// Clear History); the store's newest still, if it was. Not looked at yet: the next look takes it as it would have.
    public func putBack(at count: Int, asAt was: Int) {
        guard let seen, seen >= was else { return }
        self.seen = count
        if newestSeen == was { newestSeen = count }
    }
}
