import AppKit
import SwiftUI

struct LaterDoRootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var store = TodoStore()
    @State private var draft = ""
    @State private var dissolvingIDs: Set<UUID> = []
    @State private var copiedID: UUID?
    @State private var isInputExpanded = false
    @State private var isPointerInsideInput = false
    @State private var isPointerInsideTaskList = false
    @State private var isPointerInsideRadialNetwork = false
    @State private var isRadialMenuVisible = false
    @State private var isIconDragActive = false
    @State private var collapseTask: Task<Void, Never>?
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var radialExitTask: Task<Void, Never>?
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isInputExpanded {
                inputControl

                if store.items.isEmpty {
                    emptyHint
                        .transition(.opacity)
                } else {
                    taskStack
                        // Existing tasks should feel anchored when the entry
                        // expands, not re-enter as if they were newly created.
                        .transition(.opacity.animation(.easeOut(duration: 0.14)))
                }
            } else {
                radialWorkspace
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, LaterDoLayout.horizontalInset)
        .padding(.top, isInputExpanded ? LaterDoLayout.expandedInputTopInset : LaterDoLayout.collapsedTopInset)
        .frame(
            width: LaterDoLayout.panelSize.width,
            height: LaterDoLayout.panelSize.height,
            alignment: .topLeading
        )
        .background(Color.clear)
        .onDisappear {
            collapseTask?.cancel()
            copyFeedbackTask?.cancel()
            radialExitTask?.cancel()
        }
        .onReceive(NotificationCenter.default.publisher(for: .laterDoMouseDown)) {
            handleMouseDown($0)
        }
    }

    @ViewBuilder
    private var inputControl: some View {
        if isInputExpanded {
            expandedInputPill
                .transition(.scale(scale: 0.72, anchor: .leading).combined(with: .opacity))
        } else {
            collapsedInputIcon
                .transition(.scale(scale: 0.72, anchor: .leading).combined(with: .opacity))
        }
    }

    private var collapsedInputIcon: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.001))
                .frame(width: 76, height: 76)

            GlassBubbleEntryIcon()
                .frame(width: 48, height: 48)
                .scaleEffect(1.5)
                .frame(width: 72, height: 72)
                .scaleEffect(isIconDragActive ? 1.045 : 1)
                .allowsHitTesting(false)

            LongPressWindowDragHandle(
                onClick: handleIconClick,
                onHover: updateRadialHover,
                onDragStateChanged: { dragging in
                    isIconDragActive = dragging
                    if dragging {
                        radialExitTask?.cancel()
                        withAnimation(.easeOut(duration: 0.16)) {
                            isRadialMenuVisible = false
                        }
                    }
                }
            )
            .frame(width: 76, height: 76)
        }
        .frame(width: 76, height: 76)
        .contentShape(Circle())
        .animation(.easeInOut(duration: 0.22), value: isIconDragActive)
    }

    private var radialWorkspace: some View {
        ZStack(alignment: .topLeading) {
            if isRadialMenuVisible {
                if poemItems.isEmpty {
                    emptyRadialHint
                        .transition(.scale(scale: 0.82, anchor: .leading).combined(with: .opacity))
                        .zIndex(0)
                } else {
                    radialTaskNetwork
                        .transition(.opacity)
                        .zIndex(0)
                }
            }

            collapsedInputIcon
                .position(RadialBranchLayout.center)
                .zIndex(2)
        }
        .frame(width: 360, height: 430, alignment: .topLeading)
    }

    private var emptyRadialHint: some View {
        Button(action: expandInput) {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                Text("暂无待办，点击记录")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
            }
            .foregroundStyle(.white.opacity(0.88))
            .padding(.horizontal, 12)
            .frame(height: 34)
        }
        .buttonStyle(.plain)
        .background(
            .black.opacity(0.30),
            in: Capsule()
        )
        .adaptiveGlass(
            cornerRadius: 17,
            interactive: true,
            tint: .black.opacity(0.16)
        )
        .overlay {
            Capsule()
                .strokeBorder(.white.opacity(0.20), lineWidth: 0.7)
                .allowsHitTesting(false)
        }
        .position(x: 166, y: RadialBranchLayout.center.y)
        .onHover(perform: updateRadialHover)
        .help("点击添加一条待办")
        .accessibilityLabel("暂无待办，点击记录")
    }

    private var radialTaskNetwork: some View {
        ZStack(alignment: .topLeading) {
            RadialBranchLines(
                branchCount: radialVisibleItems.count,
                reduceMotion: reduceMotion
            )
            .frame(width: 360, height: 430, alignment: .topLeading)
            .allowsHitTesting(false)

            ForEach(Array(radialVisibleItems.enumerated()), id: \.element.id) { index, item in
                TodoRow(
                    item: item,
                    lineNumber: poemItems.firstIndex(where: { $0.id == item.id }).map { $0 + 1 } ?? index + 1,
                    isDissolving: dissolvingIDs.contains(item.id),
                    wasCopied: copiedID == item.id,
                    reduceMotion: reduceMotion,
                    breathingPaused: true,
                    onCopy: { copy(item) },
                    onComplete: { dissolve(item) },
                    onHoverChange: updateRadialHover
                )
                .frame(width: 204, height: 44, alignment: .leading)
                .position(
                    RadialBranchLayout.rowPosition(
                        at: index,
                        count: radialVisibleItems.count
                    )
                )
                .modifier(
                    RadialBranchItemReveal(
                        index: index,
                        origin: RadialBranchLayout.center,
                        destination: RadialBranchLayout.rowPosition(
                            at: index,
                            count: radialVisibleItems.count
                        ),
                        reduceMotion: reduceMotion
                    )
                )
                .transition(
                    .asymmetric(
                        insertion: .offset(
                            x: RadialBranchLayout.center.x - RadialBranchLayout.rowPosition(
                                at: index,
                                count: radialVisibleItems.count
                            ).x,
                            y: RadialBranchLayout.center.y - RadialBranchLayout.rowPosition(
                                at: index,
                                count: radialVisibleItems.count
                            ).y
                        )
                        .combined(with: .scale(scale: 0.72, anchor: .leading))
                        .combined(with: .opacity),
                        removal: .opacity
                    )
                )
            }

            if radialOverflowCount > 0 {
                Button(action: expandInput) {
                    Text("＋\(radialOverflowCount)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.96))
                        .frame(minWidth: 27, minHeight: 22)
                }
                    .buttonStyle(.plain)
                    .background(
                        .black.opacity(0.34),
                        in: Capsule()
                    )
                    .adaptiveGlass(
                        cornerRadius: 12,
                        interactive: true,
                        tint: .black.opacity(0.18)
                    )
                    .overlay {
                        Capsule()
                            .strokeBorder(.white.opacity(0.24), lineWidth: 0.7)
                            .allowsHitTesting(false)
                    }
                    .position(RadialBranchLayout.overflowBadgePosition)
                    .help("还有 \(radialOverflowCount) 条，点击查看全部")
                    .accessibilityLabel("还有 \(radialOverflowCount) 条待办，点击查看全部")
            }
        }
        .frame(width: 360, height: 430, alignment: .topLeading)
        .contentShape(Rectangle())
        .onHover { hovering in
            isPointerInsideRadialNetwork = hovering
            updateRadialHover(hovering)
        }
        .animation(.spring(response: 0.58, dampingFraction: 0.78), value: isRadialMenuVisible)
    }

    private var radialVisibleItems: [TodoItem] {
        Array(poemItems.suffix(6))
    }

    private var radialOverflowCount: Int {
        max(0, poemItems.count - radialVisibleItems.count)
    }

    private var expandedInputPill: some View {
        HStack(spacing: 10) {
            WindowDragHandle(
                onClick: handleCollapseClick,
                onDragStateChanged: { _ in
                    isPointerInsideInput = true
                    collapseTask?.cancel()
                },
                accessibilityText: "收起或拖动待会办"
            )
            .frame(width: 28, height: 34)
            .overlay {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.72))
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .help("点击收起，拖动移动")

            TextField(
                "",
                text: $draft,
                prompt: Text("待会办什么？")
                    .foregroundStyle(.white.opacity(0.58))
            )
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.96))
                .focused($inputFocused)
                .onSubmit(addTodo)
                .onChange(of: draft) { _, value in
                    if value.isEmpty && !isPointerInsideInput && !isPointerInsideTaskList {
                        scheduleCollapse(after: 5_000)
                    } else {
                        collapseTask?.cancel()
                    }
                }
                .onExitCommand(perform: collapseInput)

            if !draft.isEmpty {
                Button(action: addTodo) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 25, height: 25)
                        .foregroundStyle(.white.opacity(0.94))
                        .background(.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(height: 52)
        .background(
            .black.opacity(0.34),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .adaptiveGlass(
            cornerRadius: 24,
            interactive: true,
            tint: .black.opacity(0.18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.24), lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.14), radius: 18, y: 9)
        .animation(.snappy(duration: 0.22), value: draft.isEmpty)
        .onHover { isInside in
            isPointerInsideInput = isInside
            if isInside {
                isPointerInsideTaskList = false
                collapseTask?.cancel()
            } else if draft.isEmpty && !isPointerInsideTaskList {
                scheduleCollapse(after: 5_000)
            }
        }
    }

    private var emptyHint: some View {
        HStack(spacing: 7) {
            Image(systemName: "arrow.turn.right.down")
            Text("回车后，待办会掉到这里")
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
        .foregroundStyle(.secondary.opacity(0.72))
        .padding(.leading, 18)
        .padding(.top, 2)
    }

    private var taskStack: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(poemItems.enumerated()), id: \.element.id) { index, item in
                        TodoRow(
                            item: item,
                            lineNumber: index + 1,
                            isDissolving: dissolvingIDs.contains(item.id),
                            wasCopied: copiedID == item.id,
                            reduceMotion: reduceMotion,
                            breathingPaused: true,
                            onCopy: { copy(item) },
                            onComplete: { dissolve(item) }
                        )
                        .id(item.id)
                        .transition(
                            .asymmetric(
                                insertion: .offset(x: -8, y: -24)
                                    .combined(with: .opacity),
                                removal: .opacity
                            )
                        )
                        .zIndex(Double(poemItems.count - index))
                    }
                }
                .padding(.leading, 2)
                .padding(.trailing, 4)
                .padding(.top, 4)
                .padding(.bottom, 18)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 414)
            .onHover(perform: updateExpandedTaskHover)
            .onChange(of: store.items.count) { _, _ in
                guard let lastID = poemItems.last?.id else { return }
                withAnimation(.easeOut(duration: 0.34)) {
                    proxy.scrollTo(lastID, anchor: .bottom)
                }
            }
        }
    }

    private var poemItems: [TodoItem] {
        store.items.sorted { lhs, rhs in
            lhs.createdAt < rhs.createdAt
        }
    }

    private func addTodo() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        withAnimation(.spring(response: 0.52, dampingFraction: 0.72)) {
            store.add(text)
        }
        inputFocused = true
        if isPointerInsideInput || isPointerInsideTaskList {
            collapseTask?.cancel()
        } else {
            scheduleCollapse(after: 5_000)
        }
    }

    private func handleIconClick() {
        expandInput()
    }

    private func handleCollapseClick() {
        collapseInputManually()
    }

    private func updateRadialHover(_ hovering: Bool) {
        radialExitTask?.cancel()

        if hovering {
            withAnimation(.spring(response: 0.48, dampingFraction: 0.80)) {
                isRadialMenuVisible = true
            }
            return
        }

        // A dissolving row briefly loses hover before it is removed. Do not
        // mistake that local disappearance for leaving the whole task network.
        guard dissolvingIDs.isEmpty else { return }

        radialExitTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.24)) {
                isRadialMenuVisible = false
            }
        }
    }

    private func updateExpandedTaskHover(_ hovering: Bool) {
        isPointerInsideTaskList = hovering
        if hovering {
            // The input may have expanded underneath the pointer without
            // receiving a matching hover-exit. Entering the list proves the
            // pointer is no longer inside the input pill.
            isPointerInsideInput = false
            collapseTask?.cancel()
        } else if draft.isEmpty && !isPointerInsideInput {
            scheduleCollapse(after: 5_000)
        }
    }

    private func expandInput() {
        collapseTask?.cancel()
        radialExitTask?.cancel()
        isRadialMenuVisible = false
        // The pill expands underneath the pointer, but macOS may not emit a new
        // hover-enter event until the pointer moves. Treat the opening click as
        // entering the input so poem motion pauses immediately.
        isPointerInsideInput = true
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            isInputExpanded = true
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            inputFocused = true
        }
    }

    private func collapseInput() {
        guard draft.isEmpty else { return }
        collapseInputPreservingDraft()
    }

    private func handleMouseDown(_ notification: Notification) {
        guard isInputExpanded else { return }
        let outsideApplication = notification.userInfo?["outsideApplication"] as? Bool ?? false
        guard
            outsideApplication
                || (!isPointerInsideInput && !isPointerInsideTaskList)
        else {
            return
        }
        collapseInputPreservingDraft()
    }

    private func collapseInputManually() {
        collapseInputPreservingDraft()
    }

    private func collapseInputPreservingDraft() {
        collapseTask?.cancel()
        radialExitTask?.cancel()
        inputFocused = false
        isPointerInsideInput = false
        isPointerInsideTaskList = false
        isRadialMenuVisible = false
        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
            isInputExpanded = false
        }
    }

    private func scheduleCollapse(after milliseconds: Int) {
        collapseTask?.cancel()
        collapseTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard
                !Task.isCancelled,
                draft.isEmpty,
                !isPointerInsideInput,
                !isPointerInsideTaskList
            else {
                return
            }
            collapseInput()
        }
    }

    private func copy(_ item: TodoItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.text, forType: .string)
        copyFeedbackTask?.cancel()
        withAnimation(.snappy(duration: 0.18)) {
            copiedID = item.id
        }

        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_300))
            guard !Task.isCancelled, copiedID == item.id else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                copiedID = nil
            }
        }
    }

    private func dissolve(_ item: TodoItem) {
        guard !dissolvingIDs.contains(item.id) else { return }
        radialExitTask?.cancel()
        withAnimation(.easeInOut(duration: reduceMotion ? 0.18 : 1.55)) {
            isRadialMenuVisible = true
            _ = dissolvingIDs.insert(item.id)
        }
        (NSApp.delegate as? AppDelegate)?.celebrateCompletion(reduceMotion: reduceMotion)

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 160 : 1_450))
            withAnimation(.spring(response: 0.44, dampingFraction: 0.84)) {
                store.remove(id: item.id)
                dissolvingIDs.remove(item.id)
            }

            if !isInputExpanded && !isPointerInsideRadialNetwork {
                updateRadialHover(false)
            }
        }
    }
}

