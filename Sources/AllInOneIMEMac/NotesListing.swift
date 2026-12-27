import Foundation
import AllInOneIMECore

extension NotesFormat {
    public static func entries(from result: NSAppleEventDescriptor, limit: Int) -> [Entry]? {
        let columns = items(result)
        guard columns.count == 3, columns.allSatisfy({ $0.descriptorType == listType }) else { return nil }
        let (ids, names, dates) = (items(columns[0]), items(columns[1]), items(columns[2]))
        let all = ids.indices.compactMap { i -> Entry? in
            guard let id = ids[i].stringValue, !id.isEmpty else { return nil }
            return Entry(
                id: id, title: i < names.count ? names[i].stringValue ?? "" : "",
                modified: i < dates.count ? dates[i].dateValue ?? .distantPast : .distantPast)
        }
        return Array(all.sorted { $0.modified > $1.modified }.prefix(max(limit, 0)))
    }

    private static let listType: FourCharCode = 0x6C69_7374

    private static func items(_ list: NSAppleEventDescriptor) -> [NSAppleEventDescriptor] {
        guard list.descriptorType == listType else { return [] }
        return (0..<list.numberOfItems).compactMap { list.atIndex($0 + 1) }
    }
}
