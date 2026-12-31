import XCTest
@testable import DailyOS

/// The pictures are the ones the Windows app draws, whose own were checked dot by dot against the approved drawings.
/// Averages over blocks are compared, so the last digit of a sine can't matter.
final class PixelTests: XCTestCase {
    private func averages(_ art: PixelArt, _ size: Int) -> [UInt8] {
        let columns = art.width / size, rows = art.height / size
        var result: [UInt8] = []
        for row in 0..<rows {
            for column in 0..<columns {
                for channel in 0..<3 {
                    var sum = 0
                    for y in 0..<size {
                        for x in 0..<size { sum += Int(art.data[((row * size + y) * art.width + column * size + x) * 4 + channel]) }
                    }
                    result.append(UInt8((Double(sum) / Double(size * size)).rounded()))
                }
            }
        }
        return result
    }

    private func check(_ art: PixelArt, _ size: Int, against reference: String, _ name: String) throws {
        let expected = [UInt8](try XCTUnwrap(Data(base64Encoded: reference)))
        let actual = averages(art, size)
        XCTAssertEqual(actual.count, expected.count, name)
        let largest = zip(actual, expected).map { abs(Int($0) - Int($1)) }.max() ?? 0
        XCTAssertLessThanOrEqual(largest, 4, name)
    }

    func testTheSixViewsAreTheApprovedOnes() throws {
        for view in DayView.allCases { try check(view.draw(5), 12, against: XCTUnwrap(Self.views[view]), view.rawValue) }
    }

    func testTheFriendsActTheSameWay() throws {
        for friend in Friend.allCases {
            try check(FriendScene.draw(friend, at: 2.3), 20, against: XCTUnwrap(Self.scenes[friend]), friend.name)
            try check(FriendScene.banner(friend), 34, against: XCTUnwrap(Self.banners[friend]), "\(friend.name) banner")
            XCTAssertNotNil(FriendScene.icon(friend).image)
        }
    }

    func testAFriendCanStandWithoutTheirLandscape() {
        for friend in Friend.allCases {
            let alone = FriendScene.draw(friend, at: 2.3, alone: true), scene = FriendScene.draw(friend, at: 2.3)
            XCTAssertEqual([alone.width, alone.height, Int(alone.data[3])], [FriendScene.width, FriendScene.aloneHeight, 0], friend.name)
            let solid = stride(from: 0, to: alone.data.count, by: 4).filter { alone.data[$0 + 3] == 255 }
            XCTAssertGreaterThan(solid.count, 2_000, friend.name)
            XCTAssertTrue(solid.allSatisfy { alone.data[$0..<$0 + 3] == scene.data[$0..<$0 + 3] }, friend.name)
            XCTAssertNotNil(alone.image)
        }
    }

    func testAViewIsWholeAndMovesEvenWithMoreSky() {
        for view in DayView.allCases {
            let tall = view.draw(6.5, sky: 40)
            XCTAssertEqual(tall.height, 112)
            XCTAssertTrue(stride(from: 3, to: tall.data.count, by: 4).allSatisfy { tall.data[$0] == 255 }, view.rawValue)
            XCTAssertNotEqual(view.draw(5).data, view.draw(6.5).data)
        }
    }

    func testTheViewFollowsTheDay() {
        let calendar = TestCalendar.utc
        let parts: [(hour: Int, view: DayView)] = [(7, .lake), (12, .kite), (15, .forest), (18, .clouds), (21, .night), (3, .night)]
        for (hour, view) in parts {
            let seen = (1...28).map { DayView.at(TestCalendar.date(2026, 12, $0, hour), calendar: calendar) }
            XCTAssertTrue(seen.allSatisfy { $0 == view || $0 == .rain })
            XCTAssertGreaterThan(seen.filter { $0 == view }.count, 13)
            if view == .night || view == .lake { XCTAssertFalse(seen.contains(.rain)) }
        }
    }