private enum RadialBranchLayout {
    static let center = LaterDoLayout.iconCenterInWorkspace
    static let overflowBadgePosition = CGPoint(x: 68, y: 218)

    static func node(at index: Int, count: Int) -> CGPoint {
        let safeCount = min(max(count, 1), 6)
        let safeIndex = min(max(index, 0), safeCount - 1)
        // Keep a small number of branches together around the icon, then grow
        // symmetrically toward both ends of the semicircle as tasks are added.
        let spacing: CGFloat = 44
        let centeredIndex = CGFloat(safeIndex) - CGFloat(safeCount - 1) / 2
        let verticalOffset = centeredIndex * spacing
        // A compact fan reads as belonging to the dandelion without pushing
        // the text cards toward the far edge of the desktop.
        let horizontalOffset = 70 - min(16, abs(verticalOffset) * 0.15)
        return CGPoint(
            x: center.x + horizontalOffset,
            y: center.y + verticalOffset
        )
    }

    static func rowPosition(at index: Int, count: Int) -> CGPoint {
        let node = node(at: index, count: count)
        return CGPoint(x: node.x + 102, y: node.y)
    }
}

private struct RadialBranchLines: View {
    let branchCount: Int
    let reduceMotion: Bool

    @State private var revealProgress: CGFloat = 0

