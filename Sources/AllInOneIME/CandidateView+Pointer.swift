import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    func rowFrame(_ index: Int) -> NSRect? {
        rowLayouts.indices.contains(index) ? rowLayouts[index].frame : nil
    }

    func chipPart(at point: NSPoint) -> ChipPart? {
        guard let frames = chipFrames else { return nil }
        return frames.source.contains(point) ? .source : frames.target.contains(point) ? .target : nil
    }

    func handoffTarget(at point: NSPoint) -> Int? {
        handoffTargets.firstIndex { $0.targetFrame.contains(point) }
    }

    func hover(_ event: NSEvent) {
        guard keptFooter == nil else { return }
        let point = convert(event.locationInWindow, from: nil)
        (hovered, hoveredChip, hoveredHandoff, hoveredSettings) = (row(at: point), chipPart(at: point), handoffTarget(at: point), isOnSettings(point))
    }
}
