import AppKit
import GrowthCore
import SwiftUI
import XCTest
@testable import GrowthUI

final class GardenEffectTests: XCTestCase {
    func testEachSecretMatchesExactlyOneArrangement() throws {
        var matches: [GardenSecret] = []
        for species in Species.allCases {
            for variant in PlantVariant.allCases {
                for planter in Planter.allCases {
                    if let secret = GardenSecret.match(species, variant, planter) {
                        XCTAssertEqual(secret.species, species)
                        XCTAssertEqual(secret.variant, variant)
                        XCTAssertEqual(secret.planter, planter)
                        XCTAssertFalse(secret.hint.isEmpty)
                        matches.append(secret)
                    }
                }
            }
        }
        XCTAssertGreaterThanOrEqual(matches.count, 5)
        XCTAssertEqual(Set(matches), Set(GardenSecret.allCases))
        XCTAssertEqual(matches.count, GardenSecret.allCases.count)
        XCTAssertEqual(GardenSecret.match(.moonDig, .original, .moon), .satellite)
        XCTAssertEqual(GardenVisitor.allCases.count, 5)
        XCTAssertEqual(try JSONDecoder().decode([GardenSecret].self, from: JSONEncoder().encode(matches)), matches)
    }

    @MainActor
    private func pixels<Content: View>(_ view: Content) throws -> Data {
        let image = try XCTUnwrap(ImageRenderer(content: view).cgImage)
        let frame = NSBitmapImageRep(cgImage: image)
        for x in [0, image.width - 1] {
            for y in [0, image.height - 1] {
                XCTAssertEqual(frame.colorAt(x: x, y: y)?.alphaComponent, 0)
            }
        }
        return try XCTUnwrap(frame.representation(using: .png, properties: [:]))
    }

    @MainActor
    func testEveryEffectArrivesMovesAndClearsTheTransparentCanvas() throws {
        func render(_ effect: GardenEffect, at phase: Double) throws -> Data {
            let frame = GardenEffectFrame(effect: effect, progress: 0.8, phase: phase)
            return try pixels(frame.frame(width: 240, height: 264))
        }

        let blank = try render(.planter(.terracotta), at: 0.5)
        let events = GardenVisitor.allCases.map(GardenEffect.visitor)
            + GardenSecret.allCases.map(GardenEffect.secret)
            + Planter.allCases.filter { $0 != .terracotta }.map(GardenEffect.planter)
        var frames = Set<Data>()
        for event in events {
            XCTAssertGreaterThan(event.duration, 0)
            XCTAssertLessThanOrEqual(event.duration, 10)
            XCTAssertEqual(try render(event, at: 0), blank)
            XCTAssertEqual(try render(event, at: 1), blank)
            let middle = try render(event, at: 0.48)
            XCTAssertNotEqual(middle, blank, String(describing: event))
            XCTAssertNotEqual(middle, try render(event, at: 0.18))
            frames.insert(middle)
        }
        XCTAssertEqual(frames.count, events.count)
    }

    @MainActor
    func testAlbumIconsHaveDistinctTransparentArtwork() throws {
        var images = Set<Data>()
        for visitor in GardenVisitor.allCases {
            images.insert(try pixels(VisitorIcon(visitor: visitor).frame(width: 72, height: 72)))
        }
        for secret in GardenSecret.allCases {
            images.insert(try pixels(SecretIcon(secret: secret).frame(width: 72, height: 72)))
        }
        XCTAssertEqual(images.count, GardenVisitor.allCases.count + GardenSecret.allCases.count)
    }
}