    var body: some View {
        Canvas { context, _ in
            for index in 0..<min(branchCount, 6) {
                let staggeredProgress = min(
                    1,
                    max(0, revealProgress * 1.55 - CGFloat(index) * 0.085)
                )
                guard staggeredProgress > 0 else { continue }

                let endpoint = RadialBranchLayout.node(at: index, count: branchCount)
                var path = Path()
                path.move(to: RadialBranchLayout.center)
                path.addQuadCurve(
                    to: endpoint,
                    control: CGPoint(
                        x: (RadialBranchLayout.center.x + endpoint.x) * 0.50 + CGFloat(index % 2) * 8,
                        y: (RadialBranchLayout.center.y + endpoint.y) * 0.50
                    )
                )

                // Keep the branch floating between the bubble and the card.
                // The open ends imply affiliation without drawing a hard connector.
                let branchStart: CGFloat = 0.44
                let branchEnd = branchStart + 0.30 * staggeredProgress
                let floatingBranch = path.trimmedPath(
                    from: branchStart,
                    to: min(0.74, branchEnd)
                )

                context.stroke(
                    floatingBranch,
                    with: .color(.black.opacity(0.13)),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                )

                context.stroke(
                    floatingBranch,
                    with: .color(.white.opacity(0.30)),
                    style: StrokeStyle(lineWidth: 0.75, lineCap: .round)
                )
            }
        }
        .onAppear(perform: reveal)
        .onChange(of: branchCount) { _, _ in
            reveal()
        }
    }

