import AppKit
import SwiftUI

/// What the bubble by the pointer shows.
enum BubbleContent: Equatable {
    /// Shown only if reading takes a moment.
    case reading
    /// The question, the answer, a decimal or a note under it, and what ⌘C copies.
    case answer(sum: String, answer: String, detail: String?, copy: String, math: [MathLine] = [])
    /// What to do next towards the answer, with this many moves made, and where that's got to.
    case step(question: String, lesson: Lesson, done: Int)
    case problem(sum: String, message: String)
    case message(symbol: String, title: String, detail: String)
    /// Several separate problems, each with its answer; ⌘C copies them all.
    case list(rows: [BubbleRow], copy: String)
}

struct BubbleRow: Hashable {
    var question: String
    var answer: String
    /// The one nearest the pointer.
    var isNearest: Bool
}

/// What can be pressed in the bubble.
enum BubbleButton: Hashable {
    case next, answer, steps

    var title: String {
        switch self {
        case .next: "Next step"
        case .answer: "Answer"
        case .steps: "Show steps"
        }
    }
}

/// A small dark, semi-transparent bubble by what was read. An answer stays for as long as you're
/// reading it: once you scroll or change app, it goes a few seconds later. A question with a method
/// can start with what to do next, a move at a time, and the answer after. A click elsewhere, its ✕ or
/// Esc closes it, dragging it moves it and keeps it there, clicking it opens the working, and ⌘C copies the
/// answer. It never takes the focus from the app you're in.
@MainActor
final class AnswerBubble {
    /// Told when there is (or stops being) an answer on screen to copy with ⌘C.
    var onCopyAvailable: ((Bool) -> Void)?
    /// Told when there is (or stops being) a bubble for Esc to close.
    var onCloseAvailable: ((Bool) -> Void)?
    /// Told of each answer shown, for the history.
    var onAnswer: ((BubbleContent) -> Void)?
    /// Told when the bubble starts to go, however it goes: its time is up, it's clicked, or
    /// it's put away.
    var onHide: (() -> Void)?
    /// The least time a bubble stays. Set while what was made out is drawn over the screen
    /// (Settings, Debug), so a short message doesn't take the drawing away with it too soon.
    var minimumSeconds: Double = 0

    private var content: BubbleContent = .reading
    private var isCopied = false
    private var panel: NSPanel?
    private var surface: BubbleSurface?
    private var hosting: NSHostingView<BubbleView>?
    /// Measures exactly what's about to be shown, at a set maximum width, so a long sum is cut
    /// short in the middle.
    private let measurer = NSHostingController(rootView: BubbleView(content: .reading, isCopied: false))
    private let rows = RowPlaces()
    /// Opens the working, at the problem that was clicked in a list.
    private var clickAction: ((Int?) -> Void)?
    /// The way to the answer, if there's one to show, and the answer it leads to.
    private var lesson: BubbleLesson?
    private var answer: BubbleContent?
    /// Every move has been seen: there are no more steps to offer.
    private var hasLearned = false
    private let buttons = ButtonPlaces()
    private var hoveredButton: BubbleButton?
    private var isHoveringClose = false
    /// The last button pressed, so that a double-click on it is one press.
    private var pressed: BubbleButton?
    /// The steps were asked for, so going on to the answer isn't skipping them.
    private var hasAskedForSteps = false
    /// The room the biggest of the steps takes. They're all put at the foot of that much, so that
    /// the buttons stay under the pointer.
    private var stepRoom: CGSize?
    /// Where it was put, to put it there again as it changes size.
    private var anchor: (point: CGPoint, area: CGRect?) = (.zero, nil)
    /// Whether there's a bubble up: not one that's fading away.
    private var isShowing = false
    private var isHovered = false
    private var hoveredRow: Int?
    /// It's been dragged somewhere: it stays there until it's closed.
    private var isKept = false
    /// You've clicked or scrolled somewhere else since it appeared.
    private var hasMovedOn = false
    private var hasScrolledAway = false
    /// How long it stays after that.
    private var seconds: Double = 5
    private var shownAt = Date.distantPast
    /// When its time started: as it appeared, or for an answer, once you'd moved on.
    private var countsFrom = Date.distantPast
    private var hideTask: Task<Void, Never>?
    private var readingTask: Task<Void, Never>?
    private var copiedTask: Task<Void, Never>?
    private var clicksElsewhere: Any?
    private var clicksInOurs: Any?
    private var appSwitches: NSObjectProtocol?
    /// Changes with every show, so a fade-out that finishes late doesn't hide a newer bubble.
    private var generation = 0

