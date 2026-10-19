package cangjie_teacher_test

import cangjie_teacher.*
import std.fs.{Directory, File, Path, canonicalize, remove}
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

private func spTeacherCandidate(id: String, procedure: String): TeacherSkillCandidate {
    let tests=buildTeacherSkillTestBundle([
        TeacherSkillFixture("positive","Generic insertion.","ok",kind:"positive"),
        TeacherSkillFixture("negative","Generic absence.","ok",kind:"negative"),
        TeacherSkillFixture("boundary","Generic empty input.","ok",kind:"boundary")])
    let fields=[id,"1.0.0","Structured audit 🧪",procedure,"general_engineering",
        "Generic Unicode text.","independent",tests.evidenceHash]
    var seed=""
    for (value in fields) { seed+="${value.toArray().size}:${value}" }
    TeacherSkillCandidate(id,"1.0.0","Structured audit 🧪",procedure,"general_engineering",
        "Generic Unicode text.","independent","sha256:${teacherStableHash(seed)}",tests)
}

@Test
public class TeacherSkillProjectionTest {
    @TestCase
    public func sp01LegacyContextRemainsByteIdentical(): Unit {
        let allowed=canonicalize(Path("fixtures/failure_assets_e2e")).toString()
        let base=loadTeacherContextBaseStateV2(allowed,allowed+"/base-context")
        @Expect(base.compositeHash,
            "sha256:eab752db0eabdf68b8942dcae21b54ce73ebc8875d4a1a577a146c14fb3a1c03")
        @Expect(base.skillsCount,1)
    }

    @TestCase
    public func sp02CkbGoldenProjectedContextLoadsWithoutRewritingAssets(): Unit {
        let allowed=canonicalize(Path("fixtures/skill_projection")).toString()
        var accepted=false
        try {
            let base=loadTeacherContextBaseStateV2(allowed,allowed+"/base-context-v3")
            @Expect(base.skillsCount,2)
            @Expect(base.skillsVisible.toArray().size,285)
            @Expect(base.skillsHash,
                "sha256:ca4d18ccae0270761c3e154640fc0ed912fb7dc98b12a34357bb41586f15d9e8")
            accepted=true
        } catch (_:Exception) { }
        @Expect(accepted,true)
    }
    @TestCase
    public func sp02BundleMatchesIndependentCkbGoldenByteForByte(): Unit {
        let raw=File.readFrom(Path("fixtures/skill_projection/projected-bundle.json"))
        let bundle=parseTeacherStudentSkillProjectionBundle(raw)
        @Expect(bundle.ok,true);@Expect(bundle.diagnostic,"ok")
        @Expect((bundle.canonicalJson+"\n").toArray(),raw)
        @Expect(bundle.artifactContentBytes,611);@Expect(bundle.modelPromptBytes,285)
        @Expect(bundle.canonicalHash,
            "sha256:65cdd784b41c84e143f48ac280abf6445503c72d5c6b31b014316d73ede1851f")
        @Expect(bundle.prompt,String.fromUtf8(File.readFrom(
            Path("fixtures/skill_projection/projected-prompt.md"))))
    }

    @TestCase
    public func sp04TamperedMetadataPolicyAndIdentityAreRejected(): Unit {
        let raw=String.fromUtf8(File.readFrom(Path("fixtures/skill_projection/projected-bundle.json")))
        for (modified in [raw.replace("id-title-applicability-procedure-v1","unknown"),
            raw.replace("\"modelPromptBytes\":285","\"modelPromptBytes\":284"),
            raw.replace("\"artifactContentBytes\":611","\"artifactContentBytes\":610"),
            raw.replace("Check insertion","Check removal"),raw.replace("ca4d18cc","da4d18cc"),
            raw.replace("general_engineering","teacher_derived"),raw.replace("alpha-unicode","zeta-unicode"),
            raw.replace("ckb-student-skill-bundle-v2","ckb-student-skill-bundle-v1")]) {
            @Expect(parseTeacherStudentSkillProjectionBundle(modified.toArray()).ok,false)
        }
    }

