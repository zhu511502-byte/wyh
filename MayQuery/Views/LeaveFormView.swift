import Foundation
import SwiftUI

/// 请假表单字段行（原生 Form/List 风格）。
struct LeaveFormFieldRow: View {
    let field: LeaveFormField

    var body: some View {
        if field.isCompact && field.attachments.isEmpty {
            LabeledContent {
                Text(field.value.isEmpty ? "—" : field.value)
                    .font(.subheadline)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            } label: {
                Label {
                    Text(field.label)
                } icon: {
                    Image(systemName: field.icon)
                        .foregroundStyle(.indigo)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Label {
                    Text(field.label)
                } icon: {
                    Image(systemName: field.icon)
                        .foregroundStyle(.indigo)
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if !field.attachments.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(field.attachments) { attachment in
                            attachmentRow(attachment)
                        }
                    }
                } else {
                    Text(field.value.isEmpty ? "—" : field.value)
                        .font(.subheadline)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private func attachmentRow(_ attachment: LeaveFormAttachment) -> some View {
        if let url = URL(string: attachment.url),
           let scheme = url.scheme?.lowercased(),
           scheme == "https" {
            Link(destination: url) {
                Label {
                    Text(attachment.name).lineLimit(2)
                } icon: {
                    Image(systemName: "paperclip")
                }
                .font(.footnote)
            }
        } else {
            Label(attachment.name, systemImage: "paperclip")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
