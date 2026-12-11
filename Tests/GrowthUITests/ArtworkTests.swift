import AppKit
import GrowthCore
import SwiftUI
import XCTest
@testable import GrowthUI

final class ArtworkTests: XCTestCase {
    @MainActor
    func testVariantReplaysGrowFromSeedWithAllPlanters() async throws {
        let export = ProcessInfo.processInfo.environment["GROWTH_VARIANT_EXPORT"].map { URL(fileURLWithPath: $0) }
        if let export {
            try FileManager.default.createDirectory(at: export, withIntermediateDirectories: true)
        }
        for species in Species.allCases {
            for variant in [PlantVariant.second, .fourth, .mutation] {
                let title = species.name + variant.name(for: species)
                let frames = try [0.0, 0.25, 0.54, 0.88, 1.0].map { progress -> Data in
                    let bitmap = try raster(species, variant, growth: progress)
                    return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                }
                XCTAssertEqual(Set(frames).count, frames.count, title)
                for pot in Planter.allCases {
                    let preview = GrowthReplay(species: species, variant: variant, planter: pot)
                    XCTAssertEqual(preview.drawing(at: 1).potBounds, BotanicalDrawing(potOnly: pot).potBounds, title)
                }
                if let export {
                    let file = export.appendingPathComponent("\(species.rawValue)-\(variant.requiredMaturities).gif")
                    let preview = GrowthReplay(species: species, variant: variant, planter: .terracotta)
                    try await preview.export(to: file) { _ in }
                }
            }
        }
    }

    @MainActor
    private func raster(_ species: Species, _ variant: PlantVariant, growth: Double = 1,
                        phase: Double = 0, night: Bool = false) throws -> NSBitmapImageRep {
        let drawing = BotanicalDrawing(species, progress: growth, motion: SpecimenMotion(phase: phase),
                                       variant: variant, night: night)
        let view = PlantCanvas(drawing: drawing).frame(width: 240, height: 264)
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: view).cgImage))
        for x in stride(from: 0, to: 240, by: 2) {
            XCTAssertEqual(bitmap.colorAt(x: x, y: 0)?.alphaComponent, 0, species.name)
        }
        for y in stride(from: 0, to: 264, by: 2) {
            XCTAssertEqual(bitmap.colorAt(x: 0, y: y)?.alphaComponent, 0, species.name)
            XCTAssertEqual(bitmap.colorAt(x: 239, y: y)?.alphaComponent, 0, species.name)
        }
        return bitmap
    }

    @MainActor
    func testAllSilhouettesAndTapMotionsForEverySpecies() throws {
        for species in Species.allCases {
            var silhouettes = Set<Data>()
            for variant in PlantVariant.allCases {
                let still = try raster(species, variant)
                let pixels = try XCTUnwrap(still.representation(using: .png, properties: [:]))
                let moving = try raster(species, variant, phase: 0.46)
                XCTAssertNotEqual(moving.representation(using: .png, properties: [:]), pixels, species.name)
                let restored = try raster(species, variant, phase: 1)
                XCTAssertEqual(restored.representation(using: .png, properties: [:]), pixels, species.name)
                var shape = Data()
                for y in stride(from: 3, to: 190, by: 3) {
                    for x in stride(from: 3, to: 238, by: 3) {
                        shape.append(still.colorAt(x: x, y: y)?.alphaComponent == 1 ? 1 : 0)
                    }
                }
                silhouettes.insert(shape)
            }
            XCTAssertEqual(silhouettes.count, PlantVariant.allCases.count, species.name)
        }
    }

    @MainActor
    func testNightDetailsPreservePotAndSeedProgress() throws {
        let pot = BotanicalDrawing(potOnly: .terracotta)
        for species in Species.allCases {
            for variant in PlantVariant.allCases {
                let name = species.name + variant.name(for: species)
                let day = try raster(species, variant)
                let night = try raster(species, variant, night: true)
                let sprout = try raster(species, variant, growth: 0.25, night: true)
                let nightPixels = night.representation(using: .png, properties: [:])
                XCTAssertNotEqual(day.representation(using: .png, properties: [:]), nightPixels, name)
                XCTAssertNotEqual(sprout.representation(using: .png, properties: [:]), nightPixels, name)
                XCTAssertEqual(day.colorAt(x: 120, y: 230), night.colorAt(x: 120, y: 230), name)
                let seed = BotanicalDrawing(species, progress: 0, variant: variant, night: true)
                XCTAssertEqual(seed.potBounds, pot.potBounds, name)
                XCTAssertFalse(seed.contains(pt(120, 100)), name)
                XCTAssertTrue(seed.onPot(pt(120,230)), name)
            }
        }
        if let directory = ProcessInfo.processInfo.environment["GROWTH_ARTWORK_EXPORT"] {
            for night in [false, true] {
                try exportReference(night: night, to: URL(fileURLWithPath: directory))
            }
        }
    }

    @MainActor
    private func exportReference(night: Bool, to folder: URL) throws {
        let plants = Species.allCases
        let sheet = VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(stride(from: 0, to: plants.count, by: 2)), id: \.self) { start in
                HStack(spacing: 30) {
                    ForEach(Array(plants[start...].prefix(2))) { species in
                        HStack(spacing: 4) {
                            ForEach(PlantVariant.allCases) { variant in
                                VStack(spacing: 4) {
                                    PlantCanvas(drawing: BotanicalDrawing(species, progress: 1, variant: variant, night: night))
                                        .frame(width: 152, height: 167)
                                    Text(variant == .original ? species.name : variant.name(for: species)).font(.system(size: 13))
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .foregroundStyle(night ? Color.white : Color.black)
        .background(night ? Color(red: 0.10, green: 0.13, blue: 0.19) : Color(red: 0.96, green: 0.95, blue: 0.91))
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: sheet).cgImage))
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: folder.appendingPathComponent(night ? "night.png" : "day.png"))
    }
}
