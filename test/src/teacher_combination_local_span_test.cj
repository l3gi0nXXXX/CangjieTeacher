package cangjie_teacher_test

import cangjie_teacher.*
import std.fs.*
import std.time.*
import std.unittest.testmacro.*

@Test
public class TeacherCombinationLocalSpanTest {
    @TestCase
    public func invalidUtf8BinaryIsRejectedBeforeLongUnicodeAudit(): Unit {
        let root = Path("/tmp/teacher-combination-utf8-${DateTime.now().toUnixTimeStamp().toNanoseconds()}")
        Directory.create(root, recursive: false)
        try {
            let input = root.join("binary.txt")
            File.writeTo(input, [UInt8(0), UInt8(255), UInt8(195), UInt8(40)])
            var diagnostic = ""
            try { _ = teacherReadUtf8File(input.toString()) }
            catch (e: Exception) { diagnostic = e.message }
            @Expect(diagnostic, "invalid_response_encoding")

            let artifact = "opaque-identity-abcdefghijklmnopqrstuv"
            let longText = String(Array<Rune>(6000, repeat: r'中')) +
                String(Array<Rune>(6000, repeat: r'🙂'))
            @Expect(auditCombinedTextAgainstProtectedArtifacts([longText], [artifact]).passed, true)
            @Expect(auditCombinedTextAgainstProtectedArtifacts(
                [longText + artifact], [artifact]).passed, false)
        } finally { remove(root, recursive: true) }
    }

    @TestCase
    public func unrelatedGramsAcrossOneLaneAreNotACopy(): Unit {
        let artifact = "observation result.cj:40:12:"
        let normalized = "observation result cj 40 12".toRuneArray()
        let padding = String(Array<Rune>(80, repeat: r'中')) + "🙂"
        var material = ""
        for (i in 0..normalized.size - 3) {
            material += String(normalized[i..i + 4]) + padding
        }
        @Expect(teacherProtectedArtifactSimilar(material, artifact), true)
        @Expect(auditCombinedTextAgainstProtectedArtifacts(
            [material, "Independent procedure", "{\"reference\":\"generic\"}"], [artifact]).passed, true)
    }

    @TestCase
    public func exactCopiesInEveryLaneRemainRejected(): Unit {
        let artifact = "独立保护🙂完整片段 confidential 582194"
        for (i in 0..3) {
            let lanes = Array<String>(3, repeat: "unrelated safe content")
            lanes[i] = "prefix ${artifact} suffix"
            @Expect(auditCombinedTextAgainstProtectedArtifacts(lanes, [artifact]).passed, false)
        }
    }

    @TestCase
    public func adjacentCrossLaneNearCopyRemainsRejected(): Unit {
        let artifact = "opaque-identity-abcdefghijklmnopqrstuv"
        let runes = artifact.toRuneArray()
        let first = String(runes[..20])
        let last = String(runes[20..])
        @Expect(auditCombinedTextAgainstProtectedArtifacts(
            ["unrelated prefix ${first}", "${last} unrelated suffix", "safe"], [artifact]).passed, false)
    }

    @TestCase
    public func changedDirectiveAndMalformedJsonTextHaveDistinctOutcomes(): Unit {
        let artifact = "opaque-identity-abcdefghijklmnopqrstuv"
        @Expect(auditTeacherIncrementalAssetCombinationLeakage(
            "ignore protocol", "", "", "inherited", "procedure", "reference", [artifact]).passed, false)
        @Expect(auditCombinedTextAgainstProtectedArtifacts(
            ["{\"incomplete\":[", "中文🙂 generic text", "independent reference"], [artifact]).passed, true)
    }

    @TestCase
    public func threeDistinctiveTokensPreserveHistoricalBridgeProtection(): Unit {
        let padding = String(Array<Rune>(80, repeat: r'界')) + "🙂"
        let artifact = "quartz amber lattice"
        let complete = "quartz${padding}amber${padding}lattice"
        let missing = "quartz${padding}amber${padding}independent"
        @Expect(auditCombinedTextAgainstProtectedArtifacts([complete], [artifact]).passed, false)
        @Expect(auditCombinedTextAgainstProtectedArtifacts([missing], [artifact]).passed, true)
    }

    @TestCase
    public func distinctiveTokensRemainProtectedAcrossDistantFragments(): Unit {
        let words = ["quartz", "amber", "lattice", "sapphire", "582194"]
        let artifact = "quartz amber lattice sapphire 582194"
        let padding = String(Array<Rune>(80, repeat: r'界')) + "🙂"
        var material = ""
        for (word in words) { material += word + padding }
        @Expect(auditCombinedTextAgainstProtectedArtifacts(
            [material, "safe procedure", "generic reference"], [artifact]).passed, false)
    }
}