    private static let views: [DayView: String] = [
        .lake: "rtHzsNHzsdLzr9HzrtHzsNHzsdLzsdLz1+X29e/09O705ej0sdHzrtHzrtHzrtHzr9HzsNLysNLzrtHzsNLz1+b2zuH0sNHz29/z2d/z2N/02d/z1+H12eH02N/z2d/z3+Dy4uDy4uDy4uDy3ODz2+Dz2eH12OH03uLw4uXt4eTt3eHx5OTy8+bs8+bs5OPx69za7eHm0Nnluc/et8zkvMzpydPo4d7s8uHk19fevMzT19ba49/sxNHntMbkusvoxNXjxdXY297Z7d/Y+uLd9eTl49/qx9XoXZ+NYKCRYaCTXJ2PZaOZZqSYXp+QYKCRZ6WXXJ6PYqKTXp+QYqGUX5+RYKCRYqGTYKKTYJ+TYqKTYJ+Rdqqae66pYp+VaqWfl7q0ocPGlcDLirrEkb3OkbzNmcDMosXOq8jMl7/EiLm+lr3AocXOj7rJdbS5a6y8a5/Jm8HEo8bFpsTDu83KvdHYoMLTm8PVhLiEsM+5tNHWv9fru9brvtfsw9nswtbqwtbqw9bpxNbpxtfqxdfqwdfrw8PMxbGwy8C/z9vbz97kxNfotM3Mpbu2j6HKn8mk",
        .kite: "ab72a7/3a7/3ar73ab72a7/3a7/3a7/3a7/3a7/3ar72ptj61ez9k9D5ar72ar73ab72ar71oK61aL32kM756fX+v+P7rtv6hs35h835h835hcz5hMz5g8z5g8z5hcz5hs35hc35hMz5weP6u973vuH6hs35hs35h835i874p8Xajc/56vb+7Pb+7Pb+8Pj/vuX8wuf8q977pNz6pdz7pdz7pdz7pdz7pdz7ptz7qd37qd37pNn3ptz7pNz6pNz6p937s9/5qN37s+H7x+b6v+H5xOT6v+H5zurl0evqzenkvOXuqNrUveXxxer5wuj3vOXwxur7yOv7yez7s+Xkwenyx+v7zci9zOn1xur7sdz8xer2yOv5v+jqkdattuLmmdWwmdawmtWwndeymdWwntiwrOCzsOGtndeWuumro9yVsOSdcs1ojNR8tOagss1usOSanNWdg8G2qt+ZreGhhc18XK9gltOheMp5fsp4f89titNpjtdjidRcjNRfhdNgg9RafdFYhdFiec9We89Wes9Xec1WcstUc8tUdMxVd85Wes9Xe9BXf9FYhtNbiNZb",
        .forest: "0PC40vG50vG60fG50fG50/G71/O/3PXF4/bM3fPExempcKdkecJyVKtacsFmgcR5XbBfeb9vdcBuZbdifMRzUqpagMZ0er522vW/2vW/2vXA2fS/2PS+2vXA3fbE4/fK6fnS1u+/r92dfp50lcmOksmIc5drptSZlb6FoMaUrNierNWfaJdlqNOam7eKirqE5fjI5fjI5fjI5PjI5PjH5PjI5vjL6vnQ7/vV8vza8fvZaY1jutyrut6qaYtittqntM+fl76N0eq7rNSgcZRo0ea5j6uAn8WU7/vU7frS7frR7frR7frS7vrS7/rU8PvW8PLM9Pzb8vvZYodcvt2vy+W5YINattWxtc2hj7mH3O7GrdSheZtv4urGgpt0pcqb0++20/C2x+upx+qsx+upveeiweijxuqo0/C23vTB3fPBY4hcwt+yy+S6ZodewN6xrciZl76O1+zArtafepZt1++8eplunc6KWLlaWLpaXLpaRapUVrdZUrZYYL5bVLRYYr5dZ8FhYr9fb6NhirZtc8hkULF7YcCDZ69eS7Vba8VlhMlronVed8lmVqdYhblr",
        .clouds: "tbv/t7v/t7v/trv/tbv/t7v/uLv/uLv/uLv/t7v/tbv/tbv/tbv/tbv/tbv/tLr/tbv/tbv/w7PdwLTgtrv/t7v/t7v/trv/0cL90cL90cL9z8L9zcH9zcH9zcH9zsH9z8L9z8L9zsL9zL/90ML90ML9qrL6k6v60cL90sP896SH66SG0sX60ML80ML90cL98Njy6Mr05sn158n06tD17tf06Mr06Mn06c308Nn08Nr01cn47Nb27dT09d/w9d7u8dXv7c/vx8Ky08299N/v79bxxsfv5cn09tjs+Nrr+Nrs+9/s/vT3++Xw+uTw/e71/Obw8NXo/fT4/ufv9dTp+N7t++71+OHv89Tr++ny69TO6MjI+d/r+ePw5ejs+efx//f5/vL2//j6//f5/vD1+uHv/vb5/OPu/OPv/fX5//H1+uDt/fT5//P2/OTu++Pv//j6/ebv+t3s/fL3//j6//X4//T4/enx/ubu//H1//L1/+7y//H1//D0/+fu//L1//b4/uXu/+Xt//H1/+/0/+rw/enx/u/0/ufv/+/z//X4/ujv/uPt/ujv//X3/vT3",
        .night: "EhhLEhlMFRtOFBpNFBpNEhlMFBpOFx1QExlMFRtNFx1QExlMFRtNFBpMEhlLFBpNFRxPKTFlbXCJKzJlJS1oHSRZFRtOFh1QGyVjGyVjGyVjGyViGiRhGiRgGiNgHCZiHyppHylpIixrLzp/KjV5HihmHSdlIStpICtpNkF7w8TCP0h9HihlHCZkHCZkGyVjMkGILTyCKjl+KDZ7KDZ7KDd8KDd8KDd8LDuBLTyBLTyDLTyDKjl/LDuALTp8Mjt6N0GBOUeMPk2SN0aLMUCGLz6ELTuAKzp/MD59MlVuMkZ7MkGCNESHNkaLMUCCNESGNkaKO0iJOEiLO0uROkqOPk6STVGIXVd9V1J+Q0h/Mj9/Lz19M0GDMkGCNEOGNEKEIzxgHEVAIkVOIzFrJDFsJTNuJDJtJTNtW0Rex4JXNzZlUFKvKThzMme+TklnnmBjelNicFNWVUNXIzFqIzBrLjpyLDlxJTJtKUpZKUhWLE5bLE5eKk1ZLE5bKk5YKExWTlRLVmNTPExJKUtXJUtLLE1NSFdKc11KZVxHQlRJLU5KJk1MKUtYMk1pM0h7LDuA",
        .rain: "v9LVxNbYwtfYw9bYv9PVvtLVwdTWvdPVy9zdydrcx9nazd3ewNTWz9/fzt7fzNzdy9zdxtjav9XWzt7fytvcyNnbvtTWxtnayN3ax9zZyt7bx9zaxdvZxtvZxdvZxtvZxNnXxdrYwtjXw9jXxdrYx9rZxNjXwtfWw9fWw9jXyt7bw9jXw9jXw9jXx9vZyd3a0+Xd0uTcxNzSzODYw9vR0eTcz+La0+Xd0uTc0+Xd1ebe1OXd0uTd0uTd0uTc0uTc0+Xd1OXd0+Xdz+Lay+DX0OPb0OPbx93UwdrNlMehirufp8m5m8GvqMq6pMa1wd3IxNrM3Ore0eTW0+XX4Ozg3uzftuOwjdWKiNGKrdeytdHBl8Kokb6lnMKwpMi3m8GvhsGXba1+fbqQkMShl8Spm8WuhbyZWaFxncSyo8e3ose2aK1+kb6jtNO+mcemc7W1fsGUkcegsKx+e7uNcLOCgcCRfL6Mfb6NY7hsabtzfcSSf8SWb75/arxxbr91bblygseXjcumjcymfcGNarxxa71yZLlxSJ2ORLFcY7psfq1ea7xzb72Bf8ObfcOYa7x5",
    ]