    /// Makes the window now, so that it exists for ScreenCaptureKit to leave out of captures.
    func preload() {
        _ = panel ?? makePanel()
    }

    /// Called as reading starts: puts the last answer away, and shows "Reading" if this one takes
    /// more than a moment. That stays until there's an answer, however long it takes.
    func prepare(at point: CGPoint, beside area: CGRect? = nil) {
        hide()
        readingTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            self?.present(.reading, at: point, beside: area, for: 0, action: nil)
        }
    }

    /// `lesson`: the steps to `content`, an answer, to show before it or when they're asked for.
    func show(_ content: BubbleContent, lesson: BubbleLesson? = nil, at point: CGPoint, beside area: CGRect? = nil, for seconds: Double,
              action: ((Int?) -> Void)? = nil) {
        readingTask?.cancel()
        readingTask = nil
        onAnswer?(content)
        var first = content
        if let lesson, lesson.isFirst { first = .step(question: lesson.question, lesson: lesson.lesson, done: 0) }
        present(first, lesson: lesson, answer: content, at: point, beside: area, for: max(seconds, minimumSeconds), action: action)
    }

    /// Copies the answer, if there is one, and says so for a moment. Asking for it is asking to see it.
    func copy() {
        if isShowing, case .step = content { press(.answer) }
        guard isShowing, let text = copyText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        isCopied = true
        refresh()
        copiedTask?.cancel()
        copiedTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, let self else { return }
            self.isCopied = false
            self.refresh()
        }
    }

    func hide() {
        readingTask?.cancel()
        readingTask = nil
        hideTask?.cancel()
        copiedTask?.cancel()
        guard isShowing, let panel else { return }
        isShowing = false
        isHovered = false
        hoveredRow = nil
        stopWatching()
        updateKeys()
        onHide?()
        generation += 1
        let shown = generation
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == shown else { return }
                panel.orderOut(nil)
            }
        }
    }

    private var copyText: String? {
        switch content {
        case .answer(_, _, _, let text, _), .list(_, let text): text
        case .step: if case .answer(_, _, _, let text, _) = answer { text } else { nil }
        default: nil
        }
    }

    /// Whether it's something to read for as long as you like, not a passing message.
    private var isAnswer: Bool {
        switch content {
        case .answer, .step, .list, .problem: true
        case .reading, .message: false
        }
    }

    private func present(_ content: BubbleContent, lesson: BubbleLesson? = nil, answer: BubbleContent? = nil, at point: CGPoint, beside area: CGRect?,
                         for seconds: Double, action: ((Int?) -> Void)?) {
        generation += 1
        let shown = generation
        let panel = panel ?? makePanel()
        let wasShowing = isShowing
        self.content = content
        self.seconds = seconds
        clickAction = action
        isShowing = true
        isCopied = false
        isKept = false
        hasMovedOn = false
        hasScrolledAway = false
        hoveredRow = nil
        hoveredButton = nil
        isHoveringClose = false
        self.lesson = lesson
        self.answer = answer
        hasLearned = false
        hasAskedForSteps = false
        pressed = nil
        anchor = (point, area)
        stepRoom = lesson.map(room)
        if case .list(let listed, _) = content { rows.count = listed.count } else { rows.count = 0 }
        shownAt = Date()
        countsFrom = shownAt
        hideTask?.cancel()
        copiedTask?.cancel()

        let size = measure(content)
        let (frame, side) = place(size, of: content)
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || DemoStage.isFilming
        if wasShowing {
            // From "Reading" to the answer: the same bubble, grown to fit it.
            surface?.fadeContent()
        } else {
            // (Whatever's left of the last one's fade-out stops here.)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                panel.animator().alphaValue = 0
            }
            panel.setFrame(still ? frame : frame.offsetBy(dx: -side.dx * 6, dy: -side.dy * 6), display: false)
        }
        refresh()
        surface?.setContentSize(size)
        if still { panel.setFrame(frame, display: true) }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
            panel.animator().alphaValue = 1
            if !still { panel.animator().setFrame(frame, display: true) }
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // Whatever got in the way, it's there to be seen.
                guard let self, self.isShowing, self.generation == shown, !self.isKept else { return }
                panel.alphaValue = 1
                panel.setFrame(frame, display: true)
                panel.invalidateShadow()
            }
        }
        isHovered = !DemoStage.isFilming && frame.contains(NSEvent.mouseLocation)
        if isHovered { refresh() }
        watchForMovingOn()
        updateKeys()
        scheduleHide()
    }

    /// Starts the count towards going away, if it should be going.
    private func scheduleHide(atLeast least: Double = 0) {
        hideTask?.cancel()
        guard isShowing, !isHovered, !isKept, content != .reading else { return }
        // (A README clip has no one clicking elsewhere: there an answer just has its time.)
        guard !isAnswer || hasMovedOn || DemoStage.isFilming else { return }
        // (What's left of its time, if the pointer only came across it.)
        let wait = max(least, countsFrom.addingTimeInterval(isBeingTried ? max(seconds, 60) : seconds).timeIntervalSinceNow)
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    // MARK: Moving on

    /// Notices a click or a scroll somewhere else, or a change of app: you're getting on with
    /// something. Only while there's a bubble up.
    private func watchForMovingOn() {
        guard clicksElsewhere == nil, !DemoStage.isFilming else { return }
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .scrollWheel]
        clicksElsewhere = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
            MainActor.assumeIsolated { self?.movedOn(by: event) }
        }
        // (The one above isn't told of what goes to MathPeek's own windows, the working or Settings.)
        clicksInOurs = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            MainActor.assumeIsolated {
                if let self, event.window !== self.panel { self.movedOn(by: event) }
            }
            return event
        }
        appSwitches = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.movedOn(by: nil) }
        }
    }

    private func stopWatching() {
        if let clicksElsewhere { NSEvent.removeMonitor(clicksElsewhere) }
        if let clicksInOurs { NSEvent.removeMonitor(clicksInOurs) }
        clicksInOurs = nil
        if let appSwitches { NSWorkspace.shared.notificationCenter.removeObserver(appSwitches) }
        clicksElsewhere = nil
        appSwitches = nil
    }

    /// A step is up, and you've gone to another app without clicking: to your notes, say.
    /// It stays a while longer then, to be worked from. Scrolling away from it is leaving it.
    private var isBeingTried: Bool {
        if case .step = content { !hasScrolledAway } else { false }
    }

    /// `event`: nil for a change of app.
    private func movedOn(by event: NSEvent?) {
        guard isShowing, content != .reading else { return }
        let isSoon = Date().timeIntervalSince(shownAt) < 0.5
        switch event?.type {
        case .scrollWheel:
            // (Not a scroll that was going when it appeared, or the page coasting after one.)
            guard let event, event.momentumPhase.isEmpty, event.phase.isEmpty ? !isSoon : event.phase.contains(.began) else { return }
        case .leftMouseDown, .rightMouseDown:
            // (Nor the second click of a double-click on a highlight.)
            if let event, isSoon, event.clickCount > 1 { return }
            // A click elsewhere closes it, unless it's been dragged somewhere to keep.
            if !isKept { return hide() }
        default:
            if isSoon { return }
        }
        // (Leaving it isn't always noticed, with the button held down.)
        if isHovered, let panel, !panel.frame.contains(NSEvent.mouseLocation) { hovered(at: nil) }
        let isLeaving = event?.type == .scrollWheel && isBeingTried && hasMovedOn
        if event?.type == .scrollWheel { hasScrolledAway = true }
        guard !hasMovedOn || isLeaving else { return }
        hasMovedOn = true
        countsFrom = Date()
        updateKeys()
        if isAnswer { scheduleHide() }
    }

    /// ⌘C and Esc are the bubble's while it's what you're looking at, and go back to the app
    /// you're in once you've moved on (or until the pointer is on the bubble again).
    private func updateKeys() {
        let isInUse = isShowing && (isHovered || !hasMovedOn)
        onCloseAvailable?(isInUse)
        onCopyAvailable?(isInUse && copyText != nil)
    }

    // MARK: Where it goes

    private func measure(_ content: BubbleContent) -> CGSize {
        measurer.rootView = BubbleView(content: content, isCopied: false, buttons: buttons(for: content))
        let fitting = measurer.sizeThatFits(in: CGSize(width: 460, height: 2000))
        return CGSize(width: ceil(fitting.width), height: ceil(fitting.height))
    }

    /// What the biggest of the steps needs.
    private func room(for lesson: BubbleLesson) -> CGSize {
        var room = CGSize.zero
        for done in lesson.lesson.moves.indices {
            let size = measure(.step(question: lesson.question, lesson: lesson.lesson, done: done))
            room = CGSize(width: max(room.width, size.width), height: max(room.height, size.height))
        }
        return room
    }

    /// Next to what was read, without covering it: to its right, else under it, over it or to its
    /// left, whichever has the room. With nothing but a point to go by, below and to the right of
    /// that. Also which way it is from there.
    /// Where something goes for what was last read.
    private func place(_ size: CGSize, of content: BubbleContent) -> (CGRect, side: CGVector) {
        guard case .step = content, let stepRoom else { return place(size, at: anchor.point, beside: anchor.area) }
        let (room, side) = place(stepRoom, at: anchor.point, beside: anchor.area)
        return (CGRect(origin: room.origin, size: size), side)
    }

    private func place(_ size: CGSize, at point: CGPoint, beside area: CGRect?) -> (CGRect, side: CGVector) {
        // The screen the point is on, or nearest: at the very edge it's on none.
        func distance(_ frame: CGRect) -> CGFloat {
            hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
        }
        let screen = NSScreen.screens.min { distance($0.frame) < distance($1.frame) }
        // A README clip's bubble keeps to its stage, which is on no screen.
        let visible = DemoStage.isFilming ? DemoStage.frame
            : screen?.visibleFrame.insetBy(dx: 6, dy: 6) ?? CGRect(origin: .zero, size: CGSize(width: 10_000, height: 10_000))
        func within(_ origin: CGPoint) -> CGRect {
            CGRect(x: max(min(origin.x, visible.maxX - size.width), visible.minX), y: max(min(origin.y, visible.maxY - size.height), visible.minY),
                   width: size.width, height: size.height)
        }
        let gap: CGFloat = 14
        if let area = area?.intersection(visible), !area.isNull {
            // ("Reading" goes where an answer will have room, so it doesn't change sides.)
            let room = CGSize(width: max(size.width, 240), height: max(size.height, 100))
            let along = max(min(point.x - size.width / 2, area.maxX - size.width), area.minX)
            if area.maxX + gap + room.width <= visible.maxX {
                return (within(CGPoint(x: area.maxX + gap, y: area.midY - size.height / 2)), CGVector(dx: 1, dy: 0))
            }
            if area.minY - gap - room.height >= visible.minY {
                return (within(CGPoint(x: along, y: area.minY - gap - size.height)), CGVector(dx: 0, dy: -1))
            }
            if area.maxY + gap + room.height <= visible.maxY {
                return (within(CGPoint(x: along, y: area.maxY + gap)), CGVector(dx: 0, dy: 1))
            }
            if area.minX - gap - room.width >= visible.minX {
                return (within(CGPoint(x: area.minX - gap - size.width, y: area.midY - size.height / 2)), CGVector(dx: -1, dy: 0))
            }
        }
        var origin = CGPoint(x: point.x + gap, y: point.y - gap - size.height)
        if origin.x + size.width > visible.maxX { origin.x = point.x - gap - size.width }
        let isUnder = origin.y >= visible.minY
        if !isUnder { origin.y = point.y + gap }
        return (within(origin), CGVector(dx: 0, dy: isUnder ? -1 : 1))
    }

    private func makePanel() -> NSPanel {
        // Not deferred: the window exists from the start, so captures can leave it out.
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 100, height: 50),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // As high as the picker, so whatever the highlights showed over, the answer does too.
        panel.level = .screenSaver
        panel.canHide = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.appearance = NSAppearance(named: .darkAqua)

        let hosting = PassThroughHostingView(rootView: BubbleView(content: content, isCopied: false))
        hosting.sizingOptions = []
        let surface = BubbleSurface(frame: CGRect(x: 0, y: 0, width: 100, height: 50), content: hosting)
        surface.onClick = { [weak self] point, count in self?.clicked(at: point, count: count) }
        surface.onHover = { [weak self] point in self?.hovered(at: point) }
        surface.onDrag = { [weak self] in self?.dragged() }
        panel.contentView = surface
        if DemoStage.isFilming { DemoStage.withoutGlass(panel) }

        self.panel = panel
        self.surface = surface
        self.hosting = hosting
        return panel
    }

    // MARK: The steps

    private func buttons(for content: BubbleContent) -> [BubbleButton] {
        switch content {
        case .step(_, let lesson, let done): done < lesson.moves.count - 1 ? [.next, .answer] : [.answer]
        case .answer: lesson != nil && !hasLearned ? [.steps] : []
        default: []
        }
    }

    private func press(_ button: BubbleButton) {
        guard let lesson, let answer else { return }
        switch (button, content) {
        case (.next, .step(let question, let steps, let done)):
            if done == 0 { lesson.onUse(.followed) }
            change(to: .step(question: question, lesson: steps, done: done + 1))
        case (.answer, .step(_, let steps, let done)):
            // (No time to have read it, let alone tried it: it was the answer that was wanted.)
            if done == 0, !hasAskedForSteps { lesson.onUse(Date().timeIntervalSince(shownAt) < 8 ? .skipped : .followed) }
            if done == steps.moves.count - 1 { hasLearned = true }
            change(to: answer)
        case (.steps, .answer):
            hasAskedForSteps = true
            lesson.onUse(.asked)
            change(to: .step(question: lesson.question, lesson: lesson.lesson, done: 0))
        default:
            break
        }
    }

    /// Shows something else in the same bubble, for as long as you're reading that.
    private func change(to content: BubbleContent) {
        guard isShowing, let panel else { return }
        generation += 1
        let shown = generation
        let wasStep = if case .step = self.content { true } else { false }
        self.content = content
        hasMovedOn = false
        hasScrolledAway = false
        hoveredButton = nil
        isHoveringClose = false
        hideTask?.cancel()
        let size = measure(content)
        var frame = place(size, of: content).0
        // (The answer comes up where the steps were, still under the pointer.)
        if wasStep, let stepRoom, size.width <= stepRoom.width, size.height <= stepRoom.height { frame.origin = place(stepRoom, at: anchor.point, beside: anchor.area).0.origin }
        if isKept {
            // Where you put it, as far as there's room on that screen.
            frame = CGRect(origin: panel.frame.origin, size: size)
            if let visible = panel.screen?.visibleFrame.insetBy(dx: 6, dy: 6) {
                frame.origin.x = max(min(frame.minX, visible.maxX - size.width), visible.minX)
                frame.origin.y = max(min(frame.minY, visible.maxY - size.height), visible.minY)
            }
        }
        surface?.fadeContent()
        refresh()
        surface?.setContentSize(size)
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || DemoStage.isFilming
        NSAnimationContext.runAnimationGroup { context in
            context.duration = still || frame == panel.frame ? 0 : 0.18
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
            panel.animator().setFrame(frame, display: true)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isShowing, self.generation == shown else { return }
                panel.invalidateShadow()
                // (What's under the pointer now, and whether it still is over the bubble.)
                let pointer = NSEvent.mouseLocation
                self.hovered(at: panel.frame.contains(pointer) ? CGPoint(x: pointer.x - panel.frame.minX, y: panel.frame.maxY - pointer.y) : nil)
            }
        }
        updateKeys()
        scheduleHide()
    }

    // MARK: The pointer

    /// Presses a button, or opens the working, or whatever the message offers. `point`: from the
    /// bubble's top left.
    private func clicked(at point: CGPoint, count: Int = 1) {
        guard isShowing, let panel else { return }
        if isOnClose(point) {
            hide()
        } else if let pressed, count > 1, buttons.button(at: point, of: buttons(for: content)) != pressed {
            // The second click of a double-click, on what has come up in the button's place.
            return
        } else if let button = buttons.button(at: point, of: buttons(for: content)) {
            pressed = button
            press(button)
        } else if case .step(_, let steps, let done) = content, let lesson {
            hide()
            lesson.open(steps.steps(after: done))
        } else if let clickAction {
            let row = rows.row(at: point)
            hide()
            clickAction(row)
        } else if copyText != nil {
            copy()
        } else if content != .reading {
            hide()
        }
    }

    /// The ✕ in the corner, with some room around it. ("Reading" is only passing.)
    private func isOnClose(_ point: CGPoint) -> Bool {
        guard let panel, content != .reading else { return false }
        return point.x > panel.frame.width - 24 && point.y < 24
    }

    /// Moved out of the way, or to where it's wanted: it stays there.
    private func dragged() {
        guard isShowing, !isKept else { return }
        isKept = true
        hideTask?.cancel()
        refresh()
    }

    /// Where the bubble is while it shows, for a README clip's pointer to find it.
    var demoFrame: CGRect? {
        guard let panel, isShowing, panel.isVisible, panel.alphaValue > 0 else { return nil }
        return panel.frame
    }

    /// A README clip's pointer is drawn by the recording: this says where it is, as the real
    /// pointer coming onto the bubble and leaving it would.
    func demoPointer(_ point: CGPoint) {
        let frame = demoFrame
        let inside = frame?.contains(point) ?? false
        if inside != isHovered { hovered(at: inside ? frame.map { CGPoint(x: point.x - $0.minX, y: $0.maxY - point.y) } : nil) }
    }

    /// Redraws the bubble for what it's showing now.
    private func refresh() {
        hosting?.rootView = BubbleView(content: content, isCopied: isCopied, opens: isHovered && clickAction != nil,
                                       isOnClose: isHoveringClose, hoveredRow: hoveredRow, rows: rows,
                                       buttons: buttons(for: content), hoveredButton: hoveredButton, places: buttons)
    }

    /// The bubble stays while the pointer is on it, and shows that a click opens the working.
    /// Nil once the pointer has left it.
    private func hovered(at point: CGPoint?) {
        guard isShowing else { return }
        let row = clickAction == nil ? nil : point.flatMap(rows.row)
        let button = point.flatMap { buttons.button(at: $0, of: buttons(for: content)) }
        let inside = point != nil, onClose = point.map(isOnClose) ?? false
        guard inside != isHovered || row != hoveredRow || button != hoveredButton || onClose != isHoveringClose else { return }
        let hasChanged = inside != isHovered
        isHovered = inside
        hoveredRow = row
        hoveredButton = button
        isHoveringClose = onClose
        refresh()
        guard hasChanged else { return }
        updateKeys()
        if inside { hideTask?.cancel() } else { scheduleHide(atLeast: 1.5) }
    }
}

