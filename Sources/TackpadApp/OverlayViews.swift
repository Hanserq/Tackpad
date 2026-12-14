import AppKit
import Combine
import SwiftUI
import TackpadCore

final class HUDViewModel: ObservableObject {
    @Published var info: FloatingHUDInfo?
}

final class AppScrubViewModel: ObservableObject {
    @Published var state: AppScrubState?
    @Published var palette: TackpadPalette = .pinkBlush
    @Published var maxStripWidth: CGFloat = 920
    @Published var expandUpward: Bool = false
}

struct AppScrubHostView: View {
    @ObservedObject var model: AppScrubViewModel

    var body: some View {
        if let state = model.state, !state.apps.isEmpty {
            AppScrubStripView(
                state: state,
                palette: model.palette,
                maxStripWidth: model.maxStripWidth,
                expandUpward: model.expandUpward
            )
        }
    }
}

final class ClipboardScrubViewModel: ObservableObject {
    @Published var state: ClipboardScrubState?
    @Published var palette: TackpadPalette = .pinkBlush
    @Published var stripWidth: CGFloat = 1100
    @Published var expandUpward: Bool = false
    var onToggleHoldItem: ((UUID) -> Void)?
    var onCopyHoldSelection: (() -> Void)?
    var onPasteHoldSelection: (() -> Void)?
    var onDoneHoldMode: (() -> Void)?
}

struct ClipboardScrubHostView: View {
    @ObservedObject var model: ClipboardScrubViewModel

    var body: some View {
        if let state = model.state, !state.isEmpty {
            ClipboardScrubStripView(
                state: state,
                palette: model.palette,
                stripWidth: model.stripWidth,
                expandUpward: model.expandUpward,
                onToggleHoldItem: { id in model.onToggleHoldItem?(id) },
                onCopyHoldSelection: { model.onCopyHoldSelection?() },
                onPasteHoldSelection: { model.onPasteHoldSelection?() },
                onDoneHoldMode: { model.onDoneHoldMode?() }
            )
        }
    }
}

/// Full-width top-edge horizontal train strip for traversing clipboard history and restoring recently deleted items.
struct ClipboardScrubStripView: View {
    let state: ClipboardScrubState
    let palette: TackpadPalette
    let stripWidth: CGFloat
    let expandUpward: Bool
    let onToggleHoldItem: (UUID) -> Void
    let onCopyHoldSelection: () -> Void
    let onPasteHoldSelection: () -> Void
    let onDoneHoldMode: () -> Void

    /// Trash items live at negative offsets (`-deletedItems.count ... -1`) to the left of `Latest (0)`.
    private var orderedDeletedEntries: [(offset: Int, item: ClipboardItem)] {
        state.deletedItems.enumerated().map { idx, item in
            (offset: -(idx + 1), item: item)
        }.reversed()
    }

    @ViewBuilder
    private func cardView(item: ClipboardItem, offset: Int) -> some View {
        let isFocused = !state.isHoldMode && offset == state.selectedOffset
        let isChecked = state.isHoldMode && state.isItemSelected(item.id)
        let card = ClipboardTrainCard(
            item: item,
            offset: offset,
            isSelected: isFocused,
            isHoldMode: state.isHoldMode,
            isChecked: isChecked,
            dimmed: state.isCancelHover || (!state.isHoldMode && state.isActionMenuOpen && offset != state.selectedOffset),
            palette: palette
        )

        if state.isHoldMode {
            Button {
                onToggleHoldItem(item.id)
            } label: {
                card
            }
            .buttonStyle(.plain)
        } else {
            card
        }
    }

