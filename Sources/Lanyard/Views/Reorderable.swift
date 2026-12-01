import SwiftUI
import UniformTypeIdentifiers
import LanyardCore

/// Which row is being dragged. Rows reorder live as the drag passes over them.
@MainActor final class DragState: ObservableObject {
    @Published private(set) var id: String?

    func begin(_ id: String) {
        self.id = id
        // A drag can end anywhere, even outside the panel, without telling the drop targets.
        // The mouse button coming up is the one signal that always arrives.
        Task { @MainActor in
            while NSEvent.pressedMouseButtons != 0 { try? await Task.sleep(for: .milliseconds(60)) }
            withAnimation(.easeOut(duration: 0.18)) { self.id = nil }
        }
    }
}

/// Drag a row over another row in the same section and it takes that row's place, live.
struct Reorderable: ViewModifier {
    @Environment(\.ink) private var ink
    @EnvironmentObject var store: RepoStore
    @EnvironmentObject var drag: DragState
    let repo: Repo
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content
                .onDrag {
                    drag.begin(repo.id)
                    return NSItemProvider(object: repo.id as NSString)
                } preview: {
                    Text(repo.name).font(.geist(13, medium: true)).foregroundStyle(ink.text)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(ink.ground, in: RoundedRectangle(cornerRadius: 6))
                }
                .onDrop(of: [.text], delegate: RowDrop(target: repo.id, store: store, drag: drag))
        } else {
            content
        }
    }
}

private struct RowDrop: DropDelegate {
    let target: String
    let store: RepoStore
    let drag: DragState

    func dropEntered(info: DropInfo) {
        MainActor.assumeIsolated {
            guard let id = drag.id, id != target else { return }
            withAnimation(.snappy(duration: 0.22)) { store.move(id, onto: target) }
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool { true }  // the order already changed while dragging
}
