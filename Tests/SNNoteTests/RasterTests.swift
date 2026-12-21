// Copyright 2026 ALTESSA SOLUTIONS INC.
// Use of this source code is governed by an MIT-style license that can be
// found in the LICENSE file.

import CoreGraphics
import Foundation
import ImageIO
import SNNote
import Testing

// The raster's own API: building one, reading a pixel, stacking, and handing
// it to the platform as an image.

/// A raster refuses planes whose sizes do not match its width and height, and
/// keeps planes that match exactly as it was given them.
@Test func aRasterRefusesPlanesOfTheWrongSize() throws {
    #expect(SNRaster(width: 2, height: 2, gray: [0, 0, 0], alpha: [255, 255, 255, 255]) == nil)
    #expect(SNRaster(width: -1, height: 2, gray: [], alpha: []) == nil)
    #expect(SNRaster(width: Int.max, height: 2, gray: [], alpha: []) == nil)

    // Planes that match are kept as given, pixel for pixel.
    let raster = try #require(SNRaster(width: 2, height: 1, gray: [1, 2], alpha: [255, 128]))
    #expect(raster.width == 2 && raster.height == 1)
    #expect(raster.gray == [1, 2])
    #expect(raster.alpha == [255, 128])
}

/// A raster whose pixel count overflows is empty.
@Test func aRasterTooLargeToCountIsEmpty() {
    let raster = SNRaster(width: Int.max, height: Int.max)
    #expect(raster.width == 0 && raster.height == 0 && raster.gray.isEmpty)
}

/// Reading a pixel outside the raster answers `nil`.
@Test func aPixelOutsideTheRasterIsNil() throws {
    let raster = try #require(SNRaster(width: 2, height: 1, gray: [10, 20], alpha: [255, 0]))
    #expect(raster.pixel(x: 1, y: 0)?.gray == 20)
    #expect(raster.pixel(x: 1, y: 0)?.alpha == 0)
    #expect(raster.pixel(x: 2, y: 0) == nil)
    #expect(raster.pixel(x: 0, y: 1) == nil)
    #expect(raster.pixel(x: -1, y: 0) == nil)
}

/// Covered replaces, uncovered shows through, half covered blends.
@Test func stackingBlendsByCoverage() throws {
    let top = try #require(SNRaster(width: 3, height: 1, gray: [0, 0, 0], alpha: [255, 0, 128]))
    let below = try #require(SNRaster(width: 3, height: 1, gray: [200, 200, 200], alpha: [255, 255, 255]))
    let stacked = try top.over(below)
    #expect(stacked.gray[0] == 0)
    #expect(stacked.gray[1] == 200)
    #expect((95...105).contains(stacked.gray[2]))
    #expect(stacked.alpha == [255, 255, 255])

    let wrong = SNRaster(width: 2, height: 1)
    #expect(throws: SNParseError.self) { try top.over(wrong) }
}

/// Flattening composes the raster over white paper by its coverage.
@Test func flatteningPutsTheRasterOnPaper() throws {
    let raster = try #require(SNRaster(width: 3, height: 1, gray: [0, 0, 0], alpha: [255, 0, 128]))
    let paper = raster.flattened()
    #expect(paper.gray[0] == 0)
    #expect(paper.gray[1] == 255)
    #expect((120...135).contains(paper.gray[2]))
    #expect(paper.alpha == [255, 255, 255])
}

/// A page's raster goes out as a PNG and comes back as the same greys.
@Test func aRasterRoundTripsThroughPNG() throws {
    let page = try Corpus.notebook("heading-n5-20260016-backgrounds-marker.note").pages[1]
    let raster = try page.raster()
    let image = try #require(raster.cgImage())
    #expect(image.width == raster.width && image.height == raster.height)

    let png = try #require(raster.pngData())
    let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
    let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(decoded.width == 1920 && decoded.height == 2560)
    let back = try Notelib.grayRaster(png: png)
    #expect(back.gray == raster.gray)
}

/// An empty raster makes no image and no PNG.
@Test func anEmptyRasterHasNoImage() {
    #expect(SNRaster(width: 0, height: 0).cgImage() == nil)
    #expect(SNRaster(width: 0, height: 0).pngData() == nil)
}

/// Stacking by partial coverage keeps the weighted grey.
@Test func partialCoveragePreservesTheWeightedGray() throws {
    let top = try #require(SNRaster(width: 3, height: 1, gray: [120, 0, 255], alpha: [1, 1, 1]))
    let below = try #require(SNRaster(width: 3, height: 1, gray: [120, 200, 0], alpha: [1, 1, 1]))
    let stacked = try top.over(below)

    #expect(stacked.gray == [120, 99, 127])
    #expect(stacked.alpha == [2, 2, 2])
}

/// A page size that is not finite or does not fit in memory throws.
@Test func unrepresentablePageSizesThrow() {
    let sizes = [
        CGSize(width: CGFloat.infinity, height: 1), CGSize(width: 1, height: CGFloat.nan),
        CGSize(width: CGFloat.greatestFiniteMagnitude, height: 1), CGSize(width: CGFloat(1 << 62), height: 4),
    ]

    for size in sizes {
        let page = SNPage(
            number: 1, id: nil, template: nil, orientation: .portrait, size: size,
            layers: [], layerInfo: [], strokes: [], skippedStrokes: 0, recognition: nil,
            recognitionArchive: nil, metadata: SNMetadata(entries: []))
        #expect(throws: SNParseError.self) { try page.raster() }
    }
}