    var body: some View {
        let selectedCount = state.selectedItemIDs.count
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: state.isHoldMode) {
                    HStack(spacing: 10) {
                        if state.isTrashRevealed {
                            ForEach(orderedDeletedEntries, id: \.offset) { entry in
                                cardView(item: entry.item, offset: entry.offset)
                                    .id(entry.offset)
                            }

                            if !state.deletedItems.isEmpty && !state.items.isEmpty {
                                VStack(spacing: 4) {
                                    Image(systemName: "arrow.uturn.backward")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.white.opacity(0.45))
                                    Rectangle()
                                        .fill(Color.white.opacity(0.18))
                                        .frame(width: 1.5, height: 64)
                                }
                                .padding(.horizontal, 4)
                            }
                        }

                        if state.items.isEmpty && !state.isTrashRevealed {
                            EmptyClipboardTrashHintCard(
                                deletedCount: state.deletedItems.count,
                                palette: palette
                            )
                            .id(0)
                        } else {
                            ForEach(Array(state.items.enumerated()), id: \.offset) { idx, item in
                                cardView(item: item, offset: idx)
                                    .id(idx)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .frame(minWidth: stripWidth, alignment: .leading)
                    .animation(.spring(response: 0.18, dampingFraction: 0.84), value: state.selectedOffset)
                }
                .frame(width: stripWidth, height: 132)
                .onChange(of: state.selectedOffset) { _, newOffset in
                    guard !state.isHoldMode else { return }
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(newOffset, anchor: .center)
                    }
                }
                .onAppear {
                    proxy.scrollTo(state.selectedOffset, anchor: .center)
                }
            }

            if state.isHoldMode {
                HStack(spacing: 10) {
                    Image(systemName: "checklist")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(palette.accentLight)

                    Text(selectedCount == 0
                        ? "Tap items to select · Scroll horizontally"
                        : "\(selectedCount) selected")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(0.92))

                    Spacer(minLength: 12)

                    HoldBarButton(
                        title: selectedCount > 1 ? "Copy (\(selectedCount))" : "Copy",
                        symbol: "doc.on.doc",
                        isAccent: false,
                        isEnabled: selectedCount > 0,
                        palette: palette,
                        action: onCopyHoldSelection
                    )

                    HoldBarButton(
                        title: selectedCount > 1 ? "Paste (\(selectedCount))" : "Paste",
                        symbol: "doc.on.clipboard.fill",
                        isAccent: selectedCount > 0,
                        isEnabled: selectedCount > 0,
                        palette: palette,
                        action: onPasteHoldSelection
                    )

                    HoldBarButton(
                        title: "Done",
                        symbol: "checkmark",
                        isAccent: false,
                        isEnabled: true,
                        palette: palette,
                        action: onDoneHoldMode
                    )
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.82))
                        .overlay(
                            Capsule().stroke(palette.cardBorder, lineWidth: 1)
                        )
                )
                .padding(.horizontal, 18)
                .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
            } else if state.isActionMenuOpen && !state.actions.isEmpty {
                VStack(spacing: 5) {
                    ForEach(Array(state.actions.enumerated()), id: \.element.id) { aIdx, action in
                        let selected = aIdx == state.selectedActionIndex
                        HStack(spacing: 8) {
                            Image(systemName: action.symbol)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(selected ? palette.accentInk : palette.accentLight)
                                .frame(width: 16)

                            Text(action.title)
                                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                .foregroundColor(selected ? palette.accentInk : .white.opacity(0.94))

                            Spacer(minLength: 8)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 6.5)
                        .frame(width: 240)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(selected ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(Color.black.opacity(0.78)))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(selected ? palette.accentLight.opacity(0.95) : Color.white.opacity(0.14), lineWidth: 1)
                        )
                        .scaleEffect(selected ? 1.03 : 1.0)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else if state.isCancelHover {
                HStack(spacing: 6) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.red.opacity(0.95))
                    Text("Release to cancel")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.96))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.84))
                        .overlay(
                            Capsule().stroke(Color.red.opacity(0.55), lineWidth: 1)
                        )
                )
            } else {
                HStack(spacing: 8) {
                    Text(state.isOnDeletedItem ? "Release to restore" : "Release to paste")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                    Text("·")
                        .foregroundColor(.white.opacity(0.45))
                    HStack(spacing: 3) {
                        Image(systemName: expandUpward ? "arrow.up" : "arrow.down")
                            .font(.system(size: 9.5, weight: .bold))
                        Text(state.isOnDeletedItem ? "Options" : "Actions")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(palette.accentLight)
                    Text("·")
                        .foregroundColor(.white.opacity(0.45))
                    HStack(spacing: 3) {
                        Image(systemName: expandUpward ? "arrow.down.left.and.arrow.down.right" : "arrow.up.left.and.arrow.up.right")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("Corner cancel")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(.white.opacity(0.68))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.68)))
            }
        }
        .frame(width: stripWidth, alignment: .top)
        .frame(height: state.isHoldMode ? 196 : 410, alignment: .top)
        .preferredColorScheme(.dark)
    }
}

