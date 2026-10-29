package cangjie_teacher_test
import cangjie_teacher.*
import std.unittest.testmacro.*
private func inheritedAllows(text: String, protectedValue: String, base: String): Bool {
    auditTeacherAssetCombinationLeakage(text, "", "", [protectedValue], inheritedMaterial: base).passed
}
@Test public class InheritedContextAuditTest {
    @TestCase public func ia01DefaultExactCopyStillRejected(): Unit {
        @Expect(auditTeacherAssetCombinationLeakage("reserved-violet-certificate-8491", "", "",
            ["reserved-violet-certificate-8491"]).passed, false)
    }
    @TestCase public func ia02ExplicitlyInheritedPublicCopyAllowed(): Unit {
        let known = "public inherited declaration for the violet type"
        @Expect(inheritedAllows(known, known, known), true)
        @Expect(auditTeacherAssetCombinationLeakage(known, "", "", [known]).passed, false)
    }
    @TestCase public func ia03FullPrivateCopyNotInheritedRejected(): Unit {
        let value = "reserved private payload with secret willow checksum"
        @Expect(inheritedAllows(value, value, "ordinary public instruction"), false)
    }
    @TestCase public func ia04NewShortPrivateLiteralRejected(): Unit {
        @Expect(inheritedAllows("call violet-key-8491", "violet-key-8491", "public key guidance"), false)
    }
    @TestCase public func ia05NewPrivateTokenQuorumRejected(): Unit {
        @Expect(inheritedAllows("orchard lantern marble violet summit", "violet marble lantern orchard summit",
            "violet marble lantern orchard"), false)
    }
    @TestCase public func ia06NewCrossLaneCombinationRejected(): Unit {
        let full = "reserved violet marker integrity expected delta"
        let audit = auditTeacherAssetCombinationLeakage("reserved violet marker", "integrity expected delta", "",
            [full], inheritedMaterial: "reserved violet marker")
        @Expect(audit.passed, false)
    }
    @TestCase public func ia07OldMatchCannotHideNewPrivateCopy(): Unit {
        let known = "Implement this function. Do not change the public signature."
        let privateValue = "unique cipher maple private orchid checksum"
        @Expect(inheritedAllows(known + " extra barrier " + privateValue,
            known + " separator " + privateValue, known), false)
    }
    @TestCase public func ia08NewNearCopyStillRejected(): Unit {
        @Expect(inheritedAllows("confidential violet meadow cipher dawn archive",
            "confidential violet meadow cipher dusk archive", "public unrelated instruction"), false)
    }
    @TestCase public func ia09UnicodeLongPublicAndPrivateBoundaries(): Unit {
        let builder = StringBuilder(); for (_ in 0..1000) { builder.append("中🙂") }
        let known = builder.toString()
        @Expect(inheritedAllows(known, known, known), true)
        @Expect(inheritedAllows("私密violet-code-9527🙂", "私密violet-code-9527🙂", known), false)
    }
    @TestCase public func ia10PublicStarterTemplateDoesNotBlockIncrementalReview(): Unit {
        let known = "Implement this function. Do not change the public signature."
        let protectedValue = known + " private hidden orchard cipher maple payload"
        @Expect(auditTeacherAssetCombinationLeakage(known, "", "", [protectedValue]).passed, false)
        @Expect(inheritedAllows(known + " Preserve all independent obligations.", protectedValue, known), true)
    }
    @TestCase public func ia11InheritedQuorumCannotMaskNewNearCopy(): Unit {
        let known = "public inherited token block alpha"
        @Expect(inheritedAllows(known + " violet-secret-privaze",
            known + " violet-secret-private", known), false)
    }

    @TestCase public func ia12NewDistinctiveIdentifierCannotHideInLargeArtifact(): Unit {
        @Expect(inheritedAllows("violet93", "violet93 meadow lantern orchard summit maple cipher legacy",
            "public unrelated instruction"), false)
    }

    @TestCase public func ia13ObservationVocabularyIsNotAPrivateIdentifier(): Unit {
        @Expect(inheritedAllows("Review boundary and synthetic examples.",
            "Unicode boundary contract failed on a synthetic fixture.", "Review public examples."), true)
    }

}
