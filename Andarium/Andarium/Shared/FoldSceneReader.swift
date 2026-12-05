// SPDX-License-Identifier: GPL-2.0-or-later

import AndariumCore
import UIKit

/// Reads what the system says of the folding display a scene is on.
///
/// 上游用 `UIHingeInteraction` 与 `UIView.reservedRegions`，两者都是 iOS 27
/// 才有的 API。本移植版最低系统版本是 iOS 18，取不到折叠信息，所以这里只保留
/// 原来的接口，除测试注入的 `stub` 之外永不产生读数；上层于是走的正是
/// 「屏幕不折叠」那条路。
@MainActor
final class FoldSceneReader {
    /// 铰链状态：系统在本平台上永远不报告，恒为 nil。
    private(set) var hinge: FoldReading.Hinge?
    /// Called when the hinge reported a status that differs from the last.
    var hingeDidChange: (() -> Void)?
    /// A reading a test supplies in place of the system's.
    var stub: (@MainActor () -> FoldReading?)?

    /// The system reports a hinge: the display folds.
    var reportsHinge: Bool { hinge != nil }

    func attach(to view: UIView) {
        _ = view
    }

    /// The scene root's view as the system reports it now; nil on a display
    /// that does not fold.
    func read(_ view: UIView) -> FoldReading? {
        if let stub { return stub() }
        _ = view
        return nil
    }
}