private struct HoldBarButton: View {
    let title: String
    let symbol: String
    let isAccent: Bool
    let isEnabled: Bool
    let palette: TackpadPalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .bold))
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
            }
            .foregroundColor(isAccent ? palette.accentInk : .white.opacity(0.94))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(isAccent ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(Color.white.opacity(0.12)))
            )
            .overlay(
                Capsule()
                    .stroke(isAccent ? palette.accentLight.opacity(0.9) : Color.white.opacity(0.18), lineWidth: 1)
            )
            .opacity(isEnabled ? 1.0 : 0.42)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

private struct ClipboardTrainCard: View {
    let item: ClipboardItem
    let offset: Int
    let isSelected: Bool
    let isHoldMode: Bool
    let isChecked: Bool
    let dimmed: Bool
    let palette: TackpadPalette

    private var isDeleted: Bool { offset < 0 }
    private var isHighlighted: Bool { isHoldMode ? isChecked : isSelected }
    private var cardWidth: CGFloat { isHoldMode ? 186 : (isSelected ? 222 : 176) }
    private var cardHeight: CGFloat { isHoldMode ? 108 : (isSelected ? 118 : 98) }

    private var headerLabel: String {
        if offset < 0 {
            return "Deleted \(offset)"
        }
        return offset == 0 ? "Latest" : "#\(offset + 1)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: isDeleted ? "arrow.uturn.backward" : kindSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(isHighlighted ? palette.accentLight : .white.opacity(0.68))

                Text(headerLabel)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundColor(isHighlighted ? palette.accentLight : .white.opacity(0.68))

                Spacer()

                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(palette.accentLight)
                } else if isDeleted && !isHoldMode {
                    Image(systemName: "trash")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                }

