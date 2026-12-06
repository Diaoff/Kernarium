// SPDX-License-Identifier: GPL-2.0-or-later

import AndariumCore
import SwiftUI

/// 定制版首页最上面那一块：已安装的 Android 应用排成图标墙，点一下就开。
/// 没有应用时给一行提示，导入入口在右上角的「+」。
struct AndroidWallSection: View {
    @Environment(AppModel.self) private var model

    private var installed: [AndroidApp] {
        model.androidApps.apps.filter { !$0.builtIn }
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 72, maximum: 92), spacing: 18, alignment: .top)]
    }

    var body: some View {
        if installed.isEmpty {
            empty
        } else {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                ForEach(installed) { app in
                    Button {
                        model.requestAndroidApp(app.component, label: app.label)
                    } label: {
                        VStack(spacing: 6) {
                            AndroidAppIconView(app: app, size: 64)
                            Text(verbatim: app.label)
                                .font(.caption)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(app.label))
                    .accessibilityIdentifier("wall-app-\(app.id)")
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 30))
                .foregroundStyle(.tertiary)
            Text("还没有安装应用")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("点右上角「+」导入 APK")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }
}
