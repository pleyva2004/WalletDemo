import AppIntents
import Foundation

struct TicketEntity: AppEntity, IndexedEntity {
    var id: String
    var eventName: String
    var eventDate: Date
    var venue: String
    var seat: String
    var barcodeRef: String
    var transferable: Bool

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Ticket"

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(eventName)", subtitle: "\(venue)")
    }

    static var defaultQuery = TicketQuery()
}

struct TicketQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [TicketEntity] {
        guard let entity = loadFixtureEntity() else { return [] }
        return identifiers.contains(entity.id) ? [entity] : []
    }

    func suggestedEntities() async throws -> [TicketEntity] {
        return loadFixtureEntity().map { [$0] } ?? []
    }
}

// MARK: - Private loader

private struct FixtureTicket: Decodable {
    var ticketId: String
    var eventName: String
    var eventDate: String
    var venue: String
    var seat: String
    var barcodeRef: String
    var transferable: Bool
}

private struct FixtureFile: Decodable {
    var ticket: FixtureTicket
}

private func loadFixtureEntity() -> TicketEntity? {
    guard let url = Bundle.main.url(forResource: "demo-fixtures", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let fixture = try? JSONDecoder().decode(FixtureFile.self, from: data)
    else { return nil }

    let t = fixture.ticket
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    // Try with fractional seconds first, fall back without
    let date = formatter.date(from: t.eventDate) ?? {
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        return f2.date(from: t.eventDate) ?? Date()
    }()

    return TicketEntity(
        id: t.ticketId,
        eventName: t.eventName,
        eventDate: date,
        venue: t.venue,
        seat: t.seat,
        barcodeRef: t.barcodeRef,
        transferable: t.transferable
    )
}