    private func reveal() {
        guard !reduceMotion else {
            revealProgress = 1
            return
        }

        revealProgress = 0
        withAnimation(.easeOut(duration: 0.42)) {
            revealProgress = 1
        }
    }
}

private struct RadialBranchItemReveal: ViewModifier {
    let index: Int
    let origin: CGPoint
    let destination: CGPoint
    let reduceMotion: Bool

    @State private var isRevealed = false

    func body(content: Content) -> some View {
        let travel = CGVector(
            dx: (origin.x - destination.x) * 0.18,
            dy: (origin.y - destination.y) * 0.18
        )

        content
            .opacity(isRevealed || reduceMotion ? 1 : 0)
            .scaleEffect(isRevealed || reduceMotion ? 1 : 0.88, anchor: .leading)
            .offset(
                x: isRevealed || reduceMotion ? 0 : travel.dx,
                y: isRevealed || reduceMotion ? 0 : travel.dy
            )
            .onAppear {
                guard !reduceMotion else {
                    isRevealed = true
                    return
                }

                isRevealed = false
                withAnimation(
                    .spring(response: 0.46, dampingFraction: 0.82)
                        .delay(Double(index) * 0.06 + 0.06)
                ) {
                    isRevealed = true
                }
            }
    }
}

private struct TodoRow: View {
    let item: TodoItem
    let lineNumber: Int
    let isDissolving: Bool
    let wasCopied: Bool
    let reduceMotion: Bool
    let breathingPaused: Bool
    let onCopy: () -> Void
    let onComplete: () -> Void
    var onHoverChange: ((Bool) -> Void)? = nil

