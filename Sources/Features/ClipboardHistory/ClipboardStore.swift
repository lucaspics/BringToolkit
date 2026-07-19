import Foundation

/// Histórico com capacidade fixa (padrão 10), sem duplicatas.
/// O item mais recente fica no índice 0.
final class ClipboardStore {
    let capacity: Int
    private(set) var items: [ClipboardItem] = []

    init(capacity: Int = 10) {
        self.capacity = capacity
    }

    func add(_ item: ClipboardItem) {
        // Se já existir (em qualquer posição), remove para reinserir no topo.
        items.removeAll { $0 == item }
        items.insert(item, at: 0)
        if items.count > capacity {
            items.removeLast(items.count - capacity)
        }
    }
}
