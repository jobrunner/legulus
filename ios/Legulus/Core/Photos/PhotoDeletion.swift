import Foundation

/// Deletes a photo: row and file right away. A photo that is already on
/// the server is removed there through the outbox (works offline); one
/// that was never uploaded leaves nothing to do, unless its sample is
/// on the server, then a tombstone by client UUID catches an upload
/// still in flight.
///
/// Used by the sample editor's strip and the photo viewer.
struct PhotoDeletion {
    let photos: LocalPhotoStore
    let samples: LocalSampleStore

    /// Deletes the photo `photoID` of sample `sampleID`. Returns the
    /// deleted row; nil when it was gone already.
    @discardableResult
    func delete(photoID: String, sampleID: String) throws -> LocalPhoto? {
        // Read the row afresh: the sync may have set its backend id
        // since the caller loaded it.
        guard let photo = try photos.fetchBySample(sampleID).first(where: { $0.id == photoID }) else {
            return nil
        }
        // Row and server mutation in one transaction, the file after the
        // commit (like `LocalSampleStore.deleteSample`).
        try photos.delete(id: photo.id, queueing: serverDelete(for: photo))
        PhotoStorage.delete(relativePath: photo.localPath)
        return photo
    }

    private func serverDelete(for photo: LocalPhoto) -> PendingMutation? {
        var entityID: String?
        var payload = Data("{}".utf8)
        if let backendID = photo.backendId, !backendID.isEmpty {
            entityID = backendID
        } else {
            let sampleOnServer = !((try? samples.fetchById(photo.sampleId))?.backendId ?? "").isEmpty
            guard sampleOnServer,
                  let tombstone = try? JSONEncoder().encode(PhotoDeletePayload(clientUUID: photo.clientUuid))
            else { return nil }
            payload = tombstone
        }
        return PendingMutation(
            id: UUID().uuidString, entityType: .samplePhoto, entityId: entityID, op: .delete,
            payloadJson: payload, createdAt: Date(), attempts: 0, lastAttemptAt: nil, lastError: nil
        )
    }
}
