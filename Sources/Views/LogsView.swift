import SwiftUI
import UIKit

struct LogsView: View {
    @EnvironmentObject private var controller: BackupController

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("运行日志")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text("最近 \(controller.status?.logs.count ?? 0) 条记录")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    Button {
                        let text = (controller.status?.logs ?? []).joined(separator: "\n")
                        UIPasteboard.general.string = text
                        Haptics.success()
                        controller.showToast("已复制日志到剪贴板", isError: false)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 38, height: 38)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)

                    Button {
                        Haptics.light()
                        Task { _ = await controller.refreshStatus(silentOnError: false) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 38, height: 38)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                }

                LiquidGlassCard(cornerRadius: 24, padding: 14) {
                    if let logs = controller.status?.logs, !logs.isEmpty {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(logs.reversed().enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                                    .foregroundStyle(colorFor(line))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                Divider().opacity(0.25)
                            }
                        }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "doc.text")
                                .font(.system(size: 32))
                                .foregroundStyle(.secondary)
                            Text("暂无日志数据")
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 112)
        }
        .refreshable {
            _ = await controller.refreshStatus(silentOnError: false)
        }
    }

    private func colorFor(_ line: String) -> Color {
        if line.contains("出错") || line.contains("失败") || line.contains("错误") {
            return .red
        }
        if line.contains("推迟") || line.contains("跳过") || line.contains("重启") || line.contains("警告") || line.contains("中断") {
            return .orange
        }
        if line.contains("完成") || line.contains("成功") || line.contains("已启动") || line.contains("恢复") {
            return .green
        }
        if line.contains("步骤 ") || line.contains("========") {
            return .blue
        }
        return .primary.opacity(0.86)
    }
}