                if isHoldMode {
                    ZStack {
                        if isChecked {
                            Circle()
                                .fill(palette.accentGradient)
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(palette.accentInk)
                        } else {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.45), lineWidth: 1.5)
                        }
                    }
                    .frame(width: 17, height: 17)
                }
            }

            cardBody
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(10)
        .frame(width: cardWidth, height: cardHeight)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                if isDeleted {
                    Color.black.opacity(isHighlighted ? 0.72 : 0.68)
                } else {
                    (isHighlighted ? palette.windowBackground.opacity(0.76) : Color.black.opacity(0.56))
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    isHighlighted ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(Color.white.opacity(isDeleted ? 0.10 : 0.14)),
                    lineWidth: isHighlighted ? 1.8 : 1
                )
        )
        .opacity(dimmed ? 0.35 : (isHighlighted ? 1.0 : (isHoldMode ? 0.90 : (isDeleted ? 0.65 : 0.80))))
        .shadow(
            color: .black.opacity(isHighlighted ? 0.50 : 0.28),
            radius: isHighlighted ? 14 : 6,
            y: isHighlighted ? 6 : 3
        )
    }

    @ViewBuilder
    private var cardBody: some View {
        switch item.kind {
        case .image:
            if let data = item.thumbnailData ?? item.imagePNGData, let nsImg = NSImage(data: data) {
                HStack(spacing: 8) {
                    Image(nsImage: nsImg)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: isSelected ? 88 : 66, height: isSelected ? 68 : 54)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Image")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.94))
                        Text(item.previewSubtitle)
                            .font(.system(size: 10))
                            .foregroundColor(palette.subtleText)
                            .lineLimit(1)
                    }
                }
            } else {
                Text("Image")
                    .font(.system(size: 11.5))
                    .foregroundColor(.white.opacity(0.85))
            }

        case .link:
            VStack(alignment: .leading, spacing: 3) {
                Text(item.previewTitle)
                    .font(.system(size: isSelected ? 12 : 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(2)
                Text(item.previewSubtitle)
                    .font(.system(size: 9.5))
                    .foregroundColor(palette.accentLight.opacity(0.82))
                    .lineLimit(1)
            }

        case .file:
            let fileCount = item.allFileURLs.count
            HStack(spacing: 8) {
                if let thumbData = item.thumbnailData, let nsImage = NSImage(data: thumbData) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(nsImage: nsImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: isSelected ? 60 : 46, height: isSelected ? 54 : 42)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                        if fileCount > 1 {
                            Text("\(fileCount)")
                                .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                                .foregroundColor(palette.accentInk)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(palette.accentGradient))
                                .offset(x: 4, y: 3)
                        }
                    }
                } else if let path = item.filePath {
                    ZStack(alignment: .bottomTrailing) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                            .resizable()
                            .frame(width: isSelected ? 34 : 28, height: isSelected ? 34 : 28)

                        if fileCount > 1 {
                            Text("\(fileCount)")
                                .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                                .foregroundColor(palette.accentInk)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(palette.accentGradient))
                                .offset(x: 4, y: 3)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.previewTitle)
                        .font(.system(size: isSelected ? 11.5 : 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                        .lineLimit(2)
                    Text(item.previewSubtitle)
                        .font(.system(size: 9.5))
                        .foregroundColor(palette.subtleText)
                        .lineLimit(1)
                }
            }

        case .text:
            VStack(alignment: .leading, spacing: 3) {
                Text(item.previewTitle)
                    .font(.system(size: isSelected ? 11.5 : 10.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.93))
                    .lineLimit(3)
                Spacer(minLength: 0)
                Text(item.previewSubtitle)
                    .font(.system(size: 9.5))
                    .foregroundColor(palette.subtleText)
            }
        }
    }

    private var kindSymbol: String {
        switch item.kind {
        case .text: return "doc.text"
        case .link: return "link"
        case .image: return "photo"
        case .file: return item.allFileURLs.count > 1 ? "doc.on.doc" : "doc"
        }
    }
}

private struct EmptyClipboardTrashHintCard: View {
    let deletedCount: Int
    let palette: TackpadPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(palette.accentLight)
                Text("Empty")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(palette.accentLight)
                Spacer()
            }

            Text("No active clips")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white.opacity(0.94))

            HStack(spacing: 4) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 9.5, weight: .bold))
                Text("Push left for \(deletedCount) deleted")
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundColor(palette.accentLight.opacity(0.88))
        }
        .padding(11)
        .frame(width: 210, height: 106)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                palette.windowBackground.opacity(0.70)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(palette.accentGradient, lineWidth: 1.5)
        )
    }
}

/// Screen-centered boxless strip showing running app icons and expandable app windows/full-screen Spaces.
struct AppScrubStripView: View {
    let state: AppScrubState
    let palette: TackpadPalette
    let maxStripWidth: CGFloat
    let expandUpward: Bool

    private let itemWidth: CGFloat = 102
    private let itemSpacing: CGFloat = 12

    private var stripWidth: CGFloat {
        let count = CGFloat(state.apps.count)
        let raw = count * itemWidth + max(0, count - 1) * itemSpacing
        return min(maxStripWidth, max(320, raw + 32))
    }

    private var selectedName: String {
        guard state.apps.indices.contains(state.selectedIndex) else { return "" }
        return state.apps[state.selectedIndex].localizedName ?? "App"
    }

    private var selectedWindows: [AppWindowItem] {
        state.selectedAppWindows
    }

    private var hasExpandableWindows: Bool {
        selectedWindows.count > 1 || selectedWindows.contains(where: \.isFullScreen)
    }

