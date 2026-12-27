import ViciousSIDPlayerCore

// Die zugrunde liegenden Arrays bleiben unverändert geteilt. In das Wire-Format
// werden potenziell große Auditberichte nur abgebildet, wenn sich ihr Inhalt ändert.
struct DesktopCollectionSnapshot: Equatable {
    let canApply: Bool
    let busy: Bool
    let error: String
    let completion: String
    let areas: Set<PersonalCollectionArea>
    let auditing: Bool
    let hasReport: Bool
    let skipped: Int
    let summary: String
    let conflicts: [PersonalCollectionConflict]
    let repairs: [CollectionAuditIssue]
    let unresolved: [PersonalCollectionUnresolved]
    let selectedRepairs: Set<String>
    let acceptedPaths: Set<PersonalCollectionReference>

    @MainActor
    init(controller: PersonalCollectionController, exportNotice: String?) {
        let preview = controller.preview
        canApply = controller.canApply
        busy = controller.isBusy
        error = controller.error ?? ""
        completion = controller.completion ?? exportNotice ?? ""
        areas = controller.areas
        auditing = controller.isAuditing
        hasReport = controller.auditReport != nil
        skipped = preview?.skippedPathEntries ?? 0
        if let preview {
            summary =
                CoreLocalization.format(
                    "%@ neu · %@ aktualisiert · %@ unverändert · %@ nicht zugeordnet", preview.additions,
                    preview.updates, preview.duplicates, preview.skippedPathEntries)
        } else if auditing {
            summary = CoreLocalization.format(
                "Sammlung wird geprüft … %@/%@", controller.auditProgress,
                controller.auditTotal)
        } else if let audit = controller.auditReport {
            let counts = CoreLocalization.format(
                "%@ Dateien geprüft, %@ lesbare SID-Titel, %@ Hinweise",
                audit.fileCount, audit.validCount, audit.issues.count)
            summary = counts + (audit.inventoryWarning.map { " · " + $0 } ?? "")
        } else {
            summary = ""
        }
        conflicts = preview?.conflicts ?? []
        repairs = controller.auditReport?.issues ?? []
        unresolved = preview?.unresolved ?? []
        selectedRepairs = controller.auditSelection
        acceptedPaths = controller.acceptedPaths
    }

    var event: DesktopState.Collection {
        let repairIssues: [DesktopState.Collection.Issue] = repairs.map {
            .init(
                kind: "repair", id: $0.id, category: $0.kind.title,
                detail: $0.detail + " · " + $0.paths.joined(separator: ", "),
                checkable: $0.canRepair, selected: selectedRepairs.contains($0.id))
        }
        let pathIssues: [DesktopState.Collection.Issue] = unresolved.map { item in
            let unverified: Bool
            if case .unverified = item.resolution { unverified = true } else { unverified = false }
            let detail =
                unverified
                ? CoreLocalization.string("Pfadzuordnung ohne bestätigte Prüfsumme")
                : CoreLocalization.string("Nicht eindeutig zugeordnet")
            return .init(
                kind: "path", reference: item.reference, detail: item.reference.path + " · " + detail,
                checkable: unverified, selected: acceptedPaths.contains(item.reference))
        }
        return .init(
            canApply: canApply, busy: busy, error: error, completion: completion,
            canRepair: !selectedRepairs.isEmpty && !busy, areas: areas.map(\.rawValue).sorted(), auditing: auditing,
            hasReport: hasReport,
            skipped: skipped, summary: summary,
            conflicts: conflicts.map {
                .init(
                    id: $0.id, label: $0.label, canUseImported: $0.canUseImported,
                    existing: $0.existingValue, imported: $0.importedValue)
            },
            issues: repairIssues + pathIssues)
    }
}