/// Where each problem of a list is in the bubble, from its top left.
@MainActor
final class RowPlaces {
    var places: [Int: CGRect] = [:]
    /// How many rows the list showing has. (A longer one before it leaves its places behind.)
    var count = 0

    func row(at point: CGPoint) -> Int? {
        places.first { $0.key < count && $0.value.insetBy(dx: 0, dy: -3).contains(point) }?.key
    }
}

/// Where each button is in the bubble, from its top left.
@MainActor
final class ButtonPlaces {
    var places: [BubbleButton: CGRect] = [:]

    /// (One that isn't showing any more leaves its place behind.)
    func button(at point: CGPoint, of showing: [BubbleButton]) -> BubbleButton? {
        showing.first { places[$0]?.insetBy(dx: -3, dy: -5).contains(point) == true }
    }
}

/// The bubble's background: dark and semi-transparent, like the working window. It takes the
/// clicks for the whole bubble, moves it when it's dragged, and notices the pointer.
private final class BubbleSurface: NSView {
    /// These say where, from the bubble's top left.
    /// Where, and which click of a double-click it is.
    var onClick: ((CGPoint, Int) -> Void)?
    var onHover: ((CGPoint?) -> Void)?
    var onDrag: (() -> Void)?
    private let content: NSView
    /// The tint over the material, and the edge. It's as big as the bubble while that grows; what's
    /// in it is laid out at its full size from the start, so that nothing moves about.
    private let tint: NSView
    private var trackingArea: NSTrackingArea?
    private var press: (pointer: CGPoint, origin: CGPoint)?
    private var isDragging = false