    var body: some View {
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: itemSpacing) {
                        ForEach(Array(state.apps.enumerated()), id: \.offset) { idx, app in
                            let isSelected = idx == state.selectedIndex
                            let dimmedForWindowPick = state.isWindowSelectionActive && !isSelected
                            VStack(spacing: 4) {
                                Group {
                                    if let icon = app.icon {
                                        Image(nsImage: icon)
                                            .resizable()
                                            .interpolation(.high)
                                    } else {
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .fill(Color.white.opacity(0.18))
                                    }
                                }
                                .frame(width: isSelected ? 96 : 62, height: isSelected ? 96 : 62)
                                .opacity(isSelected ? 1.0 : (dimmedForWindowPick ? 0.35 : 0.65))
                                .offset(y: isSelected ? -4 : 0)
                                .shadow(
                                    color: .black.opacity(isSelected ? 0.58 : 0.35),
                                    radius: isSelected ? 14 : 6,
                                    y: isSelected ? 6 : 2
                                )

                                Circle()
                                    .fill(idx == 0 ? palette.accentLight.opacity(0.85) : Color.clear)
                                    .frame(width: 5, height: 5)
                            }
                            .frame(width: itemWidth, height: 112, alignment: .bottom)
                            .id(idx)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(minWidth: stripWidth)
                    .animation(.spring(response: 0.18, dampingFraction: 0.82), value: state.selectedIndex)
                }
                .frame(width: stripWidth, height: 124)
                .onChange(of: state.selectedIndex) { _, newIndex in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(newIndex, anchor: .center)
                    }
                }
                .onAppear {
                    proxy.scrollTo(state.selectedIndex, anchor: .center)
                }
            }

            HStack(spacing: 6) {
                if state.isCancelHover {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(.red.opacity(0.95))
                    Text("Release to cancel")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.96))
                } else {
                    Text(selectedName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.96))
                        .lineLimit(1)

                    if hasExpandableWindows && !state.isWindowSelectionActive {
                        HStack(spacing: 2.5) {
                            Image(systemName: expandUpward ? "arrow.up" : "arrow.down")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("\(selectedWindows.count)")
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        }
                        .foregroundColor(palette.accentLight)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.black.opacity(state.isCancelHover ? 0.84 : 0.70))
                    .overlay(
                        Capsule()
                            .stroke(state.isCancelHover ? Color.red.opacity(0.55) : Color.clear, lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.35), radius: 6, y: 2)

            if state.isWindowListPeeked && !selectedWindows.isEmpty {
                ScrollViewReader { winProxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 5) {
                            ForEach(Array(selectedWindows.enumerated()), id: \.element.id) { wIdx, win in
                                let winSelected = state.isWindowSelectionActive && wIdx == state.selectedWindowIndex
                                HStack(spacing: 7) {
                                    Image(systemName: win.isFullScreen ? "arrow.up.left.and.arrow.down.right" : (win.browserTab != nil ? "globe" : "macwindow"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(winSelected ? palette.accentInk : (win.isFullScreen ? palette.accentLight : .white.opacity(0.75)))

                                    Text(win.title)
                                        .font(.system(size: 12, weight: winSelected ? .semibold : .medium))
                                        .foregroundColor(winSelected ? palette.accentInk : .white.opacity(0.92))
                                        .lineLimit(1)

                                    Spacer(minLength: 4)

                                    if win.isFullScreen {
                                        Text("Full Screen")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundColor(winSelected ? palette.accentInk.opacity(0.8) : palette.accentLight)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6.5)
                                .frame(width: min(max(stripWidth, 280), 360))
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(winSelected ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(Color.black.opacity(0.72)))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(
                                            winSelected ? palette.accentLight.opacity(0.9) : Color.white.opacity(0.14),
                                            lineWidth: 1
                                        )
                                )
                                .scaleEffect(winSelected ? 1.03 : 1.0)
                                .id(wIdx)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }
                    .frame(maxHeight: 175)
                    .onChange(of: state.selectedWindowIndex) { _, newIdx in
                        withAnimation(.easeOut(duration: 0.14)) {
                            winProxy.scrollTo(newIdx, anchor: .center)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(width: max(stripWidth, 380), alignment: .top)
        .frame(height: 365, alignment: .top)
        .preferredColorScheme(.dark)
    }
}

struct ValueHUDHostView: View {
    @ObservedObject var model: HUDViewModel

    var body: some View {
        if let info = model.info {
            ValueHUDView(info: info)
        }
    }
}

/// Top-center Liquid Glass 16-segment pill matching modern macOS notch HUD style.
struct ValueHUDView: View {
    let info: FloatingHUDInfo

    private let segmentCount = 16

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbolName)
                .font(.system(size: 16.5, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 22, alignment: .center)

            switch info.kind {
            case .appSwitch(let name):
                Text(name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            case .actionToast(let title, _):
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            case .volume(let muted, _):
                segmentedMeter(value: muted ? 0.0 : info.value)
            case .brightness, .keyboardLight:
                segmentedMeter(value: info.value)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 44)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                Color.black.opacity(0.22)
            }
        )
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.32), Color.white.opacity(0.09)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
        .preferredColorScheme(.dark)
    }

    private func segmentedMeter(value: Float) -> some View {
        let clamped = min(1.0, max(0.0, value))
        return HStack(spacing: 2.5) {
            ForEach(0..<segmentCount, id: \.self) { idx in
                let segStart = Float(idx) / Float(segmentCount)
                let segEnd = Float(idx + 1) / Float(segmentCount)
                let fillRatio = CGFloat(min(1.0, max(0.0, (clamped - segStart) / (segEnd - segStart))))

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(Color.white.opacity(0.22))

                        if fillRatio > 0 {
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(Color.white)
                                .frame(width: geo.size.width * fillRatio)
                        }
                    }
                }
                .frame(width: 9.5, height: 4.5)
            }
        }
    }

    private var symbolName: String {
        switch info.kind {
        case .volume(let muted, let headphones):
            if muted || info.value <= 0.001 { return "speaker.slash.fill" }
            if headphones { return "headphones" }
            return info.value < 0.34 ? "speaker.wave.1.fill" : (info.value < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
        case .brightness:
            return "sun.max.fill"
        case .keyboardLight:
            return "keyboard"
        case .appSwitch:
            return "square.on.square"
        case .actionToast(_, let symbol):
            return symbol
        }
    }
}