    @State private var isHovering = false
    @State private var hoverExitTask: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onCopy) {
                    SlowBreathingView(
                        reduceMotion: reduceMotion,
                        paused: breathingPaused
                    ) { visibility, phase in
                        HoverConveyorText(
                            fullText: item.text,
                            restingText: item.displayText,
                            lineNumber: lineNumber,
                            isHovering: isHovering,
                            isDissolving: isDissolving,
                            reduceMotion: reduceMotion
                        )
                        .modifier(
                            PoemLoopMotion(
                                phase: phase,
                                visibility: visibility,
                                lineNumber: lineNumber,
                                reduceMotion: reduceMotion || breathingPaused
                            )
                        )
                        .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain)

                if wasCopied {
                    Label("已复制", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .frame(height: 27)
                        .background(.green.opacity(0.34), in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(.white.opacity(0.34), lineWidth: 0.8)
                        }
                        .shadow(color: .green.opacity(0.24), radius: 7, y: 2)
                        .transition(.scale(scale: 0.84).combined(with: .opacity))
                        .accessibilityLabel("已复制到剪贴板")
                } else if isHovering && !isDissolving {
                    Button(action: onComplete) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.orange, .pink, .purple],
                                    startPoint: .bottom,
                                    endPoint: .top
                                )
                            )
                            .frame(width: 27, height: 27)
                            .background(.orange.opacity(0.11), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("完成待办，让文字消散并划过流星")
                    .transition(.scale(scale: 0.80).combined(with: .opacity))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 15)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(
            .black.opacity(isHovering ? 0.40 : 0.34),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .adaptiveGlass(
            cornerRadius: 16,
            interactive: true,
            tint: .black.opacity(0.18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    .white.opacity(isHovering ? 0.34 : 0.20),
                    lineWidth: isHovering ? 0.9 : 0.7
                )
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.12), radius: 9, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onHover(perform: updateHoverState)
        // The card and text leave as one quiet object. The completion reward is
        // rendered from the entry bubble in the full-screen overlay.
        .opacity(isDissolving ? 0 : 1)
        .scaleEffect(
            x: isDissolving ? 0.86 : 1,
            y: isDissolving ? 0.78 : 1,
            anchor: .leading
        )
        .blur(radius: isDissolving ? 2.2 : 0)
        .animation(
            .easeInOut(duration: reduceMotion ? 0.18 : 1.45),
            value: isDissolving
        )
        .animation(.snappy(duration: 0.22), value: wasCopied)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("第\(lineNumber)句待办")
        .help(item.text)
        .onDisappear {
            hoverExitTask?.cancel()
        }
    }

    private func updateHoverState(_ hovering: Bool) {
        hoverExitTask?.cancel()
        onHoverChange?(hovering)

        if hovering {
            withAnimation(.snappy(duration: 0.2)) {
                isHovering = true
            }
            return
        }

        hoverExitTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(360))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                isHovering = false
            }
        }
    }
}