    init(frame: CGRect, content: NSView) {
        self.content = content
        tint = NSView(frame: CGRect(origin: .zero, size: frame.size))
        super.init(frame: frame)
        let material = NSVisualEffectView(frame: bounds)
        material.material = .hudWindow
        material.blendingMode = .behindWindow
        material.state = .active
        material.maskImage = Self.roundedMask(radius: BubbleView.cornerRadius)
        material.autoresizingMask = [.width, .height]
        tint.autoresizingMask = [.width, .height]
        tint.wantsLayer = true
        tint.layer?.backgroundColor = BubbleView.tint
        tint.layer?.cornerRadius = BubbleView.cornerRadius
        tint.layer?.masksToBounds = true
        tint.layer?.borderWidth = 1
        tint.layer?.borderColor = CGColor(gray: 1, alpha: 0.12)
        content.wantsLayer = true
        // Its top left corner stays where it is.
        content.autoresizingMask = [.minYMargin, .maxXMargin]
        tint.addSubview(content)
        material.addSubview(tint)
        addSubview(material)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setContentSize(_ size: CGSize) {
        content.frame = CGRect(x: 0, y: tint.bounds.height - size.height, width: size.width, height: size.height)
    }

    /// What's shown next fades in over what's there.
    func fadeContent() {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.15
        content.layer?.add(fade, forKey: "content")
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    /// Clicks anywhere on the bubble come here, not to the views inside it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func fromTopLeft(_ event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: point.x, y: bounds.height - point.y)
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        press = (NSEvent.mouseLocation, window.frame.origin)
        isDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press, let window else { return }
        let pointer = NSEvent.mouseLocation
        let moved = CGSize(width: pointer.x - press.pointer.x, height: pointer.y - press.pointer.y)
        if !isDragging {
            guard hypot(moved.width, moved.height) > 4 else { return }
            isDragging = true
            onDrag?()
        }
        window.setFrameOrigin(CGPoint(x: press.origin.x + moved.width, y: press.origin.y + moved.height))
    }

    override func mouseUp(with event: NSEvent) {
        defer { press = nil; isDragging = false }
        guard press != nil, !isDragging else { return }
        let point = fromTopLeft(event)
        if bounds.contains(point) { onClick?(point, event.clickCount) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { onHover?(fromTopLeft(event)) }
    override func mouseMoved(with event: NSEvent) { onHover?(fromTopLeft(event)) }
    override func mouseExited(with event: NSEvent) { if !isDragging { onHover?(nil) } }
}

/// Draws the SwiftUI content but leaves clicks to the surface behind it.
private final class PassThroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct BubbleView: View {
    let content: BubbleContent
    let isCopied: Bool
    /// Whether to show that a click opens the working: while the pointer is on it.
    var opens = false
    /// Whether the pointer is on the ✕ that closes it.
    var isOnClose = false
    var hoveredRow: Int?
    var rows: RowPlaces?
    var buttons: [BubbleButton] = []
    var hoveredButton: BubbleButton?
    var places: ButtonPlaces?

    static let cornerRadius: CGFloat = 12
    private static let blue = Color(red: 0.04, green: 0.62, blue: 1.0)
    private static let green = Color(red: 0.37, green: 0.85, blue: 0.57)
    private static let secondary = Color.white.opacity(0.6)
    /// Over the material, drawn by the surface behind.
    static let tint = CGColor(srgbRed: 0.07, green: 0.075, blue: 0.105, alpha: 0.45)

    var body: some View {
        body(for: content)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .foregroundStyle(Color.white.opacity(0.95))
            .overlay(alignment: .topTrailing) {
                if content != .reading {
                    HStack(spacing: 7) {
                        if opens && !isCopied { Image(systemName: "arrow.up.right").foregroundStyle(Self.secondary) }
                        Image(systemName: "xmark").foregroundStyle(Color.white.opacity(isOnClose ? 0.95 : 0.4))
                    }
                    .font(.system(size: 9, weight: .bold))
                    .padding(7)
                }
            }
            .coordinateSpace(.named("bubble"))
            .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private func body(for content: BubbleContent) -> some View {
        switch content {
        case .reading:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Reading").font(.system(size: 13, weight: .medium)).foregroundStyle(Self.secondary)
            }
        case .answer(let sum, let answer, let detail, _, let math):
            VStack(alignment: .leading, spacing: 8) {
                caption(sum)
                if math.count == 1 {
                    MathLineView(line: math[0], size: 28, design: Z.maths, weight: .semibold)
                } else if !math.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(math.enumerated()), id: \.offset) { _, line in
                            chip(highlighted: true) { MathLineView(line: line, size: 18, design: Z.maths, weight: .medium) }
                        }
                    }
                } else {
                    MathText(text: answer, size: 22, weight: .semibold)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                }
                if let detail {
                    Text(detail)
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(Self.secondary)
                        .lineLimit(2)
                }
                if !buttons.isEmpty { buttonRow.padding(.top, 4) }
            }
        case .step(let question, let lesson, let done):
            step(lesson, done: done, question: question)
                .frame(width: Self.stepWidth, alignment: .leading)
        case .list(let rows, _):
            VStack(alignment: .leading, spacing: 6) {
                caption("\(rows.count) problems")
                    .padding(.bottom, 2)
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    chip(highlighted: row.isNearest, isHovered: index == hoveredRow) {
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            MathText(text: row.question, size: 12.5)
                                .foregroundStyle(Self.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(width: 190, alignment: .leading)
                            MathText(text: row.answer, size: 13.5, weight: .semibold)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("bubble")) } action: { self.rows?.places[index] = $0 }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        case .problem(let sum, let message):
            VStack(alignment: .leading, spacing: 6) {
                caption(sum)
                Text(message).font(.system(size: 16, weight: .semibold))
            }
        case .message(_, let title, let detail):
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Self.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 290, alignment: .leading)
        }
    }

