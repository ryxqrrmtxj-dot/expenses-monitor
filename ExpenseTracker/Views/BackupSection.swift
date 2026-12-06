import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct BackupSection: View {
    @Environment(\.modelContext) private var context
    @State private var lastBackup: URL?
    @State private var showImporter = false
    @State private var pending: BackupFile?
    @State private var message: String?

    var body: some View {
        Section {
            Button("Back up now") { backUp() }
            if let lastBackup {
                ShareLink("Share \(lastBackup.lastPathComponent)", item: lastBackup)
            }
            Button("Restore from backup…") { showImporter = true }
                .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                    load(result)
                }
        } header: {
            Text("Backup")
        } footer: {
            Text("Backups are saved in the app's Files folder under Backups. Deleting the app deletes your data, so back up first.")
        }
        .alert("Replace all data?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button("Replace", role: .destructive) { restore() }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: {
            if let p = pending {
                Text("Replace all data with the backup from \(Formatters.make("dd.MM.yyyy HH:mm").string(from: p.exportedAt))? (\(p.expenses.count) expenses)")
            }
        }
        .alert("Backup", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private func backUp() {
        do {
            lastBackup = try BackupService.writeBackup(context: context)
            message = "Backup saved."
        } catch {
            message = "Backup failed: \(error.localizedDescription)"
        }
    }

    private func load(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            pending = try BackupService.decode(try Data(contentsOf: url))
        } catch {
            message = error.localizedDescription
        }
    }

    private func restore() {
        guard let file = pending else { return }
        pending = nil
        do {
            try BackupService.restore(file, into: context)
            AppLock.shared.reloadFromDefaults()
            DataChangeHandler.schedule(context: context)
            message = "Backup restored."
        } catch {
            message = "Restore failed: \(error.localizedDescription)"
        }
    }
}