private struct SlowBreathingView<Content: View>: View {
    let reduceMotion: Bool
    let paused: Bool
    private let content: (Double, Double) -> Content

    init(
        reduceMotion: Bool,
        paused: Bool = false,
        @ViewBuilder content: @escaping (Double, Double) -> Content
    ) {
        self.reduceMotion = reduceMotion
        self.paused = paused
        self.content = content
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || paused)) { context in
            let motionIsPaused = reduceMotion || paused
            let phase = motionIsPaused ? 0.5 : phase(at: context.date)
            content(motionIsPaused ? 1 : visibility(at: phase), phase)
        }
        .animation(.easeInOut(duration: 0.55), value: paused)
    }

    private func phase(at date: Date) -> Double {
        let cycle = 16.0
        return date.timeIntervalSinceReferenceDate
            .truncatingRemainder(dividingBy: cycle) / cycle
    }

    private func visibility(at phase: Double) -> Double {
        0.5 - 0.5 * cos(phase * 2 * .pi)
    }
}

/// Adapts the reference's vertical 3D text loop into a stable poem layout.
/// Each line moves through depth a little later than the previous one, while
/// the whole poem keeps the same slow 16-second visibility breath as the entry.
private struct PoemLoopMotion: ViewModifier {
    let phase: Double
    let visibility: Double
    let lineNumber: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let delayedPhase = wrappedPhase(phase - Double((lineNumber - 1) % 6) * 0.035)
        let wave = sin(delayedPhase * 2 * .pi)
        let depth = 0.5 - 0.5 * cos(delayedPhase * 2 * .pi)

        content
            .scaleEffect(reduceMotion ? 1 : 0.965 + depth * 0.07, anchor: .leading)
            .rotation3DEffect(
                .degrees(reduceMotion ? 0 : wave * 3.2),
                axis: (x: 1, y: 0, z: 0),
                anchor: .leading,
                perspective: 0.42
            )
            .offset(
                x: reduceMotion ? 0 : depth * 4,
                y: reduceMotion ? 0 : wave * 1.4
            )
            .brightness(reduceMotion ? 0 : depth * 0.045)
            .opacity(reduceMotion ? 1 : visibility * (0.82 + depth * 0.18))
    }

    private func wrappedPhase(_ value: Double) -> Double {
        let remainder = value.truncatingRemainder(dividingBy: 1)
        return remainder >= 0 ? remainder : remainder + 1
    }
}

private struct HoverConveyorText: View {
    let fullText: String
    let restingText: String
    let lineNumber: Int
    let isHovering: Bool
    let isDissolving: Bool
    let reduceMotion: Bool

    private let viewportWidth: CGFloat = 145
    private let gap: CGFloat = 28
    private let speed: CGFloat = 28
    @State private var hoverStartedAt = Date.now

    private var needsConveyor: Bool {
        fullText.count > 24
    }

