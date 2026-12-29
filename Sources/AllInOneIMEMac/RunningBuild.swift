import Foundation
import MachO

public enum RunningBuild {
    public static let uuid: UUID? = _dyld_get_image_header(0).flatMap { uuid(of: $0) }

    static func uuid(of image: UnsafePointer<mach_header>) -> UUID? {
        let header = UnsafeRawPointer(image)
        guard image.pointee.magic == MH_MAGIC_64 else { return nil }
        var place = header + MemoryLayout<mach_header_64>.size
        for _ in 0..<image.pointee.ncmds {
            let command = place.loadUnaligned(as: load_command.self)
            if command.cmd == UInt32(LC_UUID) {
                return UUID(uuid: place.loadUnaligned(as: uuid_command.self).uuid)
            }
            place += Int(command.cmdsize)
        }
        return nil
    }
}