struct EdgeZonesOverlayView: View {
    @ObservedObject var settings: AppSettings
    let onClose: () -> Void

    private var palette: TackpadPalette {
        TackpadTheme.palette(for: settings.appTheme)
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                TackpadBadgeIcon(size: 22)
                Text("Tackpad Edge Zones")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
            }

            TrackpadDiagramView(config: settings.config)
                .frame(width: 340, height: 220)

            HStack(spacing: 10) {
                Label(settings.config.activationKey.rawValue, systemImage: "keyboard")
                Text("·")
                Label(settings.config.edgeSensitivity.label, systemImage: "dial.medium")
            }
            .font(.system(size: 11.5))
            .foregroundColor(.white.opacity(0.68))
        }
        .padding(18)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                palette.windowBackground.opacity(0.75)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(palette.cardBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 24, y: 10)
        .environment(\.tackpadPalette, palette)
        .preferredColorScheme(.dark)
    }
}

struct AppSwitcherHUDView: View {
    @ObservedObject var settings: AppSettings
    let apps: [NSRunningApplication]
    let onSelect: (NSRunningApplication) -> Void
    let onDismiss: () -> Void

    private var palette: TackpadPalette {
        TackpadTheme.palette(for: settings.appTheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Switch App")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
            }

            if apps.isEmpty {
                Text("No running apps")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(12)
            } else {
                HStack(spacing: 10) {
                    ForEach(apps.prefix(8), id: \.processIdentifier) { app in
                        Button {
                            onSelect(app)
                        } label: {
                            VStack(spacing: 6) {
                                if let icon = app.icon {
                                    Image(nsImage: icon)
                                        .resizable()
                                        .frame(width: 42, height: 42)
                                } else {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color.white.opacity(0.12))
                                        .frame(width: 42, height: 42)
                                }
                                Text(app.localizedName ?? "App")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.white.opacity(0.92))
                                    .lineLimit(1)
                                    .frame(width: 68)
                            }
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                palette.windowBackground.opacity(0.78)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(palette.cardBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
        .environment(\.tackpadPalette, palette)
        .preferredColorScheme(.dark)
    }
}