    @TestCase
    public func sp04RehashedNoncanonicalContextV3IsRejected(): Unit {
        let fixture=Path("fixtures/skill_projection/base-context-v3")
        let root="/tmp/teacher-projection-canonical-${DateTime.now().toUnixTimeStamp().toNanoseconds()}"
        try {
            let baseRoot=root+"/base"
            Directory.create(Path(baseRoot),recursive:true)
            for (entry in Directory.readFrom(fixture)) {
                File.writeTo(Path(baseRoot).join(entry.name),File.readFrom(fixture.join(entry.name)))
            }
            @Expect(loadTeacherContextBaseStateV2(root,baseRoot).skillsCount,2)
            let path=Path(baseRoot).join("student-context-manifest.json")
            let raw=String.fromUtf8(File.readFrom(path)).trimAscii()
            let prefix=raw.split(",\"compositeHash\":\"")[0]
            let reordered=prefix.replace(
                "\"schemaVersion\":\"ckb-student-context-bundle-v3\",\"contextVersion\":\"synthetic-context-v2\"",
                "\"contextVersion\":\"synthetic-context-v2\",\"schemaVersion\":\"ckb-student-context-bundle-v3\"")
            for (modified in [reordered,prefix.replace("{\"schemaVersion\":","{ \"schemaVersion\":"),
                prefix.replace("synthetic-context-v2","synthetic-context-v\\u0032")]) {
                @Expect(modified!=prefix,true)
                let evidence=modified+"}"
                let hash="sha256:${teacherStableHash(evidence)}"
                File.writeTo(path,(modified+",\"compositeHash\":\"${hash}\"}\n").toArray())
                var rejected=false
                try { _=loadTeacherContextBaseStateV2(root,baseRoot) }
                catch (e:IllegalArgumentException) {
                    rejected=e.message=="candidate_base_composite_mismatch"
                }
                @Expect(rejected,true)
            }
        } finally { try { remove(Path(root),recursive:true) } catch (_:Exception) {} }
    }

    @TestCase
    public func sp05MalformedJsonAndInvalidEncodingAreStable(): Unit {
        @Expect(parseTeacherStudentSkillProjectionBundle("{中文🧪".toArray()).diagnostic,"malformed_json")
        @Expect(parseTeacherStudentSkillProjectionBundle([UInt8(0xff),UInt8(0x80)]).diagnostic,
            "invalid_response_encoding")
    }

    @TestCase
    public func sp06OperationsPreserveCompleteOldProceduresAndBindMetadata(): Unit {
        let bundle=parseTeacherStudentSkillProjectionBundle(File.readFrom(
            Path("fixtures/skill_projection/projected-bundle.json")))
        let candidate=spTeacherCandidate("gamma-audit","保留完整新过程🧪。\nReview all clauses.")
        let identity=teacherContextSkillIdentity(candidate)
        let operation=buildTeacherContextAssetOperation("skills",candidate.skillId,"add","",
            candidate.contentHash,bundle.assets)
        let assets=applyTeacherContextAssetOperation(bundle.assets,operation,identity.content,
            replacement:Some<TeacherContextBaseAssetIdentity>(identity))
        let prompt=teacherContextAssetProjection("skills",assets,
            skillProjectionPolicy:"id-title-applicability-procedure-v1")
        @Expect(assets.size,3)
        for (asset in bundle.assets) { @Expect(prompt.split(asset.baselineContent).size,2) }
        @Expect(prompt.split(candidate.procedure).size,2)
        @Expect(bundle.assets.size,2)
        let bad=TeacherContextBaseAssetIdentity(identity.assetId,identity.hash,
            content:identity.content,title:"Wrong metadata",version:identity.version,
            baselineContent:identity.baselineContent,applicability:identity.applicability)
        var rejected=false
        try { _=applyTeacherContextAssetOperation(bundle.assets,operation,identity.content,
            replacement:Some<TeacherContextBaseAssetIdentity>(bad)) }
        catch (_:Exception) { rejected=true }
        @Expect(rejected,true)
        let replacement=spTeacherCandidate("gamma-audit","Updated complete procedure 中文🧪.")
        let replacementIdentity=teacherContextSkillIdentity(replacement)
        let replace=buildTeacherContextAssetOperation("skills",candidate.skillId,"replace",
            candidate.contentHash,replacement.contentHash,assets)
        let replaced=applyTeacherContextAssetOperation(assets,replace,replacementIdentity.content,
            replacement:Some<TeacherContextBaseAssetIdentity>(replacementIdentity))
        let updated=teacherContextAssetProjection("skills",replaced,
            skillProjectionPolicy:"id-title-applicability-procedure-v1")
        @Expect(replaced.size,3)
        for (asset in bundle.assets) { @Expect(updated.split(asset.baselineContent).size,2) }
        @Expect(updated.contains(replacement.procedure),true)
    }

    @TestCase
    public func sp07CliPolicyIsExplicitValidatedAndInherited(): Unit {
        let policy="id-title-applicability-procedure-v1"
        @Expect(parseTeacherCliOptions(["failure-assets-build"]).skillProjectionPolicy,"")
        @Expect(parseTeacherCliOptions(["failure-assets-build","--skill-projection-policy",policy]).skillProjectionPolicy,policy)
        @Expect(resolveTeacherSkillProjectionPolicy(policy,""),policy)
        @Expect(resolveTeacherSkillProjectionPolicy("full-skill-v1",policy),policy)
        for (value in ["unknown",""]) {
            var rejected=false
            try { _=parseTeacherCliOptions(["failure-assets-build","--skill-projection-policy",value]) }
            catch (_:Exception) { rejected=true }
            @Expect(rejected,true)
        }
        var rejected=false
        try { _=resolveTeacherSkillProjectionPolicy(policy,"full-skill-v1") }
        catch (_:Exception) { rejected=true }
        @Expect(rejected,true)
    }

}