    private static let scenes: [Friend: String] = [
        .water: "v+T/v+T/v+T/v+T/v+T/v+T/0+3/8vr/3vH/v+T/v+T/v+T/v+T/v+T/v+T/v+T/2e//zur/v+T/hr//grz/v+T/v+T/v+T/veP/aq3/PY//uN//v+T/v+T/j8X/LHPWKnLWZqv+vtfsqc7rVqj1LIH2LIH5Q5fzS43MU5bQQZjuMIboM4joOpHsLX7aPJDm",
        .eyes: "0/T20/T20/T22vb35fj61/X30/T20/T20/T24fj55fj63vf40/T20/T20/T2zPDyv+nq0/T2venpu+jomN/lgdPXp93dvenppN3dUMrSitngKHeALrrGoNvbmtnZHLPAuOjsqNjcHLPAmtnZg9C7OKycGKOpGKOpNKqZbcinT76KSrqLS7uLS7uLSrqLT76K",
        .stretch: "0er/2e7/zej/zej/7d6N3ePG2e7/4fH/1ez/zej/7d6N3ePG0OLy2NHOzej/zej/2NHO0OLyzub85rSP8qp08ppY5rSPzub8vsn3xtHwwmclwmMes6jkr6rup5vqq5rg/38f/38fq5rgp5vqjLKpgL1434Qt34QtgL14g7qUb8tjcMpifbxWfbxWcMpib8tj",
        .meals: "3fbQ3fbQ3fbQ3fbQ5e+x4PTG3fbQ3fbQ3fbQ3fbQ5e+x4PTG3fbQ3fbQ3fbQ3fbQ3fbQ3fbQ3fbQ2vXOuOO03fbQ3fbQ3fbQzfLHYM55WMtzld+dx+6zx+6zYs9uL6JPMKdRQMBfpeOIpeOIXshmNL9ZNb9ZQbhYkcVstrZpVMNbTL5YTr5YUcBZW8JbZMBb",
        .calm: "Si94Si94Si94Si94WDx3WDx3WDx3WDx3Si94WDx3Si94Si94Si94Si94VDF4WDx3Si94Si94Si94UDB4vEJ7cjZ5ZzR5Si94Si94pj5771h3/1t3wkR+VzeEa0SX00mB1ZRK1ZRK00mBa0SXVTaAl0N46uPk9uXik0B0Ry1zMyBeOSdjbV+Nb2KOOSdjMyBe",
        .sleep: "IyRrIyRrNTRwNTRwIyRrIyRrNTRwNTRwIyRrIyRrNTRwNTRwIyRrRkR1IyRrIyRrOTp6LC1xKityRECgLSx7IyRrWVqPRkR1fnnQcmjrJCVsJidwKit3Kit3YlrGe2/9VE69SESpNDWKNDWKOjeSbmPudmr3RECiGxxXJSZrFRZKGxtYHh1eFRZKFRZKFRZK",
        .other: "1uz/1uz/1uz/1uz/1uz/1uz/4PH/5vT/1uz/2e7/7/f/3vD/1uz/1uz/1uz/2e7/3vD/2+7/1uz/1uz/1uz/1uz/1uz/1uz/1uz/1uz/5d3Y5dfL1uz/1uz/97nG+b108bAt8aof8MJv6s3bs8KI96kW2pUW2pUW96kWxr+VfspylL5dlL5dlL5dlL5dfspy",
    ]