    private static let stepWidth: CGFloat = 300

    /// Where the working has got to, what to do next, and the way on.
    private func step(_ lesson: Lesson, done: Int, question: String) -> some View {
        let reached = lesson.reached(after: done), move = lesson.moves[done]
        return VStack(alignment: .leading, spacing: 0) {
            caption(question)
            if !reached.maths.isEmpty {
                // (a = 3, b = −5 and c = −1 go side by side; equations, one under another.)
                let isShort = reached.maths.count > 1 && reached.maths.allSatisfy { $0.text.count <= 8 }
                (isShort ? AnyLayout(HStackLayout(spacing: 22)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))) {
                    ForEach(Array(reached.maths.enumerated()), id: \.offset) { _, line in
                        ViewThatFits(in: .horizontal) {
                            MathLineView(line: line, size: 19, design: Z.maths, weight: .medium)
                            MathLineView(line: line, size: 15, design: Z.maths, weight: .medium)
                            Text(line.text).font(.system(size: 14, weight: .medium, design: Z.maths)).lineLimit(3)
                        }
                    }
                }
                .padding(.top, 10)
            } else if let words = reached.words {
                Text(words).font(.system(size: 14, weight: .medium)).lineLimit(4).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(move.hint).font(.system(size: 15, weight: .semibold))
                if let detail = move.detail {
                    Text(detail).font(.system(size: 12.5)).foregroundStyle(Self.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, reached.maths.isEmpty && reached.words == nil ? 8 : 12)
            buttonRow.padding(.top, 14)
        }
    }

    private var buttonRow: some View {
        HStack(spacing: 8) {
            ForEach(Array(buttons.enumerated()), id: \.element) { index, button in
                // (The first is the way on. The steps, offered beside an answer, stay quiet.)
                chip(highlighted: index == 0 && button != .steps, isHovered: button == hoveredButton) {
                    Text(button.title).font(.system(size: 12.5, weight: .medium)).fixedSize()
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("bubble")) } action: { places?.places[button] = $0 }
            }
        }
    }

    /// The line over the answer: the question, or "Copied" once it has been.
    private func caption(_ text: String) -> some View {
        // (The question keeps its room, so nothing moves when it says "Copied".)
        MathText(text: text, size: 12.5, weight: .regular)
            .foregroundStyle(Self.secondary)
            .opacity(isCopied ? 0 : 1)
            .overlay(alignment: .leading) {
                if isCopied { Text("Copied").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Self.green).fixedSize() }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            // (Clear of what's in the corner.)
            .padding(.trailing, 20)
    }

    /// A pill, blue when it's the one to look at.
    private func chip<Content: View>(highlighted: Bool, isHovered: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(highlighted ? Self.blue.opacity(isHovered ? 0.28 : 0.18) : Color.white.opacity(isHovered ? 0.13 : 0.06))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