    var body: some View {
        Group {
            if needsConveyor {
                ZStack(alignment: .leading) {
                    if isHovering && !reduceMotion && !isDissolving {
                        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                            let elapsed = max(
                                0,
                                context.date.timeIntervalSince(hoverStartedAt) - 0.45
                            )
                            let cycleWidth = measuredTextWidth + gap
                            let offset = (-CGFloat(elapsed) * speed)
                                .truncatingRemainder(dividingBy: cycleWidth)

                            HStack(spacing: gap) {
                                conveyorCopy
                                conveyorCopy
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .offset(x: offset)
                        }
                    } else {
                        MagicDissolveText(
                            text: restingText,
                            lineNumber: lineNumber,
                            isHovering: false,
                            isDissolving: isDissolving,
                            reduceMotion: reduceMotion
                        )
                    }
                }
                .frame(width: viewportWidth, alignment: .leading)
                .clipped()
            } else {
                MagicDissolveText(
                    text: restingText,
                    lineNumber: lineNumber,
                    isHovering: isHovering,
                    isDissolving: isDissolving,
                    reduceMotion: reduceMotion
                )
            }
        }
        .onChange(of: isHovering) { _, hovering in
            if hovering {
                hoverStartedAt = .now
            }
        }
    }

    private var conveyorCopy: some View {
        MagicDissolveText(
            text: fullText,
            lineNumber: lineNumber,
            isHovering: false,
            isDissolving: false,
            reduceMotion: reduceMotion
        )
    }

    private var measuredTextWidth: CGFloat {
        let font = NSFont(name: "PingFang SC Medium", size: 15)
            ?? NSFont.systemFont(ofSize: 15, weight: .medium)
        return max(
            viewportWidth,
            ceil((fullText as NSString).size(withAttributes: [.font: font]).width)
        )
    }
}

private struct MagicDissolveText: View {
    let text: String
    let lineNumber: Int
    let isHovering: Bool
    let isDissolving: Bool
    let reduceMotion: Bool

    @State private var shimmerOffset: CGFloat = -220

    var body: some View {
        ZStack(alignment: .leading) {
            // Dark glass is the stable contrast layer; a restrained shadow
            // keeps white type crisp without adding a second text style.
            styledText
                .foregroundStyle(.black.opacity(0.34))
                .offset(x: 0, y: 1)
                .blur(radius: 0.7)
                .opacity(isDissolving ? 0.08 : 1)
                .mask(alignment: .leading) {
                    Rectangle()
                        .scaleEffect(x: isDissolving ? 0.015 : 1, anchor: .leading)
                }

            styledText
                .foregroundStyle(.white.opacity(0.96))
                .shadow(color: .black.opacity(0.42), radius: 1.2, y: 0.8)
                .opacity(isDissolving ? 0.08 : 1)
                .mask(alignment: .leading) {
                    Rectangle()
                        .scaleEffect(x: isDissolving ? 0.015 : 1, anchor: .leading)
                }

            if isHovering && !isDissolving {
                styledText
                    .foregroundStyle(.white.opacity(0.46))
                    .mask {
                        LinearGradient(
                            colors: [.clear, .white, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 54)
                        .offset(x: shimmerOffset)
                    }
                    .allowsHitTesting(false)
            }

        }
        .animation(.easeOut(duration: 0.24), value: isHovering)
        .animation(
            .easeInOut(duration: reduceMotion ? 0.18 : 1.45),
            value: isDissolving
        )
        .onChange(of: isHovering) { _, hovering in
            guard hovering else {
                shimmerOffset = -220
                return
            }
            shimmerOffset = -220
            withAnimation(.easeInOut(duration: 0.92)) {
                shimmerOffset = 220
            }
        }
    }

    private var styledText: some View {
        Text(text)
            .font(.custom("PingFang SC", size: 15))
            .fontWeight(.medium)
            .tracking(0.18)
            .lineLimit(1)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
    }

}

private extension View {
    @ViewBuilder
    func adaptiveGlass(
        cornerRadius: CGFloat,
        interactive: Bool,
        tint: Color? = nil
    ) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(
                interactive
                    ? .regular.tint(tint).interactive()
                    : .regular.tint(tint),
                in: .rect(cornerRadius: cornerRadius)
            )
        } else {
            background(
                .ultraThinMaterial,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .background(
                tint?.opacity(0.72) ?? .clear,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        }
    }
}