    func testSidebarIconsAreFourteenByFourteen() {
        for icon in PixelIcon.allCases {
            let rows = icon.rows.split(separator: "|")
            XCTAssertEqual(rows.count, 14, "\(icon)")
            XCTAssertTrue(rows.allSatisfy { $0.count == 14 }, "\(icon)")
        }
    }

    private static let banners: [Friend: String] = [
        .water: "v+T/pNL/v+T/v+T/v+T/v+T/v+T/xuf/xuf/v+T/weX/yun/wuX/v+T/xef/x+f/v+T/wOX/yun/wuX/kM38SZHxhsD3ltD8l9H8ks77l9H8ks77m9P8ntP8m9L8mtH8k877l9H8k8/7m9P8ntP8m9L8mNH8k877",
        .eyes: "ruHgtOTjqd7dsOLhsuPjrN/frN/fruHgteTkqd7dsOLhsuPirODfq9/eruHgteTkqd7dsOLhseLiruHgkdfVesbMbMzKndrSlNbJoNvVldfKn9rUldfKnNnRnNnRldfKn9rUldfKoNvVlNbJndrSm9nQltfLndrS",
        .stretch: "ydTuz+X4xMbnv8z3yd/9x9v8u8T1ydf6zej/w8jkw8vs0uP8yN38wcLhyNb5zef/xMvnw8nq0uL8yeD9nqTP2IFDp6GzoKHZmqbMop/emafInqPToaDbnKTPn6LXmqbMo57gmKjGnqLVoKHZnaTRnqLVmqbMpJ7i",
        .meals: "3fbQ1PHJ1PPF1vTH3fbQ2/XO0PK/3PbP3fbQ1fPG1fPG3fbQ3PbP1uym2/XO3fbQ1vTH1PPF3fbQ3fbQkNx/Sb1kc89zn+GFmN6BrOWUl96Al96Ap+OOn+CJnuCEl96AreWVl96Amd6BpeONoeGKneCDl96AreWV",
        .calm: "Si94UzJ8UjR/TjJ8Si94UjR/UjR/VDh4TjJ8Vzh/VDZ8Si94UjR/UjR/VTl4TjF7VDZ/Vzl8Si94UTR/a0GQ2mJ1ikGHZD+QXjuJZUCRXjyKZUCQXjyKYz+PYz+PXjyKZUCQXjyKZUCRXjuJZD+QYj6OXzyLZD+Q",
        .sleep: "IyRrLS17JyhxSkd5IyRrJCVuTEl8Ly9vIyRrJidxSkd5IyRrMDBxTEl8MC9vIyRrJidxSkd6IyRrMDBwQD+XbWXcNjaMMjOFLC15LzCALi99MDGDLC16LS58MTKELC16LzCALS58MTKEKyx5LS59MTKELS57LzCA",
        .other: "1uz/3OL12ej71uz/2Oj73eH01uz/1uz/3OP13en62e3/3+383eHz1uz/1uz/2+T23ej52O3/3+793uDy3b2z+7l72sSo48LF4ry73r6618nF27637rrD0Ma348LG4Ly54L263MzE3L657rrD0MW348PG37244ry7",
    ]
}
